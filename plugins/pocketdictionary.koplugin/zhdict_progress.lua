--[[--
Lightweight download progress polling & E-Ink-friendly dismissable toast
for pocketdictionary.koplugin.

Inspired by tcfontman.koplugin/progress.lua, adapted with:
- Full 5-locale translation support via optional `t` callback.
- Dynamic UIManager lookup so unit tests can swap UIManager stubs cleanly.
- Memory cleanup (`label_widget:free()`) on text updates and widget close.
- Support for dynamic total size files (e.g. curated dictionary HEAD probes).
- Zero hard KOReader UI requires so headless LuaJIT tests run standalone.
--]]--

local Progress = {}

local MB = 1024 * 1024

local function formatMB(bytes)
    return string.format("%.1f MB", bytes / MB)
end

local function formatKB(bytes)
    return string.format("%d KB", math.floor(bytes / 1024))
end

function Progress.formatBytes(bytes)
    local b = tonumber(bytes) or 0
    if b < 0 then
        b = 0
    end
    if b >= MB then
        return formatMB(b)
    end
    return formatKB(b)
end

function Progress.readPhase(status_file)
    if type(status_file) ~= "string" or status_file == "" then
        return nil
    end
    local fh = io.open(status_file, "rb")
    if not fh then
        return nil
    end
    local content = fh:read(128)
    fh:close()
    if type(content) ~= "string" then
        return nil
    end
    local trimmed = content:gsub("^%s+", ""):gsub("%s+$", "")
    if trimmed == "" then
        return nil
    end
    return trimmed
end

function Progress.readNumberFile(path)
    if type(path) ~= "string" or path == "" then
        return 0
    end
    local fh = io.open(path, "rb")
    if not fh then
        return 0
    end
    local raw = fh:read("*a")
    fh:close()
    return tonumber(raw and raw:match("%d+")) or 0
end

--- Pure helper that formats progress status text from base message, sizes, phase, and translator.
function Progress.formatProgressText(base_msg, size_bytes, total_bytes, phase, t)
    local tr = type(t) == "function" and t or function(s) return s end
    base_msg = tostring(base_msg or "")
    local head, tail = base_msg:match("^(.-)\n(.*)$")
    head = head or base_msg

    local line
    if phase == "verifying" then
        line = tr("Download complete. Verifying SHA-256...")
    elseif phase == "extracting" then
        line = tr("Verified. Extracting files...")
    elseif phase == "installing" then
        line = tr("Installing files...")
    else
        local size = tonumber(size_bytes) or 0
        if size < 0 then
            size = 0
        end
        local total = tonumber(total_bytes)
        if total and total > 0 then
            local pct = math.min(100, math.floor((size / total) * 100))
            local cur_str, total_str
            if total >= MB then
                cur_str, total_str = formatMB(size), formatMB(total)
            else
                cur_str, total_str = formatKB(size), formatKB(total)
            end
            line = string.format(tr("Downloading: %s / %s (%d%%)"), cur_str, total_str, pct)
        else
            line = string.format(tr("Downloading: %s"), Progress.formatBytes(size))
        end
    end

    if tail and tail ~= "" then
        return head .. "\n" .. line .. "\n" .. tail
    end
    return head .. "\n" .. line
end

local function getUIManager()
    local ok, UIManager = pcall(require, "ui/uimanager")
    if ok and UIManager then
        return UIManager
    end
    return nil
end

local function freeWidget(w)
    if w and type(w.free) == "function" then
        pcall(w.free, w)
    end
end

local cached_toast_class = nil

