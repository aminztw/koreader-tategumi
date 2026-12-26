-- 使用者自訂 OPDS 書庫管理與動態註冊
local Settings = require("kaijuan.settings.settings")
local Sources = require("kaijuan.api.sources")
local OpdsSource = require("kaijuan.api.opds")
local StringUtil = require("kaijuan.util.stringutil")

local Libraries = {}

local registered_ids = {}

function Libraries.sourceId(library)
    return "library_" .. library.id
end

local function newId(existing)
    local taken = {}
    for __, lib in ipairs(existing) do
        taken[lib.id] = true
    end
    local id
    repeat
        id = string.format("%x%04x", os.time(), math.random(0, 0xFFFF))
    until not taken[id]
    return id
end

function Libraries.register()
    local current = {}
    for __, lib in ipairs(Settings:getLibraries()) do
        local source_id = Libraries.sourceId(lib)
        current[source_id] = true
        Sources.registerDynamic(source_id, OpdsSource.new(source_id, lib))
    end
    for source_id in pairs(registered_ids) do
        if not current[source_id] then
            Sources.unregisterDynamic(source_id)
        end
    end
    registered_ids = current
end

function Libraries.add(found, login, custom_name)
    local libs = Settings:getLibraries()
    local name = StringUtil.trim(custom_name or "")
    local library = {
        id = newId(libs),
        name = name ~= "" and name or found.name,
        url = found.url,
        kind = found.kind or OpdsSource.OPDS,
        search_url = found.search_url,
        username = (login and login.username) or "",
        password = (login and login.password) or "",
    }
    table.insert(libs, library)
    local ok, err = Settings:setLibraries(libs)
    if not ok then
        return nil, err
    end
    Libraries.register()
    local enabled = Settings:getEnabledSources()
    table.insert(enabled, Libraries.sourceId(library))
    Settings:setEnabledSources(enabled)
    return library, nil
end

function Libraries.remove(id)
    local libs = {}
    for __, lib in ipairs(Settings:getLibraries()) do
        if lib.id ~= id then
            table.insert(libs, lib)
        end
    end
    local ok, err = Settings:setLibraries(libs)
    if not ok then
        return nil, err
    end
    Libraries.register()
    local source_id = Libraries.sourceId({ id = id })
    local enabled = {}
    for __, sid in ipairs(Settings:getEnabledSources()) do
        if sid ~= source_id then
            table.insert(enabled, sid)
        end
    end
    Settings:setEnabledSources(enabled)
    return true, nil
end

return Libraries
