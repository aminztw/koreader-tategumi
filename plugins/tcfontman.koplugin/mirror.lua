--[[--
Optional HTTPS-only GitHub download mirror & connectivity probe for tcfontman.koplugin.

Inspired by storefront.koplugin's storefront_download_mirror.lua and
KindleFetch's find_working_url probe:
- Only HTTPS mirror prefixes are accepted.
- Only whitelisted GitHub hosts are eligible for mirroring.
- Downloads without a valid 64-hex SHA-256 hash are never mirrored by default,
  so a compromised mirror cannot silently tamper with font binaries.
- HTTP 4xx errors are not retried through a mirror.
--]]--

local Mirror = {}

Mirror.SETTING_PREFIX = "tcfontman_github_mirror"
Mirror.SETTING_ALWAYS = "tcfontman_github_mirror_always"
Mirror.PROBE_TEST_URL = "https://raw.githubusercontent.com/ButTaiwan/iansui/main/OFL.txt"

local MIRRORABLE_HOSTS = {
    ["github.com"] = true,
    ["codeload.github.com"] = true,
    ["raw.githubusercontent.com"] = true,
    ["objects.githubusercontent.com"] = true,
    ["release-assets.githubusercontent.com"] = true,
}

local function getSettings()
    if type(_G.G_reader_settings) == "table" then
        return _G.G_reader_settings
    end
    return nil
end

local function shellQuote(s)
    return "'" .. tostring(s):gsub("'", "'\\''") .. "'"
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

local function hasCurlHttps()
    local out = readCommandOutput("curl --version 2>/dev/null")
    if type(out) ~= "string" or not out:find("^curl ") then
        return false
    end
    return out:find("Protocols:[^\n]*https") ~= nil or out:find("https") ~= nil
end

--- Normalizes user input to "https://<host>[/path]/", or nil when invalid.
function Mirror.normalizePrefix(value)
    if type(value) ~= "string" then
        return nil
    end
    local prefix = value:gsub("^%s+", ""):gsub("%s+$", "")
    if prefix == "" then
        return nil
    end
    if prefix:find("%s") or prefix:find("[?#]") then
        return nil
    end
    if not prefix:match("^https://[^/]+") then
        return nil
    end
    if prefix:sub(-1) ~= "/" then
        prefix = prefix .. "/"
    end
    return prefix
end

function Mirror.getPrefix()
    local settings = getSettings()
    if not settings or type(settings.readSetting) ~= "function" then
        return nil
    end
    return Mirror.normalizePrefix(settings:readSetting(Mirror.SETTING_PREFIX))
end

--- Saves the mirror prefix. An empty value clears both prefix and "always" flag.
--- Changing the prefix resets the "always" flag so users re-confirm priority mode.
function Mirror.setPrefix(value)
    local settings = getSettings()
    if not settings or type(settings.saveSetting) ~= "function" then
        return false
    end
    local trimmed = type(value) == "string" and value:gsub("^%s+", ""):gsub("%s+$", "") or ""
    if trimmed == "" then
        if type(settings.delSetting) == "function" then
            settings:delSetting(Mirror.SETTING_PREFIX)
            settings:delSetting(Mirror.SETTING_ALWAYS)
        else
            settings:saveSetting(Mirror.SETTING_PREFIX, nil)
            settings:saveSetting(Mirror.SETTING_ALWAYS, nil)
        end
        if type(settings.flush) == "function" then
            pcall(settings.flush, settings)
        end
        return true
    end
    local prefix = Mirror.normalizePrefix(trimmed)
    if not prefix then
        return false
    end
    local current = (type(settings.readSetting) == "function") and settings:readSetting(Mirror.SETTING_PREFIX) or nil
    if current ~= prefix then
        if type(settings.delSetting) == "function" then
            settings:delSetting(Mirror.SETTING_ALWAYS)
        else
            settings:saveSetting(Mirror.SETTING_ALWAYS, nil)
        end
    end
    settings:saveSetting(Mirror.SETTING_PREFIX, prefix)
    if type(settings.flush) == "function" then
        pcall(settings.flush, settings)
    end
    return true
end

function Mirror.isAlwaysEnabled()
    local settings = getSettings()
    if not settings or type(settings.readSetting) ~= "function" then
        return false
    end
    return settings:readSetting(Mirror.SETTING_ALWAYS) == true
end

function Mirror.setAlwaysEnabled(enabled)
    local settings = getSettings()
    if not settings or type(settings.saveSetting) ~= "function" then
        return false
    end
    if enabled then
        settings:saveSetting(Mirror.SETTING_ALWAYS, true)
    else
        if type(settings.delSetting) == "function" then
            settings:delSetting(Mirror.SETTING_ALWAYS)
        else
            settings:saveSetting(Mirror.SETTING_ALWAYS, nil)
        end
    end
    if type(settings.flush) == "function" then
        pcall(settings.flush, settings)
    end
    return true
end

function Mirror.getDisplayName(prefix)
    local p = prefix ~= nil and Mirror.normalizePrefix(prefix) or Mirror.getPrefix()
    if not p then
        return nil
    end
    return p:match("^https://([^/]+)")
end

function Mirror.isMirrorable(url)
    if type(url) ~= "string" then
        return false
    end
    local host = url:match("^https://([^/:]+)")
    return host ~= nil and MIRRORABLE_HOSTS[host:lower()] == true
end

--- HTTP 4xx means the origin answered; retrying via a mirror will not help.
function Mirror.isRetryable(http_code)
    local code = tonumber(http_code)
    if code and code >= 400 and code < 500 then
        return false
    end
    return true
