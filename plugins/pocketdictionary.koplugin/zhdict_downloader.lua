--[[--
Low-memory streaming downloader, subprocess PID cleanup, disk-space pre-check,
and HTTP error classification for pocketdictionary.koplugin.

Inspired by tcfontman.koplugin/downloader.lua:
- Tool fallback chain: curl (HTTPS-capable) -> GNU wget -> LuaSec.
- Explicitly skips BusyBox wget (often lacks TLS 1.2/1.3 on Kindle / Kobo).
- Size-capped streaming sink & curl --max-filesize runaway protection.
- External child PID tracking for orphan-free cancellation.
- Precise HTTP status / timeout / TLS error classification & retry gating.
- write+flush+close checked I/O (catches ENOSPC on flush/close).
- Graceful df -Pk / df -k free space introspection.
- Zero hard KOReader UI requires so standalone LuaJIT tests run directly.
--]]--

local Downloader = {}

Downloader.DEFAULT_MAX_DOWNLOAD_BYTES = 512 * 1024 * 1024
Downloader.DEFAULT_MAX_TEXT_BYTES = 2 * 1024 * 1024
Downloader.DEFAULT_MAX_REDIRECTS = 10
Downloader.DEFAULT_BLOCK_TIMEOUT = 20
Downloader.DEFAULT_TOTAL_TIMEOUT = 600
Downloader.DEFAULT_TEXT_BLOCK_TIMEOUT = 15
Downloader.DEFAULT_TEXT_TOTAL_TIMEOUT = 30
Downloader.DEFAULT_USER_AGENT = "PocketDictionary-KOReader/1.0"

local FLUSH_INTERVAL_BYTES = 262144

local cached_has_curl = nil
local cached_has_gnu_wget = nil

local function logWarn(...)
    local ok_log, logger = pcall(require, "logger")
    if ok_log and logger and type(logger.warn) == "function" then
        pcall(logger.warn, ...)
    end
end

local function resolveLfs(explicit)
    if explicit ~= nil then
        return explicit
    end
    local ok_kr, kr_lfs = pcall(require, "libs/libkoreader-lfs")
    if ok_kr and kr_lfs then
        return kr_lfs
    end
    local ok_lfs, lfs_mod = pcall(require, "lfs")
    if ok_lfs and lfs_mod then
        return lfs_mod
    end
    return nil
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
    if type(path) ~= "string" or path == "" then
        return nil
    end
    local fh = io.open(path, "rb")
    if not fh then
        return nil
    end
    local data = fh:read(max_bytes or 4096)
    fh:close()
    return data
end

local function getFileSize(path, lfs_mod)
    if type(path) ~= "string" or path == "" then
        return nil
    end
    local lfs = resolveLfs(lfs_mod)
    if lfs and type(lfs.attributes) == "function" then
        local ok, attr = pcall(lfs.attributes, path)
        if ok and type(attr) == "table" and attr.mode == "file" then
            return tonumber(attr.size)
        end
    end
    local fh = io.open(path, "rb")
    if not fh then
        return nil
    end
    local sz = fh:seek("end")
    fh:close()
    return tonumber(sz)
end

local function isDirectory(path, lfs_mod)
    if type(path) ~= "string" or path == "" then
        return false
    end
    local lfs = resolveLfs(lfs_mod)
    if lfs and type(lfs.attributes) == "function" then
        local ok, mode = pcall(lfs.attributes, path, "mode")
        return ok and mode == "directory"
    end
    return false
end

--- Handles both Lua 5.1/LuaJIT waitpid numeric status and Lua 5.2+ (ok, "exit", code).
function Downloader.getExecExitCode(ok, status, code)
    if type(code) == "number" then
        return code
    end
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

function Downloader.execSucceeded(ok, status, code)
    return Downloader.getExecExitCode(ok, status, code) == 0
end

function Downloader.shellQuote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
end

--- Returns false for definitive client HTTP 4xx errors (except 408 timeout and 429 rate limit).
function Downloader.isRetryableHttpCode(http_code)
    local code = tonumber(http_code)
    if code and code >= 400 and code < 500 and code ~= 408 and code ~= 429 then
        return false
    end
    return true
end

