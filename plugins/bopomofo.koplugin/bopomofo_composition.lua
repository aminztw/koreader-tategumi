local Font = require("ui/font")
local TextWidget = require("ui/widget/textwidget")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local Size = require("ui/size")
local UIManager = require("ui/uimanager")
local util = require("util")
local History = require("ui/data/keyboardlayouts/bopomofo_history")
local L = require("ui/data/keyboardlayouts/bopomofo_l10n")

local MAX_CANDIDATES = 8
local INITIALS = {}
for _, s in ipairs{
    "ㄅ", "ㄆ", "ㄇ", "ㄈ", "ㄉ", "ㄊ", "ㄋ", "ㄌ", "ㄍ", "ㄎ", "ㄏ",
    "ㄐ", "ㄑ", "ㄒ", "ㄓ", "ㄔ", "ㄕ", "ㄖ", "ㄗ", "ㄘ", "ㄙ",
} do
    INITIALS[s] = true
end
local STANDALONE_INITIALS = {
    ["ㄓ"] = true, ["ㄔ"] = true, ["ㄕ"] = true, ["ㄖ"] = true,
    ["ㄗ"] = true, ["ㄘ"] = true, ["ㄙ"] = true,
}
local MEDIALS = { ["ㄧ"] = true, ["ㄨ"] = true, ["ㄩ"] = true }
local FINALS = {}
for _, s in ipairs{
    "ㄚ", "ㄛ", "ㄜ", "ㄝ", "ㄞ", "ㄟ", "ㄠ", "ㄡ", "ㄢ", "ㄣ", "ㄤ", "ㄥ", "ㄦ",
} do
    FINALS[s] = true
end
local TONES = { ["ˉ"] = true, ["ˊ"] = true, ["ˇ"] = true, ["ˋ"] = true, ["˙"] = true }
local MAX_SYMBOLS = 24
local SIMPLIFIED_SETTING = "keyboard_bopomofo_simplified"
local BopomofoComposition = {}

local function newSyllable()
    return { init = nil, med = nil, fin = nil, tone = nil }
end

local function sylHasBody(syl)
    return syl.init ~= nil or syl.med ~= nil or syl.fin ~= nil
end

