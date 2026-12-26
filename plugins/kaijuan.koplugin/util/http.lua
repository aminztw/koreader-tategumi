-- HTTP 請求與下載工具：優先使用系統 curl（透過暫存 config 檔傳遞驗證與 header），無 curl 時降級 KOReader HTTP
local StringUtil = require("kaijuan.util.stringutil")
local FileCheck = require("kaijuan.util.filecheck")

local Http = {}

Http.USER_AGENT = "kaijuan.koplugin/0.1 (KOReader; https://github.com/aminztw/kaijuan.koplugin)"
Http.DEFAULT_TIMEOUT = 20

local custom_handler = nil
local custom_download_handler = nil
local has_curl_cached = nil

function Http.setHandler(fn)
    custom_handler = fn
end

function Http.setDownloadHandler(fn)
    custom_download_handler = fn
end

local function shellQuote(str)
    return "'" .. tostring(str):gsub("'", "'\\''") .. "'"
end

local function curlConfigEscape(str)
    return tostring(str):gsub("\\", "\\\\"):gsub('"', '\\"'):gsub("[\r\n]", "")
end

local function hasCurl()
    if has_curl_cached ~= nil then
        return has_curl_cached
    end
    local ok = os.execute("command -v curl >/dev/null 2>&1")
    has_curl_cached = (ok == 0 or ok == true)
    return has_curl_cached
end

local function writeCurlConfig(url, opts, output_path)
    local cfg_path = os.tmpname()
    local f, err = io.open(cfg_path, "wb")
    if not f then
        return nil, err or "無法建立暫存設定檔"
    end
    local timeout = opts.timeout or Http.DEFAULT_TIMEOUT
    f:write('url = "', curlConfigEscape(url), '"\n')
    f:write('user-agent = "', curlConfigEscape(opts.user_agent or Http.USER_AGENT), '"\n')
    f:write("location\n")
    f:write("max-redirs = 5\n")
    f:write("silent\n")
    f:write("show-error\n")
    f:write(string.format("connect-timeout = %d\n", math.min(timeout, 20)))
    f:write(string.format("max-time = %d\n", timeout))
    if output_path then
        f:write('output = "', curlConfigEscape(output_path), '"\n')
    end
    if opts.auth and StringUtil.assertValidString(opts.auth.username) then
        f:write('user = "', curlConfigEscape(opts.auth.username .. ":" .. (opts.auth.password or "")), '"\n')
        f:write("anyauth\n")
    end
    if type(opts.headers) == "table" then
        for k, v in pairs(opts.headers) do
            f:write('header = "', curlConfigEscape(k .. ": " .. v), '"\n')
        end
    end
    f:close()
    return cfg_path
end

-- 透過 PID 檔安全終止背景 curl 子程序，並清除暫存 PID 檔
function Http.killPidFile(pid_file)
    if type(pid_file) ~= "string" or pid_file == "" then
        return
    end
    local f = io.open(pid_file, "rb")
    if f then
        local content = f:read(64) or ""
        f:close()
        local pid = content:match("(%d+)")
        if pid then
            os.execute("kill -TERM " .. pid .. " 2>/dev/null")
        end
    end
    os.remove(pid_file)
end

local function requestWithCurl(url, opts, output_path)
    local body_file = output_path or os.tmpname()
    local cfg_path, cfg_err = writeCurlConfig(url, opts, body_file)
    if not cfg_path then
        if not output_path then
            os.remove(body_file)
        end
        return nil, cfg_err, nil, url
    end

    local curl_cmd = string.format(
        "curl -K %s -w %s 2>/dev/null",
        shellQuote(cfg_path),
        shellQuote("\n%{http_code}\t%{url_effective}")
    )
    local pid_file = (type(opts.pid_file) == "string" and opts.pid_file ~= "") and opts.pid_file or nil
    local cmd = curl_cmd
    if pid_file then
        cmd = string.format(
            "(%s & pid=$!; echo $pid > %s; wait $pid)",
            curl_cmd,
            shellQuote(pid_file)
        )
    end
    local pipe = io.popen(cmd, "r")
    local meta = pipe and pipe:read("*a") or ""
    if pipe then
        pipe:close()
    end
    os.remove(cfg_path)
    if pid_file then
        os.remove(pid_file)
    end

    local code_str, final_url = meta:match("(%d%d%d)\t([^\r\n]*)")
    local status = tonumber(code_str)
    final_url = (final_url and final_url ~= "") and final_url or url

    if output_path then
        if not status then
            return nil, "無法連線至伺服器", nil, final_url
        end
        return true, nil, status, final_url
    end

    local f = io.open(body_file, "rb")
    local body = f and f:read("*a") or nil
    if f then
        f:close()
    end
    os.remove(body_file)

    if not status or status == 0 then
        return nil, "無法連線至伺服器", nil, final_url
    end
    return body or "", nil, status, final_url
