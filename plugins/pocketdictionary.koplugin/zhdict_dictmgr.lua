local DictMgr = {}
DictMgr.__index = DictMgr

DictMgr.COPIED_MOEDICT_SUBDIR = "zhdict_moedict"
DictMgr.OFFICIAL_MANIFEST_URL =
    "https://github.com/aminztw/pocketdictionary.koplugin/releases/download/dicts-latest/dicts-manifest.json"
DictMgr.OFFICIAL_RELEASE_PAGE_URL =
    "https://github.com/aminztw/pocketdictionary.koplugin/releases/tag/dicts-latest"
DictMgr.MANIFEST_CACHE_TTL = 600
DictMgr.USAGE_INSTRUCTIONS_FILE = "MOE_USAGE_INSTRUCTIONS.odt"
DictMgr.BOOX_NATIVE_DICT_DIR = "/storage/emulated/0/dicts"
DictMgr.HYREAD_NATIVE_DICT_DIR = "/storage/emulated/0/Dict"
DictMgr.KOBO_CUSTOM_DICT_DIR = "/mnt/onboard/.kobo/custom-dict"
DictMgr.KOBO_DEFAULT_FILENAME = "dicthtml-TW.zip"
DictMgr.KOBO_SLOT_FILENAMES = {
    "dicthtml-TW.zip",
    "dicthtml-zh.zip",
    "dicthtml-zh-TW.zip",
}

local KOBO_SLOT_FILENAME_SET = {
    ["dicthtml-TW.zip"] = true,
    ["dicthtml-zh.zip"] = true,
    ["dicthtml-zh-TW.zip"] = true,
}

function DictMgr.isValidKoboSlotFilename(filename)
    return type(filename) == "string" and KOBO_SLOT_FILENAME_SET[filename] == true
end

local STARDICT_EXTS = {
    ".ifo",
    ".idx",
    ".idx.gz",
    ".idx.oft",
    ".idx.clt",
    ".dict",
    ".dict.dz",
    ".syn",
    ".syn.oft",
    ".syn.clt",
    ".syn.dz",
    ".tdx",
    ".clt",
}

local COPY_CHUNK_SIZE = 65536

local function normalizePath(path)
    if type(path) ~= "string" or path == "" then
        return nil
    end
    local norm = path:gsub("//+", "/"):gsub("/+$", "")
    if norm == "" then
        norm = "/"
    end
    return norm
end

