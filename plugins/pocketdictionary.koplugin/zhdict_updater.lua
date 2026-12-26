local Updater = {}
Updater.__index = Updater

Updater.PLUGIN_ID = "pocketdictionary"
Updater.PLUGIN_FOLDER = "pocketdictionary.koplugin"
Updater.MANIFEST_URL =
    "https://github.com/aminztw/pocketdictionary.koplugin/releases/latest/download/plugin-manifest.json"

Updater.REQUIRED_FILES = {
    "_meta.lua",
    "main.lua",
    "zhdict_ui.lua",
    "zhdict_dictmgr.lua",
    "zhdict_downloader.lua",
    "zhdict_progress.lua",
    "zhdict_sdcv.lua",
    "zhdict_l10n.lua",
    "zhdict_updater.lua",
}
Updater.MAX_ARCHIVE_ENTRIES = 500
Updater.MAX_ARCHIVE_UNCOMPRESSED_BYTES = 20 * 1024 * 1024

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

local function parentDir(path)
    local norm = normalizePath(path)
    if not norm or norm == "/" then
        return nil
    end
    local parent = norm:match("^(.*)/[^/]+$")
    if not parent or parent == "" then
        return norm:sub(1, 1) == "/" and "/" or "."
    end
    return parent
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

local function resolveJsonDecode(explicit)
    if type(explicit) == "function" then
        return explicit
    end
    local ok_dk, dkjson = pcall(require, "dkjson")
    if ok_dk and dkjson and type(dkjson.decode) == "function" then
        return dkjson.decode
    end
    local ok_rj, rjson = pcall(require, "rapidjson")
    if ok_rj and rjson and type(rjson.decode) == "function" then
        return rjson.decode
    end
    local ok_cj, cjson = pcall(require, "cjson")
    if ok_cj and cjson and type(cjson.decode) == "function" then
        return cjson.decode
    end
    return nil
end

local function isSymlink(path, lfs_mod)
    if not path or not lfs_mod or type(lfs_mod.symlinkattributes) ~= "function" then
        return false
    end
    local ok, mode = pcall(lfs_mod.symlinkattributes, path, "mode")
    return ok and mode == "link"
end

local function isDirectory(path, lfs_mod)
    if type(path) ~= "string" or path == "" or not lfs_mod or type(lfs_mod.attributes) ~= "function" then
        return false
    end
    local ok, mode = pcall(lfs_mod.attributes, path, "mode")
    return ok and mode == "directory"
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
    if lfs_mod and type(lfs_mod.attributes) == "function" then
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

local function shellQuote(str)
    return "'" .. tostring(str):gsub("'", "'\\''") .. "'"
end

local function mkdirRecursive(dir, lfs_mod)
    local norm = normalizePath(dir)
    if not norm or not lfs_mod or type(lfs_mod.mkdir) ~= "function" then
        return false, "mkdir_unavailable"
    end
    if isSymlink(norm, lfs_mod) then
        return false, "symlink_path"
    end
    if isDirectory(norm, lfs_mod) then
        return true, nil
    end
    local current = norm:sub(1, 1) == "/" and "/" or ""
    for part in norm:gmatch("[^/]+") do
        if current == "" or current == "/" then
            current = current .. part
        else
            current = current .. "/" .. part
        end
        if not isDirectory(current, lfs_mod) then
            local ok, err = lfs_mod.mkdir(current)
            if not ok and not isDirectory(current, lfs_mod) then
                return false, tostring(err or ("mkdir failed: " .. current))
            end
        end
    end
    return isDirectory(norm, lfs_mod), nil
end

local function removeTreeInside(target_dir, boundary_dir, lfs_mod)
    local target = normalizePath(target_dir)
    local boundary = normalizePath(boundary_dir)
    if not target or not boundary or not isInsideDir(target, boundary) or target == boundary then
        return false, "unsafe_path"
    end
    if not lfs_mod or type(lfs_mod.dir) ~= "function" or type(lfs_mod.rmdir) ~= "function" then
        return false, "missing_lfs"
    end
    local function purge(dir)
        if not isDirectory(dir, lfs_mod) then
            if fileExists(dir) or isSymlink(dir, lfs_mod) then
                os.remove(dir)
            end
            return
        end
        if isSymlink(dir, lfs_mod) then
            os.remove(dir)
            return
        end
        local ok_iter, iter, state = pcall(lfs_mod.dir, dir)
        if ok_iter and iter then
            for entry in iter, state do
                if entry ~= "." and entry ~= ".." then
                    local full = dir .. "/" .. entry
                    if isDirectory(full, lfs_mod) and not isSymlink(full, lfs_mod) then
                        purge(full)
                    else
                        os.remove(full)
                    end
                end
            end
        end
        lfs_mod.rmdir(dir)
    end
    purge(target)
    return not fileExists(target) and not isDirectory(target, lfs_mod), nil