end

local function requestWithKoreader(url, opts)
    local is_https = url:match("^https://") ~= nil
    local ok_lib, mod = pcall(require, is_https and "ssl.https" or "socket.http")
    local ok_ltn, ltn12 = pcall(require, "ltn12")
    if not ok_lib or not ok_ltn then
        return nil, "系統缺少 curl 且無法載入 KOReader HTTP 模組", nil, url
    end
    local chunks = {}
    local headers = { ["User-Agent"] = opts.user_agent or Http.USER_AGENT }
    if type(opts.headers) == "table" then
        for k, v in pairs(opts.headers) do
            headers[k] = v
        end
    end
    local res, status = mod.request {
        url = url,
        headers = headers,
        sink = ltn12.sink.table(chunks),
        redirect = true,
    }
    if not res then
        return nil, tostring(status or "連線失敗"), nil, url
    end
    return table.concat(chunks), nil, tonumber(status), url
end

-- 回傳 body, err, status, final_url
function Http.getBody(url, opts)
    opts = opts or {}
    if not StringUtil.isSafeUrl(url) then
        return nil, "無效的網址", nil, url
    end
    if custom_handler then
        return custom_handler(url, opts)
    end
    if hasCurl() then
        return requestWithCurl(url, opts, nil)
    end
    return requestWithKoreader(url, opts)
end

local function fileExists(path)
    local f = io.open(path, "rb")
    if f then
        f:close()
        return true
    end
    return false
end

local function fileSize(path)
    local f = io.open(path, "rb")
    if not f then
        return 0
    end
    local size = f:seek("end") or 0
    f:close()
    return size
end

-- 避免覆蓋已存在的同名檔案，加上 (2)、(3)...
local function uniqueDestPath(dest_path)
    if not fileExists(dest_path) then
        return dest_path
    end
    local base, ext = dest_path:match("^(.*)(%.[^./]+)$")
    if not base then
        base, ext = dest_path, ""
    end
    local n = 2
    while true do
        local candidate = string.format("%s (%d)%s", base, n, ext)
        if not fileExists(candidate) then
            return candidate
        end
        n = n + 1
    end
end

-- 下載到 dest_path.part，驗證檔案完整性與格式後再改名至最終路徑
-- 回傳 saved_path, err
function Http.download(url, dest_path, opts)
    opts = opts or {}
    if not StringUtil.isSafeUrl(url) then
        return nil, "無效的下載網址"
    end
    local part_path = (type(opts.part_path) == "string" and opts.part_path ~= "")
            and opts.part_path
        or (dest_path .. ".part")
    os.remove(part_path)

    local ok, err, status
    if custom_download_handler then
        ok, err, status = custom_download_handler(url, part_path, opts)
    elseif hasCurl() then
        ok, err, status = requestWithCurl(url, opts, part_path)
    else
        local body
        body, err, status = requestWithKoreader(url, opts)
        if body and (not status or status < 400) then
            local f, ferr = io.open(part_path, "wb")
            if not f then
                return nil, "無法寫入暫存檔：" .. tostring(ferr)
            end
            f:write(body)
            f:close()
            ok = true
        end
    end

    if not ok or (status and (status < 200 or status >= 300)) then
        os.remove(part_path)
        if status and status >= 400 then
            return nil, string.format("伺服器回應錯誤（HTTP %d）", status)
        end
        return nil, err or "下載失敗"
    end

    if fileSize(part_path) == 0 then
        os.remove(part_path)
        return nil, "下載的檔案是空的"
    end

    if opts.file_type then
        local problem, detail = FileCheck.problem(part_path, opts.file_type)
        if problem == "web page" then
            os.remove(part_path)
            return nil, "伺服器回傳了網頁而非電子書" .. (detail and ("（" .. detail .. "）") or "")
        elseif problem == "file type" then
            os.remove(part_path)
            return nil, string.format("下載檔案格式不符合 %s", opts.file_type:upper())
        end
    end

    if FileCheck.isCutOff(part_path) then
        os.remove(part_path)
        return nil, "檔案下載不完整，已自動取消儲存"
    end

    local final_path = uniqueDestPath(dest_path)
    local renamed, rerr = os.rename(part_path, final_path)
    if not renamed then
        os.remove(part_path)
        return nil, "無法儲存電子書檔案：" .. tostring(rerr)
    end
    return final_path, nil
end

return Http
