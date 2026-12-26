--[[--
Low-memory streaming download, SHA-256 verification, ZIP extraction,
and safe installation pipeline for tcfontman.koplugin.

Designed for memory-constrained Kindle / Kobo devices running LuaJIT 2.1:
never loads multi-megabyte font binaries into Lua strings.

Enhanced with patterns inspired by storefront.koplugin and KindleFetch:
- Optional HTTPS-only GitHub mirror fallback/priority (SHA-256 enforced).
- Precise HTTP status / timeout / SSL error classification & retry gating.
- Size-capped streaming sink & curl --max-filesize runaway protection.
- External child PID tracking for orphan-free cancellation.
- ZIP bomb & path-traversal extraction guards.
- write+flush+close checked I/O and atomic file replacement.
- Disk free space and /proc/meminfo introspection helpers.
--]]--

local http = require("socket.http")
local https = require("ssl.https")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local sha2 = require("ffi/sha2")
local socketutil = require("socketutil")
local util = require("util")

local ok_archiver, Archiver = pcall(require, "ffi/archiver")
if not ok_archiver then
    Archiver = nil
end

local plugin_dir = debug.getinfo(1, "S").source:sub(2):match("^(.*)[/\\]") or "."
local Mirror = dofile(plugin_dir .. "/mirror.lua")

local Downloader = {}

Downloader.MAX_ARCHIVE_ENTRIES = 5000
Downloader.MAX_ARCHIVE_UNCOMPRESSED_BYTES = 256 * 1024 * 1024
Downloader.DEFAULT_MAX_DOWNLOAD_BYTES = 150 * 1024 * 1024

local CHUNK_SIZE = 65536
local MAX_REDIRECTS = 10
local DOWNLOAD_BLOCK_TIMEOUT = 20
local DOWNLOAD_TOTAL_TIMEOUT = 600

local function getExecExitCode(ok, status, code)
    -- Lua 5.2+ returns (true/nil, "exit"/"signal", numeric_code).
    if type(code) == "number" then
        return code
    end
    -- Lua 5.1 / LuaJIT returns numeric waitpid status (0 on success).
    if type(ok) == "number" then
        if ok >= 256 and ok % 256 == 0 then
            return math.floor(ok / 256)
        end
        return ok
    end
    if ok == true then
        return 0
    end
    if type(status) == "number" then
        return status
    end
    return -1
end

local function execSucceeded(ok, status, code)
    return getExecExitCode(ok, status, code) == 0
end

local function shellQuote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

local function basename(path)
    if type(path) ~= "string" then
        return ""
    end
    return path:match("([^/\\]+)$") or path
end

local function readCommandOutput(cmd)
    local p = io.popen(cmd, "r")
    if not p then
        return nil
    end
    local out = p:read("*a")
    p:close()
    return out
end

local function readSmallFile(path, max_bytes)
    local fh = io.open(path, "rb")
    if not fh then
        return nil
    end
    local data = fh:read(max_bytes or 4096)
    fh:close()
    return data
end

local function firstNonEmptyLine(text)
    if type(text) ~= "string" then
        return nil
    end
    for line in text:gmatch("[^\r\n]+") do
        local trimmed = line:gsub("^%s+", ""):gsub("%s+$", "")
        if trimmed ~= "" then
            return trimmed
        end
    end
    return nil
end

local function getFileSize(path)
    local attr = lfs.attributes(path)
    if attr and attr.mode == "file" then
        return tonumber(attr.size)
    end
    return nil
end

local function computeMaxBytes(opts)
    local max_bytes = opts and tonumber(opts.max_bytes)
    if max_bytes and max_bytes > 0 then
        return math.max(max_bytes * 2 + 10 * 1024 * 1024, max_bytes + 10 * 1024 * 1024)
    end
    return Downloader.DEFAULT_MAX_DOWNLOAD_BYTES
end

local function writeStatusFile(status_file, phase)
    if type(status_file) ~= "string" or status_file == "" then
        return
    end
    local fh = io.open(status_file, "wb")
    if not fh then
        return
    end
    fh:write(tostring(phase or ""))
    fh:close()
end

--- True if name is a single safe file name with no directory separators or traversal.
function Downloader.isSafeFilename(name)
    if type(name) ~= "string" or name == "" then
        return false
    end
    if name == "." or name == ".." then
        return false
    end
    if name:find("%z") or name:find("/", 1, true) or name:find("\\", 1, true) then
        return false
    end
    return true
end

--- True if a relative archive path stays strictly within its extraction root.
function Downloader.isSafeRelPath(rel)
    if type(rel) ~= "string" or rel == "" then
        return false
    end
    if rel:find("%z") then
        return false
    end
    if rel:match("^[/\\]") or rel:match("^%a:") then
        return false
    end
    for segment in rel:gmatch("[^/\\]+") do
        if segment == ".." then
            return false
        end
    end
    return true
end

--- Writes content to path checking write, flush, and close (catches ENOSPC on flush/close).
function Downloader.writeFileChecked(path, content, mode)
    local f, open_err = io.open(path, mode or "wb")
    if not f then
        return false, tostring(open_err)
    end
    local ok_write, write_err = f:write(content)
    local ok_flush, flush_err = f:flush()
    local ok_close, close_err = f:close()
    if not (ok_write and ok_flush and ok_close) then
        os.remove(path)
        return false, tostring(write_err or flush_err or close_err or "寫入失敗")
    end
    return true
