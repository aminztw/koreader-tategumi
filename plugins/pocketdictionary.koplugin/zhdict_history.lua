local History = {}
History.__index = History

local DEFAULT_SETTING_KEY = "zhdict_history"
local DEFAULT_MAX_ITEMS = 50

local function cloneArray(src)
    local out = {}
    if type(src) ~= "table" then
        return out
    end
    for i = 1, #src do
        if type(src[i]) == "string" and src[i] ~= "" then
            out[#out + 1] = src[i]
        end
    end
    return out
end

local function trimWord(word)
    if type(word) ~= "string" then
        return nil
    end
    local trimmed = word:match("^%s*(.-)%s*$")
    if not trimmed or trimmed == "" then
        return nil
    end
    return trimmed
end

function History:new(max_items, setting_key)
    local key = (type(setting_key) == "string" and setting_key ~= "") and setting_key or DEFAULT_SETTING_KEY
    local items = {}
    if G_reader_settings and G_reader_settings.readSetting then
        items = cloneArray(G_reader_settings:readSetting(key))
    end
    return setmetatable({
        setting_key = key,
        max_items = max_items or DEFAULT_MAX_ITEMS,
        items = items,
    }, self)
end

function History:save()
    if G_reader_settings and G_reader_settings.saveSetting then
        G_reader_settings:saveSetting(self.setting_key, cloneArray(self.items))
    end
end

function History:list()
    return cloneArray(self.items)
end

function History:contains(word)
    local trimmed = trimWord(word)
    if not trimmed then
        return false
    end
    for i = 1, #self.items do
        if self.items[i] == trimmed then
            return true
        end
    end
    return false
end

function History:add(word)
    local trimmed = trimWord(word)
    if not trimmed then
        return false
    end
    if self.items[1] == trimmed then
        return true
    end

    for i = #self.items, 1, -1 do
        if self.items[i] == trimmed then
            table.remove(self.items, i)
        end
    end

    table.insert(self.items, 1, trimmed)
    while #self.items > self.max_items do
        table.remove(self.items)
    end

    self:save()
    return true
end

function History:remove(word)
    local trimmed = trimWord(word)
    if not trimmed then
        return false
    end
    local removed = false
    for i = #self.items, 1, -1 do
        if self.items[i] == trimmed then
            table.remove(self.items, i)
            removed = true
        end
    end
    if removed then
        self:save()
    end
    return removed
end

function History:toggle(word)
    local trimmed = trimWord(word)
    if not trimmed then
        return false
    end
    if self:contains(trimmed) then
        self:remove(trimmed)
        return false
    end
    self:add(trimmed)
    return true
end

function History:clear()
    self.items = {}
    self:save()
end

return History
