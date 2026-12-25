local Blitbuffer = require("ffi/blitbuffer")
local Button = require("ui/widget/button")
local ButtonDialog = require("ui/widget/buttondialog")
local ButtonTable = require("ui/widget/buttontable")
local CenterContainer = require("ui/widget/container/centercontainer")
local BottomContainer = require("ui/widget/container/bottomcontainer")
local Device = require("device")
local Font = require("ui/font")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local HorizontalGroup = require("ui/widget/horizontalgroup")
local HorizontalSpan = require("ui/widget/horizontalspan")
local IconWidget = require("ui/widget/iconwidget")
local ImageWidget = require("ui/widget/imagewidget")
local InputContainer = require("ui/widget/container/inputcontainer")
local InputDialog = require("ui/widget/inputdialog")
local LineWidget = require("ui/widget/linewidget")
local OverlapGroup = require("ui/widget/overlapgroup")
local ScrollHtmlWidget = require("ui/widget/scrollhtmlwidget")
local ScrollTextWidget = require("ui/widget/scrolltextwidget")
local TextBoxWidget = require("ui/widget/textboxwidget")
local TextWidget = require("ui/widget/textwidget")
local TitleBar = require("ui/widget/titlebar")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local VerticalSpan = require("ui/widget/verticalspan")

local Screen = Device.screen
local COLOR_TEXT_MUTED = Blitbuffer.COLOR_GRAY_2
    or Blitbuffer.COLOR_GRAY_3
    or Blitbuffer.COLOR_DARK_GRAY
local function isAndroidDevice()
    return Device.isAndroid and Device:isAndroid()
end

local DIRECTION_ORDER = { "both", "s2t", "t2s" }
local DISPLAY_SCRIPT_ORDER = { "raw", "trad", "simp" }
local FONT_SIZE_ORDER = { "small", "medium", "large", "xlarge" }
local FONT_SIZE_PX = {
    small = 24,
    medium = 28,
    large = 32,
    xlarge = 38,
}
local BODY_FONT_PX_MIN = 20
local BODY_FONT_PX_MAX = 48
local BODY_FONT_PX_STEP = 2
local UI_FONT_SIZE_PX = {
    small = 18,
    medium = 20,
    large = 23,
    xlarge = 26,
}
local UI_BANNER_PX = {
    small = 16,
    medium = 18,
    large = 20,
    xlarge = 23,
}
local UI_ROW_HEIGHT = {
    small = 46,
    medium = 52,
    large = 58,
    xlarge = 66,
}

local function applyButtonStyle(rows, font_size, font_face)
    if type(rows) ~= "table" then
        return rows
    end
    for r = 1, #rows do
        local row = rows[r]
        if type(row) == "table" then
            for c = 1, #row do
                local btn = row[c]
                if type(btn) == "table" then
                    if font_size and btn.font_size == nil then
                        btn.font_size = font_size
                    end
                    if font_face and btn.font_face == nil then
                        btn.font_face = font_face
                    end
                end
            end
        end
    end
    return rows
end

local function widgetHeight(w, fallback)
    if w and w.getSize then
        local sz = w:getSize()
        if sz and sz.h then
            return sz.h
        end
    end
    return fallback
end

local function countDisabledDicts(map)
    local count = 0
    if type(map) == "table" then
        for _, v in pairs(map) do
            if v then
                count = count + 1
            end
        end
    end
    return count
end

local function truncateUtf8(str, max_chars)
    if type(str) ~= "string" then
        return ""
    end
    local count = 0
    local i = 1
    local len = #str
    while i <= len do
        local b = str:byte(i)
        local char_len
        if b < 0x80 then
            char_len = 1
        elseif b < 0xE0 then
            char_len = 2
        elseif b < 0xF0 then
            char_len = 3
        else
            char_len = 4
        end
        count = count + 1
        if count > max_chars then
            return str:sub(1, i - 1) .. "…"
        end
        i = i + char_len
    end
    return str
end

local function makeSeparator(width, color, height_px)
    return LineWidget:new{
        dimen = Geom:new{
            w = width,
            h = Screen:scaleBySize(height_px or 1),
        },
        background = color or Blitbuffer.COLOR_GRAY,
    }
end

local function makeCard(inner_widget, width, opts)
    opts = opts or {}
    return FrameContainer:new{
        width = width,
        radius = Screen:scaleBySize(opts.radius or 10),
        bordersize = Screen:scaleBySize(opts.bordersize or 1),
        color = opts.color or Blitbuffer.COLOR_GRAY,
        background = opts.background or Blitbuffer.COLOR_WHITE,
        padding_top = Screen:scaleBySize(opts.padding_top or opts.padding or 0),
        padding_bottom = Screen:scaleBySize(opts.padding_bottom or opts.padding or 0),
        padding_left = Screen:scaleBySize(opts.padding_left or opts.padding or 0),
        padding_right = Screen:scaleBySize(opts.padding_right or opts.padding or 0),
        margin = 0,
        inner_widget,
    }
end

local function makeButtonTransparent(btn)
    if type(btn) == "table" and type(btn.frame) == "table" then
        btn.frame.background = nil
        -- KOReader's default Button:_doFeedbackHighlight/_undoFeedbackHighlight
        -- repaints self[1] directly for text buttons; when frame.background is
        -- nil, the highlight pass inverts the framebuffer rect to black and the
        -- unhighlight repaint draws black text on top without clearing it. Use
        -- symmetric UIManager:widgetInvert (matching icon buttons) so e-ink tap
        -- feedback always restores the exact original pixels cleanly.
        btn._doFeedbackHighlight = function(this)
            local frame = this[1] or this.frame
            if not (frame and frame.dimen) then
                return
            end
            frame.invert = true
            UIManager:widgetInvert(frame, frame.dimen.x, frame.dimen.y)
            UIManager:setDirty(nil, "fast", frame.dimen)
        end
        btn._undoFeedbackHighlight = function(this, is_translucent)
            local frame = this[1] or this.frame
            if not (frame and frame.dimen) then
                return
            end
            frame.invert = false
            UIManager:widgetInvert(frame, frame.dimen.x, frame.dimen.y)
            if is_translucent then
                UIManager:setDirty(this.show_parent, "ui", frame.dimen)
            else
                UIManager:setDirty(nil, this.enabled and "fast" or "ui", frame.dimen)
            end
        end
    end
    return btn
end

local TappableBox = InputContainer:extend{}

function TappableBox:init()
    local child = self[1]
    local sz = (child and child.getSize) and child:getSize() or { w = 0, h = 0 }
    self.dimen = Geom:new{ x = 0, y = 0, w = sz.w or 0, h = sz.h or 0 }
    local ok_gr, GestureRange = pcall(require, "ui/gesturerange")
    if ok_gr and GestureRange and self.on_tap then
        self.ges_events = {
            TapBox = {
                GestureRange:new{
                    ges = "tap",
                    range = function() return self.dimen end,
                },
            },
            HoldBox = {
                GestureRange:new{
                    ges = "hold",
                    range = function() return self.dimen end,
                },
            },
        }
    end
end

function TappableBox:onTapBox()
    if self.on_tap then
        self.on_tap()
        return true
    end
    return false
end

function TappableBox:onHoldBox()
    local fn = self.on_hold or self.on_tap
    if fn then
        fn()
        return true
    end
    return false
end

function TappableBox:paintTo(bb, x, y)
    local child = self[1]
    local sz = (child and child.getSize) and child:getSize() or { w = 0, h = 0 }
    self.dimen = Geom:new{ x = x, y = y, w = sz.w or 0, h = sz.h or 0 }
    if child and child.paintTo then
        child:paintTo(bb, x, y)
    end
end

local ZhDictWindow = InputContainer:extend{
    name = "zhdict_window",
    covers_fullscreen = true,
}

function ZhDictWindow:init()
    self.dimen = Geom:new{
        x = 0,
        y = 0,
        w = Screen:getWidth(),
        h = Screen:getHeight(),
    }

    self.view_mode = "home"
    self.current_query = nil
    self.searched_words = {}
    self.results = {}
    self.result_index = 1
    self.last_exact = true
    self.last_error = nil
    self.nav_stack = {}
    self.dict_page = 1
    self.dict_mgr_tab = "installed"
    self.dict_mgr_page = 1
    self.dict_mgr_curated_cat = nil
    self.dict_mgr_curated_page = 1
    self.dict_mgr_fetch_err = nil
    self.dict_mgr_return_view = "home"
    self.settings_tab = "appearance"
    self.settings_return_view = "home"
    self.guide_tab = "start"
    self.guide_return_view = "home"
    self.guide_return_to_picker = false
    self.history_page = 1
    self.favorites_page = 1
    self.scroll_widget = nil
    self.inline_input = nil
    self.home_chips = {}
    self.auto_input_shown = false

    -- Smart single-dictionary skip: auto-select when only 1 dict exists.
    if self.backend and self.backend.listDictionaries then
        local installed = self.backend:listDictionaries()
        if #installed == 1 then
            local opts = self.get_options()
            if not (opts.disabled_dicts and opts.disabled_dicts[installed[1]]) then
                self.set_option("active_dict", installed[1])
            end
        end
    end

    if Device:hasKeys() and Device.input and Device.input.group then
        self.key_events = {
            Close = { { Device.input.group.Back } },
            NextResult = { { Device.input.group.PgFwd } },
            PrevResult = { { Device.input.group.PgBack } },
        }
    end

    self:rebuildUI()
end

function ZhDictWindow:t(msgid)
    if self.l10n then
        return self.l10n(msgid)
    end
    return msgid
end

function ZhDictWindow:directionLabel(dir)
    if dir == "s2t" then
        return self:t("Simplified → Traditional")
    elseif dir == "t2s" then
        return self:t("Traditional → Simplified")
    end
    return self:t("Bidirectional (S↔T)")
end

function ZhDictWindow:fontSizeLabel(size_key)
    if size_key == "small" then
        return self:t("Small")
    elseif size_key == "large" then
        return self:t("Large")
    elseif size_key == "xlarge" then
        return self:t("Extra large")
    end
    return self:t("Medium")
end

function ZhDictWindow:getFontSizes()
    local opts = self.get_options()
    local key = opts.font_size or "medium"
    local preset_def = FONT_SIZE_PX[key] or FONT_SIZE_PX.medium
    local custom_def = tonumber(opts.body_font_size)
    local def_px = (custom_def and custom_def >= BODY_FONT_PX_MIN and custom_def <= BODY_FONT_PX_MAX)
        and math.floor(custom_def)
        or preset_def
    return {
        def_px = def_px,
        ui_px = UI_FONT_SIZE_PX[key] or UI_FONT_SIZE_PX.medium,
        banner_px = UI_BANNER_PX[key] or UI_BANNER_PX.medium,
        row_h = UI_ROW_HEIGHT[key] or UI_ROW_HEIGHT.medium,
    }
end

function ZhDictWindow:getValidatedFontPath(key)
    if not self.fonts then
        return nil
    end
    local path = self.get_options()[key]
    if type(path) ~= "string" or path == "" then
        return nil
    end
    self._validated_font_cache = self._validated_font_cache or {}
    local cached = self._validated_font_cache[key]
    if cached and cached.path == path then
        return cached.valid and path or nil
    end
    local is_valid = true
    if not self.fonts.fileExists(path) then
        is_valid = false
    elseif key == "ui_font" then
        local ok, face = pcall(function() return Font:getFace(path, 20) end)
        if not ok or not face then
            is_valid = false
        end
    end
    self._validated_font_cache[key] = { path = path, valid = is_valid }
    return is_valid and path or nil
end

function ZhDictWindow:getUiFaceName()
    return self:getValidatedFontPath("ui_font")
end

function ZhDictWindow:getUiFace(size)
    local face_name = self:getUiFaceName() or "cfont"
    return Font:getFace(face_name, size)
end

function ZhDictWindow:fontShortLabel(key)
    local path = self.get_options()[key]
    if not self.fonts or type(path) ~= "string" or path == "" then
        return self:t("System default")
    end
    return truncateUtf8(self.fonts.displayName(path), 8)
end

