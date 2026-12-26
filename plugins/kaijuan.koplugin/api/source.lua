-- 書源基底類別：統一 search / browse / resolveDownload 介面
local Source = {
    ID = nil,
    NAME = "未知書源",
    CAN_BROWSE = false,
}
Source.__index = Source

function Source:extend(fields)
    fields.__index = fields
    return setmetatable(fields, self)
end

-- 回傳 books, err, next_page, folders
function Source:search(query, page)
    error(tostring(self.NAME) .. " 尚未實作 search")
end

-- 是否需先連網才能瀏覽指定路徑（預設為需要）
function Source:needsOnline(url)
    return true
end

-- 回傳 { title, folders = {}, books = {}, next_url }, err
function Source:browse(url)
    return nil, tostring(self.NAME) .. " 不支援分類瀏覽"
end

-- 回傳 download_url, err, opts（例如 timeout, auth, md5, bytes）
function Source:resolveDownload(book)
    error(tostring(self.NAME) .. " 尚未實作 resolveDownload")
end

return Source