end

local function readMetaVersion(plugin_dir)
    if type(plugin_dir) ~= "string" or plugin_dir == "" then
        return nil
    end
    local fh = io.open(plugin_dir .. "/_meta.lua", "rb")
    if not fh then
        return nil
    end
    local text = fh:read("*a") or ""
    fh:close()
    local ver = text:match('version%s*=%s*"([^"]+)"')
        or text:match("version%s*=%s*'([^']+)'")
    return ver
end

local function normalizeArchiveRelPath(raw_path, expected_folder)
    if type(raw_path) ~= "string" or raw_path == "" then
        return nil, "invalid_entry_path"
    end
    local p = raw_path:gsub("\\", "/"):gsub("^%./", "")
    if p:sub(1, 1) == "/" or p:find("%z") then
        return nil, "unsafe_archive_path"
    end
    local is_dir_entry = p:sub(-1) == "/"
    p = p:gsub("/+$", "")
    if p == "" then
        return nil, "directory"
    end
    local prefix = expected_folder .. "/"
    if p == expected_folder then
        return nil, "directory"
    end
    if p:sub(1, #prefix) ~= prefix then
        return nil, "unexpected_archive_root"
    end
    local rel = p:sub(#prefix + 1)
    if rel == "" or is_dir_entry then
        return nil, "directory"
    end
    for part in rel:gmatch("[^/]+") do
        if part == ".." or part == "." or part:sub(1, 2) == "._" or part == ".DS_Store" then
            if part == ".." then
                return nil, "unsafe_archive_path"
            end
            return nil, "ignored"
        end
    end
    return rel, nil
end

function Updater.parseVersion(str)
    if type(str) ~= "string" then
        return nil
    end
    local trimmed = str:match("^%s*v?(%d+)%.(%d+)%.(%d+)%s*$")
    if not trimmed then
        return nil
    end
    local maj, min, pat = str:match("^%s*v?(%d+)%.(%d+)%.(%d+)%s*$")
    return {
        major = tonumber(maj),
        minor = tonumber(min),
        patch = tonumber(pat),
    }
end

function Updater.compareVersions(a, b)
    local va = type(a) == "table" and a or Updater.parseVersion(a)
    local vb = type(b) == "table" and b or Updater.parseVersion(b)
    if not va or not vb then
        return nil
    end
    if va.major ~= vb.major then
        return va.major < vb.major and -1 or 1
    end
    if va.minor ~= vb.minor then
        return va.minor < vb.minor and -1 or 1
    end
    if va.patch ~= vb.patch then
        return va.patch < vb.patch and -1 or 1
    end
    return 0
end

function Updater.parseManifest(raw_json, json_decode, opts)
    opts = opts or {}
    if type(raw_json) ~= "string" or raw_json == "" then
        return nil, "empty_manifest"
    end
    local decoder = resolveJsonDecode(json_decode)
    if not decoder then
        return nil, "missing_json_decoder"
    end
    local ok, data = pcall(decoder, raw_json)
    if not ok or type(data) ~= "table" then
        return nil, "invalid_manifest_json"
    end
    if data.schema_version ~= 1 then
        return nil, "unsupported_schema_version"
    end
    if data.id ~= Updater.PLUGIN_ID then
        return nil, "invalid_plugin_id"
    end
    if data.folder ~= Updater.PLUGIN_FOLDER then
        return nil, "invalid_plugin_folder"
    end
    if not Updater.parseVersion(data.version) then
        return nil, "invalid_version"
    end
    local url = data.zip_url
    if type(url) ~= "string" or url == "" then
        return nil, "invalid_zip_url"
    end
    local is_https = url:sub(1, 8) == "https://"
    local is_http = opts.allow_http and url:sub(1, 7) == "http://"
    if not is_https and not is_http then
        return nil, "insecure_zip_url"
    end
    if type(data.zip_sha256) ~= "string" or not data.zip_sha256:match("^[0-9a-fA-F]+$") or #data.zip_sha256 ~= 64 then
        return nil, "invalid_zip_sha256"
    end
    local sz = tonumber(data.zip_size_bytes)
    if not sz or sz <= 0 then
        return nil, "invalid_zip_size"
    end
    local notes = type(data.release_notes_i18n) == "table" and data.release_notes_i18n or nil
    return {
        schema_version = 1,
        id = data.id,
        folder = data.folder,
        version = data.version:gsub("^v", ""),
        tag = type(data.tag) == "string" and data.tag or ("v" .. data.version:gsub("^v", "")),
        zip_url = url,
        zip_sha256 = data.zip_sha256:lower(),
        zip_size_bytes = sz,
        published_at = type(data.published_at) == "string" and data.published_at or nil,
        min_koreader_version = type(data.min_koreader_version) == "string" and data.min_koreader_version or nil,
        release_notes_i18n = notes,
    }, nil
end

function Updater.localizedNotes(notes_i18n, locale_key)
    if type(notes_i18n) ~= "table" then
        return ""
    end
    if locale_key and type(notes_i18n[locale_key]) == "string" and notes_i18n[locale_key] ~= "" then
        return notes_i18n[locale_key]
    end
    for _, key in ipairs({ "zh_TW", "en", "zh_CN", "ja", "ko" }) do
        if type(notes_i18n[key]) == "string" and notes_i18n[key] ~= "" then
            return notes_i18n[key]
        end
    end
    return ""
end

function Updater:new(opts)
    opts = opts or {}
    local plugin_dir = normalizePath(opts.plugin_dir)
    return setmetatable({
        plugin_dir = plugin_dir,
        parent_dir = plugin_dir and parentDir(plugin_dir) or nil,
        dict_mgr = opts.dict_mgr,
        lfs = resolveLfs(opts.lfs),
        manifest_url = opts.manifest_url or Updater.MANIFEST_URL,
        http_request = opts.http_request,
        json_decode = opts.json_decode,
        sha256_file = opts.sha256_file,
        extract_zip = opts.extract_zip,
        current_version = opts.current_version or readMetaVersion(plugin_dir) or "0.0.0",
        rename_fn = opts.rename_fn or os.rename,
        validate_lua_fn = opts.validate_lua_fn,
        max_archive_entries = opts.max_archive_entries,
        max_archive_bytes = opts.max_archive_bytes,
    }, self)
end

function Updater:getCurrentVersion()
    return self.current_version
end

function Updater:canSelfUpdate()
    if not self.plugin_dir or not self.parent_dir then
        return false, "missing_plugin_dir"
    end
    if not self.lfs then
        return false, "missing_lfs"
    end
    if not isDirectory(self.plugin_dir, self.lfs) or not isDirectory(self.parent_dir, self.lfs) then
        return false, "missing_plugin_dir"
    end
    if isSymlink(self.plugin_dir, self.lfs) or isSymlink(self.parent_dir, self.lfs) then
        return false, "symlink_path"
    end
    local probe_name = ".zhdict_write_probe_" .. tostring(os.time())
    for _, dir in ipairs({ self.plugin_dir, self.parent_dir }) do
        local probe = dir .. "/" .. probe_name
        local fh = io.open(probe, "wb")
        if not fh then
            return false, "not_writable"
        end
        fh:write("ok")
        fh:close()
        os.remove(probe)
    end
    return true, nil
end

function Updater:isBundledInKoreaderTw()
    local otamanager = io.open("frontend/ui/otamanager.lua", "rb")
    if otamanager then
        local txt = otamanager:read("*a") or ""
        otamanager:close()
        if txt:find("koreader-tw", 1, true) then
            return true
        end
    end
    local rev = io.open("git-rev", "rb")
    if rev then
        local txt = rev:read("*a") or ""
        rev:close()
        if txt:find("zh_TW", 1, true) or txt:find("koreader-tw", 1, true) then
            return true
        end
    end
    return false
end

function Updater:fetchManifest(opts)
    opts = opts or {}
    local req_fn = self.http_request or (self.dict_mgr and self.dict_mgr.httpRequest)
    if type(req_fn) ~= "function" then
        return nil, "http_unavailable"
    end
    local ok, body = req_fn(self.manifest_url, {
        allow_http = opts.allow_http,
        on_progress = opts.on_progress,
        tmp_path = opts.tmp_path,
        pid_file = opts.pid_file,
    })
    if not ok then
        return nil, tostring(body or "download_failed")
    end
    return Updater.parseManifest(body, self.json_decode, { allow_http = opts.allow_http })
end

function Updater:checkForUpdate(opts)
    local manifest, err = self:fetchManifest(opts)
    if not manifest then
        return nil, err
    end
    local cmp = Updater.compareVersions(self.current_version, manifest.version)
    if cmp == nil then
        return nil, "invalid_version"
    end
    return {
        has_update = cmp < 0,
        up_to_date = cmp >= 0,
        current_version = self.current_version,
        latest_version = manifest.version,
        manifest = manifest,
    }, nil
end

function Updater:sha256File(path)
    if type(self.sha256_file) == "function" then
        return self.sha256_file(path)
    end
    if self.dict_mgr and type(self.dict_mgr.sha256File) == "function" then
        return self.dict_mgr:sha256File(path)
    end
    return nil, "sha256_unavailable"
end

function Updater:getFileSize(path)
    return fileSize(path, self.lfs)
end

function Updater:prepareUpdate(manifest)
    if type(manifest) ~= "table" or not manifest.zip_url or not manifest.version then
        return false, "invalid_manifest"
    end
    local writable, werr = self:canSelfUpdate()
    if not writable then
        return false, werr
    end
    local stamp = tostring(os.time())
    local workspace_dir = self.parent_dir .. "/.zhdict_plugin_update_" .. stamp
    local zip_path = workspace_dir .. "/plugin.zip.part"
    local stage_root = workspace_dir .. "/stage"
    local stage_dir = stage_root .. "/" .. Updater.PLUGIN_FOLDER
    local backup_dir = workspace_dir .. "/backup_" .. Updater.PLUGIN_FOLDER

    local ok_mk, mk_err = mkdirRecursive(stage_root, self.lfs)
    if not ok_mk then
        return false, mk_err or "mkdir_failed"
    end
    return true, {
        manifest = manifest,
        workspace_dir = workspace_dir,
        zip_path = zip_path,
        pid_file = workspace_dir .. "/download.pid",
        status_file = workspace_dir .. "/status.txt",
        stage_root = stage_root,
        stage_dir = stage_dir,
        backup_dir = backup_dir,
    }
end

function Updater:cleanupSession(session)
    if type(session) ~= "table" or type(session.workspace_dir) ~= "string" or not self.parent_dir then
        return
    end
    if isInsideDir(session.workspace_dir, self.parent_dir) and session.workspace_dir ~= self.parent_dir then
        removeTreeInside(session.workspace_dir, self.parent_dir, self.lfs)
    end
end

function Updater:downloadArchive(session, opts)
    opts = opts or {}
    if type(session) ~= "table" or not session.manifest then
        return false, "invalid_session"
    end
    local req_fn = self.http_request or (self.dict_mgr and self.dict_mgr.httpRequest)
    if type(req_fn) ~= "function" then
        self:cleanupSession(session)
        return false, "http_unavailable"
    end
    local ok_dl, dl_res = req_fn(session.manifest.zip_url, {
        dest_path = session.zip_path,
        expected_size = session.manifest.zip_size_bytes,
        allow_http = opts.allow_http,
        pid_file = opts.pid_file or session.pid_file,
        on_progress = opts.on_progress,
    })
    if not ok_dl then
        self:cleanupSession(session)
        return false, tostring(dl_res or "download_failed")
    end
    return true, dl_res
end

function Updater:verifyArchive(session)
    if type(session) ~= "table" or not session.manifest then
        return false, "invalid_session"
    end
    local expected_sz = tonumber(session.manifest.zip_size_bytes) or 0
    if expected_sz > 0 and fileSize(session.zip_path, self.lfs) ~= expected_sz then
        self:cleanupSession(session)
        return false, "size_mismatch"
    end
    local actual_sha, sha_err = self:sha256File(session.zip_path)
    if not actual_sha then
        self:cleanupSession(session)
        return false, sha_err or "sha256_failed"
    end
    if actual_sha:lower() ~= session.manifest.zip_sha256:lower() then
        self:cleanupSession(session)
        return false, "checksum_mismatch"
    end
    return true, nil
end

function Updater:extractZip(zip_path, stage_dir)
    if type(self.extract_zip) == "function" then
        return self.extract_zip(zip_path, stage_dir, Updater.PLUGIN_FOLDER)
    end
    local ok_mk, mk_err = mkdirRecursive(stage_dir, self.lfs)
    if not ok_mk then
        return false, mk_err or "mkdir_failed"
    end

    local max_entries = tonumber(self.max_archive_entries) or Updater.MAX_ARCHIVE_ENTRIES
    local max_bytes = tonumber(self.max_archive_bytes) or Updater.MAX_ARCHIVE_UNCOMPRESSED_BYTES

    local ok_arc, Archiver = pcall(require, "ffi/archiver")
    if ok_arc and Archiver and Archiver.Reader then
        local arc = Archiver.Reader:new()
        if not arc:open(zip_path) then
            local err = arc.err or "archive_open_failed"
            arc:close()
            return false, tostring(err)
        end
        local extracted = 0
        local entry_count = 0
        local total_bytes = 0
        local extract_err = nil
        for entry in arc:iterate() do
            entry_count = entry_count + 1
            if entry_count > max_entries then
                extract_err = "archive_too_many_entries"
                break
            end
            if type(entry) == "table" and entry.size ~= nil then
                total_bytes = total_bytes + (tonumber(entry.size) or 0)
                if total_bytes > max_bytes then
                    extract_err = "archive_too_large"
                    break
                end
            end
            local mode = type(entry) == "table" and entry.mode or nil
            if mode == "link" or mode == "symlink" then
                extract_err = "symlink_in_archive"
                break
            end
            if mode ~= "directory" and mode ~= "dir" then
                local entry_path = type(entry) == "table" and entry.path or nil
                local rel, rerr = normalizeArchiveRelPath(entry_path, Updater.PLUGIN_FOLDER)
                if rerr ~= "directory" and rerr ~= "ignored" then
                    if not rel then
                        extract_err = rerr or "unsafe_archive_path"
                        break
                    end
                    local dst = stage_dir .. "/" .. rel
                    local dst_parent = parentDir(dst)
                    local ok_p, perr = mkdirRecursive(dst_parent, self.lfs)
                    if not ok_p then
                        extract_err = perr or "mkdir_failed"
                        break
                    end
                    local ok_ex = arc:extractToPath(entry_path, dst)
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
        return true, nil
    end

    -- Fallback for standalone LuaJIT test environments without ffi/archiver.
    local summary_pipe = io.popen("unzip -Zt " .. shellQuote(zip_path) .. " 2>/dev/null", "r")
    if summary_pipe then
        local summary = summary_pipe:read("*a") or ""
        summary_pipe:close()
        local uncompressed_bytes = tonumber(summary:match("(%d+)%s+bytes%s+uncompressed"))
        if uncompressed_bytes and uncompressed_bytes > max_bytes then
            return false, "archive_too_large"
        end
    end

    local list_pipe = io.popen("unzip -Z1 " .. shellQuote(zip_path) .. " 2>/dev/null", "r")
    if not list_pipe then
        return false, "archiver_unavailable"
    end
    local listed = list_pipe:read("*a") or ""
    list_pipe:close()
    if listed == "" then
        return false, "empty_or_invalid_archive"
    end
    local entry_count = 0
    local valid = 0
    for line in listed:gmatch("[^\r\n]+") do
        entry_count = entry_count + 1
        if entry_count > max_entries then
            return false, "archive_too_many_entries"
        end
        local rel, rerr = normalizeArchiveRelPath(line, Updater.PLUGIN_FOLDER)
        if rerr ~= "directory" and rerr ~= "ignored" then
            if not rel then
                return false, rerr or "unsafe_archive_path"
            end
            valid = valid + 1
        end
    end
    if valid == 0 then
        return false, "empty_archive"
    end
    local ok_unzip = os.execute("unzip -o -qq " .. shellQuote(zip_path)
        .. " -d " .. shellQuote(parentDir(stage_dir)) .. " >/dev/null 2>&1")
    if ok_unzip ~= 0 and ok_unzip ~= true then
        return false, "unzip_failed"
    end
    return true, nil
end

function Updater:validateStagedDir(stage_dir)
    for i = 1, #Updater.REQUIRED_FILES do
        local rel = Updater.REQUIRED_FILES[i]
        if not fileExists(stage_dir .. "/" .. rel) then
            return false, "missing_required_file:" .. rel
        end
    end
    local validator = self.validate_lua_fn or function(path)
        local chunk, err = loadfile(path)
        if not chunk then
            return false, err
        end
        return true, nil
    end
    local function checkTree(dir)
        local ok_iter, iter, state = pcall(self.lfs.dir, dir)
        if not ok_iter or not iter then
            return false, "cannot_list_stage"
        end
        for entry in iter, state do
            if entry ~= "." and entry ~= ".." then
                local full = dir .. "/" .. entry
                if isSymlink(full, self.lfs) then
                    return false, "symlink_in_stage"
                elseif isDirectory(full, self.lfs) then
                    local ok_sub, sub_err = checkTree(full)
                    if not ok_sub then
                        return false, sub_err
                    end
                elseif entry:lower():sub(-4) == ".lua" then
                    local ok_lua, lua_err = validator(full)
                    if not ok_lua then
                        return false, "lua_syntax_error:" .. entry .. ":" .. tostring(lua_err)
                    end
                end
            end
        end
        return true, nil
    end
    return checkTree(stage_dir)
end

function Updater:extractAndValidateArchive(session)
    if type(session) ~= "table" or not session.stage_dir then
        return false, "invalid_session"
    end
    local ok_ex, ex_err = self:extractZip(session.zip_path, session.stage_dir)
    if not ok_ex then
        self:cleanupSession(session)
        return false, ex_err or "extract_failed"
    end
    local ok_val, val_err = self:validateStagedDir(session.stage_dir)
    if not ok_val then
        self:cleanupSession(session)
        return false, val_err or "validation_failed"
    end
    return true, nil
end

function Updater:applyUpdate(session)
    if type(session) ~= "table" or not session.stage_dir or not session.backup_dir then
        return false, "invalid_session"
    end
    local live_dicts = self.plugin_dir .. "/dicts"
    local staged_dicts = session.stage_dir .. "/dicts"
    local moved_dicts = false
    local rename = self.rename_fn

    if isDirectory(live_dicts, self.lfs) and not isDirectory(staged_dicts, self.lfs) then
        local ok_d, derr = rename(live_dicts, staged_dicts)
        if not ok_d then
            self:cleanupSession(session)
            return false, "preserve_dicts_failed:" .. tostring(derr)
        end
        moved_dicts = true
    end

    local ok_bak, bak_err = rename(self.plugin_dir, session.backup_dir)
    if not ok_bak then
        if moved_dicts then
            rename(staged_dicts, live_dicts)
        end
        self:cleanupSession(session)
        return false, "backup_failed:" .. tostring(bak_err)
    end

    local ok_swap, swap_err = rename(session.stage_dir, self.plugin_dir)
    if not ok_swap then
        rename(session.backup_dir, self.plugin_dir)
        if moved_dicts then
            rename(staged_dicts, live_dicts)
        end
        self:cleanupSession(session)
        return false, "swap_failed:" .. tostring(swap_err)
    end

    self.current_version = session.manifest.version
    self:cleanupSession(session)
    return true, {
        version = session.manifest.version,
        tag = session.manifest.tag,
    }
end

function Updater:installUpdate(manifest, opts)
    opts = opts or {}
    local on_progress = type(opts.on_progress) == "function" and opts.on_progress or nil
    local ok_prep, session = self:prepareUpdate(manifest)
    if not ok_prep then
        return false, session
    end
    local ok_dl, dl_err = self:downloadArchive(session, opts)
    if not ok_dl then
        return false, dl_err
    end
    if on_progress then
        on_progress("verifying", manifest.zip_size_bytes or 0, manifest.zip_size_bytes or 0)
    end
    local ok_ver, ver_err = self:verifyArchive(session)
    if not ok_ver then
        return false, ver_err
    end
    if on_progress then
        on_progress("extracting", 0, 0)
    end
    local ok_ex, ex_err = self:extractAndValidateArchive(session)
    if not ok_ex then
        return false, ex_err
    end
    if on_progress then
        on_progress("installing", 0, 0)
    end
    return self:applyUpdate(session)
end

return Updater
