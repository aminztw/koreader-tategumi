local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local Size = require("ui/size")
local UIManager = require("ui/uimanager")
local util = require("util")

local PAGE_SIZE = 4
local MAX_SYMBOLS = 24
local SIMPLIFIED_SETTING = "keyboard_zhuyin_simplified"
local ZhuyinComposition = {}

function ZhuyinComposition:new(keyboard, phonetic_keys)
    local composition = setmetatable({
        keyboard = keyboard,
        phonetic_keys = phonetic_keys,
        parts = {},
        candidates = {},
        offset = 0,
        simplified = G_reader_settings:isTrue(SIMPLIFIED_SETTING),
    }, { __index = self })
    composition:bindInputBox()
    return composition
end

function ZhuyinComposition:bindInputBox()
    local inputbox = self.keyboard.inputbox
    self.wrappers = {}
    for _, method in ipairs{
        "addChars", "delNextChar", "delSelection",
        "delAll", "undoLastDeletion", "setText",
        "leftChar", "rightChar", "upLine", "downLine", "goToStartOfLine",
        "goToEndOfLine", "goToHome", "goToEnd", "moveCursorToCharPos",
        "scrollUp", "scrollDown", "scrollToTop", "scrollToBottom",
        "unfocus", "onTapTextBox", "holdTextBox", "onSwipeTextBox",
    } do
        if inputbox[method] then
            table.insert(self.wrappers, util.wrapMethod(inputbox, method, nil, function()
                self:reset()
            end))
        end
    end
    table.insert(self.wrappers, util.wrapMethod(inputbox, "delChar", function(box)
        if #self.parts == 0 then
            return box.delChar:raw_method_call()
        end
        table.remove(self.parts)
        self:updateCandidates(0)
    end))
    for _, method in ipairs{ "delWord", "delToStartOfLine" } do
        table.insert(self.wrappers, util.wrapMethod(inputbox, method, function(box, ...)
            if #self.parts > 0 then
                self:reset()
                return
            end
            return box[method]:raw_method_call(...)
        end))
    end
    table.insert(self.wrappers, util.wrapMethod(inputbox, "onCloseWidget", nil, function()
        self:detach()
    end))
end

function ZhuyinComposition:detach()
    self:reset(true)
    for _, wrapper in ipairs(self.wrappers) do
        wrapper:revert()
    end
    self.wrappers = {}
end

function ZhuyinComposition:reset(skip_repaint)
    if #self.parts == 0 then return end
    self.parts = {}
    self.candidates = {}
    self.offset = 0
    self:refreshPanel(skip_repaint)
end

function ZhuyinComposition:updateCandidates(offset)
    self.simplified = G_reader_settings:isTrue(SIMPLIFIED_SETTING)
    self.offset = offset
    local code = table.concat(self.parts)
    if code ~= "" then
        local Dictionary = require("ui/data/keyboardlayouts/zhuyin_dictionary")
        self.candidates = Dictionary.lookup(code, PAGE_SIZE + 1, offset, self.simplified)
    else
        self.candidates = {}
    end
    self:refreshPanel()
end

function ZhuyinComposition:choose(index)
    local candidate = self.candidates[index]
    if candidate then
        self:reset()
        self.keyboard.inputbox:addChars(candidate)
    end
end

function ZhuyinComposition:addChar(key)
    if self.keyboard.keyboard_layer > 2 then return false end
    if self.phonetic_keys[key] then
        if #self.parts < MAX_SYMBOLS then
            table.insert(self.parts, key)
            self:updateCandidates(0)
        end
        return true
    end
    if #self.parts > 0 then
        self:choose(1)
        return key == " " or key == "\n"
    end
    return false
end

function ZhuyinComposition:bindScriptKey(key)
    key.skiptap = true
    key.label_widget:setText(self.simplified and "简" or "繁")
    key.callback = function()
        G_reader_settings:saveSetting(SIMPLIFIED_SETTING, not self.simplified)
        self:updateCandidates(0)
        key.label_widget:setText(self.simplified and "简" or "繁")
        if self.keyboard:isVisible() then
            UIManager:setDirty(self.keyboard, "ui", key.dimen)
        end
    end
end

function ZhuyinComposition:makePanel(VirtualKey, width, height, key_padding)
    local group = HorizontalGroup:new{ allow_mirroring = false }
    local padding = HorizontalSpan:new{ width = key_padding }
    local row = {}
    local available = width - (PAGE_SIZE + 2) * key_padding
    local arrow_width = math.floor(available * 0.08)
    local preedit_width = math.floor(available * 0.25)
    local candidate_width = math.floor((available - 2 * arrow_width - preedit_width) / PAGE_SIZE)

    local function addKey(key_width, callback)
        local key = VirtualKey:new{
            label = "",
            keyboard = self.keyboard,
            width = key_width,
            height = height,
        }
        key.label_widget:setMaxWidth(key_width - 2 * Size.padding.small)
        key.label_widget.lang = "zh-tw"
        key.label_widget.para_direction_rtl = false
        key.callback = callback
        key.swipe_callback = nil
        key.skiptap = true
        if #row > 0 then table.insert(group, padding) end
        table.insert(group, key)
        table.insert(row, key)
        return key.label_widget
    end

    self.preedit_label = addKey(preedit_width)
    self.preedit_label.truncate_left = true
    self.previous_label = addKey(arrow_width, function()
        if self.offset > 0 then self:updateCandidates(self.offset - PAGE_SIZE) end
    end)
    self.candidate_labels = {}
    for i = 1, PAGE_SIZE do
        self.candidate_labels[i] = addKey(candidate_width, function() self:choose(i) end)
    end
    self.next_label = addKey(arrow_width, function()
        if self.candidates[PAGE_SIZE + 1] then self:updateCandidates(self.offset + PAGE_SIZE) end
    end)
    self.panel = row
    self:refreshPanel(true)
    return group, row
end

function ZhuyinComposition:refreshPanel(skip_repaint)
    if not self.panel then return end
    local code = table.concat(self.parts)
    self.preedit_label:setText(code)
    self.previous_label:setText(self.offset > 0 and "‹" or "")
    self.next_label:setText(self.candidates[PAGE_SIZE + 1] and "›" or "")
    local lang = self.simplified and "zh-cn" or "zh-tw"
    for i, label in ipairs(self.candidate_labels) do
        if label.lang ~= lang then
            label.lang = lang
            label:free()
        end
        label:setText(self.candidates[i] or "")
    end
    if not skip_repaint and self.keyboard:isVisible() then
        local first, last = self.panel[1].dimen, self.panel[#self.panel].dimen
        if first.x and last.x then
            UIManager:setDirty(self.keyboard, "ui", Geom:new{
                x = first.x, y = first.y,
                w = last.x + last.w - first.x, h = first.h,
            })
        end
    end
end

return ZhuyinComposition
