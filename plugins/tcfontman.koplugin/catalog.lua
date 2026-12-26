--[[--
Catalog and installed-state manager for tcfontman.koplugin.

Separates font metadata (fonts.json / optional remote catalog) from Lua code,
and persists local installation records in settings/tcfontman/installed.json.
--]]--

local JSON = require("json")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local util = require("util")

local Catalog = {}
Catalog.__index = Catalog

local FORBIDDEN_EXTS = {
    ttc = true,
    otc = true,
}

local function readFile(path)
    local f, err = io.open(path, "rb")
    if not f then
        return nil, err
    end
    local content = f:read("*a")
    f:close()
    return content
end

local function writeFileChecked(path, content)
    local f, open_err = io.open(path, "wb")
    if not f then
        return false, "無法寫入暫存檔：" .. tostring(open_err or path)
    end
    local ok_w, w_err = f:write(content)
    local ok_flush, flush_err = f:flush()
    local ok_close, close_err = f:close()
    if not (ok_w and ok_flush and ok_close) then
        os.remove(path)
        return false, "寫入檔案失敗：" .. tostring(w_err or flush_err or close_err or path)
    end
    return true
end

local function writeFileAtomic(path, content)
    local dir = path:match("^(.*)[/\\][^/\\]+$")
    if dir and dir ~= "" and lfs.attributes(dir, "mode") ~= "directory" then
        local ok_mk, mk_err = util.makePath(dir)
        if not ok_mk then
            return false, "無法建立狀態目錄：" .. tostring(mk_err or dir)
        end
    end
    local tmp_path = path .. ".writing"
    local ok_w, w_err = writeFileChecked(tmp_path, content)
    if not ok_w then
        return false, w_err
    end
    local ok_rn, rn_err = os.rename(tmp_path, path)
    if ok_rn then
        return true
    end
    -- Fallback for non-POSIX filesystems (e.g. FAT32) where rename refuses to overwrite.
    if lfs.attributes(path) then
        os.remove(path)
        local ok_rn2, rn_err2 = os.rename(tmp_path, path)
        if ok_rn2 then
            return true
        end
        rn_err = rn_err2 or rn_err
    end
    os.remove(tmp_path)
    return false, "無法更新檔案：" .. tostring(rn_err or path)
end

local function encodeJson(value)
    local ok, encoded = pcall(JSON.encode, value, { pretty = true })
    if ok and type(encoded) == "string" then
        return encoded
    end
    local ok2, encoded2 = pcall(JSON.encode, value)
    if ok2 and type(encoded2) == "string" then
        return encoded2
    end
    return nil, "JSON 編碼失敗"
end

local function isSafeFilename(name)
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

local function hasForbiddenExtension(name)
    if type(name) ~= "string" then
        return false
    end
    local ext = name:lower():match("%.([^%.]+)$")
    return ext ~= nil and FORBIDDEN_EXTS[ext] == true
end

local function validateCatalogTable(data)
    if type(data) ~= "table" then
        return false, "字型清單必須是 JSON 物件"
    end
    if type(data.fonts) ~= "table" or #data.fonts == 0 then
        return false, "字型清單缺少有效的 fonts 陣列"
    end
    for i, font in ipairs(data.fonts) do
        if type(font) ~= "table" then
            return false, "第 " .. i .. " 筆字型格式錯誤"
        end
        for _, field in ipairs({ "id", "name", "version", "format" }) do
            if type(font[field]) ~= "string" or font[field] == "" then
                return false, "第 " .. i .. " 筆字型缺少欄位：" .. field
            end
        end
        local fmt = font.format:lower()
        if FORBIDDEN_EXTS[fmt] then
            return false, "不支援 TTC/OTC 格式：" .. font.id
        end
        if type(font.font_format) == "string" and FORBIDDEN_EXTS[font.font_format:lower()] then
            return false, "不支援 TTC/OTC 格式：" .. font.id
        end
        if type(font.variants) == "table" and next(font.variants) ~= nil then
            for vkey, variant in pairs(font.variants) do
                if type(variant) ~= "table"
                    or type(variant.url) ~= "string" or variant.url == ""
                    or type(variant.target_filename) ~= "string" or variant.target_filename == "" then
                    return false, font.id .. " 的變體 " .. tostring(vkey) .. " 缺少 url 或 target_filename"
                end
                if not isSafeFilename(variant.target_filename) then
                    return false, font.id .. " 變體 " .. tostring(vkey) .. " 目標檔名不安全：" .. variant.target_filename
                end
                if hasForbiddenExtension(variant.target_filename) then
                    return false, font.id .. " 變體 " .. tostring(vkey) .. " 目標檔名為 TTC/OTC"
                end
            end
        else
            if type(font.url) ~= "string" or font.url == ""
                or type(font.target_filename) ~= "string" or font.target_filename == "" then
                return false, font.id .. " 缺少 url 或 target_filename"
            end
            if not isSafeFilename(font.target_filename) then
                return false, font.id .. " 目標檔名不安全：" .. font.target_filename
            end
            if hasForbiddenExtension(font.target_filename) then
                return false, font.id .. " 目標檔名為 TTC/OTC"
            end
        end
    end
    return true
