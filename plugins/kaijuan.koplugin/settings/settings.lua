-- 開卷外掛偏好設定持久化模組
local LuaSettings = require("luasettings")
local DataStorage = require("datastorage")
local StringUtil = require("kaijuan.util.stringutil")

local Settings = {}

local DEFAULT_FILE_TYPES = { "epub", "mobi", "pdf", "txt" }
local DEFAULT_SOURCES = { "epubtw", "wikisource", "gutenberg", "archive" }

local instance = nil
local settings_path = nil

local function copyList(list)
    local out = {}
    if type(list) == "table" then
        for __, v in ipairs(list) do
            table.insert(out, v)
        end
    end
    return out
end

local function defaultDownloadDir()
    if G_reader_settings and G_reader_settings.readSetting then
        local home = G_reader_settings:readSetting("home_dir")
        if StringUtil.assertValidString(home) then
            return home
        end
    end
    if DataStorage and DataStorage.getDataDir then
        return DataStorage:getDataDir()
    end
    return "."
end

local function getStore()
    if not instance then
        settings_path = DataStorage:getSettingsDir() .. "/kaijuan_settings.lua"
        instance = LuaSettings:open(settings_path)
    end
    return instance
end

function Settings:reset()
    instance = nil
    settings_path = nil
end

function Settings:save()
    getStore():flush()
end

-- 繁簡顯示與 API 偏好："zh-hant" | "zh-hans" | "any"
function Settings:getScript()
    return getStore():readSetting("script") or "zh-hant"
end

function Settings:setScript(script)
    if script ~= "zh-hant" and script ~= "zh-hans" and script ~= "any" then
        script = "zh-hant"
    end
    getStore():saveSetting("script", script)
    self:save()
end

-- 是否啟用繁簡雙向關鍵字擴展搜尋
function Settings:getExpandZhSearch()
    local val = getStore():readSetting("expand_zh_search")
    if val == nil then
        return true
    end
    return val == true
end

function Settings:setExpandZhSearch(enabled)
    getStore():saveSetting("expand_zh_search", enabled == true)
    self:save()
end

-- 偏好的電子書格式順序
function Settings:getPreferredFileTypes()
    local saved = getStore():readSetting("file_types")
    if type(saved) == "table" and #saved > 0 then
        return copyList(saved)
    end
    return copyList(DEFAULT_FILE_TYPES)
end

function Settings:setPreferredFileTypes(file_types)
    if type(file_types) ~= "table" or #file_types == 0 then
        return false, "至少需保留一種電子書格式"
    end
    getStore():saveSetting("file_types", copyList(file_types))
    self:save()
    return true
end

-- 下載儲存資料夾
function Settings:getDefaultDownloadDir()
    return defaultDownloadDir()
end

function Settings:getDownloadDir()
    local dir = getStore():readSetting("download_dir")
    if StringUtil.assertValidString(dir) then
        return dir
    end
    return defaultDownloadDir()
end

function Settings:setDownloadDir(dir)
    if not StringUtil.assertValidString(dir) then
        return false, "資料夾路徑無效"
    end
    getStore():saveSetting("download_dir", dir)
    self:save()
    return true
end

function Settings:resetDownloadDir()
    getStore():saveSetting("download_dir", nil)
    self:save()
end

-- 是否已看過新手歡迎提示橫幅
function Settings:isWelcomeSeen()
    return getStore():readSetting("welcome_seen") == true
end

function Settings:setWelcomeSeen(seen)
    getStore():saveSetting("welcome_seen", seen == true)
    self:save()
end

-- 最近搜尋紀錄（最多保留 8 筆，最新在最前，自動去重）
local MAX_SEARCH_HISTORY = 8

function Settings:getSearchHistory()
    local saved = getStore():readSetting("search_history")
    if type(saved) ~= "table" then
        return {}
    end
    local out = {}
    for __, item in ipairs(saved) do
        if type(item) == "string" then
            local trimmed = StringUtil.trim(item)
            if trimmed ~= "" then
                table.insert(out, trimmed)
            end
        end
    end
    return out
