--[[--
Standalone Bopomofo (Zhuyin) virtual keyboard plugin for KOReader.

@module koplugin.bopomofo
--]]--

local Blitbuffer = require("ffi/blitbuffer")
local BottomContainer = require("ui/widget/container/bottomcontainer")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local Language = require("ui/language")
local Size = require("ui/size")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")
local VirtualKeyboard = require("ui/widget/virtualkeyboard")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local ffiUtil = require("ffi/util")
local logger = require("logger")
local time = require("ui/time")

local Screen = Device.screen
local T = ffiUtil.template

local LAYOUT_ID = "zh_TW_bopomofo"
local LEGACY_LAYOUT_ID = "zh_TW_zhuyin"
local LEGACY_SETTING_KEYS = {
    { "keyboard_zhuyin_simplified", "keyboard_bopomofo_simplified" },
    { "keyboard_zhuyin_remember_choices", "keyboard_bopomofo_remember_choices" },
    { "keyboard_zhuyin_choice_history", "keyboard_bopomofo_choice_history" },
}

local BopomofoPlugin = WidgetContainer:extend{
    name = "bopomofo",
}

local function migrateLegacySettings(settings)
    if type(settings) ~= "table" then return end

    if settings:readSetting("keyboard_layout") == LEGACY_LAYOUT_ID then
        settings:saveSetting("keyboard_layout", LAYOUT_ID)
    end
    if settings:readSetting("keyboard_layout_default") == LEGACY_LAYOUT_ID then
        settings:saveSetting("keyboard_layout_default", LAYOUT_ID)
    end

    local keyboard_layouts = settings:readSetting("keyboard_layouts")
    if type(keyboard_layouts) == "table" then
        local migrated_layouts = {}
        local seen = {}
        local changed = false
        for _, layout in ipairs(keyboard_layouts) do
            local mapped = layout == LEGACY_LAYOUT_ID and LAYOUT_ID or layout
            if mapped ~= layout then
                changed = true
            end
            if not seen[mapped] then
                seen[mapped] = true
                table.insert(migrated_layouts, mapped)
            elseif mapped == LAYOUT_ID then
                changed = true
            end
        end
        if changed then
            settings:saveSetting("keyboard_layouts", migrated_layouts)
        end
    end

    for _, pair in ipairs(LEGACY_SETTING_KEYS) do
        local old_key, new_key = pair[1], pair[2]
        if settings:has(old_key) then
            if not settings:has(new_key) then
                settings:saveSetting(new_key, settings:readSetting(old_key))
            end
            settings:delSetting(old_key)
        end
    end
end

BopomofoPlugin.migrateLegacySettings = migrateLegacySettings
if G_reader_settings then
    migrateLegacySettings(G_reader_settings)
end

if VirtualKeyboard.lang_to_keyboard_layout[LAYOUT_ID] then
    logger.info("Bopomofo keyboard already registered; skipping plugin patch")
    return BopomofoPlugin
end

local function findUpvalue(fn, target_name)
    for i = 1, 64 do
        local name, value = debug.getupvalue(fn, i)
        if not name then break end
        if name == target_name then return value end
    end
end

local VirtualKey = findUpvalue(VirtualKeyboard.addKeys, "VirtualKey")
if type(VirtualKey) ~= "table" then
    logger.warn("BopomofoPlugin: unable to locate VirtualKey upvalue; plugin disabled")
    return BopomofoPlugin
end

local plugin_dir = debug.getinfo(1, "S").source:sub(2):match("^(.*)[/\\]") or "."
local module_files = {
    { "ui/data/keyboardlayouts/bopomofo_l10n", "bopomofo_l10n.lua" },
    { "ui/data/keyboardlayouts/bopomofo_history", "bopomofo_history.lua" },
    { "ui/data/keyboardlayouts/bopomofo_dictionary", "bopomofo_dictionary.lua" },
    { "ui/data/keyboardlayouts/bopomofo_composition", "bopomofo_composition.lua" },
    { "ui/data/keyboardlayouts/bopomofo_keyboard", "bopomofo_keyboard.lua" },
}
for _, entry in ipairs(module_files) do
    local module_name, file_name = entry[1], entry[2]
    if package.loaded[module_name] == nil then
        package.loaded[module_name] = dofile(plugin_dir .. "/" .. file_name)
    end