local function isInsideDir(path, dir)
    local p = normalizePath(path)
    local d = normalizePath(dir)
    if not p or not d then
        return false
    end

    if p == d then
        return true
    end
    if d == "/" then
        return p:sub(1, 1) == "/"
    end
    return p:sub(1, #d + 1) == (d .. "/")
end

local function isSymlink(path, lfs_mod)
    if not path or not lfs_mod then
        return false
    end
    local symlink_attr = lfs_mod.symlinkattributes
    if type(symlink_attr) ~= "function" then
        return false
    end
    local ok, mode = pcall(symlink_attr, path, "mode")
    return ok and mode == "link"
end

local function hasSymlinkComponent(path, lfs_mod)
    local norm = normalizePath(path)
    if not norm or norm == "." then
        return isSymlink(norm, lfs_mod)
    end
    local absolute = norm:sub(1, 1) == "/"
    local current = absolute and "/" or ""
    for part in norm:gmatch("[^/]+") do
        if part ~= "." then
            if part == ".." then
                return true
            end
            current = (current == "" or current == "/") and (current .. part) or (current .. "/" .. part)
            if isSymlink(current, lfs_mod) then
                return true
            end
        end
    end
    return false
end

local function fileExists(path)
    if type(path) ~= "string" or path == "" then
        return false
    end
    local fh = io.open(path, "rb")
    if fh then
        fh:close()
        return true
    end
    return false
end

local function fileSize(path, lfs_mod)
    if lfs_mod and lfs_mod.attributes then
        local ok, sz = pcall(lfs_mod.attributes, path, "size")
        if ok and type(sz) == "number" and sz >= 0 then
            return sz
        end
    end
    local fh = io.open(path, "rb")
    if not fh then
        return 0
    end
    local sz = fh:seek("end") or 0
    fh:close()
    return sz
end

local function isDirectory(path, lfs_mod)
    if type(path) ~= "string" or path == "" or not lfs_mod or not lfs_mod.attributes then
        return false
    end
    local ok, mode = pcall(lfs_mod.attributes, path, "mode")
    return ok and mode == "directory"
end

local function resolveLfs(explicit)
    if explicit ~= nil then
        return explicit
    end
    local ok_kr, kr_lfs = pcall(require, "libs/libkoreader-lfs")
    if ok_kr and kr_lfs then
        return kr_lfs
    end
    local ok, lfs_mod = pcall(require, "lfs")
    if ok and lfs_mod then
        return lfs_mod
    end
    return nil
end

local function resolveDefaultKoreaderDictDir()
    local ok_defaults, G_defaults = pcall(function() return _G.G_defaults end)
    if ok_defaults and G_defaults and G_defaults.readSetting then
        local ok_read, configured = pcall(G_defaults.readSetting, G_defaults, "STARDICT_DATA_DIR")
        if ok_read and type(configured) == "string" and configured ~= "" then
            return normalizePath(configured)
        end
    end
    local env_dir = os.getenv("STARDICT_DATA_DIR")
    if type(env_dir) == "string" and env_dir ~= "" then
        return normalizePath(env_dir)
    end
    local ok_ds, DataStorage = pcall(require, "datastorage")
    if ok_ds and DataStorage and DataStorage.getDataDir then
        return normalizePath(DataStorage:getDataDir() .. "/data/dict")
    end
    return "./data/dict"
end

local function dedupeDirs(raw_dirs, lfs_mod, exclude_dir)
    local cwd = nil
    if lfs_mod and lfs_mod.currentdir then
        local ok_cwd, cur = pcall(lfs_mod.currentdir)
        if ok_cwd and type(cur) == "string" and cur ~= "" then
            cwd = normalizePath(cur)
        end
    end

    local result = {}
    local seen = {}
    local excl_norm = exclude_dir and normalizePath(exclude_dir) or nil

    for i = 1, #raw_dirs do
        local norm = normalizePath(raw_dirs[i])
        if norm and (not excl_norm or not isInsideDir(norm, excl_norm)) then
            local resolved = norm
            if norm == "." and cwd then
                resolved = cwd
            elseif norm:sub(1, 2) == "./" and cwd then
                resolved = (cwd == "/") and norm:sub(2) or (cwd .. norm:sub(2))
            end
            local path_key = "path:" .. resolved
            local ino_key = nil
            if lfs_mod and lfs_mod.attributes then
                local ok_dev, dev = pcall(lfs_mod.attributes, norm, "dev")
                local ok_ino, ino = pcall(lfs_mod.attributes, norm, "ino")
                if ok_dev and ok_ino and type(dev) == "number" and type(ino) == "number" and ino > 0 then
                    ino_key = "ino:" .. tostring(dev) .. ":" .. tostring(ino)
                end
            end
            if not seen[path_key] and (not ino_key or not seen[ino_key]) then
                seen[path_key] = true
                if ino_key then
                    seen[ino_key] = true
                end
                result[#result + 1] = norm
            end
        end
    end
    return result
end

local function mkdirRecursive(dir, lfs_mod)
    local norm = normalizePath(dir)
    if not norm then
        return false, "invalid_dir"
    end
    if not lfs_mod or not lfs_mod.mkdir then
        return false, "missing_lfs"
    end
    if hasSymlinkComponent(norm, lfs_mod) then
        return false, "symlink_path"
    end
    if isDirectory(norm, lfs_mod) then
        return true, nil
    end

    local prefix = (norm:sub(1, 1) == "/") and "/" or ""
    local cur = prefix
    for part in norm:gmatch("[^/]+") do
        if cur == "" or cur == "/" then
            cur = cur .. part
        else
            cur = cur .. "/" .. part
        end
        if not isDirectory(cur, lfs_mod) then
            local ok, err = lfs_mod.mkdir(cur)
            if not ok and not isDirectory(cur, lfs_mod) then
                return false, tostring(err or ("mkdir failed: " .. cur))
            end
        end
    end
    return isDirectory(norm, lfs_mod), nil
end

local function copyFileAtomic(src_path, dst_path, lfs_mod)
    local tmp_path = dst_path .. ".tmp"
    if hasSymlinkComponent(src_path, lfs_mod)
        or hasSymlinkComponent(dst_path, lfs_mod)
        or isSymlink(tmp_path, lfs_mod) then
        return false, "symlink_path", 0
    end
    local src_fh, src_err = io.open(src_path, "rb")
    if not src_fh then
        return false, tostring(src_err or ("cannot open source: " .. src_path)), 0
    end

    local dst_fh, dst_err = io.open(tmp_path, "wb")
    if not dst_fh then
        src_fh:close()
        return false, tostring(dst_err or ("cannot open destination: " .. tmp_path)), 0
    end

    local total = 0
    while true do
        local chunk = src_fh:read(COPY_CHUNK_SIZE)
        if not chunk then
            break
        end
        local ok_w, w_err = dst_fh:write(chunk)
        if not ok_w then
            src_fh:close()
            dst_fh:close()
            os.remove(tmp_path)
            return false, tostring(w_err or "write failed"), total
        end
        total = total + #chunk
    end

    src_fh:close()
    local ok_c, c_err = dst_fh:close()
    if ok_c == false then
        os.remove(tmp_path)
        return false, tostring(c_err or "close failed"), total
    end

    os.remove(dst_path)
    local ok_r, r_err = os.rename(tmp_path, dst_path)
    if not ok_r then
        os.remove(tmp_path)
        return false, tostring(r_err or "rename failed"), total
    end
    return true, nil, total
end

local function isDirEmpty(dir, lfs_mod)
    if not lfs_mod or not lfs_mod.dir then
        return false
    end
    local ok_iter, iter, state = pcall(lfs_mod.dir, dir)
    if not ok_iter or not iter then
        return false
    end
    for entry in iter, state do
        if entry ~= "." and entry ~= ".." then
            return false
        end
    end
    return true
end

function DictMgr.formatSize(bytes)
    local n = tonumber(bytes) or 0
    if n < 0 then
        n = 0
    end
    if n < 1024 then
        return string.format("%d B", math.floor(n))
    elseif n < 1024 * 1024 then
        return string.format("%d KB", math.floor(n / 1024 + 0.5))
    else
        return string.format("%.1f MB", n / (1024 * 1024))
    end
end

function DictMgr:new(opts)
    opts = opts or {}
    local lfs_mod = resolveLfs(opts.lfs)
    local plugin_dir = normalizePath(opts.plugin_dir)
    local bundled_dir = plugin_dir and (plugin_dir .. "/dicts") or nil
    local koreader_dict_dir = normalizePath(opts.koreader_dict_dir) or resolveDefaultKoreaderDictDir()

    local raw_external = opts.external_dirs
    if not raw_external then
        raw_external = {}
        raw_external[#raw_external + 1] = koreader_dict_dir
        raw_external[#raw_external + 1] = koreader_dict_dir .. "_ext"
    end

    local external_dirs = dedupeDirs(raw_external, lfs_mod, bundled_dir)

    return setmetatable({
        plugin_dir = plugin_dir,
        bundled_dir = bundled_dir,
        koreader_dict_dir = koreader_dict_dir,
        external_dirs = external_dirs,
        lfs = lfs_mod,
        device = opts.device,
        boox_dict_dir = normalizePath(opts.boox_dict_dir) or DictMgr.BOOX_NATIVE_DICT_DIR,
        hyread_dict_dir = normalizePath(opts.hyread_dict_dir) or DictMgr.HYREAD_NATIVE_DICT_DIR,
        kobo_custom_dict_dir = normalizePath(opts.kobo_custom_dict_dir) or DictMgr.KOBO_CUSTOM_DICT_DIR,
        android_brand_override = opts.android_brand_override,
        unpack_dz_fn = opts.unpack_dz_fn,
        manifest_url = opts.manifest_url or DictMgr.OFFICIAL_MANIFEST_URL,
        http_request = opts.http_request,
        json_decode = opts.json_decode,
        sha256_file = opts.sha256_file,
        extract_zip = opts.extract_zip,
        _manifest_cache = nil,
        _manifest_cache_at = 0,
        _android_brand_cache = nil,
    }, self)
end

function DictMgr:bundledMoedictDir()
    if not self.bundled_dir then
        return nil
    end
    return self.bundled_dir .. "/moedict"
end

function DictMgr:copiedMoedictDir()
    if not self.koreader_dict_dir then
        return nil
    end
    return self.koreader_dict_dir .. "/" .. DictMgr.COPIED_MOEDICT_SUBDIR
end

function DictMgr:copiedBundledDir(entry)
    if not self.koreader_dict_dir or type(entry) ~= "table"
        or type(entry.dir) ~= "string" then
        return nil
    end
    local folder = entry.dir:match("([^/]+)$")
    if not folder then
        return nil
    end
    return self.koreader_dict_dir .. "/zhdict_" .. folder
end

function DictMgr:hasCopiedBundled(entry)
    local dir = self:copiedBundledDir(entry)
    if not dir or type(entry.stem) ~= "string" then
        return false
    end
    return fileExists(dir .. "/" .. entry.stem .. ".ifo")
end

function DictMgr:bundledSourceFolderFromCopiedDir(dir)
    local norm = normalizePath(dir)
    local root = normalizePath(self.koreader_dict_dir)
    if not norm or not root or not isInsideDir(norm, root) then
        return nil
    end
    local folder = norm:match("/zhdict_([^/]+)$")
    if not folder or not self.bundled_dir then
        return nil
    end
    local source = self.bundled_dir .. "/" .. folder
    return isDirectory(source, self.lfs) and folder or nil
end

function DictMgr:parseIfoBookname(ifo_path, fallback_stem)
    local fh = io.open(ifo_path, "rb")
    if not fh then
        return fallback_stem or ""
    end
    local line_no = 0
    for line in fh:lines() do
        line_no = line_no + 1
        local clean = line:gsub("\r$", "")
        if line_no == 1 then
            clean = clean:gsub("^\239\187\191", "")
        end
        local name = clean:match("^bookname%s*=%s*(.+)$")
        if name then
            local trimmed = name:match("^%s*(.-)%s*$")
            fh:close()
            if trimmed and trimmed ~= "" then
                return trimmed
            end
            return fallback_stem or ""
        end

    end
    fh:close()
    return fallback_stem or ""
end

function DictMgr:parseIfoMetadata(ifo_path)
    local metadata = {}
    local fh = io.open(ifo_path, "rb")
    if not fh then
        return metadata
    end
    for line in fh:lines() do
        local clean = line:gsub("\r$", ""):gsub("^\239\187\191", "")
        local key, value = clean:match("^([^=]+)=(.*)$")
        if key and value then
            metadata[key] = value
        end
    end
    fh:close()
    return metadata
end

function DictMgr:hasBundledMoedict()
    local dir = self:bundledMoedictDir()
    return dir ~= nil and fileExists(dir .. "/moedict.ifo")
end

function DictMgr:hasCopiedMoedict()
    local dir = self:copiedMoedictDir()
    return dir ~= nil and fileExists(dir .. "/moedict.ifo")
end

function DictMgr:getBundledMoedictSize()
    local dir = self:bundledMoedictDir()
    if not dir then
        return 0
    end
    local total = 0
    for i = 1, #STARDICT_EXTS do
        local p = dir .. "/moedict" .. STARDICT_EXTS[i]
        if fileExists(p) then
            total = total + fileSize(p, self.lfs)
        end
    end
    return total
end

function DictMgr:scanRoot(root_dir, is_builtin, out, seen_ifo)
    local norm_root = normalizePath(root_dir)
    if not norm_root or not isDirectory(norm_root, self.lfs) or not self.lfs.dir
        or hasSymlinkComponent(norm_root, self.lfs) then
        return
    end
    local copied_dir = self:copiedMoedictDir()

    local function walk(dir, depth)
        if depth > 3 then
            return
        end
        local ok_iter, iter, state = pcall(self.lfs.dir, dir)
        if not ok_iter or not iter then
            return
        end
        for entry in iter, state do
            if entry ~= "." and entry ~= ".." and entry:sub(1, 1) ~= "." then
                local full = dir .. "/" .. entry
                local ok_m, mode = pcall(self.lfs.attributes, full, "mode")
                if ok_m and not isSymlink(full, self.lfs) and mode == "directory" then
                    if depth < 3 then
                        walk(full, depth + 1)
                    end
                elseif ok_m and not isSymlink(full, self.lfs) and mode == "file"
                    and entry:lower():sub(-4) == ".ifo" then
                    local canon = normalizePath(full)
                    if canon and not seen_ifo[canon] then
                        seen_ifo[canon] = true
                        local stem = entry:sub(1, -5)
                        local files = {}
                        local total_bytes = 0
                        for i = 1, #STARDICT_EXTS do
                            local companion = dir .. "/" .. stem .. STARDICT_EXTS[i]
                            if fileExists(companion) then
                                files[#files + 1] = companion
                                total_bytes = total_bytes + fileSize(companion, self.lfs)
                            end
                        end
                        local source
                        local metadata = self:parseIfoMetadata(canon)
                        local desc = type(metadata.description) == "string" and metadata.description or ""
                        local moe_version = desc:match("資料版%s*([%w_%-]+)")
                        local source_sha256 = desc:match("來源%s*SHA%-256：%s*([0-9a-fA-F]+)")
                            or desc:match("來源%s*SHA%-256:%s*([0-9a-fA-F]+)")
                        if source_sha256 then
                            source_sha256 = source_sha256:lower()
                        end
                        if is_builtin then
                            source = "builtin"
                        elseif copied_dir and isInsideDir(dir, copied_dir) then
                            source = "copied_moedict"
                        elseif self:bundledSourceFolderFromCopiedDir(dir) then
                            source = "copied_builtin"
                        else
                            source = "koreader"
                        end
                        out[#out + 1] = {
                            name = self:parseIfoBookname(canon, stem),
                            stem = stem,
                            ifo_path = canon,
                            dir = dir,
                            root_dir = norm_root,
                            subdir = (dir ~= norm_root) and dir or nil,
                            files = files,
                            size_bytes = total_bytes,
                            wordcount = tonumber(metadata.wordcount),
                            moe_version = moe_version,
                            source_sha256 = source_sha256,
                            is_builtin = is_builtin and true or false,
                            deletable = not is_builtin,
                            source = source,
                        }
                    end
                end
            end
        end
    end

    walk(norm_root, 0)
end

function DictMgr:scan()
    local results = {}
    local seen_ifo = {}

    if not self.lfs then
        return results
    end

    if self.bundled_dir then
        self:scanRoot(self.bundled_dir, true, results, seen_ifo)
    end
    for i = 1, #self.external_dirs do
        self:scanRoot(self.external_dirs[i], false, results, seen_ifo)
    end

    table.sort(results, function(a, b)
        if a.is_builtin ~= b.is_builtin then
            return a.is_builtin
        end
        if a.is_builtin and b.is_builtin then
            local pa = 99
            local pb = 99
            local folder_a = (a.dir or ""):match("([^/]+)$")
            local folder_b = (b.dir or ""):match("([^/]+)$")
            if folder_a == "moedict" then pa = 1
            elseif folder_a == "moedict-concised" then pa = 2
            elseif folder_a == "moedict-mini" then pa = 3
            elseif folder_a == "moedict-idioms" then pa = 4
            end
            if folder_b == "moedict" then pb = 1
            elseif folder_b == "moedict-concised" then pb = 2
            elseif folder_b == "moedict-mini" then pb = 3
            elseif folder_b == "moedict-idioms" then pb = 4
            end
            if pa ~= pb then
                return pa < pb
            end
        end
        local la = (a.name or ""):lower()
        local lb = (b.name or ""):lower()
        if la ~= lb then
            return la < lb
        end
        return (a.ifo_path or "") < (b.ifo_path or "")
    end)

    return results
end

function DictMgr:copyBundledDictionary(entry)
    if type(entry) ~= "table" or not entry.is_builtin or type(entry.files) ~= "table" then
        return false, "invalid_bundled_dictionary", 0
    end
    local dst_dir = self:copiedBundledDir(entry)
    if not dst_dir then
        return false, "missing_koreader_dict_dir", 0
    end
    if hasSymlinkComponent(entry.dir, self.lfs) or hasSymlinkComponent(dst_dir, self.lfs) then
        return false, "symlink_path", 0
    end
    local ok_mk, mk_err = mkdirRecursive(dst_dir, self.lfs)
    if not ok_mk then
        return false, mk_err or "mkdir_failed", 0
    end
    local copied = 0
    local total_bytes = 0
    for i = 1, #entry.files do
        local src_path = entry.files[i]
        local filename = src_path:match("([^/]+)$")
        if filename then
            local dst_path = dst_dir .. "/" .. filename
            local ok_c, c_err, size = copyFileAtomic(src_path, dst_path, self.lfs)
            if not ok_c then
                return false, c_err or "copy_failed", total_bytes
            end
            copied = copied + 1
            total_bytes = total_bytes + (size or 0)
        end
    end
    if copied == 0 then
        return false, "no_files_copied", 0
    end
    return true, copied, total_bytes
end

function DictMgr:copyBundledMoedict()
    if not self:hasBundledMoedict() then
        return false, "bundled_moedict_missing", 0
    end
    local src_dir = self:bundledMoedictDir()
    local dst_dir = self:copiedMoedictDir()
    if not dst_dir then
        return false, "missing_koreader_dict_dir", 0
    end
    if hasSymlinkComponent(src_dir, self.lfs) or hasSymlinkComponent(dst_dir, self.lfs) then
        return false, "symlink_path", 0
    end

    local ok_mk, mk_err = mkdirRecursive(dst_dir, self.lfs)
    if not ok_mk then
        return false, mk_err or "mkdir_failed", 0
    end

    local copied = 0
    local total_bytes = 0
    for i = 1, #STARDICT_EXTS do
        local filename = "moedict" .. STARDICT_EXTS[i]
        local src_path = src_dir .. "/" .. filename
        if fileExists(src_path) then
            local dst_path = dst_dir .. "/" .. filename
            local ok_c, c_err, sz = copyFileAtomic(src_path, dst_path, self.lfs)
            if not ok_c then
                return false, c_err or "copy_failed", total_bytes
            end
            copied = copied + 1
            total_bytes = total_bytes + (sz or 0)
        end
    end

    if copied == 0 then
        return false, "no_files_copied", 0
    end
    return true, copied, total_bytes
end

function DictMgr:removeCopiedBundledDictionary(entry)
    local dst_dir = self:copiedBundledDir(entry)
    if not dst_dir then
        return false, "missing_koreader_dict_dir"
    end
    if not self.lfs or not isDirectory(dst_dir, self.lfs) then
        return true, 0
    end
    if hasSymlinkComponent(dst_dir, self.lfs) then
        return false, "symlink_path"
    end
    local removed = 0
    for i = 1, #entry.files do
        local filename = entry.files[i]:match("([^/]+)$")
        local target = filename and dst_dir .. "/" .. filename or nil
        if target and fileExists(target) then
            local ok_rm, rm_err = os.remove(target)
            if not ok_rm then
                return false, tostring(rm_err or ("remove failed: " .. target))
            end
            removed = removed + 1
        end
    end
    if isDirEmpty(dst_dir, self.lfs) and self.lfs.rmdir then
        pcall(self.lfs.rmdir, dst_dir)
    end
    return true, removed
end

function DictMgr:removeCopiedMoedict()
    local dst_dir = self:copiedMoedictDir()
    if not dst_dir then
        return false, "missing_koreader_dict_dir"
    end
    if self.bundled_dir and isInsideDir(dst_dir, self.bundled_dir) then
        return false, "builtin_protected"
    end
    if not self.lfs or not isDirectory(dst_dir, self.lfs) then
        return true, 0
    end
    if hasSymlinkComponent(dst_dir, self.lfs) then
        return false, "symlink_path"
    end

    local removed = 0
    local ok_iter, iter, state = pcall(self.lfs.dir, dst_dir)
    if ok_iter and iter then
        local targets = {}
        local allowed = {}
        for i = 1, #STARDICT_EXTS do
            allowed["moedict" .. STARDICT_EXTS[i]] = true
        end
        for entry in iter, state do
            if entry ~= "." and entry ~= ".." and allowed[entry] then
                targets[#targets + 1] = dst_dir .. "/" .. entry
            end
        end
        for i = 1, #targets do
            local p = targets[i]
            local ok_m, mode = pcall(self.lfs.attributes, p, "mode")
            if ok_m and mode == "file" and not hasSymlinkComponent(p, self.lfs) then
                local ok_rm, rm_err = os.remove(p)
                if not ok_rm then
                    return false, tostring(rm_err or ("remove failed: " .. p))
                end
                removed = removed + 1
            end
        end
    end

    if isDirEmpty(dst_dir, self.lfs) and self.lfs.rmdir then
        pcall(self.lfs.rmdir, dst_dir)
    end
    return true, removed
end

function DictMgr:deleteDictionary(entry)
    if type(entry) ~= "table" then
        return false, "invalid_entry"
    end
    if entry.is_builtin or not entry.deletable then
        return false, "builtin_protected"
    end
    if self.bundled_dir then
        if isInsideDir(entry.dir, self.bundled_dir) or isInsideDir(entry.ifo_path, self.bundled_dir) then
            return false, "builtin_protected"
        end
    end

    local files = entry.files
    if type(files) ~= "table" or #files == 0 then
        return false, "no_files"
    end
    local root_dir = normalizePath(entry.root_dir)
    local entry_dir = normalizePath(entry.dir)
    if not root_dir or not entry_dir or not isInsideDir(entry_dir, root_dir)
        or hasSymlinkComponent(root_dir, self.lfs)
        or hasSymlinkComponent(entry_dir, self.lfs) then
        return false, "unsafe_path"
    end

    local ifo_path = normalizePath(entry.ifo_path)
    if not ifo_path or not isInsideDir(ifo_path, entry_dir) then
        return false, "unsafe_path"
    end
    local stem = (entry.stem or ""):gsub("[/\\]", "")
    local allowed = {}
    for i = 1, #STARDICT_EXTS do
        allowed[entry_dir .. "/" .. stem .. STARDICT_EXTS[i]] = true
    end

    local removed = 0
    for i = 1, #files do
        local p = normalizePath(files[i])
        if not p or not allowed[p] or hasSymlinkComponent(p, self.lfs) then
            return false, "unsafe_path"
        end
        if self.bundled_dir and isInsideDir(p, self.bundled_dir) then
            return false, "builtin_protected"
        end
        if fileExists(p) then
            local ok_rm, rm_err = os.remove(p)
            if not ok_rm then
                return false, tostring(rm_err or ("remove failed: " .. p))
            end
            removed = removed + 1
        end
    end

    local subdir = normalizePath(entry.subdir)
    if subdir and root_dir and subdir ~= root_dir and isInsideDir(subdir, root_dir) then
        local usage_file = subdir .. "/" .. DictMgr.USAGE_INSTRUCTIONS_FILE
        if fileExists(usage_file) and not hasSymlinkComponent(usage_file, self.lfs)
            and (not self.bundled_dir or not isInsideDir(usage_file, self.bundled_dir)) then
            pcall(os.remove, usage_file)
        end
        if isDirEmpty(subdir, self.lfs) and self.lfs and self.lfs.rmdir then
            pcall(self.lfs.rmdir, subdir)
        end
    end

    return true, removed
end

local LANG_ZH = { zho = true, cmn = true, zh = true, chi = true, yue = true }
local LANG_EN = { eng = true, en = true }
local LANG_JA = { jpn = true, ja = true }
local LANG_KO = { kor = true, ko = true }

local function normalizeLangCode(val)
    if type(val) == "table" then
        val = val[1]
    end
    if type(val) ~= "string" then
        return ""
    end
    return val:lower():match("^%s*(.-)%s*$") or ""
end

local function classifyCatalogEntry(lang_in, lang_out)
    local in_zh, out_zh = LANG_ZH[lang_in], LANG_ZH[lang_out]
    local in_en, out_en = LANG_EN[lang_in], LANG_EN[lang_out]
    local in_ja, out_ja = LANG_JA[lang_in], LANG_JA[lang_out]
    local in_ko, out_ko = LANG_KO[lang_in], LANG_KO[lang_out]

    if in_zh and out_en then
        return "zh_en", 1, "dir_zh_to_en"
    elseif in_en and out_zh then
        return "zh_en", 1, "dir_en_to_zh"
    elseif in_zh and out_zh then
        return "zh_zh", 2, "dir_zh_to_zh"
    elseif in_en and out_en then
        return "en_en", 3, "dir_en_to_en"
    elseif in_ja and out_en then
        return "ja_ko", 4, "dir_ja_to_en"
    elseif in_ja and out_zh then
        return "ja_ko", 4, "dir_ja_to_zh"
    elseif in_en and out_ja then
        return "ja_ko", 4, "dir_en_to_ja"
    elseif in_zh and out_ja then
        return "ja_ko", 4, "dir_zh_to_ja"
    elseif in_ko and out_en then
        return "ja_ko", 4, "dir_ko_to_en"
    elseif in_ko and out_zh then
        return "ja_ko", 4, "dir_ko_to_zh"
    elseif in_ja and out_ja then
        return "ja_ko", 4, "dir_ja_to_ja"
    elseif in_ko and out_ko then
        return "ja_ko", 4, "dir_ko_to_ko"
    elseif (in_ja or in_ko) and (out_ja or out_ko) then
        return "ja_ko", 4, lang_in .. "→" .. lang_out
    end
    return nil, nil, nil
end

local function isRecommendedDict(name)
    if type(name) ~= "string" or name == "" then
        return false
    end
    local lower = name:lower()
    if lower:find("jmnedict", 1, true) then
        return false
    end
    return lower:find("cedict", 1, true) ~= nil
        or lower:find("wiktionary", 1, true) ~= nil
        or lower:find("wordnet", 1, true) ~= nil
        or lower:find("gcide", 1, true) ~= nil
        or lower:find("jmdict", 1, true) ~= nil
end

function DictMgr.formatEntryCount(n)
    local num = tonumber(n)
    if not num or num <= 0 then
        return ""
    end
    if num >= 100000 then
        return string.format("%dk", math.floor(num / 1000 + 0.5))
    elseif num >= 1000 then
        local val = math.floor(num / 100 + 0.5) / 10
        if val == math.floor(val) then
            return string.format("%dk", math.floor(val))
        end
        return string.format("%.1fk", val)
    end
    return tostring(math.floor(num))
end

function DictMgr.filterCuratedCatalog(raw_catalog, category_filter)
    local source = raw_catalog
    if type(source) == "table" and source[1] == nil and type(source.dictionaries) == "table" then
        source = source.dictionaries
    end
    if type(source) ~= "table" then
        return {}
    end

    local filter = (type(category_filter) == "string" and category_filter ~= "") and category_filter or "all"
    local items = {}

    for i = 1, #source do
        local entry = source[i]
        if type(entry) == "table" and type(entry.name) == "string" and entry.name ~= ""
            and type(entry.url) == "string" and entry.url ~= "" then
            local lang_in = normalizeLangCode(entry.lang_in)
            local lang_out = normalizeLangCode(entry.lang_out)
            local category, priority, dir_tag = classifyCatalogEntry(lang_in, lang_out)
            if category then
                local matches = (filter == "all")
                    or (filter == "zh" and (category == "zh_en" or category == "zh_zh"))
                    or (filter == "en" and category == "en_en")
                    or (filter == "ja_ko" and category == "ja_ko")
                    or (filter == category)
                if matches then
                    items[#items + 1] = {
                        name = entry.name,
                        lang_in = lang_in,
                        lang_out = lang_out,
                        category = category,
                        priority = priority,
                        dir_tag = dir_tag,
                        entries = tonumber(entry.entries) or 0,
                        license = type(entry.license) == "string" and entry.license or "",
                        url = entry.url,
                        recommended = isRecommendedDict(entry.name),
                        raw = entry,
                    }
                end
            end
        end
    end

    table.sort(items, function(a, b)
        if a.priority ~= b.priority then
            return a.priority < b.priority
        end
        if a.recommended ~= b.recommended then
            return a.recommended
        end
        if a.entries ~= b.entries then
            return a.entries > b.entries
        end
        return a.name:lower() < b.name:lower()
    end)

    return items
end

local curated_catalog_cache = {}
local catalog_title_index_cache = nil

local function buildCatalogTitleIndex(raw_catalog)
    local source = raw_catalog
    if type(source) == "table" and source[1] == nil and type(source.dictionaries) == "table" then
        source = source.dictionaries
    end
    local by_folder = {}
    local by_stem = {}
    if type(source) ~= "table" then
        return by_folder, by_stem
    end
    for i = 1, #source do
        local entry = source[i]
        if type(entry) == "table" and type(entry.name) == "string" and entry.name ~= "" then
            local title = entry.name
            by_folder[title:lower()] = title
            local safe_title = title:gsub('[\\/:*?"<>|]', "_"):lower()
            if safe_title ~= "" then
                by_folder[safe_title] = title
            end
            if type(entry.url) == "string" and entry.url ~= "" then
                local base = entry.url:gsub("[?#].*$", ""):match("([^/]+)$") or ""
                local raw_stem = base:gsub("%.tar%.gz$", ""):gsub("%.tar%.bz2$", ""):gsub("%.tar%.xz$", "")
                    :gsub("%.tgz$", ""):gsub("%.zip$", ""):gsub("%.gz$", "")
                if raw_stem ~= "" then
                    local low_raw = raw_stem:lower()
                    by_folder[low_raw] = by_folder[low_raw] or title
                    by_stem[low_raw] = by_stem[low_raw] or title
                    local norm_stem = raw_stem:gsub("[^%w_%-]", "_"):gsub("_+", "_"):gsub("^_+", ""):gsub("_+$", ""):lower()
                    if norm_stem ~= "" then
                        by_folder[norm_stem] = by_folder[norm_stem] or title
                        by_stem[norm_stem] = by_stem[norm_stem] or title
                    end
                end
            end
        end
    end
    return by_folder, by_stem
end

function DictMgr.lookupCatalogTitle(folder_name, stem, catalog_override)
    local by_folder, by_stem
    if catalog_override ~= nil then
        by_folder, by_stem = buildCatalogTitleIndex(catalog_override)
    else
        if not catalog_title_index_cache then
            local ok, raw = pcall(require, "ui/data/dictionaries")
            if ok and type(raw) == "table" then
                local bf, bs = buildCatalogTitleIndex(raw)
                catalog_title_index_cache = { by_folder = bf, by_stem = bs }
            else
                catalog_title_index_cache = { by_folder = {}, by_stem = {} }
            end
        end
        by_folder = catalog_title_index_cache.by_folder
        by_stem = catalog_title_index_cache.by_stem
    end
    if type(folder_name) == "string" and folder_name ~= "" then
        local hit = by_folder[folder_name:lower()]
        if hit then
            return hit
        end
    end
    if type(stem) == "string" and stem ~= "" then
        local hit = by_stem[stem:lower()]
        if hit then
            return hit
        end
    end
    return nil
end

function DictMgr.loadCuratedCatalog(category_filter, catalog_override)
    if catalog_override ~= nil then
        return DictMgr.filterCuratedCatalog(catalog_override, category_filter), true
    end
    local cache_key = (type(category_filter) == "string" and category_filter ~= "") and category_filter or "all"
    local cached = curated_catalog_cache[cache_key]
    if cached ~= nil then
        return cached.items, cached.available
    end
    local ok, raw = pcall(require, "ui/data/dictionaries")
    if not ok or type(raw) ~= "table" then
        return {}, false
    end
    local items = DictMgr.filterCuratedCatalog(raw, cache_key)
    curated_catalog_cache[cache_key] = { items = items, available = true }
    return items, true
end

local function resolveJsonDecode(explicit)
    if type(explicit) == "function" then
        return explicit
    end
    local ok_rj, rapidjson = pcall(require, "rapidjson")
    if ok_rj and rapidjson and type(rapidjson.decode) == "function" then
        return rapidjson.decode
    end
    local ok_j, json = pcall(require, "json")
    if ok_j and json and type(json.decode) == "function" then
        return json.decode
    end
    return nil
end

local function isSafeSingleName(name)
    if type(name) ~= "string" or name == "" then
        return false
    end
    if name == "." or name == ".." or name:sub(1, 1) == "." then
        return false
    end
    if name:find("[/\\:%z]") or name:find("..", 1, true) then
        return false
    end
    return name:match("^[%w_%-]+$") ~= nil
end

local function isAllowedArchiveFilename(filename)
    if type(filename) ~= "string" or filename == "" then
        return false
    end
    if filename:find("[/\\:%z]") or filename == "." or filename == ".." or filename:sub(1, 1) == "." then
        return false
    end
    if filename == DictMgr.USAGE_INSTRUCTIONS_FILE then
        return true
    end
    local lower = filename:lower()
    for i = 1, #STARDICT_EXTS do
        local ext = STARDICT_EXTS[i]
        if #lower > #ext and lower:sub(-#ext) == ext then
            return true
        end
    end
    return false
end

local function shellQuote(str)
    return "'" .. tostring(str):gsub("'", "'\\''") .. "'"
end

local function removeTreeInside(target_dir, root_dir, lfs_mod)
    local norm_target = normalizePath(target_dir)
    local norm_root = normalizePath(root_dir)
    if not norm_target or not norm_root or norm_target == norm_root
        or not isInsideDir(norm_target, norm_root)
        or hasSymlinkComponent(norm_target, lfs_mod) then
        return false, "unsafe_path"
    end
    if not isDirectory(norm_target, lfs_mod) then
        if fileExists(norm_target) then
            os.remove(norm_target)
        end
        return true, nil
    end
    local function purge(dir)
        if not isInsideDir(dir, norm_root) or hasSymlinkComponent(dir, lfs_mod) then
            return false, "unsafe_path"
        end
        local ok_iter, iter, state = pcall(lfs_mod.dir, dir)
        if not ok_iter or not iter then
            return false, "dir_iter_failed"
        end
        local children = {}
        for entry in iter, state do
            if entry ~= "." and entry ~= ".." then
                children[#children + 1] = dir .. "/" .. entry
            end
        end
        for i = 1, #children do
            local child = children[i]
            if isSymlink(child, lfs_mod) then
                os.remove(child)
            elseif isDirectory(child, lfs_mod) then
                local ok_p, err_p = purge(child)
                if not ok_p then
                    return false, err_p
                end
            else
                os.remove(child)
            end
        end
        if lfs_mod.rmdir then
            pcall(lfs_mod.rmdir, dir)
        end
        return true, nil
    end
    return purge(norm_target)
end

local function resolveRedirectUrl(base_url, location)
    if type(location) ~= "string" or location == "" then
        return nil
    end
    location = location:match("^%s*(.-)%s*$") or ""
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
    local base_dir = base_url:match("^(https?://[^?]+/)") or (scheme .. "://" .. authority .. "/")
    return base_dir .. location
end

local function lookupHeaderCaseInsensitive(headers, target_lower)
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

function DictMgr.httpRequest(url, opts)
    opts = opts or {}
    if type(url) ~= "string" or url == "" then
        return false, "invalid_url"
    end
    local allow_http = opts.allow_http == true
    local max_redirects = tonumber(opts.max_redirects) or 5
    local method = (type(opts.method) == "string" and opts.method ~= "") and opts.method or "GET"
    local dest_path = (method ~= "HEAD") and opts.dest_path or nil
    local on_progress = type(opts.on_progress) == "function" and opts.on_progress or nil

    local ok_ltn12, ltn12 = pcall(require, "ltn12")
    if not ok_ltn12 or not ltn12 then
        return false, "network_unavailable"
    end

    local ok_su, socketutil = pcall(require, "socketutil")
    local has_su = ok_su and socketutil and type(socketutil.set_timeout) == "function"
    local function setTimeout()
        if has_su then
            local block_t = opts.block_timeout or (dest_path and socketutil.LARGE_BLOCK_TIMEOUT or 15)
            local total_t = opts.total_timeout or (dest_path and socketutil.LARGE_TOTAL_TIMEOUT or 30)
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
        local is_https = current_url:sub(1, 8) == "https://"
        local is_http = current_url:sub(1, 7) == "http://"
        if not is_https and not (allow_http and is_http) then
            return false, "insecure_url"
        end

        local client
        if is_https then
            local ok_https, https = pcall(require, "ssl.https")
            if not ok_https or not https or type(https.request) ~= "function" then
                return false, "https_unavailable"
            end
            client = https
        else
            local ok_http, http = pcall(require, "socket.http")
            if not ok_http or not http or type(http.request) ~= "function" then
                return false, "http_unavailable"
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
        local write_err = nil
        local expected_size = tonumber(opts.expected_size) or 0

        local sink
        if method == "HEAD" then
            sink = nil
        elseif dest_path then
            local open_err
            dst_fh, open_err = io.open(dest_path, "wb")
            if not dst_fh then
                return false, tostring(open_err or "cannot_open_dest")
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
                local ok_w, w_err = dst_fh:write(chunk)
                if not ok_w then
                    write_err = tostring(w_err or "write_failed")
                    return nil, write_err
                end
                downloaded = downloaded + #chunk
                if (downloaded - last_flush_bytes) >= 262144 then
                    last_flush_bytes = downloaded
                    pcall(dst_fh.flush, dst_fh)
                end
                if on_progress then
                    local now = os.time()
                    if (downloaded - last_report_bytes) >= 262144 or (now - last_report_time) >= 1 then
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
            sink = ltn12.sink.table(chunks)
        end

        local req = {
            url = current_url,
            method = method,
            headers = {
                ["User-Agent"] = "PocketDictionary-KOReader/1.0",
                ["Accept"] = dest_path and "*/*" or "application/json",
            },
            sink = sink,
            redirect = false,
        }

        setTimeout()
        local ok_call, res, code, resp_headers = pcall(client.request, req)
        resetTimeout()

        if dst_fh then
            dst_fh:close()
            dst_fh = nil
        end

        if cancelled then
            if dest_path then
                os.remove(dest_path)
            end
            return false, "cancelled"
        end
        if write_err then
            if dest_path then
                os.remove(dest_path)
            end
            return false, write_err
        end
        if not ok_call then
            if dest_path then
                os.remove(dest_path)
            end
            return false, tostring(res or "request_failed")
        end

        local status = tonumber(code)
        if status == 301 or status == 302 or status == 303 or status == 307 or status == 308 then
            if dest_path then
                os.remove(dest_path)
            end
            local location = lookupHeaderCaseInsensitive(resp_headers, "location")
            local next_url = resolveRedirectUrl(current_url, location)
            if not next_url then
                return false, "invalid_redirect"
            end
            current_url = next_url
        elseif not res or not status then
            if dest_path then
                os.remove(dest_path)
            end
            return false, tostring(code or "network_error")
        elseif status < 200 or status >= 300 then
            if dest_path then
                os.remove(dest_path)
            end
            return false, "http_" .. tostring(status)
        else
            if method == "HEAD" then
                return true, "", status, resp_headers
            end
            if dest_path then
                if on_progress then
                    local total = tonumber(lookupHeaderCaseInsensitive(resp_headers, "content-length")) or expected_size
                    on_progress(downloaded, total)
                end
                return true, downloaded, status, resp_headers
            end
            return true, table.concat(chunks), status, resp_headers
        end
    end

    if dest_path then
        os.remove(dest_path)
    end
    return false, "too_many_redirects"
end

function DictMgr.parseOfficialManifest(raw_json, json_decode)
    if type(raw_json) ~= "string" or raw_json == "" then
        return nil, "empty_manifest"
    end
    local decode = resolveJsonDecode(json_decode)
    if not decode then
        return nil, "missing_json_decoder"
    end
    local ok, data = pcall(decode, raw_json)
    if not ok or type(data) ~= "table" then
        return nil, "invalid_manifest_json"
    end
    if tonumber(data.schema_version) ~= 1 or type(data.dictionaries) ~= "table" then
        return nil, "unsupported_manifest_schema"
    end

    local dicts = {}
    for i = 1, #data.dictionaries do
        local raw = data.dictionaries[i]
        if type(raw) == "table" then
            local id = type(raw.id) == "string" and raw.id or ""
            local folder = type(raw.folder) == "string" and raw.folder or id
            local stem = type(raw.stem) == "string" and raw.stem or folder:gsub("%-", "_")
            local url = type(raw.url) == "string" and raw.url or ""
            local version = type(raw.version) == "string" and raw.version or ""
            local bookname = type(raw.bookname) == "string" and raw.bookname or id
            if isSafeSingleName(id) and isSafeSingleName(folder) and isSafeSingleName(stem)
                and url:sub(1, 8) == "https://" and version ~= "" then
                local zip_sha256 = type(raw.zip_sha256) == "string" and raw.zip_sha256:lower() or nil
                if zip_sha256 and not zip_sha256:match("^[0-9a-f]+$") then
                    zip_sha256 = nil
                end
                local source_sha256 = type(raw.source_sha256) == "string" and raw.source_sha256:lower() or nil
                if source_sha256 and not source_sha256:match("^[0-9a-f]+$") then
                    source_sha256 = nil
                end
                local kobo = nil
                if type(raw.kobo) == "table" then
                    local k_url = type(raw.kobo.url) == "string" and raw.kobo.url or ""
                    local k_sha = type(raw.kobo.zip_sha256) == "string" and raw.kobo.zip_sha256:lower() or nil
                    if k_sha and not k_sha:match("^[0-9a-f]+$") then
                        k_sha = nil
                    end
                    if k_url:sub(1, 8) == "https://" then
                        local default_fn = type(raw.kobo.default_filename) == "string"
                            and raw.kobo.default_filename or DictMgr.KOBO_DEFAULT_FILENAME
                        if not DictMgr.isValidKoboSlotFilename(default_fn) then
                            default_fn = DictMgr.KOBO_DEFAULT_FILENAME
                        end
                        kobo = {
                            format = type(raw.kobo.format) == "string" and raw.kobo.format or "dicthtml",
                            archive = type(raw.kobo.archive) == "string" and raw.kobo.archive or "",
                            url = k_url,
                            zip_size_bytes = tonumber(raw.kobo.zip_size_bytes) or 0,
                            zip_sha256 = k_sha,
                            default_filename = default_fn,
                        }
                    end
                end
                dicts[#dicts + 1] = {
                    id = id,
                    dataset = type(raw.dataset) == "string" and raw.dataset or id,
                    folder = folder,
                    stem = stem,
                    bookname = bookname,
                    title_i18n = type(raw.title_i18n) == "table" and raw.title_i18n or {},
                    summary_i18n = type(raw.summary_i18n) == "table" and raw.summary_i18n or {},
                    recommended = raw.recommended == true,
                    order = tonumber(raw.order) or (100 + i),
                    version = version,
                    edition = type(raw.edition) == "string" and raw.edition or "",
                    wordcount = tonumber(raw.wordcount) or 0,
                    zip_size_bytes = tonumber(raw.zip_size_bytes) or 0,
                    installed_size_bytes = tonumber(raw.installed_size_bytes) or 0,
                    zip_sha256 = zip_sha256,
                    source_sha256 = source_sha256,
                    license = type(raw.license) == "string" and raw.license or "CC BY-ND 3.0 TW",
                    archive = type(raw.archive) == "string" and raw.archive or "",
                    url = url,
                    kobo = kobo,
                }
            end
        end
    end

    table.sort(dicts, function(a, b)
        if a.order ~= b.order then
            return a.order < b.order
        end
        return a.id < b.id
    end)

    return {
        schema_version = 1,
        updated_at = type(data.updated_at) == "string" and data.updated_at or "",
        dictionaries = dicts,
    }, nil
end

function DictMgr.localizedManifestField(i18n_table, locale_key, fallback)
    if type(i18n_table) == "table" then
        if type(locale_key) == "string" and type(i18n_table[locale_key]) == "string"
            and i18n_table[locale_key] ~= "" then
            return i18n_table[locale_key]
        end
        if type(i18n_table.zh_TW) == "string" and i18n_table.zh_TW ~= "" and locale_key == nil then
            return i18n_table.zh_TW
        end
        if type(i18n_table.en) == "string" and i18n_table.en ~= "" then
            return i18n_table.en
        end
    end
    return fallback or ""
end

function DictMgr:getCachedOfficialManifest()
    return self._manifest_cache
end

function DictMgr:setCachedOfficialManifest(manifest)
    if type(manifest) == "table" and type(manifest.dictionaries) == "table" then
        self._manifest_cache = manifest
        self._manifest_cache_at = os.time()
        local by_stem = {}
        local by_book = {}
        for i = 1, #manifest.dictionaries do
            local d = manifest.dictionaries[i]
            if type(d) == "table" then
                if type(d.stem) == "string" and d.stem ~= "" then
                    by_stem[d.stem:lower()] = d
                end
                if type(d.bookname) == "string" and d.bookname ~= "" then
                    by_book[d.bookname] = d
                end
            end
        end
        self._manifest_by_stem = by_stem
        self._manifest_by_book = by_book
    end
end

function DictMgr:cleanupDownloadTmp()
    if not self.koreader_dict_dir or not self.lfs then
        return
    end
    local tmp_root = self.koreader_dict_dir .. "/.zhdict_dl_tmp"
    if isDirectory(tmp_root, self.lfs) then
        removeTreeInside(tmp_root, self.koreader_dict_dir, self.lfs)
    end
end

function DictMgr:fetchOfficialManifest(opts)
    opts = opts or {}
    local now = os.time()
    if not opts.force_refresh and self._manifest_cache
        and (now - (self._manifest_cache_at or 0)) < DictMgr.MANIFEST_CACHE_TTL then
        return self._manifest_cache, nil, true
    end

    local url = opts.url or self.manifest_url or DictMgr.OFFICIAL_MANIFEST_URL
    local req_fn = self.http_request or DictMgr.httpRequest
    local ok, body = req_fn(url, {
        block_timeout = opts.block_timeout or 15,
        total_timeout = opts.total_timeout or 30,
        allow_http = opts.allow_http,
    })
    if not ok then
        return nil, tostring(body or "manifest_fetch_failed"), false
    end

    local manifest, parse_err = DictMgr.parseOfficialManifest(body, self.json_decode)
    if not manifest then
        return nil, parse_err or "invalid_manifest", false
    end

    self._manifest_cache = manifest
    self._manifest_cache_at = now
    return manifest, nil, false
end

local function isEntryUpToDate(entry, item)
    if not entry or not item then
        return false
    end
    if type(entry.source_sha256) == "string" and entry.source_sha256 ~= ""
        and type(item.source_sha256) == "string" and item.source_sha256 ~= "" then
        return entry.source_sha256:lower() == item.source_sha256:lower()
    end
    if type(entry.moe_version) == "string" and entry.moe_version ~= ""
        and type(item.version) == "string" and item.version ~= "" then
        return entry.moe_version == item.version
    end
    return true
end

function DictMgr:reconcileOfficialManifest(manifest, scanned_entries)
    if type(manifest) ~= "table" or type(manifest.dictionaries) ~= "table" then
        return {}
    end
    local scanned = scanned_entries or self:scan()
    local items = {}

    for i = 1, #manifest.dictionaries do
        local src = manifest.dictionaries[i]
        local ext_match = nil
        local builtin_match = nil
        for j = 1, #scanned do
            local e = scanned[j]
            local matched = (e.stem == src.stem) or (e.name == src.bookname)
            if matched then
                if e.is_builtin then
                    if not builtin_match then
                        builtin_match = e
                    end
                else
                    if not ext_match or e.dir == (self.koreader_dict_dir .. "/" .. src.folder) then
                        ext_match = e
                    end
                end
            end
        end

        local primary = ext_match or builtin_match
        local status = "not_installed"
        local installed_version = nil
        local installed_is_builtin = false
        if primary then
            installed_version = primary.moe_version
            installed_is_builtin = (ext_match == nil and builtin_match ~= nil)
            if isEntryUpToDate(primary, src) then
                status = "installed"
            else
                status = "update_available"
            end
        end

        local copy = {}
        for k, v in pairs(src) do
            copy[k] = v
        end
        copy.status = status
        copy.installed_version = installed_version
        copy.installed_entry = primary
        copy.external_entry = ext_match
        copy.builtin_entry = builtin_match
        copy.installed_is_builtin = installed_is_builtin
        items[#items + 1] = copy
    end

    return items
end

function DictMgr:findCachedUpdateForEntry(entry)
    if type(entry) ~= "table" or not self._manifest_cache then
        return nil
    end
    local d = nil
    if self._manifest_by_stem and type(entry.stem) == "string" then
        d = self._manifest_by_stem[entry.stem:lower()]
    end
    if not d and self._manifest_by_book and type(entry.name) == "string" then
        d = self._manifest_by_book[entry.name]
    end
    if not d then
        local reconciled = self:reconcileOfficialManifest(self._manifest_cache, { entry })
        for i = 1, #reconciled do
            local item = reconciled[i]
            if item.installed_entry == entry and item.status == "update_available" then
                return item
            end
        end
        return nil
    end
    local local_sha = type(entry.moe_source_sha256) == "string" and entry.moe_source_sha256:lower() or nil
    local remote_sha = type(d.source_sha256) == "string" and d.source_sha256:lower() or nil
    local local_ver = type(entry.moe_version) == "string" and entry.moe_version or nil
    local has_update = false
    if local_sha and remote_sha then
        has_update = (local_sha ~= remote_sha)
    elseif local_ver and type(d.version) == "string" and d.version ~= "" then
        has_update = (local_ver ~= d.version)
    end
    if not has_update then
        return nil
    end
    local copy = {}
    for k, v in pairs(d) do copy[k] = v end
    copy.status = "update_available"
    copy.installed_entry = entry
    copy.installed_version = local_ver
    copy.installed_source_sha256 = local_sha
    return copy
end

function DictMgr:sha256File(path)
    if type(self.sha256_file) == "function" then
        return self.sha256_file(path)
    end
    if not fileExists(path) then
        return nil, "file_not_found"
    end

    local ok_sha, sha2 = pcall(require, "ffi/sha2")
    if ok_sha and sha2 and type(sha2.sha256) == "function" then
        local ok_stream, append = pcall(sha2.sha256)
        if ok_stream and type(append) == "function" then
            local fh, open_err = io.open(path, "rb")
            if not fh then
                return nil, tostring(open_err or "open_failed")
            end
            while true do
                local chunk = fh:read(COPY_CHUNK_SIZE)
                if not chunk then
                    break
                end
                append(chunk)
            end
            fh:close()
            local digest = append()
            if type(digest) == "string" and #digest == 64 then
                return digest:lower(), nil
            end
        end
    end

    local cmds = {
        "sha256sum " .. shellQuote(path) .. " 2>/dev/null",
        "shasum -a 256 " .. shellQuote(path) .. " 2>/dev/null",
    }
    for i = 1, #cmds do
        local pipe = io.popen(cmds[i], "r")
        if pipe then
            local out = pipe:read("*a") or ""
            pipe:close()
            local hex = out:match("^([0-9a-fA-F]+)")
            if hex and #hex == 64 then
                return hex:lower(), nil
            end
        end
    end

    return nil, "sha256_unavailable"
end

local function normalizeArchiveEntryPath(raw_path, expected_folder)
    if type(raw_path) ~= "string" or raw_path == "" then
        return nil, "empty_entry_path"
    end
    if raw_path:sub(1, 1) == "/" or raw_path:sub(1, 1) == "\\" or raw_path:find("\\", 1, true)
        or raw_path:find(":", 1, true) or raw_path:find("..", 1, true) then
        return nil, "unsafe_archive_path"
    end
    if raw_path:sub(-1) == "/" then
        return nil, "directory"
    end
    local parts = {}
    for seg in raw_path:gmatch("[^/]+") do
        if seg == "." or seg == ".." then
            return nil, "unsafe_archive_path"
        end
        parts[#parts + 1] = seg
    end
    if #parts == 1 then
        if not isAllowedArchiveFilename(parts[1]) then
            return nil, "disallowed_archive_file"
        end
        return parts[1], nil
    elseif #parts == 2 then
        if parts[1] ~= expected_folder then
            return nil, "unexpected_archive_folder"
        end
        if not isAllowedArchiveFilename(parts[2]) then
            return nil, "disallowed_archive_file"
        end
        return parts[2], nil
    end
    return nil, "nested_archive_path"
end

function DictMgr:extractZipSafely(zip_path, target_folder_dir, expected_folder)
    if type(self.extract_zip) == "function" then
        return self.extract_zip(zip_path, target_folder_dir, expected_folder)
    end
    if not self.koreader_dict_dir or not isInsideDir(target_folder_dir, self.koreader_dict_dir)
        or hasSymlinkComponent(target_folder_dir, self.lfs) then
        return false, "unsafe_path"
    end
    local ok_mk, mk_err = mkdirRecursive(target_folder_dir, self.lfs)
    if not ok_mk then
        return false, mk_err or "mkdir_failed"
    end

    local ok_arc, Archiver = pcall(require, "ffi/archiver")
    if ok_arc and Archiver and Archiver.Reader then
        local arc = Archiver.Reader:new()
        if not arc:open(zip_path) then
            local err = arc.err or "archive_open_failed"
            arc:close()
            return false, tostring(err)
        end
        local extracted = 0
        local extract_err = nil
        for entry in arc:iterate() do
            local mode = type(entry) == "table" and entry.mode or nil
            if mode == "link" or mode == "symlink" then
                extract_err = "symlink_in_archive"
                break
            end
            if mode ~= "directory" and mode ~= "dir" then
                local entry_path = type(entry) == "table" and entry.path or nil
                local filename, path_err = normalizeArchiveEntryPath(entry_path, expected_folder)
                if path_err ~= "directory" then
                    if not filename then
                        extract_err = path_err or "unsafe_archive_path"
                        break
                    end
                    local dst_file = target_folder_dir .. "/" .. filename
                    local ok_ex = arc:extractToPath(entry_path, dst_file)
                    if not ok_ex then
                        extract_err = tostring(arc.err or "extract_failed")
                        break
                    end
                    extracted = extracted + 1
                end
            end
        end
        arc:close()
        if extract_err then
            return false, extract_err
        end
        if extracted == 0 then
            return false, "empty_archive"
        end
        return true, nil, extracted
    end

    -- Fallback for non-KOReader POSIX environments (e.g. standalone LuaJIT tests)
    local list_pipe = io.popen("unzip -Z1 " .. shellQuote(zip_path) .. " 2>/dev/null", "r")
    if not list_pipe then
        return false, "archiver_unavailable"
    end
    local listed = list_pipe:read("*a") or ""
    list_pipe:close()
    if listed == "" then
        return false, "empty_or_invalid_archive"
    end

    local valid_count = 0
    for line in listed:gmatch("[^\r\n]+") do
        local filename, path_err = normalizeArchiveEntryPath(line, expected_folder)
        if path_err ~= "directory" then
            if not filename then
                return false, path_err or "unsafe_archive_path"
            end
            valid_count = valid_count + 1
        end
    end
    if valid_count == 0 then
        return false, "empty_archive"
    end

    local ok_unzip = os.execute("unzip -o -qq -j " .. shellQuote(zip_path)
        .. " -d " .. shellQuote(target_folder_dir) .. " >/dev/null 2>&1")
    if ok_unzip ~= 0 and ok_unzip ~= true then
        return false, "unzip_failed"
    end
    return true, nil, valid_count
end

function DictMgr:getFileSize(path)
    if type(path) ~= "string" or path == "" then
        return 0
    end
    return fileSize(path, self.lfs)
end

function DictMgr:prepareOfficialDownload(item)
    if type(item) ~= "table" or not isSafeSingleName(item.id)
        or not isSafeSingleName(item.folder) or not isSafeSingleName(item.stem)
        or type(item.url) ~= "string" or item.url == "" then
        return false, "invalid_manifest_item"
    end
    if not self.koreader_dict_dir or not self.lfs then
        return false, "missing_koreader_dict_dir"
    end
    if hasSymlinkComponent(self.koreader_dict_dir, self.lfs) then
        return false, "symlink_path"
    end
    local ok_root, root_err = mkdirRecursive(self.koreader_dict_dir, self.lfs)
    if not ok_root then
        return false, root_err or "mkdir_failed"
    end

    local stamp = tostring(os.time())
    local tmp_root = self.koreader_dict_dir .. "/.zhdict_dl_tmp"
    local session_dir = tmp_root .. "/" .. item.id .. "_" .. stamp
    local zip_path = session_dir .. "/archive.zip.part"
    local stage_dir = session_dir .. "/stage"
    local stage_dict_dir = stage_dir .. "/" .. item.folder
    local target_dir = self.koreader_dict_dir .. "/" .. item.folder
    local backup_dir = tmp_root .. "/bak_" .. item.folder .. "_" .. stamp

    if self.bundled_dir and isInsideDir(target_dir, self.bundled_dir) then
        return false, "builtin_protected"
    end
    if hasSymlinkComponent(target_dir, self.lfs) then
        return false, "symlink_path"
    end

    local ok_tmp, tmp_err = mkdirRecursive(session_dir, self.lfs)
    if not ok_tmp then
        return false, tmp_err or "mkdir_failed"
    end

    return true, {
        id = item.id,
        folder = item.folder,
        stem = item.stem,
        bookname = item.bookname,
        version = item.version,
        url = item.url,
        zip_size_bytes = tonumber(item.zip_size_bytes) or 0,
        zip_sha256 = type(item.zip_sha256) == "string" and item.zip_sha256 or nil,
        tmp_root = tmp_root,
        session_dir = session_dir,
        zip_path = zip_path,
        stage_dict_dir = stage_dict_dir,
        target_dir = target_dir,
        backup_dir = backup_dir,
    }
end

function DictMgr:cleanupOfficialSession(session)
    if type(session) ~= "table" or not self.koreader_dict_dir or not self.lfs then
        return
    end
    if type(session.session_dir) == "string" then
        removeTreeInside(session.session_dir, self.koreader_dict_dir, self.lfs)
    end
    if type(session.tmp_root) == "string" and isDirEmpty(session.tmp_root, self.lfs) and self.lfs.rmdir then
        pcall(self.lfs.rmdir, session.tmp_root)
    end
end

function DictMgr:downloadOfficialArchive(session, opts)
    opts = opts or {}
    if type(session) ~= "table" or type(session.zip_path) ~= "string" or type(session.url) ~= "string" then
        return false, "invalid_session"
    end
    local on_progress = type(opts.on_progress) == "function" and opts.on_progress or nil
    if on_progress then
        local cont = on_progress("downloading", 0, session.zip_size_bytes or 0)
        if cont == false then
            self:cleanupOfficialSession(session)
            return false, "cancelled"
        end
    end
    local req_fn = self.http_request or DictMgr.httpRequest
    local ok_dl, dl_res = req_fn(session.url, {
        dest_path = session.zip_path,
        expected_size = session.zip_size_bytes or 0,
        allow_http = opts.allow_http,
        on_progress = on_progress and function(downloaded, total)
            return on_progress("downloading", downloaded, total)
        end or nil,
    })
    if not ok_dl then
        self:cleanupOfficialSession(session)
        return false, tostring(dl_res or "download_failed")
    end
    return true, dl_res
end

function DictMgr:verifyOfficialArchive(session)
    if type(session) ~= "table" or type(session.zip_path) ~= "string" then
        return false, "invalid_session"
    end
    if type(session.zip_size_bytes) == "number" and session.zip_size_bytes > 0 then
        local actual_size = fileSize(session.zip_path, self.lfs)
        if actual_size ~= session.zip_size_bytes then
            self:cleanupOfficialSession(session)
            return false, "size_mismatch"
        end
    end
    if type(session.zip_sha256) == "string" and #session.zip_sha256 == 64 then
        local actual_sha, sha_err = self:sha256File(session.zip_path)
        if not actual_sha then
            self:cleanupOfficialSession(session)
            return false, sha_err or "sha256_failed"
        end
        if actual_sha:lower() ~= session.zip_sha256:lower() then
            self:cleanupOfficialSession(session)
            return false, "checksum_mismatch"
        end
    end
    return true, nil
end

function DictMgr:extractAndInstallOfficialArchive(session)
    if type(session) ~= "table" or type(session.zip_path) ~= "string"
        or type(session.stage_dict_dir) ~= "string" or type(session.target_dir) ~= "string" then
        return false, "invalid_session"
    end
    local ok_ex, ex_err = self:extractZipSafely(session.zip_path, session.stage_dict_dir, session.folder)
    if not ok_ex then
        self:cleanupOfficialSession(session)
        return false, ex_err or "extract_failed"
    end

    local staged_ifo = session.stage_dict_dir .. "/" .. session.stem .. ".ifo"
    local has_idx = fileExists(session.stage_dict_dir .. "/" .. session.stem .. ".idx")
        or fileExists(session.stage_dict_dir .. "/" .. session.stem .. ".idx.gz")
    local has_dict = fileExists(session.stage_dict_dir .. "/" .. session.stem .. ".dict.dz")
        or fileExists(session.stage_dict_dir .. "/" .. session.stem .. ".dict")
    local has_usage = fileExists(session.stage_dict_dir .. "/" .. DictMgr.USAGE_INSTRUCTIONS_FILE)
    if not fileExists(staged_ifo) or not has_idx or not has_dict or not has_usage then
        self:cleanupOfficialSession(session)
        return false, "incomplete_dictionary_package"
    end

    local backed_up = false
    if isDirectory(session.target_dir, self.lfs) then
        local ok_bak, bak_err = os.rename(session.target_dir, session.backup_dir)
        if not ok_bak then
            self:cleanupOfficialSession(session)
            return false, tostring(bak_err or "backup_failed")
        end
        backed_up = true
    end

    local ok_swap, swap_err = os.rename(session.stage_dict_dir, session.target_dir)
    if not ok_swap then
        if backed_up then
            os.rename(session.backup_dir, session.target_dir)
        end
        self:cleanupOfficialSession(session)
        return false, tostring(swap_err or "install_swap_failed")
    end

    if backed_up then
        removeTreeInside(session.backup_dir, self.koreader_dict_dir, self.lfs)
    end
    self:cleanupOfficialSession(session)

    local bookname = self:parseIfoBookname(
        session.target_dir .. "/" .. session.stem .. ".ifo",
        session.bookname or session.stem
    )
    return true, {
        id = session.id,
        dir = session.target_dir,
        folder = session.folder,
        stem = session.stem,
        bookname = bookname,
        version = session.version,
    }
end

function DictMgr:installOfficialDict(item, opts)
    opts = opts or {}
    local on_progress = type(opts.on_progress) == "function" and opts.on_progress or nil
    local ok_prep, session = self:prepareOfficialDownload(item)
    if not ok_prep then
        return false, session
    end

    local ok_dl, dl_err = self:downloadOfficialArchive(session, opts)
    if not ok_dl then
        return false, dl_err
    end

    if on_progress then
        on_progress("verifying", session.zip_size_bytes or 0, session.zip_size_bytes or 0)
    end
    local ok_ver, ver_err = self:verifyOfficialArchive(session)
    if not ok_ver then
        return false, ver_err
    end

    if on_progress then
        on_progress("extracting", 0, 0)
    end
    return self:extractAndInstallOfficialArchive(session)
end

function DictMgr.httpHeadSize(url, opts)
    opts = opts or {}
    local req_fn = opts.http_request or DictMgr.httpRequest
    local ok, _, _, headers = req_fn(url, {
        method = "HEAD",
        allow_http = opts.allow_http == true,
        block_timeout = 8,
        total_timeout = 12,
    })
    if not ok or type(headers) ~= "table" then
        return 0
    end
    return tonumber(lookupHeaderCaseInsensitive(headers, "content-length")) or 0
end

function DictMgr:readNumberFile(path)
    if type(path) ~= "string" or path == "" then
        return 0
    end
    local fh = io.open(path, "rb")
    if not fh then
        return 0
    end
    local raw = fh:read("*a")
    fh:close()
    return tonumber(raw and raw:match("%d+")) or 0
end

local function safeCuratedFolderName(name, url)
    local stem = ""
    if type(url) == "string" and url ~= "" then
        local base = url:gsub("[?#].*$", ""):match("([^/]+)$") or ""
        stem = base:gsub("%.tar%.gz$", ""):gsub("%.tar%.bz2$", ""):gsub("%.tar%.xz$", "")
            :gsub("%.tgz$", ""):gsub("%.zip$", "")
    end
    if stem == "" and type(name) == "string" then
        stem = name
    end
    stem = stem:gsub("[^%w_%-]", "_"):gsub("_+", "_"):gsub("^_+", ""):gsub("_+$", "")
    if stem == "" or stem == "." or stem == ".." then
        stem = "curated_dict"
    end
    if #stem > 64 then
        stem = stem:sub(1, 64)
    end
    return stem
end

local function archiveExtFromUrl(url)
    local lower = type(url) == "string" and url:gsub("[?#].*$", ""):lower() or ""
    if lower:sub(-7) == ".tar.gz" then return ".tar.gz" end
    if lower:sub(-8) == ".tar.bz2" then return ".tar.bz2" end
    if lower:sub(-7) == ".tar.xz" then return ".tar.xz" end
    if lower:sub(-4) == ".tgz" then return ".tgz" end
    if lower:sub(-4) == ".zip" then return ".zip" end
    return ".archive"
end

local function normalizeCuratedEntryPath(raw_path)
    if type(raw_path) ~= "string" or raw_path == "" then
        return nil, "empty_entry_path"
    end
    if raw_path:sub(1, 1) == "/" or raw_path:sub(1, 1) == "\\"
        or raw_path:find("\\", 1, true) or raw_path:find(":", 1, true)
        or raw_path:find("%z") then
        return nil, "unsafe_archive_path"
    end
    if raw_path:sub(-1) == "/" then
        return nil, "directory"
    end
    local clean_parts = {}
    for seg in raw_path:gmatch("[^/]+") do
        if seg == ".." or seg == "" then
            return nil, "unsafe_archive_path"
        elseif seg ~= "." then
            clean_parts[#clean_parts + 1] = seg
        end
    end
    if #clean_parts == 0 then
        return nil, "directory"
    end
    return table.concat(clean_parts, "/"), nil
end

function DictMgr:prepareCuratedDownload(raw_entry)
    if type(raw_entry) ~= "table" or type(raw_entry.url) ~= "string" or raw_entry.url == "" then
        return false, "invalid_item"
    end
    local url = raw_entry.url
    if url:sub(1, 8) ~= "https://" and url:sub(1, 7) ~= "http://" then
        return false, "insecure_url"
    end
    if not self.koreader_dict_dir or not self.lfs then
        return false, "missing_target_dir"
    end
    local ok_root, root_err = mkdirRecursive(self.koreader_dict_dir, self.lfs)
    if not ok_root then
        return false, root_err or "mkdir_failed"
    end

    local folder = safeCuratedFolderName(raw_entry.name, url)
    local ext = archiveExtFromUrl(url)
    local stamp = tostring(os.time())
    local tmp_root = self.koreader_dict_dir .. "/.zhdict_dl_tmp"
    local session_dir = tmp_root .. "/curated_" .. folder .. "_" .. stamp
    local archive_path = session_dir .. "/archive" .. ext
    local total_size_path = session_dir .. "/total_bytes.txt"
    local stage_dir = session_dir .. "/stage"
    local target_dir = self.koreader_dict_dir .. "/" .. folder
    local backup_dir = tmp_root .. "/bak_" .. folder .. "_" .. stamp

    if self.bundled_dir and isInsideDir(target_dir, self.bundled_dir) then
        return false, "builtin_protected"
    end
    if hasSymlinkComponent(target_dir, self.lfs) or hasSymlinkComponent(tmp_root, self.lfs) then
        return false, "symlink_path"
    end

    local ok_tmp, tmp_err = mkdirRecursive(session_dir, self.lfs)
    if not ok_tmp then
        return false, tmp_err or "mkdir_failed"
    end

    return true, {
        name = type(raw_entry.name) == "string" and raw_entry.name or folder,
        folder = folder,
        url = url,
        ifo_lang = type(raw_entry.ifo_lang) == "string" and raw_entry.ifo_lang or nil,
        tmp_root = tmp_root,
        session_dir = session_dir,
        archive_path = archive_path,
        total_size_path = total_size_path,
        stage_dir = stage_dir,
        target_dir = target_dir,
        backup_dir = backup_dir,
    }
end

function DictMgr:downloadCuratedArchive(session, _opts)
    if type(session) ~= "table" or type(session.archive_path) ~= "string" or type(session.url) ~= "string" then
        return false, "invalid_session"
    end
    local req_fn = self.http_request or DictMgr.httpRequest
    local total_bytes = DictMgr.httpHeadSize(session.url, {
        allow_http = true,
        http_request = req_fn,
    })
    if total_bytes > 0 and type(session.total_size_path) == "string" then
        local tf = io.open(session.total_size_path, "wb")
        if tf then
            tf:write(tostring(total_bytes))
            tf:close()
        end
    end

    local ok_dl, dl_res = req_fn(session.url, {
        dest_path = session.archive_path,
        expected_size = total_bytes,
        allow_http = true,
    })
    if not ok_dl then
        self:cleanupOfficialSession(session)
        return false, tostring(dl_res or "download_failed")
    end
    return true, dl_res
end

function DictMgr:extractAndInstallCuratedArchive(session)
    if type(session) ~= "table" or type(session.archive_path) ~= "string"
        or type(session.stage_dir) ~= "string" or type(session.target_dir) ~= "string" then
        return false, "invalid_session"
    end
    if not self.koreader_dict_dir or not isInsideDir(session.target_dir, self.koreader_dict_dir)
        or hasSymlinkComponent(session.target_dir, self.lfs) then
        self:cleanupOfficialSession(session)
        return false, "unsafe_path"
    end

    local ok_mk, mk_err = mkdirRecursive(session.stage_dir, self.lfs)
    if not ok_mk then
        self:cleanupOfficialSession(session)
        return false, mk_err or "mkdir_failed"
    end

    if type(self.extract_curated) == "function" then
        local ok_ex, ex_err = self.extract_curated(session.archive_path, session.stage_dir)
        if not ok_ex then
            self:cleanupOfficialSession(session)
            return false, tostring(ex_err or "extract_failed")
        end
    else
        local ok_arc, Archiver = pcall(require, "ffi/archiver")
        if not ok_arc or not Archiver or not Archiver.Reader then
            self:cleanupOfficialSession(session)
            return false, "archiver_unavailable"
        end
        local arc = Archiver.Reader:new()
        if not arc:open(session.archive_path) then
            local err = arc.err or "archive_open_failed"
            arc:close()
            self:cleanupOfficialSession(session)
            return false, tostring(err)
        end
        local extracted = 0
        local extract_err = nil
        for entry in arc:iterate() do
            local mode = type(entry) == "table" and entry.mode or nil
            if mode == "link" or mode == "symlink" then
                extract_err = "symlink_in_archive"
                break
            end
            if mode ~= "directory" and mode ~= "dir" then
                local entry_path = type(entry) == "table" and entry.path or nil
                local rel_path, path_err = normalizeCuratedEntryPath(entry_path)
                if path_err ~= "directory" then
                    if not rel_path then
                        extract_err = path_err or "unsafe_archive_path"
                        break
                    end
                    local dst_file = session.stage_dir .. "/" .. rel_path
                    local parent_dir = dst_file:match("^(.*)/[^/]+$")
                    if parent_dir and parent_dir ~= session.stage_dir then
                        local ok_p, p_err = mkdirRecursive(parent_dir, self.lfs)
                        if not ok_p then
                            extract_err = p_err or "mkdir_failed"
                            break
                        end
                    end
                    local ok_ex = arc:extractToPath(entry_path, dst_file)
                    if not ok_ex then
                        extract_err = tostring(arc.err or "extract_failed")
                        break
                    end
                    extracted = extracted + 1
                end
            end
        end
        local arc_err = arc.err
        arc:close()
        if extract_err or arc_err or extracted == 0 then
            self:cleanupOfficialSession(session)
            return false, tostring(extract_err or arc_err or "empty_archive")
        end
    end

    -- Unwrap single top-level directory if archive contained a single root folder
    local install_src = session.stage_dir
    local top_entries = {}
    local ok_iter, iter, state = pcall(self.lfs.dir, session.stage_dir)
    if ok_iter and iter then
        for name in iter, state do
            if name ~= "." and name ~= ".." then
                top_entries[#top_entries + 1] = name
            end
        end
    end
    if #top_entries == 1 then
        local only_path = session.stage_dir .. "/" .. top_entries[1]
        if isDirectory(only_path, self.lfs) and not isSymlink(only_path, self.lfs) then
            install_src = only_path
        end
    end

    -- Verify at least one .ifo file exists and optionally append ifo_lang
    local ifo_files = {}
    local function collectIfos(dir, depth)
        if depth > 3 then return end
        local ok_d, d_iter, d_state = pcall(self.lfs.dir, dir)
        if not ok_d or not d_iter then return end
        for name in d_iter, d_state do
            if name ~= "." and name ~= ".." then
                local p = dir .. "/" .. name
                if isDirectory(p, self.lfs) and not isSymlink(p, self.lfs) then
                    collectIfos(p, depth + 1)
                elseif name:lower():sub(-4) == ".ifo" then
                    ifo_files[#ifo_files + 1] = p
                end
            end
        end
    end
    collectIfos(install_src, 0)
    if #ifo_files == 0 then
        self:cleanupOfficialSession(session)
        return false, "incomplete_dictionary_package"
    end

    if type(session.ifo_lang) == "string" and session.ifo_lang ~= "" then
        for i = 1, #ifo_files do
            local f = io.open(ifo_files[i], "rb")
            local content = f and f:read("*a") or ""
            if f then f:close() end
            if not content:find("\nlang=", 1, true) and not content:find("^lang=") then
                local af = io.open(ifo_files[i], "ab")
                if af then
                    local prefix = (#content > 0 and content:sub(-1) ~= "\n") and "\n" or ""
                    af:write(prefix .. "lang=" .. session.ifo_lang .. "\n")
                    af:close()
                end
            end
        end
    end

    local installed_stems = {}
    local installed_booknames = {}
    for i = 1, #ifo_files do
        local ifo_path = ifo_files[i]
        local base = ifo_path:match("([^/]+)$") or ""
        local stem = base:sub(1, -5)
        if stem ~= "" then
            installed_stems[#installed_stems + 1] = stem
        end
        local bname = self:parseIfoBookname(ifo_path, stem)
        if type(bname) == "string" and bname ~= "" then
            installed_booknames[#installed_booknames + 1] = bname
        end
    end

    local backed_up = false
    if isDirectory(session.target_dir, self.lfs) then
        local ok_bak, bak_err = os.rename(session.target_dir, session.backup_dir)
        if not ok_bak then
            self:cleanupOfficialSession(session)
            return false, tostring(bak_err or "backup_failed")
        end
        backed_up = true
    end

    local ok_swap, swap_err = os.rename(install_src, session.target_dir)
    if not ok_swap then
        if backed_up then
            os.rename(session.backup_dir, session.target_dir)
        end
        self:cleanupOfficialSession(session)
        return false, tostring(swap_err or "install_swap_failed")
    end

    if backed_up then
        removeTreeInside(session.backup_dir, self.koreader_dict_dir, self.lfs)
    end
    self:cleanupOfficialSession(session)

    return true, {
        name = session.name,
        folder = session.folder,
        dir = session.target_dir,
        stems = installed_stems,
        booknames = installed_booknames,
    }
end

function DictMgr.downloadCatalogDict(reader_dict, raw_entry)
    if type(reader_dict) ~= "table" or type(raw_entry) ~= "table" then
        return false, "downloader_unavailable"
    end
    if type(reader_dict.downloadDictionaryPrep) == "function" then
        local ok, err = pcall(function()
            reader_dict:downloadDictionaryPrep(raw_entry)
        end)
        if not ok then
            return false, tostring(err)
        end
        return true, nil
    end
    if type(reader_dict.downloadDictionary) == "function" then
        local ok, err = pcall(function()
            reader_dict:downloadDictionary(raw_entry)
        end)
        if not ok then
            return false, tostring(err)
        end
        return true, nil
    end
    return false, "downloader_unavailable"
end

-- =========================================================================
-- Native e-reader dictionary integration:
--   - Android (BOOX NeoReader / HyRead Gaze): StarDict export & removal
--   - Kobo (Nickel): Plan A single primary Traditional Chinese dicthtml slot
-- =========================================================================

local function resolveDevice(explicit)
    if explicit ~= nil then
        return explicit
    end
    local ok, Device = pcall(require, "device")
    if ok and type(Device) == "table" then
        return Device
    end
    return nil
end

function DictMgr:getNativePlatform()
    local dev = resolveDevice(self.device)
    if not dev then
        return nil
    end
    if type(dev.isKobo) == "function" then
        local ok, yes = pcall(dev.isKobo, dev)
        if ok and yes then
            return "kobo"
        end
    end
    if type(dev.isAndroid) == "function" then
        local ok, yes = pcall(dev.isAndroid, dev)
        if ok and yes then
            return "android"
        end
    end
    return nil
end

local function readSystemProp(prop)
    if type(prop) ~= "string" or not prop:match("^[%w%.%-_]+$") then
        return ""
    end
    local pipe = io.popen("getprop " .. prop .. " 2>/dev/null", "r")
    if not pipe then
        return ""
    end
    local out = pipe:read("*l") or ""
    pipe:close()
    return (out:gsub("^%s+", ""):gsub("%s+$", ""))
end

function DictMgr:detectAndroidBrand()
    if type(self.android_brand_override) == "string" and self.android_brand_override ~= "" then
        return self.android_brand_override:lower()
    end
    if self._android_brand_cache then
        return self._android_brand_cache
    end

    local probe_parts = {}
    local dev = resolveDevice(self.device)
    if type(dev) == "table" then
        if type(dev.model) == "string" then
            probe_parts[#probe_parts + 1] = dev.model
        end
        if type(dev.manufacturer) == "string" then
            probe_parts[#probe_parts + 1] = dev.manufacturer
        end
    end
    if self:getNativePlatform() == "android" then
        probe_parts[#probe_parts + 1] = readSystemProp("ro.product.manufacturer")
        probe_parts[#probe_parts + 1] = readSystemProp("ro.product.brand")
        probe_parts[#probe_parts + 1] = readSystemProp("ro.product.model")
    end

    local combined = table.concat(probe_parts, " "):lower()
    local brand = nil
    if combined:find("onyx", 1, true) or combined:find("boox", 1, true) then
        brand = "boox"
    elseif combined:find("hyread", 1, true) or combined:find("gaze", 1, true)
        or combined:find("lingwang", 1, true) then
        brand = "hyread"
    end

    if not brand and self.lfs then
        local has_hyread = isDirectory(self.hyread_dict_dir, self.lfs)
        local has_boox = isDirectory(self.boox_dict_dir, self.lfs)
        if has_hyread and not has_boox then
            brand = "hyread"
        else
            brand = "boox"
        end
    end

    self._android_brand_cache = brand or "boox"
    return self._android_brand_cache
end

function DictMgr:resolveAndroidNativeTarget(opts)
    opts = opts or {}
    local preset = opts.preset or "auto"
    local detected = self:detectAndroidBrand()
    local resolved_preset = preset
    local target_dir

    if preset == "boox" then
        target_dir = self.boox_dict_dir
    elseif preset == "hyread" then
        target_dir = self.hyread_dict_dir
    elseif preset == "custom" then
        target_dir = normalizePath(opts.custom_dir)
        if not target_dir or target_dir == "/" then
            resolved_preset = detected
            target_dir = (detected == "hyread") and self.hyread_dict_dir or self.boox_dict_dir
        end
    else
        resolved_preset = detected
        target_dir = (detected == "hyread") and self.hyread_dict_dir or self.boox_dict_dir
    end

    return {
        preset = resolved_preset,
        configured_preset = preset,
        brand = detected,
        dir = target_dir,
        unpack_dz = opts.unpack_dz == true,
    }
end

local function isSafePathSegment(name)
    if type(name) ~= "string" or name == "" then
        return false
    end
    if name == "." or name == ".." or name:sub(1, 1) == "." then
        return false
    end
    if name:find("[/\\:%z]") or name:find("..", 1, true) then
        return false
    end
    return true
end

function DictMgr:nativeExportFolderName(entry)
    if type(entry) ~= "table" then
        return nil
    end
    local from_dir = type(entry.dir) == "string" and entry.dir:match("([^/]+)$") or nil
    if from_dir and isSafePathSegment(from_dir)
        and from_dir ~= "dict" and from_dir ~= "dicts" then
        return from_dir
    end
    local stem = type(entry.stem) == "string" and entry.stem or nil
    if stem and isSafePathSegment(stem) then
        return stem
    end
    return nil
end

function DictMgr:nativeExportDirForEntry(entry, target_root)
    local root = normalizePath(target_root)
    if not root or root == "/" or root:sub(1, 1) ~= "/" then
        return nil
    end
    local folder = self:nativeExportFolderName(entry)
    if not folder then
        return nil
    end
    local dst_dir = normalizePath(root .. "/" .. folder)
    if not dst_dir or not isInsideDir(dst_dir, root) or dst_dir == root then
        return nil
    end
    return dst_dir
end

function DictMgr:hasNativeAndroidExport(entry, target_root)
    if type(entry) ~= "table" or type(entry.stem) ~= "string" or not isSafePathSegment(entry.stem) then
        return false
    end
    local dst_dir = self:nativeExportDirForEntry(entry, target_root)
    if not dst_dir or not self.lfs then
        return false
    end
    if hasSymlinkComponent(dst_dir, self.lfs) then
        return false
    end
    local ifo = dst_dir .. "/" .. entry.stem .. ".ifo"
    return fileExists(ifo) and not isSymlink(ifo, self.lfs)
end

local function decompressGzipFileAtomic(src_path, dst_path, lfs_mod, custom_fn)
    local tmp_path = dst_path .. ".tmp"
    if hasSymlinkComponent(src_path, lfs_mod)
        or hasSymlinkComponent(dst_path, lfs_mod)
        or isSymlink(tmp_path, lfs_mod) then
        return false, "symlink_path", 0
    end
    if type(custom_fn) == "function" then
        return custom_fn(src_path, dst_path)
    end

    -- Try LuaJIT FFI libz first (works on Android KOReader without shell utilities)
    local ok_ffi, ffi = pcall(require, "ffi")
    if ok_ffi and ffi then
        pcall(ffi.cdef, [[
            void *zhdict_gzopen(const char *path, const char *mode) __asm__("gzopen");
            int zhdict_gzread(void *file, void *buf, unsigned len) __asm__("gzread");
            int zhdict_gzclose(void *file) __asm__("gzclose");
        ]])
        local ok_z, libz = pcall(ffi.load, "z")
        if ok_z and libz then
            local ok_open, gz = pcall(function() return libz.zhdict_gzopen(src_path, "rb") end)
            if ok_open and gz ~= nil then
                local out_fh, open_err = io.open(tmp_path, "wb")
                if not out_fh then
                    pcall(libz.zhdict_gzclose, gz)
                    return false, tostring(open_err or "open_failed"), 0
                end
                local buf = ffi.new("uint8_t[?]", COPY_CHUNK_SIZE)
                local total = 0
                local read_err = nil
                while true do
                    local n = tonumber(libz.zhdict_gzread(gz, buf, COPY_CHUNK_SIZE)) or -1
                    if n < 0 then
                        read_err = "gzip_read_failed"
                        break
                    elseif n == 0 then
                        break
                    end
                    local ok_w, w_err = out_fh:write(ffi.string(buf, n))
                    if not ok_w then
                        read_err = tostring(w_err or "write_failed")
                        break
                    end
                    total = total + n
                end
                local rc_close = tonumber(libz.zhdict_gzclose(gz)) or 0
                local ok_c, c_err = out_fh:close()
                if read_err or rc_close ~= 0 or ok_c == false then
                    os.remove(tmp_path)
                    return false, read_err or tostring(c_err or "gzip_close_failed"), total
                end
                os.remove(dst_path)
                local ok_r, r_err = os.rename(tmp_path, dst_path)
                if not ok_r then
                    os.remove(tmp_path)
                    return false, tostring(r_err or "rename_failed"), total
                end
                return true, nil, total
            end
        end
    end

    -- Fallback to POSIX gzip -dc
    local pipe = io.popen("gzip -dc " .. shellQuote(src_path) .. " 2>/dev/null", "r")
    if not pipe then
        return false, "gzip_unavailable", 0
    end
    local out_fh, open_err = io.open(tmp_path, "wb")
    if not out_fh then
        pipe:close()
        return false, tostring(open_err or "open_failed"), 0
    end
    local total = 0
    while true do
        local chunk = pipe:read(COPY_CHUNK_SIZE)
        if not chunk then
            break
        end
        local ok_w, w_err = out_fh:write(chunk)
        if not ok_w then
            pipe:close()
            out_fh:close()
            os.remove(tmp_path)
            return false, tostring(w_err or "write_failed"), total
        end
        total = total + #chunk
    end
    local ok_pipe = pipe:close()
    local ok_c, c_err = out_fh:close()
    if (ok_pipe ~= true and ok_pipe ~= 0) or ok_c == false or total == 0 then
        os.remove(tmp_path)
        return false, tostring(c_err or "gzip_decompress_failed"), total
    end
    os.remove(dst_path)
    local ok_r, r_err = os.rename(tmp_path, dst_path)
    if not ok_r then
        os.remove(tmp_path)
        return false, tostring(r_err or "rename_failed"), total
    end
    return true, nil, total
end

function DictMgr:exportToNativeAndroid(entry, target_root, opts)
    opts = opts or {}
    if type(entry) ~= "table" or type(entry.files) ~= "table" or #entry.files == 0
        or type(entry.stem) ~= "string" or not isSafePathSegment(entry.stem) then
        return false, "invalid_entry", 0
    end
    if not self.lfs then
        return false, "missing_lfs", 0
    end
    local root = normalizePath(target_root)
    local dst_dir = self:nativeExportDirForEntry(entry, root)
    if not root or not dst_dir then
        return false, "invalid_native_dir", 0
    end
    if (self.bundled_dir and isInsideDir(dst_dir, self.bundled_dir))
        or (self.koreader_dict_dir and isInsideDir(dst_dir, self.koreader_dict_dir)) then
        return false, "unsafe_path", 0
    end
    if hasSymlinkComponent(entry.dir, self.lfs)
        or hasSymlinkComponent(root, self.lfs)
        or hasSymlinkComponent(dst_dir, self.lfs) then
        return false, "symlink_path", 0
    end

    local ok_mk, mk_err = mkdirRecursive(dst_dir, self.lfs)
    if not ok_mk then
        return false, mk_err or "mkdir_failed", 0
    end

    local allowed_files = {}
    for i = 1, #STARDICT_EXTS do
        allowed_files[entry.stem .. STARDICT_EXTS[i]] = true
    end

    local unpack_dz = opts.unpack_dz == true
    local copied = 0
    local total_bytes = 0
    for i = 1, #entry.files do
        local src_path = entry.files[i]
        local filename = type(src_path) == "string" and src_path:match("([^/]+)$") or nil
        if filename and isSafePathSegment(filename) and allowed_files[filename] then
            if unpack_dz and filename == (entry.stem .. ".dict.dz") then
                local plain_dst = dst_dir .. "/" .. entry.stem .. ".dict"
                local ok_u, u_err, sz = decompressGzipFileAtomic(
                    src_path, plain_dst, self.lfs, self.unpack_dz_fn
                )
                if not ok_u then
                    return false, u_err or "unpack_failed", total_bytes
                end
                local stale_dz = dst_dir .. "/" .. filename
                if fileExists(stale_dz) and not isSymlink(stale_dz, self.lfs) then
                    pcall(os.remove, stale_dz)
                end
                copied = copied + 1
                total_bytes = total_bytes + (sz or 0)
            else
                local dst_path = dst_dir .. "/" .. filename
                local ok_c, c_err, sz = copyFileAtomic(src_path, dst_path, self.lfs)
                if not ok_c then
                    return false, c_err or "copy_failed", total_bytes
                end
                if not unpack_dz and filename == (entry.stem .. ".dict.dz") then
                    local stale_plain = dst_dir .. "/" .. entry.stem .. ".dict"
                    if fileExists(stale_plain) and not isSymlink(stale_plain, self.lfs) then
                        pcall(os.remove, stale_plain)
                    end
                end
                copied = copied + 1
                total_bytes = total_bytes + (sz or 0)
            end
        end
    end

    -- Preserve MOE CC BY-ND usage instructions alongside exported dictionary when present
    if type(entry.dir) == "string" then
        local usage_src = entry.dir .. "/" .. DictMgr.USAGE_INSTRUCTIONS_FILE
        if fileExists(usage_src) and not hasSymlinkComponent(usage_src, self.lfs) then
            local usage_dst = dst_dir .. "/" .. DictMgr.USAGE_INSTRUCTIONS_FILE
            local ok_u, _, sz = copyFileAtomic(usage_src, usage_dst, self.lfs)
            if ok_u then
                total_bytes = total_bytes + (sz or 0)
            end
        end
    end

    if copied == 0 then
        return false, "no_files_copied", 0
    end
    return true, copied, total_bytes, dst_dir
end

function DictMgr:removeNativeAndroidExport(entry, target_root)
    if type(entry) ~= "table" or type(entry.stem) ~= "string" or not isSafePathSegment(entry.stem) then
        return false, "invalid_entry"
    end
    local root = normalizePath(target_root)
    local dst_dir = self:nativeExportDirForEntry(entry, root)
    if not root or not dst_dir then
        return false, "invalid_native_dir"
    end
    if (self.bundled_dir and isInsideDir(dst_dir, self.bundled_dir))
        or (self.koreader_dict_dir and isInsideDir(dst_dir, self.koreader_dict_dir)) then
        return false, "unsafe_path"
    end
    if not self.lfs or not isDirectory(dst_dir, self.lfs) then
        return true, 0
    end
    if hasSymlinkComponent(root, self.lfs) or hasSymlinkComponent(dst_dir, self.lfs) then
        return false, "symlink_path"
    end

    local removed = 0
    local allowed = {}
    for i = 1, #STARDICT_EXTS do
        allowed[entry.stem .. STARDICT_EXTS[i]] = true
    end
    allowed[DictMgr.USAGE_INSTRUCTIONS_FILE] = true

    local ok_iter, iter, state = pcall(self.lfs.dir, dst_dir)
    if ok_iter and iter then
        local targets = {}
        for name in iter, state do
            if name ~= "." and name ~= ".." and allowed[name] then
                targets[#targets + 1] = dst_dir .. "/" .. name
            end
        end
        for i = 1, #targets do
            local p = targets[i]
            if not hasSymlinkComponent(p, self.lfs) then
                local ok_m, mode = pcall(self.lfs.attributes, p, "mode")
                if ok_m and mode == "file" then
                    local ok_rm, rm_err = os.remove(p)
                    if not ok_rm then
                        return false, tostring(rm_err or ("remove failed: " .. p))
                    end
                    removed = removed + 1
                end
            end
        end
    end

    if isDirEmpty(dst_dir, self.lfs) and self.lfs.rmdir then
        pcall(self.lfs.rmdir, dst_dir)
    end
    return true, removed
end

-- Kobo native single-slot management (Plan A: .kobo/custom-dict/dicthtml-zh-TW.zip or dicthtml-zh.zip)

function DictMgr:getKoboCustomDictDir()
    return self.kobo_custom_dict_dir
end

function DictMgr:koboSlotPath(slot_filename)
    local fn = slot_filename or DictMgr.KOBO_DEFAULT_FILENAME
    if not DictMgr.isValidKoboSlotFilename(fn) then
        return nil
    end
    local dir = self:getKoboCustomDictDir()
    if not dir then
        return nil
    end
    return dir .. "/" .. fn
end

function DictMgr:getKoboNativeStatus(saved_meta, preferred_filename)
    local dir = self:getKoboCustomDictDir()
    local pref = DictMgr.isValidKoboSlotFilename(preferred_filename)
        and preferred_filename or DictMgr.KOBO_DEFAULT_FILENAME

    local order = { pref }
    for i = 1, #DictMgr.KOBO_SLOT_FILENAMES do
        if DictMgr.KOBO_SLOT_FILENAMES[i] ~= pref then
            order[#order + 1] = DictMgr.KOBO_SLOT_FILENAMES[i]
        end
    end

    if dir and self.lfs and not hasSymlinkComponent(dir, self.lfs) then
        for i = 1, #order do
            local fn = order[i]
            local p = dir .. "/" .. fn
            if fileExists(p) and not isSymlink(p, self.lfs) then
                local sz = fileSize(p, self.lfs)
                local matched_meta = nil
                if type(saved_meta) == "table" and saved_meta.filename == fn then
                    matched_meta = saved_meta
                end
                return {
                    installed = true,
                    filename = fn,
                    path = p,
                    size_bytes = sz,
                    meta = matched_meta,
                    external_untracked = (matched_meta == nil),
                }
            end
        end
    end

    return {
        installed = false,
        filename = pref,
        path = dir and (dir .. "/" .. pref) or nil,
        size_bytes = 0,
        meta = nil,
        external_untracked = false,
    }
end

function DictMgr:cleanupKoboNativeSession(session)
    if type(session) ~= "table" or not self.lfs then
        return
    end
    local custom_dir = self:getKoboCustomDictDir()
    if not custom_dir then
        return
    end
    if type(session.tmp_zip_path) == "string" and isInsideDir(session.tmp_zip_path, custom_dir)
        and not hasSymlinkComponent(session.tmp_zip_path, self.lfs) then
        pcall(os.remove, session.tmp_zip_path)
    end
    if type(session.backup_path) == "string" and isInsideDir(session.backup_path, custom_dir)
        and not hasSymlinkComponent(session.backup_path, self.lfs) then
        pcall(os.remove, session.backup_path)
    end
    if type(session.tmp_dir) == "string" and isInsideDir(session.tmp_dir, custom_dir) then
        removeTreeInside(session.tmp_dir, custom_dir, self.lfs)
    end
end

function DictMgr:prepareKoboNativeDownload(item, slot_filename)
    if type(item) ~= "table" or type(item.kobo) ~= "table"
        or type(item.kobo.url) ~= "string" or item.kobo.url:sub(1, 8) ~= "https://" then
        return false, "kobo_package_unavailable"
    end
    local fn = slot_filename or item.kobo.default_filename or DictMgr.KOBO_DEFAULT_FILENAME
    if not DictMgr.isValidKoboSlotFilename(fn) then
        return false, "invalid_kobo_filename"
    end
    local custom_dir = self:getKoboCustomDictDir()
    if not custom_dir or not self.lfs then
        return false, "missing_kobo_dict_dir"
    end
    if hasSymlinkComponent(custom_dir, self.lfs) then
        return false, "symlink_path"
    end
    local ok_mk, mk_err = mkdirRecursive(custom_dir, self.lfs)
    if not ok_mk then
        return false, mk_err or "mkdir_failed"
    end

    local target_path = custom_dir .. "/" .. fn
    if isSymlink(target_path, self.lfs) then
        return false, "symlink_path"
    end

    local stamp = tostring(os.time())
    local tmp_dir = custom_dir .. "/.zhdict_kobo_tmp"
    local ok_tmp, tmp_err = mkdirRecursive(tmp_dir, self.lfs)
    if not ok_tmp then
        return false, tmp_err or "mkdir_failed"
    end

    return true, {
        id = item.id,
        dataset = item.dataset,
        bookname = item.bookname,
        version = item.version,
        slot_filename = fn,
        url = item.kobo.url,
        zip_size_bytes = tonumber(item.kobo.zip_size_bytes) or 0,
        zip_sha256 = type(item.kobo.zip_sha256) == "string" and item.kobo.zip_sha256 or nil,
        tmp_dir = tmp_dir,
        tmp_zip_path = tmp_dir .. "/" .. (item.id or "kobo") .. "_" .. stamp .. ".zip.part",
        backup_path = tmp_dir .. "/bak_" .. fn .. "_" .. stamp,
        target_path = target_path,
    }
end

function DictMgr:downloadKoboNativeArchive(session, opts)
    opts = opts or {}
    if type(session) ~= "table" or type(session.tmp_zip_path) ~= "string"
        or type(session.url) ~= "string" then
        return false, "invalid_session"
    end
    local on_progress = type(opts.on_progress) == "function" and opts.on_progress or nil
    if on_progress then
        local cont = on_progress("downloading", 0, session.zip_size_bytes or 0)
        if cont == false then
            self:cleanupKoboNativeSession(session)
            return false, "cancelled"
        end
    end
    local req_fn = self.http_request or DictMgr.httpRequest
    local ok_dl, dl_res = req_fn(session.url, {
        dest_path = session.tmp_zip_path,
        expected_size = session.zip_size_bytes or 0,
        allow_http = opts.allow_http,
        on_progress = on_progress and function(downloaded, total)
            return on_progress("downloading", downloaded, total)
        end or nil,
    })
    if not ok_dl then
        self:cleanupKoboNativeSession(session)
        return false, tostring(dl_res or "download_failed")
    end
    return true, dl_res
end

local function isValidZipMagic(path)
    local fh = io.open(path, "rb")
    if not fh then
        return false
    end
    local magic = fh:read(4)
    fh:close()
    return magic == "PK\003\004" or magic == "PK\005\006"
end

function DictMgr:verifyKoboNativeArchive(session)
    if type(session) ~= "table" or type(session.tmp_zip_path) ~= "string" then
        return false, "invalid_session"
    end
    if not fileExists(session.tmp_zip_path) or not isValidZipMagic(session.tmp_zip_path) then
        self:cleanupKoboNativeSession(session)
        return false, "invalid_kobo_archive"
    end
    if type(session.zip_size_bytes) == "number" and session.zip_size_bytes > 0 then
        local actual_size = fileSize(session.tmp_zip_path, self.lfs)
        if actual_size ~= session.zip_size_bytes then
            self:cleanupKoboNativeSession(session)
            return false, "size_mismatch"
        end
    end
    if type(session.zip_sha256) == "string" and #session.zip_sha256 == 64 then
        local actual_sha, sha_err = self:sha256File(session.tmp_zip_path)
        if not actual_sha then
            self:cleanupKoboNativeSession(session)
            return false, sha_err or "sha256_failed"
        end
        if actual_sha:lower() ~= session.zip_sha256:lower() then
            self:cleanupKoboNativeSession(session)
            return false, "checksum_mismatch"
        end
    end
    return true, nil
end

function DictMgr:installKoboNativeArchive(session, previous_meta)
    if type(session) ~= "table" or type(session.tmp_zip_path) ~= "string"
        or type(session.target_path) ~= "string" then
        return false, "invalid_session"
    end
    local custom_dir = self:getKoboCustomDictDir()
    if not custom_dir or not isInsideDir(session.target_path, custom_dir)
        or hasSymlinkComponent(session.target_path, self.lfs) then
        self:cleanupKoboNativeSession(session)
        return false, "unsafe_path"
    end

    local backed_up = false
    if fileExists(session.target_path) then
        local ok_bak, bak_err = os.rename(session.target_path, session.backup_path)
        if not ok_bak then
            self:cleanupKoboNativeSession(session)
            return false, tostring(bak_err or "backup_failed")
        end
        backed_up = true
    end

    local ok_swap, swap_err = os.rename(session.tmp_zip_path, session.target_path)
    if not ok_swap then
        if backed_up then
            os.rename(session.backup_path, session.target_path)
        end
        self:cleanupKoboNativeSession(session)
        return false, tostring(swap_err or "install_swap_failed")
    end

    -- If switching slot filename (e.g. zh-TW <-> zh) for a previously plugin-installed slot,
    -- remove the previous plugin-managed file so Kobo doesn't see duplicate MOE dictionaries.
    if type(previous_meta) == "table"
        and DictMgr.isValidKoboSlotFilename(previous_meta.filename)
        and previous_meta.filename ~= session.slot_filename then
        local old_path = custom_dir .. "/" .. previous_meta.filename
        if fileExists(old_path) and not isSymlink(old_path, self.lfs) then
            pcall(os.remove, old_path)
        end
    end

    self:cleanupKoboNativeSession(session)
    local final_size = fileSize(session.target_path, self.lfs)
    return true, {
        id = session.id,
        dataset = session.dataset,
        bookname = session.bookname,
        version = session.version,
        filename = session.slot_filename,
        path = session.target_path,
        size_bytes = final_size,
        sha256 = session.zip_sha256,
    }
end

function DictMgr:installKoboNativeDict(item, slot_filename, opts)
    opts = opts or {}
    local on_progress = type(opts.on_progress) == "function" and opts.on_progress or nil
    local ok_prep, session = self:prepareKoboNativeDownload(item, slot_filename)
    if not ok_prep then
        return false, session
    end

    local ok_dl, dl_err = self:downloadKoboNativeArchive(session, opts)
    if not ok_dl then
        return false, dl_err
    end

    if on_progress then
        on_progress("verifying", session.zip_size_bytes or 0, session.zip_size_bytes or 0)
    end
    local ok_ver, ver_err = self:verifyKoboNativeArchive(session)
    if not ok_ver then
        return false, ver_err
    end

    if on_progress then
        on_progress("installing", 0, 0)
    end
    return self:installKoboNativeArchive(session, opts.previous_meta)
end

function DictMgr:removeKoboNativeDict(slot_filename)
    local fn = slot_filename or DictMgr.KOBO_DEFAULT_FILENAME
    if not DictMgr.isValidKoboSlotFilename(fn) then
        return false, "invalid_kobo_filename"
    end
    local custom_dir = self:getKoboCustomDictDir()
    if not custom_dir or not self.lfs then
        return false, "missing_kobo_dict_dir"
    end
    if hasSymlinkComponent(custom_dir, self.lfs) then
        return false, "symlink_path"
    end
    local target = custom_dir .. "/" .. fn
    if not fileExists(target) then
        return true, 0
    end
    if isSymlink(target, self.lfs) then
        return false, "symlink_path"
    end
    local ok_rm, rm_err = os.remove(target)
    if not ok_rm then
        return false, tostring(rm_err or "remove_failed")
    end
    return true, 1
end

return DictMgr
