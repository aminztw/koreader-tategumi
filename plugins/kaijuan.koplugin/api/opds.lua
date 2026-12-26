-- 通用 OPDS 1.2 書源：支援自動探索、OpenSearch 搜尋、多層分類瀏覽（相容 Calibre / Calibre-Web / Kavita / Komga / 靜態 OPDS）
local Source = require("kaijuan.api.source")
local Book = require("kaijuan.api.book")
local Http = require("kaijuan.util.http")
local OpdsFeed = require("kaijuan.util.opdsfeed")
local StringUtil = require("kaijuan.util.stringutil")
local Settings = require("kaijuan.settings.settings")

local OpdsSource = Source:extend {
    CAN_BROWSE = true,
}

OpdsSource.CALIBRE = "calibre"
OpdsSource.CALIBRE_WEB = "calibre-web"
OpdsSource.OPDS = "opds"

local MIME_TYPES = {
    ["application/epub+zip"] = "epub",
    ["application/epub"] = "epub",
    ["application/x-mobipocket-ebook"] = "mobi",
    ["application/x-mobi8-ebook"] = "azw",
    ["application/vnd.amazon.mobi8-ebook"] = "azw",
    ["application/vnd.amazon.ebook"] = "azw",
    ["application/pdf"] = "pdf",
    ["application/x-cbz"] = "cbz",
    ["application/vnd.comicbook+zip"] = "cbz",
    ["application/x-cbr"] = "cbr",
    ["application/vnd.comicbook-rar"] = "cbr",
    ["text/plain"] = "txt",
    ["application/x-fictionbook+xml"] = "fb2",
    ["application/fb2+zip"] = "fb2",
}

local function authOf(library)
    if library and StringUtil.assertValidString(library.username) then
        return { username = library.username, password = library.password or "" }
    end
    return nil
end

function OpdsSource.kindOf(feed)
    local uri = (feed and feed.author_uri or ""):lower()
    if uri:find("calibre-ebook.com", 1, true) then
        return OpdsSource.CALIBRE
    elseif uri:find("calibre-web", 1, true) then
        return OpdsSource.CALIBRE_WEB
    end
    return OpdsSource.OPDS
end

function OpdsSource.new(source_id, library)
    return setmetatable({
        ID = source_id,
        NAME = library.name or library.url,
        CAN_BROWSE = true,
        library = library,
        next_urls = {},
    }, OpdsSource)
end

local function acquisitionFileType(acq)
    local mime = (acq.type or ""):match("^[^;%s]+") or ""
    if MIME_TYPES[mime] then
        return MIME_TYPES[mime]
    end
    local title = (acq.title or ""):lower():match("^%s*(%w+)%s*$")
    if title == "azw3" then
        return "azw"
    end
    if title then
        return title
    end
    local ext = (acq.url or ""):match("%.([%w]+)%f[?#%z]")
    return ext and ext:lower() or "epub"
end

local INDIRECT_MIME_TYPES = {
    ["text/html"] = true,
    ["application/xhtml+xml"] = true,
}

function OpdsSource:pickAcquisition(acquisitions)
    local by_type = {}
    local first
    local first_indirect
    for __, acq in ipairs(acquisitions or {}) do
        if StringUtil.isSafeUrl(acq.url) then
            local mime = ((acq.type or ""):match("^[^;%s]+") or ""):lower()
            if INDIRECT_MIME_TYPES[mime] then
                first_indirect = first_indirect or {
                    url = acq.url,
                    file_type = "epub",
                    is_indirect = true,
                    indirect_title = acq.title,
                }
            else
                local ft = acquisitionFileType(acq)
                if not by_type[ft] then
                    by_type[ft] = { url = acq.url, file_type = ft, bytes = acq.length }
                end
                first = first or by_type[ft]
            end
        end
    end
    for __, preferred in ipairs(Settings:getPreferredFileTypes()) do
        if by_type[preferred] then
            return by_type[preferred]
        end
    end
    return first or first_indirect
end

function OpdsSource:parseFeed(body, base_url)
    local feed = OpdsFeed.parse(body, base_url)
    if not feed then
        return nil, "內容不是有效的 OPDS Atom Feed"
    end

    local folders = {}
    for __, entry in ipairs(feed.folders) do
        if StringUtil.isSafeUrl(entry.folder_url) then
            table.insert(folders, {
                id = entry.id or entry.folder_url,
                title = entry.title or "未命名目錄",
                summary = entry.summary,
                url = entry.folder_url,
                is_folder = true,
            })
        end
    end

    local books = {}
    for __, entry in ipairs(feed.books) do
        local chosen = self:pickAcquisition(entry.acquisitions)
        if chosen and entry.title then
            local id = self.ID .. "_" .. (entry.id or chosen.url):gsub("[^%w%-]", "_"):sub(1, 100)
            local date = entry.issued or entry.published or ""
            local year = tonumber(date:match("^(%d%d%d%d)"))
            table.insert(
                books,
                Book.new(self.ID, {
                    id = id,
                    title = entry.title,
                    authors = #entry.authors > 0 and table.concat(entry.authors, ", ") or nil,
                    year = (year and year >= 1000) and tostring(year) or nil,
                    description = entry.summary,
                    file_type = chosen.file_type,
                    file_size = Book.formatSize(chosen.bytes),
                    bytes = chosen.bytes,
                    download_url = (not chosen.is_indirect) and chosen.url or nil,
                    is_indirect = chosen.is_indirect == true or nil,
                    indirect_url = chosen.is_indirect and chosen.url or nil,
                    indirect_title = chosen.is_indirect and chosen.indirect_title or nil,
                    image_url = entry.thumbnail or entry.image,
                }, id)
            )
        end
    end

    return {
        title = feed.title or self.NAME,
        folders = folders,
        books = books,
        next_url = (feed.next_url and StringUtil.isSafeUrl(feed.next_url)) and feed.next_url or nil,
    }, nil