local function buildToastClass()
    if cached_toast_class then
        return cached_toast_class
    end

    local Blitbuffer = require("ffi/blitbuffer")
    local CenterContainer = require("ui/widget/container/centercontainer")
    local Device = require("device")
    local Font = require("ui/font")
    local FrameContainer = require("ui/widget/container/framecontainer")
    local Geom = require("ui/geometry")
    local InputContainer = require("ui/widget/container/inputcontainer")
    local TextBoxWidget = require("ui/widget/textboxwidget")

    local function sc(val)
        return (Device.screen and Device.screen.scaleBySize and Device.screen:scaleBySize(val)) or val
    end

    local function nowSeconds(self)
        if self and type(self.now_fn) == "function" then
            return self.now_fn()
        end
        local ui = getUIManager()
        if ui and type(ui.getTime) == "function" then
            local ok, t = pcall(ui.getTime, ui)
            if ok and type(t) == "number" then
                return t
            end
        end
        local ok_sock, socket = pcall(require, "socket")
        if ok_sock and socket and type(socket.gettime) == "function" then
            local ok, t = pcall(socket.gettime)
            if ok and type(t) == "number" then
                return t
            end
        end
        return os.time()
    end

    local Toast = InputContainer:extend{
        text = "",
        face = nil,
        dismissable = true,
        dismiss_callback = nil,
        now_fn = nil,
    }

    function Toast:buildCard()
        local sw = Device.screen:getWidth()
        local sh = Device.screen:getHeight()
        local max_toast_w = math.min(sw - sc(32), sc(640))
        local label_w = math.max(sc(220), max_toast_w - sc(48))
        local face = self.face or Font:getFace("cfont", 22)

        local ok_rt, RenderText = pcall(require, "ui/rendertext")
        if ok_rt and RenderText and RenderText.sizeUtf8Text then
            local max_line_w = 0
            for line in (self.text or ""):gmatch("[^\r\n]+") do
                local sz = RenderText:sizeUtf8Text(0, 0, face, line)
                if sz and sz.x and sz.x > max_line_w then
                    max_line_w = sz.x
                end
            end
            if max_line_w > 0 then
                label_w = math.min(label_w, math.max(sc(220), max_line_w + sc(24)))
            end
        end

        local old_label = self.label_widget
        local label = TextBoxWidget:new{
            text = self.text or "",
            face = face,
            fgcolor = Blitbuffer.COLOR_BLACK,
            width = label_w,
            alignment = "center",
        }
        self.label_widget = label
        if old_label and old_label ~= label then
            freeWidget(old_label)
        end

        local card = FrameContainer:new{
            padding = sc(20),
            padding_left = sc(24),
            padding_right = sc(24),
            radius = sc(4),
            bordersize = sc(2),
            color = Blitbuffer.COLOR_BLACK,
            background = Blitbuffer.COLOR_WHITE,
            label,
        }
        self.card = card

        local size = card:getSize()
        card.dimen = Geom:new{
            x = math.floor((sw - size.w) / 2),
            y = math.floor((sh - size.h) / 2),
            w = size.w,
            h = size.h,
        }

        self[1] = CenterContainer:new{
            dimen = Geom:new{ w = sw, h = sh },
            card,
        }
        return card
    end

    function Toast:init()
        local sw = Device.screen:getWidth()
        local sh = Device.screen:getHeight()
        self.dimen = Geom:new{ w = sw, h = sh }
        self.key_events = {}
        self.ges_events = {}
        self._closing = false

        self:buildCard()

        if self.dismissable ~= false then
            if Device.hasKeys and Device:hasKeys()
                and Device.input and Device.input.group and Device.input.group.Any then
                self.key_events.AnyKeyPressed = { { Device.input.group.Any } }
            end
            if Device.isTouchDevice and Device:isTouchDevice() then
                local ok_gr, GestureRange = pcall(require, "ui/gesturerange")
                if ok_gr and GestureRange then
                    self.ges_events.TapDismiss = {
                        GestureRange:new{
                            ges = "tap",
                            range = Geom:new{ x = 0, y = 0, w = sw, h = sh },
                        },
                    }
                end
            end
        end

        self._created_at = nowSeconds(self)
    end

    function Toast:onShow()
        local ui = getUIManager()
        if ui and type(ui.setDirty) == "function" then
            ui:setDirty(self, function()
                return "ui", (self.card and self.card.dimen) or self.dimen
            end)
        end
        return true
    end

    function Toast:onCloseWidget()
        freeWidget(self.label_widget)
        self.label_widget = nil
        local ui = getUIManager()
        if ui and type(ui.setDirty) == "function" then
            ui:setDirty(nil, function()
                return "ui", (self.card and self.card.dimen) or self.dimen
            end)
        end
    end

    local function handleDismiss(self)
        if self.dismissable == false or self._closing then
            return true
        end
        if self._created_at and (nowSeconds(self) - self._created_at) < 0.15 then
            return true
        end
        local cb = self.dismiss_callback
        self:close()
        if type(cb) == "function" then
            cb()
        end
        return true
    end

    function Toast:onTapDismiss()
        return handleDismiss(self)
    end

    function Toast:onTap()
        return handleDismiss(self)
    end

    function Toast:onAnyKeyPressed()
        return handleDismiss(self)
    end

    function Toast:close()
        if self._closing then
            return
        end
        self._closing = true
        local ui = getUIManager()
        if ui and type(ui.close) == "function" then
            ui:close(self)
        end
    end

    function Toast:setText(text)
        text = text or ""
        if self._closing or (text == self.text and self.card) then
            return
        end
        self.text = text

        local old_dimen = self.card and self.card.dimen and Geom:new{
            x = self.card.dimen.x,
            y = self.card.dimen.y,
            w = self.card.dimen.w,
            h = self.card.dimen.h,
        }

        self:buildCard()

        local new_dimen = self.card.dimen
        local sw = self.dimen.w
        local sh = self.dimen.h
        local refresh_rect
        if old_dimen then
            local rx = math.max(0, math.min(old_dimen.x, new_dimen.x) - sc(4))
            local ry = math.max(0, math.min(old_dimen.y, new_dimen.y) - sc(4))
            local rx2 = math.min(sw, math.max(old_dimen.x + old_dimen.w, new_dimen.x + new_dimen.w) + sc(4))
            local ry2 = math.min(sh, math.max(old_dimen.y + old_dimen.h, new_dimen.y + new_dimen.h) + sc(4))
            refresh_rect = Geom:new{
                x = rx,
                y = ry,
                w = math.max(0, rx2 - rx),
                h = math.max(0, ry2 - ry),
            }
        else
            refresh_rect = new_dimen
        end

        local ui = getUIManager()
        if ui then
            if type(ui.setDirty) == "function" then
                ui:setDirty(self, function()
                    return "ui", refresh_rect
                end)
            end
            if type(ui.forceRePaint) == "function" then
                ui:forceRePaint()
            elseif type(ui.forceRepaint) == "function" then
                ui:forceRepaint()
            end
        end
    end

    cached_toast_class = Toast
    return cached_toast_class
