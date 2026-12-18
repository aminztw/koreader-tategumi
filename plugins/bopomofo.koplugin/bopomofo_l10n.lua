local _ = require("gettext")

local translations = {
    zh_TW = {
        ["Bopomofo (Zhuyin) keyboard"] = "注音鍵盤",
        ["Traditional Chinese Bopomofo (Zhuyin) virtual keyboard with offline phrase dictionary, Traditional/Simplified switching, and choice history."] =
            "繁體中文注音虛擬鍵盤，內建離線詞庫、繁簡切換與選字記憶。",
        ["First tone"] = "一聲",
        ["Return to Zhuyin"] = "返回注音",
        ["Remember Zhuyin choices"] = "記住注音選字",
        ["Clear Zhuyin choice history"] = "清除注音選字紀錄",
        ["Clear remembered Zhuyin choices for both Traditional and Simplified Chinese?"] =
            "要清除繁體和簡體模式的注音選字紀錄嗎？",
    },
    zh_CN = {
        ["Bopomofo (Zhuyin) keyboard"] = "注音键盘",
        ["Traditional Chinese Bopomofo (Zhuyin) virtual keyboard with offline phrase dictionary, Traditional/Simplified switching, and choice history."] =
            "繁体中文注音虚拟键盘，内置离线词库、繁简切换与选字记忆。",
        ["First tone"] = "一声",
        ["Return to Zhuyin"] = "返回注音",
        ["Remember Zhuyin choices"] = "记住注音选字",
        ["Clear Zhuyin choice history"] = "清除注音选字记录",
        ["Clear remembered Zhuyin choices for both Traditional and Simplified Chinese?"] =
            "要清除繁体和简体模式的注音选字记录吗？",
    },
}

local function getLocaleKey()
    local lang = G_reader_settings and G_reader_settings:readSetting("language")
    if not lang then return nil end
    if lang:find("^zh_TW") or lang:find("^zh_HK") or lang:find("^zh_Hant") then
        return "zh_TW"
    elseif lang:find("^zh_CN") or lang:find("^zh_SG") or lang:find("^zh_Hans") then
        return "zh_CN"
    end
end

return function(msgid)
    local locale = getLocaleKey()
    local translated = locale and translations[locale] and translations[locale][msgid]
    return translated or _(msgid)
end
