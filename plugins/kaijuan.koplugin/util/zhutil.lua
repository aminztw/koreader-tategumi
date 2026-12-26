-- 中文專屬工具：常用繁簡對照轉換、搜尋詞雙向擴展、UTF-8 邊界安全截斷與檔名淨化
local StringUtil = require("kaijuan.util.stringutil")

local ZhUtil = {}

-- 常用 1-to-1 繁簡字對（涵蓋古籍、文學、歷史、哲學與現代科技書名高頻字）
-- 每對兩個 UTF-8 字元緊密排列：繁體字 + 簡體字
local PAIRS = {
    -- 書名、閱讀、出版
    "書书", "開开", "卷卷", "館馆", "圖图", "編编", "譯译", "錄录", "總总", "集集",
    "選选", "讀读", "寫写", "語语", "詞词", "詩诗", "韻韵", "論论", "說说", "記记",
    "傳传", "註注", "釋释", "評评", "導导", "綱纲", "類类", "鑑鉴", "覽览", "雜杂",
    "誌志", "報报", "聞闻", "紙纸", "頁页", "冊册", "裝装", "訂订", "印印", "版版",
    "閣阁", "齋斋", "軒轩", "樓楼", "臺台", "庫库", "藏藏", "輯辑", "彙汇", "條条",
    -- 朝代、歷史、地理、人文
    "國国", "漢汉", "華华", "歷历", "朝朝", "代代", "東东", "西西", "南南", "北北",
    "中中", "邊边", "關关", "門门", "戰战", "軍军", "將将", "帥帅", "營营", "陣阵",
    "亂乱", "變变", "興兴", "廢废", "復复", "統统", "紀纪", "年年", "歲岁", "時时",
    "舊旧", "新新", "實实", "虛虚", "陽阳", "陰阴", "風风", "雲云", "龍龙", "鳳凤",
    "馬马", "鳥鸟", "魚鱼", "龜龟", "蟲虫", "獸兽", "飛飞", "長长", "廣广", "遠远",
    "進进", "退退", "過过", "運运", "動动", "靜静", "達达", "還还", "這这", "個个",
    "們们", "來来", "從从", "與与", "為为", "無无", "有有", "歸归", "見见", "觀观",
    "聞闻", "聽听", "問问", "答答", "議议", "讓让", "請请", "講讲", "談谈", "識识",
    "證证", "認认", "試试", "詳详", "細细", "該该", "誠诚", "誤误", "誰谁", "調调",
    "謝谢", "謹谨", "譽誉", "負负", "責责", "質质", "貨货", "財财", "貧贫", "富富",
    "貴贵", "買买", "賣卖", "資资", "賦赋", "賞赏", "賜赐", "賢贤", "敗败", "費费",
    -- 經典與文學常見字（四大名著、諸子、詩詞）
    "紅红", "夢梦", "義义", "遊游", "西西", "滸浒", "水水", "經经", "緯纬", "禮礼",
    "樂乐", "易易", "春春", "秋秋", "戰战", "策策", "莊庄", "韓韩", "孫孙", "吳吴",
    "趙赵", "魏魏", "齊齐", "楚楚", "秦秦", "晉晋", "隋隋", "唐唐", "宋宋", "元元",
    "明明", "清清", "俠侠", "隱隐", "仙仙", "神神", "靈灵", "鬼鬼", "魔魔", "怪怪",
    "愛爱", "戀恋", "情情", "懷怀", "憂忧", "懼惧", "驚惊", "嘆叹", "憐怜", "憤愤",
    "願愿", "憶忆", "慮虑", "態态", "慶庆", "應应", "戀恋", "聖圣", "廟庙", "禪禅",
    "佛佛", "覺觉", "悟悟", "壽寿", "福福", "緣缘", "斷断", "絕绝", "續续", "終终",
    "絲丝", "線线", "網网", "絡络", "維维", "結结", "繪绘", "繼继", "紀纪", "組组",
    "織织", "統统", "經经", "練练", "緊紧", "繁繁", "簡简", "節节", "篇篇", "箋笺",
    "筆笔", "籌筹", "算算", "範范", "築筑", "篤笃", "籃篮", "類类", "糧粮", "精精",
    "純纯", "素素", "終终", "約约", "級级", "紛纷", "納纳", "紙纸", "紡纺", "紹绍",
    -- 現代學術、科技、生活
    "學学", "科科", "術术", "藝艺", "醫医", "藥药", "農农", "工工", "商商", "政政",
    "濟济", "哲哲", "體体", "系系", "統统", "設设", "計计", "構构", "架架", "軟软",
    "硬硬", "電电", "腦脑", "機机", "器器", "數数", "據据", "資资", "訊讯", "息息",
    "路路", "演演", "法法", "程程", "序序", "碼码", "開开", "發发", "源源", "測测",
    "驗验", "實实", "習习", "題题", "解解", "決决", "優优", "化化", "專专", "業业",
    "職职", "場场", "營营", "銷销", "管管", "理理", "務务", "財财", "稅税", "銀银",
    "環环", "境境", "氣气", "溫温", "熱热", "壓压", "能能", "動动", "層层", "區区",
    "點点", "線线", "面面", "圓圆", "規规", "則则", "標标", "準准", "權权", "利利",
    "領领", "導导", "創创", "造造", "傳传", "遞递", "聯联", "繫系", "協协", "作作",
    "獨独", "立立", "眾众", "萬万", "億亿", "兩两", "對对", "錯错", "難难", "雙双",
    "隻只", "處处", "際际", "離离", "雜杂", "難难", "雲云", "電电", "響响", "頂顶",
    "項项", "順顺", "須须", "預预", "領领", "頭头", "類类", "顯显", "風风", "飛飞",
    "養养", "館馆", "餘余", "駕驾", "驗验", "體体", "鬧闹", "點点", "黨党", "齊齐",
    "齒齿", "龜龟", "齡龄", "歷历", "廠厂", "廣广", "張张", "強强", "當当", "錄录",
    "影影", "徹彻", "從从", "復复", "憶忆", "懷怀", "戲戏", "戶户", "戰战", "護护",
    "報报", "擔担", "擬拟", "擴扩", "擾扰", "攝摄", "攤摊", "支支", "敵敌", "數数",
    "斷断", "時时", "書书", "會会", "東东", "松松", "極极", "榮荣", "樂乐", "樹树",
    "權权", "歐欧", "氣气", "決决", "河河", "法法", "漢汉", "濟济", "為为", "營营",
    "爾尔", "物物", "獨独", "獵猎", "產产", "異异", "發发", "盡尽", "監监", "眾众",
    "禮礼", "穩稳", "窮穷", "競竞", "築筑", "結结", "繼继", "義义", "舉举", "藝艺",
    "蘇苏", "虛虚", "補补", "製製", "裏里", "製制", "裝装", "覺觉", "觀观", "言言",
    "計计", "設设", "試试", "詳详", "語语", "誤误", "誰谁", "論论", "識识", "讀读",
    "變变", "讓让", "資资", "贏赢", "轉转", "載载", "輕轻", "輛辆", "較较", "邊边",
    "達达", "違违", "遠远", "適适", "遲迟", "遷迁", "選选", "遺遗", "鄉乡", "醫医",
    "釋释", "針针", "鐵铁", "鏈链", "鎖锁", "鎮镇", "鏡镜", "長长", "門门", "開开",
    "問问", "間间", "閉闭", "閱阅", "關关", "防防", "陸陆", "陳陈", "隊队", "階阶",
    "隱隐", "際际", "離离", "雖虽", "雙双", "雜杂", "難难", "靈灵", "靜静", "韓韩",
    "音音", "韻韵", "頁页", "風风", "飛飞", "館馆", "驅驱", "驚惊", "黃黄", "黑黑",
    "默默", "黨党", "龍龙", "龜龟",
}