end

function Progress.getToastClass()
    return buildToastClass()
end

-- Allows unit tests to rebuild Toast after swapping UI/Device stubs.
function Progress.resetToastClass()
    cached_toast_class = nil
end

Progress.Toast = setmetatable({}, {
    __index = function(_, key)
        local cls = buildToastClass()
        if key == "new" then
            return function(_, o)
                return cls:new(o)
            end
        elseif key == "extend" then
            return function(_, props)
                return cls:extend(props)
            end
        end
        return cls[key]
    end,
})

local function defaultGetFileSize(path)
    if type(path) ~= "string" or path == "" then
        return 0
    end
    local ok_lfs, lfs = pcall(require, "libs/libkoreader-lfs")
    if ok_lfs and lfs and type(lfs.attributes) == "function" then
        local ok, size = pcall(lfs.attributes, path, "size")
        if ok and tonumber(size) then
            return tonumber(size)
        end
    end
    local fh = io.open(path, "rb")
    if not fh then
        return 0
    end
    local size = fh:seek("end") or 0
    fh:close()
    return size
end

--- Starts polling watch_spec.dl_tmp size and watch_spec.status_file phase once per second.
--- Returns a stop() function that cancels further polling.
function Progress.start(widget, base_msg, watch_spec, ui_mgr)
    if not widget or type(widget.setText) ~= "function" then
        return function() end
    end
    watch_spec = watch_spec or {}
    local ui = ui_mgr or getUIManager()
    if not ui or type(ui.scheduleIn) ~= "function" then
        return function() end
    end

    local dl_tmp = watch_spec.dl_tmp
    local status_file = watch_spec.status_file
    local static_total = tonumber(watch_spec.total_bytes)
    if not static_total or static_total <= 0 then
        static_total = nil
    end
    local total_size_path = watch_spec.total_size_path
    local get_file_size = type(watch_spec.get_file_size) == "function" and watch_spec.get_file_size or defaultGetFileSize
    local get_total_bytes = type(watch_spec.get_total_bytes) == "function" and watch_spec.get_total_bytes or nil
    local get_phase = type(watch_spec.get_phase) == "function" and watch_spec.get_phase or Progress.readPhase
    local tr = watch_spec.t

    local active = true
    local in_poll = false
    local last_text = nil

    local poll
    poll = function()
        if not active or in_poll then
            return
        end
        if type(ui.isShown) == "function" and not ui:isShown(widget) then
            active = false
            return
        end
        in_poll = true
        local size = get_file_size(dl_tmp) or 0
        local total_bytes = static_total
        if get_total_bytes then
            local dyn = tonumber(get_total_bytes())
            if dyn and dyn > 0 then
                total_bytes = dyn
            end
        elseif total_size_path then
            local dyn = Progress.readNumberFile(total_size_path)
            if dyn and dyn > 0 then
                total_bytes = dyn
            end
        end
        local phase = get_phase(status_file)
        local text = Progress.formatProgressText(base_msg, size, total_bytes, phase, tr)
        if text ~= last_text then
            last_text = text
            pcall(widget.setText, widget, text)
        end
        if active then
            ui:scheduleIn(1, poll)
        end
        in_poll = false
    end

    ui:scheduleIn(1, poll)

    return function()
        active = false
        if type(ui.unschedule) == "function" then
            ui:unschedule(poll)
        end
    end
end

return Progress
