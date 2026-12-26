--[[--
Beginner-friendly, high-contrast E-Ink card UI for tcfontman.koplugin.

Inspired by storefront.koplugin's clean card layout and button conventions,
with zero external SVG asset dependencies and lazy KOReader UI loading so
pure LuaJIT unit tests can exercise all logic and helpers standalone.
--]]--

local UI = {}

UI.SETTING_WELCOME_SEEN = "tcfontman_welcome_seen"

local FONT_SUMMARIES = {
    bailukai_medium = "簡體書自動轉繁體！粗楷紮實好讀。",
    iansui_regular = "台灣標準硬筆楷體，清爽自然好讀。",
    fanwun_ming_medium = "經典明體簡轉繁，長篇小說首選。",
    fanwun_hak_medium = "現代黑體簡轉繁，清晰俐落護眼。",
    jf_openhuninn = "圓潤可愛粉圓體，閱讀輕鬆無壓力。",
    bpmf_iansui_regular = "漢字附注音符號，適合親子共讀。",
    ["888_roundhand_medium"] = "簡轉繁沉穩圓體，端正耐讀長文。",
    ["888_cute_regular"] = "簡轉繁可愛手寫體，補字齊全輕鬆讀。",
    ["888_zen_regular"] = "簡轉繁日系手寫圓黑，筆觸俏皮。",
    ["888_bopomofo_regular"] = "簡轉繁注音字型，補字齊全簡繁通吃。",
    ["888_lxgw_medium"] = "簡轉繁溫潤文楷，台灣正體極耐看。",
    lxgw_neo_zhisong = "古典修長鉛字宋體，書卷味濃厚。",
    chenyu_luoyan_thin = "台灣原創鋼筆手寫，詩集散文推薦。",
    bpmf_zihikai_std = "教育部標楷體附注音，最像國小課本。",
    bpmf_huninn_regular = "粉圓體附注音，超輕巧可愛童書風。",
}

local STARTER_FONT_IDS = {
    fanwun_ming_medium = true,
    bailukai_medium = true,
    fanwun_hak_medium = true,
}

local FONT_BADGES = {
    bailukai_medium = "★ 閱讀精選 · 紙本楷書",
    iansui_regular = "純繁體 · 台灣標準",
    fanwun_ming_medium = "★ 閱讀精選 · 小說首選",
    fanwun_hak_medium = "★ 閱讀精選 · 工具書首選",
    jf_openhuninn = "輕巧圓體 · 輕鬆閱讀",
    bpmf_iansui_regular = "親子注音 · 純繁體原版",
    ["888_roundhand_medium"] = "沉穩圓體 · 簡體長文可讀",
    ["888_cute_regular"] = "手寫輕鬆讀 · 散文/輕小說",
    ["888_zen_regular"] = "個性圓黑 · 日系手寫風",
    ["888_bopomofo_regular"] = "親子注音 · 簡繁皆通",
    ["888_lxgw_medium"] = "柔和文楷 · 簡體長文推薦",
    lxgw_neo_zhisong = "古典鉛字 · 純繁宋體",
    chenyu_luoyan_thin = "原創手寫 · 詩集散文",
    bpmf_zihikai_std = "親子認字 · 課本標楷",
    bpmf_huninn_regular = "親子童書 · 2.5MB 超輕",
}

local FONT_RELATIONS = {
    bailukai_medium = {
        peers = { "888_lxgw_medium" },
        guide = "怎麼挑：與「888LXGW 文楷」同屬簡轉繁楷體。白鷺楷筆畫較紮實、-TW 版會轉台灣詞彙；若偏好柔和手寫感且不改原書詞彙，選 888LXGW 文楷。\n黃金互補：與「繁媛明朝」「繁媛黑體」搭成明＋楷＋黑鐵三角。",
    },
    ["888_lxgw_medium"] = {
        peers = { "bailukai_medium" },
        guide = "怎麼挑：與「白鷺楷」同屬簡轉繁楷體。這款偏柔和日系手寫感、只轉字形不改詞彙；若喜歡粗實字重或想連詞彙一起轉台灣用語，選白鷺楷。",
    },
    iansui_regular = {
        peers = { "bailukai_medium", "888_lxgw_medium" },
        guide = "怎麼挑：純繁體台標硬筆楷體，完全不改寫原書字詞，看台版書最原味；若會看簡體電子書，建議改裝「白鷺楷」或「888LXGW 文楷」。",
    },
    fanwun_ming_medium = {
        peers = {},
        guide = "黃金互補：清單中唯一的明體（長篇小說／文學首選）。推薦搭配「白鷺楷」（散文楷書）與「繁媛黑體」（工具書）一起安裝。",
    },
    fanwun_hak_medium = {
        peers = {},
        guide = "黃金互補：清單中唯一正統黑體（技術／財經／工具書首選）。推薦搭配「繁媛明朝」（小說）與「白鷺楷」（散文）一起安裝。",
    },
    jf_openhuninn = {
        peers = { "888_roundhand_medium" },
        guide = "怎麼挑：檔案超輕巧的活潑純繁體圓體；若會看簡體書或想找更端正耐讀的長文圓體，可改選或加裝「888Roundhand 圓體」。",
    },
    ["888_roundhand_medium"] = {
        peers = { "jf_openhuninn" },
        guide = "怎麼挑：比「jf open 粉圓」更沉穩端正，且支援簡轉繁；若只看純繁體書並偏愛可愛圓潤與極輕容量，可選粉圓。",
    },
    ["888_cute_regular"] = {
        peers = { "888_zen_regular" },
        guide = "怎麼挑：內海手寫可愛風，讀散文、日記與輕小說很放鬆；若想要筆畫更有個性、略偏圓黑體手感，可看看「888zen 禪體」。",
    },
    ["888_zen_regular"] = {
        peers = { "888_cute_regular" },
        guide = "怎麼挑：帶手寫筆觸的日系圓黑體，很有個性；若偏好更柔和親切的日常手寫風，可改選「888cute 可愛體」。",
    },
    bpmf_iansui_regular = {
        peers = { "888_bopomofo_regular", "bpmf_zihikai_std", "bpmf_huninn_regular" },
        guide = "怎麼挑：清單有 4 款注音，依需求擇一即可。這款偏硬筆楷（純繁）；簡繁通吃選 888Bopomofo；課本標楷選「字嗨注音標楷」；可愛輕巧選「注音粉圓」。",
    },
    ["888_bopomofo_regular"] = {
        peers = { "bpmf_iansui_regular", "bpmf_zihikai_std", "bpmf_huninn_regular" },
        guide = "怎麼挑：4 款注音中唯一支援簡轉繁＋Noto 補字，簡繁童書通吃！只看純繁體可另看標楷（課本）、粉圓（超輕 2.5MB）或注音芫荽（硬筆楷）。",
    },
    bpmf_zihikai_std = {
        peers = { "bpmf_iansui_regular", "888_bopomofo_regular", "bpmf_huninn_regular" },
        guide = "怎麼挑：最貼近國小課本的台灣教育部標楷體（純繁），教正確筆劃首選；想看簡體童書選 888Bopomofo；想要輕巧可愛選「注音粉圓」。",
    },
    bpmf_huninn_regular = {
        peers = { "bpmf_iansui_regular", "888_bopomofo_regular", "bpmf_zihikai_std" },
        guide = "怎麼挑：下載僅 2.5MB 的可愛圓體注音（純繁），讀故事書最輕鬆；課本筆劃選「字嗨注音標楷」；簡繁童書通吃選 888Bopomofo。",
    },
    lxgw_neo_zhisong = {
        peers = { "fanwun_ming_medium" },
        guide = "怎麼挑：日本 IPAmj 獨立血統的修長古典宋體（非思源系），紙本鉛字感更濃；若要讀簡體書自動轉繁，請選「繁媛明朝」。",
    },
    chenyu_luoyan_thin = {
        peers = {},
        guide = "特色定位：100% 台灣原創鋼筆手寫體，與圓潤可愛的「888cute 可愛體」風格截然不同。電子紙上建議適度開啟字型加粗更清晰。",
    },
}

local FONT_LINEAGES = {
    bailukai_medium = "Klee One 家族（原俠正楷增粗，與芫荽／888文楷同源）",
    iansui_regular = "Klee One 家族（與白鷺楷／注音芫荽／888文楷同源）",
    bpmf_iansui_regular = "Klee One 家族（芫荽＋注音符號，與 888Bopomofo 同源）",
    ["888_bopomofo_regular"] = "Klee One 家族（注音芫荽＋Noto 補字，簡轉繁版）",
    ["888_lxgw_medium"] = "Klee One 家族（霞鶩文楷底本，與芫荽／白鷺楷同源）",
    fanwun_ming_medium = "思源宋體家族（思源宋體 → 源樣明體 → 繁媛明朝）",
    fanwun_hak_medium = "思源黑體家族（思源黑體 → 源樣黑體 → 繁媛黑體）",
    jf_openhuninn = "小杉圓體家族（小杉圓體＋justfont 補字）",
    ["888_roundhand_medium"] = "思源黑體＋小杉圓體混血（台灣圓體底本）",
    ["888_cute_regular"] = "瀨戶字體家族（獨立血統：SetoFont → 內海字體）",
    ["888_zen_regular"] = "紅道字體家族（獨立血統：Zen Kurenaido → 苦累蛙）",
    lxgw_neo_zhisong = "日本 IPAex／IPAmj 明朝（獨立血統，非思源系）",
    chenyu_luoyan_thin = "100% 台灣原創鋼筆手寫（完全獨立血統）",
    bpmf_zihikai_std = "台灣全字庫正楷（獨立血統，最貼近國小課本標楷）",
    bpmf_huninn_regular = "小杉圓體家族（jf open 粉圓＋注音符號）",
}

function UI.getFontLineage(font)
    if type(font) ~= "table" or not font.id then
        return nil
    end
    return FONT_LINEAGES[font.id]
end

function UI.isStarterFont(font)
    return type(font) == "table" and font.id ~= nil and STARTER_FONT_IDS[font.id] == true
end

function UI.getFontBadge(font)
    if type(font) ~= "table" or not font.id then
        return nil
    end
    return FONT_BADGES[font.id]
end

function UI.getFontRelationText(font)
    if type(font) ~= "table" or not font.id then
        return nil
    end
    local rel = FONT_RELATIONS[font.id]
    return rel and rel.guide or nil
end