local T2S = {}
local S2T = {}

-- 迭代每個 UTF-8 字元
local UTF8_CHAR = "[%z\1-\127\194-\244][\128-\191]*"

for __, pair in ipairs(PAIRS) do
    local chars = {}
    for ch in pair:gmatch(UTF8_CHAR) do
        table.insert(chars, ch)
    end
    if #chars == 2 and chars[1] ~= chars[2] then
        local trad, simp = chars[1], chars[2]
        if not T2S[trad] then
            T2S[trad] = simp
        end
        if not S2T[simp] then
            S2T[simp] = trad
        end
    end
end

-- 補充幾個常用詞對轉換（避免單字歧義）
local function convert(text, map)
    if not StringUtil.assertValidString(text) then
        return ""
    end
    return (text:gsub(UTF8_CHAR, function(ch)
        return map[ch] or ch
    end))
end

function ZhUtil.toSimplified(text)
    return convert(text, T2S)
end

function ZhUtil.toTraditional(text)
    return convert(text, S2T)
end

-- 將查詢關鍵字擴展為去重陣列：保留原查詢，並視繁簡轉換結果加入對應字體
function ZhUtil.expandQuery(query)
    local trimmed = StringUtil.trim(query)
    if trimmed == "" then
        return {}
    end
    local results = { trimmed }
    local seen = { [trimmed] = true }

    local simp = ZhUtil.toSimplified(trimmed)
    if not seen[simp] then
        seen[simp] = true
        table.insert(results, simp)
    end

    local trad = ZhUtil.toTraditional(trimmed)
    if not seen[trad] then
        seen[trad] = true
        table.insert(results, trad)
    end

    return results
