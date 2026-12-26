-- 書源註冊表：內建合法中文書源 + 動態註冊的自訂 OPDS 書庫
local EpubTw = require("kaijuan.api.epubtw")
local Wikisource = require("kaijuan.api.wikisource")
local Gutenberg = require("kaijuan.api.gutenberg")
local Archive = require("kaijuan.api.archive")

local BUILTIN_ORDER = { "epubtw", "wikisource", "gutenberg", "archive" }

local Sources = {
    builtin = {
        epubtw = EpubTw,
        wikisource = Wikisource,
        gutenberg = Gutenberg,
        archive = Archive,
    },
    dynamic = {},
    dynamic_order = {},
}

function Sources.get(id)
    return Sources.dynamic[id] or Sources.builtin[id]
end

function Sources.allIds()
    local ids = {}
    for __, id in ipairs(BUILTIN_ORDER) do
        table.insert(ids, id)
    end
    for __, id in ipairs(Sources.dynamic_order) do
        table.insert(ids, id)
    end
    return ids
end

function Sources.registerDynamic(id, source)
    if not Sources.dynamic[id] then
        table.insert(Sources.dynamic_order, id)
    end
    Sources.dynamic[id] = source
end

function Sources.unregisterDynamic(id)
    Sources.dynamic[id] = nil
    for i, existing in ipairs(Sources.dynamic_order) do
        if existing == id then
            table.remove(Sources.dynamic_order, i)
            break
        end
    end
end

function Sources.clearDynamic()
    Sources.dynamic = {}
    Sources.dynamic_order = {}
end

return Sources
