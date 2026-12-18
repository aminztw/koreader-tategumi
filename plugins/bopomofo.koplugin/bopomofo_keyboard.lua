local BopomofoComposition = require("ui/data/keyboardlayouts/bopomofo_composition")
local History = require("ui/data/keyboardlayouts/bopomofo_history")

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
local row1_digits = { "1", "2", "3", "4", "5", "6", "7", "8", "9", "0", "-" }
local comma_key = {
    "，",
    north = "！",
    alt_label = "！",
    northwest = "、",
    northeast = "：",
    west = "；",
    east = "「",
    south = ",",
    southwest = "」",
    southeast = "…",
}
local period_key = {
    "。",
    north = "？",
    alt_label = "？",
    northwest = "（",
    northeast = "）",
    west = "《",
    east = "》",
    south = ".",
    southwest = "『",
    southeast = "』",
}
local keys = {}
local phonetic_keys = {}
for i, row in ipairs(rows) do
    keys[i] = {}
    for j, zhuyin in ipairs(row) do
        local letter = latin[i]:sub(j, j)
        local symbol = symbols[i][j]
        local zhuyin_key = i == 1 and { zhuyin, north = row1_digits[j], alt_label = row1_digits[j] } or zhuyin
        keys[i][j] = { zhuyin_key, zhuyin_key, symbol, symbol, letter:upper(), letter, symbol, symbol }
        phonetic_keys[zhuyin] = true
    end
end

keys[2][11] = { comma_key, comma_key, width = 1 } -- unscaled_size_check: ignore
keys[3][11] = { period_key, period_key, width = 1 } -- unscaled_size_check: ignore
keys[4][11] = { label = "", width = 1 } -- unscaled_size_check: ignore

keys[5] = {
    { "符", "符", "返回", "返回", "符", "符", "返回", "返回" },
    { "ABC", "ABC", "，", "，", "注音", "注音", "，", "，" },
    { label = "🌐" },
    { label = "繁", configure = function(key)
        key.keyboard.composition:bindScriptKey(key)
    end },
    { label = "_", " ", " ", " ", " ", " ", " ", " ", " ", width = 3.6, -- unscaled_size_check: ignore
        configure = function(key) key.keyboard.composition:bindSpaceKey(key) end },
    { label = "⮠", "\n", "\n", "\n", "\n", "\n", "\n", "\n", "\n", width = 2 }, -- unscaled_size_check: ignore
    { label = "↓⌨", width = 1.4, configure = function(key) -- unscaled_size_check: ignore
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
    other_keys[i].width = 11 / 10 -- unscaled_size_check: ignore
end
other_keys[4][11] = { nil, nil, "_", "_", "=", "=", "_", "_" }
other_keys[5] = {
    keys[5][1], keys[5][2], keys[5][3],
    { label = "_", " ", " ", " ", " ", " ", " ", " ", " ", width = 2.6 }, -- unscaled_size_check: ignore
    { "，", "，", "。", "。", "", "", "。", "。", width = 0.9 }, -- unscaled_size_check: ignore
    { label = "", width = 1.1 }, -- unscaled_size_check: ignore
    keys[5][6], keys[5][7],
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
    genMenuItems = History.genMenuItems,
    newComposition = function(keyboard)
        return BopomofoComposition:new(keyboard, phonetic_keys)
    end,
}