end

Language.language_names[LAYOUT_ID] = Language.language_names[LAYOUT_ID] or "中文（注音）"
VirtualKeyboard.lang_to_keyboard_layout[LAYOUT_ID] = "bopomofo_keyboard"
VirtualKeyboard.lang_has_submenu[LAYOUT_ID] = true
local orig_get_short_name = VirtualKeyboard.getLayoutShortName
function VirtualKeyboard:getLayoutShortName(lang)
    if lang == LAYOUT_ID then
        return "ㄅ"
    end
    if orig_get_short_name then
        return orig_get_short_name(self, lang)
    end
    return lang:sub(1, 2)
end

local orig_key_init = VirtualKey.init
function VirtualKey:init()
    orig_key_init(self)
    if not self.label_widget and self[1] and self[1][1] then
        local content = self[1][1][1]
        if self.alt_label and content and content[1] and content[1][1] then
            self.label_widget = content[1][1]
        else
            self.label_widget = content
        end
    end
end

local orig_gen_layout_chars = VirtualKey.genKeyboardLayoutKeyChars
function VirtualKey:genKeyboardLayoutKeyChars()
    local key_chars = orig_gen_layout_chars(self)
    local keyboard_layouts = G_reader_settings:readSetting("keyboard_layouts", {})
    local positions = { "northeast", "north", "northwest", "west" }
    for i = 1, #keyboard_layouts do
        if keyboard_layouts[i] == LAYOUT_ID and positions[i] then
            key_chars[positions[i]] = self.keyboard:getLayoutShortName(LAYOUT_ID)
        end
    end
    return key_chars
end

