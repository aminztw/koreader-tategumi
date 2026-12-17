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
local History = require("ui/data/keyboardlayouts/zhuyin_history")
local L = require("ui/data/keyboardlayouts/zhuyin_l10n")

local MAX_CANDIDATES = 8
local TONES = { ["ˉ"] = true, ["ˊ"] = true, ["ˇ"] = true, ["ˋ"] = true, ["˙"] = true }
local MAX_SYMBOLS = 24
local SIMPLIFIED_SETTING = "keyboard_zhuyin_simplified"
local ZhuyinComposition = {}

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
    if #self.parts == 0 and not self.expanded then return end
    self.parts = {}
    if self.expanded then self.keyboard.selected = { x = 1, y = 2 } end
    self.expanded = nil
    self.page_offsets = {}
    self:updateCandidates(0, skip_repaint)
end

function ZhuyinComposition:canMarkFirstTone()
    local last = self.parts[#self.parts]
    return last and not TONES[last] and #self.parts < MAX_SYMBOLS
end

function ZhuyinComposition:bindSpaceKey(key)
    self.space_key = key
    self:refreshSpaceKey(false)
end

function ZhuyinComposition:refreshSpaceKey(repaint)
    local key = self.space_key
    if not key then return end
    local label_widget = getLabelWidget(key)
    if not label_widget then return end
    local label = "_"
    if #self.parts > 0 then label = self:canMarkFirstTone() and L("First tone") or "" end
    if label ~= label_widget.text then
        label_widget:setText(label)
        if repaint and key.dimen.x then UIManager:setDirty(self.keyboard, "ui", key.dimen) end
    end
end

function ZhuyinComposition:updateCandidates(offset, skip_repaint)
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

function ZhuyinComposition:choose(index, remember)
    local candidate = self.candidates[index]
    if not candidate then return false end
    if remember then
        History.remember(table.concat(self.parts), self.simplified, candidate)
    end
    self:reset()
    self.keyboard.inputbox:addChars(candidate)
    return true
end

function ZhuyinComposition:addChar(key)
    if self.keyboard.keyboard_layer > 2 then return false end
    if key == " " and #self.parts > 0 then
        if self:canMarkFirstTone() then
            table.insert(self.parts, "ˉ")
            self:updateCandidates(0)
        end
        return true
    end
    if self.phonetic_keys[key] then
        if #self.parts < MAX_SYMBOLS and (not TONES[key] or self:canMarkFirstTone()) then
            table.insert(self.parts, key)
            self:updateCandidates(0)
        end
        return true
    end
    if #self.parts > 0 then
        local chosen = self:choose(1, key == "\n")
        return key == "\n" or not chosen
    end
    return false
end

function ZhuyinComposition:hideKeyboard()
    self.preserve_on_hide = true
    if self.keyboard:isVisible() and not self.keyboard.lock_visibility then
        self.keyboard:onClose()
    end
    self.preserve_on_hide = nil
end

function ZhuyinComposition:onKeyboardHidden()
    if self.preserve_on_hide then
        self.expanded = nil
        self.page_offsets = {}
    else
        self:reset(true)
    end
end

function ZhuyinComposition:setExpanded(expanded)
    self.expanded = expanded or nil
    self.keyboard.selected = { x = 1, y = self.expanded and 1 or 2 }
    self.page_offsets = {}
    self:updateCandidates(0, true)
    self.keyboard:_refresh(false)
end

function ZhuyinComposition:bindScriptKey(key)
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

function ZhuyinComposition:attachPanel(VirtualKey, container, layout, width, height, gap)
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

function ZhuyinComposition:addPanel(VirtualKey, group, layout, width, height, gap)
    if self.keyboard.keyboard_layer > 2 then
        layout[#layout + 1] = {}
        group[#group + 1] = VerticalSpan:new{ width = height + gap }
        return
    end

    local row_limit = self.expanded and math.max(1, math.min(self.keyboard.key_rows - 1,
        math.floor((self.keyboard.height - height - gap) / (height + gap)))) or 1
    local control_width = math.floor(width / 11)
    local code = table.concat(self.parts)
    local preview_width = code ~= "" and not self.expanded and 2 * control_width or 0
    local usable_width = width - (self.expanded and 0 or control_width + gap)
    if preview_width > 0 then usable_width = usable_width - preview_width - gap end
    local columns = math.min(MAX_CANDIDATES, math.floor((usable_width + gap) / (control_width + gap)))
    local entries = {}
    if code ~= "" then
        local Dictionary = require("ui/data/keyboardlayouts/zhuyin_dictionary")
        entries = Dictionary.lookup(code, row_limit * columns + 1,
            self.offset, self.simplified)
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
    local face = Font:getFace("infont", G_reader_settings:readSetting("keyboard_key_font_size", 22))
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
            local measure = TextWidget:new{ text = label, face = face }
            local key_width = math.min(usable_width, math.max(control_width,
                measure:getWidth() + 2 * Size.padding.small))
            measure:free()
            if available < key_width then break end
            candidate_widths[#candidate_widths + 1] = key_width
            available = available - key_width - gap
            index = index + 1
        end
        local count = #candidate_widths
        if count > 0 then
            if self.offset == 0 and row_start == 1 and count > 1 then
                local remembered = History.get(code, self.simplified)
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

return ZhuyinComposition