function UI.findInstalledAlternatives(font, all_fonts, installed_state, catalog, target_dir)
    if type(font) ~= "table" or not font.id or type(all_fonts) ~= "table" or not catalog then
        return {}
    end
    local rel = FONT_RELATIONS[font.id]
    if not rel or type(rel.peers) ~= "table" or #rel.peers == 0 then
        return {}
    end
    local peer_set = {}
    for _, pid in ipairs(rel.peers) do
        peer_set[pid] = true
    end
    local found = {}
    for _, other in ipairs(all_fonts) do
        if other.id and peer_set[other.id] then
            local st = catalog:getFontStatus(other, installed_state, target_dir)
            if st == "installed" or st == "update_available" or st == "external" then
                table.insert(found, other.name or other.id)
            end
        end
    end
    return found
end

local function utf8Truncate(text, max_chars)
    if type(text) ~= "string" then
        return ""
    end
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
        if count > max_chars then
            return text:sub(1, i - 1) .. "…"
        end
        i = i + step
    end
    return text
end

function UI.formatBytes(bytes)
    local b = tonumber(bytes)
    if not b or b <= 0 then
        return "未知大小"
    end
    if b >= 1048576 then
        return string.format("%.1f MB", b / 1048576)
    elseif b >= 1024 then
        return string.format("%.0f KB", b / 1024)
    end
    return tostring(math.floor(b)) .. " B"
end

function UI.formatVariantLabel(vkey, fallback_label)
    if vkey == "TW" then
        return "台灣標準寫法（建議）"
    elseif vkey == "TC" then
        return "傳承印刷寫法"
    elseif vkey == "S2T_TW" then
        if type(fallback_label) == "string" and fallback_label ~= "" then
            return fallback_label
        end
        return "簡轉繁・台灣用語版（建議）"
    elseif vkey == "S2T_T" then
        if type(fallback_label) == "string" and fallback_label ~= "" then
            return fallback_label
        end
        return "簡轉繁・穩定通用版"
    elseif vkey == "S2T_STD" then
        if type(fallback_label) == "string" and fallback_label ~= "" then
            return fallback_label
        end
        return "簡轉繁・標準字形版"
    end
    if type(fallback_label) == "string" and fallback_label ~= "" then
        return fallback_label
    end
    return tostring(vkey or "")
end

function UI.formatVariantShort(vkey)
    if vkey == "TW" then
        return "台灣標準"
    elseif vkey == "TC" then
        return "傳承字形"
    elseif vkey == "S2T_TW" then
        return "簡轉繁 TW"
    elseif vkey == "S2T_T" then
        return "簡轉繁 T"
    elseif vkey == "S2T_STD" then
        return "簡轉繁標準"
    end
    return tostring(vkey or "")
end

local function isS2tVariantFont(font)
    if type(font) ~= "table" or type(font.variants) ~= "table" then
        return false
    end
    return font.variants["S2T_TW"] ~= nil
        or font.variants["S2T_T"] ~= nil
        or font.variants["S2T_STD"] ~= nil
end

function UI.formatModeSummary(mode, platform_info)
    local label = (platform_info and platform_info.label) or "閱讀器"
    if mode == "shared" then
        return label .. " · 與原生書櫃共用字型"
    end
    return label .. " · 僅供 KOReader 使用"
end

function UI.getFontSummary(font)
    if type(font) ~= "table" then
        return ""
    end
    if font.id and FONT_SUMMARIES[font.id] then
        return FONT_SUMMARIES[font.id]
    end
    if type(font.description) == "string" and font.description ~= "" then
        return utf8Truncate(font.description, 18)
    end
    return "免費開源繁體中文字型"
end

local function isS2tFont(font)
    if type(font) ~= "table" then
        return false
    end
    if font.s2t == true then
        return true
    end
    if isS2tVariantFont(font) then
        return true
    end
    return font.id == "bailukai_medium"
        or font.id == "fanwun_ming_medium"
        or font.id == "fanwun_hak_medium"
end

function UI.getPreviewText(font)
    if type(font) == "table" and (
        font.id == "bpmf_iansui_regular"
        or font.id == "bpmf_zihikai_std"
        or font.id == "bpmf_huninn_regular"
    ) then
        return "ㄅㄆㄇㄈ 親子共讀注音字型預覽\n春眠不覺曉，處處聞啼鳥。"
    elseif type(font) == "table" and font.id == "888_bopomofo_regular" then
        return "ㄅㄆㄇㄈ 简转繁注音预览：头发干净、软件视频。\n春眠不覺曉，處處聞啼鳥。"
    elseif isS2tFont(font) then
        return "简转繁实字预览：头发干净、软件视频，阅读是最美的日常。\n繁體中文排印預覽 · 臺灣閱讀 123456"
    end
    return "春風吹又生，閱讀是最美的日常。\n繁體中文排印預覽 · 臺灣閱讀 123456"
end

function UI.filterFonts(fonts, tab, installed_state, catalog, target_dir, category_filter)
    local filtered = {}
    local installed_count = 0
    local counts = { all = 0, starter = 0, s2t = 0, tc = 0, installed = 0 }
    if type(fonts) ~= "table" then
        return filtered, 0, counts
    end
    local active_filter = category_filter or "all"
    for _, font in ipairs(fonts) do
        local status = catalog:getFontStatus(font, installed_state, target_dir)
        local is_in_installed = (
            status == "installed"
            or status == "update_available"
            or status == "missing_file"
            or status == "external"
        )
        local is_starter = UI.isStarterFont(font)
        local is_s2t = isS2tFont(font)

        counts.all = counts.all + 1
        if is_starter then counts.starter = counts.starter + 1 end
        if is_s2t then counts.s2t = counts.s2t + 1 else counts.tc = counts.tc + 1 end
        if is_in_installed then
            installed_count = installed_count + 1
            counts.installed = counts.installed + 1
        end

        if tab == "installed" then
            if is_in_installed then
                table.insert(filtered, font)
            end
        else
            local keep = (active_filter == "all")
                or (active_filter == "starter" and is_starter)
                or (active_filter == "s2t" and is_s2t)
                or (active_filter == "tc" and not is_s2t)
            if keep then
                table.insert(filtered, font)
            end
        end
    end
    return filtered, installed_count, counts
end

function UI.paginate(items, page, per_page)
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

function UI.getCardAction(status)
    if status == "update_available" then
        return { label = "更新", primary = true, action = "install" }
    elseif status == "missing_file" then
        return { label = "重裝", primary = true, action = "install" }
    elseif status == "installed" or status == "external" then
        return { label = "詳情", primary = false, action = "detail" }
    end
    return { label = "安裝", primary = true, action = "install" }
end

local function getPlatformTipText(platform_info)
    local pid = platform_info and platform_info.id or "generic"
    if pid == "kindle" then
        return "Kindle 原生書櫃主要支援 AZW3 / KFX 書檔（不支援舊版 MOBI）。裝在共用資料夾時，KOReader 與原生書櫃會共用同一份字型，不浪費空間。"
    elseif pid == "kobo" then
        return "裝好重啟 KOReader 就能用！若想讓 Kobo 原生書櫃也看到新字型，請完整重開機一次。"
    elseif pid == "android" then
        return "Android 11+ 若選共用模式，請先開啟「所有檔案存取權限」；怕與內建字型撞名維持「僅供 KOReader 使用」即可。"
    end
    return "目前預設使用「僅供 KOReader 使用」資料夾，不會影響其他應用程式。"
end

--- Structured 4-page, 3-card-per-page beginner guide (large-print, zero scrolling).
function UI.getBeginnerGuidePages(platform_info)
    return {
        {
            key = "steps",
            tab = "3步驟",
            subtitle = "跟著做 3 步，馬上換新字體",
            cards = {
                {
                    title = "① 挑選並點「安裝」",
                    body = "不知道選哪款？回首頁點「★精選」，任挑一款點右側「安裝」等進度條跑完。",
                },
                {
                    title = "② 重啟 KOReader",
                    body = "下載完成後，直接點畫面上的「立即重啟 KOReader」，讓系統載入新字型。",
                },
                {
                    title = "③ 打開書 → 換字型",
                    body = "打開任一本書，點畫面下方「A」→「字型」，就能切換剛剛裝好的新字型囉！",
                },
            },
        },
        {
            key = "combos",
            tab = "懶人組",
            subtitle = "不用煩惱，直接照抄這 3 組",
            cards = {
                {
                    title = "萬用閱讀組（最推薦）",
                    body = "繁媛明朝（小說）＋ 白鷺楷（散文）＋ 繁媛黑體（工具書）。明／楷／黑三款互補！",
                },
                {
                    title = "輕鬆與文藝加映",
                    body = "輕鬆讀：888Roundhand 圓體＋888cute。\n古典味：霞鶩新緻宋＋｜手寫詩集：辰宇落雁體。",
                },
                {
                    title = "親子注音組（4 選 1）",
                    body = "課本認字：字嗨注音標楷｜超輕童書：注音粉圓\n簡繁通吃：888Bopomofo｜純繁原版：注音芫荽。",
                },
            },
        },
        {
            key = "s2t",
            tab = "簡轉繁",
            subtitle = "簡體電子書自動變繁體怎麼選？",
            cards = {
                {
                    title = "-TW 台灣用語版（白鷺楷／繁媛）",
                    body = "會自動選字並轉成台灣慣用語。\n例如：软件 → 軟體、鼠标 → 滑鼠。",
                },
                {
                    title = "888 (s2tw)／標準字形版",
                    body = "只把簡體字形轉台灣正體，保留原書詞彙。\n例如：头发 → 頭髮、发现 → 發現。",
                },
                {
                    title = "只看台灣繁體書？",
                    body = "回首頁點上方「純繁體」篩選，挑芫荽、新緻宋＋、粉圓或辰宇落雁體即可。",
                },
            },
        },
        {
            key = "tips",
            tab = "小提醒",
            subtitle = "裝置說明、換風格與下載加速",
            cards = {
                {
                    title = "你的裝置小提醒",
                    body = getPlatformTipText(platform_info),
                },
                {
                    title = "換風格秘訣（血緣家族）",
                    body = "Klee One：芫荽/白鷺/888文楷｜思源：繁媛明/黑\n獨立血統：新緻宋＋、辰宇落雁、888cute、888zen、標楷。",
                },
                {
                    title = "下載太慢或失敗？",
                    body = "點首頁右上角「設定」→「下載加速鏡像」，填入 HTTPS 鏡像網址，仍會強制校驗 SHA-256。",
                },
            },
        },
    }
end

