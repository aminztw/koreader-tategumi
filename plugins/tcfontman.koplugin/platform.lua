--[[--
Platform adaptation layer for tcfontman.koplugin.

Phase 1: Kindle (/mnt/us/fonts) & Kobo (/mnt/onboard/fonts).
Phase 2 ready: Android (/sdcard/fonts, e.g. HyRead Gaze Pro XC, BOOX).
--]]--

local DataStorage = require("datastorage")
local Device = require("device")
local FontList = require("fontlist")
local ffiUtil = require("ffi/util")
local lfs = require("libs/libkoreader-lfs")
local util = require("util")

local Platform = {
    MODE_SHARED = "shared",
    MODE_ISOLATED = "isolated",
}

local function stripTrailingSlash(path)
    if not path or path == "" then
        return path
    end
    local cleaned = path:gsub("[/\\]+$", "")
    if cleaned == "" then
        return "/"
    end
    return cleaned
end

local function normalizePath(path)
    if not path or path == "" then
        return nil
    end
    local real = ffiUtil.realpath(path)
    if real then
        return stripTrailingSlash(real)
    end
    -- Resolve the deepest existing parent prefix so not-yet-created subdirectories
    -- can still be compared accurately against KOReader's scanned font roots.
    local cleaned = stripTrailingSlash(path)
    local suffix = {}
    local cur = cleaned
    while cur and cur ~= "" and cur ~= "/" do
        local parent, leaf = cur:match("^(.*)/([^/]+)$")
        if not leaf then
            break
        end
        if parent == "" then
            parent = "/"
        end
        table.insert(suffix, 1, leaf)
        local parent_real = ffiUtil.realpath(parent)
        if parent_real then
            local joined = stripTrailingSlash(parent_real)
            for _, seg in ipairs(suffix) do
                if joined == "/" then
                    joined = "/" .. seg
                else
                    joined = joined .. "/" .. seg
                end
            end
            return stripTrailingSlash(joined)
        end
        cur = parent
    end
    return cleaned
end

local function appendUniquePath(list, seen, raw_path)
    if not raw_path or raw_path == "" then
        return
    end
    local trimmed = raw_path:gsub("^%s+", ""):gsub("%s+$", "")
    if trimmed == "" then
        return
    end
    local norm = normalizePath(trimmed)
    if norm and not seen[norm] then
        seen[norm] = true
        table.insert(list, norm)
    end
end

function Platform.detect()
    if Device:isKindle() then
        return {
            id = "kindle",
            label = "Kindle",
            shared_dir = "/mnt/us/fonts",
            shared_supported = true,
            default_mode = Platform.MODE_SHARED,
            shared_note = "Kindle 原生系統主要在 AZW3 / KFX 書籍支援自訂字型（不支援舊版 MOBI 與 .ttc）。KOReader 啟動腳本已內建掃描 /mnt/us/fonts，可與原生系統共用單一字型檔。",
            post_install_note = "重啟 KOReader 後即可於字型選單使用；Kindle 原生系統（AZW3 / KFX）亦會讀取 /mnt/us/fonts/。",
        }
    elseif Device:isKobo() then
        return {
            id = "kobo",
            label = "Kobo",
            shared_dir = "/mnt/onboard/fonts",
            shared_supported = true,
            default_mode = Platform.MODE_SHARED,
            shared_note = "Kobo 原生系統（Nickel）讀取 /mnt/onboard/fonts/，多字重需遵循 FontName-Regular / Medium 命名慣例。KOReader 啟動腳本已內建掃描此目錄。",
            post_install_note = "重啟 KOReader 後即可於 KOReader 使用；若要讓 Kobo 原生書櫃（Nickel）建立字型索引，請將裝置完整重開機。",
        }
    elseif Device:isAndroid() then
        local home = Device.home_dir or "/sdcard"
        local shared = stripTrailingSlash(home) .. "/fonts"
        return {
            id = "android",
            label = "Android（HyRead / BOOX 等）",
            shared_dir = shared,
            shared_supported = true,
            default_mode = Platform.MODE_ISOLATED,
            shared_note = "Android 共用目錄（/sdcard/fonts/）可與 HyRead Gaze Pro XC 原生書櫃及文石 BOOX NeoReader 共用，KOReader 亦會自動掃描。Android 11+ 請先在系統設定開啟 KOReader 的「所有檔案存取權限」。",
            post_install_note = "請重新啟動 KOReader 以載入新字型（共用模式同步供原生書櫃讀取）。",
        }
    else
        return {
            id = "generic",
            label = "其他 / 桌面模擬器",
            shared_dir = nil,
            shared_supported = false,
            default_mode = Platform.MODE_ISOLATED,
            shared_note = "目前平台未設定原生系統共用字型目錄，建議使用 KOReader 專用隔離模式。",
            post_install_note = "重啟 KOReader 後即可於字型選單使用新字型。",
        }
    end
