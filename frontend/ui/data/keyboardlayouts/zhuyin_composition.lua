local _ = require("gettext")
local Blitbuffer = require("ffi/blitbuffer")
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

local MAX_CANDIDATES = 8
local TONES = { ["ˉ"] = true, ["ˊ"] = true, ["ˇ"] = true, ["ˋ"] = true, ["˙"] = true }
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
    table.insert(self.wrappers, util.wrapMethod(inputbox, "paintTo", function(box, bb, x, y)
        box.paintTo:raw_method_call(bb, x, y)
        self:paintPreedit(box, bb)
    end))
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

function ZhuyinComposition:paintPreedit(box, bb)
    if not self.preedit or not self.keyboard:isVisible() then return end
    local widget = box.text_widget
    if not widget then return end
    if box.scroll then widget = widget.text_widget end
    local x, y = widget:_getXYForCharPos(box.charpos)
    if not x or not y or y < 0 or y + self.preedit:getSize().h > widget:getSize().h then return end
    local width = widget:getSize().w - x
    if width <= 0 then return end
    self.preedit:setMaxWidth(width)
    local size = self.preedit:getSize()
    x, y = widget.dimen.x + x, widget.dimen.y + y
    bb:paintRect(x, y, size.w, size.h, Blitbuffer.COLOR_WHITE)
    self.preedit:paintTo(bb, x, y)
    bb:paintRect(x, y + size.h - 1, size.w, 1, Blitbuffer.COLOR_BLACK)
end

function ZhuyinComposition:refreshPreedit(repaint)
    if self.preedit then
        self.preedit:free()
        self.preedit = nil
    end
    if #self.parts > 0 then
        self.preedit = TextWidget:new{
            text = table.concat(self.parts),
            face = self.keyboard.inputbox.face or Font:getFace("infont"),
            lang = "zh-tw",
            truncate_left = true,
        }
    end
    local box = self.keyboard.inputbox
    if repaint and self.keyboard:isVisible() and box.dimen then
        UIManager:setDirty(box.parent or "all", "ui", box.dimen)
    end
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
    local label = "_"
    if #self.parts > 0 then label = self:canMarkFirstTone() and _("First tone") or "" end
    if label ~= key.label_widget.text then
        key.label_widget:setText(label)
        if repaint and key.dimen.x then UIManager:setDirty(self.keyboard, "ui", key.dimen) end
    end
end

function ZhuyinComposition:updateCandidates(offset, skip_repaint)
    self.simplified = G_reader_settings:isTrue(SIMPLIFIED_SETTING)
    self.offset = offset
    self.candidates = {}
    self:refreshPreedit(not skip_repaint)
    if self.keyboard.dimen then
        if self.replacePanel and self.panel_expanded == self.expanded then
            self.replacePanel(not skip_repaint)
        else
            self.keyboard:addKeys()
            if not skip_repaint and self.keyboard:isVisible() then self.keyboard:_refresh(false) end
        end
    end
end

function ZhuyinComposition:choose(index)
    local candidate = self.candidates[index]
    if not candidate then return false end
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
        local chosen = self:choose(1)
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
        local box = self.keyboard.inputbox
        if box.dimen then UIManager:setDirty(box.parent or "all", "ui", box.dimen) end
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
    key.skiptap = true
    key.label_widget:setText(self.simplified and "简" or "繁")
    key.callback = function()
        G_reader_settings:saveSetting(SIMPLIFIED_SETTING, not self.simplified)
        self:updateCandidates(0)
        key.label_widget:setText(self.simplified and "简" or "繁")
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

    local row_limit = self.expanded and math.max(1, math.min(3,
        math.floor((self.keyboard.height - height - gap) / (height + gap)))) or 1
    local control_width = math.floor(width / 11)
    local usable_width = width - (self.expanded and 0 or control_width + gap)
    local columns = math.min(MAX_CANDIDATES, math.floor((usable_width + gap) / (control_width + gap)))
    local entries = {}
    if #self.parts > 0 then
        local Dictionary = require("ui/data/keyboardlayouts/zhuyin_dictionary")
        entries = Dictionary.lookup(table.concat(self.parts), row_limit * columns + 1,
            self.offset, self.simplified)
    end

    local padding = HorizontalSpan:new{ width = gap }
    local spacing = VerticalSpan:new{ width = gap }
    local row, keys
    local function startRow()
        row = HorizontalGroup:new{ allow_mirroring = false }
        keys = {}
        if #group > 0 then group[#group + 1] = spacing end
        group[#group + 1] = row
        layout[#layout + 1] = keys
    end
    local function addKey(label, key_width, callback, icon)
        local key = VirtualKey:new{
            label = label, icon = icon, keyboard = self.keyboard,
            width = key_width, height = height,
        }
        if not icon then
            key.label_widget.lang = self.simplified and "zh-cn" or "zh-tw"
            key.label_widget.para_direction_rtl = false
        end
        key.callback = callback
        key.swipe_callback = nil
        key.skiptap = true
        if #row > 0 then row[#row + 1] = padding end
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
        while entries[index] and #keys < columns do
            local label = entries[index]
            local measure = TextWidget:new{ text = label, face = face }
            local key_width = math.min(usable_width, math.max(control_width,
                measure:getWidth() + 2 * Size.padding.small))
            measure:free()
            if available < key_width then break end
            local candidate_index = index
            addKey(label, key_width, function() self:choose(candidate_index) end)
            self.candidates[index] = label
            available = available - key_width - gap
            index = index + 1
        end
        if not self.expanded then
            -- Keep the expander at the right edge regardless of candidate widths.
            local remainder = available
            if remainder > 0 then row[#row + 1] = HorizontalSpan:new{ width = remainder } end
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
        addKey("⌨ " .. _("Zhuyin"), math.floor(width / 3), function() self:setExpanded(false) end)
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
            width = width - math.floor(width / 3) - 3 * control_width - 4 * gap,
        }
        addKey(_("Hide keyboard"), control_width, function() self:hideKeyboard() end, "resources/icons/mdlight/keyboard.hide.svg")
    else
        group[#group + 1] = spacing
    end
end

return ZhuyinComposition
