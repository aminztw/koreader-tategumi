-- 共用高對比 E-Ink 卡片 UI 元件庫（延遲載入 KOReader 元件層；純文字/計算函式見 ui/format.lua）
local StringUtil = require("kaijuan.util.stringutil")
local Progress = require("kaijuan.ui.progress")
local Format = require("kaijuan.ui.format")

local UIKit = {}

-- 向後相容：重新匯出 ui.format 的所有純函式與常數
for k, v in pairs(Format) do
    UIKit[k] = v
end

-- ========== 延遲載入 KOReader UI 元件層 ==========

local cached_deps = nil

function UIKit._setDepsForTest(mock_deps)
    cached_deps = mock_deps
end

function UIKit.loadDeps()
    if cached_deps then
        return cached_deps
    end
    local Blitbuffer = require("ffi/blitbuffer")
    local BottomContainer = require("ui/widget/container/bottomcontainer")
    local Button = require("ui/widget/button")
    local ButtonDialog = require("ui/widget/buttondialog")
    local CenterContainer = require("ui/widget/container/centercontainer")
    local ConfirmBox = require("ui/widget/confirmbox")
    local Device = require("device")
    local FocusManager = require("ui/widget/focusmanager")
    local Font = require("ui/font")
    local FrameContainer = require("ui/widget/container/framecontainer")
    local Geom = require("ui/geometry")
    local GestureRange = require("ui/gesturerange")
    local HorizontalGroup = require("ui/widget/horizontalgroup")
    local HorizontalSpan = require("ui/widget/horizontalspan")
    local InfoMessage = require("ui/widget/infomessage")
    local InputContainer = require("ui/widget/container/inputcontainer")
    local InputDialog = require("ui/widget/inputdialog")
    local LeftContainer = require("ui/widget/container/leftcontainer")
    local LineWidget = require("ui/widget/linewidget")
    local MultiInputDialog = require("ui/widget/multiinputdialog")
    local OverlapGroup = require("ui/widget/overlapgroup")
    local ok_path, PathChooser = pcall(require, "ui/widget/pathchooser")
    local ok_net, NetworkMgr = pcall(require, "ui/network/manager")
    local ok_trap, Trapper = pcall(require, "ui/trapper")
    local RightContainer = require("ui/widget/container/rightcontainer")
    local ok_scroll, ScrollTextWidget = pcall(require, "ui/widget/scrolltextwidget")
    local TextBoxWidget = require("ui/widget/textboxwidget")
    local TextWidget = require("ui/widget/textwidget")
    local UIManager = require("ui/uimanager")
    local VerticalGroup = require("ui/widget/verticalgroup")
    local VerticalSpan = require("ui/widget/verticalspan")

    local function sc(val)
        return (Device.screen and Device.screen.scaleBySize and Device.screen:scaleBySize(val)) or val
    end

    local function getFace(size, bold)
        local ok, f = pcall(Font.getFace, Font, "cfont", size)
        if ok and f then
            return f
        end
        return Font:getFace(bold and "cfont" or "smallinfofont", size)
    end

    cached_deps = {
        Blitbuffer = Blitbuffer,
        BottomContainer = BottomContainer,
        Button = Button,
        ButtonDialog = ButtonDialog,
        CenterContainer = CenterContainer,
        ConfirmBox = ConfirmBox,
        Device = Device,
        FocusManager = FocusManager,
        Font = Font,
        FrameContainer = FrameContainer,
        Geom = Geom,
        GestureRange = GestureRange,
        HorizontalGroup = HorizontalGroup,
        HorizontalSpan = HorizontalSpan,
        InfoMessage = InfoMessage,
        InputContainer = InputContainer,
        InputDialog = InputDialog,
        LeftContainer = LeftContainer,
        LineWidget = LineWidget,
        MultiInputDialog = MultiInputDialog,
        NetworkMgr = ok_net and NetworkMgr or nil,
        OverlapGroup = OverlapGroup,
        PathChooser = ok_path and PathChooser or nil,
        RightContainer = RightContainer,
        ScrollTextWidget = ok_scroll and ScrollTextWidget or nil,
        TextBoxWidget = TextBoxWidget,
        TextWidget = TextWidget,
        Trapper = ok_trap and Trapper or nil,
        UIManager = UIManager,
        VerticalGroup = VerticalGroup,
        VerticalSpan = VerticalSpan,
        sc = sc,
        getFace = getFace,
    }
    return cached_deps