end

function Platform.getIsolatedDir()
    return stripTrailingSlash(DataStorage:getDataDir()) .. "/fonts/tc_downloader"
end

function Platform.getCacheDir()
    return stripTrailingSlash(DataStorage:getDataDir()) .. "/cache/tcfontman"
end

function Platform.getStateDir()
    return stripTrailingSlash(DataStorage:getDataDir()) .. "/settings/tcfontman"
end

function Platform.normalizeMode(mode, info)
    info = info or Platform.detect()
    if mode == Platform.MODE_SHARED and info.shared_supported and info.shared_dir then
        return Platform.MODE_SHARED
    end
    return Platform.MODE_ISOLATED
end

function Platform.getTargetDir(mode, info)
    info = info or Platform.detect()
    local effective_mode = Platform.normalizeMode(mode, info)
    if effective_mode == Platform.MODE_SHARED then
        return info.shared_dir
    end
    return Platform.getIsolatedDir()
end

function Platform.getScannedFontRoots()
    local roots = {}
    local seen = {}

    if FontList and FontList.fontdir then
        appendUniquePath(roots, seen, FontList.fontdir)
    end
    -- Also include DataStorage/fonts in case KOReader was launched with a different CWD.
    appendUniquePath(roots, seen, stripTrailingSlash(DataStorage:getDataDir()) .. "/fonts")

    local ok_fs, FontSettings = pcall(require, "ui/elements/font_settings")
    if ok_fs and FontSettings and type(FontSettings.getPath) == "function" then
        local ok_path, fs_paths = pcall(function() return FontSettings:getPath() end)
        if ok_path and type(fs_paths) == "string" then
            for dir in fs_paths:gmatch("[^;]+") do
                appendUniquePath(roots, seen, dir)
            end
        end
    end

    local ext_env = os.getenv("EXT_FONT_DIR")
    if type(ext_env) == "string" and ext_env ~= "" then
        for dir in ext_env:gmatch("[^;]+") do
            appendUniquePath(roots, seen, dir)
        end
    end

    return roots
end

function Platform.isDirScannedByKOReader(target_dir)
    local norm_target = normalizePath(target_dir)
    local roots = Platform.getScannedFontRoots()
    if not norm_target then
        return false, roots
    end
    for _, root in ipairs(roots) do
        if norm_target == root or norm_target:sub(1, #root + 1) == (root .. "/") then
            return true, roots
        end
    end
    return false, roots
end

function Platform.ensureWritableDir(dir)
    if not dir or dir == "" then
        return false, "目標目錄路徑為空"
    end
    local attr = lfs.attributes(dir)
    if attr and attr.mode ~= "directory" then
        return false, "目標路徑已存在但不是資料夾：" .. dir
    end
    if not attr then
        local ok, err = util.makePath(dir)
        if not ok then
            return false, "無法建立資料夾：" .. dir .. (err and ("（" .. tostring(err) .. "）") or "")
        end
    end
    local probe = stripTrailingSlash(dir) .. "/.tcfontman_write_test"
    local f, open_err = io.open(probe, "wb")
    if not f then
        return false, "無法寫入目標資料夾：" .. dir .. (open_err and ("（" .. tostring(open_err) .. "）") or "")
    end
    f:write("ok")
    f:close()
    os.remove(probe)
    return true
end

function Platform.formatModeLabel(mode, info)
    info = info or Platform.detect()
    local effective = Platform.normalizeMode(mode, info)
    if effective == Platform.MODE_SHARED then
        return "原生系統共用（" .. info.shared_dir .. "）"
    end
    return "KOReader 專用隔離（koreader/fonts/tc_downloader/）"
end

return Platform