end

--- Atomically replaces path via a .writing temp file so failures never corrupt existing files.
function Downloader.writeFileAtomic(path, content, mode)
    local temp_path = path .. ".writing"
    local ok, err = Downloader.writeFileChecked(temp_path, content, mode)
    if not ok then
        return false, err
    end
    local ok_rn, rn_err = os.rename(temp_path, path)
    if ok_rn then
        return true
    end
    -- Fallback for non-POSIX filesystems (e.g. FAT32) where rename refuses to overwrite.
    if lfs.attributes(path) then
        os.remove(path)
        local ok_rn2, rn_err2 = os.rename(temp_path, path)
        if ok_rn2 then
            return true
        end
        rn_err = rn_err2 or rn_err
    end
    os.remove(temp_path)
    return false, tostring(rn_err or "無法更新檔案")
end

--- Queries available disk space in bytes using `df -Pk` on the deepest existing ancestor.
--- Returns nil when unavailable (never blocks installs on unsupported environments).
function Downloader.getFreeSpaceBytes(dir)
    if type(dir) ~= "string" or dir == "" then
        return nil
    end
    local cur = dir:gsub("[/\\]+$", "")
    if cur == "" then
        cur = "/"
    end
    while cur and cur ~= "" do
        if lfs.attributes(cur, "mode") == "directory" then
            break
        end
        local parent = cur:match("^(.*)/[^/]+$")
        if not parent then
            cur = nil
            break
        end
        cur = (parent == "") and "/" or parent
    end
    if not cur then
        return nil
    end
    local out = readCommandOutput("df -Pk " .. shellQuote(cur) .. " 2>/dev/null")
    if type(out) ~= "string" or out == "" then
        return nil
    end
    local line_no = 0
    for line in out:gmatch("[^\r\n]+") do
        line_no = line_no + 1
        if line_no >= 2 then
            local cols = {}
            for col in line:gmatch("%S+") do
                table.insert(cols, col)
            end
            -- POSIX df -Pk columns: Filesystem, 1024-blocks, Used, Available, Capacity, Mounted
            local avail_kb = tonumber(cols[4])
            if avail_kb and avail_kb >= 0 then
                return avail_kb * 1024
            end
        end
    end
    return nil
end

--- Reads Linux memory statistics from /proc/meminfo (or injected path for tests).
function Downloader.getMemoryInfo(meminfo_path)
    local path = meminfo_path or "/proc/meminfo"
    local fh = io.open(path, "r")
    if not fh then
        return nil
    end
    local info = {}
    for line in fh:lines() do
        local key, val = line:match("^(%w+):%s+(%d+)%s+kB")
        if key and val then
            info[key] = tonumber(val)
        end
    end
    fh:close()
    if not next(info) then
        return nil
    end
    local total_kb = info["MemTotal"] or 0
    local free_kb = info["MemFree"] or 0
    local buffers_kb = info["Buffers"] or 0
    local cached_kb = info["Cached"] or 0
    local shmem_kb = info["Shmem"] or 0
    local clean_cached = math.max(0, cached_kb - shmem_kb)
    local available_kb = info["MemAvailable"] or (free_kb + buffers_kb + clean_cached)
    return {
        total_kb = total_kb,
        free_kb = free_kb,
        available_kb = available_kb,
        buffers_kb = buffers_kb,
        cached_kb = cached_kb,
        shmem_kb = shmem_kb,
    }
end

--- Terminates an external download child (curl/wget) recorded in pid_file to prevent orphans.
function Downloader.killSubprocessChild(pid_file)
    if type(pid_file) ~= "string" or pid_file == "" then
        return
    end
    local raw = readSmallFile(pid_file, 64)
    local pid = raw and tonumber(raw:match("(%d+)"))
    if pid and pid > 1 then
        os.execute(string.format(
            "kill -TERM %d 2>/dev/null; kill -0 %d 2>/dev/null && kill -KILL %d 2>/dev/null",
            pid, pid, pid
        ))
    end
    os.remove(pid_file)
end

function Downloader.hasCurl()
    local out = readCommandOutput("curl --version 2>/dev/null")
    if type(out) ~= "string" or not out:find("^curl ") then
        return false
    end
    if out:find("Protocols:[^\n]*https") or out:find("https") then
        return true
    end
    return false
end

function Downloader.hasGnuWget()
    local out = readCommandOutput("wget --version 2>/dev/null")
    -- Explicitly skip BusyBox wget, which often lacks TLS 1.2/1.3 on Kindle/Kobo.
    return type(out) == "string" and out:find("GNU Wget", 1, true) ~= nil
end

function Downloader.hasUnzip()
    local out = readCommandOutput("unzip -v 2>/dev/null")
    return type(out) == "string" and out:find("UnZip", 1, true) ~= nil
end

local function resolveRedirectUrl(base_url, location)
    if type(location) ~= "string" or location == "" then
        return nil
    end
    if location:match("^https?://") then
        return location
    end
    local scheme, host = base_url:match("^(https?)://([^/]+)")
    if not scheme or not host then
        return location
    end
    if location:sub(1, 2) == "//" then
        return scheme .. ":" .. location
    elseif location:sub(1, 1) == "/" then
        return scheme .. "://" .. host .. location
    else
        local base_dir = base_url:match("^(https?://[^?#]*/)")
        if base_dir then
            return base_dir .. location
        end
        return scheme .. "://" .. host .. "/" .. location
    end
