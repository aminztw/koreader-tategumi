-- 純 Lua 領域資料與文字格式化工具（零 KOReader 相依，可單獨於 LuaJIT 測試）
local StringUtil = require("kaijuan.util.stringutil")

local Format = {}

Format.RECOMMENDED_QUERIES = {
    "紅樓夢",
    "三國演義",
    "西遊記",
    "論語",
    "唐詩三百首",
    "聊齋誌異",
}

Format.SOURCE_INFO = {
    epubtw = {
        display_name = "寶島書庫",
        short_name = "寶島書庫",
        badge = "台灣精選免費繁中書 · 創用 CC",
        summary = "精選台灣創用 CC 與公領域繁體中文 EPUB，可直接依分類逛書架。",
        download_tip = "提示：書目來自寶島書庫（epub.tw），皆為創用 CC 或公開授權繁體中文電子書。",
    },
    wikisource = {
        display_name = "維基文庫",
        short_name = "維基文庫",
        badge = "免費古典名著、詩詞與史書",
        summary = "收錄公領域古籍、詩詞與史書，可依分類逛書架並匯出乾淨 EPUB。",
        download_tip = "提示：維基文庫會即時打包最新電子書，大部頭作品可能需要 10～60 秒，請稍候。",
        download_waiting_note = "維基文庫即時打包中，請稍候",
    },
    gutenberg = {
        display_name = "古騰堡中文書庫",
        short_name = "古騰堡",
        badge = "免費公領域 · 可直接逛書架",
        summary = "國際免費公領域中文館藏，免搜尋就能在書架直接挑書。",
        download_tip = "提示：來自古騰堡中文書庫公領域館藏，免費合法下載。",
    },
    archive = {
        display_name = "公開數位圖書館",
        short_name = "數位圖書館",
        badge = "免費免借閱 · 海量公開中文書",
        summary = "海量公開中文電子書與古籍掃描本，支援分類逛書架，已排除受限借閱。",
        download_tip = "提示：來自公開數位圖書館公開館藏，免借閱、免費下載。",
    },
}

local KIND_LABELS = {
    calibre = "Calibre 書庫",
    ["calibre-web"] = "Calibre-Web 書庫",
    opds = "自訂 OPDS 書庫",
}

function Format.utf8Truncate(text, max_chars)
    if type(text) ~= "string" then
        return ""
    end
    local limit = math.max(1, math.floor(tonumber(max_chars) or 10))
    local count = 0
    local i = 1
    local len = #text
    while i <= len do
        local b = text:byte(i)
        local step = 1
        if b >= 240 then
            step = 4
        elseif b >= 224 then
            step = 3
        elseif b >= 192 then
            step = 2
        end
        count = count + 1
        if count > limit then
            return text:sub(1, i - 1) .. "…"
        end
        i = i + step
    end
    return text
end

local function utf8Chars(text)
    local chars = {}
    if type(text) ~= "string" then
        return chars
    end
    local i = 1
    local len = #text
    while i <= len do
        local b = text:byte(i)
        local step = 1
        if b >= 240 then
            step = 4
        elseif b >= 224 then
            step = 3
        elseif b >= 192 then
            step = 2
        end
        table.insert(chars, text:sub(i, i + step - 1))
        i = i + step
    end
    return chars
end

