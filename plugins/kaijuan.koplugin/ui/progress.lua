-- 輕量下載進度輪詢與可點擊取消的 E-Ink Toast（零頂層 KOReader 相依）
local Progress = {}

local MB = 1024 * 1024

function Progress.formatBytes(bytes)
    local b = tonumber(bytes) or 0
    if b < 0 then
        b = 0
    end
    if b >= MB then
        return string.format("%.1f MB", b / MB)
    end
    return string.format("%d KB", math.floor(b / 1024))
end

-- 純函式：格式化進度顯示文字（支援已知總大小百分比與未知總大小）
function Progress.formatProgressText(base_msg, size_bytes, total_bytes)
    base_msg = tostring(base_msg or "")
    local head, tail = base_msg:match("^(.-)\n(.*)$")
    head = head or base_msg

    local size = tonumber(size_bytes) or 0
    if size < 0 then
        size = 0
    end
    local total = tonumber(total_bytes)
    local line
    if total and total > 0 then
        local pct = math.min(100, math.floor((size / total) * 100))
        local cur_str, total_str
        if total >= MB then
            cur_str = string.format("%.1f MB", size / MB)
            total_str = string.format("%.1f MB", total / MB)
        else
            cur_str = string.format("%d KB", math.floor(size / 1024))
            total_str = string.format("%d KB", math.floor(total / 1024))
        end
        line = string.format("%s / %s (%d%%)", cur_str, total_str, pct)
    else
        line = "已下載 " .. Progress.formatBytes(size)
    end

    if tail and tail ~= "" then
        return head .. "\n" .. line .. "\n" .. tail
    end
    return head .. "\n" .. line
end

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
    local f = io.open(path, "rb")
    if not f then
        return 0
    end
    local size = f:seek("end") or 0
    f:close()
    return size
end

-- 建立可點擊或按任意鍵取消的高對比 E-Ink Toast
function Progress.createToast(deps, text)
    local sc = deps.sc
    local sw = deps.Device.screen:getWidth()
    local sh = deps.Device.screen:getHeight()

    local function nowSeconds()
        if deps.UIManager and type(deps.UIManager.getTime) == "function" then
            local ok, t = pcall(deps.UIManager.getTime, deps.UIManager)
            if ok and type(t) == "number" then
                return t
            end
        end
        return os.time()
    end

    local Toast = deps.InputContainer:extend {
        text = text or "",
        dismissable = true,
        dismiss_callback = nil,
    }

    function Toast:buildCard()
        local max_w = math.min(sw - sc(32), sc(600))
        local label_w = math.max(sc(220), max_w - sc(48))
        local label = deps.TextBoxWidget:new {
            text = self.text or "",
            face = deps.getFace(20, false),
            fgcolor = deps.Blitbuffer.COLOR_BLACK,
            width = label_w,
            alignment = "center",
        }
        local card = deps.FrameContainer:new {
            padding = sc(20),
            padding_left = sc(24),
            padding_right = sc(24),
            radius = sc(6),
            bordersize = sc(2),
            color = deps.Blitbuffer.COLOR_BLACK,
            background = deps.Blitbuffer.COLOR_WHITE,
            label,
        }
        self.card = card
        local size = card:getSize()
        card.dimen = deps.Geom:new {
            x = math.floor((sw - size.w) / 2),
            y = math.floor((sh - size.h) / 2),
            w = size.w,
            h = size.h,
        }
        self[1] = deps.CenterContainer:new {
            dimen = deps.Geom:new { w = sw, h = sh },
            card,
        }
    end

    function Toast:init()
        self.dimen = deps.Geom:new { w = sw, h = sh }
        self.key_events = {}
        self.ges_events = {}
        self._closing = false
        self:buildCard()

        if self.dismissable ~= false then
            if
                deps.Device.hasKeys
                and deps.Device:hasKeys()
                and deps.Device.input
                and deps.Device.input.group
                and deps.Device.input.group.Any
            then
                self.key_events.AnyKeyPressed = { { deps.Device.input.group.Any } }
            end
            if deps.GestureRange then
                self.ges_events.TapDismiss = {
                    deps.GestureRange:new {
                        ges = "tap",
                        range = deps.Geom:new { x = 0, y = 0, w = sw, h = sh },
                    },
                }
            end
        end
        self._created_at = nowSeconds()
    end

    local function handleDismiss(self)
        if self.dismissable == false or self._closing then
            return true
        end
        if self._created_at and (nowSeconds() - self._created_at) < 0.15 then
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

    function Toast:onShow()
        if deps.UIManager and type(deps.UIManager.setDirty) == "function" then
            deps.UIManager:setDirty(self, "ui", self.card and self.card.dimen or self.dimen)
        end
        return true
    end

    function Toast:onCloseWidget()
        if deps.UIManager and type(deps.UIManager.setDirty) == "function" then
            deps.UIManager:setDirty(nil, "ui", self.card and self.card.dimen or self.dimen)
        end
    end

    function Toast:close()
        if self._closing then
            return
        end
        self._closing = true
        if deps.UIManager and type(deps.UIManager.close) == "function" then
            deps.UIManager:close(self)
        end
    end

    function Toast:setText(new_text)
        new_text = new_text or ""
        if self._closing or new_text == self.text then
            return
        end
        self.text = new_text
        self:buildCard()
        if deps.UIManager then
            if type(deps.UIManager.setDirty) == "function" then
                deps.UIManager:setDirty(self, "ui", self.card and self.card.dimen or self.dimen)
            end
            if type(deps.UIManager.forceRePaint) == "function" then
                pcall(deps.UIManager.forceRePaint, deps.UIManager)
            end
        end
    end

    return Toast:new { text = text }
end

-- 每秒輪詢暫存檔大小並更新 Toast 文字，回傳 stop() 函式
function Progress.start(widget, base_msg, watch_spec, ui_mgr)
    if not widget or type(widget.setText) ~= "function" then
        return function() end
    end
    if not ui_mgr or type(ui_mgr.scheduleIn) ~= "function" then
        return function() end
    end
    watch_spec = watch_spec or {}
    local part_path = watch_spec.part_path
    local total_bytes = tonumber(watch_spec.total_bytes)
    if not total_bytes or total_bytes <= 0 then
        total_bytes = nil
    end

    local active = true
    local last_text = nil
    local poll
    poll = function()
        if not active then
            return
        end
        if type(ui_mgr.isShown) == "function" and not ui_mgr:isShown(widget) then
            active = false
            return
        end
        local size = defaultGetFileSize(part_path)
        local text = Progress.formatProgressText(base_msg, size, total_bytes)
        if text ~= last_text then
            last_text = text
            pcall(widget.setText, widget, text)
        end
        if active then
            ui_mgr:scheduleIn(1, poll)
        end
    end

    ui_mgr:scheduleIn(1, poll)
    return function()
        active = false
        if type(ui_mgr.unschedule) == "function" then
            ui_mgr:unschedule(poll)
        end
    end
end

return Progress
