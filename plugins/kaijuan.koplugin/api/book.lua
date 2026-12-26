-- 統一書籍資料模型、檔案大小格式化與中文安全存檔路徑
local StringUtil = require("kaijuan.util.stringutil")
local ZhUtil = require("kaijuan.util.zhutil")

local Book = {}

local UNITS = { [""] = 1, k = 1024, m = 1024 * 1024, g = 1024 * 1024 * 1024 }

function Book.new(source, fields, fallback_title)
    local book = { source = source }
    for k, v in pairs(fields or {}) do
        book[k] = v
    end
    local raw_title = fields and fields.title or ""
    local file_title = ZhUtil.cleanFileName(raw_title)
    book.title = file_title ~= "" and file_title or (fallback_title or "book")
    book.display_title = StringUtil.trim(StringUtil.collapseWhitespace(raw_title))
    if book.display_title == "" then
        book.display_title = book.title
    end
    book.authors = StringUtil.assertValidString(fields and fields.authors) and fields.authors or "未知作者"
    book.file_type = type(fields and fields.file_type) == "string" and fields.file_type:lower() or "epub"
    return book
end

function Book.formatSize(bytes)
    bytes = tonumber(bytes)
    if not bytes or bytes <= 0 then
        return nil
    end
    if bytes < 1024 * 1024 then
        return string.format("%d kB", math.max(1, math.floor(bytes / 1024 + 0.5)))
    end
    return string.format("%.1f MB", bytes / (1024 * 1024))
end

function Book.parseSize(size)
    local number, unit = tostring(size or ""):lower():match("^%s*([%d%.]+)%s*([kmg]?)i?b%s*$")
    number = tonumber(number)
    return (number and number > 0) and (number * UNITS[unit]) or nil
end

function Book.fileName(book)
    local base = ZhUtil.cleanFileName(book.title or book.display_title or "book")
    if base == "" then
        base = "book"
    end
    local ext = (book.file_type or "epub"):lower():gsub("[^%w]", "")
    if ext == "" then
        ext = "epub"
    end
    return base .. "." .. ext
end

function Book.path(book, folder)
    local dir = (folder or "."):gsub("/+$", "")
    return dir .. "/" .. Book.fileName(book)
end

-- 檢查下載資料夾中是否已有非空同名書檔；有則回傳完整路徑，否則回傳 nil
function Book.existingPath(book, folder)
    if type(book) ~= "table" then
        return nil
    end
    local path = Book.path(book, folder)
    local f = io.open(path, "rb")
    if not f then
        return nil
    end
    local size = f:seek("end") or 0
    f:close()
    if size > 0 then
        return path
    end
    return nil
end

return Book
