-- 維基文庫（Chinese Wikisource）：透過 MediaWiki API 搜尋，透過 WS-Export 匯出乾淨 EPUB 3 / TXT
local JSON = require("json")
local Source = require("kaijuan.api.source")
local Book = require("kaijuan.api.book")
local Http = require("kaijuan.util.http")
local StringUtil = require("kaijuan.util.stringutil")
local Settings = require("kaijuan.settings.settings")
local Cache = require("kaijuan.util.cache")

local Wikisource = Source:extend {
    ID = "wikisource",
    NAME = "維基文庫",
    CAN_BROWSE = true,
}

local API_BASE = "https://zh.wikisource.org/w/api.php"
local WS_EXPORT_BASE = "https://ws-export.wmcloud.org/"
local RESULTS_PER_PAGE = 20
local CATEGORY_LIMIT = 30
local EXPORT_TIMEOUT = 90
local CATEGORY_CACHE_TTL = 300

local category_cache = Cache.new(CATEGORY_CACHE_TTL, 32)

function Wikisource.clearCache()
    category_cache:clear()
end

function Wikisource:needsOnline(url)
    return url ~= nil and url ~= "" and url ~= "wikisource:classics"
end

Wikisource.BROWSE_CATEGORIES = {
    {
        key = "classics",
        title = "必讀古典名著",
        summary = "20 部精選中文古典名著，免等待直接挑選下載",
    },
    {
        key = "cat:Category:章回小說",
        title = "古典小說",
        summary = "明清古典章回演義與通俗小說",
    },
    {
        key = "cat:Category:詩集",
        title = "古典詩集",
        summary = "歷代詩人詩集與經典詩選",
    },
    {
        key = "cat:Category:詞集",
        title = "宋詞與詞集",
        summary = "歷代詞集與經典詞選",
    },
    {
        key = "cat:Category:正史",
        title = "古代歷史",
        summary = "歷代官修與重要史書典籍",
    },
    {
        key = "cat:Category:子部",
        title = "諸子百家",
        summary = "諸子思想、兵法、筆記與雜著",
    },
}

Wikisource.CLASSICS = {
    { title = "紅樓夢", authors = "曹雪芹", description = "中國四大古典名著之一，描寫賈、史、王、薛四大家族興衰。" },
    { title = "三國演義", authors = "羅貫中", description = "中國四大古典名著之一，演繹東漢末年至西晉初年的歷史風雲。" },
    { title = "西遊記", authors = "吳承恩", description = "中國四大古典名著之一，記述玄奘師徒四人西天取經的故事。" },
    { title = "水滸傳", authors = "施耐庵", description = "中國四大古典名著之一，描寫梁山泊一百零八將的傳奇事蹟。" },
    { title = "聊齋誌異", authors = "蒲松齡", description = "清代文言短篇小說巔峰之作，多記狐仙鬼怪與人間世態。" },
    { title = "儒林外史", authors = "吳敬梓", description = "清代長篇諷刺小說，刻畫科舉制度下的讀書人群像。" },
    { title = "封神演義", authors = "許仲琳", description = "明代神魔長篇小說，記述武王伐紂與諸神演義。" },
    { title = "老殘遊記", authors = "劉鶚", description = "晚清四大譴責小說之一，記錄遊醫老殘的見聞與感懷。" },
    { title = "浮生六記", authors = "沈復", description = "清代自傳體散文名著，記述作者與芸娘的日常情趣。" },
    { title = "鏡花緣", authors = "李汝珍", description = "清代神話長篇小說，充滿海外奇聞與豐富學識趣味。" },
    { title = "道德經", authors = "老子", description = "道家哲學經典，闡述道與德的宇宙觀與處世智慧。" },
    { title = "論語", authors = "孔子及弟子", description = "儒家核心經典，記錄孔子與弟子的言行問答。" },
    { title = "孟子", authors = "孟子", description = "儒家四書之一，提出性善論與仁政民本思想。" },
    { title = "莊子", authors = "莊周", description = "道家重要典籍，以汪洋恣肆的寓言展現逍遙精神。" },
    { title = "孫子兵法", authors = "孫武", description = "中國現存最早且影響深遠的古代兵學經典。" },
    { title = "史記", authors = "司馬遷", description = "中國第一部紀傳體通史，被譽為史家之絕唱。" },
    { title = "資治通鑑", authors = "司馬光", description = "中國著名編年體通史，涵蓋戰國至五代逾千年歷史。" },
    { title = "世說新語", authors = "劉義慶", description = "南朝志人小說集，記錄魏晉名士的言行風采。" },
    { title = "唐詩三百首", authors = "蘅塘退士 編", description = "最廣為流傳的唐詩選本，適合入門與反覆吟詠。" },
    { title = "古文觀止", authors = "吳楚材、吳調侯 編", description = "清代古文精選讀本，囊括先秦至明代名篇。" },
}