end

-- 計算單一 UTF-8 起始 byte 對應的位元組長度
local function utf8CharLen(byte)
    if byte < 0x80 then
        return 1
    elseif byte >= 0xC2 and byte <= 0xDF then
        return 2
    elseif byte >= 0xE0 and byte <= 0xEF then
        return 3
    elseif byte >= 0xF0 and byte <= 0xF4 then
        return 4
    end
    return 1
end

-- 嚴格依 UTF-8 字元邊界截斷，絕不切斷多位元組中文字
function ZhUtil.truncateUtf8(text, max_bytes)
    if not StringUtil.assertValidString(text) then
        return ""
    end
    if not max_bytes or max_bytes <= 0 then
        return ""
    end
    if #text <= max_bytes then
        return text
    end
    local len = #text
    local i = 1
    local last_end = 0
    while i <= len do
        local clen = utf8CharLen(text:byte(i))
        if i + clen - 1 > max_bytes or i + clen - 1 > len then
            break
        end
        last_end = i + clen - 1
        i = i + clen
    end
    return text:sub(1, last_end)
end

-- 清理並安全截斷適合 FAT32 / POSIX 檔案系統的中文檔名（不含副檔名）
function ZhUtil.cleanFileName(title, max_bytes)
    max_bytes = max_bytes or 120
    if not StringUtil.assertValidString(title) then
        return ""
    end
    local cleaned = title
    -- 移除控制字元
    cleaned = cleaned:gsub("[%z\1-\31\127]", " ")
    -- 移除書名號
    cleaned = cleaned:gsub("《", ""):gsub("》", "")
    cleaned = cleaned:gsub("〈", ""):gsub("〉", "")
    -- 將路徑非法字元替換為空白
    cleaned = cleaned:gsub('[/\\:*?"<>|]', " ")
    -- 將全形冒號與全形斜線等易混淆符號轉為空白
    cleaned = cleaned:gsub("：", " - ")
    cleaned = cleaned:gsub("／", " ")
    cleaned = cleaned:gsub("＼", " ")
    -- 折疊空白並去除頭尾空白與點號（FAT32 不允許檔名尾端為點或空白）
    cleaned = StringUtil.collapseWhitespace(cleaned)
    cleaned = StringUtil.trim(cleaned)
    cleaned = cleaned:gsub("[%.%s]+$", "")
    -- 依 UTF-8 邊界截斷
    cleaned = ZhUtil.truncateUtf8(cleaned, max_bytes)
    cleaned = cleaned:gsub("[%.%s]+$", "")
    return cleaned
end

return ZhUtil