function Format.shortenPath(path, max_chars)
    if type(path) ~= "string" or path == "" then
        return ""
    end
    local limit = math.max(8, math.floor(tonumber(max_chars) or 36))
    local chars = utf8Chars(path)
    if #chars <= limit then
        return path
    end

    local segments = {}
    for seg in path:gmatch("[^/]+") do
        table.insert(segments, seg)
    end
    if #segments >= 2 then
        local tail = segments[#segments]
        for idx = #segments - 1, 1, -1 do
            local candidate = "…/" .. segments[idx] .. "/" .. tail
            if #utf8Chars(candidate) <= limit then
                tail = segments[idx] .. "/" .. tail
            else
                break
            end
        end
        local shortened = "…/" .. tail
        if #utf8Chars(shortened) <= limit then
            return shortened
        end
    end

    local keep = math.max(1, limit - 1)
    local start_idx = #chars - keep + 1
    return "…" .. table.concat(chars, "", start_idx, #chars)
end

function Format.getSourceInfo(source_id, source)
    if Format.SOURCE_INFO[source_id] then
        return Format.SOURCE_INFO[source_id]
    end
    local name = (source and source.NAME) or tostring(source_id or "未知書庫")
    local kind = (source and source.library and source.library.kind) or "opds"
    local kind_label = KIND_LABELS[kind] or KIND_LABELS.opds
    local url = (source and source.library and source.library.url) or ""
    return {
        display_name = name,
        short_name = Format.utf8Truncate(name, 5),
        badge = kind_label .. " · 私人書庫",
        summary = url ~= "" and Format.shortenPath(url, 38) or "使用者新增的自訂 OPDS 書庫。",
        download_tip = "提示：此書來自你的私人書庫（" .. name .. "）。",
    }
end

function Format.paginate(items, page, per_page)
    local list = type(items) == "table" and items or {}
    local size = math.max(1, math.floor(tonumber(per_page) or 4))
    local total_pages = math.max(1, math.ceil(#list / size))
    local cur = math.floor(tonumber(page) or 1)
    if cur < 1 then
        cur = 1
    elseif cur > total_pages then
        cur = total_pages
    end
    local start_idx = (cur - 1) * size + 1
    local end_idx = math.min(#list, start_idx + size - 1)
    local slice = {}
    for i = start_idx, end_idx do
        table.insert(slice, list[i])
    end
    return {
        items = slice,
        page = cur,
        total_pages = total_pages,
    }
end

-- 依實際可用高度、卡片實測高度與間距，計算每頁最多可完整容納幾筆（至少 1 筆）
function Format.computePerPage(body_h, card_h, card_gap)
    local avail = math.max(0, tonumber(body_h) or 0)
    local ch = math.max(1, tonumber(card_h) or 1)
    local gap = math.max(0, tonumber(card_gap) or 0)
    local count = math.floor((avail + gap) / (ch + gap))
    return math.max(1, count)
end

function Format.formatBookSubtitle(book, source_info)
    local authors = (book and StringUtil.assertValidString(book.authors)) and book.authors or nil
    local sname = source_info and source_info.short_name or (book and book.source) or nil
    return StringUtil.joinDetails(authors, sname)
end

function Format.formatBookMeta(book)
    if not book then
        return ""
    end
    local fmt = StringUtil.assertValidString(book.file_type) and book.file_type:upper() or nil
    if book.is_indirect then
        return (fmt or "EPUB") .. " · 外部頁面取得"
    end
    local size = StringUtil.assertValidString(book.file_size) and book.file_size or nil
    local year = StringUtil.assertValidString(book.year) and book.year or nil
    if fmt and not size and not year then
        return fmt .. " · 免費下載"
    end
    return StringUtil.joinDetails(fmt, size, year)
end

-- 將常見網路與 HTTP 錯誤轉成新手容易理解的繁體中文說明
function Format.friendlyError(err)
    local msg = tostring(err or "")
    if msg == "" then
        return "發生未知錯誤，請稍後再試。"
    end
    local lower = msg:lower()
    if lower:find("429", 1, true) then
        return "書庫目前連線較忙（請求過於頻繁），請稍候幾秒再試。"
    elseif
        lower:find("500", 1, true)
        or lower:find("502", 1, true)
        or lower:find("503", 1, true)
        or lower:find("504", 1, true)
    then
        return "書庫伺服器暫時忙碌或維護中，請稍後再試。"
    elseif lower:find("401", 1, true) or lower:find("403", 1, true) then
        return "書庫需要登入或驗證失敗，請檢查帳號與密碼。"
    elseif lower:find("404", 1, true) then
        return "找不到此書籍或目錄，可能已被移除或改名。"
    elseif
        msg:find("無法連線", 1, true)
        or lower:find("timeout", 1, true)
        or lower:find("timed out", 1, true)
        or lower:find("could not resolve", 1, true)
        or lower:find("network", 1, true)
    then
        return "無法連上網路或連線逾時，請確認已開啟 Wi-Fi 後再試。"
    end
    return msg
end

return Format