function ZhDictWindow:openFontPicker(target_key, page, user_only)
    if not self.fonts then
        return
    end
    self:closeInlineKeyboard()
    local all_fonts = self.fonts.listFonts()
    local user_fonts = {}
    for i = 1, #all_fonts do
        if all_fonts[i].is_user then
            user_fonts[#user_fonts + 1] = all_fonts[i]
        end
    end

    local effective_user_only
    if user_only ~= nil then
        effective_user_only = user_only
    elseif self.font_picker_user_only ~= nil then
        effective_user_only = self.font_picker_user_only
    else
        effective_user_only = (#user_fonts > 0)
    end
    self.font_picker_user_only = effective_user_only

    local fonts = effective_user_only and user_fonts or all_fonts
    local opts = self.get_options()
    local current = (type(opts[target_key]) == "string" and opts[target_key] ~= "") and opts[target_key] or nil
    local sizes = self:getFontSizes()
    local btn_fs = math.min(sizes.ui_px, 21)

    local entries = {
        { label = self:t("System default"), path = nil },
    }
    for i = 1, #fonts do
        local f = fonts[i]
        local label = f.name
        if f.is_user then
            label = string.format(self:t("%s (%s)"), label, self:t("User font"))
        end
        entries[#entries + 1] = {
            label = label,
            path = f.path,
        }
    end

    local per_page = 8
    local total_pages = math.max(1, math.ceil(#entries / per_page))
    local cur_page = page or 1
    if cur_page < 1 then cur_page = 1 end
    if cur_page > total_pages then cur_page = total_pages end

    local start_idx = (cur_page - 1) * per_page + 1
    local end_idx = math.min(#entries, start_idx + per_page - 1)
    local rows = {}
    local picker

    if #all_fonts == 0 then
        rows[#rows + 1] = {
            {
                text = self:t("No custom fonts found"),
                enabled = false,
                font_size = math.min(sizes.banner_px, 18),
            },
        }
    end

    for i = start_idx, end_idx do
        local entry = entries[i]
        local is_active = (entry.path == current)
        local prefix = is_active and "✓ " or "   "
        local preview_face = nil
        if entry.path then
            local ok_face, face_obj = pcall(function() return Font:getFace(entry.path, btn_fs) end)
            if ok_face and face_obj then
                preview_face = entry.path
            end
        end
        rows[#rows + 1] = {
            {
                text = prefix .. entry.label,
                align = "left",
                font_size = btn_fs,
                font_face = preview_face,
                callback = function()
                    UIManager:close(picker)
                    self.set_option(target_key, entry.path)
                    self:rebuildUI()
                    self:openSettingsMenu()
                end,
            },
        }
    end

    if #user_fonts > 0 and #all_fonts > #user_fonts then
        rows[#rows + 1] = {
            {
                text = self:t(effective_user_only and "Show all fonts" or "User fonts only"),
                font_size = btn_fs,
                callback = function()
                    UIManager:close(picker)
                    self:openFontPicker(target_key, 1, not effective_user_only)
                end,
            },
        }
    end

    local nav_row = {}
    if total_pages > 1 then
        nav_row[#nav_row + 1] = {
            text = self:t("Prev page"),
            enabled = cur_page > 1,
            font_size = btn_fs,
            callback = function()
                UIManager:close(picker)
                self:openFontPicker(target_key, cur_page - 1, effective_user_only)
            end,
        }
        nav_row[#nav_row + 1] = {
            text = string.format("%d / %d", cur_page, total_pages),
            enabled = false,
            font_size = btn_fs,
        }
        nav_row[#nav_row + 1] = {
            text = self:t("Next page"),
            enabled = cur_page < total_pages,
            font_size = btn_fs,
            callback = function()
                UIManager:close(picker)
                self:openFontPicker(target_key, cur_page + 1, effective_user_only)
            end,
        }
    end
    nav_row[#nav_row + 1] = {
        text = self:t("Close"),
        font_size = btn_fs,
        callback = function()
            UIManager:close(picker)
            self:openSettingsMenu()
        end,
    }
    rows[#rows + 1] = nav_row

    local title_key = (target_key == "ui_font") and "Select UI font" or "Select body font"
    picker = ButtonDialog:new{
        title = self:t(title_key),
        buttons = rows,
    }
    UIManager:show(picker)
end

function ZhDictWindow:freeScrollWidget()
    if self.scroll_widget then
        local sw = self.scroll_widget
        self.scroll_widget = nil
        if sw.free then
            pcall(function() sw:free() end)
        end
    end
end

function ZhDictWindow:freeEmblemWidget()
    if self.emblem_widget then
        local ew = self.emblem_widget
        self.emblem_widget = nil
        if ew.free then
            pcall(function() ew:free() end)
        end
    end
end

function ZhDictWindow:buildEmblemWidget(size_px)
    if type(self.plugin_dir) == "string" and self.plugin_dir ~= "" then
        local emblem_path = self.plugin_dir .. "/resources/zhdict_emblem.svg"
        local fh = io.open(emblem_path, "rb")
        if fh then
            fh:close()
            local ok_ri, RenderImage = pcall(require, "ui/renderimage")
            if ok_ri and RenderImage and RenderImage.renderSVGImageFile then
                local ok_bb, bb = pcall(function()
                    return RenderImage:renderSVGImageFile(emblem_path, size_px, size_px)
                end)
                if ok_bb and bb then
                    local ok_img, img = pcall(function()
                        return ImageWidget:new{
                            image = bb,
                            image_disposable = true,
                            width = size_px,
                            height = size_px,
                            alpha = true,
                            is_icon = true,
                        }
                    end)
                    if ok_img and img then
                        self.emblem_widget = img
                        return img
                    end
                end
            end
        end
    end

    local ok_icon, icon = pcall(function()
        return IconWidget:new{
            icon = "appbar.search",
            width = size_px,
            height = size_px,
            alpha = true,
        }
    end)
    if ok_icon and icon then
        self.emblem_widget = icon
        return icon
    end
    return nil
end

function ZhDictWindow:showInlineKeyboard(inputbox)
    local ib = inputbox or self.inline_input
    if not ib then
        return false
    end
    if ib.focus then
        pcall(function() ib:focus() end)
    end
    if ib.onShowKeyboard then
        local ok = pcall(function() ib:onShowKeyboard() end)
        if ok then
            return true
        end
    end
    if ib.showKeyboard then
        local ok = pcall(function() ib:showKeyboard() end)
        if ok then
            return true
        end
    end
    if ib.keyboard then
        pcall(function() UIManager:show(ib.keyboard) end)
        return true
    end
    return false
end

function ZhDictWindow:closeInlineKeyboard()
    local ib = self.inline_input
    if not ib then
        return
    end
    if ib.onCloseKeyboard then
        pcall(function() ib:onCloseKeyboard() end)
    elseif ib.keyboard then
        pcall(function() UIManager:close(ib.keyboard) end)
    end
    if ib.unfocus then
        pcall(function() ib:unfocus() end)
    end
end

function ZhDictWindow:onSwitchFocus(inputbox)
    if inputbox then
        self.inline_input = inputbox
        self:showInlineKeyboard(inputbox)
    end
    return true
end

function ZhDictWindow:focusInlineSearch(clear_text)
    if self.inline_input then
        if clear_text and self.inline_input.setText then
            pcall(function() self.inline_input:setText("") end)
        end
        if self:showInlineKeyboard(self.inline_input) then
            return true
        end
    end
    self:openSearchInput(clear_text and "" or (self.current_query or ""))
    return false
end

function ZhDictWindow:submitInlineSearch()
    local text = ""
    if self.inline_input and self.inline_input.getText then
        local ok, val = pcall(function() return self.inline_input:getText() end)
        if ok and type(val) == "string" then
            text = val
        end
    end
    local trimmed = text:match("^%s*(.-)%s*$") or ""
    if trimmed ~= "" then
        self:closeInlineKeyboard()
        if self.view_mode == "result"
            and self.last_exact
            and (not self.last_error or self.last_error == "no_results")
            and #self.results == 0
            and self.current_query == trimmed then
            self:performLookup(trimmed, false, { push_stack = false })
            return true
        end
        self:performLookup(trimmed, true)
        return true
    end
    self:showInlineKeyboard()
    return false
end

function ZhDictWindow:buildInlineSearchPill(pill_w, sizes, ui_face_name, initial_text, radius)
    local has_text = (type(initial_text) == "string" and initial_text ~= "")
    local icon_sz = Screen:scaleBySize(22)
    local outer_border = Screen:scaleBySize(1)
    local pill_radius = radius or 24
    local edge_pad = Screen:scaleBySize(math.max(12, math.floor(pill_radius * 0.6)))
    local input_pad = Screen:scaleBySize(6)
    local btn_pad_h = Screen:scaleBySize(8)
    local btn_total_w = icon_sz + btn_pad_h * 2
    local inner_budget = math.max(0, pill_w - outer_border * 2 - edge_pad * 2)
    local clear_btn_w = Screen:scaleBySize(36)
    local show_clear = has_text and inner_budget >= Screen:scaleBySize(180)
    local reserved_clear_w = show_clear and clear_btn_w or 0
    local input_w = math.max(
        Screen:scaleBySize(20),
        inner_budget - btn_total_w - reserved_clear_w - input_pad * 2
    )
    if isAndroidDevice() then
        input_w = math.min(input_w, math.max(Screen:scaleBySize(80), pill_w - btn_total_w - reserved_clear_w))
    end
    self.last_search_pill_layout = {
        outer_w = pill_w,
        inner_w = inner_budget,
        input_w = input_w,
        clear_shown = show_clear,
    }

    local ok_mod, InputText = pcall(require, "ui/widget/inputtext")
    local input_widget = nil
    if ok_mod and InputText then
        local ok_it, it = pcall(function()
            return InputText:new{
                text = tostring(initial_text or ""),
                hint = self:t("Input word..."),
                face = self:getUiFace(sizes.ui_px),
                width = input_w,
                focused = false,
                scroll = false,
                allow_newline = false,
                bordersize = 0,
                padding = input_pad,
                margin = 0,
                parent = self,
                height = isAndroidDevice()
                    and math.max(Screen:scaleBySize(44), sizes.ui_px + Screen:scaleBySize(20))
                    or nil,
                enter_callback = function()
                    self:submitInlineSearch()
                end,
            }
        end)
        if ok_it and it then
            input_widget = it
            self.inline_input = it
        end
    end

    local inner
    if input_widget then
        local search_btn = makeButtonTransparent(Button:new{
            icon = "appbar.search",
            icon_width = icon_sz,
            icon_height = icon_sz,
            width = btn_total_w,
            bordersize = 0,
            margin = 0,
            padding_v = Screen:scaleBySize(8),
            padding_h = btn_pad_h,
            show_parent = self,
            callback = function()
                self:submitInlineSearch()
            end,
        })
        local items = {
            align = "center",
            input_widget,
        }
        if show_clear then
            items[#items + 1] = makeButtonTransparent(Button:new{
                text = "×",
                width = clear_btn_w,
                max_width = clear_btn_w,
                text_font_face = ui_face_name,
                text_font_size = sizes.ui_px,
                bordersize = 0,
                margin = 0,
                padding_v = Screen:scaleBySize(6),
                padding_h = Screen:scaleBySize(8),
                show_parent = self,
                callback = function()
                    self:focusInlineSearch(true)
                end,
            })
        end
        items[#items + 1] = search_btn
        inner = HorizontalGroup:new(items)
        if isAndroidDevice() and (not inner or widgetHeight(inner, 0) <= 0) then
            local open_search = function()
                self:openSearchInput(initial_text or "")
            end
            inner = makeButtonTransparent(Button:new{
                text = (initial_text ~= "" and initial_text) or self:t("Tap to search"),
                text_font_face = ui_face_name,
                text_font_size = sizes.ui_px,
                width = math.max(Screen:scaleBySize(80), pill_w - Screen:scaleBySize(40)),
                height = math.max(Screen:scaleBySize(44), sizes.ui_px + Screen:scaleBySize(20)),
                bordersize = 0,
                padding_v = Screen:scaleBySize(8),
                padding_h = Screen:scaleBySize(8),
                callback = open_search,
            })
        end
    else
        local search_text = (initial_text and initial_text ~= "")
            and string.format(self:t("%s (%s)"), initial_text, self:t("Tap to edit"))
            or self:t("Tap here to type a word...")
        local function open_search()
            self:openSearchInput(initial_text or "")
        end
        local search_icon_btn = makeButtonTransparent(Button:new{
            icon = "appbar.search",
            icon_width = icon_sz,
            icon_height = icon_sz,
            bordersize = 0,
            margin = 0,
            padding_v = Screen:scaleBySize(8),
            padding_h = btn_pad_h,
            show_parent = self,
            callback = open_search,
        })
        local text_btn_w = math.max(1, inner_budget - btn_total_w)
        local search_text_btn = makeButtonTransparent(Button:new{
            text = search_text,
            align = "left",
            width = text_btn_w,
            max_width = text_btn_w,
            text_font_face = ui_face_name,
            text_font_size = sizes.ui_px,
            bordersize = 0,
            margin = 0,
            padding_v = Screen:scaleBySize(8),
            padding_h = Screen:scaleBySize(4),
            show_parent = self,
            callback = open_search,
        })
        inner = HorizontalGroup:new{
            align = "center",
            search_icon_btn,
            search_text_btn,
        }
    end

    return makeCard(inner, pill_w, {
        radius = pill_radius,
        bordersize = 1, -- unscaled_size_check: ignore
        color = Blitbuffer.COLOR_DARK_GRAY,
        background = Blitbuffer.COLOR_WHITE,
        padding_top = 2,
        padding_bottom = 2,
        padding_left = math.max(12, math.floor(pill_radius * 0.6)),
        padding_right = math.max(12, math.floor(pill_radius * 0.6)),
    })
end

function ZhDictWindow:openDictQuickSwitch()
    self:closeInlineKeyboard()
    local installed = self.backend and self.backend:listDictionaries() or {}
    local opts = self.get_options()
    local active = (type(opts.active_dict) == "string" and opts.active_dict ~= "") and opts.active_dict or nil
    local sizes = self:getFontSizes()
    local btn_fs = math.min(sizes.ui_px, 21)
    local rows = {}
    local dlg

    local items = {
        { label = self:t("All dictionaries"), dict_name = nil },
    }
    local scanned = self:getScannedDicts()
    local decorated = {}
    for i = 1, #installed do
        local name = installed[i]
        local label = self:catalogAliasFor(name, scanned) or self:displayDictionaryName(name)
        decorated[#decorated + 1] = {
            dict_name = name,
            label = label,
            label_lower = label:lower(),
            priority = self:bundledDictionaryPriority(name, scanned),
        }
    end
    table.sort(decorated, function(a, b)
        if a.priority ~= b.priority then
            return a.priority < b.priority
        end
        return a.label_lower < b.label_lower
    end)
    for i = 1, #decorated do
        items[#items + 1] = {
            label = decorated[i].label,
            dict_name = decorated[i].dict_name,
        }
    end

    for i = 1, #items do
        local item = items[i]
        local is_active = (item.dict_name == active)
        local prefix = is_active and "✓ " or "   "
        rows[#rows + 1] = {
            {
                text = prefix .. item.label,
                align = "left",
                font_size = btn_fs,
                callback = function()
                    UIManager:close(dlg)
                    if type(UIManager.forceRePaint) == "function" then
                        UIManager:forceRePaint()
                    end
                    self:selectDictionary(item.dict_name, false)
                end,
            },
        }
    end
    rows[#rows + 1] = {
        {
            text = self:t("Manage all dicts"),
            font_size = btn_fs,
            callback = function()
                UIManager:close(dlg)
                self:openDictionaryPicker()
            end,
        },
        {
            text = self:t("Close"),
            font_size = btn_fs,
            callback = function()
                UIManager:close(dlg)
            end,
        },
    }

    applyButtonStyle(rows, btn_fs, self:getUiFaceName())
    dlg = ButtonDialog:new{
        title = self:t("Choose a dictionary"),
        buttons = rows,
    }
    UIManager:show(dlg)
end

function ZhDictWindow:isHomeView()
    return self.view_mode == "home"
end

function ZhDictWindow:isWelcomeView()
    return self:isHomeView()
end

function ZhDictWindow:rememberCatalogAlias(raw_entry, install_res)
    if type(raw_entry) ~= "table" or type(raw_entry.name) ~= "string" or raw_entry.name == "" then
        return
    end
    local aliases = {}
    for key, value in pairs(self.get_options().catalog_aliases or {}) do
        if type(value) == "string" and value ~= "" then
            aliases[key] = value
        end
    end
    local changed = false
    local function setKey(k)
        if type(k) == "string" and k ~= "" and aliases[k] ~= raw_entry.name then
            aliases[k] = raw_entry.name
            changed = true
        end
    end

    if type(raw_entry.url) == "string" and raw_entry.url ~= "" then
        local archive_url = raw_entry.url:gsub("[?#].*$", "")
        local archive = archive_url:match("([^/]+)$")
        if archive then
            local stem = archive:gsub("%.tar%.gz$", ""):gsub("%.tar%.bz2$", ""):gsub("%.tar%.xz$", "")
                :gsub("%.tgz$", ""):gsub("%.zip$", ""):gsub("%.gz$", ""):lower()
            setKey(stem)
        end
    end

    if type(install_res) == "table" then
        if type(install_res.folder) == "string" and install_res.folder ~= "" then
            setKey("folder:" .. install_res.folder:lower())
        end
        if type(install_res.stems) == "table" then
            for i = 1, #install_res.stems do
                if type(install_res.stems[i]) == "string" and install_res.stems[i] ~= "" then
                    setKey("stem:" .. install_res.stems[i]:lower())
                end
            end
        end
        if type(install_res.booknames) == "table" then
            for i = 1, #install_res.booknames do
                if type(install_res.booknames[i]) == "string" and install_res.booknames[i] ~= "" then
                    setKey("book:" .. install_res.booknames[i]:lower())
                end
            end
        end
    end

    if changed then
        self.set_option("catalog_aliases", aliases)
    end
end

function ZhDictWindow:getScannedDicts(force_refresh)
    if not self.dict_mgr or not self.dict_mgr.scan then
        return {}
    end
    if force_refresh or not self._dictionary_scan_cache then
        self._dictionary_scan_cache = self.dict_mgr:scan() or {}
    end
    return self._dictionary_scan_cache
end

function ZhDictWindow:refreshKoreaderDictionaries()
    if self.reader_dictionary then
        if type(self.reader_dictionary.refreshDictionaries) == "function" then
            pcall(self.reader_dictionary.refreshDictionaries, self.reader_dictionary)
        elseif type(self.reader_dictionary.init) == "function" then
            pcall(self.reader_dictionary.init, self.reader_dictionary)
        end
    end
    local ok_ev, Event = pcall(require, "ui/event")
    if ok_ev and Event and UIManager and type(UIManager.broadcastEvent) == "function" then
        pcall(UIManager.broadcastEvent, UIManager, Event:new("RefreshDictionaries"))
    end
end

function ZhDictWindow:catalogAliasFor(name, scanned_override)
    if type(name) ~= "string" or name == "" then
        return nil
    end
    local aliases = self.get_options().catalog_aliases
    local has_aliases = type(aliases) == "table" and next(aliases) ~= nil
    if has_aliases then
        local direct = aliases["book:" .. name:lower()]
        if direct then
            return direct
        end
    end
    local has_catalog_lookup = self.dict_mgr and type(self.dict_mgr.lookupCatalogTitle) == "function"
    if not has_aliases and not has_catalog_lookup then
        return nil
    end
    if not self.dict_mgr or not self.dict_mgr.scan then
        return nil
    end
    local scanned = scanned_override or self:getScannedDicts()
    for i = 1, #scanned do
        local entry = scanned[i]
        if entry.name == name then
            local stem_low = type(entry.stem) == "string" and entry.stem:lower() or nil
            local folder = type(entry.dir) == "string" and entry.dir:match("([^/]+)$") or nil
            local folder_low = folder and folder:lower() or nil
            if has_aliases then
                if stem_low and aliases[stem_low] then
                    return aliases[stem_low]
                end
                if stem_low and aliases["stem:" .. stem_low] then
                    return aliases["stem:" .. stem_low]
                end
                if folder_low and aliases["folder:" .. folder_low] then
                    return aliases["folder:" .. folder_low]
                end
            end
            if has_catalog_lookup and not entry.is_builtin and not entry.moe_version then
                local hit = self.dict_mgr.lookupCatalogTitle(folder, entry.stem, self.curated_catalog_override)
                if hit then
                    return hit
                end
            end
        end
    end
    return nil
end

function ZhDictWindow:displayDictionaryName(name)
    if self.backend and self.backend.decodeUnicodeEscapes then
        name = self.backend.decodeUnicodeEscapes(name)
    end
    local lower = type(name) == "string" and name:lower() or ""
    local a, b = lower:match("^([a-z][a-z][a-z]?)%-([a-z][a-z][a-z]?)$")
    if not a or not b then
        return name
    end
    local label = self:t("Dictionary language pair")
    local names = {
        eng = "en", en = "en",
        zho = "zh", cmn = "zh", chi = "zh", zh = "zh",
        jpn = "ja", ja = "ja",
        kor = "ko", ko = "ko",
    }
    local from = names[a]
    local to = names[b]
    if not from or not to then
        return name
    end
    local translated_from = self:t("lang_" .. from)
    local translated_to = self:t("lang_" .. to)
    return string.format(label, translated_from, translated_from, translated_to)
end

function ZhDictWindow:isBuiltInDictionary(name, scanned_override)
    if not self.dict_mgr or not self.dict_mgr.scan then
        return false
    end
    local scanned = scanned_override or self:getScannedDicts()
    for i = 1, #scanned do
        if scanned[i].is_builtin and scanned[i].name == name then
            return true
        end
    end
    return false
end

function ZhDictWindow:bundledDictionaryPriority(name, scanned_override)
    if not self.dict_mgr or not self.dict_mgr.scan then
        return 100
    end
    local scanned = scanned_override or self:getScannedDicts()
    for i = 1, #scanned do
        local entry = scanned[i]
        if entry.is_builtin and entry.name == name then
            local folder = (entry.dir or ""):match("([^/]+)$")
            if folder == "moedict" then return 1
            elseif folder == "moedict-concised" then return 2
            elseif folder == "moedict-mini" then return 3
            elseif folder == "moedict-idioms" then return 4
            end
            return 50
        end
    end
    return 100
end

function ZhDictWindow:activeDictLabel()
    local opts = self.get_options()
    if type(opts.active_dict) == "string" and opts.active_dict ~= "" then
        local label = self:catalogAliasFor(opts.active_dict) or self:displayDictionaryName(opts.active_dict)
        if self:isBuiltInDictionary(opts.active_dict) then
            return string.format(self:t("%s (%s)"), label, self:t("Built-in"))
        end
        return label
    end
    return self:t("All dictionaries")
end

function ZhDictWindow:resolveEnabledDicts()
    local opts = self.get_options()
    local active = opts.active_dict
    local disabled = opts.disabled_dicts
    if type(active) == "string" and active ~= "" then
        if self.backend and self.backend.decodeUnicodeEscapes then
            local decoded = self.backend.decodeUnicodeEscapes(active)
            if decoded ~= active then
                active = decoded
                self.set_option("active_dict", active)
            end
        end
        local installed = self.backend:listDictionaries()
        local found = false
        for i = 1, #installed do
            if installed[i] == active then
                found = true
                break
            end
        end
        if found and not (disabled and disabled[active]) then
            return { active }
        end
        self.set_option("active_dict", nil)
    end

    if countDisabledDicts(disabled) == 0 then
        return nil
    end
    local installed = self.backend:listDictionaries()
    local enabled = {}
    for i = 1, #installed do
        local name = installed[i]
        if not disabled[name] then
            enabled[#enabled + 1] = name
        end
    end
    return enabled
end

function ZhDictWindow:selectDictionary(dict_name, open_input)
    local opened_from_home = self.view_mode == "home"
    local normalized = (type(dict_name) == "string" and dict_name ~= "") and dict_name or nil
    local opts = self.get_options()
    if normalized and opts.disabled_dicts and opts.disabled_dicts[normalized] then
        local disabled = {}
        for name, value in pairs(opts.disabled_dicts) do
            if value and name ~= normalized then
                disabled[name] = true
            end
        end
        self.set_option("disabled_dicts", disabled)
    end
    if opts.active_dict ~= normalized then
        self.set_option("active_dict", normalized)
    end
    local relookup = self.view_mode ~= "home"
        and (type(self.current_query) == "string" and self.current_query ~= "")
    if relookup then
        self:performLookup(self.current_query, self.last_exact ~= false, { push_stack = false })
    else
        self.current_query = nil
        self.results = {}
        self.searched_words = {}
        self.nav_stack = {}
        self.view_mode = "home"
        self:rebuildUI()
    end
    if open_input ~= false and not relookup and not opened_from_home then
        self:openSearchInput("")
    end
end

function ZhDictWindow:performLookup(text, exact, lookup_opts)
    lookup_opts = lookup_opts or {}
    if type(text) ~= "string" then
        return false
    end
    local trimmed = text:match("^%s*(.-)%s*$")
    if not trimmed or trimmed == "" then
        return false
    end

    local opts = self.get_options()
    local is_exact = exact ~= false
    local words = self.converter:buildQueryWords(trimmed, {
        enabled = true,
        direction = opts.direction,
        variants = opts.variants,
        erhua = opts.erhua,
    })

    if #words == 0 then
        return false
    end

    local enabled_dicts = self:resolveEnabledDicts()
    local results, err
    if enabled_dicts and #enabled_dicts == 0 then
        results = {}
        err = "all_dicts_disabled"
    else
        local ok_lookup, lookup_results, lookup_err = pcall(function()
            return self.backend:lookupWords(words, {
                exact = is_exact,
                enabled_dicts = enabled_dicts,
            })
        end)
        if ok_lookup then
            results, err = lookup_results, lookup_err
            if err == "no_results" then
                err = nil
            end
        else
            results = {}
            err = "lookup_error"
            local ok_log, logger = pcall(require, "logger")
            if ok_log and logger and logger.err then
                logger.err("zhdict: lookup failed:", lookup_results)
            end
        end
    end

    if lookup_opts.push_stack ~= false and self.current_query and self.current_query ~= "" and self.current_query ~= trimmed then
        self.nav_stack[#self.nav_stack + 1] = {
            current_query = self.current_query,
            searched_words = self.searched_words,
            results = self.results,
            result_index = self.result_index,
            last_exact = self.last_exact,
            last_error = self.last_error,
        }
        while #self.nav_stack > 20 do
            table.remove(self.nav_stack, 1)
        end
    end

    self.current_query = trimmed
    self.searched_words = words
    self.results = results or {}
    self.result_index = 1
    self.last_exact = is_exact
    self.last_error = err
    self.view_mode = "result"

    if is_exact and self.history then
        self.history:add(trimmed)
        self.history_page = 1
    end

    self:rebuildUI()
    return true
end

function ZhDictWindow:goBackWord()
    if not self.nav_stack or #self.nav_stack == 0 then
        return false
    end
    local prev = table.remove(self.nav_stack)
    self.current_query = prev.current_query
    self.searched_words = prev.searched_words
    self.results = prev.results
    self.result_index = prev.result_index
    self.last_exact = prev.last_exact
    self.last_error = prev.last_error
    self.view_mode = "result"
    self:rebuildUI()
    return true
end

function ZhDictWindow:onHtmlLinkTapped(link)
    if not self.backend or not self.backend.extractLinkWord then
        return false
    end
    local word = self.backend.extractLinkWord(link)
    if not word or word == "" then
        return false
    end
    return self:performLookup(word, true, { push_stack = true })
end

function ZhDictWindow:openSearchInput(initial_text)
    local opts = self.get_options()
    local title = (type(opts.active_dict) == "string" and opts.active_dict ~= "")
        and opts.active_dict
        or self:t("Pocket Dictionary")
    local prefill = initial_text or ""
    local dialog
    local row = {
        {
            text = self:t("Cancel"),
            id = "close",
            callback = function()
                UIManager:close(dialog)
            end,
        },
    }

    if prefill ~= "" then
        row[#row + 1] = {
            text = self:t("Clear"),
            callback = function()
                UIManager:close(dialog)
                self:openSearchInput("")
            end,
        }
    elseif self.current_query and self.current_query ~= "" then
        local target = self.current_query
        row[#row + 1] = {
            text = string.format(self:t('Re-lookup "%s"'), truncateUtf8(target, 6)),
            callback = function()
                UIManager:close(dialog)
                self:performLookup(target, true)
            end,
        }
    end

    row[#row + 1] = {
        text = self:t("Lookup"),
        is_enter_default = true,
        callback = function()
            local word = dialog:getInputText()
            UIManager:close(dialog)
            if word and word:match("%S") then
                self:performLookup(word, true)
            end
        end,
    }

    local ok_dialog, created = pcall(function()
        return InputDialog:new{
            title = title,
            input = prefill,
            input_hint = self:t("Input word..."),
            buttons = { row },
        }
    end)
    if not ok_dialog or not created then
        self:showInfo("Search input failed: " .. tostring(created), 5)
        return
    end
    dialog = created
    local ok_show = pcall(function()
        UIManager:show(dialog)
    end)
    if not ok_show then
        self:showInfo("Search input could not open.", 5)
        return
    end
    if dialog.onShowKeyboard then
        pcall(function() dialog:onShowKeyboard() end)
    end
end

function ZhDictWindow:showInfo(text, timeout)
    local ok, InfoMessage = pcall(require, "ui/widget/infomessage")
    if ok and InfoMessage then
        UIManager:show(InfoMessage:new{
            text = tostring(text or ""),
            timeout = timeout,
        })
    end
end

function ZhDictWindow:showConfirm(opts)
    local ok, ConfirmBox = pcall(require, "ui/widget/confirmbox")
    if ok and ConfirmBox then
        UIManager:show(ConfirmBox:new{
            text = opts.text or "",
            ok_text = opts.ok_text,
            cancel_text = opts.cancel_text or self:t("Cancel"),
            ok_callback = opts.ok_callback,
            cancel_callback = opts.cancel_callback,
        })
        return true
    end
    return false
end

function ZhDictWindow:openDictGuide(return_to_picker, tab)
    self:closeInlineKeyboard()
    if return_to_picker then
        self.guide_return_to_picker = true
        self.guide_return_view = "dict_mgr"
    elseif self.view_mode ~= "guide" then
        self.guide_return_to_picker = false
        if self.view_mode == "result" and self.current_query then
            self.guide_return_view = "result"
        elseif self.view_mode == "settings" or self.view_mode == "dict_mgr" then
            self.guide_return_view = self.view_mode
        else
            self.guide_return_view = "home"
        end
    end
    if type(tab) == "string" and (tab == "start" or tab == "tips" or tab == "dicts") then
        self.guide_tab = tab
    else
        self.guide_tab = "start"
    end
    self.view_mode = "guide"
    self:rebuildUI()
end

function ZhDictWindow:confirmDeleteDictionary(entry)
    if not self.dict_mgr or not entry then
        return
    end
    if entry.is_builtin or not entry.deletable then
        self:showInfo(self:t("Built-in dictionaries are protected and cannot be deleted."), 3)
        return
    end
    local size_str = self.dict_mgr.formatSize(entry.size_bytes)
    local msg = table.concat({
        string.format(self:t('Delete "%s"?'), entry.name or ""),
        "",
        string.format(self:t("%s: %s"), self:t("Location"), entry.dir or ""),
        string.format(self:t("%s: %s"), self:t("Size"), size_str),
        "",
        self:t("This removes the StarDict files from KOReader. You can re-download it anytime from KOReader's Dictionary settings."),
    }, "\n")
    self:showConfirm{
        text = msg,
        ok_text = self:t("Delete"),
        cancel_text = self:t("Cancel"),
        ok_callback = function()
            local ok, res = self.dict_mgr:deleteDictionary(entry)
            if not ok then
                self:showInfo(string.format(self:t("Operation failed: %s"), tostring(res)), 4)
                self:openDictionaryPicker()
                return
            end
            local installed = self.backend:listDictionaries(true)
            self:refreshKoreaderDictionaries()
            local opts = self.get_options()
            if opts.active_dict then
                local still_exists = false
                for i = 1, #installed do
                    if installed[i] == opts.active_dict then
                        still_exists = true
                        break
                    end
                end
                if not still_exists then
                    self.set_option("active_dict", nil)
                end
            end
            if opts.disabled_dicts and opts.disabled_dicts[entry.name] then
                local updated = {}
                for k, v in pairs(opts.disabled_dicts) do
                    if v and k ~= entry.name then
                        updated[k] = true
                    end
                end
                self.set_option("disabled_dicts", updated)
            end
            self.dict_page = 1
            self:rebuildUI()
            self:showInfo(string.format(self:t('Deleted "%s"'), entry.name or ""), 4)
            self:openDictionaryPicker()
        end,
        cancel_callback = function()
            self:openDictionaryPicker()
        end,
    }
end

function ZhDictWindow:confirmCopyMoedict()
    if not self.dict_mgr then
        return
    end
    local size_str = self.dict_mgr.formatSize(self.dict_mgr:getBundledMoedictSize())
    self:showConfirm{
        text = string.format(self:t("Copy Moedict to KOReader?"), size_str),
        ok_text = self:t("Copy"),
        cancel_text = self:t("Cancel"),
        ok_callback = function()
            local ok, err = self.dict_mgr:copyBundledMoedict()
            if not ok then
                self:showInfo(string.format(self:t("Operation failed: %s"), tostring(err)), 4)
            else
                self.backend:listDictionaries(true)
                self:refreshKoreaderDictionaries()
                self:rebuildUI()
                self:showInfo(self:t("Copied Moedict to KOReader dictionary folder. You can now use it when reading books too."), 4)
            end
            self:openDictionaryPicker()
        end,
        cancel_callback = function()
            self:openDictionaryPicker()
        end,
    }
end

function ZhDictWindow:confirmRemoveCopiedMoedict()
    if not self.dict_mgr then
        return
    end
    self:showConfirm{
        text = self:t("Remove copied Moedict from KOReader?"),
        ok_text = self:t("Remove"),
        cancel_text = self:t("Cancel"),
        ok_callback = function()
            local ok, err = self.dict_mgr:removeCopiedMoedict()
            if not ok then
                self:showInfo(string.format(self:t("Operation failed: %s"), tostring(err)), 4)
            else
                self.backend:listDictionaries(true)
                self:refreshKoreaderDictionaries()
                self:rebuildUI()
                self:showInfo(self:t("Removed KOReader Moedict copy. The built-in Moedict in Pocket Dictionary is untouched."), 4)
            end
            self:openDictionaryPicker()
        end,
        cancel_callback = function()
            self:openDictionaryPicker()
        end,
    }
end

function ZhDictWindow:confirmCopyBundledDictionary(entry)
    if not self.dict_mgr or type(entry) ~= "table" then
        return
    end
    self:showConfirm{
        text = string.format(
            self:t('Add "%s" to KOReader?'),
            entry.name or entry.stem or self:t("Built-in dictionary")
        ) .. "\n\n" .. self.dict_mgr.formatSize(entry.size_bytes),
        ok_text = self:t("Copy"),
        cancel_text = self:t("Cancel"),
        ok_callback = function()
            local ok, err
            if self.dict_mgr.copyBundledDictionary then
                ok, err = self.dict_mgr:copyBundledDictionary(entry)
            else
                ok, err = self.dict_mgr:copyBundledMoedict()
            end
            if not ok then
                self:showInfo(string.format(self:t("Operation failed: %s"), tostring(err)), 4)
            else
                self.backend:listDictionaries(true)
                self:refreshKoreaderDictionaries()
                self:showInfo(self:t("Added the built-in dictionary copy to KOReader. Rescan after the copy finishes."), 4)
            end
            self:openDictionaryPicker()
        end,
        cancel_callback = function()
            self:openDictionaryPicker()
        end,
    }
end

function ZhDictWindow:confirmRemoveCopiedBundledDictionary(entry)
    self:showConfirm{
        text = string.format(self:t('Remove the KOReader copy of "%s"?'), entry.name or entry.stem or ""),
        ok_text = self:t("Remove"),
        cancel_text = self:t("Cancel"),
        ok_callback = function()
            local ok, err
            if self.dict_mgr.removeCopiedBundledDictionary then
                ok, err = self.dict_mgr:removeCopiedBundledDictionary(entry)
            else
                ok, err = self.dict_mgr:removeCopiedMoedict()
            end
            if not ok then
                self:showInfo(string.format(self:t("Operation failed: %s"), tostring(err)), 4)
            else
                self.backend:listDictionaries(true)
                self:refreshKoreaderDictionaries()
                self:showInfo(self:t("Removed the KOReader copy; the bundled dictionary is untouched."), 4)
            end
            self:openDictionaryPicker()
        end,
        cancel_callback = function()
            self:openDictionaryPicker()
        end,
    }
end

function ZhDictWindow:getActiveLocaleKey()
    local opts = self.get_options and self.get_options() or {}
    local override = opts.ui_lang
    if override == "en" or override == "zh_TW" or override == "zh_CN"
        or override == "ja" or override == "ko" then
        return override
    end
    if G_reader_settings and G_reader_settings.readSetting then
        local lang = G_reader_settings:readSetting("language")
        if type(lang) == "string" then
            if lang:find("^zh_TW") or lang:find("^zh_HK") or lang:find("^zh_Hant") then
                return "zh_TW"
            elseif lang:find("^zh_CN") or lang:find("^zh_SG") or lang:find("^zh_Hans") then
                return "zh_CN"
            elseif lang:find("^ja") then
                return "ja"
            elseif lang:find("^ko") then
                return "ko"
            elseif lang:find("^en") then
                return "en"
            end
        end
    end
    return "zh_TW"
end

function ZhDictWindow:isChineseLocale()
    local locale = self:getActiveLocaleKey()
    return locale == "zh_TW" or locale == "zh_CN"
end

function ZhDictWindow:defaultCuratedCategory()
    local locale = self:getActiveLocaleKey()
    if locale == "en" then
        return "en"
    elseif locale == "ja" or locale == "ko" then
        return "ja_ko"
    end
    return "all"
end

local function runTrappedSubprocess(Trapper, InfoMessage, task_fn, message_text)
    local trap_msg = InfoMessage:new{ text = message_text }
    UIManager:show(trap_msg)
    if type(UIManager.forceRePaint) == "function" then
        UIManager:forceRePaint()
    end
    local completed, payload = Trapper:dismissableRunInSubprocess(task_fn, trap_msg)
    trap_msg.dismiss_callback = nil
    UIManager:close(trap_msg)
    if type(UIManager.forceRePaint) == "function" then
        UIManager:forceRePaint()
    end
    return completed, payload
end

function ZhDictWindow:formatDownloadError(err)
    local code = tostring(err or "unknown")
    if code == "cancelled" then
        return self:t("Download cancelled.")
    elseif code == "checksum_mismatch" or code == "size_mismatch" or code == "invalid_kobo_archive" then
        return self:t("The downloaded file was incomplete or corrupted. Please try again.")
    elseif code == "incomplete_dictionary_package" then
        return self:t("The dictionary package is missing required files. Please try again later.")
    elseif code == "kobo_package_unavailable" then
        return self:t("Kobo native dictionary package is not available in the current manifest yet.")
    elseif code == "network_unavailable" or code == "https_unavailable" or code == "http_unavailable" then
        return self:t("Network download is unavailable on this device.")
    elseif code == "archiver_unavailable" then
        return self:t("Archive extraction is unavailable on this KOReader build.")
    elseif code == "http_404" then
        return self:t("Dictionary file not found on server. Tap Check for updates and try again.")
    elseif code:find("^http_") then
        return string.format(self:t("Server returned error (%s). Please try again later."), code)
    end
    return string.format(self:t("Operation failed: %s"), code)
end

function ZhDictWindow:getNativePlatform()
    if self.dict_mgr and type(self.dict_mgr.getNativePlatform) == "function" then
        return self.dict_mgr:getNativePlatform()
    end
    return nil
end

function ZhDictWindow:getAndroidNativeTarget()
    if not self.dict_mgr or type(self.dict_mgr.resolveAndroidNativeTarget) ~= "function" then
        return nil
    end
    local opts = self.get_options and self.get_options() or {}
    return self.dict_mgr:resolveAndroidNativeTarget({
        preset = opts.native_android_preset or "auto",
        custom_dir = opts.native_android_dir or "",
        unpack_dz = opts.native_android_unpack_dz == true,
    })
end

function ZhDictWindow:androidPresetLabel(preset)
    if preset == "boox" then
        return "BOOX"
    elseif preset == "hyread" then
        return "HyRead"
    elseif preset == "custom" then
        return self:t("Custom folder")
    end
    return self:t("Auto-detect")
end

function ZhDictWindow:getKoboNativeStatus()
    if not self.dict_mgr or type(self.dict_mgr.getKoboNativeStatus) ~= "function" then
        return nil
    end
    local opts = self.get_options and self.get_options() or {}
    return self.dict_mgr:getKoboNativeStatus(opts.kobo_native_installed, opts.kobo_slot_filename)
end

function ZhDictWindow:confirmExportToNativeAndroid(entry)
    if not self.dict_mgr or type(entry) ~= "table" then
        return
    end
    local target = self:getAndroidNativeTarget()
    if not target or not target.dir then
        self:showInfo(self:t("Native dictionary folder is not configured."), 3)
        return
    end
    local display_name = self:catalogAliasFor(entry.name) or self:displayDictionaryName(entry.name)
    local dst_dir = self.dict_mgr:nativeExportDirForEntry(entry, target.dir) or target.dir
    local lines = {
        string.format(self:t('Export "%s" to reader native dictionary?'), display_name),
        "",
        string.format(self:t("Target: %s (%s)"), self:androidPresetLabel(target.preset), dst_dir),
    }
    if entry.size_bytes and entry.size_bytes > 0 then
        lines[#lines + 1] = string.format(self:t("%s: %s"), self:t("Size"), self.dict_mgr.formatSize(entry.size_bytes))
    end
    if target.unpack_dz then
        lines[#lines + 1] = self:t("Format: Unpack .dict.dz to .dict (HyRead compatibility)")
    else
        lines[#lines + 1] = self:t("Format: Standard StarDict (.dict.dz)")
    end
    lines[#lines + 1] = ""
    lines[#lines + 1] = self:t("Your KOReader dictionary stays untouched.")

    self:showConfirm{
        text = table.concat(lines, "\n"),
        ok_text = self:t("Export"),
        cancel_text = self:t("Cancel"),
        ok_callback = function()
            local ok, res_or_err, _, exported_dir = self.dict_mgr:exportToNativeAndroid(entry, target.dir, {
                unpack_dz = target.unpack_dz,
            })
            if ok then
                local hint
                if target.preset == "hyread" then
                    hint = self:t("Restart HyRead or refresh its dictionary list to use it.")
                else
                    hint = self:t("Enable it in your reader's Dictionary app (Preferred Dictionaries) to use it.")
                end
                self:showInfo(
                    string.format(self:t('Exported "%s" to %s.'), display_name, exported_dir or dst_dir)
                    .. "\n" .. hint,
                    5
                )
                self:openDictionaryPicker(true)
            else
                local err_s = tostring(res_or_err or "export_failed")
                local msg = string.format(self:t("Operation failed: %s"), err_s)
                if err_s:lower():find("permission", 1, true)
                    or err_s == "mkdir_failed"
                    or err_s:find("cannot open destination", 1, true) then
                    msg = msg .. "\n" .. self:t("Please check that KOReader has All Files Access permission in Android Settings.")
                end
                self:showInfo(msg, 5)
            end
        end,
    }
end

function ZhDictWindow:confirmRemoveNativeAndroid(entry)
    if not self.dict_mgr or type(entry) ~= "table" then
        return
    end
    local target = self:getAndroidNativeTarget()
    if not target or not target.dir then
        return
    end
    local display_name = self:catalogAliasFor(entry.name) or self:displayDictionaryName(entry.name)
    local dst_dir = self.dict_mgr:nativeExportDirForEntry(entry, target.dir) or target.dir
    self:showConfirm{
        text = string.format(self:t('Remove reader native copy of "%s"?'), display_name)
            .. "\n\n" .. dst_dir
            .. "\n\n" .. self:t("Your KOReader dictionary stays untouched."),
        ok_text = self:t("Remove"),
        cancel_text = self:t("Cancel"),
        ok_callback = function()
            local ok, err = self.dict_mgr:removeNativeAndroidExport(entry, target.dir)
            if ok then
                self:showInfo(self:t("Removed reader native copy; KOReader dictionary is untouched."), 3)
                self:openDictionaryPicker(true)
            else
                self:showInfo(string.format(self:t("Operation failed: %s"), tostring(err)), 4)
            end
        end,
    }
end

function ZhDictWindow:openAndroidNativeSettingsDialog()
    local dialog
    local opts = self.get_options and self.get_options() or {}
    local target = self:getAndroidNativeTarget()
    local cur_preset = opts.native_android_preset or "auto"
    local cur_unpack = opts.native_android_unpack_dz == true
    local summary = string.format(
        self:t("Current target: %s\n%s"),
        self:androidPresetLabel(target and target.preset or cur_preset),
        (target and target.dir) or ""
    )

    local function selectPreset(p)
        UIManager:close(dialog)
        self.set_option("native_android_preset", p)
        self:openAndroidNativeSettingsDialog()
    end

    local buttons = {
        { {
            text = summary,
            enabled = false,
            align = "left",
        } },
        { {
            text = (cur_preset == "auto" and "✓ " or "")
                .. string.format(self:t("Auto-detect (%s)"), self:androidPresetLabel(target and target.brand or "boox")),
            callback = function() selectPreset("auto") end,
        } },
        { {
            text = (cur_preset == "boox" and "✓ " or "") .. "BOOX (" .. self.dict_mgr.boox_dict_dir .. ")",
            callback = function() selectPreset("boox") end,
        } },
        { {
            text = (cur_preset == "hyread" and "✓ " or "") .. "HyRead (" .. self.dict_mgr.hyread_dict_dir .. ")",
            callback = function() selectPreset("hyread") end,
        } },
        { {
            text = (cur_preset == "custom" and "✓ " or "") .. self:t("Set custom folder..."),
            callback = function()
                UIManager:close(dialog)
                local input_dlg
                input_dlg = InputDialog:new{
                    title = self:t("Custom native dictionary folder"),
                    input = (opts.native_android_dir ~= "" and opts.native_android_dir)
                        or (target and target.dir) or "/storage/emulated/0/dicts",
                    input_hint = "/storage/emulated/0/dicts",
                    buttons = {
                        {
                            {
                                text = self:t("Cancel"),
                                callback = function()
                                    UIManager:close(input_dlg)
                                    self:openAndroidNativeSettingsDialog()
                                end,
                            },
                            {
                                text = self:t("Save"),
                                is_enter_default = true,
                                callback = function()
                                    local val = (input_dlg:getInputText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
                                    UIManager:close(input_dlg)
                                    if val:sub(1, 1) ~= "/" or val == "/" then
                                        self:showInfo(self:t("Please enter an absolute folder path starting with /."), 3)
                                    else
                                        self.set_option("native_android_dir", val)
                                        self.set_option("native_android_preset", "custom")
                                    end
                                    self:openAndroidNativeSettingsDialog()
                                end,
                            },
                        },
                    },
                }
                UIManager:show(input_dlg)
                if input_dlg.onShowKeyboard then
                    input_dlg:onShowKeyboard()
                end
            end,
        } },
        { {
            text = (cur_unpack and "✓ " or "") .. self:t("Unpack .dict.dz to .dict (HyRead compatibility)"),
            callback = function()
                UIManager:close(dialog)
                self.set_option("native_android_unpack_dz", not cur_unpack)
                self:openAndroidNativeSettingsDialog()
            end,
        } },
        { {
            text = self:t("Back"),
            callback = function()
                UIManager:close(dialog)
                self:openDictionaryPicker(true)
            end,
        } },
    }
    dialog = ButtonDialog:new{
        title = self:t("Native reader dictionary settings"),
        buttons = buttons,
    }
    UIManager:show(dialog)
end

function ZhDictWindow:confirmInstallKoboNative(item, opts)
    opts = opts or {}
    if not self.dict_mgr or type(item) ~= "table" or type(item.kobo) ~= "table" then
        self:showInfo(self:t("Kobo native dictionary package is not available in the current manifest yet."), 4)
        return
    end
    local locale = self:getActiveLocaleKey()
    local title = self.dict_mgr.localizedManifestField(item.title_i18n, locale, item.bookname)
    local cur_opts = self.get_options and self.get_options() or {}
    local slot_fn = cur_opts.kobo_slot_filename or self.dict_mgr.KOBO_DEFAULT_FILENAME
    local status = self:getKoboNativeStatus()
    local target_path = self.dict_mgr:koboSlotPath(slot_fn) or slot_fn
    local size_str = (item.kobo.zip_size_bytes and item.kobo.zip_size_bytes > 0)
        and self.dict_mgr.formatSize(item.kobo.zip_size_bytes) or ""

    local lines = {
        string.format(self:t('Set "%s" as Kobo native dictionary?'), title),
        "",
        string.format(self:t("Target file: %s"), target_path),
    }
    if size_str ~= "" then
        lines[#lines + 1] = string.format(self:t("%s: %s"), self:t("Download size"), size_str)
    end
    if item.version and item.version ~= "" then
        lines[#lines + 1] = string.format(self:t("%s: %s"), self:t("Data version"), item.version)
    end
    if item.license and item.license ~= "" then
        lines[#lines + 1] = string.format(self:t("%s: %s"), self:t("License"), item.license)
    end
    lines[#lines + 1] = ""
    if status and status.installed then
        if status.meta and status.meta.bookname then
            lines[#lines + 1] = string.format(
                self:t('Replaces current Kobo native dictionary "%s" (%s).'),
                status.meta.bookname,
                status.filename or slot_fn
            )
        else
            lines[#lines + 1] = string.format(
                self:t("Replaces existing custom dictionary file (%s)."),
                status.filename or slot_fn
            )
        end
    end
    lines[#lines + 1] = self:t("Your KOReader dictionaries stay untouched. Exit KOReader or reboot to load it in Kobo.")

    self:showConfirm{
        text = table.concat(lines, "\n"),
        ok_text = self:t("Install to Kobo"),
        cancel_text = self:t("Cancel"),
        ok_callback = function()
            self:startKoboNativeDownload(item, slot_fn, opts)
        end,
    }
end

function ZhDictWindow:startKoboNativeDownload(item, slot_filename, opts)
    local locale = self:getActiveLocaleKey()
    local title = self.dict_mgr.localizedManifestField(item.title_i18n, locale, item.bookname)
    local kobo_pkg = item.kobo or {}
    local size_str = (kobo_pkg.zip_size_bytes and kobo_pkg.zip_size_bytes > 0)
        and self.dict_mgr.formatSize(kobo_pkg.zip_size_bytes) or ""
    local cur_opts = self.get_options and self.get_options() or {}
    local previous_meta = cur_opts.kobo_native_installed

    local function finishInstall(ok, res)
        if not ok then
            self:showInfo(self:formatDownloadError(res), 4)
            return
        end
        if type(res) == "table" and self.set_option then
            self.set_option("kobo_native_installed", res)
        end
        self:rebuildUI()
        local installed_fn = (type(res) == "table" and res.filename) or slot_filename
        self:showInfo(
            string.format(self:t('Installed "%s" for Kobo native reader (%s).'), title, installed_fn)
            .. "\n" .. self:t("Exit KOReader to return to Kobo (or reboot) to load the new dictionary."),
            6
        )
    end

    local function runDownload()
        local step1_msg = size_str ~= ""
            and string.format(
                self:t('Step 1/3: Downloading Kobo dictionary "%s" (%s)...\nTap to cancel. Please keep Wi-Fi connected.'),
                title, size_str
            )
            or string.format(
                self:t('Step 1/3: Downloading Kobo dictionary "%s"...\nTap to cancel. Please keep Wi-Fi connected.'),
                title
            )

        local ok_trap, Trapper = pcall(require, "ui/trapper")
        local ok_info, InfoMessage = pcall(require, "ui/widget/infomessage")
        local can_trap = ok_trap and Trapper and type(Trapper.wrap) == "function"
            and type(Trapper.dismissableRunInSubprocess) == "function"
            and ok_info and InfoMessage
        local has_stages = self.dict_mgr
            and type(self.dict_mgr.prepareKoboNativeDownload) == "function"
            and type(self.dict_mgr.downloadKoboNativeArchive) == "function"
            and type(self.dict_mgr.verifyKoboNativeArchive) == "function"
            and type(self.dict_mgr.installKoboNativeArchive) == "function"

        if can_trap and has_stages then
            Trapper:wrap(function()
                local ok_prep, session = self.dict_mgr:prepareKoboNativeDownload(item, slot_filename)
                if not ok_prep then
                    finishInstall(false, session)
                    return
                end

                local poll_active = true
                local last_pct = -5
                local last_bytes = 0
                local total_bytes = tonumber(kobo_pkg.zip_size_bytes) or 0
                local ok_notif, Notification = pcall(require, "ui/widget/notification")
                local can_notify = ok_notif and Notification and type(Notification.notify) == "function"
                    and type(UIManager.scheduleIn) == "function"
                    and type(self.dict_mgr.getFileSize) == "function"
                local notify_source = (can_notify and Notification.SOURCE_ALWAYS_SHOW) or 0x8000
                local poll_fn
                poll_fn = function()
                    if not poll_active then return end
                    local cur = self.dict_mgr:getFileSize(session.tmp_zip_path) or 0
                    if cur > 0 then
                        if total_bytes > 0 then
                            local pct = math.min(99, math.floor((cur * 100) / total_bytes))
                            if pct >= last_pct + 10 and cur > last_bytes then
                                last_pct = pct
                                last_bytes = cur
                                pcall(Notification.notify, Notification, string.format(
                                    self:t("Downloading: %s / %s (%d%%)"),
                                    self.dict_mgr.formatSize(cur),
                                    self.dict_mgr.formatSize(total_bytes),
                                    pct
                                ), notify_source, true)
                            end
                        elseif cur >= last_bytes + (2 * 1024 * 1024) then
                            last_bytes = cur
                            pcall(Notification.notify, Notification, string.format(
                                self:t("Downloading: %s"),
                                self.dict_mgr.formatSize(cur)
                            ), notify_source, true)
                        end
                    end
                    if poll_active then
                        UIManager:scheduleIn(2.0, poll_fn)
                    end
                end
                if can_notify then
                    UIManager:scheduleIn(2.0, poll_fn)
                end

                local c1, p1 = runTrappedSubprocess(Trapper, InfoMessage, function()
                    local ok_dl, dl_res = self.dict_mgr:downloadKoboNativeArchive(session)
                    return { ok = ok_dl == true, res = dl_res }
                end, step1_msg)

                poll_active = false
                if type(UIManager.unschedule) == "function" then
                    pcall(UIManager.unschedule, UIManager, poll_fn)
                end

                if not c1 then
                    self.dict_mgr:cleanupKoboNativeSession(session)
                    finishInstall(false, "cancelled")
                    return
                end
                if type(p1) ~= "table" or not p1.ok then
                    finishInstall(false, (type(p1) == "table" and p1.res) or "download_failed")
                    return
                end

                local step2_msg = string.format(
                    self:t('Step 2/3: Verifying "%s"...\nChecking file integrity (SHA-256).'),
                    title
                )
                local c2, p2 = runTrappedSubprocess(Trapper, InfoMessage, function()
                    local ok_v, v_err = self.dict_mgr:verifyKoboNativeArchive(session)
                    return { ok = ok_v == true, res = v_err }
                end, step2_msg)
                if not c2 then
                    self.dict_mgr:cleanupKoboNativeSession(session)
                    finishInstall(false, "cancelled")
                    return
                end
                if type(p2) ~= "table" or not p2.ok then
                    finishInstall(false, (type(p2) == "table" and p2.res) or "checksum_mismatch")
                    return
                end

                local step3_msg = string.format(
                    self:t('Step 3/3: Installing "%s" to Kobo custom-dict...'),
                    title
                )
                local c3, p3 = runTrappedSubprocess(Trapper, InfoMessage, function()
                    local ok_i, i_res = self.dict_mgr:installKoboNativeArchive(session, previous_meta)
                    return { ok = ok_i == true, res = i_res }
                end, step3_msg)
                if not c3 then
                    self.dict_mgr:cleanupKoboNativeSession(session)
                    finishInstall(false, "cancelled")
                elseif type(p3) == "table" then
                    finishInstall(p3.ok, p3.res)
                else
                    finishInstall(false, "install_failed")
                end
            end)
        else
            local ok, res = self.dict_mgr:installKoboNativeDict(item, slot_filename, {
                previous_meta = previous_meta,
            })
            finishInstall(ok, res)
        end
    end

    self:runWithNetwork(runDownload)
end

function ZhDictWindow:confirmRemoveKoboNative(opts)
    local status = self:getKoboNativeStatus()
    if not status or not status.installed then
        self:showInfo(self:t("No Kobo native custom dictionary is installed."), 3)
        return
    end
    self:showConfirm{
        text = string.format(self:t('Remove Kobo native dictionary "%s"?'), status.filename or "")
            .. "\n\n" .. (status.path or "")
            .. "\n\n" .. self:t("Your KOReader dictionaries stay untouched."),
        ok_text = self:t("Remove"),
        cancel_text = self:t("Cancel"),
        ok_callback = function()
            local ok, err = self.dict_mgr:removeKoboNativeDict(status.filename)
            if ok then
                self.set_option("kobo_native_installed", nil)
                self:showInfo(self:t("Removed Kobo native dictionary. Reboot or return to Kobo to refresh."), 4)
                self:rebuildUI()
            else
                self:showInfo(string.format(self:t("Operation failed: %s"), tostring(err)), 4)
            end
        end,
    }
end

function ZhDictWindow:openKoboNativeSettingsDialog()
    local dialog
    local opts = self.get_options and self.get_options() or {}
    local cur_fn = opts.kobo_slot_filename or self.dict_mgr.KOBO_DEFAULT_FILENAME
    local status = self:getKoboNativeStatus()
    local status_line
    if status and status.installed then
        if status.meta and status.meta.bookname then
            status_line = string.format(
                self:t("Current Kobo native dictionary: %s (%s)"),
                status.meta.bookname,
                status.filename or cur_fn
            )
        else
            status_line = string.format(
                self:t("Current Kobo native dictionary: Custom file (%s)"),
                status.filename or cur_fn
            )
        end
    else
        status_line = self:t("Current Kobo native dictionary: Not set")
    end

    local function setSlotFilename(fn)
        UIManager:close(dialog)
        self.set_option("kobo_slot_filename", fn)
        self:openKoboNativeSettingsDialog()
    end

    local buttons = {
        { {
            text = status_line .. "\n" .. (self.dict_mgr:getKoboCustomDictDir() or ""),
            enabled = false,
            align = "left",
        } },
        { {
            text = (cur_fn == "dicthtml-TW.zip" and "✓ " or "")
                .. self:t("Slot filename: dicthtml-TW.zip (Recommended)"),
            callback = function() setSlotFilename("dicthtml-TW.zip") end,
        } },
        { {
            text = (cur_fn == "dicthtml-zh.zip" and "✓ " or "")
                .. self:t("Slot filename: dicthtml-zh.zip (Generic Chinese)"),
            callback = function() setSlotFilename("dicthtml-zh.zip") end,
        } },
        { {
            text = (cur_fn == "dicthtml-zh-TW.zip" and "✓ " or "")
                .. self:t("Slot filename: dicthtml-zh-TW.zip (Legacy)"),
            callback = function() setSlotFilename("dicthtml-zh-TW.zip") end,
        } },
    }
    if status and status.installed then
        buttons[#buttons + 1] = { {
            text = self:t("Remove Kobo native dictionary"),
            callback = function()
                UIManager:close(dialog)
                self:confirmRemoveKoboNative()
            end,
        } }
    end
    buttons[#buttons + 1] = { {
        text = self:t("Back"),
        callback = function()
            UIManager:close(dialog)
            self:openDictionaryPicker(true)
        end,
    } }
    dialog = ButtonDialog:new{
        title = self:t("Kobo native dictionary settings"),
        buttons = buttons,
    }
    UIManager:show(dialog)
end

function ZhDictWindow:runWithNetwork(task_fn, opts)
    opts = opts or {}
    local ok_net, NetworkMgr = pcall(require, "ui/network/manager")
    if self:getNativePlatform() == "kobo" and ok_net and NetworkMgr then
        local wifi_on = true
        if type(NetworkMgr.isWifiOn) == "function" then
            local ok_w, res_w = pcall(NetworkMgr.isWifiOn, NetworkMgr)
            if ok_w then
                wifi_on = res_w == true
            end
        elseif type(NetworkMgr.isOnline) == "function" then
            local ok_o, res_o = pcall(NetworkMgr.isOnline, NetworkMgr)
            if ok_o then
                wifi_on = res_o == true
            end
        end
        if not wifi_on then
            if type(opts.on_offline) == "function" then
                opts.on_offline("wifi_off")
            end
            self:showInfo(
                self:t("Wi-Fi is currently off. Please turn on Wi-Fi in Kobo's home screen before opening KOReader (enabling Wi-Fi inside KOReader may reboot some Kobo models), then tap Retry."),
                6
            )
            return
        end
        if type(NetworkMgr.isOnline) == "function" then
            local ok_o, is_online = pcall(NetworkMgr.isOnline, NetworkMgr)
            if ok_o and not is_online then
                if type(opts.on_offline) == "function" then
                    opts.on_offline("offline")
                end
                self:showInfo(
                    self:t("Wi-Fi is not connected to the internet yet. Please check your Wi-Fi connection and tap Retry."),
                    5
                )
                return
            end
        end
        UIManager:nextTick(task_fn)
        return
    end
    if ok_net and NetworkMgr and type(NetworkMgr.runWhenOnline) == "function" then
        NetworkMgr:runWhenOnline(task_fn)
    else
        UIManager:nextTick(task_fn)
    end
end

function ZhDictWindow:openOfficialDownloads(opts)
    opts = opts or {}
    self:closeInlineKeyboard()
    if not self.dict_mgr or not self.dict_mgr.fetchOfficialManifest then
        self:openCuratedDownloads("all", 1)
        return
    end

    if self.view_mode ~= "dict_mgr" then
        self.dict_mgr_return_view = (self.view_mode == "result" and self.current_query) and "result" or "home"
    end
    self.view_mode = "dict_mgr"
    self.dict_mgr_tab = "official"
    self.dict_mgr_fetch_err = nil

    local cached = self.dict_mgr.getCachedOfficialManifest and self.dict_mgr:getCachedOfficialManifest() or nil
    if cached and not opts.force_refresh then
        self:rebuildUI()
        return
    end

    local function doFetch()
        local ok_trap, Trapper = pcall(require, "ui/trapper")
        local ok_info, InfoMessage = pcall(require, "ui/widget/infomessage")
        local can_trap = ok_trap and Trapper and type(Trapper.wrap) == "function"
            and type(Trapper.dismissableRunInSubprocess) == "function"
            and ok_info and InfoMessage
        if can_trap then
            Trapper:wrap(function()
                local completed, payload = runTrappedSubprocess(
                    Trapper,
                    InfoMessage,
                    function()
                        local m, e = self.dict_mgr:fetchOfficialManifest({ force_refresh = opts.force_refresh == true })
                        return { manifest = m, err = e }
                    end,
                    self:t("Checking available dictionaries...")
                )
                if not completed then
                    self.dict_mgr_fetch_err = "cancelled"
                    self:rebuildUI()
                    return
                end
                local manifest = type(payload) == "table" and payload.manifest or nil
                local err = type(payload) == "table" and payload.err or nil
                if manifest then
                    if self.dict_mgr.setCachedOfficialManifest then
                        self.dict_mgr:setCachedOfficialManifest(manifest)
                    end
                    self.dict_mgr_fetch_err = nil
                else
                    self.dict_mgr_fetch_err = err or "network_error"
                end
                self:rebuildUI()
            end)
        else
            local manifest, err = self.dict_mgr:fetchOfficialManifest({ force_refresh = opts.force_refresh == true })
            if manifest then
                self.dict_mgr_fetch_err = nil
            else
                self.dict_mgr_fetch_err = err or "network_error"
            end
            self:rebuildUI()
        end
    end

    self:runWithNetwork(doFetch, {
        on_offline = function(reason)
            self.dict_mgr_fetch_err = reason or "wifi_off"
            self:rebuildUI()
        end,
    })
end

function ZhDictWindow:showOfficialDownloadsDialog(manifest, fetch_err, opts)
    if manifest and self.dict_mgr and self.dict_mgr.setCachedOfficialManifest then
        self.dict_mgr:setCachedOfficialManifest(manifest)
    end
    self.dict_mgr_fetch_err = fetch_err
    self.view_mode = "dict_mgr"
    self.dict_mgr_tab = "official"
    self:rebuildUI()
end

function ZhDictWindow:openOfficialDictConfirm(item, opts)
    opts = opts or {}
    local locale = self:getActiveLocaleKey()
    local title = self.dict_mgr.localizedManifestField(item.title_i18n, locale, item.bookname)
    local summary = self.dict_mgr.localizedManifestField(item.summary_i18n, locale, "")
    local size_str = (item.zip_size_bytes and item.zip_size_bytes > 0)
        and self.dict_mgr.formatSize(item.zip_size_bytes) or ""

    local header
    local ok_label
    if item.status == "update_available" then
        header = string.format(self:t('Update "%s"?'), title)
        ok_label = self:t("Update now")
    elseif item.status == "installed" then
        header = string.format(self:t('Re-download "%s"?'), title)
        ok_label = self:t("Re-download")
    else
        header = string.format(self:t('Download "%s"?'), title)
        ok_label = self:t("Download now")
    end

    local lines = { header, "" }
    if summary ~= "" then
        lines[#lines + 1] = summary
    end
    if item.wordcount and item.wordcount > 0 then
        lines[#lines + 1] = string.format(self:t("%s: %s"), self:t("Entries"), tostring(item.wordcount))
    end
    if size_str ~= "" then
        lines[#lines + 1] = string.format(self:t("%s: %s"), self:t("Download size"), size_str)
    end
    if item.status == "update_available" and item.installed_version and item.installed_version ~= "" then
        lines[#lines + 1] = string.format(
            self:t("%s: %s → %s"),
            self:t("Data version"),
            item.installed_version,
            item.version or ""
        )
    elseif item.version and item.version ~= "" then
        lines[#lines + 1] = string.format(self:t("%s: %s"), self:t("Data version"), item.version)
    end
    if item.license and item.license ~= "" then
        lines[#lines + 1] = string.format(self:t("%s: %s"), self:t("License"), item.license)
    end
    local is_large_download = (tonumber(item.zip_size_bytes) or 0) >= (15 * 1024 * 1024)
    lines[#lines + 1] = ""
    if item.status == "update_available" then
        lines[#lines + 1] = self:t("Your existing dictionary is kept safely until the new version is verified.")
    else
        lines[#lines + 1] = self:t("Requires Wi-Fi to download. Works completely offline afterward.")
    end
    if is_large_download then
        lines[#lines + 1] = self:t("Large file: download and verification may take 1-2 minutes depending on Wi-Fi speed.")
    end

    if self:getNativePlatform() == "kobo" and type(item.kobo) == "table" then
        local kobo_status = self:getKoboNativeStatus()
        local is_active_kobo = kobo_status and kobo_status.installed
            and kobo_status.meta and kobo_status.meta.id == item.id
        local kobo_size = (item.kobo.zip_size_bytes and item.kobo.zip_size_bytes > 0)
            and self.dict_mgr.formatSize(item.kobo.zip_size_bytes) or ""
        local kobo_btn_text
        if is_active_kobo then
            kobo_btn_text = kobo_size ~= ""
                and string.format(self:t("Reinstall to Kobo native (%s)"), kobo_size)
                or self:t("Reinstall to Kobo native")
        else
            kobo_btn_text = kobo_size ~= ""
                and string.format(self:t("Set as Kobo native dictionary (%s)"), kobo_size)
                or self:t("Set as Kobo native dictionary")
        end

        local dlg
        local buttons = {
            { {
                text = table.concat(lines, "\n"),
                enabled = false,
                align = "left",
            } },
            { {
                text = ok_label .. " (KOReader)",
                callback = function()
                    UIManager:close(dlg)
                    self:startOfficialDictDownload(item, opts)
                end,
            } },
            { {
                text = kobo_btn_text,
                callback = function()
                    UIManager:close(dlg)
                    self:confirmInstallKoboNative(item, opts)
                end,
            } },
        }
        if is_active_kobo then
            buttons[#buttons + 1] = { {
                text = self:t("Remove Kobo native dictionary"),
                callback = function()
                    UIManager:close(dlg)
                    self:confirmRemoveKoboNative(opts)
                end,
            } }
        end
        buttons[#buttons + 1] = { {
            text = self:t("Cancel"),
            callback = function()
                UIManager:close(dlg)
                if opts.return_to_details then
                    self:openDictionaryPicker(true)
                else
                    self:openOfficialDownloads({ from_empty_home = opts.from_empty_home })
                end
            end,
        } }
        dlg = ButtonDialog:new{
            title = title,
            buttons = buttons,
        }
        UIManager:show(dlg)
        return
    end

    self:showConfirm{
        text = table.concat(lines, "\n"),
        ok_text = ok_label,
        cancel_text = self:t("Cancel"),
        ok_callback = function()
            self:startOfficialDictDownload(item, opts)
        end,
        cancel_callback = function()
            if opts.return_to_details then
                self:openDictionaryPicker(true)
            else
                self:openOfficialDownloads({ from_empty_home = opts.from_empty_home })
            end
        end,
    }
end

function ZhDictWindow:startOfficialDictDownload(item, opts)
    opts = opts or {}
    local locale = self:getActiveLocaleKey()
    local title = self.dict_mgr.localizedManifestField(item.title_i18n, locale, item.bookname)
    local size_str = (item.zip_size_bytes and item.zip_size_bytes > 0)
        and self.dict_mgr.formatSize(item.zip_size_bytes) or ""

    local function finishDownload(ok, res)
        if self.dict_mgr and self.dict_mgr.cleanupDownloadTmp then
            self.dict_mgr:cleanupDownloadTmp()
        end
        if not ok then
            self:showInfo(self:formatDownloadError(res), 4)
            if not opts.return_to_details then
                self:openOfficialDownloads({ from_empty_home = opts.from_empty_home })
            end
            return
        end

        if self.backend then
            if self.backend.clearCache then
                self.backend:clearCache()
            end
            self.backend:listDictionaries(true)
        end
        self:refreshKoreaderDictionaries()
        self._dictionary_scan_cache = nil
        self._builtin_dict_names = nil
        self:rebuildUI()

        local done_msg = string.format(self:t('"%s" is ready to use offline!'), title)
        self:showConfirm{
            text = done_msg,
            ok_text = self:t("Start searching"),
            cancel_text = self:t("Download more"),
            ok_callback = function()
                self.view_mode = "home"
                self:rebuildUI()
            end,
            cancel_callback = function()
                self:openOfficialDownloads({ from_empty_home = opts.from_empty_home })
            end,
        }
    end

    local function runDownload()
        local is_large = (tonumber(item.zip_size_bytes) or 0) >= (15 * 1024 * 1024)
        local step1_msg
        if size_str ~= "" then
            step1_msg = string.format(
                self:t('Step 1/3: Downloading "%s" (%s)...\nTap to cancel. Please keep Wi-Fi connected.'),
                title,
                size_str
            )
        else
            step1_msg = string.format(
                self:t('Step 1/3: Downloading "%s"...\nTap to cancel. Please keep Wi-Fi connected.'),
                title
            )
        end
        if is_large then
            step1_msg = step1_msg .. "\n"
                .. self:t("Large file: download and verification may take 1-2 minutes depending on Wi-Fi speed.")
        end

        local ok_trap, Trapper = pcall(require, "ui/trapper")
        local ok_info, InfoMessage = pcall(require, "ui/widget/infomessage")
        local can_trap = ok_trap and Trapper and type(Trapper.wrap) == "function"
            and type(Trapper.dismissableRunInSubprocess) == "function"
            and ok_info and InfoMessage
        local has_stages = self.dict_mgr
            and type(self.dict_mgr.prepareOfficialDownload) == "function"
            and type(self.dict_mgr.downloadOfficialArchive) == "function"
            and type(self.dict_mgr.verifyOfficialArchive) == "function"
            and type(self.dict_mgr.extractAndInstallOfficialArchive) == "function"

        if can_trap and has_stages then
            Trapper:wrap(function()
                local ok_prep, session = self.dict_mgr:prepareOfficialDownload(item)
                if not ok_prep then
                    finishDownload(false, session)
                    return
                end

                -- Gentle e-ink-friendly progress polling during Stage 1 download
                local poll_active = true
                local last_pct = -5
                local last_bytes = 0
                local total_bytes = tonumber(item.zip_size_bytes) or 0
                local ok_notif, Notification = pcall(require, "ui/widget/notification")
                local can_notify = ok_notif and Notification and type(Notification.notify) == "function"
                    and type(UIManager.scheduleIn) == "function"
                    and type(self.dict_mgr.getFileSize) == "function"
                local notify_source = (can_notify and Notification.SOURCE_ALWAYS_SHOW) or 0x8000
                local poll_fn
                poll_fn = function()
                    if not poll_active then
                        return
                    end
                    local cur = self.dict_mgr:getFileSize(session.zip_path) or 0
                    if cur > 0 then
                        if total_bytes > 0 then
                            local pct = math.min(99, math.floor((cur * 100) / total_bytes))
                            if pct >= last_pct + 10 and cur > last_bytes then
                                last_pct = pct
                                last_bytes = cur
                                pcall(Notification.notify, Notification, string.format(
                                    self:t("Downloading: %s / %s (%d%%)"),
                                    self.dict_mgr.formatSize(cur),
                                    self.dict_mgr.formatSize(total_bytes),
                                    pct
                                ), notify_source, true)
                            end
                        elseif cur >= last_bytes + (2 * 1024 * 1024) then
                            last_bytes = cur
                            pcall(Notification.notify, Notification, string.format(
                                self:t("Downloading: %s"),
                                self.dict_mgr.formatSize(cur)
                            ), notify_source, true)
                        end
                    end
                    if poll_active then
                        UIManager:scheduleIn(2.0, poll_fn)
                    end
                end
                if can_notify then
                    UIManager:scheduleIn(2.0, poll_fn)
                end

                local c1, p1 = runTrappedSubprocess(Trapper, InfoMessage, function()
                    local ok_dl, dl_res = self.dict_mgr:downloadOfficialArchive(session)
                    return { ok = ok_dl == true, res = dl_res }
                end, step1_msg)

                poll_active = false
                if type(UIManager.unschedule) == "function" then
                    pcall(UIManager.unschedule, UIManager, poll_fn)
                end

                if not c1 then
                    finishDownload(false, "cancelled")
                    return
                end
                if type(p1) ~= "table" or not p1.ok then
                    finishDownload(false, (type(p1) == "table" and p1.res) or "download_failed")
                    return
                end

                -- Stage 2: SHA-256 verification
                local step2_msg = string.format(
                    self:t('Step 2/3: Verifying "%s"...\nChecking file integrity (SHA-256).'),
                    title
                )
                local c2, p2 = runTrappedSubprocess(Trapper, InfoMessage, function()
                    local ok_v, v_err = self.dict_mgr:verifyOfficialArchive(session)
                    return { ok = ok_v == true, res = v_err }
                end, step2_msg)
                if not c2 then
                    finishDownload(false, "cancelled")
                    return
                end
                if type(p2) ~= "table" or not p2.ok then
                    finishDownload(false, (type(p2) == "table" and p2.res) or "checksum_mismatch")
                    return
                end

                -- Stage 3: Safe extraction & atomic swap
                local step3_msg = string.format(
                    self:t('Step 3/3: Installing "%s"...\nExtracting files, please wait.'),
                    title
                )
                local c3, p3 = runTrappedSubprocess(Trapper, InfoMessage, function()
                    local ok_i, i_res = self.dict_mgr:extractAndInstallOfficialArchive(session)
                    return { ok = ok_i == true, res = i_res }
                end, step3_msg)
                if not c3 then
                    finishDownload(false, "cancelled")
                elseif type(p3) == "table" then
                    finishDownload(p3.ok, p3.res)
                else
                    finishDownload(false, "install_failed")
                end
            end)
        elseif can_trap then
            Trapper:wrap(function()
                local completed, payload = runTrappedSubprocess(Trapper, InfoMessage, function()
                    local ok, res = self.dict_mgr:installOfficialDict(item)
                    return { ok = ok == true, res = res }
                end, step1_msg)
                if not completed then
                    finishDownload(false, "cancelled")
                elseif type(payload) == "table" then
                    finishDownload(payload.ok, payload.res)
                else
                    finishDownload(false, "download_failed")
                end
            end)
        else
            local ok, res = self.dict_mgr:installOfficialDict(item)
            finishDownload(ok, res)
        end
    end

    self:runWithNetwork(runDownload)
end

function ZhDictWindow:openCuratedDictConfirm(item)
    if type(item) ~= "table" then
        return
    end
    local dir_label = item.dir_tag and self:t(item.dir_tag) or ""
    local info_lines = {
        string.format(self:t('Download "%s"?'), item.name or ""),
        "",
    }
    if dir_label ~= "" then
        info_lines[#info_lines + 1] = dir_label
    end
    if item.entries and item.entries > 0 then
        info_lines[#info_lines + 1] = string.format(self:t("%s: %s"), self:t("Entries"), tostring(item.entries))
    end
    if item.license and item.license ~= "" then
        info_lines[#info_lines + 1] = string.format(self:t("%s: %s"), self:t("License"), item.license)
    end
    info_lines[#info_lines + 1] = ""
    local has_native_curated = self.dict_mgr
        and type(self.dict_mgr.prepareCuratedDownload) == "function"
        and type(self.dict_mgr.downloadCuratedArchive) == "function"
        and type(self.dict_mgr.extractAndInstallCuratedArchive) == "function"
    if has_native_curated then
        info_lines[#info_lines + 1] = self:t("Requires Wi-Fi to download. Works completely offline afterward.")
    else
        info_lines[#info_lines + 1] = self:t("Downloads via KOReader into koreader/data/dict/ (Wi-Fi required). After downloading, tap Refresh in Manage Dictionaries.")
    end

    self:showConfirm{
        text = table.concat(info_lines, "\n"),
        ok_text = self:t("Download"),
        cancel_text = self:t("Cancel"),
        ok_callback = function()
            self:startCuratedDictDownload(item)
        end,
    }
end

function ZhDictWindow:startCuratedDictDownload(item)
    if type(item) ~= "table" or type(item.raw) ~= "table" then
        return
    end
    local title = item.name or item.raw.name or ""

    local function finishDownload(ok, res)
        if self.dict_mgr and self.dict_mgr.cleanupDownloadTmp then
            self.dict_mgr:cleanupDownloadTmp()
        end
        if not ok then
            self:showInfo(self:formatDownloadError(res), 4)
            return
        end
        self:rememberCatalogAlias(item.raw, res)
        if self.backend then
            if self.backend.clearCache then
                self.backend:clearCache()
            end
            self.backend:listDictionaries(true)
        end
        self:refreshKoreaderDictionaries()
        self._dictionary_scan_cache = nil
        self._builtin_dict_names = nil
        self:rebuildUI()

        self:showConfirm{
            text = string.format(self:t('"%s" is ready to use offline!'), title),
            ok_text = self:t("Start searching"),
            cancel_text = self:t("Download more"),
            ok_callback = function()
                self.view_mode = "home"
                self:rebuildUI()
            end,
            cancel_callback = function()
                self:openCuratedDownloads(self.dict_mgr_curated_cat, self.dict_mgr_curated_page)
            end,
        }
    end

    local function startDownload()
        self:rememberCatalogAlias(item.raw)

        local ok_trap, Trapper = pcall(require, "ui/trapper")
        local ok_info, InfoMessage = pcall(require, "ui/widget/infomessage")
        local can_trap = ok_trap and Trapper and type(Trapper.wrap) == "function"
            and type(Trapper.dismissableRunInSubprocess) == "function"
            and ok_info and InfoMessage
        local has_native = self.dict_mgr
            and type(self.dict_mgr.prepareCuratedDownload) == "function"
            and type(self.dict_mgr.downloadCuratedArchive) == "function"
            and type(self.dict_mgr.extractAndInstallCuratedArchive) == "function"

        if can_trap and has_native then
            Trapper:wrap(function()
                local ok_prep, session = self.dict_mgr:prepareCuratedDownload(item.raw)
                if not ok_prep then
                    finishDownload(false, session)
                    return
                end

                local poll_active = true
                local last_pct = -5
                local last_bytes = 0
                local ok_notif, Notification = pcall(require, "ui/widget/notification")
                local can_notify = ok_notif and Notification and type(Notification.notify) == "function"
                    and type(UIManager.scheduleIn) == "function"
                    and type(self.dict_mgr.getFileSize) == "function"
                local notify_source = (can_notify and Notification.SOURCE_ALWAYS_SHOW) or 0x8000
                local poll_fn
                poll_fn = function()
                    if not poll_active then
                        return
                    end
                    local cur = self.dict_mgr:getFileSize(session.archive_path) or 0
                    local total_bytes = (type(self.dict_mgr.readNumberFile) == "function")
                        and (self.dict_mgr:readNumberFile(session.total_size_path) or 0) or 0
                    if cur > 0 then
                        if total_bytes > 0 then
                            local pct = math.min(99, math.floor((cur * 100) / total_bytes))
                            if pct >= last_pct + 10 and cur > last_bytes then
                                last_pct = pct
                                last_bytes = cur
                                pcall(Notification.notify, Notification, string.format(
                                    self:t("Downloading: %s / %s (%d%%)"),
                                    self.dict_mgr.formatSize(cur),
                                    self.dict_mgr.formatSize(total_bytes),
                                    pct
                                ), notify_source, true)
                            end
                        elseif cur >= last_bytes + (2 * 1024 * 1024) then
                            last_bytes = cur
                            pcall(Notification.notify, Notification, string.format(
                                self:t("Downloading: %s"),
                                self.dict_mgr.formatSize(cur)
                            ), notify_source, true)
                        end
                    end
                    if poll_active then
                        UIManager:scheduleIn(2.0, poll_fn)
                    end
                end
                if can_notify then
                    UIManager:scheduleIn(2.0, poll_fn)
                end

                local step1_msg = string.format(
                    self:t('Step 1/2: Downloading "%s"...\nTap to cancel. Please keep Wi-Fi connected.'),
                    title
                )
                local c1, p1 = runTrappedSubprocess(Trapper, InfoMessage, function()
                    local ok_dl, dl_res = self.dict_mgr:downloadCuratedArchive(session)
                    return { ok = ok_dl == true, res = dl_res }
                end, step1_msg)

                poll_active = false
                if type(UIManager.unschedule) == "function" then
                    pcall(UIManager.unschedule, UIManager, poll_fn)
                end

                if not c1 then
                    finishDownload(false, "cancelled")
                    return
                end
                if type(p1) ~= "table" or not p1.ok then
                    finishDownload(false, (type(p1) == "table" and p1.res) or "download_failed")
                    return
                end

                local step2_msg = string.format(
                    self:t('Step 2/2: Installing "%s"...\nExtracting files, please wait.'),
                    title
                )
                local c2, p2 = runTrappedSubprocess(Trapper, InfoMessage, function()
                    local ok_i, i_res = self.dict_mgr:extractAndInstallCuratedArchive(session)
                    return { ok = ok_i == true, res = i_res }
                end, step2_msg)
                if not c2 then
                    finishDownload(false, "cancelled")
                elseif type(p2) == "table" then
                    finishDownload(p2.ok, p2.res)
                else
                    finishDownload(false, "install_failed")
                end
            end)
            return
        end

        local ok, err = self.dict_mgr.downloadCatalogDict(self.reader_dictionary, item.raw)
        if not ok then
            if err == "downloader_unavailable" then
                self:showInfo(self:t("KOReader downloader is unavailable in this view."), 4)
            else
                self:showInfo(string.format(self:t("Operation failed: %s"), tostring(err)), 4)
            end
        end
    end

    self:runWithNetwork(startDownload)
end

function ZhDictWindow:openCuratedDownloads(category, page)
    self:closeInlineKeyboard()
    if not self.dict_mgr or not self.dict_mgr.loadCuratedCatalog then
        self:showInfo(self:t("Catalog unavailable on this KOReader build."), 4)
        self:openDictionaryPicker()
        return
    end
    local cur_cat = (type(category) == "string" and category ~= "")
        and category or self:defaultCuratedCategory()
    local _, available = self.dict_mgr.loadCuratedCatalog(cur_cat, self.curated_catalog_override)
    if not available then
        self:showInfo(self:t("Catalog unavailable on this KOReader build."), 4)
        self:openDictionaryPicker()
        return
    end

    if self.view_mode ~= "dict_mgr" then
        self.dict_mgr_return_view = (self.view_mode == "result" and self.current_query) and "result" or "home"
    end
    self.view_mode = "dict_mgr"
    self.dict_mgr_tab = "curated"
    self.dict_mgr_curated_cat = cur_cat
    self.dict_mgr_curated_page = math.max(1, tonumber(page) or 1)
    self:rebuildUI()
end

function ZhDictWindow:openDeleteDictionaryMenu()
    if not self.dict_mgr then
        return
    end
    local scanned = self.dict_mgr:scan()
    local deletable = {}
    for i = 1, #scanned do
        local entry = scanned[i]
        if entry.deletable and not entry.is_builtin then
            deletable[#deletable + 1] = entry
        end
    end
    if #deletable == 0 then
        self:showInfo(self:t("No deletable external dictionaries found."), 3)
        self:openDictionaryPicker()
        return
    end

    local rows = {
        {
            {
                text = self:t("Tap a dictionary to delete it:"),
                enabled = false,
                font_size = math.min(self:getFontSizes().banner_px, 18),
            },
        },
    }
    local dlg
    for i = 1, #deletable do
        local entry = deletable[i]
        local tag = (entry.source == "copied_moedict") and self:t("KOReader copy") or "KOReader"
        local size_label = self.dict_mgr.formatSize(entry.size_bytes)
        if size_label ~= "" then
            tag = tag .. " · " .. size_label
        end
        rows[#rows + 1] = {
            {
                text = string.format(self:t("%s (%s)"), entry.name or "", tag),
                align = "left",
                callback = function()
                    UIManager:close(dlg)
                    self:confirmDeleteDictionary(entry)
                end,
            },
        }
    end
    dlg = ButtonDialog:new{
        title = self:t("Delete dictionary"),
        buttons = rows,
    }
    UIManager:show(dlg)
end

function ZhDictWindow:toggleDictionary(dict_name)
    local updated = {}
    for key, value in pairs(self.get_options().disabled_dicts or {}) do
        if value then
            updated[key] = true
        end
    end
    if updated[dict_name] then
        updated[dict_name] = nil
    else
        updated[dict_name] = true
        if self.get_options().active_dict == dict_name then
            self.set_option("active_dict", nil)
        end
    end
    self.set_option("disabled_dicts", updated)
    if self.current_query then
        self:performLookup(self.current_query, self.last_exact, { push_stack = false })
    end
end

function ZhDictWindow:openDictionaryDetails(dict_name, builtin_entry, external_entry, disabled)
    local details
    local display_name = self:catalogAliasFor(dict_name) or self:displayDictionaryName(dict_name)
    disabled = disabled or self.get_options().disabled_dicts or {}
    local is_on = not disabled[dict_name]
    local detail = {
        display_name,
        "",
        (is_on and self:t("In use")) or self:t("Paused"),
    }
    local entry = builtin_entry or external_entry
    local native_platform = self:getNativePlatform()
    local android_target = (native_platform == "android") and self:getAndroidNativeTarget() or nil
    local has_android_native = (android_target and android_target.dir and entry
        and self.dict_mgr.hasNativeAndroidExport
        and self.dict_mgr:hasNativeAndroidExport(entry, android_target.dir)) or false
    if entry then
        if entry.wordcount then
            detail[#detail + 1] = self.dict_mgr.formatEntryCount(entry.wordcount) .. self:t(" entries")
        end
        if entry.size_bytes then
            detail[#detail + 1] = self:t("Size") .. "："
                .. self.dict_mgr.formatSize(entry.size_bytes)
        end
        detail[#detail + 1] = (builtin_entry and self:t("Built-in"))
            or self:t("KOReader")
        if has_android_native then
            detail[#detail + 1] = string.format(
                self:t("Native reader: Exported (%s)"),
                self:androidPresetLabel(android_target.preset)
            )
        end
    end
    local buttons = {
        { {
            text = table.concat(detail, "\n"),
            enabled = false,
            align = "left",
        } },
        { {
            text = is_on and self:t("Pause dictionary") or self:t("Use dictionary"),
            callback = function()
                UIManager:close(details)
                self:toggleDictionary(dict_name)
                self:openDictionaryPicker(true)
            end,
        } },
    }
    if native_platform == "android" and entry and android_target then
        buttons[#buttons + 1] = { {
            text = has_android_native
                and self:t("Update reader native copy")
                or self:t("Export to reader native dictionary"),
            callback = function()
                UIManager:close(details)
                self:confirmExportToNativeAndroid(entry)
            end,
        } }
        if has_android_native then
            buttons[#buttons + 1] = { {
                text = self:t("Remove reader native copy"),
                callback = function()
                    UIManager:close(details)
                    self:confirmRemoveNativeAndroid(entry)
                end,
            } }
        end
    end
    if builtin_entry then
        local copied = self.dict_mgr.hasCopiedBundled
            and self.dict_mgr:hasCopiedBundled(builtin_entry)
        buttons[#buttons + 1] = { {
            text = copied
                and string.format(self:t('Remove KOReader copy of "%s"'), builtin_entry.name)
                or self:t("Add to KOReader"),
            callback = function()
                UIManager:close(details)
                if copied then
                    self:confirmRemoveCopiedBundledDictionary(builtin_entry)
                else
                    self:confirmCopyBundledDictionary(builtin_entry)
                end
            end,
        } }
    elseif external_entry then
        local cached_update = self.dict_mgr and self.dict_mgr.findCachedUpdateForEntry
            and self.dict_mgr:findCachedUpdateForEntry(external_entry) or nil
        if cached_update then
            buttons[#buttons + 1] = { {
                text = string.format(self:t("Update dictionary (%s)"), cached_update.version or ""),
                callback = function()
                    UIManager:close(details)
                    self:openOfficialDictConfirm(cached_update, { return_to_details = true })
                end,
            } }
        end
        buttons[#buttons + 1] = { {
            text = self:t("Delete external dictionary"),
            callback = function()
                UIManager:close(details)
                self:confirmDeleteDictionary(external_entry)
            end,
        } }
    end
    buttons[#buttons + 1] = { {
        text = self:t("Back"),
        callback = function()
            UIManager:close(details)
            self:openDictionaryPicker(true)
        end,
    } }
    details = ButtonDialog:new{
        title = display_name,
        buttons = buttons,
    }
    UIManager:show(details)
end

function ZhDictWindow:openDictionaryPicker(skip_refresh)
    self:closeInlineKeyboard()
    if not skip_refresh then
        self._builtin_dict_names = nil
        self._dictionary_scan_cache = nil
    end
    if self.view_mode ~= "dict_mgr" then
        self.dict_mgr_return_view = (self.view_mode == "result" and self.current_query) and "result" or "home"
        self.dict_mgr_page = 1
    end
    self.view_mode = "dict_mgr"
    self.dict_mgr_tab = "installed"
    self:rebuildUI()
end

function ZhDictWindow:openDictionaryMoreMenu(deletable_entries, disabled)
    local dialog
    local rows = {
        { {
            text = self:t("Refresh dictionary list"),
            callback = function()
                UIManager:close(dialog)
                self.backend:listDictionaries(true)
                self:refreshKoreaderDictionaries()
                self:openDictionaryPicker()
            end,
        } },
        { {
            text = self:t("Enable all dictionaries"),
            enabled = countDisabledDicts(disabled) > 0,
            callback = function()
                UIManager:close(dialog)
                self.set_option("disabled_dicts", {})
                self:openDictionaryPicker(true)
            end,
        } },
    }
    local native_platform = self:getNativePlatform()
    if native_platform == "android" then
        rows[#rows + 1] = { {
            text = self:t("Native reader dictionary settings"),
            callback = function()
                UIManager:close(dialog)
                self:openAndroidNativeSettingsDialog()
            end,
        } }
    elseif native_platform == "kobo" then
        rows[#rows + 1] = { {
            text = self:t("Kobo native dictionary settings"),
            callback = function()
                UIManager:close(dialog)
                self:openKoboNativeSettingsDialog()
            end,
        } }
    end
    rows[#rows + 1] = { {
        text = self:t("Data and license"),
        callback = function()
            UIManager:close(dialog)
            self:openDataLicensePage()
        end,
    } }
    if #deletable_entries > 0 then
        rows[#rows + 1] = { {
            text = self:t("Delete external dictionary"),
            callback = function()
                UIManager:close(dialog)
                self:openDeleteDictionaryMenu()
            end,
        } }
    end
    dialog = ButtonDialog:new{
        title = self:t("More"),
        buttons = rows,
    }
    UIManager:show(dialog)
end

function ZhDictWindow:openDataLicensePage()
    local ok, TextViewer = pcall(require, "ui/widget/textviewer")
    if not ok or not TextViewer then
        self:showInfo(self:t("Data and license"), 3)
        return
    end
    local body = table.concat({
        "教育部國語辭典資料與授權",
        "",
        "官方索引更新：2026-10-1（民國 115-10-1）",
        "資料版本與出版期次是不同概念。",
        "",
        "教育部重編國語辭典修訂本（萌典）",
        "資料版：2015_20260929",
        "版次：臺灣學術網路第六版（中華民國 110 年 11 月）",
        "規模：約 161,182 字頭",
        "",
        "國語辭典簡編本",
        "資料版：2014_20260929",
        "版次：臺灣學術網路第三版（中華民國 110 年 11 月）",
        "規模：約 44,445 字頭",
        "",
        "國語小字典",
        "資料版：2019_20260929",
        "版次：臺灣學術網路第四版（中華民國 110 年 7 月）",
        "規模：約 4,311 字頭",
        "",
        "成語典",
        "資料版：2020_20260929",
        "規模：5,489 條成語",
        "",
        "授權",
        "創用 CC 姓名標示－禁止改作 臺灣 3.0",
        "授權標示：CC BY-ND 3.0 TW",
        "條目資料不得改寫、刪節、轉簡體或重新標成 GPL。",
        "程式碼採 GPL，不代表教育部字典資料採同一授權。",
        "",
        "官方資料索引",
        "https://language.moe.gov.tw/001/Upload/Files/site_content/M0001/respub/index.html",
    }, "\n")
    local viewer
    viewer = TextViewer:new{
        title = self:t("Data and license"),
        text = body,
        width = math.floor(Screen:getWidth() * 0.92),
        height = math.floor(Screen:getHeight() * 0.86),
        show_menu = false,
        buttons_table = {
            { {
                text = self:t("Back"),
                callback = function()
                    if viewer.onClose then
                        viewer:onClose()
                    else
                        UIManager:close(viewer)
                    end
                    self:openDictionaryPicker(true)
                end,
            } },
        },
    }
    UIManager:show(viewer)
end

function ZhDictWindow:uiLangLabel(code)
    if code == "zh_TW" then
        return "繁體中文"
    elseif code == "zh_CN" then
        return "简体中文"
    elseif code == "en" then
        return "English"
    elseif code == "ja" then
        return "日本語"
    elseif code == "ko" then
        return "한국어"
    end
    return self:t("Follow KOReader")
end

function ZhDictWindow:openLanguagePicker()
    self:closeInlineKeyboard()
    local opts = self.get_options()
    local current = opts.ui_lang or "auto"
    local sizes = self:getFontSizes()
    local btn_fs = math.min(sizes.ui_px, 21)
    local picker
    local choices = {
        { code = "auto", label = self:t("Follow KOReader") },
        { code = "zh_TW", label = "繁體中文" },
        { code = "zh_CN", label = "简体中文" },
        { code = "en", label = "English" },
        { code = "ja", label = "日本語" },
        { code = "ko", label = "한국어" },
    }
    local rows = {}
    for i = 1, #choices do
        local c = choices[i]
        local prefix = (current == c.code) and "✓ " or "   "
        rows[#rows + 1] = {
            {
                text = prefix .. c.label,
                align = "left",
                font_size = btn_fs,
                callback = function()
                    UIManager:close(picker)
                    self.set_option("ui_lang", c.code)
                    self:rebuildUI()
                    self:openSettingsMenu()
                end,
            },
        }
    end
    rows[#rows + 1] = {
        {
            text = self:t("Close"),
            font_size = btn_fs,
            callback = function()
                UIManager:close(picker)
                self:openSettingsMenu()
            end,
        },
    }
    applyButtonStyle(rows, btn_fs, self:getUiFaceName())
    picker = ButtonDialog:new{
        title = self:t("UI language"),
        buttons = rows,
    }
    UIManager:show(picker)
end

function ZhDictWindow:openSettingsMenu(tab)
    self:closeInlineKeyboard()
    if self.view_mode ~= "settings" then
        if self.view_mode == "result" and self.current_query then
            self.settings_return_view = "result"
        elseif self.view_mode == "dict_mgr" then
            self.settings_return_view = "dict_mgr"
        else
            self.settings_return_view = "home"
        end
    end
    if tab == "appearance" or tab == "chinese" then
        self.settings_tab = tab
    elseif self.view_mode ~= "settings" then
        self.settings_tab = "appearance"
    end
    self.view_mode = "settings"
    self:rebuildUI()
end

function ZhDictWindow:openResultJumpMenu()
    if #self.results <= 1 then
        return
    end
    self:closeInlineKeyboard()
    local rows = {}
    local dialog
    local limit = math.min(#self.results, 20)
    for i = 1, limit do
        local item = self.results[i]
        local marker = (i == self.result_index) and "▸ " or ""
        local label = marker .. string.format("%d. %s — %s", i, item.word or "", item.dict or "")
        rows[#rows + 1] = {
            {
                text = label,
                align = "left",
                callback = function()
                    UIManager:close(dialog)
                    self.result_index = i
                    self:rebuildUI()
                end,
            },
        }
    end
    rows[#rows + 1] = {
        {
            text = self:t("Try another dict"),
            callback = function()
                UIManager:close(dialog)
                self.view_mode = "dicts"
                self:rebuildUI()
            end,
        },
        {
            text = self:t("Close"),
            callback = function()
                UIManager:close(dialog)
            end,
        },
    }
    dialog = ButtonDialog:new{
        title = self:t("Select entry"),
        buttons = rows,
    }
    UIManager:show(dialog)
end

function ZhDictWindow:isProtectedScriptDict(dict_name)
    if type(dict_name) ~= "string" or dict_name == "" then
        return false
    end
    local lower = dict_name:lower()
    if lower:find("moedict", 1, true)
        or dict_name:find("萌典", 1, true)
        or dict_name:find("重編國語辭典", 1, true) then
        return true
    end
    if self.dict_mgr and self.dict_mgr.scan then
        if self._builtin_dict_names == nil then
            local map = {}
            local ok, scanned = pcall(function() return self:getScannedDicts() end)
            if ok and type(scanned) == "table" then
                for i = 1, #scanned do
                    if scanned[i].is_builtin and scanned[i].name then
                        map[scanned[i].name] = true
                    end
                end
            end
            self._builtin_dict_names = map
        end
        if self._builtin_dict_names[dict_name] then
            return true
        end
    end
    return false
end

function ZhDictWindow:buildResultBody(content_w, body_h)
    local sizes = self:getFontSizes()
    if #self.results > 0 then
        local entry = self.results[self.result_index]
        local base_px = sizes.def_px
        local font_size = Screen:scaleBySize(base_px)
        local opts = self.get_options()
        local display_script = opts.display_script or "raw"
        local should_convert = (display_script == "trad" or display_script == "simp")
            and self.converter and self.converter.convertHtmlText
            and not self:isProtectedScriptDict(entry.dict)
        local html_body = self.backend.formatEntryHtml(entry, self.current_query, self.result_index, #self.results)
        if should_convert then
            html_body = self.converter:convertHtmlText(html_body, display_script)
        end
        local css = self.backend.DEFAULT_CSS
        local res_dir = nil
        if self.fonts and self.fonts.buildBodyCss then
            local body_font = opts.body_font or ""
            local c_css = self._body_css_cache
            if c_css and c_css.font == body_font and c_css.base == self.backend.DEFAULT_CSS then
                css, res_dir = c_css.css, c_css.res_dir
            else
                css, res_dir = self.fonts.buildBodyCss(self.backend.DEFAULT_CSS, opts.body_font)
                self._body_css_cache = {
                    font = body_font,
                    base = self.backend.DEFAULT_CSS,
                    css = css,
                    res_dir = res_dir,
                }
            end
        end

        local ok, html_widget = pcall(function()
            return ScrollHtmlWidget:new{
                html_body = html_body,
                html_resource_directory = res_dir,
                css = css,
                default_font_size = font_size,
                width = content_w,
                height = body_h,
                dialog = self,
                highlight_text_selection = true,
                html_link_tapped_callback = function(link)
                    self:onHtmlLinkTapped(link)
                end,
            }
        end)

        if ok and html_widget then
            self.scroll_widget = html_widget
            return html_widget
        end

        local plain = self.backend.formatEntryPlainText(entry, self.current_query, self.result_index, #self.results)
        if should_convert and self.converter.convertText then
            plain = self.converter:convertText(plain, display_script)
        end
        local body_face_name = self:getValidatedFontPath("body_font") or "cfont"
        local text_widget = ScrollTextWidget:new{
            text = plain,
            face = Font:getFace(body_face_name, base_px),
            width = content_w,
            height = body_h,
            dialog = self,
        }
        self.scroll_widget = text_widget
        return text_widget
    end

    local lines = {}
    if self.last_error == "no_dict_dirs" then
        lines[#lines + 1] = self:t("No StarDict dictionaries found in data/dict.")
    elseif self.last_error == "all_dicts_disabled" then
        lines[#lines + 1] = self:t("All dictionaries are disabled.")
    elseif self.last_error == "no_results" then
        if self.current_query and self.current_query ~= "" then
            lines[#lines + 1] = string.format(self:t('No match in "%s" for "%s"'), self:activeDictLabel(), self.current_query)
        else
            lines[#lines + 1] = self:t("No match found in this dictionary")
        end
    elseif self.last_error == "lookup_error" then
        lines[#lines + 1] = self:t("Lookup crashed. Please rescan dictionaries and try again.")
        lines[#lines + 1] = self:t("If it repeats, copy the KOReader crash log for diagnosis.")
    elseif self.last_error and self.last_error ~= "" then
        lines[#lines + 1] = self:t("Failed to run sdcv lookup.")
        lines[#lines + 1] = tostring(self.last_error)
    elseif self.last_exact then
        if self.current_query and self.current_query ~= "" then
            lines[#lines + 1] = string.format(self:t('No match in "%s" for "%s"'), self:activeDictLabel(), self.current_query)
        else
            lines[#lines + 1] = self:t("No match found in this dictionary")
        end
    else
        lines[#lines + 1] = self:t("No fuzzy match found")
    end

    if #self.searched_words > 0 then
        lines[#lines + 1] = ""
        lines[#lines + 1] = string.format(self:t("%s: %s"), self:t("We also tried"), table.concat(self.searched_words, " / "))
    end

    if self.last_exact
        and (not self.last_error or self.last_error == "no_results") then
        lines[#lines + 1] = ""
        lines[#lines + 1] = self:t("Tap Search again for similar words, or try another dictionary.")
    end

    local box = TextBoxWidget:new{
        text = table.concat(lines, "\n"),
        face = self:getUiFace(sizes.ui_px),
        width = math.max(100, content_w - Screen:scaleBySize(20)),
        alignment = "center",
    }
    return CenterContainer:new{
        dimen = Geom:new{ w = content_w, h = body_h },
        box,
    }
end

function ZhDictWindow:listRowsPerPage(body_h)
    local sizes = self:getFontSizes()
    local row_h = Screen:scaleBySize(sizes.row_h)
    local per_page = math.floor(body_h / row_h)
    if per_page < 4 then per_page = 4 end
    if per_page > 12 then per_page = 12 end
    return per_page
end

function ZhDictWindow:historyPerPage(body_h)
    return self:listRowsPerPage(body_h)
end

function ZhDictWindow:buildDictEntries()
    local installed = self.backend:listDictionaries()
    if #installed == 0 then
        return {}
    end
    local entries = {
        { label = self:t("All dictionaries"), dict_name = nil },
    }
    local ordered = {}
    for i = 1, #installed do
        ordered[#ordered + 1] = installed[i]
    end
    table.sort(ordered, function(a, b)
        local pa = self:bundledDictionaryPriority(a)
        local pb = self:bundledDictionaryPriority(b)
        if pa ~= pb then
            return pa < pb
        end
        local la = self:catalogAliasFor(a) or self:displayDictionaryName(a)
        local lb = self:catalogAliasFor(b) or self:displayDictionaryName(b)
        return la:lower() < lb:lower()
    end)
    for i = 1, #ordered do
        entries[#entries + 1] = {
            label = self:catalogAliasFor(ordered[i]) or self:displayDictionaryName(ordered[i]),
            dict_name = ordered[i],
        }
    end
    return entries
end

function ZhDictWindow:buildBanner(content_w, text)
    local sizes = self:getFontSizes()
    local pad_x = Screen:scaleBySize(10)
    local pad_y = Screen:scaleBySize(8)
    local label = TextBoxWidget:new{
        text = text,
        face = self:getUiFace(sizes.banner_px),
        width = math.max(100, content_w - pad_x * 2),
        alignment = "left",
    }
    return FrameContainer:new{
        width = content_w,
        bordersize = 0,
        padding_top = pad_y,
        padding_bottom = Screen:scaleBySize(4),
        padding_left = pad_x,
        padding_right = pad_x,
        margin = 0,
        background = Blitbuffer.COLOR_WHITE,
        label,
    }
end

function ZhDictWindow:buildSectionHeader(content_w, title_text, subtitle_text)
    local sizes = self:getFontSizes()
    local pad_x = Screen:scaleBySize(14)
    local inner_w = math.max(100, content_w - pad_x * 2)
    local title_box = TextBoxWidget:new{
        text = title_text,
        face = self:getUiFace(math.min(sizes.ui_px + 2, 28)),
        bold = true,
        width = inner_w,
        alignment = "left",
    }
    local sub_box = TextBoxWidget:new{
        text = subtitle_text,
        face = self:getUiFace(sizes.banner_px),
        fgcolor = COLOR_TEXT_MUTED,
        width = inner_w,
        alignment = "left",
    }
    return FrameContainer:new{
        width = content_w,
        bordersize = 0,
        padding_top = Screen:scaleBySize(12),
        padding_bottom = Screen:scaleBySize(8),
        padding_left = pad_x,
        padding_right = pad_x,
        margin = 0,
        background = Blitbuffer.COLOR_WHITE,
        VerticalGroup:new{
            align = "left",
            title_box,
            VerticalSpan:new{ width = Screen:scaleBySize(4) },
            sub_box,
        },
    }
end

function ZhDictWindow:buildTagChips(words, max_w, sizes, ui_face_name)
    local chip_fs = math.max(15, sizes.banner_px)
    local gap_x = Screen:scaleBySize(10)
    local gap_y = Screen:scaleBySize(10)
    local max_per_row = 3
    local chip_pad_h = Screen:scaleBySize(12)
    local chip_border = Screen:scaleBySize(1)
    local max_chip_text_w = math.max(Screen:scaleBySize(60), max_w - (chip_pad_h + chip_border) * 2 - Screen:scaleBySize(8))

    local chip_entries = {}
    for i = 1, #words do
        local word = words[i]
        local chip_btn = Button:new{
            text = truncateUtf8(word, 10),
            text_font_face = ui_face_name,
            text_font_size = chip_fs,
            max_width = max_chip_text_w,
            bordersize = 0,
            padding_v = Screen:scaleBySize(5),
            padding_h = Screen:scaleBySize(2),
            margin = 0,
            show_parent = self,
            callback = function()
                self:closeInlineKeyboard()
                self:performLookup(word, true)
            end,
        }
        local chip_frame = FrameContainer:new{
            radius = Screen:scaleBySize(12),
            bordersize = chip_border,
            color = Blitbuffer.COLOR_GRAY,
            background = Blitbuffer.COLOR_WHITE,
            padding_top = Screen:scaleBySize(3),
            padding_bottom = Screen:scaleBySize(3),
            padding_left = chip_pad_h,
            padding_right = chip_pad_h,
            margin = 0,
            makeButtonTransparent(chip_btn),
        }
        local sz = chip_frame.getSize and chip_frame:getSize() or nil
        local cw = (type(sz) == "table" and tonumber(sz.w)) or Screen:scaleBySize(90)
        local ch = (type(sz) == "table" and tonumber(sz.h)) or (chip_fs + Screen:scaleBySize(20))
        chip_entries[#chip_entries + 1] = {
            widget = chip_frame,
            w = cw,
            h = ch,
        }
    end

    local rows = { align = "center" }
    local row_stats = {}
    local idx = 1
    while idx <= #chip_entries do
        local row_items = { align = "center" }
        local count_in_row = 0
        local row_w = 0
        local row_h = Screen:scaleBySize(38)

        while idx <= #chip_entries and count_in_row < max_per_row do
            local entry = chip_entries[idx]
            local needed = (count_in_row > 0) and (gap_x + entry.w) or entry.w
            if count_in_row > 0 and (row_w + needed) > max_w then
                break
            end
            if count_in_row > 0 then
                row_items[#row_items + 1] = HorizontalSpan:new{ width = gap_x }
            end
            row_items[#row_items + 1] = entry.widget
            row_w = row_w + needed
            if entry.h > row_h then
                row_h = entry.h
            end
            count_in_row = count_in_row + 1
            idx = idx + 1
        end

        if #row_stats > 0 then
            rows[#rows + 1] = VerticalSpan:new{ width = gap_y }
        end
        row_stats[#row_stats + 1] = {
            count = count_in_row,
            width = row_w,
            height = row_h,
        }
        rows[#rows + 1] = CenterContainer:new{
            dimen = Geom:new{ w = max_w, h = row_h },
            HorizontalGroup:new(row_items),
        }
    end
    self.last_chip_rows = row_stats
    return VerticalGroup:new(rows)
end

function ZhDictWindow:buildHomeBody(content_w, body_h)
    local sizes = self:getFontSizes()
    local ui_face_name = self:getUiFaceName()
    local horizontal_margin = Screen:scaleBySize(12)
    local inner_w = math.max(100, math.min(content_w - horizontal_margin * 2,
        math.floor(content_w * 0.86)))
    local installed = self.backend and self.backend:listDictionaries() or {}
    local has_dicts = (#installed > 0)
    -- Keep search input high enough on compact e-ink screens (e.g. Kindle Basic)
    -- so the virtual keyboard never covers the search box when focused.
    local top_spacer_h
    local emblem_size
    local title_gap
    if has_dicts then
        top_spacer_h = math.max(Screen:scaleBySize(14), math.min(Screen:scaleBySize(38), math.floor(body_h * 0.045)))
        emblem_size = Screen:scaleBySize(52)
        title_gap = Screen:scaleBySize(16)
    else
        top_spacer_h = math.max(Screen:scaleBySize(16), math.floor(body_h * 0.10))
        emblem_size = Screen:scaleBySize(64)
        title_gap = Screen:scaleBySize(22)
    end

    local emblem = self:buildEmblemWidget(emblem_size)
    local brand_title = TextBoxWidget:new{
        text = self:t("Pocket Dictionary"),
        face = self:getUiFace(math.min(sizes.def_px + 4, 34)),
        bold = true,
        width = inner_w,
        alignment = "center",
    }

    local items = {
        align = "center",
        VerticalSpan:new{ width = top_spacer_h },
    }
    if emblem then
        items[#items + 1] = emblem
        items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(8) }
    end
    items[#items + 1] = brand_title
    items[#items + 1] = VerticalSpan:new{ width = title_gap }

    if not has_dicts then
        self.welcome_quick_words = nil
        self.home_chips = {}
        local empty_text = self:t("No dictionaries yet. Download a free dictionary to start searching offline.")
        if self.dict_mgr and self.dict_mgr.hasBundledMoedict
            and self.dict_mgr:hasBundledMoedict() then
            empty_text = self:t("Bundled Moedict: 161k entries, with pronunciation, definitions, examples, synonyms and antonyms. Ready to use offline.")
        end
        local empty_msg = TextBoxWidget:new{
            text = empty_text,
            face = self:getUiFace(sizes.banner_px),
            fgcolor = COLOR_TEXT_MUTED,
            width = inner_w,
            alignment = "center",
        }
        items[#items + 1] = empty_msg
        items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(22) }

        local can_official_dl = self.dict_mgr and self.dict_mgr.fetchOfficialManifest ~= nil
        local is_zh = self:isChineseLocale()
        local primary_is_official = is_zh and can_official_dl
        local cta_w = math.max(Screen:scaleBySize(220), math.floor(inner_w * 0.88))
        local cta_icon_w = Screen:scaleBySize(22)
        local cta_gap = Screen:scaleBySize(10)
        local cta_border = Screen:scaleBySize(2)
        local cta_pad_h = Screen:scaleBySize(8)
        local cta_inner_w = math.max(80, cta_w - (cta_border + cta_pad_h) * 2)
        local cta_text_w = math.max(1, cta_inner_w - Screen:scaleBySize(16) - cta_icon_w - cta_gap)
        local primary_btn = makeButtonTransparent(Button:new{
            text = primary_is_official
                and self:t("Download official Chinese dictionaries")
                or self:t("Browse dictionaries"),
            text_font_face = ui_face_name,
            text_font_size = sizes.ui_px,
            text_font_bold = true,
            width = cta_inner_w,
            max_width = cta_text_w,
            bordersize = 0,
            padding_v = Screen:scaleBySize(12),
            padding_h = Screen:scaleBySize(8),
            margin = 0,
            show_parent = self,
            callback = function()
                if primary_is_official then
                    self:openOfficialDownloads({ from_empty_home = true })
                else
                    self:openCuratedDownloads(self:defaultCuratedCategory(), 1)
                end
            end,
        })
        if primary_btn.label_container and primary_btn.label_widget then
            local ok_ic, dl_icon = pcall(function()
                return IconWidget:new{
                    icon = "plus",
                    width = cta_icon_w,
                    height = cta_icon_w,
                    alpha = true,
                }
            end)
            if ok_ic and dl_icon then
                primary_btn.label_container[1] = HorizontalGroup:new{
                    align = "center",
                    dl_icon,
                    HorizontalSpan:new{ width = cta_gap },
                    primary_btn.label_widget,
                }
            end
        end
        local primary_card = FrameContainer:new{
            width = cta_w,
            radius = Screen:scaleBySize(16),
            bordersize = cta_border,
            color = Blitbuffer.COLOR_BLACK,
            background = Blitbuffer.COLOR_WHITE,
            padding_top = Screen:scaleBySize(4),
            padding_bottom = Screen:scaleBySize(4),
            padding_left = cta_pad_h,
            padding_right = cta_pad_h,
            margin = 0,
            primary_btn,
        }
        items[#items + 1] = primary_card
        items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(8) }
        items[#items + 1] = TextBoxWidget:new{
            text = primary_is_official
                and self:t("Free MOE dictionaries · works offline after download")
                or self:t("Free StarDict dictionaries · works offline after download"),
            face = self:getUiFace(math.max(14, sizes.banner_px - 2)),
            fgcolor = COLOR_TEXT_MUTED,
            width = inner_w,
            alignment = "center",
        }
        items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(20) }

        local pill_max_w = math.max(1, math.floor(inner_w * 0.42))
        local secondary_dl_label = primary_is_official and self:t("More Languages") or self:t("Chinese (MOE)")
        local secondary_dl_cb = function()
            if primary_is_official then
                self:openCuratedDownloads("all", 1)
            elseif can_official_dl then
                self:openOfficialDownloads({ from_empty_home = true })
            else
                self:openCuratedDownloads("all", 1)
            end
        end
        local more_langs_btn = FrameContainer:new{
            radius = Screen:scaleBySize(18),
            bordersize = Screen:scaleBySize(1),
            color = Blitbuffer.COLOR_DARK_GRAY,
            background = Blitbuffer.COLOR_WHITE,
            padding_top = Screen:scaleBySize(2),
            padding_bottom = Screen:scaleBySize(2),
            padding_left = Screen:scaleBySize(12),
            padding_right = Screen:scaleBySize(12),
            margin = 0,
            makeButtonTransparent(Button:new{
                text = secondary_dl_label,
                text_font_face = ui_face_name,
                text_font_size = sizes.ui_px,
                max_width = pill_max_w,
                bordersize = 0,
                padding_v = Screen:scaleBySize(8),
                padding_h = Screen:scaleBySize(4),
                margin = 0,
                show_parent = self,
                callback = secondary_dl_cb,
            }),
        }
        local guide_pill_btn = FrameContainer:new{
            radius = Screen:scaleBySize(18),
            bordersize = Screen:scaleBySize(1),
            color = Blitbuffer.COLOR_GRAY,
            background = Blitbuffer.COLOR_WHITE,
            padding_top = Screen:scaleBySize(2),
            padding_bottom = Screen:scaleBySize(2),
            padding_left = Screen:scaleBySize(12),
            padding_right = Screen:scaleBySize(12),
            margin = 0,
            makeButtonTransparent(Button:new{
                text = self:t("Import guide"),
                text_font_face = ui_face_name,
                text_font_size = sizes.ui_px,
                max_width = pill_max_w,
                bordersize = 0,
                padding_v = Screen:scaleBySize(8),
                padding_h = Screen:scaleBySize(4),
                margin = 0,
                show_parent = self,
                callback = function()
                    self:openDictGuide()
                end,
            }),
        }
        items[#items + 1] = CenterContainer:new{
            dimen = Geom:new{ w = inner_w, h = Screen:scaleBySize(48) },
            HorizontalGroup:new{
                align = "center",
                more_langs_btn,
                HorizontalSpan:new{ width = Screen:scaleBySize(10) },
                guide_pill_btn,
            },
        }
        items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(10) }
        items[#items + 1] = Button:new{
            text = self:t("Refresh"),
            text_font_face = ui_face_name,
            text_font_size = math.min(sizes.banner_px, 19),
            bordersize = 0,
            padding_v = Screen:scaleBySize(6),
            padding_h = Screen:scaleBySize(12),
            margin = 0,
            show_parent = self,
            callback = function()
                self.backend:listDictionaries(true)
                self:refreshKoreaderDictionaries()
                self:rebuildUI()
            end,
        }
    else
        local search_pill = self:buildInlineSearchPill(inner_w, sizes, ui_face_name, "", 24)
        items[#items + 1] = search_pill
        items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(10) }

        local dict_switch = FrameContainer:new{
            radius = Screen:scaleBySize(16),
            bordersize = Screen:scaleBySize(1),
            color = Blitbuffer.COLOR_GRAY,
            background = Blitbuffer.COLOR_WHITE,
            padding_top = Screen:scaleBySize(2),
            padding_bottom = Screen:scaleBySize(2),
            padding_left = Screen:scaleBySize(8),
            padding_right = Screen:scaleBySize(8),
            margin = 0,
            makeButtonTransparent(Button:new{
                text = string.format(self:t("%s: %s"), self:t("Current"), self:activeDictLabel()) .. " ▾",
                text_font_face = ui_face_name,
                text_font_size = sizes.banner_px,
                max_width = math.max(80, inner_w - Screen:scaleBySize(24)),
                bordersize = 0,
                padding_v = Screen:scaleBySize(6),
                padding_h = Screen:scaleBySize(10),
                margin = 0,
                show_parent = self,
                callback = function()
                    self:openDictQuickSwitch()
                end,
            }),
        }
        self.last_dict_switch_widget = dict_switch
        items[#items + 1] = dict_switch
        items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(20) }

        local hist_items = self.history and self.history:list() or {}
        local chips = {}
        local chip_caption
        if #hist_items > 0 then
            chip_caption = self:t("Recent lookups")
            local limit = math.min(#hist_items, 5)
            for i = 1, limit do
                chips[#chips + 1] = hist_items[i]
            end
            self.welcome_quick_words = nil
        else
            chip_caption = self:t("Try a quick lookup:")
            chips = { "圖書館", "头发", "一點兒" }
            self.welcome_quick_words = chips
        end
        self.home_chips = chips

        local caption_widget = TextBoxWidget:new{
            text = chip_caption,
            face = self:getUiFace(math.max(14, sizes.banner_px - 1)),
            fgcolor = COLOR_TEXT_MUTED,
            width = inner_w,
            alignment = "center",
        }
        items[#items + 1] = caption_widget
        items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(10) }
        items[#items + 1] = self:buildTagChips(chips, inner_w, sizes, ui_face_name)
    end

    self.last_home_layout = {
        content_w = content_w,
        inner_w = inner_w,
        horizontal_margin = horizontal_margin,
        top_aligned = has_dicts,
        top_spacer_h = top_spacer_h,
    }
    local home_group = VerticalGroup:new(items)
    local positioned_items
    if has_dicts then
        local group_h = widgetHeight(home_group, body_h)
        positioned_items = CenterContainer:new{
            dimen = Geom:new{ w = content_w, h = math.min(body_h, group_h) },
            home_group,
        }
    else
        positioned_items = CenterContainer:new{
            dimen = Geom:new{ w = content_w, h = body_h },
            home_group,
        }
    end
    return FrameContainer:new{
        width = content_w,
        height = body_h,
        bordersize = 0,
        padding_top = 0,
        padding_bottom = 0,
        padding_left = 0,
        padding_right = 0,
        margin = 0,
        background = Blitbuffer.COLOR_WHITE,
        allow_mirroring = false,
        positioned_items,
    }
end

function ZhDictWindow:buildHomeFooter(screen_w, sizes, ui_face_name)
    local fs = math.min(sizes.banner_px + 1, 20)
    local gap = Screen:scaleBySize(12)
    local button_w = math.max(1, math.floor((screen_w - gap * 4) / 3))
    local function iconTextButton(icon_name, text, callback)
    local icon_w = Screen:scaleBySize(22)
    local gap_w = Screen:scaleBySize(8)
    local inner_text_w = math.max(1, button_w - icon_w - gap_w)
        local button = Button:new{
            text = text,
            width = button_w,
        max_width = inner_text_w,
            text_font_face = ui_face_name,
            text_font_size = fs,
            bordersize = 0,
            padding_v = Screen:scaleBySize(12),
            padding_h = Screen:scaleBySize(8),
            margin = 0,
            show_parent = self,
            callback = callback,
        }
        if button.label_container and button.label_widget then
            local icon = IconWidget:new{
                icon = icon_name,
                width = icon_w,
                height = icon_w,
                alpha = true,
            }
            button.label_container[1] = HorizontalGroup:new{
                align = "center",
                icon,
                HorizontalSpan:new{ width = gap_w },
                button.label_widget,
            }
        end
        return button
    end
    local history_btn = iconTextButton("appbar.navigation", self:t("Recent lookups"), function()
        self:closeInlineKeyboard()
        self.view_mode = "history"
        self:rebuildUI()
    end)
    local favorites_btn = iconTextButton("star.full", self:t("Favorites"), function()
        self:closeInlineKeyboard()
        self.view_mode = "favorites"
        self:rebuildUI()
    end)
    local guide_btn = iconTextButton("info", self:t("Guide"), function()
        self:openDictGuide()
    end)
    self.last_home_footer_labels = {
        history_btn.text,
        favorites_btn.text,
        guide_btn.text,
    }
    return FrameContainer:new{
        width = screen_w,
        bordersize = 0,
        padding_top = Screen:scaleBySize(4),
        padding_bottom = Screen:scaleBySize(6),
        padding_left = 0,
        padding_right = 0,
        margin = 0,
        background = Blitbuffer.COLOR_WHITE,
        CenterContainer:new{
            dimen = Geom:new{ w = screen_w, h = Screen:scaleBySize(48) },
            HorizontalGroup:new{
                align = "center",
                history_btn,
                HorizontalSpan:new{ width = gap },
                favorites_btn,
                HorizontalSpan:new{ width = gap },
                guide_btn,
            },
        },
    }
end

function ZhDictWindow:collectDictManagerData()
    if self._render_dict_mgr_data then
        return self._render_dict_mgr_data
    end
    local dicts = self.backend and self.backend:listDictionaries(false) or {}
    local opts = self.get_options and self.get_options() or {}
    local disabled = opts.disabled_dicts or {}
    local builtin_by_name = {}
    local builtin_entries = {}
    local external_by_name = {}
    local deletable_entries = {}
    if self.dict_mgr and self.dict_mgr.scan then
        local scanned = self:getScannedDicts()
        for i = 1, #scanned do
            local entry = scanned[i]
            if entry.is_builtin then
                builtin_by_name[entry.name] = entry
                builtin_entries[#builtin_entries + 1] = entry
            elseif not external_by_name[entry.name] then
                external_by_name[entry.name] = entry
            end
            if entry.deletable and not entry.is_builtin then
                deletable_entries[#deletable_entries + 1] = entry
            end
        end
    end
    local result = {
        dicts = dicts,
        disabled = disabled,
        builtin_by_name = builtin_by_name,
        builtin_entries = builtin_entries,
        external_by_name = external_by_name,
        deletable_entries = deletable_entries,
    }
    if self._in_rebuild_ui then
        self._render_dict_mgr_data = result
    end
    return result
end

function ZhDictWindow:dictManagerInstalledPerPage()
    local sizes = self:getFontSizes()
    local screen_h = Screen:getHeight()
    local chrome_h = Screen:scaleBySize(250)
    local meta_px = math.max(14, sizes.banner_px - 2)
    local slot_h = Screen:scaleBySize(sizes.ui_px + meta_px + 62)
    return math.max(3, math.min(6, math.floor(math.max(slot_h * 3, screen_h - chrome_h) / slot_h)))
end

function ZhDictWindow:dictManagerCuratedPerPage()
    local sizes = self:getFontSizes()
    local screen_h = Screen:getHeight()
    local chrome_h = Screen:scaleBySize(274)
    local meta_px = math.max(13, sizes.banner_px - 2)
    local slot_h = Screen:scaleBySize(sizes.ui_px + meta_px + 54)
    return math.max(3, math.min(6, math.floor(math.max(slot_h * 3, screen_h - chrome_h) / slot_h)))
end

function ZhDictWindow:buildSegmentedBar(inner_w, tab_specs, sizes, ui_face_name)
    local seg_border = Screen:scaleBySize(1)
    local inset = Screen:scaleBySize(3)
    local tab_gap = Screen:scaleBySize(4)
    local tab_count = #tab_specs
    local tab_w = math.max(60, math.floor((inner_w - seg_border * 2 - inset * 2 - tab_gap * (tab_count - 1)) / tab_count))
    local tab_fs = math.min(sizes.ui_px, (tab_count >= 3) and 19 or 21)
    local inner_radius = Screen:scaleBySize(9)

    local seg_children = { align = "center" }
    for i = 1, #tab_specs do
        local spec = tab_specs[i]
        local display = spec.active and ("✓ " .. spec.label) or spec.label
        local bg = spec.active and Blitbuffer.COLOR_LIGHT_GRAY or Blitbuffer.COLOR_WHITE
        if i > 1 then
            seg_children[#seg_children + 1] = HorizontalSpan:new{ width = tab_gap }
        end
        local btn = makeButtonTransparent(Button:new{
            text = display,
            text_font_face = ui_face_name,
            text_font_size = tab_fs,
            text_font_bold = spec.active,
            width = tab_w,
            max_width = math.max(36, tab_w - Screen:scaleBySize(10)),
            bordersize = 0,
            radius = inner_radius,
            padding_v = Screen:scaleBySize(8),
            padding_h = Screen:scaleBySize(4),
            margin = 0,
            background = bg,
            show_parent = self,
            callback = spec.callback,
        })
        seg_children[#seg_children + 1] = FrameContainer:new{
            width = tab_w,
            radius = inner_radius,
            bordersize = 0,
            padding = 0,
            margin = 0,
            background = bg,
            btn,
        }
    end
    return FrameContainer:new{
        width = inner_w,
        radius = Screen:scaleBySize(12),
        bordersize = seg_border,
        color = Blitbuffer.COLOR_DARK_GRAY,
        background = Blitbuffer.COLOR_WHITE,
        padding = inset,
        margin = 0,
        HorizontalGroup:new(seg_children),
    }
end

function ZhDictWindow:buildChoicePill(text, opts_pill, sizes, ui_face_name, cb)
    opts_pill = opts_pill or {}
    local pill_w = opts_pill.width or Screen:scaleBySize(108)
    local bg = opts_pill.background or Blitbuffer.COLOR_WHITE
    local border_px = Screen:scaleBySize(opts_pill.bordersize or 1)
    local pad_h = Screen:scaleBySize(5)
    local pad_v = Screen:scaleBySize(2)
    local outer_r = Screen:scaleBySize(opts_pill.radius or 14)
    local inner_r = math.max(0, outer_r - border_px - pad_v)
    local inner_btn_w = math.max(20, pill_w - (border_px + pad_h) * 2)
    local btn = makeButtonTransparent(Button:new{
        text = text,
        enabled = opts_pill.enabled ~= false,
        text_font_face = ui_face_name,
        text_font_size = math.min(opts_pill.font_size or sizes.banner_px, 19),
        text_font_bold = opts_pill.bold == true,
        width = inner_btn_w,
        max_width = math.max(20, inner_btn_w - Screen:scaleBySize(4)),
        bordersize = 0,
        radius = inner_r,
        padding_v = Screen:scaleBySize(opts_pill.padding_v or 7),
        padding_h = Screen:scaleBySize(2),
        margin = 0,
        background = bg,
        show_parent = self,
        callback = cb,
    })
    return FrameContainer:new{
        width = pill_w,
        radius = outer_r,
        bordersize = border_px,
        color = opts_pill.color or Blitbuffer.COLOR_DARK_GRAY,
        background = bg,
        padding_top = pad_v,
        padding_bottom = pad_v,
        padding_left = pad_h,
        padding_right = pad_h,
        margin = 0,
        btn,
    }
end

function ZhDictWindow:buildSettingsBody(content_w, body_h)
    local sizes = self:getFontSizes()
    local ui_face_name = self:getUiFaceName()
    local opts = self.get_options()
    local outer_pad = Screen:scaleBySize(16)
    local inner_w = math.max(180, content_w - outer_pad * 2)
    local card_pad_h = Screen:scaleBySize(16)
    local card_inner_w = math.max(140, inner_w - card_pad_h * 2 - Screen:scaleBySize(2))
    local active_tab = (self.settings_tab == "chinese") and "chinese" or "appearance"
    self.settings_tab = active_tab

    local state = {
        tab = active_tab,
        tabs = {},
        font_presets = {},
        stepper = {},
        font_pickers = {},
        reset_fonts_callback = nil,
        language_callback = nil,
        direction_buttons = {},
        variants_toggle = nil,
        erhua_toggle = nil,
        script_buttons = {},
    }

    local switch_appearance = function()
        self.settings_tab = "appearance"
        self:rebuildUI()
    end
    local switch_chinese = function()
        self.settings_tab = "chinese"
        self:rebuildUI()
    end

    local tab_specs = {
        {
            key = "appearance",
            label = self:t("Appearance & language"),
            active = (active_tab == "appearance"),
            callback = switch_appearance,
        },
        {
            key = "chinese",
            label = self:t("Chinese lookup"),
            active = (active_tab == "chinese"),
            callback = switch_chinese,
        },
    }
    state.tabs.appearance = tab_specs[1]
    state.tabs.chinese = tab_specs[2]

    local seg_bar = self:buildSegmentedBar(inner_w, tab_specs, sizes, ui_face_name)
    local items = {
        align = "left",
        VerticalSpan:new{ width = Screen:scaleBySize(8) },
        seg_bar,
        VerticalSpan:new{ width = Screen:scaleBySize(10) },
    }

    local function applyOption(fn)
        fn()
        self:rebuildUI()
    end

    local function buildPillRow(specs, gap_dp)
        local gap = Screen:scaleBySize(gap_dp or 8)
        local n = #specs
        local w = math.max(52, math.floor((card_inner_w - gap * (n - 1)) / n))
        local row_items = { align = "center" }
        for i = 1, n do
            local sp = specs[i]
            if i > 1 then
                row_items[#row_items + 1] = HorizontalSpan:new{ width = gap }
            end
            local is_on = sp.active == true
            row_items[#row_items + 1] = self:buildChoicePill(
                is_on and ("✓ " .. sp.label) or sp.label,
                is_on and {
                    width = w,
                    bordersize = 2, -- unscaled_size_check: ignore
                    color = Blitbuffer.COLOR_BLACK,
                    background = Blitbuffer.COLOR_LIGHT_GRAY,
                    bold = true,
                    padding_v = 5,
                    enabled = sp.enabled,
                } or {
                    width = w,
                    bordersize = 1, -- unscaled_size_check: ignore
                    color = Blitbuffer.COLOR_GRAY,
                    background = Blitbuffer.COLOR_WHITE,
                    bold = false,
                    padding_v = 5,
                    enabled = sp.enabled,
                },
                sizes,
                ui_face_name,
                sp.callback
            )
        end
        return HorizontalGroup:new(row_items)
    end

    local function buildActionRow(label_text, sub_text, pill_label, pill_opts, cb)
        local pill_w = math.min(Screen:scaleBySize(108), math.floor(card_inner_w * 0.30))
        local gap = Screen:scaleBySize(10)
        local left_w = math.max(80, card_inner_w - pill_w - gap)
        local text_nodes = {
            align = "left",
            TextWidget:new{
                text = label_text,
                face = self:getUiFace(sizes.ui_px),
                bold = false,
                fgcolor = Blitbuffer.COLOR_BLACK,
                max_width = left_w,
            },
        }
        if sub_text and sub_text ~= "" then
            text_nodes[#text_nodes + 1] = VerticalSpan:new{ width = Screen:scaleBySize(1) }
            text_nodes[#text_nodes + 1] = TextWidget:new{
                text = sub_text,
                face = self:getUiFace(math.max(13, sizes.banner_px - 2)),
                fgcolor = COLOR_TEXT_MUTED,
                max_width = left_w,
            }
        end
        local left_box = TappableBox:new{
            FrameContainer:new{
                width = left_w,
                bordersize = 0,
                padding = 0,
                margin = 0,
                background = Blitbuffer.COLOR_WHITE,
                VerticalGroup:new(text_nodes),
            },
            on_tap = cb,
            on_hold = cb,
        }
        local merged_pill = {}
        for k, v in pairs(pill_opts or {}) do merged_pill[k] = v end
        merged_pill.width = pill_w
        if merged_pill.padding_v == nil then
            merged_pill.padding_v = 5
        end
        local pill = self:buildChoicePill(pill_label, merged_pill, sizes, ui_face_name, cb)
        return HorizontalGroup:new{
            align = "center",
            left_box,
            HorizontalSpan:new{ width = gap },
            pill,
        }
    end

    if active_tab == "appearance" then
        local preset_specs = {}
        for i = 1, #FONT_SIZE_ORDER do
            local key = FONT_SIZE_ORDER[i]
            local cb = function()
                applyOption(function()
                    self.set_option("font_size", key)
                    self.set_option("body_font_size", nil)
                end)
            end
            preset_specs[i] = {
                key = key,
                label = self:fontSizeLabel(key),
                active = (opts.font_size == key),
                callback = cb,
            }
            state.font_presets[i] = preset_specs[i]
        end

        local minus_cb = function()
            applyOption(function()
                self.set_option("body_font_size", math.max(BODY_FONT_PX_MIN, sizes.def_px - BODY_FONT_PX_STEP))
            end)
        end
        local reset_size_cb = function()
            applyOption(function()
                self.set_option("body_font_size", nil)
            end)
        end
        local plus_cb = function()
            applyOption(function()
                self.set_option("body_font_size", math.min(BODY_FONT_PX_MAX, sizes.def_px + BODY_FONT_PX_STEP))
            end)
        end
        local body_size_label = string.format(self:t("%s: %s"), self:t("Body size"), tostring(sizes.def_px))
        state.stepper = {
            minus = { text = "- 2", enabled = (sizes.def_px > BODY_FONT_PX_MIN), callback = minus_cb },
            value = { text = body_size_label, callback = reset_size_cb },
            plus = { text = "+ 2", enabled = (sizes.def_px < BODY_FONT_PX_MAX), callback = plus_cb },
        }

        local step_gap = Screen:scaleBySize(8)
        local step_side_w = math.min(Screen:scaleBySize(84), math.floor(card_inner_w * 0.24))
        local step_mid_w = math.max(80, card_inner_w - step_side_w * 2 - step_gap * 2)
        local stepper_row = HorizontalGroup:new{
            align = "center",
            self:buildChoicePill("- 2", {
                width = step_side_w,
                bordersize = 1, -- unscaled_size_check: ignore
                color = (sizes.def_px > BODY_FONT_PX_MIN) and Blitbuffer.COLOR_DARK_GRAY or Blitbuffer.COLOR_LIGHT_GRAY,
                bold = true,
                padding_v = 5,
                enabled = (sizes.def_px > BODY_FONT_PX_MIN),
            }, sizes, ui_face_name, minus_cb),
            HorizontalSpan:new{ width = step_gap },
            self:buildChoicePill(body_size_label, {
                width = step_mid_w,
                bordersize = 1, -- unscaled_size_check: ignore
                color = Blitbuffer.COLOR_GRAY,
                background = Blitbuffer.COLOR_LIGHT_GRAY,
                padding_v = 5,
            }, sizes, ui_face_name, reset_size_cb),
            HorizontalSpan:new{ width = step_gap },
            self:buildChoicePill("+ 2", {
                width = step_side_w,
                bordersize = 1, -- unscaled_size_check: ignore
                color = (sizes.def_px < BODY_FONT_PX_MAX) and Blitbuffer.COLOR_DARK_GRAY or Blitbuffer.COLOR_LIGHT_GRAY,
                bold = true,
                padding_v = 5,
                enabled = (sizes.def_px < BODY_FONT_PX_MAX),
            }, sizes, ui_face_name, plus_cb),
        }

        local size_card_body = VerticalGroup:new{
            align = "left",
            TextWidget:new{
                text = self:t("Text size"),
                face = self:getUiFace(sizes.ui_px),
                bold = true,
                fgcolor = Blitbuffer.COLOR_BLACK,
                max_width = card_inner_w,
            },
            VerticalSpan:new{ width = Screen:scaleBySize(7) },
            buildPillRow(preset_specs, 8),
            VerticalSpan:new{ width = Screen:scaleBySize(7) },
            stepper_row,
            VerticalSpan:new{ width = Screen:scaleBySize(4) },
            TextWidget:new{
                text = self:t("Tap the size to reset to preset"),
                face = self:getUiFace(math.max(12, sizes.banner_px - 3)),
                fgcolor = COLOR_TEXT_MUTED,
                max_width = card_inner_w,
            },
        }
        items[#items + 1] = makeCard(size_card_body, inner_w, {
            radius = 12, -- unscaled_size_check: ignore
            bordersize = 1, -- unscaled_size_check: ignore
            color = Blitbuffer.COLOR_GRAY,
            padding_top = 9,
            padding_bottom = 9,
            padding_left = 14,
            padding_right = 14,
        })
        items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(8) }

        local ui_font_cb = function()
            self:openFontPicker("ui_font", 1)
        end
        local body_font_cb = function()
            self:openFontPicker("body_font", 1)
        end
        state.font_pickers.ui_font = { label = self:fontShortLabel("ui_font"), callback = ui_font_cb }
        state.font_pickers.body_font = { label = self:fontShortLabel("body_font"), callback = body_font_cb }

        local has_custom_font = (type(opts.ui_font) == "string" and opts.ui_font ~= "")
            or (type(opts.body_font) == "string" and opts.body_font ~= "")
        local fonts_header
        if has_custom_font then
            local reset_cb = function()
                applyOption(function()
                    self.set_option("ui_font", nil)
                    self.set_option("body_font", nil)
                end)
            end
            state.reset_fonts_callback = reset_cb
            local reset_w = math.min(Screen:scaleBySize(148), math.floor(card_inner_w * 0.44))
            local hdr_gap = Screen:scaleBySize(8)
            local hdr_left_w = math.max(60, card_inner_w - reset_w - hdr_gap)
            fonts_header = HorizontalGroup:new{
                align = "center",
                FrameContainer:new{
                    width = hdr_left_w,
                    bordersize = 0,
                    padding = 0,
                    margin = 0,
                    background = Blitbuffer.COLOR_WHITE,
                    TextWidget:new{
                        text = self:t("Fonts"),
                        face = self:getUiFace(sizes.ui_px),
                        bold = true,
                        fgcolor = Blitbuffer.COLOR_BLACK,
                        max_width = hdr_left_w,
                    },
                },
                HorizontalSpan:new{ width = hdr_gap },
                self:buildChoicePill(
                    self:t("Reset default fonts"),
                    {
                        width = reset_w,
                        bordersize = 1, -- unscaled_size_check: ignore
                        color = Blitbuffer.COLOR_DARK_GRAY,
                        font_size = math.max(13, sizes.banner_px - 2),
                        padding_v = 4,
                    },
                    sizes,
                    ui_face_name,
                    reset_cb
                ),
            }
        else
            fonts_header = TextWidget:new{
                text = self:t("Fonts"),
                face = self:getUiFace(sizes.ui_px),
                bold = true,
                fgcolor = Blitbuffer.COLOR_BLACK,
                max_width = card_inner_w,
            }
        end

        local font_nodes = {
            align = "left",
            fonts_header,
            VerticalSpan:new{ width = Screen:scaleBySize(7) },
            buildActionRow(
                self:t("UI font"),
                self:fontShortLabel("ui_font"),
                self:t("Choose"),
                { bordersize = 1, color = Blitbuffer.COLOR_DARK_GRAY }, -- unscaled_size_check: ignore
                ui_font_cb
            ),
            VerticalSpan:new{ width = Screen:scaleBySize(6) },
            makeSeparator(card_inner_w, Blitbuffer.COLOR_LIGHT_GRAY, 1),
            VerticalSpan:new{ width = Screen:scaleBySize(6) },
            buildActionRow(
                self:t("Body font"),
                self:fontShortLabel("body_font"),
                self:t("Choose"),
                { bordersize = 1, color = Blitbuffer.COLOR_DARK_GRAY }, -- unscaled_size_check: ignore
                body_font_cb
            ),
        }
        items[#items + 1] = makeCard(VerticalGroup:new(font_nodes), inner_w, {
            radius = 12, -- unscaled_size_check: ignore
            bordersize = 1, -- unscaled_size_check: ignore
            color = Blitbuffer.COLOR_GRAY,
            padding_top = 9,
            padding_bottom = 9,
            padding_left = 14,
            padding_right = 14,
        })
        items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(8) }

        local lang_cb = function()
            self:openLanguagePicker()
        end
        state.language_callback = lang_cb
        local lang_card_body = buildActionRow(
            self:t("UI language"),
            self:uiLangLabel(opts.ui_lang),
            self:t("Switch"),
            { bordersize = 1, color = Blitbuffer.COLOR_DARK_GRAY }, -- unscaled_size_check: ignore
            lang_cb
        )
        items[#items + 1] = makeCard(lang_card_body, inner_w, {
            radius = 12, -- unscaled_size_check: ignore
            bordersize = 1, -- unscaled_size_check: ignore
            color = Blitbuffer.COLOR_GRAY,
            padding_top = 9,
            padding_bottom = 9,
            padding_left = 14,
            padding_right = 14,
        })
    else
        items[#items + 1] = TextWidget:new{
            text = self:t("Chinese-only options; other languages are unchanged"),
            face = self:getUiFace(math.max(13, sizes.banner_px - 2)),
            fgcolor = COLOR_TEXT_MUTED,
            max_width = inner_w,
        }
        items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(10) }

        local dir_labels = {
            both = self:t("Dir: Both"),
            s2t = self:t("Dir: S→T"),
            t2s = self:t("Dir: T→S"),
        }
        local dir_specs = {}
        for i = 1, #DIRECTION_ORDER do
            local dir = DIRECTION_ORDER[i]
            local cb = function()
                applyOption(function()
                    self.set_option("direction", dir)
                end)
            end
            dir_specs[i] = {
                key = dir,
                label = dir_labels[dir],
                active = (opts.direction == dir),
                callback = cb,
            }
            state.direction_buttons[i] = dir_specs[i]
        end
        local dir_card_body = VerticalGroup:new{
            align = "left",
            TextWidget:new{
                text = self:t("Conversion direction"),
                face = self:getUiFace(sizes.ui_px),
                bold = true,
                fgcolor = Blitbuffer.COLOR_BLACK,
                max_width = card_inner_w,
            },
            VerticalSpan:new{ width = Screen:scaleBySize(4) },
            TextBoxWidget:new{
                text = self:t("Examples: 图书馆 can also find 圖書館"),
                face = self:getUiFace(math.max(13, sizes.banner_px - 2)),
                fgcolor = COLOR_TEXT_MUTED,
                width = card_inner_w,
                alignment = "left",
            },
            VerticalSpan:new{ width = Screen:scaleBySize(10) },
            buildPillRow(dir_specs, 8),
        }
        items[#items + 1] = makeCard(dir_card_body, inner_w, {
            radius = 12, -- unscaled_size_check: ignore
            bordersize = 1, -- unscaled_size_check: ignore
            color = Blitbuffer.COLOR_GRAY,
            padding_top = 12,
            padding_bottom = 12,
            padding_left = 16,
            padding_right = 16,
        })
        items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(10) }

        local variants_cb = function()
            applyOption(function()
                self.toggle_option("variants")
            end)
        end
        local erhua_cb = function()
            applyOption(function()
                self.toggle_option("erhua")
            end)
        end
        state.variants_toggle = { active = (opts.variants == true), callback = variants_cb }
        state.erhua_toggle = { active = (opts.erhua == true), callback = erhua_cb }

        local function togglePillOpts(on)
            if on then
                return { bordersize = 2, color = Blitbuffer.COLOR_BLACK, background = Blitbuffer.COLOR_WHITE, bold = true } -- unscaled_size_check: ignore
            end
            return { bordersize = 1, color = Blitbuffer.COLOR_GRAY, background = Blitbuffer.COLOR_LIGHT_GRAY, bold = false } -- unscaled_size_check: ignore
        end

        local tol_card_body = VerticalGroup:new{
            align = "left",
            TextWidget:new{
                text = self:t("Smart tolerance"),
                face = self:getUiFace(sizes.ui_px),
                bold = true,
                fgcolor = Blitbuffer.COLOR_BLACK,
                max_width = card_inner_w,
            },
            VerticalSpan:new{ width = Screen:scaleBySize(10) },
            buildActionRow(
                self:t("Taiwan & variant characters"),
                nil,
                opts.variants and ("✓ " .. self:t("On")) or self:t("Off"),
                togglePillOpts(opts.variants),
                variants_cb
            ),
            VerticalSpan:new{ width = Screen:scaleBySize(8) },
            makeSeparator(card_inner_w, Blitbuffer.COLOR_LIGHT_GRAY, 1),
            VerticalSpan:new{ width = Screen:scaleBySize(8) },
            buildActionRow(
                self:t("Strip trailing erhua (兒/儿)"),
                nil,
                opts.erhua and ("✓ " .. self:t("On")) or self:t("Off"),
                togglePillOpts(opts.erhua),
                erhua_cb
            ),
        }
        items[#items + 1] = makeCard(tol_card_body, inner_w, {
            radius = 12, -- unscaled_size_check: ignore
            bordersize = 1, -- unscaled_size_check: ignore
            color = Blitbuffer.COLOR_GRAY,
            padding_top = 12,
            padding_bottom = 12,
            padding_left = 16,
            padding_right = 16,
        })
        items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(10) }

        local script_labels = {
            raw = self:t("Script: Raw"),
            trad = self:t("Script: Trad"),
            simp = self:t("Script: Simp"),
        }
        local cur_script = opts.display_script or "raw"
        local script_specs = {}
        for i = 1, #DISPLAY_SCRIPT_ORDER do
            local sk = DISPLAY_SCRIPT_ORDER[i]
            local cb = function()
                applyOption(function()
                    self.set_option("display_script", sk)
                end)
            end
            script_specs[i] = {
                key = sk,
                label = script_labels[sk],
                active = (cur_script == sk),
                callback = cb,
            }
            state.script_buttons[i] = script_specs[i]
        end
        local script_card_body = VerticalGroup:new{
            align = "left",
            TextWidget:new{
                text = self:t("Definition display"),
                face = self:getUiFace(sizes.ui_px),
                bold = true,
                fgcolor = Blitbuffer.COLOR_BLACK,
                max_width = card_inner_w,
            },
            VerticalSpan:new{ width = Screen:scaleBySize(4) },
            TextBoxWidget:new{
                text = self:t("Display only: does not change dictionary matching"),
                face = self:getUiFace(math.max(13, sizes.banner_px - 2)),
                fgcolor = COLOR_TEXT_MUTED,
                width = card_inner_w,
                alignment = "left",
            },
            VerticalSpan:new{ width = Screen:scaleBySize(10) },
            buildPillRow(script_specs, 8),
        }
        items[#items + 1] = makeCard(script_card_body, inner_w, {
            radius = 12, -- unscaled_size_check: ignore
            bordersize = 1, -- unscaled_size_check: ignore
            color = Blitbuffer.COLOR_GRAY,
            padding_top = 12,
            padding_bottom = 12,
            padding_left = 16,
            padding_right = 16,
        })
    end

    self.last_settings_state = state

    return FrameContainer:new{
        width = content_w,
        height = body_h,
        bordersize = 0,
        padding_top = 0,
        padding_bottom = 0,
        padding_left = outer_pad,
        padding_right = outer_pad,
        margin = 0,
        background = Blitbuffer.COLOR_WHITE,
        VerticalGroup:new(items),
    }
end

function ZhDictWindow:buildGuideBody(content_w, body_h)
    local sizes = self:getFontSizes()
    local ui_face_name = self:getUiFaceName()
    local outer_pad = Screen:scaleBySize(16)
    local inner_w = math.max(180, content_w - outer_pad * 2)
    local card_pad_h = Screen:scaleBySize(16)
    local card_inner_w = math.max(140, inner_w - card_pad_h * 2 - Screen:scaleBySize(2))
    local active_tab = self.guide_tab or "start"
    if active_tab ~= "start" and active_tab ~= "tips" and active_tab ~= "dicts" then
        active_tab = "start"
    end
    self.guide_tab = active_tab

    local tab_specs = {
        {
            key = "start",
            label = self:t("Quick Start"),
            active = (active_tab == "start"),
            callback = function()
                self.guide_tab = "start"
                self:rebuildUI()
            end,
        },
        {
            key = "tips",
            label = self:t("Search Tips"),
            active = (active_tab == "tips"),
            callback = function()
                self.guide_tab = "tips"
                self:rebuildUI()
            end,
        },
        {
            key = "dicts",
            label = self:t("Dictionaries & License"),
            active = (active_tab == "dicts"),
            callback = function()
                self.guide_tab = "dicts"
                self:rebuildUI()
            end,
        },
    }

    local seg_bar = self:buildSegmentedBar(inner_w, tab_specs, sizes, ui_face_name)
    local items = {
        align = "left",
        VerticalSpan:new{ width = Screen:scaleBySize(12) },
        seg_bar,
        VerticalSpan:new{ width = Screen:scaleBySize(14) },
    }

    local card_defs
    if active_tab == "start" then
        card_defs = {
            { title = self:t("GUIDE_START_1_TITLE"), body = self:t("GUIDE_START_1_BODY") },
            { title = self:t("GUIDE_START_2_TITLE"), body = self:t("GUIDE_START_2_BODY") },
            { title = self:t("GUIDE_START_3_TITLE"), body = self:t("GUIDE_START_3_BODY") },
        }
    elseif active_tab == "tips" then
        card_defs = {
            { title = self:t("GUIDE_TIPS_1_TITLE"), body = self:t("GUIDE_TIPS_1_BODY") },
            { title = self:t("GUIDE_TIPS_2_TITLE"), body = self:t("GUIDE_TIPS_2_BODY") },
            { title = self:t("GUIDE_TIPS_3_TITLE"), body = self:t("GUIDE_TIPS_3_BODY") },
        }
    else
        card_defs = {
            { title = self:t("GUIDE_DICT_1_TITLE"), body = self:t("GUIDE_DICT_1_BODY") },
            { title = self:t("GUIDE_DICT_2_TITLE"), body = self:t("GUIDE_DICT_2_BODY") },
            {
                title = self:t("GUIDE_DICT_3_TITLE"),
                body = self:t("GUIDE_DICT_3_BODY"),
                action_label = self:t("Data and license"),
                action_callback = function()
                    self:openDataLicensePage()
                end,
            },
        }
    end

    local state = {
        tab = active_tab,
        tabs = {
            start = tab_specs[1],
            tips = tab_specs[2],
            dicts = tab_specs[3],
        },
        cards = {},
        return_to_picker = self.guide_return_to_picker == true,
        return_view = self.guide_return_view or "home",
    }

    local title_fs = math.min(sizes.ui_px, 21)
    local body_fs = math.max(14, math.min(sizes.banner_px, 18))

    for i = 1, #card_defs do
        local def = card_defs[i]
        local nodes = {
            align = "left",
            TextBoxWidget:new{
                text = def.title,
                face = self:getUiFace(title_fs),
                bold = true,
                fgcolor = Blitbuffer.COLOR_BLACK,
                width = card_inner_w,
                alignment = "left",
            },
            VerticalSpan:new{ width = Screen:scaleBySize(6) },
            TextBoxWidget:new{
                text = def.body,
                face = self:getUiFace(body_fs),
                fgcolor = COLOR_TEXT_MUTED,
                width = card_inner_w,
                alignment = "left",
            },
        }
        if def.action_label and def.action_callback then
            nodes[#nodes + 1] = VerticalSpan:new{ width = Screen:scaleBySize(10) }
            nodes[#nodes + 1] = self:buildChoicePill(
                def.action_label,
                {
                    width = math.min(Screen:scaleBySize(180), card_inner_w),
                    bordersize = 1, -- unscaled_size_check: ignore
                    color = Blitbuffer.COLOR_DARK_GRAY,
                },
                sizes,
                ui_face_name,
                def.action_callback
            )
        end
        items[#items + 1] = makeCard(VerticalGroup:new(nodes), inner_w, {
            radius = 12, -- unscaled_size_check: ignore
            bordersize = 1, -- unscaled_size_check: ignore
            color = Blitbuffer.COLOR_GRAY,
            padding_top = 12,
            padding_bottom = 12,
            padding_left = 16,
            padding_right = 16,
        })
        items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(10) }
        state.cards[i] = {
            title = def.title,
            body = def.body,
            action_callback = def.action_callback,
        }
    end

    self.last_guide_state = state

    return FrameContainer:new{
        width = content_w,
        height = body_h,
        bordersize = 0,
        padding_top = 0,
        padding_bottom = 0,
        padding_left = outer_pad,
        padding_right = outer_pad,
        margin = 0,
        background = Blitbuffer.COLOR_WHITE,
        VerticalGroup:new(items),
    }
end

function ZhDictWindow:buildDictManagerBody(content_w, body_h)
    local sizes = self:getFontSizes()
    local ui_face_name = self:getUiFaceName()
    local outer_pad = Screen:scaleBySize(16)
    local inner_w = math.max(180, content_w - outer_pad * 2)
    local data = self:collectDictManagerData()
    local dicts = data.dicts
    local disabled = data.disabled
    local can_official = self.dict_mgr and self.dict_mgr.fetchOfficialManifest ~= nil
    local can_curated = self.dict_mgr and self.dict_mgr.loadCuratedCatalog ~= nil
    local is_zh = self:isChineseLocale()

    local active_tab = self.dict_mgr_tab or "installed"
    if active_tab == "official" and not can_official then
        active_tab = can_curated and "curated" or "installed"
    elseif active_tab == "curated" and not can_curated then
        active_tab = can_official and "official" or "installed"
    end
    self.dict_mgr_tab = active_tab

    local state_snapshot = {
        tab = active_tab,
        tabs = {},
        tab_order = {},
        installed_cards = {},
        installed_page = self.dict_mgr_page,
        installed_total_pages = 1,
        official_cards = {},
        curated_cards = {},
        curated_filters = {},
        curated_category = self.dict_mgr_curated_cat,
        curated_page = self.dict_mgr_curated_page,
        curated_total_pages = 1,
        retry_callback = nil,
        add_more_callback = nil,
        more_langs_callback = nil,
    }

    local switch_to_installed = function()
        self.dict_mgr_tab = "installed"
        self:rebuildUI()
    end
    local switch_to_official = function()
        if can_official then
            self:openOfficialDownloads()
        else
            self:openCuratedDownloads("all", 1)
        end
    end
    local switch_to_curated = function()
        self:openCuratedDownloads(self.dict_mgr_curated_cat or self:defaultCuratedCategory(), 1)
    end
    local primary_dl_cb = (is_zh and can_official) and switch_to_official or switch_to_curated
    local secondary_dl_cb = (is_zh and can_official) and switch_to_curated or switch_to_official

    local tab_specs = {
        {
            key = "installed",
            label = string.format(self:t("Installed (%d)"), #dicts),
            active = (active_tab == "installed"),
            callback = switch_to_installed,
        },
    }
    if can_official and can_curated then
        local official_spec = {
            key = "official",
            label = self:t("Chinese (MOE)"),
            active = (active_tab == "official"),
            callback = switch_to_official,
        }
        local curated_spec = {
            key = "curated",
            label = self:t("Multilingual"),
            active = (active_tab == "curated"),
            callback = switch_to_curated,
        }
        if is_zh then
            tab_specs[#tab_specs + 1] = official_spec
            tab_specs[#tab_specs + 1] = curated_spec
        else
            tab_specs[#tab_specs + 1] = curated_spec
            tab_specs[#tab_specs + 1] = official_spec
        end
    elseif can_official then
        tab_specs[#tab_specs + 1] = {
            key = "official",
            label = self:t("Official Chinese"),
            active = (active_tab == "official"),
            callback = switch_to_official,
        }
    elseif can_curated then
        tab_specs[#tab_specs + 1] = {
            key = "curated",
            label = self:t("Download curated dictionaries"),
            active = (active_tab == "curated"),
            callback = switch_to_curated,
        }
    end

    for i = 1, #tab_specs do
        local spec = tab_specs[i]
        state_snapshot.tabs[spec.key] = { text = spec.label, active = spec.active, callback = spec.callback }
        state_snapshot.tab_order[i] = spec.key
    end
    local seg_bar = self:buildSegmentedBar(inner_w, tab_specs, sizes, ui_face_name)

    local items = {
        align = "left",
        VerticalSpan:new{ width = Screen:scaleBySize(12) },
        seg_bar,
        VerticalSpan:new{ width = Screen:scaleBySize(12) },
    }

    local function buildPillButton(text, opts_pill, cb)
        return self:buildChoicePill(text, opts_pill, sizes, ui_face_name, cb)
    end

    if active_tab == "installed" then
        if #dicts == 0 then
            local card_inner_w = math.max(140, inner_w - Screen:scaleBySize(40))
            local cta_w = math.max(Screen:scaleBySize(200), math.floor(card_inner_w * 0.88))
            local cta_border = Screen:scaleBySize(2)
            local cta_pad_h = Screen:scaleBySize(8)
            local cta_inner_w = math.max(80, cta_w - (cta_border + cta_pad_h) * 2)
            local primary_is_official = is_zh and can_official
            local cta_btn = makeButtonTransparent(Button:new{
                text = primary_is_official
                    and self:t("Download official Chinese dictionaries")
                    or self:t("Browse dictionaries"),
                text_font_face = ui_face_name,
                text_font_size = sizes.ui_px,
                text_font_bold = true,
                width = cta_inner_w,
                max_width = math.max(60, cta_inner_w - Screen:scaleBySize(32)),
                bordersize = 0,
                padding_v = Screen:scaleBySize(12),
                padding_h = Screen:scaleBySize(8),
                margin = 0,
                show_parent = self,
                callback = primary_dl_cb,
            })
            if cta_btn.label_container and cta_btn.label_widget then
                local ok_ic, dl_icon = pcall(function()
                    return IconWidget:new{
                        icon = "plus",
                        width = Screen:scaleBySize(20),
                        height = Screen:scaleBySize(20),
                        alpha = true,
                    }
                end)
                if ok_ic and dl_icon then
                    cta_btn.label_container[1] = HorizontalGroup:new{
                        align = "center",
                        dl_icon,
                        HorizontalSpan:new{ width = Screen:scaleBySize(8) },
                        cta_btn.label_widget,
                    }
                end
            end
            local cta_card = FrameContainer:new{
                width = cta_w,
                radius = Screen:scaleBySize(14),
                bordersize = cta_border,
                color = Blitbuffer.COLOR_BLACK,
                background = Blitbuffer.COLOR_WHITE,
                padding_top = Screen:scaleBySize(3),
                padding_bottom = Screen:scaleBySize(3),
                padding_left = cta_pad_h,
                padding_right = cta_pad_h,
                margin = 0,
                cta_btn,
            }
            state_snapshot.add_more_callback = primary_dl_cb
            state_snapshot.more_langs_callback = secondary_dl_cb

            local secondary_label = primary_is_official and self:t("More Languages") or self:t("Chinese (MOE)")
            local more_pill = buildPillButton(secondary_label, {
                width = math.min(Screen:scaleBySize(180), math.floor(card_inner_w * 0.55)),
                bordersize = 1, -- unscaled_size_check: ignore
                color = Blitbuffer.COLOR_GRAY,
            }, secondary_dl_cb)

            local empty_title = (#data.builtin_entries > 0)
                and self:t("Bundled dictionaries are available; rescan to load them.")
                or self:t("No dictionaries installed yet")
            local empty_body = VerticalGroup:new{
                align = "center",
                TextBoxWidget:new{
                    text = empty_title,
                    face = self:getUiFace(math.min(sizes.ui_px + 2, 24)),
                    bold = true,
                    width = card_inner_w,
                    alignment = "center",
                },
                VerticalSpan:new{ width = Screen:scaleBySize(10) },
                TextBoxWidget:new{
                    text = self:t("Download free MOE Chinese dictionaries or other languages to search completely offline."),
                    face = self:getUiFace(math.max(15, sizes.banner_px - 1)),
                    fgcolor = COLOR_TEXT_MUTED,
                    width = card_inner_w,
                    alignment = "center",
                },
                VerticalSpan:new{ width = Screen:scaleBySize(20) },
                cta_card,
                VerticalSpan:new{ width = Screen:scaleBySize(12) },
                more_pill,
            }
            items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(16) }
            items[#items + 1] = makeCard(empty_body, inner_w, {
                radius = 14, -- unscaled_size_check: ignore
                bordersize = 1, -- unscaled_size_check: ignore
                color = Blitbuffer.COLOR_GRAY,
                padding = 20, -- unscaled_size_check: ignore
            })
        else
            local per_page = self:dictManagerInstalledPerPage()
            local total_pages = math.max(1, math.ceil(#dicts / per_page))
            if self.dict_mgr_page > total_pages then self.dict_mgr_page = total_pages end
            if self.dict_mgr_page < 1 then self.dict_mgr_page = 1 end
            state_snapshot.installed_page = self.dict_mgr_page
            state_snapshot.installed_total_pages = total_pages

            local helper_text = self:t("Tap a status pill to toggle, or tap a dictionary for details.")
            if total_pages > 1 then
                helper_text = helper_text .. string.format(" (%d / %d)", self.dict_mgr_page, total_pages)
            end
            items[#items + 1] = TextWidget:new{
                text = helper_text,
                face = self:getUiFace(math.max(13, sizes.banner_px - 3)),
                fgcolor = COLOR_TEXT_MUTED,
                max_width = inner_w,
            }
            items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(8) }

            local start_idx = (self.dict_mgr_page - 1) * per_page + 1
            local end_idx = math.min(#dicts, start_idx + per_page - 1)
            local card_pad_h = Screen:scaleBySize(14)
            local card_inner_w = math.max(140, inner_w - card_pad_h * 2 - Screen:scaleBySize(2))
            local pill_w = math.min(Screen:scaleBySize(118), math.floor(card_inner_w * 0.30))
            local gap_w = Screen:scaleBySize(10)
            local left_w = math.max(80, card_inner_w - pill_w - gap_w)

            local native_platform = self:getNativePlatform()
            local android_target = (native_platform == "android") and self:getAndroidNativeTarget() or nil
            for i = start_idx, end_idx do
                local dict_name = dicts[i]
                local is_on = not disabled[dict_name]
                local builtin_entry = data.builtin_by_name[dict_name]
                local ext_entry = data.external_by_name[dict_name]
                local primary_entry = builtin_entry or ext_entry
                local display_name = self:catalogAliasFor(dict_name, self._dictionary_scan_cache)
                    or self:displayDictionaryName(dict_name)

                local meta_parts = {}
                if primary_entry and primary_entry.wordcount and primary_entry.wordcount > 0
                    and self.dict_mgr and self.dict_mgr.formatEntryCount then
                    meta_parts[#meta_parts + 1] = self.dict_mgr.formatEntryCount(primary_entry.wordcount) .. self:t(" entries")
                end
                if primary_entry and primary_entry.size_bytes and primary_entry.size_bytes > 0
                    and self.dict_mgr and self.dict_mgr.formatSize then
                    meta_parts[#meta_parts + 1] = self.dict_mgr.formatSize(primary_entry.size_bytes)
                end
                if builtin_entry and not ext_entry then
                    meta_parts[#meta_parts + 1] = self:t("Built-in")
                elseif ext_entry then
                    meta_parts[#meta_parts + 1] = self:t("KOReader")
                end
                if android_target and android_target.dir and primary_entry
                    and self.dict_mgr and self.dict_mgr.hasNativeAndroidExport
                    and self.dict_mgr:hasNativeAndroidExport(primary_entry, android_target.dir) then
                    meta_parts[#meta_parts + 1] = self:t("Native")
                end
                local cached_upd = ext_entry and self.dict_mgr and self.dict_mgr.findCachedUpdateForEntry
                    and self.dict_mgr:findCachedUpdateForEntry(ext_entry) or nil
                if cached_upd then
                    meta_parts[#meta_parts + 1] = "★ " .. self:t("Update available")
                end

                local open_details = function()
                    self:openDictionaryDetails(dict_name, builtin_entry, ext_entry, disabled)
                end
                local toggle_cb = function()
                    self:toggleDictionary(dict_name)
                    self:rebuildUI()
                end

                local left_group = FrameContainer:new{
                    width = left_w,
                    bordersize = 0,
                    padding = 0,
                    margin = 0,
                    background = nil,
                    VerticalGroup:new{
                        align = "left",
                        TextWidget:new{
                            text = display_name,
                            face = self:getUiFace(sizes.ui_px),
                            bold = is_on,
                            fgcolor = is_on and Blitbuffer.COLOR_BLACK or COLOR_TEXT_MUTED,
                            max_width = left_w,
                        },
                        VerticalSpan:new{ width = Screen:scaleBySize(4) },
                        TextWidget:new{
                            text = table.concat(meta_parts, " · "),
                            face = self:getUiFace(math.max(14, sizes.banner_px - 2)),
                            fgcolor = COLOR_TEXT_MUTED,
                            max_width = left_w,
                        },
                    },
                }
                local left_tap = TappableBox:new{
                    left_group,
                    on_tap = open_details,
                    on_hold = open_details,
                }

                local status_pill = buildPillButton(
                    is_on and ("✓ " .. self:t("In use")) or self:t("Paused"),
                    is_on and {
                        width = pill_w,
                        bordersize = 2, -- unscaled_size_check: ignore
                        color = Blitbuffer.COLOR_BLACK,
                        background = Blitbuffer.COLOR_WHITE,
                        bold = true,
                    } or {
                        width = pill_w,
                        bordersize = 1, -- unscaled_size_check: ignore
                        color = Blitbuffer.COLOR_GRAY,
                        background = Blitbuffer.COLOR_LIGHT_GRAY,
                        bold = false,
                    },
                    toggle_cb
                )

                local card_row = HorizontalGroup:new{
                    align = "center",
                    left_tap,
                    HorizontalSpan:new{ width = gap_w },
                    status_pill,
                }
                local card = makeCard(card_row, inner_w, {
                    radius = 12, -- unscaled_size_check: ignore
                    bordersize = 1, -- unscaled_size_check: ignore
                    color = is_on and Blitbuffer.COLOR_DARK_GRAY or Blitbuffer.COLOR_LIGHT_GRAY,
                    padding_top = 9,
                    padding_bottom = 9,
                    padding_left = 14,
                    padding_right = 14,
                })
                items[#items + 1] = card
                items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(7) }

                state_snapshot.installed_cards[#state_snapshot.installed_cards + 1] = {
                    dict_name = dict_name,
                    display_name = display_name,
                    meta = table.concat(meta_parts, " · "),
                    is_on = is_on,
                    is_builtin = (builtin_entry ~= nil and ext_entry == nil),
                    tap_callback = open_details,
                    hold_callback = open_details,
                    toggle_callback = toggle_cb,
                }
            end

            if self.dict_mgr_page == total_pages and (end_idx - start_idx + 1) < per_page then
                local add_border = Screen:scaleBySize(1)
                local add_pad_h = Screen:scaleBySize(10)
                local add_inner_w = math.max(80, inner_w - (add_border + add_pad_h) * 2)
                local add_btn = makeButtonTransparent(Button:new{
                    text = self:t("Download more dictionaries"),
                    text_font_face = ui_face_name,
                    text_font_size = math.min(sizes.ui_px, 20),
                    width = add_inner_w,
                    max_width = math.max(80, add_inner_w - Screen:scaleBySize(32)),
                    bordersize = 0,
                    padding_v = Screen:scaleBySize(10),
                    padding_h = Screen:scaleBySize(8),
                    margin = 0,
                    show_parent = self,
                    callback = primary_dl_cb,
                })
                if add_btn.label_container and add_btn.label_widget then
                    local ok_ic, add_icon = pcall(function()
                        return IconWidget:new{
                            icon = "plus",
                            width = Screen:scaleBySize(18),
                            height = Screen:scaleBySize(18),
                            alpha = true,
                        }
                    end)
                    if ok_ic and add_icon then
                        add_btn.label_container[1] = HorizontalGroup:new{
                            align = "center",
                            add_icon,
                            HorizontalSpan:new{ width = Screen:scaleBySize(8) },
                            add_btn.label_widget,
                        }
                    end
                end
                state_snapshot.add_more_callback = primary_dl_cb
                items[#items + 1] = makeCard(add_btn, inner_w, {
                    radius = 12, -- unscaled_size_check: ignore
                    bordersize = 1, -- unscaled_size_check: ignore
                    color = Blitbuffer.COLOR_GRAY,
                    padding_top = 2,
                    padding_bottom = 2,
                    padding_left = 10,
                    padding_right = 10,
                })
            end
        end
    elseif active_tab == "official" then
        items[#items + 1] = TextBoxWidget:new{
            text = self:t("Free MOE dictionaries · works offline after download"),
            face = self:getUiFace(math.max(14, sizes.banner_px - 2)),
            fgcolor = COLOR_TEXT_MUTED,
            width = inner_w,
            alignment = "left",
        }
        local kobo_status = (self:getNativePlatform() == "kobo") and self:getKoboNativeStatus() or nil
        if kobo_status then
            local kobo_line
            if kobo_status.installed and kobo_status.meta and kobo_status.meta.bookname then
                kobo_line = string.format(
                    self:t("Kobo native slot: %s (%s)"),
                    kobo_status.meta.bookname,
                    kobo_status.filename or ""
                )
            elseif kobo_status.installed then
                kobo_line = string.format(
                    self:t("Kobo native slot: Custom file (%s)"),
                    kobo_status.filename or ""
                )
            else
                kobo_line = self:t("Kobo native slot: Not set (tap a dictionary below to install)")
            end
            items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(4) }
            items[#items + 1] = TextBoxWidget:new{
                text = kobo_line,
                face = self:getUiFace(math.max(13, sizes.banner_px - 3)),
                fgcolor = COLOR_TEXT_MUTED,
                width = inner_w,
                alignment = "left",
            }
        end
        items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(10) }

        local manifest = self.dict_mgr and self.dict_mgr.getCachedOfficialManifest
            and self.dict_mgr:getCachedOfficialManifest() or nil

        if not manifest then
            local card_inner_w = math.max(140, inner_w - Screen:scaleBySize(40))
            local msg
            if self.dict_mgr_fetch_err == "wifi_off" then
                msg = self:t("Wi-Fi is off. On Kobo, please turn on Wi-Fi in Kobo's home screen before opening KOReader, then tap Retry.")
            elseif self.dict_mgr_fetch_err == "cancelled" then
                msg = self:t("Update check cancelled. Tap Retry when you are ready.")
            elseif self.dict_mgr_fetch_err then
                msg = self:t("Could not load the dictionary list. Connect to Wi-Fi and tap Retry.")
            else
                msg = self:t("Checking available dictionaries...")
            end
            local retry_cb = function()
                self:openOfficialDownloads({ force_refresh = true })
            end
            local guide_cb = function()
                self:openDictGuide(true)
            end
            state_snapshot.retry_callback = retry_cb

            local btn_w = math.min(Screen:scaleBySize(150), math.floor((card_inner_w - Screen:scaleBySize(12)) / 2))
            local retry_btn = buildPillButton(self:t("Retry"), {
                width = btn_w,
                bordersize = 2, -- unscaled_size_check: ignore
                color = Blitbuffer.COLOR_BLACK,
                bold = true,
            }, retry_cb)
            local guide_btn = buildPillButton(self:t("Import guide"), {
                width = btn_w,
                bordersize = 1, -- unscaled_size_check: ignore
                color = Blitbuffer.COLOR_GRAY,
            }, guide_cb)

            local err_body = VerticalGroup:new{
                align = "center",
                TextBoxWidget:new{
                    text = msg,
                    face = self:getUiFace(sizes.ui_px),
                    fgcolor = COLOR_TEXT_MUTED,
                    width = card_inner_w,
                    alignment = "center",
                },
                VerticalSpan:new{ width = Screen:scaleBySize(18) },
                HorizontalGroup:new{
                    align = "center",
                    retry_btn,
                    HorizontalSpan:new{ width = Screen:scaleBySize(12) },
                    guide_btn,
                },
            }
            items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(14) }
            items[#items + 1] = makeCard(err_body, inner_w, {
                radius = 14, -- unscaled_size_check: ignore
                bordersize = 1, -- unscaled_size_check: ignore
                color = Blitbuffer.COLOR_GRAY,
                padding = 22, -- unscaled_size_check: ignore
            })
        else
            local locale = self:getActiveLocaleKey()
            local scanned = self:getScannedDicts()
            local reconciled = self.dict_mgr:reconcileOfficialManifest(manifest, scanned)

            local card_pad_h = Screen:scaleBySize(14)
            local card_inner_w = math.max(140, inner_w - card_pad_h * 2 - Screen:scaleBySize(2))
            local pill_w = math.min(Screen:scaleBySize(118), math.floor(card_inner_w * 0.30))
            local gap_w = Screen:scaleBySize(10)
            local left_w = math.max(80, card_inner_w - pill_w - gap_w)

            for i = 1, #reconciled do
                local item = reconciled[i]
                local title = self.dict_mgr.localizedManifestField(item.title_i18n, locale, item.bookname)
                local summary = self.dict_mgr.localizedManifestField(item.summary_i18n, locale, "")
                local title_line = (item.recommended and ("★ " .. title) or title)

                local meta_parts = {}
                if item.wordcount and item.wordcount > 0 and self.dict_mgr.formatEntryCount then
                    meta_parts[#meta_parts + 1] = self.dict_mgr.formatEntryCount(item.wordcount) .. self:t(" entries")
                end
                if item.zip_size_bytes and item.zip_size_bytes > 0 and self.dict_mgr.formatSize then
                    meta_parts[#meta_parts + 1] = self.dict_mgr.formatSize(item.zip_size_bytes)
                end
                if item.status == "update_available" and item.version and item.version ~= "" then
                    meta_parts[#meta_parts + 1] = item.version
                end
                if kobo_status and kobo_status.installed
                    and kobo_status.meta and kobo_status.meta.id == item.id then
                    meta_parts[#meta_parts + 1] = self:t("Kobo native")
                end

                local open_confirm = function()
                    self:openOfficialDictConfirm(item, {})
                end

                local text_nodes = {
                    align = "left",
                    TextBoxWidget:new{
                        text = title_line,
                        face = self:getUiFace(sizes.ui_px),
                        bold = true,
                        fgcolor = Blitbuffer.COLOR_BLACK,
                        width = left_w,
                        alignment = "left",
                    },
                }
                if summary ~= "" then
                    text_nodes[#text_nodes + 1] = VerticalSpan:new{ width = Screen:scaleBySize(3) }
                    text_nodes[#text_nodes + 1] = TextBoxWidget:new{
                        text = summary,
                        face = self:getUiFace(math.max(14, sizes.banner_px - 1)),
                        fgcolor = COLOR_TEXT_MUTED,
                        width = left_w,
                        alignment = "left",
                    }
                end
                if #meta_parts > 0 then
                    text_nodes[#text_nodes + 1] = VerticalSpan:new{ width = Screen:scaleBySize(3) }
                    text_nodes[#text_nodes + 1] = TextBoxWidget:new{
                        text = table.concat(meta_parts, " · "),
                        face = self:getUiFace(math.max(13, sizes.banner_px - 2)),
                        fgcolor = COLOR_TEXT_MUTED,
                        width = left_w,
                        alignment = "left",
                    }
                end

                local left_tap = TappableBox:new{
                    VerticalGroup:new(text_nodes),
                    on_tap = open_confirm,
                    on_hold = open_confirm,
                }

                local pill_text, pill_opts
                if item.status == "update_available" then
                    pill_text = self:t("Update available")
                    pill_opts = {
                        width = pill_w,
                        bordersize = 2, -- unscaled_size_check: ignore
                        color = Blitbuffer.COLOR_BLACK,
                        background = Blitbuffer.COLOR_LIGHT_GRAY,
                        bold = true,
                    }
                elseif item.status == "installed" then
                    pill_text = "✓ " .. self:t("Installed")
                    pill_opts = {
                        width = pill_w,
                        bordersize = 1, -- unscaled_size_check: ignore
                        color = Blitbuffer.COLOR_GRAY,
                        background = Blitbuffer.COLOR_WHITE,
                        bold = false,
                    }
                else
                    pill_text = self:t("Download")
                    pill_opts = {
                        width = pill_w,
                        bordersize = 2, -- unscaled_size_check: ignore
                        color = Blitbuffer.COLOR_BLACK,
                        background = Blitbuffer.COLOR_WHITE,
                        bold = true,
                    }
                end
                local action_pill = buildPillButton(pill_text, pill_opts, open_confirm)

                local card = makeCard(
                    HorizontalGroup:new{
                        align = "center",
                        left_tap,
                        HorizontalSpan:new{ width = gap_w },
                        action_pill,
                    },
                    inner_w,
                    {
                        radius = 12, -- unscaled_size_check: ignore
                        bordersize = 1, -- unscaled_size_check: ignore
                        color = (item.status == "installed") and Blitbuffer.COLOR_LIGHT_GRAY or Blitbuffer.COLOR_DARK_GRAY,
                        padding_top = 11,
                        padding_bottom = 11,
                        padding_left = 14,
                        padding_right = 14,
                    }
                )
                items[#items + 1] = card
                items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(10) }

                state_snapshot.official_cards[#state_snapshot.official_cards + 1] = {
                    id = item.id,
                    title = title_line,
                    summary = summary,
                    status = item.status,
                    pill_text = pill_text,
                    callback = open_confirm,
                }
            end
        end
    elseif active_tab == "curated" then
        local cur_cat = self.dict_mgr_curated_cat or self:defaultCuratedCategory()
        self.dict_mgr_curated_cat = cur_cat
        local curated_items, available = self.dict_mgr.loadCuratedCatalog(cur_cat, self.curated_catalog_override)

        local filter_defs = {
            { key = "all", label = self:t("Filter: All") },
            { key = "zh", label = self:t("Filter: ZH") },
            { key = "en", label = self:t("Filter: EN") },
            { key = "ja_ko", label = self:t("Filter: JA/KO") },
        }
        local f_gap = Screen:scaleBySize(8)
        local f_pill_w = math.max(58, math.floor((inner_w - f_gap * (#filter_defs - 1)) / #filter_defs))
        local filter_row_items = { align = "center" }
        for i = 1, #filter_defs do
            local fd = filter_defs[i]
            local is_cur = (cur_cat == fd.key)
            local f_cb = function()
                self.dict_mgr_curated_cat = fd.key
                self.dict_mgr_curated_page = 1
                self:rebuildUI()
            end
            state_snapshot.curated_filters[i] = {
                key = fd.key,
                label = fd.label,
                active = is_cur,
                callback = f_cb,
            }
            if i > 1 then
                filter_row_items[#filter_row_items + 1] = HorizontalSpan:new{ width = f_gap }
            end
            filter_row_items[#filter_row_items + 1] = buildPillButton(
                is_cur and ("✓ " .. fd.label) or fd.label,
                is_cur and {
                    width = f_pill_w,
                    bordersize = 2, -- unscaled_size_check: ignore
                    color = Blitbuffer.COLOR_BLACK,
                    background = Blitbuffer.COLOR_LIGHT_GRAY,
                    bold = true,
                } or {
                    width = f_pill_w,
                    bordersize = 1, -- unscaled_size_check: ignore
                    color = Blitbuffer.COLOR_GRAY,
                    background = Blitbuffer.COLOR_WHITE,
                    bold = false,
                },
                f_cb
            )
        end
        items[#items + 1] = HorizontalGroup:new(filter_row_items)
        items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(10) }

        if not available or #curated_items == 0 then
            local card_inner_w = math.max(140, inner_w - Screen:scaleBySize(40))
            local empty_msg = (not available)
                and self:t("Catalog unavailable on this KOReader build.")
                or self:t("No matching dictionaries in this category.")
            items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(12) }
            items[#items + 1] = makeCard(
                TextBoxWidget:new{
                    text = empty_msg,
                    face = self:getUiFace(sizes.ui_px),
                    fgcolor = COLOR_TEXT_MUTED,
                    width = card_inner_w,
                    alignment = "center",
                },
                inner_w,
                { radius = 14, bordersize = 1, color = Blitbuffer.COLOR_GRAY, padding = 22 } -- unscaled_size_check: ignore
            )
        else
            local per_page = self:dictManagerCuratedPerPage()
            local total_pages = math.max(1, math.ceil(#curated_items / per_page))
            local cur_page = self.dict_mgr_curated_page or 1
            if cur_page > total_pages then cur_page = total_pages end
            if cur_page < 1 then cur_page = 1 end
            self.dict_mgr_curated_page = cur_page
            state_snapshot.curated_category = cur_cat
            state_snapshot.curated_page = cur_page
            state_snapshot.curated_total_pages = total_pages

            local helper_line = self:t("Curated from KOReader · More in Dictionary settings")
            items[#items + 1] = TextWidget:new{
                text = helper_line,
                face = self:getUiFace(math.max(13, sizes.banner_px - 3)),
                fgcolor = COLOR_TEXT_MUTED,
                max_width = inner_w,
            }
            items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(6) }

            -- Map installed names & aliases to mark already-installed catalog entries
            local installed_names = {}
            for i = 1, #dicts do
                local dname = dicts[i]
                installed_names[dname:lower()] = true
                local alias = self:catalogAliasFor(dname, self._dictionary_scan_cache)
                if type(alias) == "string" and alias ~= "" then
                    installed_names[alias:lower()] = true
                end
            end

            local start_idx = (cur_page - 1) * per_page + 1
            local end_idx = math.min(#curated_items, start_idx + per_page - 1)
            local card_pad_h = Screen:scaleBySize(14)
            local card_inner_w = math.max(140, inner_w - card_pad_h * 2 - Screen:scaleBySize(2))
            local pill_w = math.min(Screen:scaleBySize(112), math.floor(card_inner_w * 0.28))
            local gap_w = Screen:scaleBySize(10)
            local left_w = math.max(80, card_inner_w - pill_w - gap_w)

            for i = start_idx, end_idx do
                local item = curated_items[i]
                local dir_label = item.dir_tag and self:t(item.dir_tag) or ""
                local short_name = truncateUtf8(item.name or "", 38)
                local title_line = (item.recommended and ("★ " .. short_name) or short_name)
                local is_installed = installed_names[(item.name or ""):lower()] == true

                local meta_parts = {}
                if dir_label ~= "" then
                    meta_parts[#meta_parts + 1] = "[" .. dir_label .. "]"
                end
                if item.entries and item.entries > 0 and self.dict_mgr.formatEntryCount then
                    meta_parts[#meta_parts + 1] = self.dict_mgr.formatEntryCount(item.entries) .. self:t(" entries")
                end
                if item.license and item.license ~= "" then
                    meta_parts[#meta_parts + 1] = truncateUtf8(item.license, 22)
                end

                local open_confirm = function()
                    self:openCuratedDictConfirm(item)
                end

                local left_tap = TappableBox:new{
                    FrameContainer:new{
                        width = left_w,
                        bordersize = 0,
                        padding = 0,
                        margin = 0,
                        background = nil,
                        VerticalGroup:new{
                            align = "left",
                            TextWidget:new{
                                text = title_line,
                                face = self:getUiFace(sizes.ui_px),
                                bold = true,
                                fgcolor = Blitbuffer.COLOR_BLACK,
                                max_width = left_w,
                            },
                            VerticalSpan:new{ width = Screen:scaleBySize(3) },
                            TextWidget:new{
                                text = table.concat(meta_parts, " · "),
                                face = self:getUiFace(math.max(13, sizes.banner_px - 2)),
                                fgcolor = COLOR_TEXT_MUTED,
                                max_width = left_w,
                            },
                        },
                    },
                    on_tap = open_confirm,
                    on_hold = open_confirm,
                }

                local pill_text = is_installed and ("✓ " .. self:t("Installed")) or self:t("Download")
                local action_pill = buildPillButton(
                    pill_text,
                    is_installed and {
                        width = pill_w,
                        bordersize = 1, -- unscaled_size_check: ignore
                        color = Blitbuffer.COLOR_GRAY,
                        background = Blitbuffer.COLOR_WHITE,
                        bold = false,
                    } or {
                        width = pill_w,
                        bordersize = 2, -- unscaled_size_check: ignore
                        color = Blitbuffer.COLOR_BLACK,
                        background = Blitbuffer.COLOR_WHITE,
                        bold = true,
                    },
                    open_confirm
                )

                local card = makeCard(
                    HorizontalGroup:new{
                        align = "center",
                        left_tap,
                        HorizontalSpan:new{ width = gap_w },
                        action_pill,
                    },
                    inner_w,
                    {
                        radius = 12, -- unscaled_size_check: ignore
                        bordersize = 1, -- unscaled_size_check: ignore
                        color = is_installed and Blitbuffer.COLOR_LIGHT_GRAY or Blitbuffer.COLOR_DARK_GRAY,
                        padding_top = 6,
                        padding_bottom = 6,
                        padding_left = 14,
                        padding_right = 14,
                    }
                )
                items[#items + 1] = card
                items[#items + 1] = VerticalSpan:new{ width = Screen:scaleBySize(5) }

                state_snapshot.curated_cards[#state_snapshot.curated_cards + 1] = {
                    name = item.name,
                    title = title_line,
                    meta = table.concat(meta_parts, " · "),
                    recommended = item.recommended,
                    installed = is_installed,
                    pill_text = pill_text,
                    callback = open_confirm,
                }
            end
        end
    end

    self.last_dict_mgr_state = state_snapshot

    return FrameContainer:new{
        width = content_w,
        height = body_h,
        bordersize = 0,
        padding_top = 0,
        padding_bottom = 0,
        padding_left = outer_pad,
        padding_right = outer_pad,
        margin = 0,
        background = Blitbuffer.COLOR_WHITE,
        VerticalGroup:new(items),
    }
end

function ZhDictWindow:buildDictListBody(content_w, body_h)
    local sizes = self:getFontSizes()
    local entries = self:buildDictEntries()
    if #entries == 0 then
        local card_w = math.max(180, math.floor(content_w * 0.88))
        local pad = Screen:scaleBySize(18)
        local text = table.concat({
            self:t("No dictionaries found"),
            "",
            self:t("No StarDict dictionaries found in data/dict."),
            "",
            self:t("StarDict dictionary path: koreader/data/dict/"),
        }, "\n")
        local box = TextBoxWidget:new{
            text = text,
            face = self:getUiFace(sizes.ui_px),
            width = math.max(100, card_w - pad * 2),
            alignment = "center",
        }
        return CenterContainer:new{
            dimen = Geom:new{ w = content_w, h = body_h },
            makeCard(box, card_w, { radius = 12, bordersize = 1, color = Blitbuffer.COLOR_GRAY, padding = 18 }), -- unscaled_size_check: ignore
        }
    end

    local opts = self.get_options()
    local active = (type(opts.active_dict) == "string" and opts.active_dict ~= "") and opts.active_dict or nil

    local approx_header_h = Screen:scaleBySize(64)
    local list_h = math.max(100, body_h - approx_header_h)
    local per_page = self:listRowsPerPage(list_h)
    local total_pages = math.max(1, math.ceil(#entries / per_page))
    if self.dict_page > total_pages then
        self.dict_page = total_pages
    end
    if self.dict_page < 1 then
        self.dict_page = 1
    end

    local header_title = self:t("Choose a dictionary")
    if total_pages > 1 then
        header_title = header_title .. string.format(" (%d / %d)", self.dict_page, total_pages)
    end
    local header = self:buildSectionHeader(content_w, header_title, self:t("Tap any dictionary to start typing right away"))

    local builtin_by_name = {}
    local external_by_name = {}
    if self.dict_mgr then
        local scanned = self:getScannedDicts()
        for i = 1, #scanned do
            local scanned_entry = scanned[i]
            if scanned_entry.is_builtin then
                builtin_by_name[scanned_entry.name] = scanned_entry
            elseif not external_by_name[scanned_entry.name] then
                external_by_name[scanned_entry.name] = scanned_entry
            end
        end
    end

    local outer_pad = Screen:scaleBySize(10)
    local card_w = math.max(100, content_w - outer_pad * 2)
    local card_border = Screen:scaleBySize(1)
    local table_w = math.max(80, card_w - (card_border + Screen:scaleBySize(4)) * 2)
    local start_idx = (self.dict_page - 1) * per_page + 1
    local end_idx = math.min(#entries, start_idx + per_page - 1)
    local rows = {}
    for i = start_idx, end_idx do
        local entry = entries[i]
        local is_active = (entry.dict_name == active)
        local display_label
        if is_active then
            display_label = "● " .. string.format(self:t("%s (%s)"), entry.label, self:t("In use"))
        elseif entry.dict_name == nil then
            display_label = "◆ " .. string.format(self:t("%s (%s)"), entry.label, self:t("All installed dictionaries"))
        else
            display_label = "○ " .. entry.label
        end
        local hold_cb = nil
        if entry.dict_name ~= nil then
            local ext_entry = external_by_name[entry.dict_name]
            local builtin_entry = builtin_by_name[entry.dict_name]
            hold_cb = function()
                self:openDictionaryDetails(
                    entry.dict_name,
                    builtin_entry,
                    ext_entry,
                    self.get_options().disabled_dicts or {}
                )
            end
        end
        rows[#rows + 1] = {
            {
                text = display_label,
                align = "left",
                callback = function()
                    self:selectDictionary(entry.dict_name, true)
                end,
                hold_callback = hold_cb,
            },
        }
    end

    applyButtonStyle(rows, sizes.ui_px, self:getUiFaceName())
    local table_widget = ButtonTable:new{
        width = table_w,
        buttons = rows,
        show_parent = self,
    }
    local card_wrap = FrameContainer:new{
        width = content_w,
        bordersize = 0,
        padding_top = 0,
        padding_bottom = Screen:scaleBySize(6),
        padding_left = outer_pad,
        padding_right = outer_pad,
        margin = 0,
        background = Blitbuffer.COLOR_WHITE,
        makeCard(table_widget, card_w, {
            radius = 12, -- unscaled_size_check: ignore
            bordersize = 1, -- unscaled_size_check: ignore
            color = Blitbuffer.COLOR_GRAY,
            padding_top = 8,
            padding_bottom = 8,
            padding_left = 4,
            padding_right = 4,
        }),
    }
    return FrameContainer:new{
        width = content_w,
        height = body_h,
        bordersize = 0,
        padding = 0,
        margin = 0,
        background = Blitbuffer.COLOR_WHITE,
        VerticalGroup:new{
            align = "left",
            header,
            card_wrap,
        },
    }
end

function ZhDictWindow:buildWordListBody(content_w, body_h, store, page_key, title_key, empty_lines, banner_key)
    local sizes = self:getFontSizes()
    local items = store and store:list() or {}
    if #items == 0 then
        local card_w = math.max(180, math.floor(content_w * 0.88))
        local pad = Screen:scaleBySize(18)
        local card_border = Screen:scaleBySize(1)
        local inner_w = math.max(100, card_w - pad * 2 - card_border * 2)
        local box = TextBoxWidget:new{
            text = table.concat(empty_lines, "\n"),
            face = self:getUiFace(sizes.ui_px),
            width = inner_w,
            alignment = "center",
        }
        local tip = TextBoxWidget:new{
            text = self:t("Tips: tap underlined words in definitions to jump, or long-press ★ to open Favorites."),
            face = self:getUiFace(math.max(14, sizes.banner_px - 1)),
            fgcolor = COLOR_TEXT_MUTED,
            width = inner_w,
            alignment = "center",
        }
        local home_btn_w = math.min(inner_w, Screen:scaleBySize(220))
        local home_btn_inner_w = math.max(60, home_btn_w - (Screen:scaleBySize(1) + Screen:scaleBySize(4)) * 2)
        local home_btn = makeCard(makeButtonTransparent(Button:new{
            text = self:t("Go to Home"),
            text_font_face = self:getUiFaceName(),
            text_font_size = sizes.ui_px,
            width = home_btn_inner_w,
            bordersize = 0,
            padding_v = Screen:scaleBySize(6),
            padding_h = Screen:scaleBySize(14),
            margin = 0,
            show_parent = self,
            callback = function()
                self.view_mode = "home"
                self:rebuildUI()
            end,
        }), home_btn_w, {
            radius = 12, -- unscaled_size_check: ignore
            bordersize = 1, -- unscaled_size_check: ignore
            color = Blitbuffer.COLOR_DARK_GRAY,
            padding_top = 2,
            padding_bottom = 2,
            padding_left = 4,
            padding_right = 4,
        })
        local card_content = VerticalGroup:new{
            align = "center",
            box,
            VerticalSpan:new{ width = Screen:scaleBySize(14) },
            home_btn,
            VerticalSpan:new{ width = Screen:scaleBySize(14) },
            tip,
        }
        return CenterContainer:new{
            dimen = Geom:new{ w = content_w, h = body_h },
            makeCard(card_content, card_w, { radius = 12, bordersize = 1, color = Blitbuffer.COLOR_GRAY, padding = 18 }), -- unscaled_size_check: ignore
        }
    end

    local approx_header_h = Screen:scaleBySize(64)
    local list_h = math.max(100, body_h - approx_header_h)
    local per_page = self:listRowsPerPage(list_h)
    local total_pages = math.max(1, math.ceil(#items / per_page))
    local cur_page = self[page_key] or 1
    if cur_page > total_pages then
        cur_page = total_pages
    end
    if cur_page < 1 then
        cur_page = 1
    end
    self[page_key] = cur_page

    local header_title = self:t(title_key)
    if total_pages > 1 then
        header_title = header_title .. string.format(" (%d / %d)", cur_page, total_pages)
    end
    local header = self:buildSectionHeader(content_w, header_title, self:t(banner_key))

    local outer_pad = Screen:scaleBySize(10)
    local card_w = math.max(100, content_w - outer_pad * 2)
    local card_border = Screen:scaleBySize(1)
    local table_w = math.max(80, card_w - (card_border + Screen:scaleBySize(4)) * 2)
    local start_idx = (cur_page - 1) * per_page + 1
    local end_idx = math.min(#items, start_idx + per_page - 1)
    local rows = {}
    for i = start_idx, end_idx do
        local word = items[i]
        rows[#rows + 1] = {
            {
                text = word,
                align = "left",
                callback = function()
                    self:performLookup(word, true)
                end,
                hold_callback = function()
                    if store then
                        store:remove(word)
                        self:rebuildUI()
                    end
                end,
            },
        }
    end

    applyButtonStyle(rows, sizes.ui_px, self:getUiFaceName())
    local table_widget = ButtonTable:new{
        width = table_w,
        buttons = rows,
        show_parent = self,
    }
    local card_wrap = FrameContainer:new{
        width = content_w,
        bordersize = 0,
        padding_top = 0,
        padding_bottom = Screen:scaleBySize(6),
        padding_left = outer_pad,
        padding_right = outer_pad,
        margin = 0,
        background = Blitbuffer.COLOR_WHITE,
        makeCard(table_widget, card_w, {
            radius = 12, -- unscaled_size_check: ignore
            bordersize = 1, -- unscaled_size_check: ignore
            color = Blitbuffer.COLOR_GRAY,
            padding_top = 8,
            padding_bottom = 8,
            padding_left = 4,
            padding_right = 4,
        }),
    }
    return FrameContainer:new{
        width = content_w,
        height = body_h,
        bordersize = 0,
        padding = 0,
        margin = 0,
        background = Blitbuffer.COLOR_WHITE,
        VerticalGroup:new{
            align = "left",
            header,
            card_wrap,
        },
    }
end

function ZhDictWindow:buildHistoryBody(content_w, body_h)
    return self:buildWordListBody(content_w, body_h, self.history, "history_page", "Recent lookups", {
        self:t("No lookup history yet"),
        "",
        self:t("Tap the search bar above to look up a Chinese word."),
    }, "Tap to re-lookup, long-press to remove:")
end

function ZhDictWindow:buildFavoritesBody(content_w, body_h)
    return self:buildWordListBody(content_w, body_h, self.favorites, "favorites_page", "Favorites", {
        self:t("No saved words yet"),
        "",
        self:t("Tap 'Save' on any definition to keep words here."),
    }, "Tap to re-lookup, long-press to remove:")
end

function ZhDictWindow:buildFooterButtons(body_h)
    local home_btn = {
        icon = "home",
        icon_width = Screen:scaleBySize(24),
        icon_height = Screen:scaleBySize(24),
        width = Screen:scaleBySize(52),
        callback = function()
            self.view_mode = "home"
            self:rebuildUI()
        end,
    }
    local footer_icon_seq = 0
    local function withIcon(spec, icon_name)
        footer_icon_seq = footer_icon_seq + 1
        spec.id = "zhdict_footer_icon_" .. tostring(footer_icon_seq)
        spec.icon = icon_name
        spec.icon_width = Screen:scaleBySize(20)
        spec.icon_height = Screen:scaleBySize(20)
        return spec
    end

    if self.view_mode == "settings" then
        return {
            {
                withIcon({
                    text = self:t("Back"),
                    callback = function()
                        self.view_mode = self.settings_return_view or "home"
                        self:rebuildUI()
                    end,
                }, "chevron.left"),
                withIcon({
                    text = self:t("Manage all dicts"),
                    callback = function()
                        self:openDictionaryPicker()
                    end,
                }, "appbar.menu"),
                withIcon({
                    text = self:t("Guide"),
                    callback = function()
                        self:openDictGuide()
                    end,
                }, "info"),
                home_btn,
            },
        }
    end

    if self.view_mode == "guide" then
        local back_label = self.guide_return_to_picker and self:t("Back") or self:t("Close")
        local back_cb = function()
            if self.guide_return_to_picker then
                self:openDictionaryPicker(true)
            else
                self.view_mode = self.guide_return_view or "home"
                self:rebuildUI()
            end
        end
        local row = {
            withIcon({
                text = back_label,
                callback = back_cb,
            }, "chevron.left"),
        }
        if not self.guide_return_to_picker then
            row[#row + 1] = withIcon({
                text = self:t("Manage all dicts"),
                callback = function()
                    self:openDictionaryPicker()
                end,
            }, "appbar.menu")
        end
        row[#row + 1] = {
            text = self:t("Settings"),
            callback = function()
                self:openSettingsMenu()
            end,
        }
        row[#row + 1] = home_btn
        return { row }
    end

    if self.view_mode == "dict_mgr" then
        local data = self:collectDictManagerData()
        local row = {}
        if self.dict_mgr_tab == "official" then
            row[#row + 1] = {
                text = self:t("Check for updates"),
                callback = function()
                    self:openOfficialDownloads({ force_refresh = true })
                end,
            }
            row[#row + 1] = withIcon({
                text = self:t("Guide"),
                callback = function()
                    self:openDictGuide(true)
                end,
            }, "info")
            row[#row + 1] = home_btn
            return { row }
        elseif self.dict_mgr_tab == "curated" then
            local cur_cat = self.dict_mgr_curated_cat or self:defaultCuratedCategory()
            local curated_items = (self.dict_mgr and self.dict_mgr.loadCuratedCatalog)
                and (self.dict_mgr.loadCuratedCatalog(cur_cat, self.curated_catalog_override) or {}) or {}
            local per_page = self:dictManagerCuratedPerPage()
            local total_pages = math.max(1, math.ceil(#curated_items / per_page))
            local cur_page = math.max(1, math.min(total_pages, self.dict_mgr_curated_page or 1))
            if total_pages > 1 then
                row[#row + 1] = withIcon({
                    text = self:t("Prev page"),
                    enabled = cur_page > 1,
                    callback = function()
                        self:onPrevResult()
                    end,
                }, "chevron.left")
                row[#row + 1] = {
                    text = string.format("%d / %d", cur_page, total_pages),
                    enabled = false,
                }
                row[#row + 1] = withIcon({
                    text = self:t("Next page"),
                    enabled = cur_page < total_pages,
                    callback = function()
                        self:onNextResult()
                    end,
                }, "chevron.right")
            else
                row[#row + 1] = {
                    text = self:t("Refresh"),
                    callback = function()
                        if self.backend then
                            if self.backend.clearCache then
                                self.backend:clearCache()
                            end
                            self.backend:listDictionaries(true)
                        end
                        self:refreshKoreaderDictionaries()
                        self._dictionary_scan_cache = nil
                        self:rebuildUI()
                    end,
                }
                row[#row + 1] = withIcon({
                    text = self:t("Guide"),
                    callback = function()
                        self:openDictGuide(true)
                    end,
                }, "info")
            end
            row[#row + 1] = home_btn
            return { row }
        end

        local per_page = self:dictManagerInstalledPerPage()
        local total_pages = math.max(1, math.ceil(#data.dicts / per_page))
        local cur_inst_page = math.max(1, math.min(total_pages, self.dict_mgr_page or 1))
        if total_pages > 1 then
            row[#row + 1] = withIcon({
                text = self:t("Prev page"),
                enabled = cur_inst_page > 1,
                callback = function()
                    self:onPrevResult()
                end,
            }, "chevron.left")
            row[#row + 1] = {
                text = string.format("%d / %d", cur_inst_page, total_pages),
                enabled = false,
            }
            row[#row + 1] = withIcon({
                text = self:t("Next page"),
                enabled = cur_inst_page < total_pages,
                callback = function()
                    self:onNextResult()
                end,
            }, "chevron.right")
        else
            row[#row + 1] = {
                text = self:t("Refresh"),
                callback = function()
                    if self.backend then
                        if self.backend.clearCache then
                            self.backend:clearCache()
                        end
                        self.backend:listDictionaries(true)
                    end
                    self:refreshKoreaderDictionaries()
                    self._dictionary_scan_cache = nil
                    self._builtin_dict_names = nil
                    self.dict_mgr_page = 1
                    self:rebuildUI()
                end,
            }
            row[#row + 1] = withIcon({
                text = self:t("Guide"),
                callback = function()
                    self:openDictGuide(true)
                end,
            }, "info")
        end
        row[#row + 1] = withIcon({
            text = self:t("More"),
            callback = function()
                self:openDictionaryMoreMenu(data.deletable_entries, data.disabled)
            end,
        }, "appbar.menu")
        row[#row + 1] = home_btn
        return { row }
    end

    if self.view_mode == "dicts" then
        local entries = self:buildDictEntries()
        local per_page = self:listRowsPerPage(math.max(100, body_h - Screen:scaleBySize(38)))
        local total_pages = math.max(1, math.ceil(#entries / per_page))
        local row = {}

        if total_pages > 1 then
            row[#row + 1] = withIcon({
                text = self:t("Prev page"),
                enabled = self.dict_page > 1,
                callback = function()
                    self:onPrevResult()
                end,
            }, "chevron.left")
            row[#row + 1] = withIcon({
                text = self:t("Next page"),
                enabled = self.dict_page < total_pages,
                callback = function()
                    self:onNextResult()
                end,
            }, "chevron.right")
        end
        row[#row + 1] = {
            text = self:t("Refresh"),
            callback = function()
                self.backend:listDictionaries(true)
                self:refreshKoreaderDictionaries()
                self.dict_page = 1
                self:rebuildUI()
            end,
        }
        if self.current_query then
            row[#row + 1] = withIcon({
                text = self:t("Back to result"),
                callback = function()
                    self.view_mode = "result"
                    self:rebuildUI()
                end,
            }, "chevron.left")
        end
        row[#row + 1] = home_btn
        return { row }
    end

    if self.view_mode == "result" then
        local total = #self.results
        if total == 1 then
            return {
                {
                    withIcon({
                        text = self:t("Try another dict"),
                        callback = function()
                            self.view_mode = "dicts"
                            self:rebuildUI()
                        end,
                    }, "appbar.menu"),
                    withIcon({
                        text = self:t("Recent lookups"),
                        callback = function()
                            self.view_mode = "history"
                            self:rebuildUI()
                        end,
                    }, "appbar.navigation"),
                    withIcon({
                        text = self:t("Favorites"),
                        callback = function()
                            self.view_mode = "favorites"
                            self:rebuildUI()
                        end,
                    }, "star.full"),
                    home_btn,
                },
            }
        elseif total > 1 then
            return {
                {
                    withIcon({
                        text = self:t("Prev entry"),
                        enabled = self.result_index > 1,
                        callback = function()
                            self:onPrevResult()
                        end,
                    }, "chevron.left"),
                    {
                        text = string.format("%d / %d ▾", self.result_index, total),
                        callback = function()
                            self:openResultJumpMenu()
                        end,
                    },
                    withIcon({
                        text = self:t("Next entry"),
                        enabled = self.result_index < total,
                        callback = function()
                            self:onNextResult()
                        end,
                    }, "chevron.right"),
                    withIcon({
                        text = self:t("Switch dict"),
                        callback = function()
                            self.view_mode = "dicts"
                            self:rebuildUI()
                        end,
                    }, "appbar.menu"),
                    home_btn,
                },
            }
        end

        local row = {}
        if self.last_exact and self.current_query
            and (not self.last_error or self.last_error == "no_results") then
            row[#row + 1] = {
                text = self:t("Find similar"),
                callback = function()
                    self:performLookup(self.current_query, false)
                end,
            }
        end
        row[#row + 1] = withIcon({
            text = self:t("Try another dict"),
            callback = function()
                self.view_mode = "dicts"
                self:rebuildUI()
            end,
        }, "appbar.menu")
        row[#row + 1] = home_btn
        return { row }
    end

    local is_fav = (self.view_mode == "favorites")
    local store = is_fav and self.favorites or self.history
    local page_key = is_fav and "favorites_page" or "history_page"
    local items = store and store:list() or {}
    local per_page = self:listRowsPerPage(math.max(100, body_h - Screen:scaleBySize(38)))
    local total_pages = math.max(1, math.ceil(#items / per_page))
    local cur_page = self[page_key] or 1
    local row = {}

    if total_pages > 1 then
        row[#row + 1] = withIcon({
            text = self:t("Prev page"),
            enabled = cur_page > 1,
            callback = function()
                self:onPrevResult()
            end,
        }, "chevron.left")
        row[#row + 1] = withIcon({
            text = self:t("Next page"),
            enabled = cur_page < total_pages,
            callback = function()
                self:onNextResult()
            end,
        }, "chevron.right")
    end
    row[#row + 1] = withIcon({
        text = self:t("Select dictionary"),
        callback = function()
            self.view_mode = "dicts"
            self:rebuildUI()
        end,
    }, "appbar.menu")
    if self.current_query then
        row[#row + 1] = withIcon({
            text = self:t("Back to result"),
            callback = function()
                self.view_mode = "result"
                self:rebuildUI()
            end,
        }, "chevron.left")
    end
    row[#row + 1] = {
        text = self:t(is_fav and "Clear favorites" or "Clear history"),
        enabled = #items > 0,
        callback = function()
            if not store or #items == 0 then
                return
            end
            local msg_tpl = is_fav and "Clear all %d saved words?" or "Clear all %d history items?"
            local function doClear()
                store:clear()
                self[page_key] = 1
                self:rebuildUI()
            end
            local shown = self:showConfirm{
                text = string.format(self:t(msg_tpl), #items),
                ok_text = self:t(is_fav and "Clear favorites" or "Clear history"),
                cancel_text = self:t("Cancel"),
                ok_callback = doClear,
            }
            if not shown then
                doClear()
            end
        end,
    }
    row[#row + 1] = home_btn
    return { row }
end

function ZhDictWindow:startPluginUpdateInstall(manifest)
    if not self.updater or type(manifest) ~= "table" then
        return
    end
    local size_str = (manifest.zip_size_bytes and manifest.zip_size_bytes > 0 and self.dict_mgr and self.dict_mgr.formatSize)
        and self.dict_mgr.formatSize(manifest.zip_size_bytes) or ""

    local function finishInstall(ok, res)
        if not ok then
            local code = tostring(res or "unknown")
            if code == "cancelled" then
                self:showInfo(self:t("Download cancelled."), 4)
            elseif code == "checksum_mismatch" or code == "size_mismatch" then
                self:showInfo(self:t("The downloaded file was incomplete or corrupted. Please try again."), 4)
            elseif code == "not_writable" or code == "missing_plugin_dir" or code == "symlink_path" then
                self:showInfo(self:t("Plugin directory is not writable. Please update manually."), 5)
            else
                self:showInfo(string.format(self:t("Plugin update failed: %s"), code), 5)
            end
            return
        end
        local installed_ver = (type(res) == "table" and res.version) or manifest.version or ""
        self:showConfirm{
            text = string.format(
                self:t("Pocket Dictionary updated to v%s. Restart KOReader now to apply?"),
                installed_ver
            ),
            ok_text = self:t("Restart now"),
            cancel_text = self:t("Later"),
            ok_callback = function()
                if UIManager and type(UIManager.restartKOReader) == "function" then
                    UIManager:restartKOReader()
                end
            end,
        }
    end

    local function runInstall()
        local ok_trap, Trapper = pcall(require, "ui/trapper")
        local ok_info, InfoMessage = pcall(require, "ui/widget/infomessage")
        local can_trap = ok_trap and Trapper and type(Trapper.wrap) == "function"
            and type(Trapper.dismissableRunInSubprocess) == "function"
            and ok_info and InfoMessage
        local step1_msg = size_str ~= ""
            and string.format(
                self:t("Step 1/3: Downloading Pocket Dictionary v%s (%s)...\nTap to cancel. Please keep Wi-Fi connected."),
                manifest.version or "",
                size_str
            )
            or string.format(
                self:t("Step 1/3: Downloading Pocket Dictionary v%s...\nTap to cancel. Please keep Wi-Fi connected."),
                manifest.version or ""
            )

        if can_trap then
            Trapper:wrap(function()
                local ok_prep, session = self.updater:prepareUpdate(manifest)
                if not ok_prep then
                    finishInstall(false, session)
                    return
                end
                local c1, p1 = runTrappedSubprocess(Trapper, InfoMessage, function()
                    local ok_d, d_res = self.updater:downloadArchive(session)
                    return { ok = ok_d == true, res = d_res }
                end, step1_msg)
                if not c1 then
                    self.updater:cleanupSession(session)
                    finishInstall(false, "cancelled")
                    return
                end
                if type(p1) ~= "table" or not p1.ok then
                    finishInstall(false, (type(p1) == "table" and p1.res) or "download_failed")
                    return
                end

                local step2_msg = string.format(
                    self:t("Step 2/3: Verifying Pocket Dictionary v%s (SHA-256)..."),
                    manifest.version or ""
                )
                local c2, p2 = runTrappedSubprocess(Trapper, InfoMessage, function()
                    local ok_v, v_res = self.updater:verifyArchive(session)
                    if not ok_v then
                        return { ok = false, res = v_res }
                    end
                    local ok_e, e_res = self.updater:extractAndValidateArchive(session)
                    return { ok = ok_e == true, res = e_res }
                end, step2_msg)
                if not c2 then
                    self.updater:cleanupSession(session)
                    finishInstall(false, "cancelled")
                    return
                end
                if type(p2) ~= "table" or not p2.ok then
                    finishInstall(false, (type(p2) == "table" and p2.res) or "validation_failed")
                    return
                end

                local step3_msg = string.format(
                    self:t("Step 3/3: Installing Pocket Dictionary v%s..."),
                    manifest.version or ""
                )
                local c3, p3 = runTrappedSubprocess(Trapper, InfoMessage, function()
                    local ok_a, a_res = self.updater:applyUpdate(session)
                    return { ok = ok_a == true, res = a_res }
                end, step3_msg)
                if not c3 then
                    self.updater:cleanupSession(session)
                    finishInstall(false, "cancelled")
                elseif type(p3) == "table" then
                    finishInstall(p3.ok, p3.res)
                else
                    finishInstall(false, "install_failed")
                end
            end)
        else
            local ok, res = self.updater:installUpdate(manifest)
            finishInstall(ok, res)
        end
    end

    self:runWithNetwork(runInstall)
end

function ZhDictWindow:checkPluginUpdate()
    if not self.updater then
        self:showInfo(self:t("Plugin updater is unavailable."), 4)
        return
    end
    local writable, werr = self.updater:canSelfUpdate()
    if not writable then
        if werr == "symlink_path" then
            self:showInfo(self:t("Plugin directory uses symbolic links. Please update manually."), 5)
        else
            self:showInfo(self:t("Plugin directory is not writable. Please update manually."), 5)
        end
        return
    end

    local function handleResult(res, err)
        if not res then
            local code = tostring(err or "unknown")
            if code == "cancelled" then
                self:showInfo(self:t("Update check cancelled."), 3)
            elseif code == "http_404" then
                self:showInfo(self:t("No plugin update manifest published yet. Please check GitHub Releases."), 5)
            else
                self:showInfo(string.format(self:t("Could not check for plugin updates: %s"), code), 4)
            end
            return
        end
        if res.up_to_date then
            self:showInfo(string.format(
                self:t("Pocket Dictionary is up to date (v%s)."),
                res.current_version or ""
            ), 3)
            return
        end
        local manifest = res.manifest
        local locale = self:getActiveLocaleKey()
        local notes = self.updater.localizedNotes(manifest.release_notes_i18n, locale)
        local size_str = (self.dict_mgr and self.dict_mgr.formatSize and manifest.zip_size_bytes)
            and self.dict_mgr.formatSize(manifest.zip_size_bytes) or ""
        local lines = {
            string.format(
                self:t("Pocket Dictionary v%s is available (current: v%s)."),
                res.latest_version or "",
                res.current_version or ""
            ),
        }
        if size_str ~= "" then
            lines[#lines + 1] = string.format(self:t("%s: %s"), self:t("Download size"), size_str)
        end
        if notes ~= "" then
            lines[#lines + 1] = ""
            lines[#lines + 1] = notes
        end
        if self.updater:isBundledInKoreaderTw() then
            lines[#lines + 1] = ""
            lines[#lines + 1] = self:t("Note: In KOReader TW, a future main-app OTA update may overwrite the bundled plugin version.")
        end
        self:showConfirm{
            text = table.concat(lines, "\n"),
            ok_text = self:t("Update now"),
            cancel_text = self:t("Later"),
            ok_callback = function()
                self:startPluginUpdateInstall(manifest)
            end,
        }
    end

    local function runCheck()
        local ok_trap, Trapper = pcall(require, "ui/trapper")
        local ok_info, InfoMessage = pcall(require, "ui/widget/infomessage")
        local can_trap = ok_trap and Trapper and type(Trapper.wrap) == "function"
            and type(Trapper.dismissableRunInSubprocess) == "function"
            and ok_info and InfoMessage
        if can_trap then
            Trapper:wrap(function()
                local completed, payload = runTrappedSubprocess(Trapper, InfoMessage, function()
                    local res, err = self.updater:checkForUpdate()
                    return { res = res, err = err }
                end, self:t("Checking for Pocket Dictionary updates..."))
                if not completed then
                    handleResult(nil, "cancelled")
                elseif type(payload) == "table" then
                    handleResult(payload.res, payload.err)
                else
                    handleResult(nil, "download_failed")
                end
            end)
        else
            local res, err = self.updater:checkForUpdate()
            handleResult(res, err)
        end
    end

    self:runWithNetwork(runCheck)
end

function ZhDictWindow:openOverflowMenu()
    self:closeInlineKeyboard()
    local sizes = self:getFontSizes()
    local ui_face_name = self:getUiFaceName()
    local menu_fs = math.min(sizes.ui_px, 21)
    local menu_rows = {}
    local icon_names = {}
    local menu

    if self.view_mode ~= "dict_mgr" then
        menu_rows[#menu_rows + 1] = {
            {
                id = "manage_dictionaries",
                align = "left",
                text = self:t("Manage all dicts"),
                callback = function()
                    UIManager:close(menu)
                    self:openDictionaryPicker()
                end,
            },
        }
        icon_names.manage_dictionaries = "appbar.filebrowser"
    end

    if self.view_mode ~= "settings" then
        menu_rows[#menu_rows + 1] = {
            {
                id = "settings",
                align = "left",
                text = self:t("Settings"),
                callback = function()
                    UIManager:close(menu)
                    self:openSettingsMenu()
                end,
            },
        }
        icon_names.settings = "appbar.settings"
    end

    if self.updater then
        menu_rows[#menu_rows + 1] = {
            {
                id = "check_plugin_update",
                align = "left",
                text = self:t("Check for plugin updates"),
                callback = function()
                    UIManager:close(menu)
                    self:checkPluginUpdate()
                end,
            },
        }
        icon_names.check_plugin_update = "appbar.rotation"
    end

    if self.view_mode ~= "home" and self.view_mode ~= "guide"
        and self.view_mode ~= "dict_mgr" and self.view_mode ~= "settings" then
        menu_rows[#menu_rows + 1] = {
            {
                id = "guide",
                align = "left",
                text = self:t("Guide"),
                callback = function()
                    UIManager:close(menu)
                    self:openDictGuide()
                end,
            },
        }
        icon_names.guide = "info"
    end

    menu_rows[#menu_rows + 1] = {
        {
            id = "exit",
            align = "left",
            text = self:t("Exit Pocket Dictionary"),
            callback = function()
                UIManager:close(menu)
                self:closeWindow()
            end,
        },
    }
    icon_names.exit = "close"

    applyButtonStyle(menu_rows, menu_fs, ui_face_name)

    local menu_w = math.floor(math.min(Screen:getWidth(), Screen:getHeight()) * 0.54)
    menu = ButtonDialog:new{
        width = menu_w,
        anchor = function()
            return Geom:new{
                x = Screen:getWidth() - Screen:scaleBySize(58),
                y = Screen:scaleBySize(4),
                w = Screen:scaleBySize(48),
                h = Screen:scaleBySize(48),
            }, true
        end,
        buttons = menu_rows,
    }
    if menu.buttontable and menu.buttontable.getButtonById then
        local icon_w = Screen:scaleBySize(22)
        local gap_w = Screen:scaleBySize(12)
        for button_id, icon_name in pairs(icon_names) do
            local button = menu.buttontable:getButtonById(button_id)
            if button and button.label_container and button.label_widget then
                local icon = IconWidget:new{
                    icon = icon_name,
                    width = icon_w,
                    height = icon_w,
                    alpha = true,
                }
                local available = (button.label_container.dimen and button.label_container.dimen.w)
                    and math.max(1, button.label_container.dimen.w - icon_w - gap_w)
                    or math.max(1, menu_w - Screen:scaleBySize(40) - icon_w - gap_w)
                local face = Font:getFace(button.text_font_face or ui_face_name or "cfont",
                    button.text_font_size or menu_fs)
                local resized = TextWidget:new{
                    text = button.text or "",
                    face = face,
                    max_width = available,
                }
                if button.label_widget.free then
                    pcall(function() button.label_widget:free(true) end)
                end
                button.label_widget = resized
                button.label_container[1] = HorizontalGroup:new{
                    align = "center",
                    icon,
                    HorizontalSpan:new{ width = gap_w },
                    resized,
                }
            end
        end
    end
    UIManager:show(menu)
end

function ZhDictWindow:buildTopSearchBar(screen_w, sizes, ui_face_name)
    local top_pad_x = Screen:scaleBySize(10)
    local row_w = math.max(120, screen_w - top_pad_x * 2)
    local gap = Screen:scaleBySize(8)
    local icon_sz = Screen:scaleBySize(22)
    local icon_btn_w = Screen:scaleBySize(48)

    local right_widgets = {}
    local right_w = 0
    local action_icons = {}

    local action_border = Screen:scaleBySize(1)
    local action_pad = Screen:scaleBySize(2)
    local icon_inner_w = math.max(16, icon_btn_w - (action_border + action_pad) * 2)

    if self.view_mode == "result" then
        if self.nav_stack and #self.nav_stack > 0 then
            local back_btn = makeButtonTransparent(Button:new{
                icon = "chevron.left",
                icon_width = icon_sz,
                icon_height = icon_sz,
                width = icon_inner_w,
                bordersize = 0,
                margin = 0,
                padding_v = Screen:scaleBySize(8),
                padding_h = 0,
                show_parent = self,
                callback = function()
                    self:goBackWord()
                end,
            })
            right_widgets[#right_widgets + 1] = makeCard(back_btn, icon_btn_w, {
                radius = 12, -- unscaled_size_check: ignore
                bordersize = 1, -- unscaled_size_check: ignore
                color = Blitbuffer.COLOR_DARK_GRAY,
                padding_top = 2,
                padding_bottom = 2,
                padding_left = 2,
                padding_right = 2,
            })
            right_w = right_w + gap + icon_btn_w
            action_icons[#action_icons + 1] = "chevron.left"
        end
        if self.favorites and self.current_query then
            local saved = self.favorites:contains(self.current_query)
            local star_icon = saved and "star.full" or "star.white"
            local fav_btn = makeButtonTransparent(Button:new{
                icon = star_icon,
                icon_width = icon_sz,
                icon_height = icon_sz,
                width = icon_inner_w,
                bordersize = 0,
                margin = 0,
                padding_v = Screen:scaleBySize(8),
                padding_h = 0,
                show_parent = self,
                callback = function()
                    self.favorites:toggle(self.current_query)
                    self:rebuildUI()
                end,
                hold_callback = function()
                    self:closeInlineKeyboard()
                    self.view_mode = "favorites"
                    self:rebuildUI()
                end,
            })
            right_widgets[#right_widgets + 1] = makeCard(fav_btn, icon_btn_w, {
                radius = 12, -- unscaled_size_check: ignore
                bordersize = 1, -- unscaled_size_check: ignore
                color = saved and Blitbuffer.COLOR_BLACK or Blitbuffer.COLOR_DARK_GRAY,
                padding_top = 2,
                padding_bottom = 2,
                padding_left = 2,
                padding_right = 2,
            })
            right_w = right_w + gap + icon_btn_w
            action_icons[#action_icons + 1] = star_icon
        end
    else
        local pill_label
        local pill_target
        if self.view_mode == "history" then
            local fav_count = self.favorites and #self.favorites:list() or 0
            pill_label = self:t("Favorites")
            if fav_count > 0 then
                pill_label = pill_label .. " (" .. fav_count .. ")"
            end
            pill_target = "favorites"
        else
            local hist_count = self.history and #self.history:list() or 0
            pill_label = self:t("Recent lookups")
            if hist_count > 0 then
                pill_label = pill_label .. " (" .. hist_count .. ")"
            end
            pill_target = "history"
        end
        local pill_w = math.min(math.floor(row_w * 0.34), Screen:scaleBySize(180))
        local pill_inner_w = math.max(40, pill_w - (action_border + action_pad) * 2)
        local pill_btn = makeButtonTransparent(Button:new{
            text = pill_label,
            width = pill_inner_w,
            max_width = math.max(24, pill_inner_w - Screen:scaleBySize(8)),
            text_font_face = ui_face_name,
            text_font_size = math.min(sizes.ui_px, 20),
            bordersize = 0,
            margin = 0,
            padding_v = Screen:scaleBySize(8),
            padding_h = Screen:scaleBySize(4),
            show_parent = self,
            callback = function()
                self.view_mode = pill_target
                self:rebuildUI()
            end,
        })
        right_widgets[#right_widgets + 1] = makeCard(pill_btn, pill_w, {
            radius = 12, -- unscaled_size_check: ignore
            bordersize = 1, -- unscaled_size_check: ignore
            color = Blitbuffer.COLOR_DARK_GRAY,
            padding_top = 2,
            padding_bottom = 2,
            padding_left = 2,
            padding_right = 2,
        })
        right_w = right_w + gap + pill_w
    end

    local search_w = math.max(100, row_w - right_w)
    self.last_top_row_width = row_w
    self.last_search_bar_width = search_w
    self.last_top_action_icons = action_icons
    self.last_top_action_cards = right_widgets

    local search_card = self:buildInlineSearchPill(search_w, sizes, ui_face_name, self.current_query or "", 18)

    local row_items = {
        align = "center",
        search_card,
    }
    for i = 1, #right_widgets do
        row_items[#row_items + 1] = HorizontalSpan:new{ width = gap }
        row_items[#row_items + 1] = right_widgets[i]
    end

    return FrameContainer:new{
        width = screen_w,
        bordersize = 0,
        padding_top = Screen:scaleBySize(8),
        padding_bottom = Screen:scaleBySize(4),
        padding_left = top_pad_x,
        padding_right = top_pad_x,
        margin = 0,
        background = Blitbuffer.COLOR_WHITE,
        HorizontalGroup:new(row_items),
    }
end

function ZhDictWindow:rebuildUI()
    self._in_rebuild_ui = true
    self._render_dict_mgr_data = nil
    self:closeInlineKeyboard()
    self.inline_input = nil
    self:freeScrollWidget()
    self:freeEmblemWidget()

    local screen_w = Screen:getWidth()
    local screen_h = Screen:getHeight()
    local sizes = self:getFontSizes()
    local pad_x = Screen:scaleBySize(2)
    local inner_w = math.max(100, screen_w - pad_x * 2)
    local footer_font_size = math.min(sizes.ui_px, 22)

    local ui_face_name = self:getUiFaceName()
    local title_face = ui_face_name and Font:getFace(ui_face_name, math.min(sizes.def_px, 26)) or nil
    local subtitle_face = ui_face_name and Font:getFace(ui_face_name, sizes.banner_px) or nil

    local is_home = self:isHomeView()
    local is_dict_mgr = (self.view_mode == "dict_mgr")
    local is_settings = (self.view_mode == "settings")
    local is_guide = (self.view_mode == "guide")
    local is_history = (self.view_mode == "history")
    local is_favorites = (self.view_mode == "favorites")
    local is_utility_page = is_dict_mgr or is_settings or is_guide or is_history or is_favorites
    self.search_bar_shown = (not is_home) and (not is_utility_page)

    local title_bar
    if is_home then
        title_bar = TitleBar:new{
            width = screen_w,
            align = "center",
            title = "",
            subtitle = nil,
            with_bottom_line = false,
            right_icon = "appbar.menu",
            right_icon_size_ratio = 0.9,
            right_icon_tap_callback = function()
                self:openOverflowMenu()
            end,
            show_parent = self,
        }
    elseif is_utility_page then
        local util_title
        local util_back_cb
        if is_dict_mgr then
            util_title = self:t("Dictionaries")
            util_back_cb = function()
                self.view_mode = self.dict_mgr_return_view or "home"
                self:rebuildUI()
            end
        elseif is_settings then
            util_title = self:t("Settings")
            util_back_cb = function()
                self.view_mode = self.settings_return_view or "home"
                self:rebuildUI()
            end
        elseif is_history then
            util_title = self:t("Recent lookups")
            util_back_cb = function()
                self.view_mode = (self.current_query and "result") or "home"
                self:rebuildUI()
            end
        elseif is_favorites then
            util_title = self:t("Favorites")
            util_back_cb = function()
                self.view_mode = (self.current_query and "result") or "home"
                self:rebuildUI()
            end
        else
            util_title = self:t("Dictionary Guide")
            util_back_cb = function()
                if self.guide_return_to_picker then
                    self:openDictionaryPicker(true)
                else
                    self.view_mode = self.guide_return_view or "home"
                    self:rebuildUI()
                end
            end
        end
        title_bar = TitleBar:new{
            width = screen_w,
            align = "center",
            title = util_title,
            title_face = title_face,
            subtitle = nil,
            with_bottom_line = true,
            left_icon = "chevron.left",
            left_icon_size_ratio = 0.9,
            left_icon_tap_callback = util_back_cb,
            right_icon = "appbar.menu",
            right_icon_size_ratio = 0.9,
            right_icon_tap_callback = function()
                self:openOverflowMenu()
            end,
            show_parent = self,
        }
    else
        title_bar = TitleBar:new{
            width = screen_w,
            align = "center",
            title = self:t("Pocket Dictionary"),
            title_face = title_face,
            subtitle = string.format(self:t("%s: %s"), self:t("Current"), self:activeDictLabel()),
            subtitle_face = subtitle_face,
            with_bottom_line = true,
            right_icon = "appbar.menu",
            right_icon_size_ratio = 0.9,
            right_icon_tap_callback = function()
                self:openOverflowMenu()
            end,
            show_parent = self,
        }
    end

    local top_bar = nil
    local top_h = 0
    local bot_sep = makeSeparator(screen_w)
    local sep_h = Screen:scaleBySize(1)
    if not is_home and not is_utility_page then
        top_bar = self:buildTopSearchBar(screen_w, sizes, ui_face_name)
        top_h = widgetHeight(top_bar, Screen:scaleBySize(60))
    end

    local title_h = widgetHeight(title_bar, Screen:scaleBySize(64))
    local approx_footer_h = Screen:scaleBySize(56)
    local approx_body_h = math.max(100, screen_h - title_h - top_h - sep_h - approx_footer_h)

    local footer_bar
    if is_home then
        self.last_footer_buttons = nil
        footer_bar = self:buildHomeFooter(screen_w, sizes, ui_face_name)
    else
        local footer_buttons = self:buildFooterButtons(approx_body_h)
        applyButtonStyle(footer_buttons, footer_font_size, ui_face_name)
        self.last_footer_buttons = footer_buttons
        local footer_table = ButtonTable:new{
            width = inner_w,
            buttons = footer_buttons,
            show_parent = self,
        }
        for row_idx = 1, #footer_buttons do
            local footer_row = footer_buttons[row_idx]
            for col_idx = 1, #footer_row do
                local spec = footer_row[col_idx]
                if spec.id and spec.icon and footer_table.getButtonById then
                    local button = footer_table:getButtonById(spec.id)
                    if button and button.label_container and button.label_widget then
                        local icon = IconWidget:new{
                            icon = spec.icon,
                            width = spec.icon_width,
                            height = spec.icon_height,
                            alpha = true,
                        }
                        local icon_w = spec.icon_width or Screen:scaleBySize(20)
                        local gap_w = Screen:scaleBySize(6)
                        local replacement_face = Font:getFace(button.text_font_face or spec.font_face or "cfont",
                            button.text_font_size or spec.font_size or footer_font_size)
                        local old_text = spec.text or ""
                        local available = math.max(1, button.label_container.dimen.w - icon_w - gap_w)
                        local resized_label = TextWidget:new{
                            text = old_text,
                            face = replacement_face,
                            max_width = available,
                        }
                        button.label_widget:free(true)
                        button.label_widget = resized_label
                        button.label_container[1] = HorizontalGroup:new{
                            align = "center",
                            icon,
                            HorizontalSpan:new{ width = gap_w },
                            resized_label,
                        }
                    end
                end
            end
        end
        footer_bar = FrameContainer:new{
            width = screen_w,
            bordersize = 0,
            padding_top = Screen:scaleBySize(4),
            padding_bottom = Screen:scaleBySize(6),
            padding_left = pad_x,
            padding_right = pad_x,
            margin = 0,
            background = Blitbuffer.COLOR_WHITE,
            footer_table,
        }
    end
    local footer_h = widgetHeight(footer_bar, approx_footer_h)
    local body_h = math.max(100, screen_h - title_h - top_h - sep_h - footer_h)

    local body_widget
    if is_home then
        body_widget = self:buildHomeBody(screen_w, body_h)
    elseif is_dict_mgr then
        body_widget = self:buildDictManagerBody(screen_w, body_h)
    elseif is_settings then
        body_widget = self:buildSettingsBody(screen_w, body_h)
    elseif is_guide then
        body_widget = self:buildGuideBody(screen_w, body_h)
    elseif self.view_mode == "result" then
        body_widget = self:buildResultBody(screen_w, body_h)
    elseif self.view_mode == "dicts" then
        body_widget = self:buildDictListBody(screen_w, body_h)
    elseif self.view_mode == "favorites" then
        body_widget = self:buildFavoritesBody(screen_w, body_h)
    else
        body_widget = self:buildHistoryBody(screen_w, body_h)
    end

    local content_items = {
        align = "left",
        title_bar,
    }
    if top_bar then
        content_items[#content_items + 1] = top_bar
    end
    content_items[#content_items + 1] = body_widget
    local bottom_bar = VerticalGroup:new{
        align = "left",
        bot_sep,
        footer_bar,
    }

    local docked_footer = BottomContainer:new{
        dimen = Geom:new{
            x = 0,
            y = 0,
            w = screen_w,
            h = screen_h,
        },
        bottom_bar,
    }
    local screen_content = VerticalGroup:new(content_items)
    local layered_content = OverlapGroup:new{
        dimen = Geom:new{ x = 0, y = 0, w = screen_w, h = screen_h },
        screen_content,
        docked_footer,
    }
    self.last_footer_docked = true
    self.last_footer_dock_height = screen_h
    self.last_footer_separator_docked = true

    self[1] = FrameContainer:new{
        width = screen_w,
        height = screen_h,
        bordersize = 0,
        padding = 0,
        margin = 0,
        background = Blitbuffer.COLOR_WHITE,
        layered_content,
    }

    self._in_rebuild_ui = false
    self._render_dict_mgr_data = nil
    UIManager:setDirty(self, "ui")
end

function ZhDictWindow:onNextResult()
    if self.view_mode == "result" then
        if self.result_index < #self.results then
            self.result_index = self.result_index + 1
            self:rebuildUI()
        end
    elseif self.view_mode == "dict_mgr" then
        if self.dict_mgr_tab == "installed" then
            local dicts = self.backend and self.backend:listDictionaries(false) or {}
            local per_page = self:dictManagerInstalledPerPage()
            local total_pages = math.max(1, math.ceil(#dicts / per_page))
            if self.dict_mgr_page < total_pages then
                self.dict_mgr_page = self.dict_mgr_page + 1
                self:rebuildUI()
            end
        elseif self.dict_mgr_tab == "curated" and self.dict_mgr and self.dict_mgr.loadCuratedCatalog then
            local cur_cat = self.dict_mgr_curated_cat or self:defaultCuratedCategory()
            local curated_items = self.dict_mgr.loadCuratedCatalog(cur_cat, self.curated_catalog_override) or {}
            local per_page = self:dictManagerCuratedPerPage()
            local total_pages = math.max(1, math.ceil(#curated_items / per_page))
            if (self.dict_mgr_curated_page or 1) < total_pages then
                self.dict_mgr_curated_page = (self.dict_mgr_curated_page or 1) + 1
                self:rebuildUI()
            end
        end
    elseif self.view_mode == "dicts" then
        local entries = self:buildDictEntries()
        local per_page = self:listRowsPerPage(math.max(100, Screen:getHeight() - Screen:scaleBySize(160)))
        local total_pages = math.max(1, math.ceil(#entries / per_page))
        if self.dict_page < total_pages then
            self.dict_page = self.dict_page + 1
            self:rebuildUI()
        end
    elseif self.view_mode == "favorites" then
        local items = self.favorites and self.favorites:list() or {}
        local per_page = self:listRowsPerPage(math.max(100, Screen:getHeight() - Screen:scaleBySize(160)))
        local total_pages = math.max(1, math.ceil(#items / per_page))
        if self.favorites_page < total_pages then
            self.favorites_page = self.favorites_page + 1
            self:rebuildUI()
        end
    else
        local items = self.history and self.history:list() or {}
        local per_page = self:listRowsPerPage(math.max(100, Screen:getHeight() - Screen:scaleBySize(160)))
        local total_pages = math.max(1, math.ceil(#items / per_page))
        if self.history_page < total_pages then
            self.history_page = self.history_page + 1
            self:rebuildUI()
        end
    end
    return true
end

function ZhDictWindow:onPrevResult()
    if self.view_mode == "result" then
        if self.result_index > 1 then
            self.result_index = self.result_index - 1
            self:rebuildUI()
        end
    elseif self.view_mode == "dict_mgr" then
        if self.dict_mgr_tab == "installed" and self.dict_mgr_page > 1 then
            self.dict_mgr_page = self.dict_mgr_page - 1
            self:rebuildUI()
        elseif self.dict_mgr_tab == "curated" and (self.dict_mgr_curated_page or 1) > 1 then
            self.dict_mgr_curated_page = self.dict_mgr_curated_page - 1
            self:rebuildUI()
        end
    elseif self.view_mode == "dicts" then
        if self.dict_page > 1 then
            self.dict_page = self.dict_page - 1
            self:rebuildUI()
        end
    elseif self.view_mode == "favorites" then
        if self.favorites_page > 1 then
            self.favorites_page = self.favorites_page - 1
            self:rebuildUI()
        end
    else
        if self.history_page > 1 then
            self.history_page = self.history_page - 1
            self:rebuildUI()
        end
    end
    return true
end

function ZhDictWindow:onShow()
    UIManager:setDirty(self, "ui")
    return true
end

function ZhDictWindow:onCloseWidget()
    self:closeInlineKeyboard()
    self:freeScrollWidget()
    self:freeEmblemWidget()
    if self[1] and self[1].free then
        pcall(function() self[1]:free() end)
    end
    self[1] = nil
    UIManager:setDirty("all", "ui")
end

function ZhDictWindow:closeWindow()
    self._closing = true
    UIManager:close(self)
    UIManager:nextTick(function()
        UIManager:setDirty("all", "ui")
        if self.on_close then
            self.on_close()
        end
    end)
    return true
end

function ZhDictWindow:onClose()
    if self.view_mode == "result" and self.nav_stack and #self.nav_stack > 0 then
        return self:goBackWord()
    end
    if self.view_mode == "dict_mgr" then
        self.view_mode = self.dict_mgr_return_view or "home"
        self:rebuildUI()
        return true
    end
    if self.view_mode == "settings" then
        self.view_mode = self.settings_return_view or "home"
        self:rebuildUI()
        return true
    end
    if self.view_mode == "guide" then
        if self.guide_return_to_picker then
            self:openDictionaryPicker(true)
        else
            self.view_mode = self.guide_return_view or "home"
            self:rebuildUI()
        end
        return true
    end
    if self.view_mode == "dicts" or self.view_mode == "history" or self.view_mode == "favorites" then
        self.view_mode = "home"
        self:rebuildUI()
        return true
    end
    return self:closeWindow()
end

return ZhDictWindow