end

local function downloadWithCurl(url, dest_tmp, opts)
    opts = opts or {}
    local connect_timeout = tonumber(opts.connect_timeout) or 20
    local max_time = tonumber(opts.max_time) or DOWNLOAD_TOTAL_TIMEOUT
    local ua = opts.user_agent or socketutil.USER_AGENT or "KOReader-tcfontman"
    local limit = computeMaxBytes(opts)
    local code_file = dest_tmp .. ".code"
    local err_file = dest_tmp .. ".err"
    local pid_file = opts.pid_file

    os.remove(dest_tmp)
    os.remove(code_file)
    os.remove(err_file)
    if pid_file then
        os.remove(pid_file)
    end

    local pid_prefix = pid_file and ("echo $$ > " .. shellQuote(pid_file) .. "; exec ") or ""
    local cmd = pid_prefix .. table.concat({
        "curl -fSL",
        "--connect-timeout", tostring(connect_timeout),
        "--max-time", tostring(max_time),
        "--retry 2",
        "--retry-delay 2",
        "--max-filesize", tostring(limit),
        "--user-agent", shellQuote(ua),
        "-o", shellQuote(dest_tmp),
        "-w '%{http_code}'",
        shellQuote(url),
        ">", shellQuote(code_file),
        "2>", shellQuote(err_file),
    }, " ")

    local ok, status, code = os.execute(cmd)
    local exit_code = getExecExitCode(ok, status, code)
    local http_raw = readSmallFile(code_file, 32)
    local http_code = tonumber((http_raw or ""):match("(%d%d%d)")) or 0
    local err_raw = readSmallFile(err_file, 1024)
    local err_line = firstNonEmptyLine(err_raw)

    os.remove(code_file)
    os.remove(err_file)
    if pid_file then
        os.remove(pid_file)
    end

    if exit_code == 0 then
        local sz = getFileSize(dest_tmp)
        if sz and sz > limit then
            os.remove(dest_tmp)
            return false, "下載檔案超過安全上限", http_code, false
        end
        if sz and sz > 0 then
            return true, "curl", http_code, false
        end
        os.remove(dest_tmp)
        return false, "curl 下載完成但檔案為空", http_code, true
    end

    os.remove(dest_tmp)
    if exit_code == 63 or (err_line and err_line:lower():find("maximum file size", 1, true)) then
        return false, "下載檔案超過安全上限", http_code, false
    end

    local retryable = Mirror.isRetryable(http_code)
    local msg
    if http_code >= 400 then
        msg = "curl HTTP " .. tostring(http_code)
    elseif err_line then
        msg = "curl 下載失敗：" .. err_line
    else
        msg = "curl 下載失敗（exit " .. tostring(exit_code) .. "）"
    end
    return false, msg, http_code, retryable
end

local function downloadWithWget(url, dest_tmp, opts)
    opts = opts or {}
    local timeout = tonumber(opts.connect_timeout) or 30
    local ua = opts.user_agent or socketutil.USER_AGENT or "KOReader-tcfontman"
    local limit = computeMaxBytes(opts)
    local err_file = dest_tmp .. ".err"
    local pid_file = opts.pid_file

    os.remove(dest_tmp)
    os.remove(err_file)
    if pid_file then
        os.remove(pid_file)
    end

    local pid_prefix = pid_file and ("echo $$ > " .. shellQuote(pid_file) .. "; exec ") or ""
    -- Use -nv instead of -q so HTTP status codes like "ERROR 404:" are preserved in err_file.
    local cmd = pid_prefix .. table.concat({
        "wget -nv",
        "--timeout=" .. tostring(timeout),
        "--tries=2",
        "--user-agent=" .. shellQuote(ua),
        "-O", shellQuote(dest_tmp),
        shellQuote(url),
        "2>", shellQuote(err_file),
    }, " ")

    local ok, status, code = os.execute(cmd)
    local exit_code = getExecExitCode(ok, status, code)
    local err_raw = readSmallFile(err_file, 1024)
    local err_line = firstNonEmptyLine(err_raw)
    local http_code = tonumber((err_raw or ""):match("ERROR (%d%d%d):"))
        or tonumber((err_raw or ""):match("(%d%d%d) ")) or 0

    os.remove(err_file)
    if pid_file then
        os.remove(pid_file)
    end

    if exit_code == 0 then
        local sz = getFileSize(dest_tmp)
        if sz and sz > limit then
            os.remove(dest_tmp)
            return false, "下載檔案超過安全上限", http_code, false
        end
        if sz and sz > 0 then
            return true, "wget", http_code, false
        end
        os.remove(dest_tmp)
        return false, "wget 下載完成但檔案為空", http_code, true
    end

    os.remove(dest_tmp)
    local retryable = Mirror.isRetryable(http_code)
    local msg
    if http_code >= 400 then
        msg = "wget HTTP " .. tostring(http_code)
    elseif err_line then
        msg = "wget 下載失敗：" .. err_line
    else
        msg = "wget 下載失敗（exit " .. tostring(exit_code) .. "）"
    end
    return false, msg, http_code, retryable