end

function UIKit.fitButtonFontSize(deps, text, btn_w, initial_size, min_size, bold, pad_h)
    if not btn_w or not text or text == "" then
        return initial_size
    end
    local max_w = math.max(12, btn_w - (pad_h * 2))
    for sz = initial_size, min_size, -1 do
        local tw = deps.TextWidget:new {
            text = text,
            face = deps.getFace(sz, bold),
            bold = bold,
        }
        local size = tw.getSize and tw:getSize()
        local w = (size and size.w) or (#text * sz)
        if w <= max_w then
            return sz
        end
    end
    return min_size
end

function UIKit.createButton(deps, opts)
    opts = opts or {}
    local sc = deps.sc
    local is_primary = opts.primary == true
    local bold = (opts.bold ~= false)
    local pad_h = opts.padding_h or sc(10)
    local pad_v = opts.padding_v or sc(6)
    local initial_size = opts.text_font_size or 18
    local min_size = opts.min_font_size or 14
    local chosen_size = UIKit.fitButtonFontSize(deps, opts.text or "", opts.width, initial_size, min_size, bold, pad_h)

    return deps.Button:new {
        text = opts.text or "",
        text_font_size = chosen_size,
        text_font_bold = bold,
        bordersize = opts.bordersize or sc(1),
        border_color = opts.border_color or deps.Blitbuffer.COLOR_BLACK,
        radius = opts.radius or sc(6),
        padding = opts.padding or (opts.width and 0 or nil),
        padding_h = opts.width and 0 or pad_h,
        padding_v = pad_v,
        width = opts.width,
        height = opts.height,
        preselect = is_primary,
        allow_flash = false,
        enabled = (opts.enabled ~= false),
        show_parent = opts.show_parent,
        callback = opts.callback,
    }
end

function UIKit.createCardFrame(deps, width, child, opts)
    opts = opts or {}
    local sc = deps.sc
    return deps.FrameContainer:new {
        width = width,
        padding_left = opts.padding_left or opts.padding_h or opts.padding or sc(12),
        padding_right = opts.padding_right or opts.padding_h or opts.padding or sc(12),
        padding_top = opts.padding_top or opts.padding_v or opts.padding or sc(10),
        padding_bottom = opts.padding_bottom or opts.padding_v or opts.padding or sc(10),
        bordersize = opts.bordersize or sc(1),
        color = opts.color or deps.Blitbuffer.COLOR_DARK_GRAY,
        background = opts.background or deps.Blitbuffer.COLOR_WHITE,
        radius = opts.radius or sc(6),
        child,
    }
end

-- 建立可整張點擊的卡片（自動避開右側動作按鈕，避免雙重觸發）
function UIKit.createTappableCard(deps, opts)
    opts = opts or {}
    local TappableCard = deps.InputContainer:extend {
        card = nil,
        action_btn = nil,
        on_tap = nil,
    }

    function TappableCard:init()
        self[1] = self.card
        self.dimen = self.card:getSize()
        self.ges_events = {
            TapCard = {
                deps.GestureRange:new {
                    ges = "tap",
                    range = function()
                        return self.dimen
                    end,
                },
            },
        }
    end

    function TappableCard:onTapCard(__, ges)
        if
            self.action_btn
            and self.action_btn.dimen
            and ges
            and ges.pos
            and type(self.action_btn.dimen.contains) == "function"
            and self.action_btn.dimen:contains(ges.pos)
        then
            return false
        end
        if type(self.on_tap) == "function" then
            self.on_tap()
        end
        return true
    end

    local card = UIKit.createCardFrame(deps, opts.width, opts.child, opts.frame_opts)
    return TappableCard:new {
        card = card,
        action_btn = opts.action_btn,
        on_tap = opts.on_tap,
    }
end

-- 統一頂部標題列：左側返回按鈕（選填）、主標題＋副標題（選填）、右側按鈕組（選填）＋底部 1px 分隔線
function UIKit.createHeader(deps, opts)
    opts = opts or {}
    local sc = deps.sc
    local content_w = opts.content_w
    local gap = sc(8)
    local left_w = 0
    local left_widget = nil

    if opts.left_button then
        local lb = opts.left_button
        left_w = lb.width or sc(96)
        left_widget = UIKit.createButton(deps, {
            text = lb.text,
            width = left_w,
            height = sc(40),
            text_font_size = 18,
            min_font_size = 15,
            padding_h = sc(4),
            primary = lb.primary,
            show_parent = opts.show_parent,
            callback = lb.callback,
        })
    end

    local right_w = 0
    local right_group = nil
    local right_buttons = opts.right_buttons or {}
    if #right_buttons > 0 then
        local btn_gap = sc(6)
        local row_items = { align = "center" }
        for i, rb in ipairs(right_buttons) do
            local bw = rb.width or sc(72)
            table.insert(
                row_items,
                UIKit.createButton(deps, {
                    text = rb.text,
                    width = bw,
                    height = sc(40),
                    text_font_size = 18,
                    min_font_size = 15,
                    padding_h = sc(4),
                    primary = rb.primary,
                    show_parent = opts.show_parent,
                    callback = rb.callback,
                })
            )
            if i < #right_buttons then
                table.insert(row_items, deps.HorizontalSpan:new { width = btn_gap })
            end
        end
        right_group = deps.HorizontalGroup:new(row_items)
        right_w = right_group:getSize().w
    end

    local reserved_w = (left_widget and (left_w + gap) or 0) + (right_group and (right_w + gap) or 0)
    local title_max_w = math.max(sc(100), content_w - reserved_w)

    local title_items = {
        align = opts.center_title and "center" or "left",
        deps.TextWidget:new {
            text = opts.title or "",
            face = deps.getFace(24, true),
            bold = true,
            fgcolor = deps.Blitbuffer.COLOR_BLACK,
            max_width = title_max_w,
        },
    }
    if StringUtil.assertValidString(opts.subtitle) then
        table.insert(title_items, deps.VerticalSpan:new { width = sc(2) })
        table.insert(
            title_items,
            deps.TextWidget:new {
                text = opts.subtitle,
                face = deps.getFace(16, false),
                fgcolor = deps.Blitbuffer.COLOR_BLACK,
                max_width = title_max_w,
            }
        )
    end
    local title_col = deps.VerticalGroup:new(title_items)

    local hdr_h = title_col:getSize().h
    if left_widget then
        hdr_h = math.max(hdr_h, left_widget:getSize().h)
    end
    if right_group then
        hdr_h = math.max(hdr_h, right_group:getSize().h)
    end

    local row_items = { align = "center" }
    if left_widget then
        table.insert(
            row_items,
            deps.LeftContainer:new {
                dimen = deps.Geom:new { w = left_w, h = hdr_h },
                left_widget,
            }
        )
        table.insert(row_items, deps.HorizontalSpan:new { width = gap })
    end

    if opts.center_title then
        table.insert(
            row_items,
            deps.CenterContainer:new {
                dimen = deps.Geom:new { w = title_max_w, h = hdr_h },
                title_col,
            }
        )
    else
        table.insert(
            row_items,
            deps.LeftContainer:new {
                dimen = deps.Geom:new { w = title_max_w, h = hdr_h },
                title_col,
            }
        )
    end

    if right_group then
        table.insert(row_items, deps.HorizontalSpan:new { width = gap })
        table.insert(
            row_items,
            deps.RightContainer:new {
                dimen = deps.Geom:new { w = right_w, h = hdr_h },
                right_group,
            }
        )
    end

    return deps.VerticalGroup:new {
        align = "center",
        deps.VerticalSpan:new { width = sc(6) },
        deps.HorizontalGroup:new(row_items),
        deps.VerticalSpan:new { width = sc(6) },
        deps.LineWidget:new {
            dimen = deps.Geom:new { w = content_w, h = sc(1) },
            background = deps.Blitbuffer.COLOR_DARK_GRAY,
        },
    }
end

-- 統一底部分頁列：上一頁 | 第 X / Y 頁 | 下一頁（支援客製右側按鈕文字與 primary 樣式）
function UIKit.createFooterPagination(deps, opts)
    opts = opts or {}
    local sc = deps.sc
    local content_w = opts.content_w
    local nav_w = opts.nav_w or sc(118)
    local info_w = math.max(sc(80), content_w - (nav_w * 2))
    local page = opts.page or 1
    local total_pages = opts.total_pages or 1
    local right_text = opts.right_text or "下一頁"
    local right_enabled = opts.right_enabled
    if right_enabled == nil then
        right_enabled = (page < total_pages)
    end

    local prev_btn = UIKit.createButton(deps, {
        text = opts.left_text or "上一頁",
        width = nav_w,
        height = sc(42),
        text_font_size = 18,
        min_font_size = 15,
        enabled = (page > 1),
        show_parent = opts.show_parent,
        callback = opts.on_prev,
    })
    local next_btn = UIKit.createButton(deps, {
        text = right_text,
        width = nav_w,
        height = sc(42),
        text_font_size = 18,
        min_font_size = 15,
        primary = opts.right_primary == true,
        enabled = right_enabled,
        show_parent = opts.show_parent,
        callback = opts.on_next,
    })
    local page_label = deps.CenterContainer:new {
        dimen = deps.Geom:new { w = info_w, h = sc(42) },
        deps.TextWidget:new {
            text = string.format("第 %d / %d 頁", page, total_pages),
            face = deps.getFace(18, true),
            bold = true,
            fgcolor = deps.Blitbuffer.COLOR_BLACK,
        },
    }

    return deps.VerticalGroup:new {
        align = "center",
        deps.LineWidget:new {
            dimen = deps.Geom:new { w = content_w, h = sc(1) },
            background = deps.Blitbuffer.COLOR_DARK_GRAY,
        },
        deps.VerticalSpan:new { width = sc(6) },
        deps.HorizontalGroup:new {
            align = "center",
            prev_btn,
            page_label,
            next_btn,
        },
        deps.VerticalSpan:new { width = sc(6) },
    }
end

-- 量測底部分頁列實際渲染高度，避免因不同 DPI 或邊框誤差造成卡片被裁切
function UIKit.measureFooterHeight(deps, content_w)
    local probe = UIKit.createFooterPagination(deps, {
        content_w = content_w,
        page = 1,
        total_pages = 1,
    })
    local sz = probe and probe.getSize and probe:getSize()
    if sz and tonumber(sz.h) and sz.h > 0 then
        return sz.h
    end
    return deps.sc(58)
end

-- 多行圓角可點擊關鍵字標籤（每行最多 3 個，依實測寬度自動換行）
function UIKit.createTagChips(deps, labels, max_w, on_tap, show_parent)
    local sc = deps.sc
    local gap_x = sc(10)
    local gap_y = sc(10)
    local max_per_row = 3
    local pad_h = sc(14)
    local max_chip_w = math.max(sc(60), max_w)

    local entries = {}
    for __, label in ipairs(labels or {}) do
        local display = UIKit.utf8Truncate(tostring(label), 10)
        local chosen_label = label
        local btn = UIKit.createButton(deps, {
            text = display,
            text_font_size = 18,
            min_font_size = 15,
            bold = false,
            padding_h = pad_h,
            padding_v = sc(8),
            radius = sc(14),
            bordersize = sc(1),
            border_color = deps.Blitbuffer.COLOR_DARK_GRAY,
            show_parent = show_parent,
            callback = function()
                if type(on_tap) == "function" then
                    on_tap(chosen_label)
                end
            end,
        })
        local sz = btn.getSize and btn:getSize() or nil
        local cw = (type(sz) == "table" and tonumber(sz.w)) or sc(96)
        local ch = (type(sz) == "table" and tonumber(sz.h)) or sc(40)
        table.insert(entries, {
            widget = btn,
            w = math.min(cw, max_chip_w),
            h = ch,
        })
    end

    local rows = { align = "center" }
    local row_count = 0
    local idx = 1
    while idx <= #entries do
        local row_items = { align = "center" }
        local count_in_row = 0
        local row_w = 0
        local row_h = sc(38)

        while idx <= #entries and count_in_row < max_per_row do
            local entry = entries[idx]
            local needed = (count_in_row > 0) and (gap_x + entry.w) or entry.w
            if count_in_row > 0 and (row_w + needed) > max_w then
                break
            end
            if count_in_row > 0 then
                table.insert(row_items, deps.HorizontalSpan:new { width = gap_x })
            end
            table.insert(row_items, entry.widget)
            row_w = row_w + needed
            if entry.h > row_h then
                row_h = entry.h
            end
            count_in_row = count_in_row + 1
            idx = idx + 1
        end

        if row_count > 0 then
            table.insert(rows, deps.VerticalSpan:new { width = gap_y })
        end
        row_count = row_count + 1
        table.insert(
            rows,
            deps.CenterContainer:new {
                dimen = deps.Geom:new { w = max_w, h = row_h },
                deps.HorizontalGroup:new(row_items),
            }
        )
    end

    return deps.VerticalGroup:new(rows)
end

-- 全螢幕白底框架，固定底部工具列／分頁列
function UIKit.createFullScreenScaffold(deps, sw, sh, side_pad, main_col, bottom_widget)
    local top_frame = deps.FrameContainer:new {
        width = sw,
        height = sh,
        padding_left = side_pad,
        padding_right = side_pad,
        padding_top = 0,
        padding_bottom = 0,
        bordersize = 0,
        background = deps.Blitbuffer.COLOR_WHITE,
        main_col,
    }

    if not bottom_widget then
        return top_frame
    end

    local bottom_container = deps.BottomContainer:new {
        dimen = deps.Geom:new { w = sw, h = sh },
        deps.FrameContainer:new {
            width = sw,
            padding_left = side_pad,
            padding_right = side_pad,
            padding_top = 0,
            padding_bottom = 0,
            bordersize = 0,
            background = deps.Blitbuffer.COLOR_WHITE,
            bottom_widget,
        },
    }

    return deps.OverlapGroup:new {
        dimen = deps.Geom:new { w = sw, h = sh },
        top_frame,
        bottom_container,
    }
end

-- 全螢幕視圖基礎類別：統一處理 dimensions、返回鍵、翻頁鍵與左右滑動
function UIKit.createScreenClass(deps, opts)
    opts = opts or {}
    local proto = { covers_fullscreen = true }
    for k, v in pairs(opts.defaults or {}) do
        proto[k] = v
    end
    local View = deps.FocusManager:extend(proto)

    function View:init()
        local sw = deps.Device.screen:getWidth()
        local sh = deps.Device.screen:getHeight()
        self.dimen = deps.Geom:new { w = sw, h = sh }
        self.key_events = {
            Close = { { "Back" }, { "Escape" } },
        }
        if opts.paginated then
            self.key_events.NextPage = { { "RPgFwd" }, { "LPgFwd" } }
            self.key_events.PrevPage = { { "RPgBack" }, { "LPgBack" } }
            self.ges_events = {
                SwipeNav = {
                    deps.GestureRange:new {
                        ges = "swipe",
                        range = function()
                            return self.dimen
                        end,
                    },
                },
            }
        end
        if type(self.onInit) == "function" then
            self:onInit()
        end
        self:buildLayout()
    end

    function View:refresh()
        self:buildLayout()
        deps.UIManager:setDirty(self, "ui")
    end

    if opts.paginated then
        function View:onNextPage()
            if (self.page or 1) < (self.total_pages or 1) then
                self.page = (self.page or 1) + 1
                self:refresh()
            end
            return true
        end

        function View:onPrevPage()
            if (self.page or 1) > 1 then
                self.page = self.page - 1
                self:refresh()
            end
            return true
        end

        function View:onSwipeNav(__, ges)
            if not ges or not ges.direction or (self.total_pages or 1) <= 1 then
                return false
            end
            if ges.direction == "west" then
                return self:onNextPage()
            elseif ges.direction == "east" then
                return self:onPrevPage()
            end
            return false
        end
    end

    function View:onClose()
        if type(opts.on_close) == "function" then
            return opts.on_close(self)
        end
        deps.UIManager:close(self)
        return true
    end

    function View:onShow()
        deps.UIManager:setDirty(self, "ui")
        return true
    end

    function View:onCloseWidget()
        deps.UIManager:setDirty(nil, "ui")
    end

    return View
end

-- 標準雙欄可點擊卡片：左側自訂內容 + 右側動作按鈕（自動避開按鈕點擊區）
function UIKit.createActionCard(deps, opts)
    opts = opts or {}
    local sc = deps.sc
    local pad_h = opts.pad_h or sc(12)
    local pad_v = opts.pad_v or sc(8)
    local gap = opts.gap or sc(10)
    local width = opts.width
    local inner_w = width - (pad_h * 2) - sc(2)
    local btn_w = opts.btn_width
        or math.max(opts.btn_min_width or sc(86), math.floor(inner_w * (opts.btn_ratio or 0.22)))
    local left_w = math.max(sc(140), inner_w - btn_w - gap)

    local left_col = opts.build_left(left_w)
    local action_btn = UIKit.createButton(deps, {
        text = opts.btn_text or "",
        width = btn_w,
        height = opts.btn_height or sc(44),
        text_font_size = opts.btn_font_size or 18,
        min_font_size = opts.btn_min_font_size or 14,
        primary = opts.btn_primary == true,
        show_parent = opts.show_parent,
        callback = opts.on_button or opts.on_tap,
    })

    local row = deps.HorizontalGroup:new {
        align = "center",
        deps.LeftContainer:new {
            dimen = deps.Geom:new { w = left_w, h = left_col:getSize().h },
            left_col,
        },
        deps.HorizontalSpan:new { width = gap },
        deps.RightContainer:new {
            dimen = deps.Geom:new { w = btn_w, h = action_btn:getSize().h },
            action_btn,
        },
    }

    local frame_opts = opts.frame_opts or {}
    frame_opts.padding_left = frame_opts.padding_left or pad_h
    frame_opts.padding_right = frame_opts.padding_right or pad_h
    frame_opts.padding_top = frame_opts.padding_top or pad_v
    frame_opts.padding_bottom = frame_opts.padding_bottom or pad_v

    return UIKit.createTappableCard(deps, {
        width = width,
        child = row,
        action_btn = action_btn,
        on_tap = opts.on_tap or opts.on_button,
        frame_opts = frame_opts,
    })
end

-- 等寬水平分段分頁列（支援首頁三分頁、指南四分頁與書源篩選列）
function UIKit.createSegmentedBar(deps, opts)
    opts = opts or {}
    local sc = deps.sc
    local items = opts.items or {}
    if #items == 0 then
        return nil
    end
    local content_w = opts.content_w
    local gap = opts.gap or sc(6)
    local item_w = math.floor((content_w - (gap * (#items - 1))) / #items)
    local row = { align = "center" }
    for i, spec in ipairs(items) do
        local w = (i == #items)
                and (content_w - (item_w * (#items - 1)) - (gap * (#items - 1)))
            or item_w
        local target_key = spec.key
        table.insert(
            row,
            UIKit.createButton(deps, {
                text = spec.label,
                width = w,
                height = opts.height or sc(40),
                text_font_size = opts.font_size or 18,
                min_font_size = opts.min_font_size or 15,
                padding_h = sc(4),
                primary = (opts.active_key == target_key),
                show_parent = opts.show_parent,
                callback = function()
                    if type(opts.on_select) == "function" then
                        opts.on_select(target_key)
                    end
                end,
            })
        )
        if i < #items then
            table.insert(row, deps.HorizontalSpan:new { width = gap })
        end
    end
    return deps.HorizontalGroup:new(row)
end

-- 置中空狀態卡片（標題 + 說明 + 可選主按鈕）
function UIKit.createEmptyStateCard(deps, opts)
    opts = opts or {}
    local sc = deps.sc
    local content_w = opts.content_w
    local padding = opts.padding or sc(22)
    local body_items = {
        align = "center",
        deps.TextWidget:new {
            text = opts.title or "",
            face = deps.getFace(22, true),
            bold = true,
            fgcolor = deps.Blitbuffer.COLOR_BLACK,
        },
        deps.VerticalSpan:new { width = sc(10) },
        deps.TextBoxWidget:new {
            text = opts.body or "",
            face = deps.getFace(18, false),
            fgcolor = deps.Blitbuffer.COLOR_BLACK,
            width = content_w - (padding * 2) - sc(8),
            alignment = "center",
        },
    }
    if opts.button then
        table.insert(body_items, deps.VerticalSpan:new { width = sc(18) })
        table.insert(
            body_items,
            UIKit.createButton(deps, {
                text = opts.button.text,
                width = opts.button.width or math.min(content_w - sc(48), sc(240)),
                height = opts.button.height or sc(48),
                text_font_size = 18,
                min_font_size = 15,
                primary = true,
                show_parent = opts.show_parent,
                callback = opts.button.callback,
            })
        )
    end
    local col = deps.VerticalGroup:new { align = "center" }
    if (opts.top_span or 0) > 0 then
        table.insert(col, deps.VerticalSpan:new { width = opts.top_span })
    end
    table.insert(col, UIKit.createCardFrame(deps, content_w, deps.VerticalGroup:new(body_items), { padding = padding }))
    return col
end

-- 顯示等待提示並在 E-Ink 上強制重繪後執行同步工作，結束時確保關閉提示
function UIKit.runWithWaiting(deps, message, work_fn)
    local waiting = deps.InfoMessage:new { text = message }
    deps.UIManager:show(waiting)
    if type(deps.UIManager.forceRePaint) == "function" then
        pcall(deps.UIManager.forceRePaint, deps.UIManager)
    end
    local results = { pcall(work_fn) }
    deps.UIManager:close(waiting)
    local ok = table.remove(results, 1)
    if not ok then
        error(results[1], 0)
    end
    return unpack(results)
end

-- 支援自動連網（NetworkMgr）與可點擊取消子程序（Trapper + Progress）的統一任務執行器
function UIKit.runAsyncTask(deps, opts)
    opts = opts or {}
    local message = opts.message or "處理中…"
    local work = opts.work
    local on_done = opts.on_done or function() end
    local require_online = (opts.require_online ~= false)
    local has_trapper = deps.Trapper
        and type(deps.Trapper.wrap) == "function"
        and type(deps.Trapper.dismissableRunInSubprocess) == "function"
    local has_online = require_online
        and deps.NetworkMgr
        and type(deps.NetworkMgr.runWhenOnline) == "function"

    if has_trapper then
        local function launch()
            deps.Trapper:wrap(function()
                collectgarbage("collect")
                local toast_msg = message
                if not toast_msg:find("取消", 1, true) then
                    toast_msg = toast_msg .. "\n（點擊螢幕可取消）"
                end
                local toast = Progress.createToast(deps, toast_msg)
                deps.UIManager:show(toast)
                local stop_progress = function() end
                if opts.watch then
                    stop_progress = Progress.start(toast, toast_msg, opts.watch, deps.UIManager)
                end

                local results = { deps.Trapper:dismissableRunInSubprocess(work, toast) }
                stop_progress()
                toast.dismiss_callback = nil
                toast:close()

                local completed = table.remove(results, 1)
                if not completed then
                    if type(opts.on_cancel_cleanup) == "function" then
                        pcall(opts.on_cancel_cleanup)
                    end
                    on_done(false)
                    return
                end
                on_done(true, unpack(results))
            end)
        end
        if has_online then
            deps.NetworkMgr:runWhenOnline(launch)
        else
            launch()
        end
        return nil
    end

    local function runSync()
        local results = { UIKit.runWithWaiting(deps, message, work) }
        return on_done(true, unpack(results))
    end
    if has_online then
        local ret
        deps.NetworkMgr:runWhenOnline(function()
            ret = runSync()
        end)
        return ret
    end
    return runSync()
end

return UIKit