local function preferredFormat()
    for __, ft in ipairs(Settings:getPreferredFileTypes()) do
        if ft == "epub" or ft == "txt" then
            return ft
        end
    end
    return "epub"
end

function Wikisource.buildSearchUrl(query, page, script)
    page = page or 1
    local offset = (page - 1) * RESULTS_PER_PAGE
    local params = {
        "action=query",
        "list=search",
        "srsearch=" .. StringUtil.urlEncode(query),
        "srnamespace=0",
        "srlimit=" .. tostring(RESULTS_PER_PAGE),
        "format=json",
    }
    if offset > 0 then
        table.insert(params, "sroffset=" .. tostring(offset))
    end
    if script == "zh-hant" or script == "zh-hans" then
        table.insert(params, "variant=" .. script)
    end
    return API_BASE .. "?" .. table.concat(params, "&")
end

function Wikisource.buildExportUrl(page_title, file_type)
    local fmt = (file_type == "txt") and "txt" or "epub-3"
    return string.format(
        "%s?format=%s&lang=zh&page=%s",
        WS_EXPORT_BASE,
        fmt,
        StringUtil.urlEncode(page_title)
    )
end

local function extractAuthor(snippet)
    if not StringUtil.assertValidString(snippet) then
        return nil
    end
    local plain = StringUtil.stripTags(snippet)
    local after = plain:match("作者：%s*(.+)") or plain:match("作者:%s*(.+)")
    if not after then
        return nil
    end
    local author = after
    local ws_idx = author:find("%s")
    if ws_idx then
        author = author:sub(1, ws_idx - 1)
    end
    for __, sep in ipairs({ "　", "，", ",", "。", "；", ";", "（", "(" }) do
        local idx = author:find(sep, 1, true)
        if idx then
            author = author:sub(1, idx - 1)
        end
    end
    author = StringUtil.trim(author)
    return StringUtil.assertValidString(author) and author or nil
end

function Wikisource.parseSearchResults(body, file_type)
    local ok, data = pcall(JSON.decode, body)
    if not ok or type(data) ~= "table" or type(data.query) ~= "table" or type(data.query.search) ~= "table" then
        return nil, "無法解析維基文庫回應"
    end

    file_type = file_type or preferredFormat()
    local books = {}
    for __, item in ipairs(data.query.search) do
        if type(item) == "table" and StringUtil.assertValidString(item.title) then
            local title = item.title
            local is_disambig = title:find("消歧義", 1, true) or title:find("消歧义", 1, true)
            if not is_disambig then
                local pageid = tonumber(item.pageid) or title
                local author = extractAuthor(item.snippet)
                local size_bytes = tonumber(item.size)
                local id = "ws_" .. tostring(pageid)
                table.insert(
                    books,
                    Book.new(Wikisource.ID, {
                        id = id,
                        page_title = title,
                        title = title,
                        authors = author,
                        language = "中文",
                        file_type = file_type,
                        file_size = Book.formatSize(size_bytes),
                        description = item.snippet and StringUtil.stripTags(item.snippet) or nil,
                    }, id)
                )
            end
        end
    end

    local next_page = nil
    if type(data["continue"]) == "table" and tonumber(data["continue"].sroffset) then
        local sroffset = tonumber(data["continue"].sroffset)
        next_page = math.floor(sroffset / RESULTS_PER_PAGE) + 1
    end
    return books, nil, next_page
end

function Wikisource:search(query, page)
    page = page or 1
    query = StringUtil.trim(query)
    if query == "" then
        return {}, nil, nil
    end
    local url = Wikisource.buildSearchUrl(query, page, Settings:getScript())
    local body, err, status = Http.getBody(url)
    if not body or (status and status >= 400) then
        return nil, err or string.format("維基文庫回應錯誤（HTTP %s）", tostring(status))
    end
    return Wikisource.parseSearchResults(body, preferredFormat())
end

function Wikisource.buildCategoryUrl(category_title, cmcontinue, script)
    local params = {
        "action=query",
        "list=categorymembers",
        "cmtitle=" .. StringUtil.urlEncode(category_title),
        "cmnamespace=0",
        "cmtype=page",
        "cmlimit=" .. tostring(CATEGORY_LIMIT),
        "format=json",
    }
    if StringUtil.assertValidString(cmcontinue) then
        table.insert(params, "cmcontinue=" .. StringUtil.urlEncode(cmcontinue))
    end
    if script == "zh-hant" or script == "zh-hans" then
        table.insert(params, "variant=" .. script)
    end
    return API_BASE .. "?" .. table.concat(params, "&")