function UI.buildBeginnerGuideText(platform_info)
    local platform_tip = getPlatformTipText(platform_info)

    return table.concat({
        "【懶人抄作業：3 套推薦組合】",
        "• 新手萬用組：繁媛明朝（小說）＋ 白鷺楷（楷書）＋ 繁媛黑體（工具書）",
        "• 輕鬆閱讀組：888Roundhand 圓體 ＋ 888cute 可愛體（散文／輕小說）",
        "• 親子注音組（4 選 1）：字嗨注音標楷（課本）／注音粉圓（2.5MB）／888Bopomofo（簡繁）／注音芫荽（原版）",
        "• 文藝加映：霞鶩新緻宋＋（古典鉛字紙本味）／辰宇落雁體（詩集手寫）",
        "",
        "【字型血緣小圖鑑（換風格參考）】",
        "想明顯換一種閱讀氛圍時，跨家族挑字最有感：",
        "• Klee One（教科書楷）：芫荽、白鷺楷、888文楷、注音芫荽、888Bopomofo",
        "• 台灣全字庫正楷（課本標楷）：字嗨注音標楷",
        "• 思源宋體：繁媛明朝　／　IPA 明朝（非思源）：霞鶩新緻宋＋",
        "• 思源黑體：繁媛黑體　／　小杉圓體：粉圓、注音粉圓（888Roundhand 為兩者混血）",
        "• 瀨戶字體：888cute 可愛體　／　紅道字體：888zen 禪體",
        "• 台灣原創鋼筆手寫：辰宇落雁體",
        "",
        "【新手 3 步驟套用新字型】",
        "1. 在字型卡片右側點「安裝」，等待進度條跑完。",
        "2. 依畫面提示點「立即重啟 KOReader」。",
        "3. 打開任一本書，輕點畫面下方「A」→「字型」，就能切換新字型！",
        "",
        "【簡轉繁版本怎麼選？（-TW vs 888/標準版）】",
        "• -TW 台灣用語版（白鷺楷／繁媛）：自動處理一簡對多繁，並轉台灣慣用語（如軟件→軟體、鼠標→滑鼠）。",
        "• 888 系列（s2tw）／標準字形版：只把簡體字形轉成台灣正體，不改動原書詞彙，用詞最原味。",
        "兩種風格都能隨時在詳情頁切換或並存。",
        "",
        "【關於這台裝置的小提醒】",
        platform_tip,
        "",
        "【下載很慢或一直失敗怎麼辦？】",
        "可點主畫面右上角「設定」→「下載加速鏡像設定」，填入可信任的 HTTPS GitHub 鏡像網址。所有字型都會強制校驗 SHA-256，確保檔案完整且未被竄改。",
        "",
        "【小知識】",
        "所有字型皆為免費開源（SIL OFL 1.1），外掛直接從官方 GitHub 下載單一 .ttf / .otf 字型，不佔用多餘空間，也絕不修改字型檔案。",
    }, "\n")
end

-- ========== Lazy KOReader UI Component Layer ==========

local cached_deps = nil

local function loadUiDeps()
    if cached_deps then
        return cached_deps
    end
    local Blitbuffer = require("ffi/blitbuffer")
    local BottomContainer = require("ui/widget/container/bottomcontainer")
    local Button = require("ui/widget/button")
    local ButtonDialog = require("ui/widget/buttondialog")
    local CenterContainer = require("ui/widget/container/centercontainer")
    local Device = require("device")
    local FocusManager = require("ui/widget/focusmanager")
    local Font = require("ui/font")
    local FrameContainer = require("ui/widget/container/framecontainer")
    local Geom = require("ui/geometry")
    local GestureRange = require("ui/gesturerange")
    local HorizontalGroup = require("ui/widget/horizontalgroup")
    local HorizontalSpan = require("ui/widget/horizontalspan")
    local InputContainer = require("ui/widget/container/inputcontainer")
    local LeftContainer = require("ui/widget/container/leftcontainer")
    local LineWidget = require("ui/widget/linewidget")
    local OverlapGroup = require("ui/widget/overlapgroup")
    local RightContainer = require("ui/widget/container/rightcontainer")
    local ok_scroll, ScrollTextWidget = pcall(require, "ui/widget/scrolltextwidget")
    local TextBoxWidget = require("ui/widget/textboxwidget")
    local TextViewer = require("ui/widget/textviewer")
    local TextWidget = require("ui/widget/textwidget")
    local UIManager = require("ui/uimanager")
    local VerticalGroup = require("ui/widget/verticalgroup")
    local VerticalSpan = require("ui/widget/verticalspan")

    local function sc(val)
        return (Device.screen and Device.screen.scaleBySize and Device.screen:scaleBySize(val)) or val
    end

    local function getFace(size, bold)
        local ok, f = pcall(Font.getFace, Font, "cfont", size)
        if ok and f then
            return f
        end
        return Font:getFace(bold and "cfont" or "smallinfofont", size)
    end

    cached_deps = {
        Blitbuffer = Blitbuffer,
        BottomContainer = BottomContainer,
        Button = Button,
        ButtonDialog = ButtonDialog,
        CenterContainer = CenterContainer,
        Device = Device,
        FocusManager = FocusManager,
        Font = Font,
        FrameContainer = FrameContainer,
        Geom = Geom,
        GestureRange = GestureRange,
        HorizontalGroup = HorizontalGroup,
        HorizontalSpan = HorizontalSpan,
        InputContainer = InputContainer,
        LeftContainer = LeftContainer,
        LineWidget = LineWidget,
        OverlapGroup = OverlapGroup,
        RightContainer = RightContainer,
        ScrollTextWidget = ok_scroll and ScrollTextWidget or nil,
        TextBoxWidget = TextBoxWidget,
        TextViewer = TextViewer,
        TextWidget = TextWidget,
        UIManager = UIManager,
        VerticalGroup = VerticalGroup,
        VerticalSpan = VerticalSpan,
        sc = sc,
        getFace = getFace,
    }
    return cached_deps
end