end

function Settings:addSearchHistory(query)
    local trimmed = StringUtil.trim(query or "")
    if trimmed == "" then
        return
    end
    local history = {}
    table.insert(history, trimmed)
    for __, item in ipairs(self:getSearchHistory()) do
        if item ~= trimmed and #history < MAX_SEARCH_HISTORY then
            table.insert(history, item)
        end
    end
    getStore():saveSetting("search_history", history)
    self:save()
end

function Settings:clearSearchHistory()
    getStore():saveSetting("search_history", {})
    self:save()
end

-- 最近下載紀錄（最多保留 10 筆，最新在最前，依檔案路徑去重）
local MAX_RECENT_DOWNLOADS = 10

local function normalizeDownloadEntry(entry)
    return {
        title = entry.title or "",
        authors = entry.authors or "",
        path = entry.path,
        source = entry.source or "",
        downloaded_at = tonumber(entry.downloaded_at) or 0,
    }
end

function Settings:getRecentDownloads()
    local saved = getStore():readSetting("recent_downloads")
    if type(saved) ~= "table" then
        return {}
    end
    local out = {}
    for __, item in ipairs(saved) do
        if type(item) == "table" and StringUtil.trim(item.path or "") ~= "" then
            table.insert(out, normalizeDownloadEntry(item))
        end
    end
    return out
end

function Settings:addRecentDownload(entry)
    if type(entry) ~= "table" then
        return
    end
    local clean_path = StringUtil.trim(entry.path or "")
    if clean_path == "" then
        return
    end
    local list = {}
    table.insert(list, normalizeDownloadEntry({
        title = entry.title,
        authors = entry.authors,
        path = clean_path,
        source = entry.source,
        downloaded_at = tonumber(entry.downloaded_at) or os.time(),
    }))
    for __, item in ipairs(self:getRecentDownloads()) do
        if item.path ~= clean_path and #list < MAX_RECENT_DOWNLOADS then
            table.insert(list, item)
        end
    end
    getStore():saveSetting("recent_downloads", list)
    self:save()
end

function Settings:removeRecentDownload(path)
    if not StringUtil.assertValidString(path) then
        return
    end
    local list = {}
    for __, item in ipairs(self:getRecentDownloads()) do
        if item.path ~= path then
            table.insert(list, item)
        end
    end
    getStore():saveSetting("recent_downloads", list)
    self:save()
end

function Settings:clearRecentDownloads()
    getStore():saveSetting("recent_downloads", {})
    self:save()
end

-- 啟用搜尋的書源 ID 列表
function Settings:getEnabledSources()
    local saved = getStore():readSetting("enabled_sources")
    if type(saved) == "table" then
        return copyList(saved)
    end
    return copyList(DEFAULT_SOURCES)
end

function Settings:setEnabledSources(sources)
    if type(sources) ~= "table" then
        return false, "書源列表無效"
    end
    getStore():saveSetting("enabled_sources", copyList(sources))
    self:save()
    return true
end

-- 自訂 OPDS 書庫列表：{ { id, name, url, kind, search_url, username, password }, ... }
function Settings:getLibraries()
    local saved = getStore():readSetting("libraries")
    if type(saved) ~= "table" then
        return {}
    end
    local copy = {}
    for __, lib in ipairs(saved) do
        if type(lib) == "table" and StringUtil.assertValidString(lib.id) and StringUtil.assertValidString(lib.url) then
            table.insert(copy, {
                id = lib.id,
                name = lib.name or lib.url,
                url = lib.url,
                kind = lib.kind or "opds",
                search_url = lib.search_url,
                username = lib.username or "",
                password = lib.password or "",
            })
        end
    end
    return copy
end

function Settings:setLibraries(libraries)
    if type(libraries) ~= "table" then
        return false, "書庫列表無效"
    end
    getStore():saveSetting("libraries", libraries)
    self:save()
    return true
end

return Settings