function Downloader.computeMaxBytes(opts, is_file)
    local explicit = opts and tonumber(opts.max_bytes)
    if explicit and explicit > 0 then
        return explicit
    end
    if is_file then
        local expected = opts and tonumber(opts.expected_size)
        if expected and expected > 0 then
            return math.max(expected * 2 + 10 * 1024 * 1024, expected + 20 * 1024 * 1024)
        end
        return Downloader.DEFAULT_MAX_DOWNLOAD_BYTES
    end
    return Downloader.DEFAULT_MAX_TEXT_BYTES
end

function Downloader.resolveRedirectUrl(base_url, location)
    if type(location) ~= "string" or location == "" then
        return nil
    end
    location = location:match("^%s*(.-)%s*$") or ""
    if location == "" then
        return nil
    end
    if location:match("^https?://") then
        return location
    end
    local scheme, authority = base_url:match("^(https?)://([^/]+)")
    if not scheme or not authority then
        return nil
    end
    if location:sub(1, 2) == "//" then
        return scheme .. ":" .. location
    elseif location:sub(1, 1) == "/" then
        return scheme .. "://" .. authority .. location
    end
    local base_dir = base_url:match("^(https?://[^?#]*/)") or (scheme .. "://" .. authority .. "/")
    return base_dir .. location
end

function Downloader.lookupHeaderCaseInsensitive(headers, target_lower)
    if type(headers) ~= "table" then
        return nil
    end
    for k, v in pairs(headers) do
        if type(k) == "string" and k:lower() == target_lower then
            return v
        end
    end
    return nil
end

function Downloader.resetToolCache()
    cached_has_curl = nil
    cached_has_gnu_wget = nil
end

function Downloader.hasCurl()
    if cached_has_curl ~= nil then
        return cached_has_curl
    end
    local out = readCommandOutput("curl --version 2>/dev/null")
    if type(out) == "string" and out:find("^curl ") then
        if out:find("Protocols:[^\n]*https") or out:find("https") then
            cached_has_curl = true
            return true
        end
    end
    cached_has_curl = false
    return false
end

function Downloader.hasGnuWget()
    if cached_has_gnu_wget ~= nil then
        return cached_has_gnu_wget
    end
    local out = readCommandOutput("wget --version 2>/dev/null")
    -- Explicitly skip BusyBox wget, which often lacks TLS 1.2/1.3 on Kindle / Kobo.
    cached_has_gnu_wget = type(out) == "string" and out:find("GNU Wget", 1, true) ~= nil
    return cached_has_gnu_wget
end

function Downloader.writeStatusFile(status_file, phase)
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

function Downloader.readStatusFile(status_file)
    if type(status_file) ~= "string" or status_file == "" then
        return nil
    end
    local raw = readSmallFile(status_file, 128)
    if type(raw) ~= "string" then
        return nil
    end
    local trimmed = raw:gsub("^%s+", ""):gsub("%s+$", "")
    if trimmed == "" then
        return nil
    end
    return trimmed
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