local function appendSyllableParts(syl, out)
    if syl.init then out[#out + 1] = syl.init end
    if syl.med then out[#out + 1] = syl.med end
    if syl.fin then out[#out + 1] = syl.fin end
    if syl.tone then out[#out + 1] = syl.tone end
end

local function syllablesToCode(syllables, count)
    local out = {}
    local limit = count or #syllables
    for i = 1, limit do
        appendSyllableParts(syllables[i], out)
    end
    return table.concat(out)
end

local function isSingleChar(str)
    local len = #str
    if len <= 1 then return true end
    local b = str:byte(1)
    local char_len = b >= 240 and 4 or (b >= 224 and 3 or (b >= 192 and 2 or 1))
    return len <= char_len
end

local function isIncompleteInitialOnly(syllables)
    if #syllables ~= 1 then return false end
    local syl = syllables[1]
    return syl.init ~= nil and not STANDALONE_INITIALS[syl.init]
        and syl.med == nil and syl.fin == nil and syl.tone == nil
end

local function getLabelWidget(key)
    if key.label_widget then return key.label_widget end
    local center = key[1] and key[1][1]
    if not center then return nil end
    local content = center[1]
    if key.alt_label and content and content[1] then
        return content[1][1]
    end
    return content
end

function BopomofoComposition:new(keyboard, phonetic_keys)
    local composition = setmetatable({
        keyboard = keyboard,
        phonetic_keys = phonetic_keys,
        syllables = {},
        parts = {},
        candidates = {},
        offset = 0,
        simplified = G_reader_settings:isTrue(SIMPLIFIED_SETTING),
    }, { __index = self })
    composition:bindInputBox()
    return composition
end

function BopomofoComposition:syncParts()
    local parts = {}
    for _, syl in ipairs(self.syllables) do
        appendSyllableParts(syl, parts)
    end
    self.parts = parts
end

function BopomofoComposition:bindInputBox()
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
                if not self.committing then
                    self:reset()
                end
            end))
        end
    end
    table.insert(self.wrappers, util.wrapMethod(inputbox, "delChar", function(box)
        if #self.syllables == 0 then
            return box.delChar:raw_method_call()
        end
        local cur = self.syllables[#self.syllables]
        if cur.tone then
            cur.tone = nil
        elseif cur.fin then
            cur.fin = nil
        elseif cur.med then
            cur.med = nil
        elseif cur.init then
            cur.init = nil
        end
        if not sylHasBody(cur) then
            table.remove(self.syllables, #self.syllables)
        end
        self:syncParts()
        self:updateCandidates(0)
    end))
    for _, method in ipairs{ "delWord", "delToStartOfLine" } do
        table.insert(self.wrappers, util.wrapMethod(inputbox, method, function(box, ...)
            if #self.syllables > 0 then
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

function BopomofoComposition:detach()
    self:reset(true)
    for _, wrapper in ipairs(self.wrappers) do
        wrapper:revert()
    end
    self.wrappers = {}
end

function BopomofoComposition:reset(skip_repaint)
    if #self.syllables == 0 and #self.parts == 0 and not self.expanded then return end
    self.syllables = {}
    self.parts = {}
    self.candidate_consume = nil
    self.active_code = nil
    if self.expanded then self.keyboard.selected = { x = 1, y = 2 } end
    self.expanded = nil
    self.page_offsets = {}
    self:updateCandidates(0, skip_repaint)
end

function BopomofoComposition:canMarkFirstTone()
    local cur = self.syllables[#self.syllables]
    return cur ~= nil and sylHasBody(cur) and cur.tone == nil and #self.parts < MAX_SYMBOLS
end

function BopomofoComposition:bindSpaceKey(key)
    self.space_key = key
    self:refreshSpaceKey(false)
end

function BopomofoComposition:refreshSpaceKey(repaint)
    local key = self.space_key
    if not key then return end
    local label_widget = getLabelWidget(key)
    if not label_widget then return end
    local label = "_"
    if #self.syllables > 0 then
        label = self:canMarkFirstTone() and L("First tone") or ""
    end
    if label ~= label_widget.text then
        label_widget:setText(label)
        if repaint and key.dimen.x then UIManager:setDirty(self.keyboard, "ui", key.dimen) end
    end
end

function BopomofoComposition:updateCandidates(offset, skip_repaint)
    self.simplified = G_reader_settings:isTrue(SIMPLIFIED_SETTING)
    self.offset = offset
    self.candidates = {}
    if self.keyboard.dimen then
        if self.replacePanel and self.panel_expanded == self.expanded then
            self.replacePanel(not skip_repaint)
        else
            self.keyboard:addKeys()
            if not skip_repaint and self.keyboard:isVisible() then self.keyboard:_refresh(false) end
        end
    end
end

function BopomofoComposition:choose(index, remember)
    local candidate = self.candidates[index]
    if not candidate then return false end
    local consume = self.candidate_consume or #self.syllables
    local history_code = self.active_code or syllablesToCode(self.syllables)
    if remember and history_code ~= "" then
        History.remember(history_code, self.simplified, candidate)
    end
    if consume < #self.syllables then
        local remaining = {}
        for i = consume + 1, #self.syllables do
            remaining[#remaining + 1] = self.syllables[i]
        end
        self.syllables = remaining
        self:syncParts()
        if self.expanded then self.keyboard.selected = { x = 1, y = 2 } end
        self.expanded = nil
        self.page_offsets = {}
        self.committing = true
        local ok, err = pcall(function()
            self.keyboard.inputbox:addChars(candidate)
        end)
        self.committing = nil
        if not ok then error(err) end
        self:updateCandidates(0)
    else
        self:reset()
        self.keyboard.inputbox:addChars(candidate)
    end
    return true
end

function BopomofoComposition:feedSymbol(sym)
    local cur = self.syllables[#self.syllables]

    if TONES[sym] then
        if not cur or not sylHasBody(cur) then
            return true
        end
        if cur.tone == sym then
            return true
        end
        if cur.tone ~= nil then
            cur.tone = sym
            self:syncParts()
            self:updateCandidates(0)
            return true
        end
        if #self.parts < MAX_SYMBOLS then
            cur.tone = sym
            self:syncParts()
            self:updateCandidates(0)
        end
        return true
    end

    local start_new = (not cur) or (cur.tone ~= nil)
    if not start_new then
        if INITIALS[sym] then
            if cur.med ~= nil or cur.fin ~= nil or (cur.init ~= nil and STANDALONE_INITIALS[cur.init]) then
                start_new = true
            end
        elseif MEDIALS[sym] then
            if cur.fin ~= nil or cur.med == sym then
                start_new = true
            end
        elseif FINALS[sym] then
            if (sym == "ㄦ" and sylHasBody(cur)) or cur.fin == sym then
                start_new = true
            end
        end
    end

    if start_new then
        if #self.parts >= MAX_SYMBOLS then
            return true
        end
        cur = newSyllable()
        self.syllables[#self.syllables + 1] = cur
    else
        local replacing = (INITIALS[sym] and cur.init ~= nil)
            or (MEDIALS[sym] and cur.med ~= nil)
            or (FINALS[sym] and cur.fin ~= nil)
        if not replacing and #self.parts >= MAX_SYMBOLS then
            return true
        end
    end

    if INITIALS[sym] then
        cur.init = sym
    elseif MEDIALS[sym] then
        cur.med = sym
    elseif FINALS[sym] then
        cur.fin = sym
    end

    self:syncParts()
    self:updateCandidates(0)
    return true
end

function BopomofoComposition:addChar(key)
    if self.keyboard.keyboard_layer > 2 then return false end
    if key == " " and #self.syllables > 0 then
        if self:canMarkFirstTone() then
            local Dictionary = require("ui/data/keyboardlayouts/bopomofo_dictionary")
            local first_tone_code = syllablesToCode(self.syllables) .. "ˉ"
            local has_first_tone = Dictionary.hasExact and Dictionary.hasExact(first_tone_code)
                or (not Dictionary.hasExact and #Dictionary.lookup(first_tone_code, 1, 0, self.simplified, true) > 0)
            if has_first_tone then
                self.syllables[#self.syllables].tone = "ˉ"
                self:syncParts()
                self:updateCandidates(0)
                return true
            end
        end
        if #self.candidates > 0 then
            self:choose(1, true)
        end
        return true
    end
    if self.phonetic_keys[key] then
        return self:feedSymbol(key)
    end
    if #self.syllables > 0 then
        if key == "\n" then
            self:choose(1, true)
            return true
        end
        local chosen = self:choose(1, false)
        if not chosen then
            return true
        end
        while #self.syllables > 0 and self:choose(1, false) do end
        return #self.syllables > 0
    end
    return false
end

function BopomofoComposition:hideKeyboard()
    self.preserve_on_hide = true
    if self.keyboard:isVisible() and not self.keyboard.lock_visibility then
        self.keyboard:onClose()
    end
    self.preserve_on_hide = nil
end

function BopomofoComposition:onKeyboardHidden()
    if self.preserve_on_hide then
        self.expanded = nil
        self.page_offsets = {}
    else
        self:reset(true)
    end
end

function BopomofoComposition:setExpanded(expanded)
    self.expanded = expanded or nil
    self.keyboard.selected = { x = 1, y = self.expanded and 1 or 2 }
    self.page_offsets = {}
    self:updateCandidates(0, true)
    self.keyboard:_refresh(false)
end

function BopomofoComposition:bindScriptKey(key)
    local label_widget = getLabelWidget(key)
    key.skiptap = true
    if label_widget then
        label_widget:setText(self.simplified and "简" or "繁")
    end
    key.callback = function()
        G_reader_settings:saveSetting(SIMPLIFIED_SETTING, not self.simplified)
        self:updateCandidates(0)
        if label_widget then
            label_widget:setText(self.simplified and "简" or "繁")
        end
        if self.keyboard:isVisible() and key.dimen.x then
            UIManager:setDirty(self.keyboard, "ui", key.dimen)
        end
    end
end

function BopomofoComposition:attachPanel(VirtualKey, container, layout, width, height, gap)
    self.space_key = nil
    self.panel_expanded = self.expanded
    self.replacePanel = nil
    if self.expanded then
        self:addPanel(VirtualKey, container, layout, width, height, gap)
        return
    end

    local panel = VerticalGroup:new{ allow_mirroring = false }
    container[#container + 1] = panel
    local function populate()
        local rows = {}
        self:addPanel(VirtualKey, panel, rows, width, height, gap)
        layout[1] = rows[1]
    end
    populate()
    self.replacePanel = function(repaint)
        panel:clear()
        populate()
        self:refreshSpaceKey(repaint and self.keyboard:isVisible())
        local keyboard = self.keyboard
        if repaint and keyboard:isVisible() and keyboard.dimen.x then
            UIManager:setDirty(keyboard, "ui", Geom:new{
                x = keyboard.dimen.x, y = keyboard.dimen.y,
                w = keyboard.dimen.w, h = height + keyboard.padding + 2 * gap,
            })
        end
    end
end

function BopomofoComposition:addPanel(VirtualKey, group, layout, width, height, gap)
    if self.keyboard.keyboard_layer > 2 then
        layout[#layout + 1] = {}
        group[#group + 1] = VerticalSpan:new{ width = height + gap }
        return
    end

    local row_limit = self.expanded and math.max(1, math.min(self.keyboard.key_rows - 1,
        math.floor((self.keyboard.height - height - gap) / (height + gap)))) or 1
    local control_width = math.floor(width / 11)
    local code = syllablesToCode(self.syllables)
    self.candidate_consume = #self.syllables
    self.active_code = code
    local preview_width = code ~= "" and not self.expanded and 2 * control_width or 0
    local usable_width = width - (self.expanded and 0 or control_width + gap)
    if preview_width > 0 then usable_width = usable_width - preview_width - gap end
    local columns = math.min(MAX_CANDIDATES, math.floor((usable_width + gap) / (control_width + gap)))
    local entries = {}
    if code ~= "" then
        local Dictionary = require("ui/data/keyboardlayouts/bopomofo_dictionary")
        local limit = row_limit * columns + 1
        local exact_only = isIncompleteInitialOnly(self.syllables)
        entries = Dictionary.lookup(code, limit, self.offset, self.simplified, exact_only)
        if #entries == 0 and #self.syllables > 1 then
            for len = #self.syllables - 1, 1, -1 do
                local prefix_code = syllablesToCode(self.syllables, len)
                local prefix_entries = Dictionary.lookup(prefix_code, limit, self.offset, self.simplified, true)
                if #prefix_entries > 0 then
                    entries = prefix_entries
                    self.candidate_consume = len
                    self.active_code = prefix_code
                    break
                end
            end
        end
    end

    local padding = HorizontalSpan:new{ width = gap }
    local spacing = VerticalSpan:new{ width = gap }
    local row_height = VerticalSpan:new{ width = height }
    local row, keys
    local function startRow()
        -- The parent caches row offsets. Reserve the same height before the
        -- first lookup and after clearing composition, even with no keys.
        row = HorizontalGroup:new{ allow_mirroring = false, row_height }
        keys = {}
        if #group > 0 then group[#group + 1] = spacing end
        group[#group + 1] = row
        layout[#layout + 1] = keys
    end
    local function addKey(label, key_width, callback)
        local key = VirtualKey:new{
            label = label, keyboard = self.keyboard,
            width = key_width, height = height,
        }
        local label_widget = getLabelWidget(key)
        if label_widget then
            label_widget.lang = self.simplified and "zh-cn" or "zh-tw"
            label_widget.para_direction_rtl = false
        end
        key.callback = callback
        key.swipe_callback = nil
        key.skiptap = true
        if #row > 1 then row[#row + 1] = padding end
        row[#row + 1] = key
        keys[#keys + 1] = key
        return key
    end

    self.candidates = {}
    local index = 1
    local face = nil
    for _ = 1, row_limit do
        startRow()
        local available = usable_width
        local row_start = index
        local candidate_widths = {}
        if preview_width > 0 then
            local preview = addKey(code, preview_width)
            local preview_label = getLabelWidget(preview)
            if preview_label then
                preview_label.truncate_left = true
            end
        end
        while entries[index] and index - row_start < columns do
            local label = entries[index]
            local key_width
            if isSingleChar(label) then
                key_width = control_width
            else
                if not face then
                    face = Font:getFace("infont", G_reader_settings:readSetting("keyboard_key_font_size", 22))
                end
                local measure = TextWidget:new{ text = label, face = face }
                key_width = math.min(usable_width, math.max(control_width,
                    measure:getWidth() + 2 * Size.padding.small))
                measure:free()
            end
            if available < key_width then break end
            candidate_widths[#candidate_widths + 1] = key_width
            available = available - key_width - gap
            index = index + 1
        end
        local count = #candidate_widths
        if count > 0 then
            if self.offset == 0 and row_start == 1 and count > 1 then
                local remembered = History.get(self.active_code or code, self.simplified)
                -- Move only a candidate that already fits in this row.
                for position = 2, count do
                    if entries[position] == remembered then
                        local remembered_width = candidate_widths[position]
                        for i = position, 2, -1 do
                            entries[i] = entries[i - 1]
                            candidate_widths[i] = candidate_widths[i - 1]
                        end
                        entries[1] = remembered
                        candidate_widths[1] = remembered_width
                        break
                    end
                end
            end
            -- Packing accounts for one trailing gap that the final key does not need.
            local remaining_width = available + gap
            local extra_width = math.floor(remaining_width / count)
            local extra_pixels = remaining_width % count
            for i, key_width in ipairs(candidate_widths) do
                local candidate_index = row_start + i - 1
                local label = entries[candidate_index]
                addKey(label, key_width + extra_width + (i <= extra_pixels and 1 or 0),
                    function() self:choose(candidate_index, true) end)
                self.candidates[candidate_index] = label
            end
        end
        if not self.expanded then
            if count == 0 then
                row[#row + 1] = HorizontalSpan:new{
                    width = usable_width + (preview_width > 0 and gap or 0),
                }
            end
            if entries[index] then
                addKey("⌄", control_width, function() self:setExpanded(true) end)
            else
                row[#row + 1] = HorizontalSpan:new{ width = control_width + gap }
            end
        end
        if not entries[index] then break end
    end

    if self.expanded then
        local empty_rows = self.keyboard.key_rows - #layout - 1
        if empty_rows > 0 then
            group[#group + 1] = VerticalSpan:new{ width = empty_rows * (height + gap) }
        end
        startRow()
        addKey(L("Return to Zhuyin"), math.floor(width / 3), function() self:setExpanded(false) end)
        if code ~= "" then addKey(code, 2 * control_width) end
        addKey(self.offset > 0 and "‹" or "", control_width, function()
            local previous = table.remove(self.page_offsets)
            if previous then self:updateCandidates(previous) end
        end)
        addKey(entries[index] and "›" or "", control_width, function()
            if entries[index] then
                table.insert(self.page_offsets, self.offset)
                self:updateCandidates(self.offset + index - 1)
                self.keyboard:_refresh(false)
            end
        end)
        row[#row + 1] = HorizontalSpan:new{
            width = width - math.floor(width / 3) - (code ~= "" and 6 or 4) * control_width
                - (code ~= "" and 5 or 4) * gap,
        }
        addKey("↓⌨", 2 * control_width, function() self:hideKeyboard() end)
    else
        group[#group + 1] = spacing
    end
end

return BopomofoComposition