end

local function downloadWithLuaSec(url, dest_tmp, opts)
    opts = opts or {}
    local block_timeout = tonumber(opts.block_timeout) or DOWNLOAD_BLOCK_TIMEOUT
    local total_timeout = tonumber(opts.max_time) or DOWNLOAD_TOTAL_TIMEOUT
    local ua = opts.user_agent or socketutil.USER_AGENT or "KOReader-tcfontman"
    local limit = computeMaxBytes(opts)
    local current_url = url

    local function runRequestLoop()
        socketutil:set_timeout(block_timeout, total_timeout)
        for _ = 1, MAX_REDIRECTS do
            os.remove(dest_tmp)
            local fh, open_err = io.open(dest_tmp, "wb")
            if not fh then
                return false, "無法建立暫存檔：" .. tostring(open_err), 0, false
            end
            local raw_sink = socketutil.file_sink(fh)
            local received = 0
            local too_large = false
            local function capped_sink(chunk, sink_err)
                if chunk then
                    received = received + #chunk
                    if received > limit then
                        too_large = true
                        return nil, "download too large"
                    end
                end
                return raw_sink(chunk, sink_err)
            end

            local is_https = current_url:match("^https://") ~= nil
            local req_mod = is_https and https or http
            local req_opts = {
                url = current_url,
                method = "GET",
                headers = {
                    ["User-Agent"] = ua,
                    ["Accept"] = "*/*",
                },
                sink = capped_sink,
                redirect = false,
            }
            if is_https then
                req_opts.protocol = "any"
                req_opts.options = "all"
            end
            local _, code, headers, status = req_mod.request(req_opts)
            pcall(function() fh:close() end)

            if too_large then
                os.remove(dest_tmp)
                return false, "下載檔案超過安全上限", 0, false
            end

            if code == socketutil.TIMEOUT_CODE
                or code == socketutil.SINK_TIMEOUT_CODE then
                os.remove(dest_tmp)
                return false, "連線逾時：" .. tostring(status or code), 0, true
            end

            if code == socketutil.SSL_HANDSHAKE_CODE then
                os.remove(dest_tmp)
                return false, "TLS 交握失敗：" .. tostring(status or code), 0, true
            end

            if not headers then
                os.remove(dest_tmp)
                local num = tonumber(code) or 0
                return false, "網路連線失敗：" .. tostring(status or code), num, Mirror.isRetryable(num)
            end

            local num_code = tonumber(code) or 0
            if num_code == 301 or num_code == 302 or num_code == 303 or num_code == 307 or num_code == 308 then
                local loc = headers["location"] or headers["Location"]
                local next_url = resolveRedirectUrl(current_url, loc)
                os.remove(dest_tmp)
                if not next_url then
                    return false, "HTTP " .. tostring(num_code) .. " 轉址缺少 Location 標頭", num_code, false
                end
                current_url = next_url
            elseif num_code == 200 then
                local sz = getFileSize(dest_tmp)
                if sz and sz > limit then
                    os.remove(dest_tmp)
                    return false, "下載檔案超過安全上限", num_code, false
                end
                if sz and sz > 0 then
                    return true, "luasec", num_code, false
                end
                os.remove(dest_tmp)
                return false, "下載完成但檔案為空", num_code, true
            else
                os.remove(dest_tmp)
                return false, "HTTP 錯誤：" .. tostring(status or code), num_code, Mirror.isRetryable(num_code)
            end
        end
        os.remove(dest_tmp)
        return false, "超過最大轉址次數（" .. MAX_REDIRECTS .. "）", 0, false
    end

    local ok_pcall, r_ok, r_info, r_code, r_retry = pcall(runRequestLoop)
    socketutil:reset_timeout()
    if not ok_pcall then
        os.remove(dest_tmp)
        return false, "網路請求異常：" .. tostring(r_ok), 0, true
    end
    return r_ok, r_info, r_code, r_retry
end

local function downloadSingleUrl(url, dest_tmp, opts)
    local last_err = nil
    local last_code = 0

    if Downloader.hasCurl() then
        local ok, info, http_code, retryable = downloadWithCurl(url, dest_tmp, opts)
        if ok then
            return true, info, http_code, false
        end
        if not retryable then
            return false, info, http_code, false
        end
        last_err = info
        last_code = http_code
        logger.warn("tcfontman: curl failed, falling back to LuaSec:", info)
    elseif Downloader.hasGnuWget() then
        local ok, info, http_code, retryable = downloadWithWget(url, dest_tmp, opts)
        if ok then
            return true, info, http_code, false
        end
        if not retryable then
            return false, info, http_code, false
        end
        last_err = info
        last_code = http_code
        logger.warn("tcfontman: wget failed, falling back to LuaSec:", info)
    end

    local ok_lua, info_lua, code_lua, retry_lua = downloadWithLuaSec(url, dest_tmp, opts)
    if ok_lua then
        return true, info_lua, code_lua, false
    end
    local final_code = (code_lua and code_lua > 0) and code_lua or last_code
    local final_retry = retry_lua and Mirror.isRetryable(final_code)
    if last_err then
        return false, info_lua .. "（先前：" .. last_err .. "）", final_code, final_retry
    end
    return false, info_lua, final_code, final_retry
end