end

function Catalog.new(plugin_dir, state_dir)
    local self = setmetatable({}, Catalog)
    self.plugin_dir = plugin_dir:gsub("[/\\]+$", "")
    self.state_dir = state_dir:gsub("[/\\]+$", "")
    self.bundled_path = self.plugin_dir .. "/fonts.json"
    self.remote_path = self.state_dir .. "/catalog_remote.json"
    self.installed_path = self.state_dir .. "/installed.json"
    return self
end

function Catalog:loadCatalogFromPath(path)
    local raw, read_err = readFile(path)
    if not raw then
        return nil, read_err
    end
    local ok, data = pcall(JSON.decode, raw)
    if not ok or type(data) ~= "table" then
        return nil, "無法解析 JSON：" .. tostring(data)
    end
    local valid, val_err = validateCatalogTable(data)
    if not valid then
        return nil, val_err
    end
    return data
end

function Catalog:loadCatalog()
    if util.fileExists(self.remote_path) then
        local remote_data, remote_err = self:loadCatalogFromPath(self.remote_path)
        if remote_data then
            return remote_data, "remote", nil
        end
        logger.warn("tcfontman: remote catalog invalid, falling back to bundled fonts.json:", remote_err)
    end
    local bundled_data, bundled_err = self:loadCatalogFromPath(self.bundled_path)
    if bundled_data then
        return bundled_data, "bundled", nil
    end
    return nil, "bundled", bundled_err or "無法讀取內建 fonts.json"
end

function Catalog:saveRemoteCatalog(raw_json_str)
    if type(raw_json_str) ~= "string" or raw_json_str == "" then
        return false, "遠端清單內容為空"
    end
    local ok, data = pcall(JSON.decode, raw_json_str)
    if not ok or type(data) ~= "table" then
        return false, "遠端清單並非合法 JSON"
    end
    local valid, val_err = validateCatalogTable(data)
    if not valid then
        return false, "遠端清單格式驗證失敗：" .. val_err
    end
    local ok_w, w_err = writeFileAtomic(self.remote_path, raw_json_str)
    if not ok_w then
        return false, w_err
    end
    return true, data
end

function Catalog:clearRemoteCatalog()
    if util.fileExists(self.remote_path) then
        local ok, err = os.remove(self.remote_path)
        if not ok then
            return false, tostring(err)
        end
    end
    return true
end

function Catalog:getVariantKeys(font)
    if type(font) ~= "table" or type(font.variants) ~= "table" then
        return {}
    end
    local keys = {}
    local seen = {}
    -- Prefer default_variant first, then TW/TC when present, then any remaining variants alphabetically.
    if font.default_variant and font.variants[font.default_variant] then
        table.insert(keys, font.default_variant)
        seen[font.default_variant] = true
    end
    for _, preferred in ipairs({ "TW", "TC" }) do
        if font.variants[preferred] and not seen[preferred] then
            table.insert(keys, preferred)
            seen[preferred] = true
        end
    end
    local extras = {}
    for k in pairs(font.variants) do
        if not seen[k] then
            table.insert(extras, k)
        end
    end
    table.sort(extras)
    for _, k in ipairs(extras) do
        table.insert(keys, k)
    end
    return keys
end