--- Parses POSIX `df -Pk` or BusyBox `df -k` output and returns available bytes, or nil.
function Downloader.parseDfOutput(out)
    if type(out) ~= "string" or out == "" then
        return nil
    end
    local lines = {}
    for line in out:gmatch("[^\r\n]+") do
        lines[#lines + 1] = line
    end
    if #lines < 2 then
        return nil
    end

    local function splitCols(line)
        local cols = {}
        for col in line:gmatch("%S+") do
            cols[#cols + 1] = col
        end
        return cols
    end

    local prev_wrapped = false
    for i = 2, #lines do
        local cols = splitCols(lines[i])
        if #cols >= 6 then
            local avail_kb = tonumber(cols[4])
            if avail_kb and avail_kb >= 0 then
                return avail_kb * 1024
            end
            prev_wrapped = false
        elseif prev_wrapped and #cols >= 5 then
            local avail_kb = tonumber(cols[3])
            if avail_kb and avail_kb >= 0 then
                return avail_kb * 1024
            end
            prev_wrapped = false
        elseif #cols == 1 then
            prev_wrapped = true
        else
            prev_wrapped = false
        end
    end
    return nil
end

--- Queries available disk space in bytes on the deepest existing ancestor directory.
--- Returns nil when unavailable (never blocks downloads on unsupported environments).
function Downloader.getFreeSpaceBytes(dir, lfs_mod)
    if type(dir) ~= "string" or dir == "" then
        return nil
    end
    local lfs = resolveLfs(lfs_mod)
    if not lfs or type(lfs.attributes) ~= "function" then
        return nil
    end
    local cur = dir:gsub("[/\\]+$", "")
    if cur == "" then
        cur = "/"
    end
    while cur and cur ~= "" do
        if isDirectory(cur, lfs) then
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

    local quoted = Downloader.shellQuote(cur)
    local out = readCommandOutput("df -Pk " .. quoted .. " 2>/dev/null")
    local bytes = Downloader.parseDfOutput(out)
    if bytes ~= nil then
        return bytes
    end
    local fallback = readCommandOutput("df -k " .. quoted .. " 2>/dev/null")
    return Downloader.parseDfOutput(fallback)
end

local function isValidScheme(url, allow_http)
    if type(url) ~= "string" or url == "" then
        return false, "invalid_url"
    end
    if url:sub(1, 8) == "https://" then
        return true, nil
    end
    if allow_http and url:sub(1, 7) == "http://" then
        return true, nil
    end
    return false, "insecure_url"
end

local function classifyCurlFailure(exit_code, http_code, err_raw)
    local err_lower = (err_raw or ""):lower()
    if exit_code == 63 or err_lower:find("maximum file size", 1, true) then
        return "download_too_large", false
    end
    if exit_code == 23 then
        return "write_failed", false
    end
    if exit_code == 47 then
        return "too_many_redirects", false
    end
    if http_code and http_code >= 400 then
        return "http_" .. tostring(http_code), Downloader.isRetryableHttpCode(http_code)
    end
    if exit_code == 28 then
        return "timeout", true
    end
    if exit_code == 35 or exit_code == 51 or exit_code == 58 or exit_code == 60
        or exit_code == 77 or exit_code == 83 or exit_code == 90 or exit_code == 91 then
        return "tls_error", true
    end
    return "network_error", true
end

local function headWithCurl(url, opts)
    local allow_http = opts.allow_http == true
    local connect_timeout = tonumber(opts.block_timeout or opts.connect_timeout) or 8
    local max_time = tonumber(opts.total_timeout or opts.max_time) or 12
    local max_redirects = tonumber(opts.max_redirects) or Downloader.DEFAULT_MAX_REDIRECTS
    local ua = opts.user_agent or Downloader.DEFAULT_USER_AGENT
    local proto_flag = allow_http and "" or "--proto =https --proto-redir =https"

    local cmd = table.concat({
        "curl -sSL -I",
        proto_flag,
        "--connect-timeout", tostring(connect_timeout),
        "--max-time", tostring(max_time),
        "--max-redirs", tostring(max_redirects),
        "--user-agent", Downloader.shellQuote(ua),
        Downloader.shellQuote(url),
        "2>/dev/null",
    }, " ")
    local out = readCommandOutput(cmd)
    if type(out) ~= "string" or out == "" then
        return false, "network_error", 0, {}, true
    end

    local status = nil
    for code_str in out:gmatch("HTTP/[%d%.]+%s+(%d%d%d)") do
        status = tonumber(code_str)
    end
    if not status then
        return false, "network_error", 0, {}, true
    end
    if status < 200 or status >= 300 then
        return false, "http_" .. tostring(status), status, {}, Downloader.isRetryableHttpCode(status)
    end

    local last_len = nil
    for len_str in out:gmatch("[Cc][Oo][Nn][Tt][Ee][Nn][Tt]%-[Ll][Ee][Nn][Gg][Tt][Hh]:%s*(%d+)") do
        local n = tonumber(len_str)
        if n and n > 0 then
            last_len = n
        end
    end
    local headers = {}
    if last_len then
        headers["content-length"] = tostring(last_len)
    end
    return true, "", status, headers, false
end

local function downloadWithCurl(url, dest_path, opts)
    local allow_http = opts.allow_http == true
    local connect_timeout = tonumber(opts.block_timeout or opts.connect_timeout) or Downloader.DEFAULT_BLOCK_TIMEOUT
    local max_time = tonumber(opts.total_timeout or opts.max_time) or Downloader.DEFAULT_TOTAL_TIMEOUT
    local max_redirects = tonumber(opts.max_redirects) or Downloader.DEFAULT_MAX_REDIRECTS
    local ua = opts.user_agent or Downloader.DEFAULT_USER_AGENT
    local limit = Downloader.computeMaxBytes(opts, true)
    local code_file = dest_path .. ".code"
    local err_file = dest_path .. ".err"
    local pid_file = opts.pid_file

    os.remove(dest_path)
    os.remove(code_file)
    os.remove(err_file)
    if pid_file then
        os.remove(pid_file)
    end

    local pid_prefix = pid_file and ("echo $$ > " .. Downloader.shellQuote(pid_file) .. "; exec ") or ""
    local proto_flag = allow_http and "" or "--proto =https --proto-redir =https"
    local parts = {
        "curl -fSL",
    }
    if proto_flag ~= "" then
        parts[#parts + 1] = proto_flag
    end
    parts[#parts + 1] = "--connect-timeout"
    parts[#parts + 1] = tostring(connect_timeout)
    parts[#parts + 1] = "--max-time"
    parts[#parts + 1] = tostring(max_time)
    parts[#parts + 1] = "--retry 2"
    parts[#parts + 1] = "--retry-delay 2"
    parts[#parts + 1] = "--max-redirs"
    parts[#parts + 1] = tostring(max_redirects)
    parts[#parts + 1] = "--max-filesize"
    parts[#parts + 1] = tostring(limit)
    parts[#parts + 1] = "--user-agent"
    parts[#parts + 1] = Downloader.shellQuote(ua)
    parts[#parts + 1] = "-o"
    parts[#parts + 1] = Downloader.shellQuote(dest_path)
    parts[#parts + 1] = "-w '%{http_code}'"
    parts[#parts + 1] = Downloader.shellQuote(url)
    parts[#parts + 1] = ">"
    parts[#parts + 1] = Downloader.shellQuote(code_file)
    parts[#parts + 1] = "2>"
    parts[#parts + 1] = Downloader.shellQuote(err_file)

    local cmd = pid_prefix .. table.concat(parts, " ")
    local ok, status, code = os.execute(cmd)
    local exit_code = Downloader.getExecExitCode(ok, status, code)
    local http_raw = readSmallFile(code_file, 32)
    local http_code = tonumber((http_raw or ""):match("(%d%d%d)")) or 0
    local err_raw = readSmallFile(err_file, 1024)

    os.remove(code_file)
    os.remove(err_file)
    if pid_file then
        os.remove(pid_file)
    end

    if exit_code == 0 then
        local sz = getFileSize(dest_path)
        if sz and sz > limit then
            os.remove(dest_path)
            return false, "download_too_large", http_code, {}, false
        end
        if sz and sz > 0 then
            return true, sz, http_code, {}, false
        end
        os.remove(dest_path)
        return false, "empty_response", http_code, {}, true
    end

    os.remove(dest_path)
    local err_code, retryable = classifyCurlFailure(exit_code, http_code, err_raw)
    return false, err_code, http_code, {}, retryable
end

local function downloadWithWget(url, dest_path, opts)
    local timeout = tonumber(opts.block_timeout or opts.connect_timeout) or 30
    local max_redirects = tonumber(opts.max_redirects) or Downloader.DEFAULT_MAX_REDIRECTS
    local ua = opts.user_agent or Downloader.DEFAULT_USER_AGENT
    local limit = Downloader.computeMaxBytes(opts, true)
    local err_file = dest_path .. ".err"
    local pid_file = opts.pid_file

    os.remove(dest_path)
    os.remove(err_file)
    if pid_file then
        os.remove(pid_file)
    end

    local pid_prefix = pid_file and ("echo $$ > " .. Downloader.shellQuote(pid_file) .. "; exec ") or ""
    -- Use -nv instead of -q so HTTP status codes like "ERROR 404:" are preserved in err_file.
    local cmd = pid_prefix .. table.concat({
        "wget -nv",
        "--timeout=" .. tostring(timeout),
        "--tries=2",
        "--max-redirect=" .. tostring(max_redirects),
        "--user-agent=" .. Downloader.shellQuote(ua),
        "-O", Downloader.shellQuote(dest_path),
        Downloader.shellQuote(url),
        "2>", Downloader.shellQuote(err_file),
    }, " ")

    local ok, status, code = os.execute(cmd)
    local exit_code = Downloader.getExecExitCode(ok, status, code)
    local err_raw = readSmallFile(err_file, 1024)
    local http_code = tonumber((err_raw or ""):match("ERROR (%d%d%d):"))
        or tonumber((err_raw or ""):match("(%d%d%d) ")) or 0

    os.remove(err_file)
    if pid_file then
        os.remove(pid_file)
    end

    if exit_code == 0 then
        local sz = getFileSize(dest_path)
        if sz and sz > limit then
            os.remove(dest_path)
            return false, "download_too_large", http_code, {}, false
        end
        if sz and sz > 0 then
            return true, sz, http_code, {}, false
        end
        os.remove(dest_path)
        return false, "empty_response", http_code, {}, true
    end

    os.remove(dest_path)
    if http_code >= 400 then
        return false, "http_" .. tostring(http_code), http_code, {}, Downloader.isRetryableHttpCode(http_code)
    end
    local err_lower = (err_raw or ""):lower()
    if err_lower:find("timed out", 1, true) then
        return false, "timeout", http_code, {}, true
    end
    if err_lower:find("certificate", 1, true) or err_lower:find("ssl", 1, true) or err_lower:find("tls", 1, true) then
        return false, "tls_error", http_code, {}, true
    end
    return false, "network_error", http_code, {}, true
end

local function downloadWithLuaSec(url, opts)
    local allow_http = opts.allow_http == true
    local max_redirects = tonumber(opts.max_redirects) or Downloader.DEFAULT_MAX_REDIRECTS
    local method = (type(opts.method) == "string" and opts.method ~= "") and opts.method or "GET"
    local dest_path = (method ~= "HEAD") and opts.dest_path or nil
    local on_progress = type(opts.on_progress) == "function" and opts.on_progress or nil
    local ua = opts.user_agent or Downloader.DEFAULT_USER_AGENT
    local limit = Downloader.computeMaxBytes(opts, dest_path ~= nil)

    local ok_ltn12, ltn12 = pcall(require, "ltn12")
    if not ok_ltn12 or not ltn12 then
        return false, "network_unavailable", 0, {}, false
    end

    local ok_su, socketutil = pcall(require, "socketutil")
    local has_su = ok_su and socketutil and type(socketutil.set_timeout) == "function"
    local timeout_code = has_su and socketutil.TIMEOUT_CODE or nil
    local sink_timeout_code = has_su and socketutil.SINK_TIMEOUT_CODE or nil
    local ssl_handshake_code = has_su and socketutil.SSL_HANDSHAKE_CODE or nil

    local function setTimeout()
        if has_su then
            local block_t = opts.block_timeout or opts.connect_timeout
                or (dest_path and (socketutil.LARGE_BLOCK_TIMEOUT or Downloader.DEFAULT_BLOCK_TIMEOUT)
                    or Downloader.DEFAULT_TEXT_BLOCK_TIMEOUT)
            local total_t = opts.total_timeout or opts.max_time
                or (dest_path and (socketutil.LARGE_TOTAL_TIMEOUT or Downloader.DEFAULT_TOTAL_TIMEOUT)
                    or Downloader.DEFAULT_TEXT_TOTAL_TIMEOUT)
            pcall(socketutil.set_timeout, socketutil, block_t, total_t)
        end
    end
    local function resetTimeout()
        if has_su and type(socketutil.reset_timeout) == "function" then
            pcall(socketutil.reset_timeout, socketutil)
        end
    end

    local current_url = url
    for _ = 0, max_redirects do
        local scheme_ok, scheme_err = isValidScheme(current_url, allow_http)
        if not scheme_ok then
            return false, scheme_err, 0, {}, false
        end

        local is_https = current_url:sub(1, 8) == "https://"
        local client
        if is_https then
            local ok_https, https = pcall(require, "ssl.https")
            if not ok_https or not https or type(https.request) ~= "function" then
                return false, "https_unavailable", 0, {}, false
            end
            client = https
        else
            local ok_http, http = pcall(require, "socket.http")
            if not ok_http or not http or type(http.request) ~= "function" then
                return false, "http_unavailable", 0, {}, false
            end
            client = http
        end

        local chunks = {}
        local dst_fh = nil
        local downloaded = 0
        local last_flush_bytes = 0
        local last_report_bytes = 0
        local last_report_time = 0
        local cancelled = false
        local too_large = false
        local write_err = nil
        local expected_size = tonumber(opts.expected_size) or 0

        local sink
        if method == "HEAD" then
            sink = nil
        elseif dest_path then
            local open_err
            dst_fh, open_err = io.open(dest_path, "wb")
            if not dst_fh then
                return false, tostring(open_err or "write_failed"), 0, {}, false
            end
            sink = function(chunk, err)
                if chunk == nil then
                    if err then
                        write_err = tostring(err)
                    end
                    return 1
                end
                if chunk == "" then
                    return 1
                end
                downloaded = downloaded + #chunk
                if downloaded > limit then
                    too_large = true
                    return nil, "download_too_large"
                end
                local ok_w, w_err = dst_fh:write(chunk)
                if not ok_w then
                    write_err = tostring(w_err or "write_failed")
                    return nil, write_err
                end
                if (downloaded - last_flush_bytes) >= FLUSH_INTERVAL_BYTES then
                    last_flush_bytes = downloaded
                    local ok_f, f_err = dst_fh:flush()
                    if ok_f == false then
                        write_err = tostring(f_err or "write_failed")
                        return nil, write_err
                    end
                end
                if on_progress then
                    local now = os.time()
                    if (downloaded - last_report_bytes) >= FLUSH_INTERVAL_BYTES or (now - last_report_time) >= 1 then
                        last_report_bytes = downloaded
                        last_report_time = now
                        local cont = on_progress(downloaded, expected_size)
                        if cont == false then
                            cancelled = true
                            return nil, "cancelled"
                        end
                    end
                end
                return 1
            end
        else
            sink = function(chunk, err)
                if chunk == nil then
                    if err then
                        write_err = tostring(err)
                    end
                    return 1
                end
                if chunk == "" then
                    return 1
                end
                downloaded = downloaded + #chunk
                if downloaded > limit then
                    too_large = true
                    return nil, "download_too_large"
                end
                chunks[#chunks + 1] = chunk
                return 1
            end
        end

        local req = {
            url = current_url,
            method = method,
            headers = {
                ["User-Agent"] = ua,
                ["Accept"] = dest_path and "*/*" or "application/json",
            },
            sink = sink,
            redirect = false,
        }
        if is_https then
            req.protocol = "any"
            req.options = "all"
        end

        setTimeout()
        local ok_call, res, code, resp_headers = pcall(client.request, req)
        resetTimeout()

        local flush_close_err = nil
        if dst_fh then
            local ok_f, f_err = dst_fh:flush()
            local ok_c, c_err = dst_fh:close()
            dst_fh = nil
            if ok_f == false or ok_c == false then
                flush_close_err = tostring(f_err or c_err or "write_failed")
            end
        end

        if cancelled then
            if dest_path then
                os.remove(dest_path)
            end
            return false, "cancelled", 0, {}, false
        end
        if too_large then
            if dest_path then
                os.remove(dest_path)
            end
            return false, "download_too_large", 0, {}, false
        end
        if write_err or flush_close_err then
            if dest_path then
                os.remove(dest_path)
            end
            return false, "write_failed", 0, {}, false
        end
        if not ok_call then
            if dest_path then
                os.remove(dest_path)
            end
            return false, tostring(res or "network_error"), 0, {}, true
        end

        if timeout_code and code == timeout_code or (sink_timeout_code and code == sink_timeout_code) then
            if dest_path then
                os.remove(dest_path)
            end
            return false, "timeout", 0, {}, true
        end
        if ssl_handshake_code and code == ssl_handshake_code then
            if dest_path then
                os.remove(dest_path)
            end
            return false, "tls_error", 0, {}, true
        end

        local status = tonumber(code)
        if status == 301 or status == 302 or status == 303 or status == 307 or status == 308 then
            if dest_path then
                os.remove(dest_path)
            end
            local location = Downloader.lookupHeaderCaseInsensitive(resp_headers, "location")
            local next_url = Downloader.resolveRedirectUrl(current_url, location)
            if not next_url then
                return false, "invalid_redirect", status, resp_headers, false
            end
            current_url = next_url
        elseif not res or not status then
            if dest_path then
                os.remove(dest_path)
            end
            local err_str = tostring(code or "network_error")
            local lower = err_str:lower()
            if lower:find("timeout", 1, true) then
                return false, "timeout", 0, {}, true
            end
            if lower:find("ssl", 1, true) or lower:find("tls", 1, true) or lower:find("handshake", 1, true) then
                return false, "tls_error", 0, {}, true
            end
            return false, err_str, 0, {}, true
        elseif status < 200 or status >= 300 then
            if dest_path then
                os.remove(dest_path)
            end
            return false, "http_" .. tostring(status), status, resp_headers, Downloader.isRetryableHttpCode(status)
        else
            if method == "HEAD" then
                return true, "", status, resp_headers, false
            end
            if dest_path then
                local sz = getFileSize(dest_path) or downloaded
                if sz == 0 then
                    os.remove(dest_path)
                    return false, "empty_response", status, resp_headers, true
                end
                if on_progress then
                    local total = tonumber(Downloader.lookupHeaderCaseInsensitive(resp_headers, "content-length"))
                        or expected_size
                    on_progress(downloaded, total)
                end
                return true, downloaded, status, resp_headers, false
            end
            return true, table.concat(chunks), status, resp_headers, false
        end
    end

    if dest_path then
        os.remove(dest_path)
    end
    return false, "too_many_redirects", 0, {}, false
end

--- Unified HTTP/HTTPS request helper.
--- Preserves DictMgr.httpRequest return contract: ok, body_or_bytes_or_err, status, headers
function Downloader.httpRequest(url, opts)
    opts = opts or {}
    local allow_http = opts.allow_http == true
    local scheme_ok, scheme_err = isValidScheme(url, allow_http)
    if not scheme_ok then
        return false, scheme_err
    end

    local method = (type(opts.method) == "string" and opts.method ~= "") and opts.method or "GET"
    local dest_path = (method ~= "HEAD") and opts.dest_path or nil
    local on_progress = type(opts.on_progress) == "function" and opts.on_progress or nil

    local use_curl = opts.has_curl
    if use_curl == nil then
        use_curl = Downloader.hasCurl()
    end
    local use_wget = opts.has_wget
    if use_wget == nil then
        use_wget = (not use_curl) and Downloader.hasGnuWget() or false
    end

    local curl_impl = opts.curl_fn or downloadWithCurl
    local wget_impl = opts.wget_fn or downloadWithWget
    local luasec_impl = opts.luasec_fn or downloadWithLuaSec

    -- Callers requiring live Lua chunk callbacks run directly on LuaSec.
    if on_progress then
        local ok, res, status, headers = luasec_impl(url, opts)
        return ok, res, status, headers
    end

    -- HEAD requests: try curl first, fall back to LuaSec.
    if method == "HEAD" then
        if use_curl then
            local ok, res, status, headers, retryable = headWithCurl(url, opts)
            if ok then
                return true, res, status, headers
            end
            if retryable == false then
                return false, res, status, headers
            end
            logWarn("zhdict_downloader: curl HEAD failed, falling back to LuaSec:", res)
        end
        local ok, res, status, headers = luasec_impl(url, opts)
        return ok, res, status, headers
    end

    -- File download: curl -> GNU wget -> LuaSec.
    if dest_path then
        if use_curl then
            local ok, res, status, headers, retryable = curl_impl(url, dest_path, opts)
            if ok then
                return true, res, status, headers
            end
            if retryable == false then
                return false, res, status, headers
            end
            logWarn("zhdict_downloader: curl failed, falling back to LuaSec:", res)
        elseif use_wget then
            local ok, res, status, headers, retryable = wget_impl(url, dest_path, opts)
            if ok then
                return true, res, status, headers
            end
            if retryable == false then
                return false, res, status, headers
            end
            logWarn("zhdict_downloader: wget failed, falling back to LuaSec:", res)
        end
        local ok, res, status, headers = luasec_impl(url, opts)
        return ok, res, status, headers
    end

    -- In-memory GET (e.g., manifest JSON): use tmp_path with curl/wget only when caller supplies a writable path.
    local tmp_path = opts.tmp_path
    if type(tmp_path) == "string" and tmp_path ~= "" and (use_curl or use_wget) then
        local file_opts = {}
        for k, v in pairs(opts) do
            file_opts[k] = v
        end
        file_opts.max_bytes = Downloader.computeMaxBytes(opts, false)
        local impl = use_curl and curl_impl or wget_impl
        local ok, res, status, headers, retryable = impl(url, tmp_path, file_opts)
        if ok then
            local fh = io.open(tmp_path, "rb")
            local body = fh and fh:read("*a") or nil
            if fh then
                fh:close()
            end
            os.remove(tmp_path)
            if body ~= nil then
                if #body > file_opts.max_bytes then
                    return false, "download_too_large", status, headers
                end
                return true, body, status, headers
            end
            logWarn("zhdict_downloader: failed reading tmp_path, falling back to LuaSec")
        else
            os.remove(tmp_path)
            if retryable == false then
                return false, res, status, headers
            end
            logWarn("zhdict_downloader: text fetch via external tool failed, falling back to LuaSec:", res)
        end
    end

    local ok, res, status, headers = luasec_impl(url, opts)
    return ok, res, status, headers
end

return Downloader