--- Streams url to dest_tmp, applying optional HTTPS mirror policy (SHA-256 enforced).
--- Returns: ok, method_or_err, used_mirror
function Downloader.downloadToFile(url, dest_tmp, opts)
    opts = opts or {}
    if type(url) ~= "string" or not url:match("^https?://") then
        return false, "無效的下載網址", false
    end
    os.remove(dest_tmp)

    local candidates = Mirror.buildCandidates(url, opts)
    local errors = {}

    for i, cand in ipairs(candidates) do
        writeStatusFile(opts.status_file, cand.is_mirror and "mirror" or "downloading")
        local ok, info, http_code, retryable = downloadSingleUrl(cand.url, dest_tmp, opts)
        if ok then
            local label = cand.is_mirror and (info .. " / 鏡像") or info
            return true, label, cand.is_mirror
        end
        local tag = cand.is_mirror and "鏡像" or "直連"
        table.insert(errors, tag .. "：" .. tostring(info))
        if not retryable then
            logger.warn("tcfontman: non-retryable download failure:", cand.url, "code=", http_code, info)
            break
        end
        if i < #candidates then
            logger.warn("tcfontman: download failed, trying next candidate:", cand.url, info)
        end
    end

    return false, table.concat(errors, "；"), false
end

--- Optional HEAD probe to read remote Content-Length (inspired by KindleFetch).
function Downloader.probeContentLength(url, opts)
    opts = opts or {}
    if type(url) ~= "string" or not url:match("^https?://") then
        return nil
    end
    if not Downloader.hasCurl() then
        return nil
    end
    local timeout = tonumber(opts.timeout) or 10
    local ua = opts.user_agent or socketutil.USER_AGENT or "KOReader-tcfontman"
    local cmd = table.concat({
        "curl -sSL -I",
        "--connect-timeout", tostring(timeout),
        "--max-time", tostring(timeout),
        "--user-agent", shellQuote(ua),
        shellQuote(url),
        "2>/dev/null",
    }, " ")
    local out = readCommandOutput(cmd)
    if type(out) ~= "string" or out == "" then
        return nil
    end
    local last_len = nil
    for len_str in out:gmatch("[Cc][Oo][Nn][Tt][Ee][Nn][Tt]%-[Ll][Ee][Nn][Gg][Tt][Hh]:%s*(%d+)") do
        local n = tonumber(len_str)
        if n and n > 0 then
            last_len = n
        end
    end
    return last_len
end

function Downloader.computeSha256(filepath)
    local fh, open_err = io.open(filepath, "rb")
    if not fh then
        return nil, "無法讀取檔案以計算雜湊：" .. tostring(open_err)
    end
    local hasher = sha2.sha256()
    while true do
        local chunk = fh:read(CHUNK_SIZE)
        if not chunk then
            break
        end
        hasher(chunk)
    end
    fh:close()
    return hasher()
end

function Downloader.verifyFile(filepath, expected_size, expected_sha256)
    local actual_size = getFileSize(filepath)
    if not actual_size then
        return false, "找不到下載後的暫存檔"
    end
    if type(expected_size) == "number" and expected_size > 0 and actual_size ~= expected_size then
        return false, string.format("檔案大小不符（預期 %d bytes，實際 %d bytes）", expected_size, actual_size)
    end
    local actual_sha = nil
    if type(expected_sha256) == "string" and expected_sha256 ~= "" then
        local sha_err
        actual_sha, sha_err = Downloader.computeSha256(filepath)
        if not actual_sha then
            return false, sha_err
        end
        if actual_sha:lower() ~= expected_sha256:lower() then
            return false, "SHA-256 校驗失敗（檔案可能已損毀或來源版本已變更）"
        end
    end
    return true, actual_size, actual_sha
end

function Downloader.isValidFontBinary(filepath)
    local fh = io.open(filepath, "rb")
    if not fh then
        return false, "無法開啟字型檔檢查檔頭"
    end
    local magic = fh:read(4)
    fh:close()
    if not magic or #magic < 4 then
        return false, "字型檔內容過短或已損毀"
    end
    if magic == "ttcf" then
        return false, "偵測到 TTC/OTC 字型集合檔，本外掛已停用以確保 Kindle / Kobo 相容性"
    end
    if magic == "\0\1\0\0" or magic == "OTTO" or magic == "true" or magic == "typ1" then
        return true
    end
    return false, "檔案標頭不符合 TTF / OTF 格式"
end

local function buildLicenseWantMap(license_files)
    local map = {}
    if type(license_files) == "table" then
        for _, name in ipairs(license_files) do
            if type(name) == "string" and name ~= "" then
                map[basename(name):lower()] = basename(name)
            end
        end
    end
    return map
end

