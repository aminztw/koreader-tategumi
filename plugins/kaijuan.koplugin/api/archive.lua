-- Internet Archive（中文免借閱公開文本）：強制排除受限借閱項目並鎖定中文館藏
local JSON = require("json")
local Source = require("kaijuan.api.source")
local Book = require("kaijuan.api.book")
local Http = require("kaijuan.util.http")
local StringUtil = require("kaijuan.util.stringutil")
local Settings = require("kaijuan.settings.settings")

local Archive = Source:extend {
    ID = "archive",
    NAME = "公開數位圖書館",
    CAN_BROWSE = true,
}

local SITE = "https://archive.org"
local RESULTS_PER_PAGE = 30

Archive.BROWSE_CATEGORIES = {
    {
        id = "popular",
        title = "熱門公開中文書",
        summary = "依下載次數排序的免費免借閱中文公開文本",
        filter = nil,
    },
    {
        id = "literature",
        title = "古典文學與小說",
        summary = "中文詩詞、古典文學與小說館藏",
        filter = 'subject:("Chinese fiction" OR "Chinese literature" OR "Chinese poetry")',
    },
    {
        id = "history",
        title = "中國歷史與古籍",
        summary = "中國歷史典籍與史料文獻",
        filter = 'subject:("China -- History" OR "Chinese history")',
    },
    {
        id = "philosophy",
        title = "哲學與思想",
        summary = "儒家、道家、佛典與中國哲學著作",
        filter = 'subject:("Philosophy, Chinese" OR "Confucianism" OR "Taoism" OR "Buddhism")',
    },
    {
        id = "taiwan",
        title = "臺灣文獻",
        summary = "與臺灣相關之公開中文書籍與史料",
        filter = '(subject:("Taiwan" OR "Formosa") OR title:("臺灣" OR "台灣"))',
    },
}

local FORMATS = {
    epub = { "EPUB" },
    mobi = { "MOBI" },
    pdf = { "Text PDF", "Image Container PDF" },
    djvu = { "DjVu" },
    txt = { "Text", "DjVuTXT" },
    cbz = { "Comic Book ZIP" },
    cbr = { "Comic Book RAR" },
}

local function formatTerms(file_types)
    file_types = file_types or Settings:getPreferredFileTypes()
    local terms = {}
    for __, ft in ipairs(file_types) do
        for __, fmt in ipairs(FORMATS[ft] or {}) do
            table.insert(terms, '"' .. fmt .. '"')
        end
    end
    if #terms == 0 then
        return { '"EPUB"', '"Text PDF"', '"Image Container PDF"', '"MOBI"', '"Text"' }
    end
    return terms
end

local function values(field)
    local out = {}
    local list = type(field) == "table" and field or { field }
    for __, v in ipairs(list) do
        if type(v) == "number" then
            v = tostring(v)
        end
        if type(v) == "string" then
            local cleaned = StringUtil.stripTags(v)
            if cleaned ~= "" then
                table.insert(out, cleaned)
            end
        end
    end
    return out
end

local function preferredFileType(formats, file_types)
    file_types = file_types or Settings:getPreferredFileTypes()
    local has = {}
    for __, fmt in ipairs(formats) do
        has[fmt:lower()] = true
    end
    for __, ft in ipairs(file_types) do
        for __, fmt in ipairs(FORMATS[ft] or {}) do
            if has[fmt:lower()] then
                return ft
            end
        end
    end
    for ft, list in pairs(FORMATS) do
        for __, fmt in ipairs(list) do
            if has[fmt:lower()] then
                return ft
            end
        end
    end
    return nil
end

function Archive.buildQuery(query, file_types)
    local clauses = {}
    local cleaned = StringUtil.trim((query or ""):gsub('[\\"]', " "))
    for word in cleaned:gmatch("%S+") do
        if word:find("[%w\128-\255]") then
            table.insert(clauses, string.format('(title:"%s" OR creator:"%s")', word, word))
        end
    end
    table.insert(clauses, "mediatype:texts")
    table.insert(clauses, "NOT access-restricted-item:true")
    table.insert(clauses, 'language:("chi" OR "zho" OR "Chinese")')
    table.insert(clauses, "format:(" .. table.concat(formatTerms(file_types), " OR ") .. ")")
    return table.concat(clauses, " AND ")
end

local function buildAdvancedSearchUrl(query, page)
    page = page or 1
    local params = {
        "q=" .. StringUtil.urlEncode(query),
        "fl%5B%5D=identifier",
        "fl%5B%5D=title",
        "fl%5B%5D=creator",
        "fl%5B%5D=year",
        "fl%5B%5D=language",
        "fl%5B%5D=format",
        "sort%5B%5D=downloads%20desc",
        "rows=" .. tostring(RESULTS_PER_PAGE),
        "page=" .. tostring(page),
        "output=json",
    }
    return SITE .. "/advancedsearch.php?" .. table.concat(params, "&")
end

function Archive.buildSearchUrl(query, page, file_types)
    return buildAdvancedSearchUrl(Archive.buildQuery(query, file_types), page)
end

