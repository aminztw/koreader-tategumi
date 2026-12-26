-- 專屬命名空間載入器：將 require("kaijuan.*") 映射至外掛目錄，避免與其他外掛撞名
local Loader = {}

local plugin_root = nil
local installed_searcher = nil

local function normalizeDir(dir)
    if type(dir) ~= "string" or dir == "" then
        return "."
    end
    return (dir:gsub("[/\\]+$", ""))
end

local function makeSearcher()
    return function(modname)
        if type(modname) ~= "string" then
            return nil
        end
        local sub = modname:match("^kaijuan%.(.+)$")
        if not sub or not plugin_root then
            return nil
        end
        local rel = sub:gsub("%.", "/")
        local path = plugin_root .. "/" .. rel .. ".lua"
        local chunk, err = loadfile(path)
        if chunk then
            return chunk
        end
        return "\n\tno file '" .. path .. "'" .. (err and (" (" .. tostring(err) .. ")") or "")
    end
end

function Loader.getRoot()
    return plugin_root
end

function Loader.install(dir)
    plugin_root = normalizeDir(dir)
    local searchers = package.searchers or package.loaders
    if not installed_searcher then
        installed_searcher = makeSearcher()
        table.insert(searchers, 2, installed_searcher)
    else
        local found = false
        for __, fn in ipairs(searchers) do
            if fn == installed_searcher then
                found = true
                break
            end
        end
        if not found then
            table.insert(searchers, 2, installed_searcher)
        end
    end
    return Loader
end

return Loader