local function extractWithArchiver(zip_path, extract_file, license_files, stage_dir, font_id)
    local reader = Archiver.Reader:new()
    if not reader:open(zip_path) then
        return false, "libarchive 無法開啟 ZIP：" .. tostring(reader.err)
    end
    local target_exact = extract_file
    local target_base_lower = basename(extract_file):lower()
    local lic_want = buildLicenseWantMap(license_files)

    local font_entry_path = nil
    local lic_entries = {}
    local entry_count = 0
    local total_bytes = 0

    for entry in reader:iterate() do
        entry_count = entry_count + 1
        -- libarchive reports entry.size as int64 cdata, hence tonumber().
        total_bytes = total_bytes + (tonumber(entry.size) or 0)
        if entry_count > Downloader.MAX_ARCHIVE_ENTRIES then
            reader:close()
            return false, "壓縮包內檔案數量超過安全上限（" .. tostring(Downloader.MAX_ARCHIVE_ENTRIES) .. "）"
        end
        if total_bytes > Downloader.MAX_ARCHIVE_UNCOMPRESSED_BYTES then
            reader:close()
            return false, "壓縮包解壓後總容量超過安全上限"
        end

        if type(entry.path) == "string" and not Downloader.isSafeRelPath(entry.path) then
            reader:close()
            return false, "壓縮包內含不安全路徑：" .. entry.path
        end

        if entry.mode == "file" and type(entry.path) == "string" then
            local bname_lower = basename(entry.path):lower()
            if entry.path == target_exact then
                font_entry_path = entry.path
            elseif not font_entry_path and bname_lower == target_base_lower then
                font_entry_path = entry.path
            elseif lic_want[bname_lower] then
                lic_entries[lic_want[bname_lower]] = entry.path
            end
        end
    end

    if not font_entry_path then
        reader:close()
        return false, "壓縮包內找不到目標字型檔：" .. tostring(extract_file)
    end

    local stage_font_path = stage_dir .. "/" .. font_id .. ".font.stage"
    os.remove(stage_font_path)
    local ok_ext = reader:extractToPath(font_entry_path, stage_font_path)
    if not ok_ext then
        local err = reader.err
        reader:close()
        os.remove(stage_font_path)
        return false, "解壓目標字型失敗：" .. tostring(err)
    end

    local extracted_licenses = {}
    for canonical_name, entry_path in pairs(lic_entries) do
        if Downloader.isSafeFilename(canonical_name) then
            local stage_lic_path = stage_dir .. "/lic_" .. font_id .. "-" .. canonical_name
            os.remove(stage_lic_path)
            if reader:extractToPath(entry_path, stage_lic_path) then
                table.insert(extracted_licenses, {
                    name = canonical_name,
                    stage_path = stage_lic_path,
                })
            end
        end
    end
    reader:close()

    return true, stage_font_path, extracted_licenses
end

local function extractWithUnzip(zip_path, extract_file, license_files, stage_dir, font_id)
    local summary_out = readCommandOutput("unzip -Zt " .. shellQuote(zip_path) .. " 2>/dev/null")
    if type(summary_out) == "string" then
        local uncompressed_bytes = tonumber(summary_out:match("(%d+)%s+bytes%s+uncompressed"))
        if uncompressed_bytes and uncompressed_bytes > Downloader.MAX_ARCHIVE_UNCOMPRESSED_BYTES then
            return false, "壓縮包解壓後總容量超過安全上限"
        end
    end

    local list_out = readCommandOutput("unzip -Z1 " .. shellQuote(zip_path) .. " 2>/dev/null")
    if type(list_out) ~= "string" or list_out == "" then
        return false, "unzip 無法列出壓縮包內容"
    end
    local target_exact = extract_file
    local target_base_lower = basename(extract_file):lower()
    local lic_want = buildLicenseWantMap(license_files)

    local font_entry_path = nil
    local lic_entries = {}
    local entry_count = 0
    for line in list_out:gmatch("[^\r\n]+") do
        entry_count = entry_count + 1
        if entry_count > Downloader.MAX_ARCHIVE_ENTRIES then
            return false, "壓縮包內檔案數量超過安全上限（" .. tostring(Downloader.MAX_ARCHIVE_ENTRIES) .. "）"
        end
        if not Downloader.isSafeRelPath(line) then
            return false, "壓縮包內含不安全路徑：" .. line
        end
        local bname_lower = basename(line):lower()
        if line == target_exact then
            font_entry_path = line
        elseif not font_entry_path and bname_lower == target_base_lower then
            font_entry_path = line
        elseif lic_want[bname_lower] then
            lic_entries[lic_want[bname_lower]] = line
        end
    end

    if not font_entry_path then
        return false, "壓縮包內找不到目標字型檔：" .. tostring(extract_file)
    end

    local stage_font_path = stage_dir .. "/" .. font_id .. ".font.stage"
    os.remove(stage_font_path)
    local cmd = "unzip -p " .. shellQuote(zip_path) .. " " .. shellQuote(font_entry_path)
        .. " > " .. shellQuote(stage_font_path) .. " 2>/dev/null"
    local ok, status, code = os.execute(cmd)
    if not execSucceeded(ok, status, code) or not getFileSize(stage_font_path) then
        os.remove(stage_font_path)
        return false, "unzip 解壓目標字型失敗"
    end

    local extracted_licenses = {}
    for canonical_name, entry_path in pairs(lic_entries) do
        if Downloader.isSafeFilename(canonical_name) then
            local stage_lic_path = stage_dir .. "/lic_" .. font_id .. "-" .. canonical_name
            os.remove(stage_lic_path)
            local lcmd = "unzip -p " .. shellQuote(zip_path) .. " " .. shellQuote(entry_path)
                .. " > " .. shellQuote(stage_lic_path) .. " 2>/dev/null"
            local lok, lstatus, lcode = os.execute(lcmd)
            if execSucceeded(lok, lstatus, lcode) and getFileSize(stage_lic_path) then
                table.insert(extracted_licenses, {
                    name = canonical_name,
                    stage_path = stage_lic_path,
                })
            end
        end
    end

    return true, stage_font_path, extracted_licenses