end

function Mirror.isValidSha256(hash)
    return type(hash) == "string" and #hash == 64 and hash:match("^%x+$") ~= nil
end

--- Returns the mirrored URL or nil if the URL/status/prefix is ineligible.
function Mirror.fallbackUrl(url, http_code, prefix)
    local resolved = prefix ~= nil and Mirror.normalizePrefix(prefix) or Mirror.getPrefix()
    if not resolved or not Mirror.isMirrorable(url) then
        return nil
    end
    if not Mirror.isRetryable(http_code) then
        return nil
    end
    return resolved .. url
end

--- Builds ordered download candidates: { { url = ..., is_mirror = bool }, ... }.
--- Mirror candidates are only added when prefix is valid HTTPS, target host is
--- whitelisted, and expected_sha256 is a valid 64-hex digest (unless explicitly overridden).
function Mirror.buildCandidates(url, opts)
    opts = opts or {}
    local candidates = {
        { url = url, is_mirror = false },
    }
    local raw_prefix = opts.mirror_prefix
    local prefix
    if raw_prefix ~= nil then
        prefix = Mirror.normalizePrefix(raw_prefix)
    else
        prefix = Mirror.getPrefix()
    end
    if not prefix or not Mirror.isMirrorable(url) then
        return candidates
    end
    local has_hash = Mirror.isValidSha256(opts.expected_sha256)
    if not has_hash and opts.allow_unhashed_mirror ~= true then
        return candidates
    end
    local always
    if opts.mirror_always ~= nil then
        always = opts.mirror_always == true
    else
        always = Mirror.isAlwaysEnabled()
    end
    local mirror_entry = { url = prefix .. url, is_mirror = true }
    local direct_entry = { url = url, is_mirror = false }
    if always then
        return { mirror_entry, direct_entry }
    end
    return { direct_entry, mirror_entry }
end

local function probeWithCurl(url, timeout, ua)
    local head_cmd = table.concat({
        "curl -sS -L -I",
        "-o /dev/null",
        "-w '%{http_code}'",
        "--connect-timeout", tostring(timeout),
        "--max-time", tostring(timeout),
        "--user-agent", shellQuote(ua),
        shellQuote(url),
        "2>/dev/null",
    }, " ")
    local out = readCommandOutput(head_cmd)
    local code = tonumber((out or ""):match("(%d%d%d)")) or 0
    -- Some mirrors/hosts disallow HEAD (405) or drop it; retry with a 1-byte ranged GET.
    if code == 0 or code == 405 then
        local get_cmd = table.concat({
            "curl -sS -L -r 0-0",
            "-o /dev/null",
            "-w '%{http_code}'",
            "--connect-timeout", tostring(timeout),
            "--max-time", tostring(timeout),
            "--user-agent", shellQuote(ua),
            shellQuote(url),
            "2>/dev/null",
        }, " ")
        local get_out = readCommandOutput(get_cmd)
        local get_code = tonumber((get_out or ""):match("(%d%d%d)")) or 0
        if get_code > 0 then
            code = get_code
        end
    end
    if code == 0 then
        return false, 0, "無法連線或逾時"
    end
    if code >= 500 then
        return false, code, "伺服器錯誤（HTTP " .. tostring(code) .. "）"
    end
    return true, code, nil
end

local function probeWithLuaSec(url, timeout, ua)
    local ok_su, socketutil = pcall(require, "socketutil")
    local ok_http, http = pcall(require, "socket.http")
    local ok_https, https = pcall(require, "ssl.https")
    if not ok_http then
        return false, 0, "缺少網路函式庫"
    end
    if ok_su and socketutil and socketutil.set_timeout then
        socketutil:set_timeout(timeout, timeout)
    end
    local function doReq()
        local is_https = url:match("^https://") ~= nil
        local mod = is_https and (ok_https and https) or http
        if not mod then
            return false, 0, "缺少 HTTPS 支援"
        end
        local req = {
            url = url,
            method = "HEAD",
            headers = {
                ["User-Agent"] = ua,
            },
            redirect = true,
        }
        if is_https then
            req.protocol = "any"
            req.options = "all"
        end
        local _, code, _, status = mod.request(req)
        local num = tonumber(code) or 0
        if num == 0 then
            return false, 0, tostring(status or code or "無法連線或逾時")
        end
        if num >= 500 then
            return false, num, "伺服器錯誤（HTTP " .. tostring(num) .. "）"
        end
        return true, num, nil
    end
    local ok_pcall, r_ok, r_code, r_err = pcall(doReq)
    if ok_su and socketutil and socketutil.reset_timeout then
        socketutil:reset_timeout()
    end
    if not ok_pcall then
        return false, 0, tostring(r_ok)
    end
    return r_ok, r_code, r_err
end

--- Quickly probes reachability of a URL (inspired by KindleFetch's find_working_url).
--- Treats HTTP 000 (connection/DNS/TLS/timeout) and 5xx as failures.
--- Returns: ok, http_code, err_msg
function Mirror.probeUrl(url, opts)
    opts = opts or {}
    if type(url) ~= "string" or not url:match("^https?://") then
        return false, 0, "無效的探測網址"
    end
    local timeout = tonumber(opts.timeout) or 8
    local ua = opts.user_agent or "KOReader-tcfontman"
    if hasCurlHttps() then
        return probeWithCurl(url, timeout, ua)
    end
    return probeWithLuaSec(url, timeout, ua)
end

return Mirror