function Archive.parseResults(body, page, file_types)
    page = page or 1
    local ok, data = pcall(JSON.decode, body)
    local response = ok and type(data) == "table" and data.response
    if type(response) ~= "table" or type(response.docs) ~= "table" then
        return nil, "無法解析公開數位圖書館回應"
    end

    local books = {}
    for __, doc in ipairs(response.docs) do
        if type(doc) == "table" then
            local identifier = values(doc.identifier)[1]
            local title = values(doc.title)[1]
            local file_type = preferredFileType(values(doc.format), file_types)
            if identifier and identifier:find("^[%w%._%-]+$") and title and file_type then
                local year = (values(doc.year)[1] or ""):match("^%d%d%d%d$")
                local authors = table.concat(values(doc.creator), ", ")
                table.insert(
                    books,
                    Book.new(Archive.ID, {
                        id = "ia_" .. identifier,
                        identifier = identifier,
                        title = title,
                        authors = authors ~= "" and authors or nil,
                        year = (year and year ~= "0000") and year or nil,
                        language = "中文",
                        file_type = file_type,
                        image_url = string.format("%s/services/img/%s", SITE, identifier),
                    }, identifier)
                )
            end
        end
    end

    local total = tonumber(response.numFound) or 0
    local next_page = (page * RESULTS_PER_PAGE < total) and (page + 1) or nil
    return books, nil, next_page
end

local function encodePath(path)
    local parts = {}
    for part in path:gmatch("[^/]+") do
        table.insert(parts, StringUtil.urlEncode(part))
    end
    return table.concat(parts, "/")
end

function Archive.pickFile(files, file_type)
    if type(files) ~= "table" then
        return nil
    end
    for __, fmt in ipairs(FORMATS[file_type] or {}) do
        for __, file in ipairs(files) do
            if
                type(file) == "table"
                and type(file.format) == "string"
                and file.format:lower() == fmt:lower()
                and StringUtil.assertValidString(file.name)
                and file.private ~= true
                and file.private ~= "true"
            then
                return file
            end
        end
    end
    return nil
end

function Archive:search(query, page)
    page = page or 1
    query = StringUtil.trim(query)
    if query == "" then
        return {}, nil, nil
    end
    local file_types = Settings:getPreferredFileTypes()
    local url = Archive.buildSearchUrl(query, page, file_types)
    local body, err, status = Http.getBody(url)
    if not body or (status and status >= 400) then
        return nil, err or string.format("公開數位圖書館回應錯誤（HTTP %s）", tostring(status))
    end
    return Archive.parseResults(body, page, file_types)
end

local function findBrowseCategory(category_id)
    for __, cat in ipairs(Archive.BROWSE_CATEGORIES) do
        if cat.id == category_id then
            return cat
        end
    end
    return nil
end

function Archive.buildCategoryQuery(category_id, file_types)
    local cat = findBrowseCategory(category_id)
    local clauses = {
        "mediatype:texts",
        "NOT access-restricted-item:true",
        'language:("chi" OR "zho" OR "Chinese")',
        "format:(" .. table.concat(formatTerms(file_types), " OR ") .. ")",
    }
    if cat and cat.filter then
        table.insert(clauses, cat.filter)
    end
    return table.concat(clauses, " AND ")
end

function Archive.buildCategoryUrl(category_id, page, file_types)
    return buildAdvancedSearchUrl(Archive.buildCategoryQuery(category_id, file_types), page)
end

function Archive:needsOnline(url)
    return url ~= nil and url ~= ""
end

function Archive:browse(url)
    if not url or url == "" then
        local folders = {}
        for __, cat in ipairs(Archive.BROWSE_CATEGORIES) do
            table.insert(folders, {
                id = "ia_cat_" .. cat.id,
                title = cat.title,
                summary = cat.summary,
                url = "archive:cat:" .. cat.id .. ":1",
                is_folder = true,
            })
        end
        return {
            title = "公開數位圖書館中文書架",
            folders = folders,
            books = {},
            next_url = nil,
        },
            nil
    end

    local cat_id, page_str = url:match("^archive:cat:([%w_%-]+):(%d+)$")
    local cat = cat_id and findBrowseCategory(cat_id)
    local page = tonumber(page_str)
    if not cat or not page or page < 1 then
        return nil, "無效的公開數位圖書館書架路徑"
    end

    local file_types = Settings:getPreferredFileTypes()
    local api_url = Archive.buildCategoryUrl(cat_id, page, file_types)
    local body, err, status = Http.getBody(api_url)
    if not body or (status and status >= 400) then
        return nil, err or string.format("公開數位圖書館回應錯誤（HTTP %s）", tostring(status))
    end

    local books, parse_err, next_page = Archive.parseResults(body, page, file_types)
    if not books then
        return nil, parse_err
    end

    local next_url = next_page and ("archive:cat:" .. cat_id .. ":" .. tostring(next_page)) or nil
    return {
        title = "公開數位圖書館 · " .. cat.title,
        folders = {},
        books = books,
        next_url = next_url,
    },
        nil
end

function Archive:resolveDownload(book)
    local identifier = book.identifier
    if not StringUtil.assertValidString(identifier) then
        return nil, "缺少公開數位圖書館館藏識別碼"
    end
    local meta_url = string.format("%s/metadata/%s/files", SITE, identifier)
    local body, err, status = Http.getBody(meta_url)
    if not body or (status and status >= 400) then
        return nil, err or string.format("無法取得公開數位圖書館檔案清單（HTTP %s）", tostring(status))
    end
    local ok, data = pcall(JSON.decode, body)
    if not ok or type(data) ~= "table" then
        return nil, "無法解析公開數位圖書館檔案清單"
    end
    local file_type = book.file_type or "pdf"
    local file = Archive.pickFile(data.result, file_type)
    if not file then
        return nil, string.format("公開數位圖書館目前無可下載的 %s 檔案", file_type:upper())
    end
    local url = string.format("%s/download/%s/%s", SITE, identifier, encodePath(file.name))
    return url, nil, {
        file_type = file_type,
        md5 = file.md5,
        bytes = tonumber(file.size),
    }
end

return Archive