function Catalog:resolveFontTarget(font, variant_key)
    local chosen_variant = nil
    local v = nil
    if type(font.variants) == "table" and next(font.variants) ~= nil then
        local keys = self:getVariantKeys(font)
        if variant_key and font.variants[variant_key] then
            chosen_variant = variant_key
        elseif font.default_variant and font.variants[font.default_variant] then
            chosen_variant = font.default_variant
        else
            chosen_variant = keys[1]
        end
        v = font.variants[chosen_variant]
    end

    local function pick(field, fallback)
        if v and v[field] ~= nil then
            return v[field]
        end
        if font[field] ~= nil then
            return font[field]
        end
        return fallback
    end

    return {
        id = font.id,
        name = font.name,
        category = font.category or "未分類",
        repo = font.repo or "",
        homepage = font.homepage or "",
        license = font.license or "SIL OFL 1.1",
        version = pick("version"),
        format = (pick("format", "ttf") or "ttf"):lower(),
        font_format = (pick("font_format", pick("format", "ttf")) or "ttf"):lower(),
        variant = chosen_variant,
        variant_label = v and (v.label or chosen_variant) or nil,
        url = pick("url"),
        download_size = pick("download_size"),
        installed_size = pick("installed_size", pick("download_size")),
        sha256 = pick("sha256"),
        extract_file = pick("extract_file"),
        license_extract_files = pick("license_extract_files", {}),
        target_filename = pick("target_filename"),
        description = font.description or "",
        warnings = font.warnings or {},
        conflict_platforms = font.conflict_platforms or {},
        conflict_warning = font.conflict_warning,
        release_archive_url = v and v.release_archive_url or nil,
        release_archive_extract_file = v and v.release_archive_extract_file or nil,
    }
end

function Catalog:loadInstalled()
    if not util.fileExists(self.installed_path) then
        return { schema_version = 1, items = {} }
    end
    local raw, read_err = readFile(self.installed_path)
    if not raw then
        logger.warn("tcfontman: failed to read installed.json:", read_err)
        return { schema_version = 1, items = {} }
    end
    local ok, data = pcall(JSON.decode, raw)
    if not ok or type(data) ~= "table" then
        logger.warn("tcfontman: corrupt installed.json, resetting in-memory view:", data)
        return { schema_version = 1, items = {} }
    end
    if type(data.items) ~= "table" then
        data.items = {}
    end
    return data
end

function Catalog:saveInstalled(state)
    local payload = {
        schema_version = 1,
        items = (state and type(state.items) == "table") and state.items or {},
    }
    local encoded, enc_err = encodeJson(payload)
    if not encoded then
        return false, enc_err
    end
    return writeFileAtomic(self.installed_path, encoded)
end

function Catalog:isInstalledOnDisk(record)
    return record ~= nil and type(record.filepath) == "string" and util.fileExists(record.filepath)
end

function Catalog:findExistingVariantFile(font, variant_key, target_dir)
    if type(target_dir) ~= "string" or target_dir == "" then
        return nil
    end
    local spec = self:resolveFontTarget(font, variant_key)
    if not spec or type(spec.target_filename) ~= "string" or spec.target_filename == "" then
        return nil
    end
    local path = target_dir:gsub("[/\\]+$", "") .. "/" .. spec.target_filename
    local attr = lfs.attributes(path)
    local exists = (attr and attr.mode == "file") or util.fileExists(path)
    if not exists then
        return nil
    end
    return {
        id = font.id,
        name = font.name,
        variant = spec.variant,
        target_filename = spec.target_filename,
        filepath = path,
        size = attr and tonumber(attr.size) or nil,
        external = true,
    }
end

function Catalog:findExistingOnDisk(font, target_dir)
    if type(target_dir) ~= "string" or target_dir == "" then
        return nil
    end
    local variant_keys = self:getVariantKeys(font)
    if #variant_keys > 0 then
        for _, vkey in ipairs(variant_keys) do
            local existing = self:findExistingVariantFile(font, vkey, target_dir)
            if existing then
                return existing
            end
        end
        return nil
    end
    return self:findExistingVariantFile(font, nil, target_dir)
end

function Catalog:getFontStatus(font, installed_state, target_dir)
    local items = installed_state and installed_state.items or {}
    local record = items[font.id]
    if not record then
        local existing = self:findExistingOnDisk(font, target_dir)
        if existing then
            return "external", existing
        end
        return "not_installed", nil
    end
    if not self:isInstalledOnDisk(record) then
        return "missing_file", record
    end
    if record.version ~= font.version then
        return "update_available", record
    end
    return "installed", record
end

function Catalog.hasConflictOnPlatform(spec_or_font, platform_id)
    if not spec_or_font or not platform_id then
        return false
    end
    local platforms = spec_or_font.conflict_platforms
    if type(platforms) ~= "table" then
        return false
    end
    for _, pid in ipairs(platforms) do
        if pid == platform_id then
            return true
        end
    end
    return false
end

return Catalog
