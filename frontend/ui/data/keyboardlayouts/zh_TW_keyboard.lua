local _ = require("gettext")
local ZhuyinComposition = require("ui/data/keyboardlayouts/zhuyin_composition")

local rows = {
    { "ㄅ", "ㄉ", "ˇ", "ˋ", "ㄓ", "ˊ", "˙", "ㄚ", "ㄞ", "ㄢ", "ㄦ" },
    { "ㄆ", "ㄊ", "ㄍ", "ㄐ", "ㄔ", "ㄗ", "ㄧ", "ㄛ", "ㄟ", "ㄣ" },
    { "ㄇ", "ㄋ", "ㄎ", "ㄑ", "ㄕ", "ㄘ", "ㄨ", "ㄜ", "ㄠ", "ㄤ" },
    { "ㄈ", "ㄌ", "ㄏ", "ㄒ", "ㄖ", "ㄙ", "ㄩ", "ㄝ", "ㄡ", "ㄥ" },
}
local latin = { "1234567890-", "qwertyuiop", "asdfghjkl;", "zxcvbnm,./=" }
local symbols = {
    { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-" },
    { "！", "？", "、", "「", "」", "『", "』", "（", "）", "…" },
    { "，", "。", "：", "；", "《", "》", "〈", "〉", "【", "】" },
    { "@", "#", "$", "%", "&", "*", "+", ":", "=", "/", "_" },
}
local keys = {}
local phonetic_keys = {}
for i, row in ipairs(rows) do
    keys[i] = {}
    for j, zhuyin in ipairs(row) do
        local letter = latin[i]:sub(j, j)
        local symbol = symbols[i][j]
        keys[i][j] = { zhuyin, zhuyin, symbol, symbol, letter:upper(), letter, symbol, symbol }
        phonetic_keys[zhuyin] = true
    end
end

keys[2][11] = { "，", "，", width = 1 }
keys[3][11] = { "。", "。", width = 1 }
keys[4][11] = { label = "", width = 1 }

keys[5] = {
    { "符", "符", "返回", "返回", "符", "符", "返回", "返回" },
    { "ABC", "ABC", "，", "，", "注音", "注音", "，", "，" },
    { label = "🌐" },
    { label = "繁", configure = function(key)
        key.keyboard.composition:bindScriptKey(key)
    end },
    { label = "_", " ", " ", " ", " ", " ", " ", " ", " ", width = 5,
        configure = function(key) key.keyboard.composition:bindSpaceKey(key) end },
    { label = "⮠", "\n", "\n", "\n", "\n", "\n", "\n", "\n", "\n" },
    { label = _("Hide keyboard"), icon = "resources/icons/mdlight/keyboard.hide.svg", configure = function(key)
        key.skiptap = true
        key.callback = function() key.keyboard.composition:hideKeyboard() end
    end },
}
local other_keys = {}
for i, row in ipairs(keys) do
    other_keys[i] = {}
    for j, key in ipairs(row) do other_keys[i][j] = key end
end
for i = 2, 3 do
    other_keys[i][11] = nil
    other_keys[i].width = 11 / 10
end
other_keys[4][11] = { nil, nil, "_", "_", "=", "=", "_", "_" }
other_keys[5] = {
    keys[5][1], keys[5][2], keys[5][3], keys[5][4],
    { label = "_", " ", " ", " ", " ", " ", " ", " ", " ", width = 2.6 },
    { label = "←", width = 0.7 }, { label = "→", width = 0.7 },
    { "，", "，", "。", "。", "", "", "。", "。", width = 0.9 },
    { label = "", width = 1.1 }, keys[5][6],
}

return {
    min_layer = 1,
    max_layer = 8,
    shiftmode_keys = { [""] = true },
    symbolmode_keys = { ["符"] = true, ["返回"] = true },
    umlautmode_keys = { ["ABC"] = true, ["注音"] = true },
    utf8mode_keys = { ["🌐"] = true },
    keys = keys,
    other_keys = other_keys,
    newComposition = function(keyboard)
        return ZhuyinComposition:new(keyboard, phonetic_keys)
    end,
}
