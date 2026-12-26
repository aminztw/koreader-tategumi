-- Project Gutenberg（古騰堡計畫中文公領域館藏）：透過 OPDS 固定篩選 l.zh
local Source = require("kaijuan.api.source")
local Book = require("kaijuan.api.book")
local Http = require("kaijuan.util.http")
local StringUtil = require("kaijuan.util.stringutil")
local Settings = require("kaijuan.settings.settings")

local Gutenberg = Source:extend {
    ID = "gutenberg",
    NAME = "古騰堡中文書庫",
    CAN_BROWSE = true,
}

local SITE = "https://www.gutenberg.org"
local RESULTS_PER_PAGE = 25

local FILES = {
    epub = { "%.epub3%.images$", "%.epub%.images$", "%.epub%.noimages$" },
    mobi = { "%.kindle%.images$", "%.kindle%.noimages$" },
    txt = {},
}

local RECORDING_ICON = "eNq1lUtsXFcZx3/n3HMfc+dhz9gZ221tx00ndjMp"

local function preferredFileType(file_types)
    file_types = file_types or Settings:getPreferredFileTypes()
    for __, ft in ipairs(file_types) do
        if FILES[ft] then
            return ft
        end
    end
    return "epub"
end

function Gutenberg.buildSearchUrl(query, page)
    page = page or 1
    local trimmed = StringUtil.trim(query or "")
    local full_query = trimmed ~= "" and (trimmed .. " l.zh") or "l.zh"
    local params = { "query=" .. StringUtil.urlEncode(full_query) }
    if page > 1 then
        table.insert(params, "start_index=" .. tostring((page - 1) * RESULTS_PER_PAGE + 1))
    end
    return SITE .. "/ebooks/search.opds/?" .. table.concat(params, "&")
end

local function stripLanguageSuffix(title)
    local cleaned = title:match("^(.-)%s*%(Chinese%)$")
    return (cleaned and cleaned ~= "") and cleaned or title
end

function Gutenberg.parseResults(body, file_types)
    if type(body) ~= "string" or not body:find("<feed", 1, true) then
        return nil, "無法解析古騰堡中文書庫 OPDS"
    end
    local file_type = preferredFileType(file_types)
    local books = {}
    for entry in body:gmatch("<entry>(.-)</entry>") do
        local id = tonumber(entry:match("<id>https?://www%.gutenberg%.org/ebooks/(%d+)%.opds</id>"))
        local title = StringUtil.stripTags(entry:match("<title>(.-)</title>") or "")
        local is_recording = entry:find(RECORDING_ICON, 1, true) ~= nil
        if id and title ~= "" and not is_recording then
            title = stripLanguageSuffix(title)
            local content = StringUtil.stripTags(entry:match("<content[^>]*>(.-)</content>") or "")
            local authors = content:find("^%d+ downloads?$") and nil or (content ~= "" and content or nil)
            local book_id = "pg_" .. tostring(id)
            table.insert(
                books,
                Book.new(Gutenberg.ID, {
                    id = book_id,
                    gutenberg_id = id,
                    title = title,
                    authors = authors,
                    language = "中文",
                    file_type = file_type,
                    image_url = string.format("%s/cache/epub/%d/pg%d.cover.medium.jpg", SITE, id, id),
                }, book_id)
            )
        end
    end

    local next_url = body:match('<link[^>]*rel="next"[^>]*href="([^"]+)"')
        or body:match('<link[^>]*href="([^"]+)"[^>]*rel="next"')
    if next_url then
        next_url = StringUtil.absoluteUrl(SITE, StringUtil.convertHtmlToText(next_url))
    end
    return books, nil, next_url
end

function Gutenberg.findFile(body, file_type, id)
    local files = {}
    for link in body:gmatch("<link [^>]*>") do
        if link:find('rel="http://opds%-spec%.org/acquisition"') then
            local href = link:match('href="([^"]+)"')
            if href then
                table.insert(files, {
                    url = StringUtil.convertHtmlToText(href),
                    bytes = tonumber(link:match('length="(%d+)"')),
                })
            end
        end
    end
    if file_type == "txt" and #files > 0 then
        return string.format("%s/ebooks/%d.txt.utf-8", SITE, id), nil
    end
    for __, pattern in ipairs(FILES[file_type] or {}) do
        for __, file in ipairs(files) do
            if file.url:find(pattern) and StringUtil.isSafeUrl(file.url) then
                return file.url, file.bytes
            end
        end
    end
    return nil, nil
end

function Gutenberg:search(query, page)
    page = page or 1
    local url = Gutenberg.buildSearchUrl(query, page)
    local body, err, status = Http.getBody(url)
    if not body or (status and status >= 400) then
        return nil, err or string.format("古騰堡中文書庫回應錯誤（HTTP %s）", tostring(status))
    end
    local books, parse_err, next_url = Gutenberg.parseResults(body, Settings:getPreferredFileTypes())
    if not books then
        return nil, parse_err
    end
    local next_page = next_url and (page + 1) or nil
    return books, nil, next_page
end

function Gutenberg:browse(url)
    url = url or Gutenberg.buildSearchUrl("", 1)
    local body, err, status = Http.getBody(url)
    if not body or (status and status >= 400) then
        return nil, err or string.format("古騰堡中文書庫回應錯誤（HTTP %s）", tostring(status))
    end
    local books, parse_err, next_url = Gutenberg.parseResults(body, Settings:getPreferredFileTypes())
    if not books then
        return nil, parse_err
    end
    return {
        title = "古騰堡中文書庫",
        folders = {},
        books = books,
        next_url = next_url,
    }, nil
end

function Gutenberg:resolveDownload(book)
    local id = tonumber(book.gutenberg_id)
    if not id then
        return nil, "缺少古騰堡中文書庫書籍編號"
    end
    local entry_url = string.format("%s/ebooks/%d.opds", SITE, id)
    local body, err, status = Http.getBody(entry_url)
    if not body or (status and status >= 400) or not body:find("<feed", 1, true) then
        return nil, err or string.format("無法取得古騰堡中文書庫書籍資訊（HTTP %s）", tostring(status))
    end
    if body:find('<category [^>]*term="Sound"') then
        return nil, "此項目為有聲書，已略過"
    end
    local file_type = book.file_type or "epub"
    local url, bytes = Gutenberg.findFile(body, file_type, id)
    if url then
        return url, nil, { file_type = file_type, bytes = bytes }
    end
    for __, other in ipairs(Settings:getPreferredFileTypes()) do
        if other ~= file_type then
            local alt_url, alt_bytes = Gutenberg.findFile(body, other, id)
            if alt_url then
                book.file_type = other
                return alt_url, nil, { file_type = other, bytes = alt_bytes }
            end
        end
    end
    return nil, string.format("古騰堡中文書庫未提供 %s 格式", file_type:upper())
end

return Gutenberg