local ok_menu, menu_kb = pcall(require, "ui/elements/menu_keyboard_layout")
if ok_menu and type(menu_kb) == "table" and menu_kb[1] and menu_kb[1].sub_item_table_func then
    local orig_submenu_func = menu_kb[1].sub_item_table_func
    menu_kb[1].sub_item_table_func = function(...)
        local items = orig_submenu_func(...)
        local lang_name = Language:getLanguageName(LAYOUT_ID)
        local old_text = T("%1 (%2)", lang_name, LAYOUT_ID:sub(1, 2))
        local new_text = T("%1 (%2)", lang_name, VirtualKeyboard:getLayoutShortName(LAYOUT_ID))
        for _, item in ipairs(items) do
            if item.text == old_text then
                item.text = new_text
            elseif type(item.text_func) == "function" then
                local orig_text_func = item.text_func
                item.text_func = function(...)
                    local text = orig_text_func(...)
                    if type(text) == "string" and text:sub(1, #old_text) == old_text then
                        return new_text .. text:sub(#old_text + 1)
                    end
                    return text
                end
            end
        end
        return items
    end
end

function VirtualKeyboard:detachComposition()
    if self.composition then
        if type(self.composition.detach) == "function" then
            pcall(function() self.composition:detach() end)
        end
        self.composition = nil
    end
end

local function isUsableComposition(composition)
    if type(composition) ~= "table" then
        return false
    end
    for _, method in ipairs{
        "attachPanel", "detach", "reset", "updateCandidates", "addChar",
    } do
        if type(composition[method]) ~= "function" then
            return false
        end
    end
    return true
end

local orig_init = VirtualKeyboard.init
function VirtualKeyboard:init()
    local had_composition = self.composition ~= nil
    self:detachComposition()
    local lang = self:getKeyboardLayout()
    local keyboard_layout = self.lang_to_keyboard_layout[lang] or self.lang_to_keyboard_layout["en"]
    local keyboard = require("ui/data/keyboardlayouts/" .. keyboard_layout)
    if keyboard.newComposition and self.inputbox and (self.inputbox.is_password_type
            or self.inputbox.text_type == "password" or self.inputbox.input_type == "number") then
        self.other_keys = nil
        self.key_rows = nil
        if had_composition then
            self.keyboard_layer = 2
            self.selected = { x = 1, y = 1 }
        end
        local prev_get_layout = rawget(self, "getKeyboardLayout")
        self.getKeyboardLayout = function() return "en" end
        local ok, err = pcall(orig_init, self)
        self.getKeyboardLayout = prev_get_layout
        if not ok then
            error(err)
        end
        return
    end
    if not keyboard.newComposition then
        self.other_keys = nil
        self.key_rows = nil
        if had_composition then
            self.keyboard_layer = 2
            self.selected = { x = 1, y = 1 }
        end
        return orig_init(self)
    end
    if self.uwrap_func then
        self.uwrap_func()
        self.uwrap_func = nil
    end
    local ok_composition, composition = pcall(keyboard.newComposition, self)
    if not ok_composition or not isUsableComposition(composition) then
        logger.warn("BopomofoPlugin: composition unavailable, falling back to English keyboard:",
            not ok_composition and composition or "incomplete composition")
        if ok_composition and type(composition) == "table" and type(composition.detach) == "function" then
            pcall(function() composition:detach() end)
        end
        self.composition = nil
        self.other_keys = nil
        self.key_rows = nil
        if had_composition then
            self.keyboard_layer = 2
            self.selected = { x = 1, y = 1 }
        end
        local prev_get_layout = rawget(self, "getKeyboardLayout")
        self.getKeyboardLayout = function() return "en" end
        local ok, err = pcall(orig_init, self)
        self.getKeyboardLayout = prev_get_layout
        if not ok then
            error(err)
        end
        return
    end
    self.composition = composition
    self.keyboard_layer = 2
    self.selected = { x = 1, y = 2 }
    self.KEYS = keyboard.keys or {}
    self.other_keys = keyboard.other_keys
    self.shiftmode_keys = keyboard.shiftmode_keys or {}
    self.symbolmode_keys = keyboard.symbolmode_keys or {}
    self.utf8mode_keys = keyboard.utf8mode_keys or {}
    self.umlautmode_keys = keyboard.umlautmode_keys or {}
    self.width = Screen:getWidth()
    local keys_height = G_reader_settings:isTrue("keyboard_key_compact") and 48 or 64
    self.key_rows = #self.KEYS + 1
    self.height = Screen:scaleBySize(keys_height * self.key_rows)
    self.min_layer = keyboard.min_layer
    self.max_layer = keyboard.max_layer
    self:initLayer(self.keyboard_layer)
    self.tap_interval_override = time.ms(G_reader_settings:readSetting("ges_tap_interval_on_keyboard_ms", 0))
    if self.registerKeyEvents then
        self:registerKeyEvents()
    else
        if Device:hasKeys() then
            self.key_events.Close = { { "Back" } }
        end
        if Device:hasDPad() and Device:hasKeyboard()
                and self.extra_key_events and self._isTextKeyWithoutModifier then
            for k, seq in pairs(self.extra_key_events) do
                if self:_isTextKeyWithoutModifier(seq) then
                    self.key_events[k] = nil
                end
            end
        end
    end
    if keyboard.wrapInputBox then
        self.uwrap_func = keyboard.wrapInputBox(self.inputbox) or self.uwrap_func
    end
end

local orig_addKeys = VirtualKeyboard.addKeys
function VirtualKeyboard:addKeys()
    if not isUsableComposition(self.composition) then
        if self.composition then
            self:detachComposition()
        end
        return orig_addKeys(self)
    end
    self:free() -- free previous keys' TextWidgets
    self.layout = {}
    local keys = self.keyboard_layer > 2 and self.other_keys or self.KEYS
    local base_key_width = math.floor((self.width - (#keys[1] + 1)*self.key_padding - 2*self.padding)/#keys[1])
    local base_key_height = math.floor((self.height - (self.key_rows + 1)*self.key_padding - 2*self.padding)/self.key_rows)
    local h_key_padding = HorizontalSpan:new{width = self.key_padding}
    local v_key_padding = VerticalSpan:new{width = self.key_padding}
    local vertical_group = VerticalGroup:new{ allow_mirroring = false }
    self.composition:attachPanel(VirtualKey, vertical_group, self.layout,
        self.width - 2*self.padding - 2*self.key_padding, base_key_height, self.key_padding)
    local key_row_count = self.composition.expanded and 0 or #keys
    for i = 1, key_row_count do
        local horizontal_group = HorizontalGroup:new{ allow_mirroring = false }
        local layout_horizontal = {}
        for j = 1, #keys[i] do
            local key
            local key_chars = keys[i][j][self.keyboard_layer]
            local label
            local alt_label
            local width_factor
            if type(key_chars) == "table" then
                key = key_chars[1]
                label = key_chars.label
                alt_label = key_chars.alt_label
                width_factor = key_chars.width
            else
                key = key_chars
                key_chars = nil
            end
            width_factor = width_factor or keys[i][j].width or keys[i].width or 1.0
            local key_width = math.floor((base_key_width + self.key_padding) * width_factor)
                            - self.key_padding
            local key_height = base_key_height
            label = label or keys[i][j].label or key
            if label == "" and self.shiftmode and (not self.release_shift or self.symbolmode) then
                key = label
                label = "" -- capslock symbol
            end
            local virtual_key = VirtualKey:new{
                key = key,
                key_chars = key_chars,
                icon = keys[i][j].icon,
                label = label,
                alt_label = alt_label,
                bold = keys[i][j].bold,
                keyboard = self,
                width = key_width,
                height = key_height,
            }
            if not virtual_key.key_chars and label ~= "" then
                virtual_key.swipe_callback = nil
            end
            if keys[i][j].configure then
                keys[i][j].configure(virtual_key)
            end
            table.insert(horizontal_group, virtual_key)
            table.insert(layout_horizontal, virtual_key)
            if j ~= #keys[i] then
                table.insert(horizontal_group, h_key_padding)
            end
        end
        table.insert(vertical_group, horizontal_group)
        table.insert(self.layout, layout_horizontal)
        if i ~= #keys then
            table.insert(vertical_group, v_key_padding)
        end
    end

    local keyboard_frame = FrameContainer:new{
        margin = 0,
        bordersize = Size.border.default,
        background = G_reader_settings:nilOrTrue("keyboard_key_border") and Blitbuffer.COLOR_LIGHT_GRAY or Blitbuffer.COLOR_WHITE,
        radius = 0,
        padding = self.padding,
        allow_mirroring = false,
        CenterContainer:new{
            dimen = Geom:new{
                w = self.width - 2*Size.border.default - 2*self.padding,
                h = self.height - 2*Size.border.default - 2*self.padding,
            },
            vertical_group,
        }
    }
    self[1] = BottomContainer:new{
        dimen = Screen:getSize(),
        keyboard_frame,
    }
    keyboard_frame.dimen = keyboard_frame:getSize()
    self.dimen = keyboard_frame.dimen
end

local orig_onShow = VirtualKeyboard.onShow
function VirtualKeyboard:onShow()
    if not isUsableComposition(self.composition) then
        return orig_onShow(self)
    end
    self.visible = true
    self.composition:updateCandidates(0)
    self:_refresh(true)
    return true
end

local orig_onCloseWidget = VirtualKeyboard.onCloseWidget
function VirtualKeyboard:onCloseWidget()
    orig_onCloseWidget(self)
    if isUsableComposition(self.composition)
        and type(self.composition.onKeyboardHidden) == "function" then
        pcall(function() self.composition:onKeyboardHidden() end)
    end
end

local orig_setLayer = VirtualKeyboard.setLayer
function VirtualKeyboard:setLayer(key)
    if isUsableComposition(self.composition) then
        pcall(function() self.composition:reset(true) end)
    end
    return orig_setLayer(self, key)
end

local orig_addChar = VirtualKeyboard.addChar
function VirtualKeyboard:addChar(key)
    if isUsableComposition(self.composition) and self.composition:addChar(key) then
        return
    end
    return orig_addChar(self, key)
end

local orig_onSwitchingKeyboardLayout = VirtualKeyboard.onSwitchingKeyboardLayout
function VirtualKeyboard:onSwitchingKeyboardLayout()
    if isUsableComposition(self.composition) then
        pcall(function() self.composition:reset() end)
    end
    return orig_onSwitchingKeyboardLayout(self)
end

local ok_inputtext, InputText = pcall(require, "ui/widget/inputtext")
if ok_inputtext and type(InputText) == "table" and InputText.initKeyboard then
    local orig_init_keyboard = InputText.initKeyboard
    function InputText:initKeyboard()
        if self.keyboard and self.keyboard.detachComposition then
            self.keyboard:detachComposition()
        end
        return orig_init_keyboard(self)
    end
end

return BopomofoPlugin
