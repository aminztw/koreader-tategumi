-- 驗證下載檔案是否為預期的電子書格式，阻擋 HTML/JSON 錯誤頁與下載截斷的壞檔
local FileCheck = {}

local HEAD_SIZE = 1024
local TAIL_SIZE = 22 + 65535
local ZIP = "PK\3\4"

local STARTS = {
    epub = { ZIP },
    cbz = { ZIP },
    docx = { ZIP },
    odt = { ZIP },
    htmlz = { ZIP },
    fb2 = { "<?xml", "<FictionBook", ZIP },
    djvu = { "AT&TFORM" },
    cbr = { "Rar!", ZIP, "7z\188\175\39\28" },
    rtf = { "{\\rtf" },
    chm = { "ITSF" },
    jpg = { "\255\216\255" },
    tif = { "II*\0", "MM\0*" },
}

local PALM_TYPES = { mobi = true, azw = true, azw3 = true, prc = true }
local WEB_PAGE_STARTS = { "<!doctype html", "<html", "<head", "<body", "<script", "<meta", "<title" }

function FileCheck.head(path)
    local f = io.open(path, "rb")
    if not f then
        return nil
    end
    local head = f:read(HEAD_SIZE)
    f:close()
    return head or ""
end

local function textStart(head)
    return (head:gsub("^\239\187\191", ""):gsub("^%s+", ""))
end

local function startsWith(s, prefix)
    return s:sub(1, #prefix) == prefix
end

function FileCheck.isWebPage(head)
    if type(head) ~= "string" then
        return false
    end
    local start = textStart(head)
    local lower = start:lower()
    for __, prefix in ipairs(WEB_PAGE_STARTS) do
        if startsWith(lower, prefix) then
            return true
        end
    end
    if startsWith(lower, "<?xml") and (lower:find("<!doctype html", 1, true) or lower:find("<html", 1, true)) then
        return true
    end
    return start:find('^{%s*["}]') ~= nil or start:find('^%[%s*[{"%]]') ~= nil
end

function FileCheck.isFileType(head, file_type)
    if type(head) ~= "string" or type(file_type) ~= "string" then
        return nil
    end
    file_type = file_type:lower()
    if file_type == "pdf" then
        return head:find("%PDF-", 1, true) ~= nil
    end
    if PALM_TYPES[file_type] then
        local palm_type = head:sub(61, 68)
        return palm_type == "BOOKMOBI" or palm_type == "TEXtREAd"
    end
    local starts = STARTS[file_type]
    if not starts then
        return nil
    end
    local start = textStart(head)
    for __, file_start in ipairs(starts) do
        if startsWith(head, file_start) or startsWith(start, file_start) then
            return true
        end
    end
    return false
end

function FileCheck.isImage(head)
    if type(head) ~= "string" then
        return false
    end
    return startsWith(head, "\255\216\255")
        or startsWith(head, "\137PNG\r\n\26\n")
        or startsWith(head, "GIF8")
        or (startsWith(head, "RIFF") and head:sub(9, 12) == "WEBP")
end

function FileCheck.pageTitle(head)
    if type(head) ~= "string" then
        return nil
    end
    local title = head:match("<[Tt][Ii][Tt][Ll][Ee][^>]*>([^<]*)")
    title = title and title:gsub("%s+", " "):match("^ ?(.-) ?$")
    return (title and title ~= "") and title or nil
end

function FileCheck.problem(path, file_type)
    local head = FileCheck.head(path)
    if not head then
        return nil
    end
    local function shown()
        return FileCheck.pageTitle(head) or head:sub(1, 80):gsub("[^%w%p ]", "?")
    end
    if file_type ~= "htm" and file_type ~= "html" and FileCheck.isWebPage(head) then
        return "web page", shown()
    end
    if FileCheck.isFileType(head, file_type) == false then
        return "file type", shown()
    end
    return nil
end

function FileCheck.isCutOff(path)
    local f = io.open(path, "rb")
    if not f then
        return false
    end
    local head = f:read(HEAD_SIZE) or ""
    local size = f:seek("end") or 0
    f:seek("set", math.max(0, size - TAIL_SIZE))
    local tail = f:read("*a") or ""
    f:close()
    if startsWith(head, ZIP) then
        return not tail:find("PK\5\6", 1, true)
    elseif FileCheck.isFileType(head, "pdf") then
        return not (tail:find("%%EOF", 1, true) or tail:find("startxref", 1, true))
    end
    return false
end

FileCheck.MIN_FREE_BYTES = 2 * 1024 * 1024
FileCheck.UNKNOWN_SIZE_MIN_FREE_BYTES = 5 * 1024 * 1024

local free_space_cmd_fn = nil

function FileCheck.setFreeSpaceCommand(fn)
    free_space_cmd_fn = fn
end

local function shellQuote(str)
    return "'" .. tostring(str):gsub("'", "'\\''") .. "'"
end

local function dirExists(path)
    local ok_lfs, lfs = pcall(require, "libs/libkoreader-lfs")
    if not (ok_lfs and lfs and type(lfs.attributes) == "function") then
        ok_lfs, lfs = pcall(require, "lfs")
    end
    if ok_lfs and lfs and type(lfs.attributes) == "function" then
        local ok, mode = pcall(lfs.attributes, path, "mode")
        if ok then
            return mode == "directory"
        end
    end
    local res = os.execute("test -d " .. shellQuote(path))
    return res == 0 or res == true
end

function FileCheck.parseDfFreeBytes(output)
    if type(output) ~= "string" or output == "" then
        return nil
    end
    local line_no = 0
    for line in output:gmatch("[^\r\n]+") do
        line_no = line_no + 1
        if line_no >= 2 then
            local cols = {}
            for col in line:gmatch("%S+") do
                table.insert(cols, col)
            end
            -- POSIX df -Pk 欄位：Filesystem, 1024-blocks, Used, Available, Capacity, Mounted
            local avail_kb = tonumber(cols[4])
            if avail_kb and avail_kb >= 0 then
                return avail_kb * 1024
            end
        end
    end
    return nil
end

function FileCheck.getFreeSpaceBytes(dir)
    if type(dir) ~= "string" or dir == "" then
        return nil
    end
    local cur = dir:gsub("[/\\]+$", "")
    if cur == "" then
        cur = "/"
    end
    while cur and cur ~= "" do
        if dirExists(cur) then
            break
        end
        local parent = cur:match("^(.*)/[^/]+$")
        if not parent then
            cur = nil
            break
        end
        cur = (parent == "") and "/" or parent
    end
    if not cur then
        return nil
    end
    local cmd = "df -Pk " .. shellQuote(cur) .. " 2>/dev/null"
    local out
    if free_space_cmd_fn then
        out = free_space_cmd_fn(cmd, cur)
    else
        local fh = io.popen(cmd, "r")
        if fh then
            out = fh:read("*a")
            fh:close()
        end
    end
    return FileCheck.parseDfFreeBytes(out)
end

function FileCheck.checkDownloadSpace(dir, total_bytes)
    local free_bytes = FileCheck.getFreeSpaceBytes(dir)
    if free_bytes == nil then
        return true, nil
    end
    local known = tonumber(total_bytes)
    local required = (known and known > 0) and (known + FileCheck.MIN_FREE_BYTES)
        or FileCheck.UNKNOWN_SIZE_MIN_FREE_BYTES
    local info = {
        free_bytes = free_bytes,
        required_bytes = required,
    }
    if free_bytes < required then
        return false, info
    end
    return true, info
end

return FileCheck