local function fitButtonFontSize(deps, text, btn_w, initial_size, min_size, bold, pad_h)
    if not btn_w or not text or text == "" then
        return initial_size
    end
    local max_w = math.max(12, btn_w - (pad_h * 2))
    for sz = initial_size, min_size, -1 do
        local tw = deps.TextWidget:new{
            text = text,
            face = deps.getFace(sz, bold),
            bold = bold,
        }
        local size = tw.getSize and tw:getSize()
        local w = (size and size.w) or (#text * sz)
        if w <= max_w then
            return sz
        end
    end
    return min_size
end

local function createButton(deps, opts)
    opts = opts or {}
    local sc = deps.sc
    local is_primary = opts.primary == true
    local bold = (opts.bold ~= false)
    local pad_h = opts.padding_h or sc(10)
    local pad_v = opts.padding_v or sc(6)
    local initial_size = opts.text_font_size or 16
    local min_size = opts.min_font_size or 11
    local chosen_size = fitButtonFontSize(deps, opts.text or "", opts.width, initial_size, min_size, bold, pad_h)

    return deps.Button:new{
        text = opts.text or "",
        text_font_size = chosen_size,
        text_font_bold = bold,
        bordersize = opts.bordersize or sc(1),
        border_color = opts.border_color or deps.Blitbuffer.COLOR_BLACK,
        radius = opts.radius or sc(6),
        padding = opts.padding or (opts.width and 0 or nil),
        padding_h = opts.width and 0 or pad_h,
        padding_v = pad_v,
        width = opts.width,
        height = opts.height,
        preselect = is_primary,
        allow_flash = false,
        enabled = (opts.enabled ~= false),
        show_parent = opts.show_parent,
        callback = opts.callback,
    }
end

local function formatCardStatusLine(font, status, record, catalog)
    local default_spec = catalog:resolveFontTarget(font, nil)
    if status == "installed" and record then
        local suffix = record.variant and (" · " .. UI.formatVariantShort(record.variant)) or ""
        return "✓ 已安裝 " .. tostring(record.version) .. suffix
    elseif status == "external" and record then
        local suffix = record.variant and (" · " .. UI.formatVariantShort(record.variant)) or ""
        local size_suffix = record.size and (" · " .. UI.formatBytes(record.size)) or ""
        return "● 裝置已有同名檔（手動" .. suffix .. size_suffix .. "）"
    elseif status == "update_available" and record then
        return "● 有新版本可更新（" .. tostring(record.version) .. " → " .. tostring(font.version) .. "）"
    elseif status == "missing_file" then
        return "⚠ 字型檔遺失，建議點右側「重裝」"
    end
    return "約 " .. UI.formatBytes(default_spec.download_size) .. " · 免費開源"
end

local function buildFontCardClass(deps)
    local FontCard = deps.InputContainer:extend{
        font = nil,
        status = "not_installed",
        record = nil,
        catalog = nil,
        width = 400, -- unscaled_size_check: ignore
        min_height = 100, -- unscaled_size_check: ignore
        on_open_detail = nil,
        on_quick_install = nil,
        show_parent = nil,
    }

    function FontCard:init()
        local sc = deps.sc
        local pad_h = sc(12)
        local pad_v = sc(8)
        local inner_w = self.width - (pad_h * 2) - sc(2)
        local gap = sc(10)
        local btn_w = math.max(sc(96), math.floor(inner_w * 0.24))
        local left_w = math.max(sc(160), inner_w - btn_w - gap)

        local has_variants = #(self.catalog:getVariantKeys(self.font)) > 0
        local badge = UI.getFontBadge(self.font)
        local cat_label = self.font.category or "字型"
        if has_variants then
            cat_label = cat_label .. (isS2tVariantFont(self.font) and "｜簡轉繁" or "｜台灣/傳承")
        elseif isS2tFont(self.font) then
            cat_label = cat_label .. "｜簡轉繁"
        end
        local tag_text = badge or cat_label
        if badge and isS2tFont(self.font) and not badge:find("簡", 1, true) then
            tag_text = badge .. "｜簡轉繁"
        end

        local title_widget = deps.TextWidget:new{
            text = self.font.name or "",
            face = deps.getFace(22, true),
            bold = true,
            fgcolor = deps.Blitbuffer.COLOR_BLACK,
            max_width = left_w,
        }
        local tag_widget = deps.TextWidget:new{
            text = tag_text,
            face = deps.getFace(17, true),
            bold = true,
            fgcolor = deps.Blitbuffer.COLOR_BLACK,
            max_width = left_w,
        }
        local summary_widget = deps.TextBoxWidget:new{
            text = UI.getFontSummary(self.font),
            face = deps.getFace(18, false),
            fgcolor = deps.Blitbuffer.COLOR_BLACK,
            width = left_w,
            alignment = "left",
        }
        local status_widget = deps.TextWidget:new{
            text = formatCardStatusLine(self.font, self.status, self.record, self.catalog),
            face = deps.getFace(17, self.status == "update_available" or self.status == "missing_file"),
            bold = (self.status == "update_available" or self.status == "missing_file"),
            fgcolor = deps.Blitbuffer.COLOR_BLACK,
            max_width = left_w,
        }

        local left_col = deps.VerticalGroup:new{
            align = "left",
            title_widget,
            deps.VerticalSpan:new{ width = sc(2) },
            tag_widget,
            deps.VerticalSpan:new{ width = sc(3) },
            summary_widget,
            deps.VerticalSpan:new{ width = sc(3) },
            status_widget,
        }

        local act = UI.getCardAction(self.status)
        local action_btn = createButton(deps, {
            text = act.label,
            width = btn_w,
            height = sc(48),
            text_font_size = 20,
            min_font_size = 17,
            primary = act.primary,
            show_parent = self.show_parent or self,
            callback = function()
                if act.action == "install" and type(self.on_quick_install) == "function" then
                    self.on_quick_install(self.font)
                elseif type(self.on_open_detail) == "function" then
                    self.on_open_detail(self.font)
                end
            end,
        })
        self.action_btn = action_btn

        local row = deps.HorizontalGroup:new{
            align = "center",
            deps.LeftContainer:new{
                dimen = deps.Geom:new{ w = left_w, h = left_col:getSize().h },
                left_col,
            },
            deps.HorizontalSpan:new{ width = gap },
            deps.RightContainer:new{
                dimen = deps.Geom:new{ w = btn_w, h = action_btn:getSize().h },
                action_btn,
            },
        }

        local card = deps.FrameContainer:new{
            width = self.width,
            padding_left = pad_h,
            padding_right = pad_h,
            padding_top = pad_v,
            padding_bottom = pad_v,
            bordersize = sc(1),
            color = deps.Blitbuffer.COLOR_DARK_GRAY,
            background = deps.Blitbuffer.COLOR_WHITE,
            radius = sc(6),
            row,
        }
        self.card = card
        self[1] = card
        self.dimen = card:getSize()

        self.ges_events = {
            TapCard = {
                deps.GestureRange:new{
                    ges = "tap",
                    range = function() return self.dimen end,
                },
            },
        }
    end

    function FontCard:onTapCard(_, ges)
        if self.action_btn and self.action_btn.dimen and ges and ges.pos
            and type(self.action_btn.dimen.contains) == "function"
            and self.action_btn.dimen:contains(ges.pos) then
            return false
        end
        if type(self.on_open_detail) == "function" then
            self.on_open_detail(self.font)
        end
        return true
    end

    return FontCard
end

local function buildHomeViewClass(deps, FontCard)
    local HomeView = deps.FocusManager:extend{
        covers_fullscreen = true,
        plugin = nil,
        tab = "all",
        filter = "all",
        page = 1,
    }

    function HomeView:init()
        local Device = deps.Device
        local sw = Device.screen:getWidth()
        local sh = Device.screen:getHeight()
        self.dimen = deps.Geom:new{ w = sw, h = sh }
        self.key_events = {
            Close = { { "Back" }, { "Escape" } },
            NextPage = { { "RPgFwd" }, { "LPgFwd" } },
            PrevPage = { { "RPgBack" }, { "LPgBack" } },
        }
        self.ges_events = {
            SwipeNav = {
                deps.GestureRange:new{
                    ges = "swipe",
                    range = function() return self.dimen end,
                },
            },
        }
        self:buildLayout()
    end

    function HomeView:buildLayout()
        local sc = deps.sc
        local sw = deps.Device.screen:getWidth()
        local sh = deps.Device.screen:getHeight()
        self.dimen = deps.Geom:new{ w = sw, h = sh }

        local side_pad = sc(16)
        local content_w = sw - (side_pad * 2)

        local catalog_data, _, cat_err = self.plugin.catalog:loadCatalog()
        local all_fonts = (catalog_data and catalog_data.fonts) or {}
        local installed_state = self.plugin.catalog:loadInstalled()
        local target_dir = self.plugin.getTargetDir and self.plugin:getTargetDir() or nil
        local filtered, installed_count = UI.filterFonts(
            all_fonts, self.tab, installed_state, self.plugin.catalog, target_dir, self.filter
        )

        -- 1. Top header bar
        local hdr_btn_gap = sc(6)
        local hdr_btn_w = sc(72)
        local hdr_btns = deps.HorizontalGroup:new{
            align = "center",
            createButton(deps, {
                text = "說明",
                width = hdr_btn_w,
                height = sc(40),
                text_font_size = 19,
                min_font_size = 16,
                padding_h = sc(4),
                show_parent = self,
                callback = function()
                    self.plugin:openBeginnerGuide()
                end,
            }),
            deps.HorizontalSpan:new{ width = hdr_btn_gap },
            createButton(deps, {
                text = "設定",
                width = hdr_btn_w,
                height = sc(40),
                text_font_size = 19,
                min_font_size = 16,
                padding_h = sc(4),
                show_parent = self,
                callback = function()
                    UI.showSettingsHub(self.plugin, function()
                        self:refresh()
                    end)
                end,
            }),
            deps.HorizontalSpan:new{ width = hdr_btn_gap },
            createButton(deps, {
                text = "關閉",
                width = hdr_btn_w,
                height = sc(40),
                text_font_size = 19,
                min_font_size = 16,
                padding_h = sc(4),
                show_parent = self,
                callback = function()
                    self:onClose()
                end,
            }),
        }
        local hdr_btns_w = hdr_btns:getSize().w
        local title_max_w = math.max(sc(120), content_w - hdr_btns_w - sc(10))
        local mode = self.plugin:getInstallMode()
        local title_col = deps.VerticalGroup:new{
            align = "left",
            deps.TextWidget:new{
                text = "繁中字型管理",
                face = deps.getFace(24, true),
                bold = true,
                fgcolor = deps.Blitbuffer.COLOR_BLACK,
                max_width = title_max_w,
            },
            deps.VerticalSpan:new{ width = sc(2) },
            deps.TextWidget:new{
                text = UI.formatModeSummary(mode, self.plugin.platform_info),
                face = deps.getFace(17, false),
                fgcolor = deps.Blitbuffer.COLOR_BLACK,
                max_width = title_max_w,
            },
        }
        local header_row = deps.HorizontalGroup:new{
            align = "center",
            deps.LeftContainer:new{
                dimen = deps.Geom:new{ w = title_max_w, h = math.max(title_col:getSize().h, hdr_btns:getSize().h) },
                title_col,
            },
            deps.HorizontalSpan:new{ width = sc(10) },
            deps.RightContainer:new{
                dimen = deps.Geom:new{ w = hdr_btns_w, h = math.max(title_col:getSize().h, hdr_btns:getSize().h) },
                hdr_btns,
            },
        }
        local header_block = deps.VerticalGroup:new{
            align = "center",
            deps.VerticalSpan:new{ width = sc(6) },
            header_row,
            deps.VerticalSpan:new{ width = sc(6) },
            deps.LineWidget:new{
                dimen = deps.Geom:new{ w = content_w, h = sc(1) },
                background = deps.Blitbuffer.COLOR_DARK_GRAY,
            },
        }

        -- 2. Segmented tab bar
        local tab_gap = sc(10)
        local tab_w = math.floor((content_w - tab_gap) / 2)
        local tab_bar = deps.HorizontalGroup:new{
            align = "center",
            createButton(deps, {
                text = string.format("全部字型 (%d)", #all_fonts),
                width = tab_w,
                height = sc(42),
                text_font_size = 20,
                min_font_size = 17,
                primary = (self.tab == "all"),
                show_parent = self,
                callback = function()
                    if self.tab ~= "all" then
                        self.tab = "all"
                        self.page = 1
                        self:refresh()
                    end
                end,
            }),
            deps.HorizontalSpan:new{ width = tab_gap },
            createButton(deps, {
                text = string.format("已安裝 (%d)", installed_count),
                width = content_w - tab_w - tab_gap,
                height = sc(42),
                text_font_size = 20,
                min_font_size = 17,
                primary = (self.tab == "installed"),
                show_parent = self,
                callback = function()
                    if self.tab ~= "installed" then
                        self.tab = "installed"
                        self.page = 1
                        self:refresh()
                    end
                end,
            }),
        }

        -- 2b. Compact scenario filter row (short labels so 4 buttons stay large and crisp)
        local filter_bar = nil
        local filter_h = 0
        if self.tab == "all" then
            local f_gap = sc(6)
            local f_specs = {
                { key = "all", label = "全部" },
                { key = "starter", label = "★精選" },
                { key = "s2t", label = "簡轉繁" },
                { key = "tc", label = "純繁體" },
            }
            local f_w = math.floor((content_w - (f_gap * (#f_specs - 1))) / #f_specs)
            local f_items = { align = "center" }
            for i, spec in ipairs(f_specs) do
                local w = (i == #f_specs) and (content_w - (f_w * (#f_specs - 1)) - (f_gap * (#f_specs - 1))) or f_w
                local chosen = spec.key
                table.insert(f_items, createButton(deps, {
                    text = spec.label,
                    width = w,
                    height = sc(38),
                    text_font_size = 19,
                    min_font_size = 16,
                    padding_h = sc(4),
                    primary = (self.filter == chosen),
                    show_parent = self,
                    callback = function()
                        if self.filter ~= chosen then
                            self.filter = chosen
                            self.page = 1
                            self:refresh()
                        end
                    end,
                }))
                if i < #f_specs then
                    table.insert(f_items, deps.HorizontalSpan:new{ width = f_gap })
                end
            end
            filter_bar = deps.HorizontalGroup:new(f_items)
            filter_h = filter_bar:getSize().h + sc(6)
        end

        -- 3. Optional first-time welcome tip banner
        local welcome_seen = _G.G_reader_settings
            and type(_G.G_reader_settings.readSetting) == "function"
            and _G.G_reader_settings:readSetting(UI.SETTING_WELCOME_SEEN) == true
        local welcome_bar = nil
        local welcome_h = 0
        if installed_count == 0 and not welcome_seen then
            local dismiss_w = sc(96)
            local tip_w = math.max(sc(140), content_w - sc(24) - dismiss_w - sc(10))
            local tip_text = deps.TextBoxWidget:new{
                text = "點上方「★精選」看推薦 3 款，或點卡片看比較。",
                face = deps.getFace(18, false),
                fgcolor = deps.Blitbuffer.COLOR_BLACK,
                width = tip_w,
                alignment = "left",
            }
            local dismiss_btn = createButton(deps, {
                text = "知道了",
                width = dismiss_w,
                height = sc(36),
                text_font_size = 17,
                min_font_size = 15,
                padding_h = sc(4),
                show_parent = self,
                callback = function()
                    if _G.G_reader_settings and type(_G.G_reader_settings.saveSetting) == "function" then
                        _G.G_reader_settings:saveSetting(UI.SETTING_WELCOME_SEEN, true)
                    end
                    self:refresh()
                end,
            })
            welcome_bar = deps.FrameContainer:new{
                width = content_w,
                padding_left = sc(10),
                padding_right = sc(10),
                padding_top = sc(6),
                padding_bottom = sc(6),
                bordersize = sc(1),
                color = deps.Blitbuffer.COLOR_DARK_GRAY,
                background = deps.Blitbuffer.COLOR_LIGHT_GRAY,
                radius = sc(4),
                deps.HorizontalGroup:new{
                    align = "center",
                    tip_text,
                    deps.HorizontalSpan:new{ width = sc(10) },
                    dismiss_btn,
                },
            }
            welcome_h = welcome_bar:getSize().h + sc(6)
        end

        -- 4. Footer pagination bar (measured before computing cards per page)
        local nav_btn_w = sc(118)
        local page_info_w = math.max(sc(80), content_w - (nav_btn_w * 2))
        local footer_h_est = sc(56)

        local top_used_h = header_block:getSize().h + sc(6) + tab_bar:getSize().h + sc(6) + filter_h + welcome_h
        local body_h = math.max(sc(220), sh - top_used_h - footer_h_est - sc(12))

        -- Calibrated for 6" 300dpi Kindle so 3 large-print single-line-summary cards fit cleanly
        local card_gap = sc(9)
        local est_card_h = sc(148)
        local per_page = math.max(2, math.floor((body_h + card_gap) / (est_card_h + card_gap)))
        if #filtered == 0 then
            per_page = 1
        end

        local paged = UI.paginate(filtered, self.page, per_page)
        self.page = paged.page
        self.total_pages = paged.total_pages

        local cards_group = deps.VerticalGroup:new{ align = "center" }
        if cat_err and #all_fonts == 0 then
            table.insert(cards_group, deps.FrameContainer:new{
                width = content_w,
                padding = sc(20),
                bordersize = sc(1),
                color = deps.Blitbuffer.COLOR_DARK_GRAY,
                background = deps.Blitbuffer.COLOR_WHITE,
                radius = sc(6),
                deps.TextBoxWidget:new{
                    text = "目前無法讀取字型清單：\n" .. tostring(cat_err),
                    face = deps.getFace(20, false),
                    fgcolor = deps.Blitbuffer.COLOR_BLACK,
                    width = content_w - sc(40),
                    alignment = "center",
                },
            })
        elseif #paged.items == 0 and self.tab == "installed" then
            table.insert(cards_group, deps.VerticalSpan:new{ width = sc(28) })
            table.insert(cards_group, deps.FrameContainer:new{
                width = content_w,
                padding = sc(24),
                bordersize = sc(1),
                color = deps.Blitbuffer.COLOR_DARK_GRAY,
                background = deps.Blitbuffer.COLOR_WHITE,
                radius = sc(6),
                deps.VerticalGroup:new{
                    align = "center",
                    deps.TextWidget:new{
                        text = "尚未安裝任何繁中字型",
                        face = deps.getFace(22, true),
                        bold = true,
                        fgcolor = deps.Blitbuffer.COLOR_BLACK,
                    },
                    deps.VerticalSpan:new{ width = sc(10) },
                    deps.TextBoxWidget:new{
                        text = "回到「全部字型」，挑選喜歡的風格點右側「安裝」即可開始！",
                        face = deps.getFace(19, false),
                        fgcolor = deps.Blitbuffer.COLOR_BLACK,
                        width = content_w - sc(56),
                        alignment = "center",
                    },
                    deps.VerticalSpan:new{ width = sc(18) },
                    createButton(deps, {
                        text = "前往挑選字型",
                        width = sc(200),
                        height = sc(48),
                        text_font_size = 19,
                        min_font_size = 16,
                        primary = true,
                        show_parent = self,
                        callback = function()
                            self.tab = "all"
                            self.page = 1
                            self:refresh()
                        end,
                    }),
                },
            })
        else
            for idx, font in ipairs(paged.items) do
                local status, record = self.plugin.catalog:getFontStatus(font, installed_state, target_dir)
                local card = FontCard:new{
                    font = font,
                    status = status,
                    record = record,
                    catalog = self.plugin.catalog,
                    width = content_w,
                    show_parent = self,
                    on_open_detail = function(f)
                        self.plugin:openFontDetail(f, self)
                    end,
                    on_quick_install = function(f)
                        self.plugin:quickInstallFont(f, self)
                    end,
                }
                table.insert(cards_group, card)
                if idx < #paged.items then
                    table.insert(cards_group, deps.VerticalSpan:new{ width = card_gap })
                end
            end
        end

        local prev_btn = createButton(deps, {
            text = "上一頁",
            width = nav_btn_w,
            height = sc(42),
            text_font_size = 19,
            min_font_size = 16,
            enabled = (self.page > 1),
            show_parent = self,
            callback = function()
                self:onPrevPage()
            end,
        })
        local next_btn = createButton(deps, {
            text = "下一頁",
            width = nav_btn_w,
            height = sc(42),
            text_font_size = 19,
            min_font_size = 16,
            enabled = (self.page < self.total_pages),
            show_parent = self,
            callback = function()
                self:onNextPage()
            end,
        })
        local page_label = deps.CenterContainer:new{
            dimen = deps.Geom:new{ w = page_info_w, h = sc(42) },
            deps.TextWidget:new{
                text = string.format("第 %d / %d 頁", self.page, self.total_pages),
                face = deps.getFace(19, true),
                bold = true,
                fgcolor = deps.Blitbuffer.COLOR_BLACK,
            },
        }
        local footer = deps.VerticalGroup:new{
            align = "center",
            deps.LineWidget:new{
                dimen = deps.Geom:new{ w = content_w, h = sc(1) },
                background = deps.Blitbuffer.COLOR_DARK_GRAY,
            },
            deps.VerticalSpan:new{ width = sc(6) },
            deps.HorizontalGroup:new{
                align = "center",
                prev_btn,
                page_label,
                next_btn,
            },
            deps.VerticalSpan:new{ width = sc(6) },
        }

        local main_col = deps.VerticalGroup:new{
            align = "center",
            header_block,
            deps.VerticalSpan:new{ width = sc(6) },
            tab_bar,
            deps.VerticalSpan:new{ width = sc(6) },
        }
        if filter_bar then
            table.insert(main_col, filter_bar)
            table.insert(main_col, deps.VerticalSpan:new{ width = sc(6) })
        end
        if welcome_bar then
            table.insert(main_col, welcome_bar)
            table.insert(main_col, deps.VerticalSpan:new{ width = sc(6) })
        end
        table.insert(main_col, cards_group)

        local top_frame = deps.FrameContainer:new{
            width = sw,
            height = sh,
            padding_left = side_pad,
            padding_right = side_pad,
            padding_top = 0,
            padding_bottom = 0,
            bordersize = 0,
            background = deps.Blitbuffer.COLOR_WHITE,
            deps.VerticalGroup:new{
                align = "center",
                main_col,
            },
        }

        local bottom_footer = deps.BottomContainer:new{
            dimen = deps.Geom:new{ w = sw, h = sh },
            deps.FrameContainer:new{
                width = sw,
                padding_left = side_pad,
                padding_right = side_pad,
                padding_top = 0,
                padding_bottom = 0,
                bordersize = 0,
                background = deps.Blitbuffer.COLOR_WHITE,
                footer,
            },
        }

        self[1] = deps.OverlapGroup:new{
            dimen = deps.Geom:new{ w = sw, h = sh },
            top_frame,
            bottom_footer,
        }
    end

    function HomeView:refresh()
        self:buildLayout()
        deps.UIManager:setDirty(self, "ui")
    end

    function HomeView:onNextPage()
        if self.page < (self.total_pages or 1) then
            self.page = self.page + 1
            self:refresh()
        end
        return true
    end

    function HomeView:onPrevPage()
        if self.page > 1 then
            self.page = self.page - 1
            self:refresh()
        end
        return true
    end

    function HomeView:onSwipeNav(_, ges)
        if not ges or not ges.direction then
            return false
        end
        if ges.direction == "west" then
            return self:onNextPage()
        elseif ges.direction == "east" then
            return self:onPrevPage()
        end
        return false
    end

    function HomeView:onClose()
        deps.UIManager:close(self)
        return true
    end

    function HomeView:onShow()
        deps.UIManager:setDirty(self, "ui")
        return true
    end

    function HomeView:onCloseWidget()
        deps.UIManager:setDirty(nil, "ui")
    end

    return HomeView
end

local function buildFontDetailViewClass(deps)
    local FontDetailView = deps.FocusManager:extend{
        covers_fullscreen = true,
        plugin = nil,
        font = nil,
        home_view = nil,
    }

    function FontDetailView:init()
        local sw = deps.Device.screen:getWidth()
        local sh = deps.Device.screen:getHeight()
        self.dimen = deps.Geom:new{ w = sw, h = sh }
        self.key_events = {
            Close = { { "Back" }, { "Escape" } },
        }
        self:buildLayout()
    end

    function FontDetailView:buildLayout()
        local sc = deps.sc
        local sw = deps.Device.screen:getWidth()
        local sh = deps.Device.screen:getHeight()
        self.dimen = deps.Geom:new{ w = sw, h = sh }

        local side_pad = sc(18)
        local content_w = sw - (side_pad * 2)

        local installed_state = self.plugin.catalog:loadInstalled()
        local target_dir = self.plugin.getTargetDir and self.plugin:getTargetDir() or nil
        local status, record = self.plugin.catalog:getFontStatus(self.font, installed_state, target_dir)
        local variant_keys = self.plugin.catalog:getVariantKeys(self.font)
        local default_spec = self.plugin.catalog:resolveFontTarget(self.font, nil)
        local all_fonts = {}
        if type(self.plugin.catalog.loadCatalog) == "function" then
            local cat_data = self.plugin.catalog:loadCatalog()
            all_fonts = (cat_data and cat_data.fonts) or {}
        end
        local installed_peers = (status == "not_installed")
            and UI.findInstalledAlternatives(self.font, all_fonts, installed_state, self.plugin.catalog, target_dir)
            or {}

        -- 1. Header bar
        local back_w = sc(104)
        local close_w = sc(80)
        local title_w = math.max(sc(100), content_w - back_w - close_w - sc(16))
        local header_row = deps.HorizontalGroup:new{
            align = "center",
            createButton(deps, {
                text = "← 返回",
                width = back_w,
                height = sc(44),
                text_font_size = 18,
                min_font_size = 15,
                padding_h = sc(4),
                show_parent = self,
                callback = function()
                    self:onClose()
                end,
            }),
            deps.HorizontalSpan:new{ width = sc(8) },
            deps.CenterContainer:new{
                dimen = deps.Geom:new{ w = title_w, h = sc(44) },
                deps.TextWidget:new{
                    text = self.font.name or "",
                    face = deps.getFace(24, true),
                    bold = true,
                    fgcolor = deps.Blitbuffer.COLOR_BLACK,
                    max_width = title_w,
                },
            },
            deps.HorizontalSpan:new{ width = sc(8) },
            createButton(deps, {
                text = "關閉",
                width = close_w,
                height = sc(44),
                text_font_size = 18,
                min_font_size = 15,
                padding_h = sc(4),
                show_parent = self,
                callback = function()
                    self:onClose()
                end,
            }),
        }

        -- 2. Meta info row
        local status_text
        if status == "installed" and record then
            status_text = "✓ 已安裝" .. (record.variant and (" · " .. UI.formatVariantShort(record.variant)) or "")
        elseif status == "external" and record then
            status_text = "● 裝置已有同名檔（手動放置"
                .. (record.variant and (" · " .. UI.formatVariantShort(record.variant)) or "") .. "）"
        elseif status == "update_available" and record then
            status_text = "● 可更新至 " .. tostring(self.font.version)
        elseif status == "missing_file" then
            status_text = "⚠ 檔案遺失"
        else
            status_text = "尚未安裝"
        end
        local meta_line = string.format(
            "%s · 版本 %s · 約 %s · %s",
            self.font.category or "字型",
            tostring(self.font.version or ""),
            UI.formatBytes(default_spec.download_size),
            tostring(self.font.license or "免費開源")
        )
        local meta_block = deps.VerticalGroup:new{
            align = "left",
            deps.TextBoxWidget:new{
                text = meta_line,
                face = deps.getFace(18, false),
                fgcolor = deps.Blitbuffer.COLOR_BLACK,
                width = content_w,
                alignment = "left",
            },
            deps.VerticalSpan:new{ width = sc(4) },
            deps.TextWidget:new{
                text = "狀態：" .. status_text,
                face = deps.getFace(20, true),
                bold = true,
                fgcolor = deps.Blitbuffer.COLOR_BLACK,
                max_width = content_w,
            },
        }

        -- 3. Live preview card (large 28pt face for comfortable reading)
        local preview_inner_w = content_w - sc(28)
        local preview_children = { align = "left" }
        if (status == "installed" or status == "update_available" or status == "external")
            and record and record.filepath then
            local ok_face, preview_face = pcall(deps.Font.getFace, deps.Font, record.filepath, 28)
            if ok_face and preview_face then
                local preview_title = (status == "external")
                    and "即時試讀預覽（裝置既有字型）"
                    or "即時試讀預覽（已安裝字型）"
                table.insert(preview_children, deps.TextWidget:new{
                    text = preview_title,
                    face = deps.getFace(18, true),
                    bold = true,
                    fgcolor = deps.Blitbuffer.COLOR_BLACK,
                })
                table.insert(preview_children, deps.VerticalSpan:new{ width = sc(10) })
                table.insert(preview_children, deps.TextBoxWidget:new{
                    text = UI.getPreviewText(self.font),
                    face = preview_face,
                    fgcolor = deps.Blitbuffer.COLOR_BLACK,
                    width = preview_inner_w,
                    alignment = "left",
                })
            else
                table.insert(preview_children, deps.TextWidget:new{
                    text = "預覽暫時無法載入",
                    face = deps.getFace(19, true),
                    bold = true,
                    fgcolor = deps.Blitbuffer.COLOR_BLACK,
                })
                table.insert(preview_children, deps.VerticalSpan:new{ width = sc(6) })
                table.insert(preview_children, deps.TextBoxWidget:new{
                    text = "已安裝完成，重啟 KOReader 後即可於閱讀選單正常套用與預覽。",
                    face = deps.getFace(18, false),
                    fgcolor = deps.Blitbuffer.COLOR_BLACK,
                    width = preview_inner_w,
                    alignment = "left",
                })
            end
        else
            table.insert(preview_children, deps.TextWidget:new{
                text = "字型風格特色",
                face = deps.getFace(18, true),
                bold = true,
                fgcolor = deps.Blitbuffer.COLOR_BLACK,
            })
            table.insert(preview_children, deps.VerticalSpan:new{ width = sc(8) })
            table.insert(preview_children, deps.TextBoxWidget:new{
                text = UI.getFontSummary(self.font),
                face = deps.getFace(21, false),
                fgcolor = deps.Blitbuffer.COLOR_BLACK,
                width = preview_inner_w,
                alignment = "left",
            })
            table.insert(preview_children, deps.VerticalSpan:new{ width = sc(8) })
            table.insert(preview_children, deps.TextBoxWidget:new{
                text = "安裝後，此處會直接以本字型顯示繁中預覽。",
                face = deps.getFace(18, false),
                fgcolor = deps.Blitbuffer.COLOR_BLACK,
                width = preview_inner_w,
                alignment = "left",
            })
        end

        local preview_card = deps.FrameContainer:new{
            width = content_w,
            padding = sc(14),
            bordersize = sc(2),
            color = deps.Blitbuffer.COLOR_BLACK,
            background = deps.Blitbuffer.COLOR_WHITE,
            radius = sc(6),
            deps.VerticalGroup:new(preview_children),
        }

        -- 4. Prepare description text (built into TextBoxWidget or ScrollTextWidget after measuring bottom buttons)
        local desc_parts = {}
        if #installed_peers > 0 then
            table.insert(
                desc_parts,
                "同類已安裝提醒：你已安裝「" .. table.concat(installed_peers, "、")
                    .. "」，通常不必重複安裝；若想換手感也可安心加裝。"
            )
        end
        local rel_text = UI.getFontRelationText(self.font)
        if rel_text and rel_text ~= "" then
            table.insert(desc_parts, rel_text)
        end
        local lineage_text = UI.getFontLineage(self.font)
        if lineage_text and lineage_text ~= "" then
            table.insert(desc_parts, "血統來源：" .. lineage_text)
        end
        if self.font.description and self.font.description ~= "" then
            table.insert(desc_parts, self.font.description)
        end
        if #variant_keys > 0 then
            if isS2tVariantFont(self.font) then
                if self.font.variants["S2T_STD"] then
                    table.insert(desc_parts, "選擇小撇步：想連詞彙一起轉成台灣用語，推薦選「台灣用語版（-TW，建議）」；只想轉繁體字形不改用語，可選「標準字形版」。")
                else
                    table.insert(desc_parts, "選擇小撇步：若想自動轉詞彙與台灣慣用語，推薦選「台灣用語版（-TW，建議）」；若遇到疊字或相容問題，可改裝「穩定通用版（-T）」。")
                end
            else
                table.insert(desc_parts, "選擇小撇步：若無特殊需求，推薦選「台灣標準寫法（建議）」；偏愛傳統書籍印刷筆劃可選「傳承印刷寫法」。")
            end
        end
        if status == "external" and record then
            table.insert(
                desc_parts,
                "偵測到既有檔案：" .. tostring(record.filepath)
                    .. (record.size and ("（" .. UI.formatBytes(record.size) .. "）") or "")
                    .. "\n你可以直接「納入管理（不重下）」，或重新下載新版並覆蓋。"
            )
        end
        if type(self.font.warnings) == "table" then
            for _, w in ipairs(self.font.warnings) do
                table.insert(desc_parts, "提醒：" .. w)
            end
        end
        local desc_text = table.concat(desc_parts, "\n\n")

        -- 5. Bottom action area (full-width stacked buttons so large text never shrinks!)
        local action_rows = { align = "center" }
        local on_changed = function()
            self:refresh()
            if self.home_view and type(self.home_view.refresh) == "function" then
                self.home_view:refresh()
            end
        end

        if #variant_keys > 0 then
            for i, vkey in ipairs(variant_keys) do
                local spec = self.plugin.catalog:resolveFontTarget(self.font, vkey)
                local existing_v = self.plugin.catalog.findExistingVariantFile
                    and self.plugin.catalog:findExistingVariantFile(self.font, vkey, target_dir)
                local prefix = "安裝"
                local skip_confirm = false
                if status == "update_available" then
                    prefix = "更新"
                elseif status == "installed" and record and record.variant == vkey then
                    prefix = "重裝"
                elseif existing_v and (not record or record.external or record.variant ~= vkey) then
                    prefix = "覆蓋"
                    skip_confirm = true
                end
                local label = string.format("%s %s（%s）", prefix, UI.formatVariantLabel(vkey, spec.variant_label), UI.formatBytes(spec.download_size))
                local chosen_key = vkey
                table.insert(action_rows, createButton(deps, {
                    text = label,
                    width = content_w,
                    height = sc(50),
                    text_font_size = 19,
                    min_font_size = 16,
                    primary = (vkey == "TW" or i == 1),
                    show_parent = self,
                    callback = function()
                        self.plugin:startInstallFlow(
                            self.font, chosen_key, on_changed, { skip_overwrite_confirm = skip_confirm }
                        )
                    end,
                }))
                if i < #variant_keys then
                    table.insert(action_rows, deps.VerticalSpan:new{ width = sc(8) })
                end
            end
            if status == "external" and record then
                local adopt_spec = self.plugin.catalog:resolveFontTarget(self.font, record.variant)
                local mode = self.plugin:getInstallMode()
                table.insert(action_rows, deps.VerticalSpan:new{ width = sc(8) })
                table.insert(action_rows, createButton(deps, {
                    text = "將既有字型納入管理（不重下）",
                    width = content_w,
                    height = sc(48),
                    text_font_size = 19,
                    min_font_size = 16,
                    primary = true,
                    show_parent = self,
                    callback = function()
                        self.plugin:adoptExistingFont(self.font, adopt_spec, mode, target_dir, on_changed)
                    end,
                }))
            end
        elseif status == "external" and record then
            local mode = self.plugin:getInstallMode()
            table.insert(action_rows, createButton(deps, {
                text = "納入管理（不重下）",
                width = content_w,
                height = sc(50),
                text_font_size = 19,
                min_font_size = 16,
                primary = true,
                show_parent = self,
                callback = function()
                    self.plugin:adoptExistingFont(self.font, default_spec, mode, target_dir, on_changed)
                end,
            }))
            table.insert(action_rows, deps.VerticalSpan:new{ width = sc(8) })
            table.insert(action_rows, createButton(deps, {
                text = "下載並覆蓋（" .. UI.formatBytes(default_spec.download_size) .. "）",
                width = content_w,
                height = sc(48),
                text_font_size = 19,
                min_font_size = 16,
                primary = false,
                show_parent = self,
                callback = function()
                    self.plugin:startInstallFlow(self.font, nil, on_changed, { skip_overwrite_confirm = true })
                end,
            }))
        else
            local action_label
            if status == "update_available" then
                action_label = "立即更新至 " .. tostring(self.font.version) .. "（" .. UI.formatBytes(default_spec.download_size) .. "）"
            elseif status == "installed" then
                action_label = "重新安裝（" .. UI.formatBytes(default_spec.download_size) .. "）"
            elseif status == "missing_file" then
                action_label = "重新下載並安裝（" .. UI.formatBytes(default_spec.download_size) .. "）"
            else
                action_label = "立即下載並安裝（" .. UI.formatBytes(default_spec.download_size) .. "）"
            end
            table.insert(action_rows, createButton(deps, {
                text = action_label,
                width = content_w,
                height = sc(52),
                text_font_size = 20,
                min_font_size = 17,
                primary = (status ~= "installed"),
                show_parent = self,
                callback = function()
                    self.plugin:startInstallFlow(self.font, nil, on_changed)
                end,
            }))
        end

        if record and not record.external then
            local gap = sc(10)
            local half_w = math.floor((content_w - gap) / 2)
            table.insert(action_rows, deps.VerticalSpan:new{ width = sc(10) })
            table.insert(action_rows, deps.HorizontalGroup:new{
                align = "center",
                createButton(deps, {
                    text = "如何套用字型？",
                    width = half_w,
                    height = sc(46),
                    text_font_size = 19,
                    min_font_size = 16,
                    show_parent = self,
                    callback = function()
                        self.plugin:openBeginnerGuide()
                    end,
                }),
                deps.HorizontalSpan:new{ width = gap },
                createButton(deps, {
                    text = "移除字型",
                    width = content_w - half_w - gap,
                    height = sc(46),
                    text_font_size = 19,
                    min_font_size = 16,
                    show_parent = self,
                    callback = function()
                        self.plugin:confirmRemoveFont(self.font, record, on_changed)
                    end,
                }),
            })
        end

        local bottom_frame = deps.FrameContainer:new{
            width = sw,
            padding_left = side_pad,
            padding_right = side_pad,
            padding_top = sc(10),
            padding_bottom = sc(16),
            bordersize = 0,
            background = deps.Blitbuffer.COLOR_WHITE,
            deps.VerticalGroup:new(action_rows),
        }

        local top_section = deps.VerticalGroup:new{
            align = "center",
            deps.VerticalSpan:new{ width = sc(12) },
            header_row,
            deps.VerticalSpan:new{ width = sc(10) },
            deps.LineWidget:new{
                dimen = deps.Geom:new{ w = content_w, h = sc(1) },
                background = deps.Blitbuffer.COLOR_DARK_GRAY,
            },
            deps.VerticalSpan:new{ width = sc(12) },
            meta_block,
            deps.VerticalSpan:new{ width = sc(12) },
            preview_card,
            deps.VerticalSpan:new{ width = sc(12) },
        }

        local avail_desc_h = math.max(sc(96), sh - top_section:getSize().h - bottom_frame:getSize().h - sc(12))
        local desc_box = deps.TextBoxWidget:new{
            text = desc_text,
            face = deps.getFace(19, false),
            fgcolor = deps.Blitbuffer.COLOR_BLACK,
            width = content_w,
            alignment = "left",
        }
        local desc_block = desc_box
        if desc_box:getSize().h > avail_desc_h and deps.ScrollTextWidget then
            desc_block = deps.ScrollTextWidget:new{
                text = desc_text,
                face = deps.getFace(19, false),
                fgcolor = deps.Blitbuffer.COLOR_BLACK,
                width = content_w,
                height = avail_desc_h,
                dialog = self,
            }
        end

        local main_col = deps.VerticalGroup:new{
            align = "center",
            top_section,
            desc_block,
        }

        local top_frame = deps.FrameContainer:new{
            width = sw,
            height = sh,
            padding_left = side_pad,
            padding_right = side_pad,
            padding_top = 0,
            padding_bottom = 0,
            bordersize = 0,
            background = deps.Blitbuffer.COLOR_WHITE,
            main_col,
        }

        local bottom_actions = deps.BottomContainer:new{
            dimen = deps.Geom:new{ w = sw, h = sh },
            bottom_frame,
        }

        self[1] = deps.OverlapGroup:new{
            dimen = deps.Geom:new{ w = sw, h = sh },
            top_frame,
            bottom_actions,
        }
    end

    function FontDetailView:refresh()
        self:buildLayout()
        deps.UIManager:setDirty(self, "ui")
    end

    function FontDetailView:onClose()
        deps.UIManager:close(self)
        return true
    end

    function FontDetailView:onShow()
        deps.UIManager:setDirty(self, "ui")
        return true
    end

    function FontDetailView:onCloseWidget()
        deps.UIManager:setDirty(nil, "ui")
    end

    return FontDetailView
end

function UI.openHome(plugin)
    local deps = loadUiDeps()
    local FontCard = buildFontCardClass(deps)
    local HomeView = buildHomeViewClass(deps, FontCard)
    local view = HomeView:new{ plugin = plugin }
    deps.UIManager:show(view)
    return view
end

function UI.openFontDetail(plugin, font, home_view)
    local deps = loadUiDeps()
    local FontDetailView = buildFontDetailViewClass(deps)
    local view = FontDetailView:new{
        plugin = plugin,
        font = font,
        home_view = home_view,
    }
    deps.UIManager:show(view)
    return view
end

function UI.showVariantPicker(font, status, record, plugin, on_pick)
    local deps = loadUiDeps()
    local variant_keys = plugin.catalog:getVariantKeys(font)
    local target_dir = plugin.getTargetDir and plugin:getTargetDir() or nil
    local buttons = {}
    local dialog

    for _, vkey in ipairs(variant_keys) do
        local spec = plugin.catalog:resolveFontTarget(font, vkey)
        local existing_v = plugin.catalog.findExistingVariantFile
            and plugin.catalog:findExistingVariantFile(font, vkey, target_dir)
        local prefix = "安裝 "
        local extra = ""
        if status == "update_available" then
            prefix = "更新至 "
        elseif status == "installed" and record and record.variant == vkey then
            prefix = "重新安裝 "
        elseif existing_v and (not record or record.external or record.variant ~= vkey) then
            extra = " · 裝置已有同名檔"
        end
        local chosen = vkey
        table.insert(buttons, {
            {
                text = prefix .. UI.formatVariantLabel(vkey, spec.variant_label)
                    .. "（" .. UI.formatBytes(spec.download_size) .. extra .. "）",
                callback = function()
                    deps.UIManager:close(dialog)
                    if type(on_pick) == "function" then
                        on_pick(chosen)
                    end
                end,
            },
        })
    end

    table.insert(buttons, {
        {
            text = "取消",
            callback = function()
                deps.UIManager:close(dialog)
            end,
        },
    })

    local picker_hint
    if isS2tVariantFont(font) then
        if font.variants["S2T_STD"] then
            picker_hint = "\n\n不確定要選哪個？選「台灣用語版（-TW，建議）」就對了！\n• -TW 台灣用語版：自動選字＋轉台灣詞彙（如鼠標→滑鼠）\n• 標準字形版：只轉繁體字形，不更動原書用語"
        else
            picker_hint = "\n\n不確定要選哪個？選「台灣用語版（-TW，建議）」就對了！\n• -TW 台灣用語版：依詞彙自動選字＋轉台灣慣用語\n• -T 穩定通用版：單字對應，各閱讀器相容性最穩"
        end
    else
        picker_hint = "\n\n不確定要選哪個？選「台灣標準寫法（建議）」就對了！\n• 台灣標準：符合日常教育筆劃\n• 傳承印刷：傳統古典書籍筆劃"
    end

    dialog = deps.ButtonDialog:new{
        title = (font.name or "選擇字型版本") .. picker_hint,
        title_align = "left",
        buttons = buttons,
    }
    deps.UIManager:show(dialog)
    return dialog
end

local function buildBeginnerGuideViewClass(deps)
    local GuideView = deps.FocusManager:extend{
        covers_fullscreen = true,
        platform_info = nil,
        page = 1,
    }

    function GuideView:init()
        local sw = deps.Device.screen:getWidth()
        local sh = deps.Device.screen:getHeight()
        self.dimen = deps.Geom:new{ w = sw, h = sh }
        self.pages = UI.getBeginnerGuidePages(self.platform_info)
        self.total_pages = #self.pages
        self.key_events = {
            Close = { { "Back" }, { "Escape" } },
            NextPage = { { "RPgFwd" }, { "LPgFwd" } },
            PrevPage = { { "RPgBack" }, { "LPgBack" } },
        }
        self.ges_events = {
            SwipeNav = {
                deps.GestureRange:new{
                    ges = "swipe",
                    range = function() return self.dimen end,
                },
            },
        }
        self:buildLayout()
    end

    function GuideView:buildLayout()
        local sc = deps.sc
        local sw = deps.Device.screen:getWidth()
        local sh = deps.Device.screen:getHeight()
        self.dimen = deps.Geom:new{ w = sw, h = sh }

        local side_pad = sc(16)
        local content_w = sw - (side_pad * 2)
        self.pages = self.pages or UI.getBeginnerGuidePages(self.platform_info)
        self.total_pages = math.max(1, #self.pages)
        if self.page < 1 then
            self.page = 1
        elseif self.page > self.total_pages then
            self.page = self.total_pages
        end
        local cur = self.pages[self.page]

        -- 1. Header bar
        local close_w = sc(76)
        local title_w = math.max(sc(140), content_w - close_w - sc(10))
        local title_col = deps.VerticalGroup:new{
            align = "left",
            deps.TextWidget:new{
                text = "新手使用指南",
                face = deps.getFace(24, true),
                bold = true,
                fgcolor = deps.Blitbuffer.COLOR_BLACK,
                max_width = title_w,
            },
            deps.VerticalSpan:new{ width = sc(2) },
            deps.TextWidget:new{
                text = cur.subtitle or "",
                face = deps.getFace(17, false),
                fgcolor = deps.Blitbuffer.COLOR_BLACK,
                max_width = title_w,
            },
        }
        local close_btn = createButton(deps, {
            text = "關閉",
            width = close_w,
            height = sc(40),
            text_font_size = 19,
            min_font_size = 16,
            padding_h = sc(4),
            show_parent = self,
            callback = function()
                self:onClose()
            end,
        })
        local hdr_h = math.max(title_col:getSize().h, close_btn:getSize().h)
        local header_row = deps.HorizontalGroup:new{
            align = "center",
            deps.LeftContainer:new{
                dimen = deps.Geom:new{ w = title_w, h = hdr_h },
                title_col,
            },
            deps.HorizontalSpan:new{ width = sc(10) },
            deps.RightContainer:new{
                dimen = deps.Geom:new{ w = close_w, h = hdr_h },
                close_btn,
            },
        }

        -- 2. Quick 4-tab bar
        local tab_gap = sc(6)
        local tab_w = math.floor((content_w - (tab_gap * (#self.pages - 1))) / #self.pages)
        local tab_items = { align = "center" }
        for i, p in ipairs(self.pages) do
            local w = (i == #self.pages)
                and (content_w - (tab_w * (#self.pages - 1)) - (tab_gap * (#self.pages - 1)))
                or tab_w
            local target_page = i
            table.insert(tab_items, createButton(deps, {
                text = p.tab,
                width = w,
                height = sc(40),
                text_font_size = 19,
                min_font_size = 16,
                padding_h = sc(4),
                primary = (self.page == target_page),
                show_parent = self,
                callback = function()
                    if self.page ~= target_page then
                        self.page = target_page
                        self:refresh()
                    end
                end,
            }))
            if i < #self.pages then
                table.insert(tab_items, deps.HorizontalSpan:new{ width = tab_gap })
            end
        end
        local tab_bar = deps.HorizontalGroup:new(tab_items)

        -- 3. Three spacious high-contrast cards (zero scrolling on 6" Kindle)
        local card_gap = sc(10)
        local card_pad_h = sc(14)
        local card_pad_v = sc(12)
        local card_inner_w = content_w - (card_pad_h * 2) - sc(2)
        local cards_col = deps.VerticalGroup:new{ align = "center" }
        for i, c in ipairs(cur.cards or {}) do
            local card = deps.FrameContainer:new{
                width = content_w,
                padding_left = card_pad_h,
                padding_right = card_pad_h,
                padding_top = card_pad_v,
                padding_bottom = card_pad_v,
                bordersize = sc(1),
                color = deps.Blitbuffer.COLOR_DARK_GRAY,
                background = deps.Blitbuffer.COLOR_WHITE,
                radius = sc(6),
                deps.VerticalGroup:new{
                    align = "left",
                    deps.TextWidget:new{
                        text = c.title or "",
                        face = deps.getFace(20, true),
                        bold = true,
                        fgcolor = deps.Blitbuffer.COLOR_BLACK,
                        max_width = card_inner_w,
                    },
                    deps.VerticalSpan:new{ width = sc(6) },
                    deps.TextBoxWidget:new{
                        text = c.body or "",
                        face = deps.getFace(18, false),
                        fgcolor = deps.Blitbuffer.COLOR_BLACK,
                        width = card_inner_w,
                        alignment = "left",
                    },
                },
            }
            table.insert(cards_col, card)
            if i < #cur.cards then
                table.insert(cards_col, deps.VerticalSpan:new{ width = card_gap })
            end
        end

        -- 4. Footer pagination bar (last page shows primary "完成")
        local nav_w = sc(118)
        local info_w = math.max(sc(80), content_w - (nav_w * 2))
        local is_last = (self.page >= self.total_pages)
        local prev_btn = createButton(deps, {
            text = "上一頁",
            width = nav_w,
            height = sc(44),
            text_font_size = 19,
            min_font_size = 16,
            enabled = (self.page > 1),
            show_parent = self,
            callback = function()
                self:onPrevPage()
            end,
        })
        local next_btn = createButton(deps, {
            text = is_last and "完成" or "下一頁",
            width = nav_w,
            height = sc(44),
            text_font_size = 19,
            min_font_size = 16,
            primary = is_last,
            show_parent = self,
            callback = function()
                if is_last then
                    self:onClose()
                else
                    self:onNextPage()
                end
            end,
        })
        local page_label = deps.CenterContainer:new{
            dimen = deps.Geom:new{ w = info_w, h = sc(44) },
            deps.TextWidget:new{
                text = string.format("第 %d / %d 頁", self.page, self.total_pages),
                face = deps.getFace(19, true),
                bold = true,
                fgcolor = deps.Blitbuffer.COLOR_BLACK,
            },
        }
        local footer = deps.VerticalGroup:new{
            align = "center",
            deps.LineWidget:new{
                dimen = deps.Geom:new{ w = content_w, h = sc(1) },
                background = deps.Blitbuffer.COLOR_DARK_GRAY,
            },
            deps.VerticalSpan:new{ width = sc(8) },
            deps.HorizontalGroup:new{
                align = "center",
                prev_btn,
                page_label,
                next_btn,
            },
            deps.VerticalSpan:new{ width = sc(8) },
        }

        local main_col = deps.VerticalGroup:new{
            align = "center",
            deps.VerticalSpan:new{ width = sc(8) },
            header_row,
            deps.VerticalSpan:new{ width = sc(8) },
            deps.LineWidget:new{
                dimen = deps.Geom:new{ w = content_w, h = sc(1) },
                background = deps.Blitbuffer.COLOR_DARK_GRAY,
            },
            deps.VerticalSpan:new{ width = sc(8) },
            tab_bar,
            deps.VerticalSpan:new{ width = sc(12) },
            cards_col,
        }

        local top_frame = deps.FrameContainer:new{
            width = sw,
            height = sh,
            padding_left = side_pad,
            padding_right = side_pad,
            padding_top = 0,
            padding_bottom = 0,
            bordersize = 0,
            background = deps.Blitbuffer.COLOR_WHITE,
            main_col,
        }

        local bottom_footer = deps.BottomContainer:new{
            dimen = deps.Geom:new{ w = sw, h = sh },
            deps.FrameContainer:new{
                width = sw,
                padding_left = side_pad,
                padding_right = side_pad,
                padding_top = 0,
                padding_bottom = 0,
                bordersize = 0,
                background = deps.Blitbuffer.COLOR_WHITE,
                footer,
            },
        }

        self[1] = deps.OverlapGroup:new{
            dimen = deps.Geom:new{ w = sw, h = sh },
            top_frame,
            bottom_footer,
        }
    end

    function GuideView:refresh()
        self:buildLayout()
        deps.UIManager:setDirty(self, "ui")
    end

    function GuideView:onNextPage()
        if self.page < (self.total_pages or 1) then
            self.page = self.page + 1
            self:refresh()
        end
        return true
    end

    function GuideView:onPrevPage()
        if self.page > 1 then
            self.page = self.page - 1
            self:refresh()
        end
        return true
    end

    function GuideView:onSwipeNav(_, ges)
        if not ges or not ges.direction then
            return false
        end
        if ges.direction == "west" then
            return self:onNextPage()
        elseif ges.direction == "east" then
            return self:onPrevPage()
        end
        return false
    end

    function GuideView:onClose()
        deps.UIManager:close(self)
        return true
    end

    function GuideView:onShow()
        deps.UIManager:setDirty(self, "ui")
        return true
    end

    function GuideView:onCloseWidget()
        deps.UIManager:setDirty(nil, "ui")
    end

    return GuideView
end

function UI.showBeginnerGuide(platform_info)
    local deps = loadUiDeps()
    local GuideView = buildBeginnerGuideViewClass(deps)
    local viewer = GuideView:new{ platform_info = platform_info }
    deps.UIManager:show(viewer)
    return viewer
end

function UI.showSettingsHub(plugin, on_changed)
    local deps = loadUiDeps()
    local mode = plugin:getInstallMode()
    local mode_text = (mode == "shared") and "與原生書櫃共用" or "僅供 KOReader 使用"
    local mirror_label = plugin:getMirrorSummaryLabel()
    local catalog_source = plugin:getCatalogSourceLabel()
    local dialog

    dialog = deps.ButtonDialog:new{
        title = "設定與進階工具",
        title_align = "center",
        buttons = {
            {
                {
                    text = "安裝位置：" .. mode_text,
                    callback = function()
                        deps.UIManager:close(dialog)
                        plugin:openInstallModePicker(on_changed)
                    end,
                },
            },
            {
                {
                    text = "下載加速鏡像：" .. mirror_label,
                    callback = function()
                        deps.UIManager:close(dialog)
                        plugin:openMirrorSettingsDialog(on_changed)
                    end,
                },
            },
            {
                {
                    text = "遠端字型清單：" .. catalog_source,
                    callback = function()
                        deps.UIManager:close(dialog)
                        plugin:openRemoteCatalogDialog(on_changed)
                    end,
                },
            },
            {
                {
                    text = "進階：裝置狀態與診斷",
                    callback = function()
                        deps.UIManager:close(dialog)
                        plugin:showDirectoryStatus()
                    end,
                },
            },
            {
                {
                    text = "授權與官方來源總覽",
                    callback = function()
                        deps.UIManager:close(dialog)
                        plugin:showLicensesAndSources()
                    end,
                },
            },
            {
                {
                    text = "關閉",
                    callback = function()
                        deps.UIManager:close(dialog)
                    end,
                },
            },
        },
    }
    deps.UIManager:show(dialog)
    return dialog
end

-- Exposed for unit testing with mock KOReader widget environments.
UI._buildFontCardClass = buildFontCardClass
UI._buildHomeViewClass = buildHomeViewClass
UI._buildFontDetailViewClass = buildFontDetailViewClass
UI._buildBeginnerGuideViewClass = buildBeginnerGuideViewClass
UI._fitButtonFontSize = fitButtonFontSize

return UI