end

function Downloader.extractFromZip(zip_path, extract_file, license_files, stage_dir, font_id)
    local ok, stage_font_path, extracted_licenses
    if Archiver and Archiver.Reader then
        ok, stage_font_path, extracted_licenses = extractWithArchiver(zip_path, extract_file, license_files, stage_dir, font_id)
        if not ok then
            logger.warn("tcfontman: ffi/archiver extract failed:", stage_font_path)
        end
    end
    if not ok and Downloader.hasUnzip() then
        ok, stage_font_path, extracted_licenses = extractWithUnzip(zip_path, extract_file, license_files, stage_dir, font_id)
    end
    if not ok then
        return false, stage_font_path or "裝置缺少可用的 ZIP 解壓工具（ffi/archiver 與 unzip 皆不可用）"
    end
    local valid, magic_err = Downloader.isValidFontBinary(stage_font_path)
    if not valid then
        os.remove(stage_font_path)
        for _, lic in ipairs(extracted_licenses or {}) do
            os.remove(lic.stage_path)
        end
        return false, magic_err
    end
    return true, stage_font_path, extracted_licenses
end

local function copyFileChunked(src, dst)
    local in_fh, in_err = io.open(src, "rb")
    if not in_fh then
        return false, "無法讀取來源檔：" .. tostring(in_err)
    end
    local out_fh, out_err = io.open(dst, "wb")
    if not out_fh then
        in_fh:close()
        return false, "無法寫入目標檔：" .. tostring(out_err)
    end
    while true do
        local chunk = in_fh:read(CHUNK_SIZE)
        if not chunk then
            break
        end
        local ok_w, w_err = out_fh:write(chunk)
        if not ok_w then
            in_fh:close()
            out_fh:close()
            os.remove(dst)
            return false, "寫入目標檔失敗：" .. tostring(w_err)
        end
    end
    in_fh:close()
    local ok_flush, flush_err = out_fh:flush()
    local ok_close, close_err = out_fh:close()
    if not (ok_flush and ok_close) then
        os.remove(dst)
        return false, "寫入目標檔失敗（可能空間不足）：" .. tostring(flush_err or close_err)
    end

    local src_sz = getFileSize(src)
    local dst_sz = getFileSize(dst)
    if not src_sz or not dst_sz or src_sz ~= dst_sz then
        os.remove(dst)
        return false, "複製後檔案大小不一致"
    end
    return true
end

function Downloader.moveFile(src, dst)
    local ok_rn = os.rename(src, dst)
    if ok_rn then
        return true
    end
    -- Try copy-then-rename only within fallback; cross-filesystem moves copy chunked.
    local tmp_dst = dst .. ".writing"
    local ok_cp, cp_err = copyFileChunked(src, tmp_dst)
    if not ok_cp then
        os.remove(tmp_dst)
        return false, cp_err
    end
    local ok_mv = os.rename(tmp_dst, dst)
    if not ok_mv then
        os.remove(dst)
        local ok_mv2, mv2_err = os.rename(tmp_dst, dst)
        if not ok_mv2 then
            os.remove(tmp_dst)
            return false, "移動目標檔失敗：" .. tostring(mv2_err or dst)
        end
    end
    os.remove(src)
    return true
end