end

function OpdsSource:buildSearchUrl(query, page)
    page = page or 1
    if page > 1 then
        return self.next_urls[query .. "\n" .. tostring(page)]
    end
    local tmpl = self.library and self.library.search_url
    if not StringUtil.assertValidString(tmpl) then
        return nil
    end
    local encoded = StringUtil.urlEncode(StringUtil.trim(query))
    return (
        tmpl:gsub("{([^}]*)}", function(param)
            local optional = param:find("%?$") ~= nil
            local name = param:gsub("%?$", ""):gsub("^.*:", "")
            if name == "searchTerms" then
                return encoded
            elseif (name == "startPage" or name == "startIndex") and not optional then
                return tostring(page)
            end
            return ""
        end)
    )
end

function OpdsSource:browse(url)
    url = url or (self.library and self.library.url)
    if not StringUtil.isSafeUrl(url) then
        return nil, "書庫網址無效"
    end
    local body, err, status = Http.getBody(url, { auth = authOf(self.library) })
    if status == 401 then
        return nil, "書庫驗證失敗，請檢查帳號與密碼"
    end
    if not body or (status and status >= 400) then
        return nil, err or string.format("%s 回應錯誤（HTTP %s）", self.NAME, tostring(status))
    end
    return self:parseFeed(body, url)
end

function OpdsSource:search(query, page)
    page = page or 1
    query = StringUtil.trim(query or "")
    if query == "" then
        return {}, nil, nil, {}
    end
    local url = self:buildSearchUrl(query, page)
    if not url then
        return nil, "此 OPDS 書庫未提供搜尋網址"
    end
    local body, err, status = Http.getBody(url, { auth = authOf(self.library) })
    if status == 404 and self.library.kind == OpdsSource.CALIBRE then
        return {}, nil, nil, {}
    end
    if status == 401 then
        return nil, "書庫驗證失敗，請檢查帳號與密碼"
    end
    if not body or (status and status >= 400) then
        return nil, err or string.format("%s 回應錯誤（HTTP %s）", self.NAME, tostring(status))
    end
    local parsed, parse_err = self:parseFeed(body, url)
    if not parsed then
        return nil, parse_err
    end
    local next_page = nil
    if parsed.next_url then
        next_page = page + 1
        self.next_urls[query .. "\n" .. tostring(next_page)] = parsed.next_url
    end
    return parsed.books, nil, next_page, parsed.folders
end

function OpdsSource:resolveDownload(book)
    if book and book.is_indirect then
        return nil, "此書需前往外部網頁取得：" .. tostring(book.indirect_url or "")
    end
    if not StringUtil.isSafeUrl(book.download_url) then
        return nil, "缺少有效的下載連結"
    end
    return book.download_url, nil, {
        auth = authOf(self.library),
        file_type = book.file_type,
        bytes = book.bytes,
    }
end

local function findSearchUrl(feed, base_url, auth)
    for __, link in ipairs(feed.links or {}) do
        if
            link.rel == "search"
            and link.href:find("{searchTerms}", 1, true)
            and (link.type or ""):find("application/atom+xml", 1, true)
        then
            return StringUtil.absoluteUrl(base_url, link.href)
        end
    end
    for __, link in ipairs(feed.links or {}) do
        if link.rel == "search" and (link.type or ""):find("opensearchdescription", 1, true) then
            local desc_url = StringUtil.absoluteUrl(base_url, link.href)
            if desc_url and StringUtil.isSafeUrl(desc_url) then
                local body = Http.getBody(desc_url, { auth = auth })
                local tmpl = OpdsFeed.searchTemplate(body)
                if tmpl then
                    return StringUtil.absoluteUrl(desc_url, tmpl)
                end
            end
        end
    end
    return nil
end

-- 自動探索 OPDS 書庫：若輸入網址不是 feed 且不含 /opds，會自動補上 /opds 重試
function OpdsSource.discover(url, login)
    url = StringUtil.trim(url or "")
    if not url:match("^https?://") then
        url = "http://" .. url
    end
    if not StringUtil.isSafeUrl(url) then
        return nil, "書庫網址格式無效"
    end
    local auth = (login and StringUtil.assertValidString(login.username))
            and { username = login.username, password = login.password or "" }
        or nil

    local function tryFetch(target)
        local body, err, status = Http.getBody(target, { auth = auth })
        if status == 401 then
            return nil, "需要正確的帳號與密碼"
        end
        if not body or (status and status >= 400) then
            return nil, err or string.format("伺服器回應錯誤（HTTP %s）", tostring(status))
        end
        local feed = OpdsFeed.parse(body, target)
        if not feed then
            return nil, nil
        end
        return feed, nil
    end

    local feed, err = tryFetch(url)
    local feed_url = url
    if not feed and not err and not url:find("/opds", 1, true) then
        local path, query = url:match("^([^?]*)(.*)$")
        local alt_url = path:gsub("/*$", "") .. "/opds" .. query
        feed, err = tryFetch(alt_url)
        if feed then
            feed_url = alt_url
        end
    end
    if not feed then
        return nil, err or "該網址未找到有效的 OPDS 目錄"
    end

    local search_url = findSearchUrl(feed, feed_url, auth)
    return {
        name = feed.title or StringUtil.siteOf(feed_url) or feed_url,
        url = feed_url,
        kind = OpdsSource.kindOf(feed),
        search_url = search_url,
    }, nil
end

return OpdsSource
