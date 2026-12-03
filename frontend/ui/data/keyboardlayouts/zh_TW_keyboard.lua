local ZhuyinComposition = require("ui/data/keyboardlayouts/zhuyin_composition")

local rows = {
    { "ㄅ", "ㄉ", "ˇ", "ˋ", "ㄓ", "ˊ", "˙", "ㄚ", "ㄞ", "ㄢ", "ㄦ" },
    { "ㄆ", "ㄊ", "ㄍ", "ㄐ", "ㄔ", "ㄗ", "ㄧ", "ㄛ", "ㄟ", "ㄣ" },
    { "ㄇ", "ㄋ", "ㄎ", "ㄑ", "ㄕ", "ㄘ", "ㄨ", "ㄜ", "ㄠ", "ㄤ" },
    { "ㄈ", "ㄌ", "ㄏ", "ㄒ", "ㄖ", "ㄙ", "ㄩ", "ㄝ", "ㄡ", "ㄥ", "ˉ" },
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
-- Add a first-tone key after the standard Dachen bottom row.
for i, row in ipairs(rows) do
    keys[i] = { width = #rows[1] / #row }
    for j, zhuyin in ipairs(row) do
        local letter = latin[i]:sub(j, j)
        local symbol = symbols[i][j]
        keys[i][j] = { zhuyin, zhuyin, symbol, symbol, letter:upper(), letter, symbol, symbol }
        phonetic_keys[zhuyin] = true
    end
end

keys[5] = {
    { "符", "符", "返回", "返回", "符", "符", "返回", "返回" },
    { "ABC", "ABC", "，", "，", "注音", "注音", "，", "，" },
    { label = "🌐" },
    { label = "繁", configure = function(key)
        key.keyboard.composition:bindScriptKey(key)
    end },
    { label = "_", " ", " ", " ", " ", " ", " ", " ", " ", width = 2.6 },
    { label = "←", width = 0.7 },
    { label = "→", width = 0.7 },
    { "，", "，", "。", "。", "", "", "。", "。", width = 0.9 },
    { label = "", width = 1.1 },
    { label = "⮠", "\n", "\n", "\n", "\n", "\n", "\n", "\n", "\n" },
}
return {
    min_layer = 1,
    max_layer = 8,
    shiftmode_keys = { [""] = true },
    symbolmode_keys = { ["符"] = true, ["返回"] = true },
    umlautmode_keys = { ["ABC"] = true, ["注音"] = true },
    utf8mode_keys = { ["🌐"] = true },
    keys = keys,
    newComposition = function(keyboard)
        return ZhuyinComposition:new(keyboard, phonetic_keys)
    end,
}