end

function Wikisource.parseCategoryResults(body, file_type)
    local ok, data = pcall(JSON.decode, body)
    if
        not ok
        or type(data) ~= "table"
        or type(data.query) ~= "table"
        or type(data.query.categorymembers) ~= "table"
    then
        return nil, "無法解析維基文庫分類回應"
    end

    file_type = file_type or preferredFormat()
    local books = {}
    for __, item in ipairs(data.query.categorymembers) do
        if type(item) == "table" and StringUtil.assertValidString(item.title) then
            local title = item.title
            local is_subpage = title:find("/", 1, true) ~= nil
            local is_disambig = title:find("消歧義", 1, true) or title:find("消歧义", 1, true)
            if not is_subpage and not is_disambig then
                local pageid = tonumber(item.pageid) or title
                local id = "ws_" .. tostring(pageid)
                table.insert(
                    books,
                    Book.new(Wikisource.ID, {
                        id = id,
                        page_title = title,
                        title = title,
                        language = "中文",
                        file_type = file_type,
                    }, id)
                )
            end
        end
    end

    local next_cont = nil
    if type(data["continue"]) == "table" and StringUtil.assertValidString(data["continue"].cmcontinue) then
        next_cont = data["continue"].cmcontinue
    end
    return books, nil, next_cont
end

local function findCategoryTitle(cat_key)
    for __, cat in ipairs(Wikisource.BROWSE_CATEGORIES) do
        if cat.key == cat_key then
            return cat.title
        end
    end
    return cat_key:gsub("^cat:Category:", "")
end

function Wikisource:browse(url)
    if not url or url == "" then
        local folders = {}
        for __, cat in ipairs(Wikisource.BROWSE_CATEGORIES) do
            table.insert(folders, {
                id = "ws_cat_" .. cat.key,
                title = cat.title,
                summary = cat.summary,
                url = "wikisource:" .. cat.key,
                is_folder = true,
            })
        end
        return {
            title = "維基文庫中文書架",
            folders = folders,
            books = {},
            next_url = nil,
        },
            nil
    end

    local file_type = preferredFormat()
    if url == "wikisource:classics" then
        local books = {}
        for i, item in ipairs(Wikisource.CLASSICS) do
            local id = "ws_classic_" .. tostring(i)
            table.insert(
                books,
                Book.new(Wikisource.ID, {
                    id = id,
                    page_title = item.title,
                    title = item.title,
                    authors = item.authors,
                    description = item.description,
                    language = "中文",
                    file_type = file_type,
                }, id)
            )
        end
        return {
            title = "維基文庫 · 必讀古典名著",
            folders = {},
            books = books,
            next_url = nil,
        },
            nil
    end

    local rest = url:match("^wikisource:cat:(.+)$")
    if not rest then
        return nil, "無效的維基文庫書架路徑"
    end

    local category_title, cmcontinue = rest:match("^(.-)|cont:(.+)$")
    if not category_title then
        category_title = rest
        cmcontinue = nil
    end

    local script = Settings:getScript()
    local cache_key = url .. "|" .. tostring(script) .. "|" .. tostring(file_type)
    local cached = category_cache:get(cache_key)
    if cached then
        return cached, nil
    end

    local api_url = Wikisource.buildCategoryUrl(category_title, cmcontinue, script)
    local body, err, status = Http.getBody(api_url)
    if not body or (status and status >= 400) then
        return nil, err or string.format("維基文庫回應錯誤（HTTP %s）", tostring(status))
    end

    local books, parse_err, next_cont = Wikisource.parseCategoryResults(body, file_type)
    if not books then
        return nil, parse_err
    end

    local next_url = next_cont and ("wikisource:cat:" .. category_title .. "|cont:" .. next_cont) or nil
    local result = {
        title = "維基文庫 · " .. findCategoryTitle("cat:" .. category_title),
        folders = {},
        books = books,
        next_url = next_url,
    }
    category_cache:set(cache_key, result)
    return result, nil
end

function Wikisource:resolveDownload(book)
    local page_title = book.page_title or book.display_title or book.title
    if not StringUtil.assertValidString(page_title) then
        return nil, "缺少維基文庫條目標題"
    end
    local file_type = (book.file_type == "txt") and "txt" or "epub"
    local url = Wikisource.buildExportUrl(page_title, file_type)
    return url, nil, {
        timeout = EXPORT_TIMEOUT,
        file_type = file_type,
    }
end

return Wikisource