function Downloader.cleanupJobTemp(cache_dir, font_id)
    if not cache_dir or not font_id or lfs.attributes(cache_dir, "mode") ~= "directory" then
        return
    end
    local prefix1 = font_id .. "."
    local prefix2 = "lic_" .. font_id .. "-"
    for entry in lfs.dir(cache_dir) do
        if entry:sub(1, #prefix1) == prefix1 or entry:sub(1, #prefix2) == prefix2 then
            os.remove(cache_dir .. "/" .. entry)
        end
    end
end

function Downloader.runInstallJob(job)
    local cache_dir = job.cache_dir
    local target_dir = job.target_dir
    local font_id = job.id
    local format = (job.format or "ttf"):lower()

    if not Downloader.isSafeFilename(job.target_filename) then
        return { ok = false, err = "目標檔名不安全：" .. tostring(job.target_filename) }
    end

    if lfs.attributes(cache_dir, "mode") ~= "directory" then
        local ok_mk, mk_err = util.makePath(cache_dir)
        if not ok_mk then
            return { ok = false, err = "無法建立暫存目錄：" .. tostring(mk_err or cache_dir) }
        end
    end

    Downloader.cleanupJobTemp(cache_dir, font_id)

    local dl_ext = format == "zip" and ".zip.tmp" or ("." .. format .. ".tmp")
    local dl_tmp = cache_dir .. "/" .. font_id .. dl_ext
    local pid_file = job.pid_file or (cache_dir .. "/" .. font_id .. ".pid")
    local status_file = job.status_file or (cache_dir .. "/" .. font_id .. ".status")
    local stage_font_path = nil
    local staged_licenses = {}

    local function cleanup()
        os.remove(dl_tmp)
        os.remove(pid_file)
        os.remove(status_file)
        if stage_font_path and stage_font_path ~= dl_tmp then
            os.remove(stage_font_path)
        end
        for _, lic in ipairs(staged_licenses) do
            os.remove(lic.stage_path)
        end
        Downloader.cleanupJobTemp(cache_dir, font_id)
    end

    -- 1. Stream download to temp file.
    local dl_ok, dl_info, used_mirror = Downloader.downloadToFile(job.url, dl_tmp, {
        user_agent = job.user_agent,
        mirror_prefix = job.mirror_prefix,
        mirror_always = job.mirror_always,
        expected_sha256 = job.sha256,
        max_bytes = job.download_size,
        pid_file = pid_file,
        status_file = status_file,
    })
    if not dl_ok then
        cleanup()
        return { ok = false, err = "下載失敗：" .. tostring(dl_info) }
    end

    -- 2. Verify downloaded size & SHA-256 (streaming).
    writeStatusFile(status_file, "verifying")
    local v_ok, dl_size_or_err, dl_sha = Downloader.verifyFile(dl_tmp, job.download_size, job.sha256)
    if not v_ok then
        cleanup()
        return { ok = false, err = tostring(dl_size_or_err) }
    end

    -- 3. Extract if ZIP, or validate direct font binary.
    if format == "zip" then
        writeStatusFile(status_file, "extracting")
        if type(job.extract_file) ~= "string" or job.extract_file == "" then
            cleanup()
            return { ok = false, err = "清單未指定 ZIP 解壓目標檔名（extract_file）" }
        end
        local ext_ok, ext_path_or_err, ext_lics = Downloader.extractFromZip(
            dl_tmp,
            job.extract_file,
            job.license_extract_files,
            cache_dir,
            font_id
        )
        if not ext_ok then
            cleanup()
            return { ok = false, err = tostring(ext_path_or_err) }
        end
        stage_font_path = ext_path_or_err
        staged_licenses = ext_lics or {}
        os.remove(dl_tmp)
    else
        local valid_ok, magic_err = Downloader.isValidFontBinary(dl_tmp)
        if not valid_ok then
            cleanup()
            return { ok = false, err = tostring(magic_err) }
        end
        stage_font_path = dl_tmp
    end

    -- 4. Move font into target directory.
    writeStatusFile(status_file, "installing")
    local final_font_path = target_dir .. "/" .. job.target_filename
    local mv_ok, mv_err = Downloader.moveFile(stage_font_path, final_font_path)
    if not mv_ok then
        cleanup()
        return { ok = false, err = "寫入目標字型目錄失敗：" .. tostring(mv_err) }
    end

    -- 5. Move extracted license files (if any) into state_dir/licenses/<id>/ to avoid cluttering fonts/.
    local saved_licenses = {}
    if #staged_licenses > 0 and job.license_dir then
        util.makePath(job.license_dir)
        for _, lic in ipairs(staged_licenses) do
            local dst = job.license_dir .. "/" .. lic.name
            if Downloader.moveFile(lic.stage_path, dst) then
                table.insert(saved_licenses, dst)
            end
        end
    end

    local final_size = getFileSize(final_font_path)
    cleanup()

    return {
        ok = true,
        method = dl_info,
        used_mirror = used_mirror == true,
        filepath = final_font_path,
        target_filename = job.target_filename,
        size = final_size or dl_size_or_err,
        sha256 = dl_sha,
        license_files = saved_licenses,
    }
end

function Downloader.fetchText(url, cache_dir, max_bytes, opts)
    opts = opts or {}
    max_bytes = tonumber(max_bytes) or (1024 * 1024)
    if lfs.attributes(cache_dir, "mode") ~= "directory" then
        util.makePath(cache_dir)
    end
    local tmp_path = opts.tmp_path or (cache_dir .. "/catalog_fetch.tmp")
    local pid_file = opts.pid_file
    local status_file = opts.status_file
    os.remove(tmp_path)

    local ok, info = Downloader.downloadToFile(url, tmp_path, {
        connect_timeout = tonumber(opts.connect_timeout) or 15,
        max_time = tonumber(opts.max_time) or 60,
        max_bytes = max_bytes,
        user_agent = opts.user_agent,
        pid_file = pid_file,
        status_file = status_file,
    })
    if not ok then
        os.remove(tmp_path)
        if pid_file then os.remove(pid_file) end
        if status_file then os.remove(status_file) end
        return nil, tostring(info)
    end
    local sz = getFileSize(tmp_path)
    if not sz or sz == 0 then
        os.remove(tmp_path)
        if pid_file then os.remove(pid_file) end
        if status_file then os.remove(status_file) end
        return nil, "遠端回應內容為空"
    end
    if sz > max_bytes then
        os.remove(tmp_path)
        if pid_file then os.remove(pid_file) end
        if status_file then os.remove(status_file) end
        return nil, "遠端清單檔案過大（超過 " .. tostring(max_bytes) .. " bytes）"
    end
    local fh, open_err = io.open(tmp_path, "rb")
    if not fh then
        os.remove(tmp_path)
        if pid_file then os.remove(pid_file) end
        if status_file then os.remove(status_file) end
        return nil, tostring(open_err)
    end
    local text = fh:read("*a")
    fh:close()
    os.remove(tmp_path)
    if pid_file then os.remove(pid_file) end
    if status_file then os.remove(status_file) end
    return text
end

return Downloader
