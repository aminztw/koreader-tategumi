-- 開卷卡片式設定頁面：繁簡雙向搜尋、偏好字體、電子書格式、啟用書源、下載資料夾
local Settings = require("kaijuan.settings.settings")
local Sources = require("kaijuan.api.sources")
local UIKit = require("kaijuan.ui.uikit")

local SettingsDialog = {}

local SCRIPT_LABELS = {
    ["zh-hant"] = "繁體中文",
    ["zh-hans"] = "簡體中文",
    any = "不限",
}

local ALL_FORMATS = { "epub", "mobi", "pdf", "txt", "azw", "cbz", "cbr" }

local function contains(list, val)
    for __, item in ipairs(list or {}) do
        if item == val then
            return true
        end
    end
    return false
end

local function toggleInList(list, val)
    local out = {}
    local found = false
    for __, item in ipairs(list or {}) do
        if item == val then
            found = true
        else
            table.insert(out, item)
        end
    end
    if not found then
        table.insert(out, val)
    end
    return out
end

local function notifyChanged(cb)
    if type(cb) == "function" then
        cb()
    end
end

local function formatSummary(formats)
    if type(formats) ~= "table" or #formats == 0 then
        return "EPUB"
    end
    if #formats == 1 then
        return formats[1]:upper()
    end
    return string.format("%s 等 %d 種", formats[1]:upper(), #formats)
end

local function showScriptPicker(on_changed)
    local deps = UIKit.loadDeps()
    local current = Settings:getScript()
    local dialog
    local buttons = {}
    for __, key in ipairs { "zh-hant", "zh-hans", "any" } do
        local chosen = key
        table.insert(buttons, {
            {
                text = (chosen == current and "✓ " or "　 ") .. SCRIPT_LABELS[chosen],
                callback = function()
                    Settings:setScript(chosen)
                    deps.UIManager:close(dialog)
                    notifyChanged(on_changed)
                end,
            },
        })
    end
    table.insert(buttons, {
        {
            text = "關閉",
            callback = function()
                deps.UIManager:close(dialog)
            end,
        },
    })
    dialog = deps.ButtonDialog:new {
        title = "偏好字體（繁／簡）\n維基文庫會優先回傳所選字體版本。",
        title_align = "left",
        buttons = buttons,
    }
    deps.UIManager:show(dialog)
    return dialog
end

local function showFormatPicker(on_changed)
    local deps = UIKit.loadDeps()
    local dialog
    local function reopen()
        local chosen = Settings:getPreferredFileTypes()
        local buttons = {}
        for __, ft in ipairs(ALL_FORMATS) do
            local fmt = ft
            local label = fmt:upper()
            if fmt == "epub" then
                label = "EPUB（最推薦）"
            end
            table.insert(buttons, {
                {
                    text = (contains(chosen, fmt) and "✓ " or "　 ") .. label,
                    callback = function()
                        local next_list = toggleInList(Settings:getPreferredFileTypes(), fmt)
                        if #next_list == 0 then
                            deps.UIManager:show(deps.InfoMessage:new {
                                text = "至少需保留一種電子書格式。",
                            })
                            return
                        end
                        Settings:setPreferredFileTypes(next_list)
                        deps.UIManager:close(dialog)
                        notifyChanged(on_changed)
                        reopen()
                    end,
                },
            })
        end
        table.insert(buttons, {
            {
                text = "完成",
                callback = function()
                    deps.UIManager:close(dialog)
                end,
            },
        })
        dialog = deps.ButtonDialog:new {
            title = "偏好電子書格式（可複選）",
            title_align = "left",
            buttons = buttons,
        }
        deps.UIManager:show(dialog)
    end
    reopen()
    return dialog
end

-- 供首頁「搜尋範圍」與設定頁共用的書源勾選器
function SettingsDialog.showSourcePicker(on_changed)
    local deps = UIKit.loadDeps()
    local dialog
    local function reopen()
        local enabled = Settings:getEnabledSources()
        local buttons = {}
        for __, sid in ipairs(Sources.allIds()) do
            local src = Sources.get(sid)
            if src then
                local info = UIKit.getSourceInfo(sid, src)
                local mark = contains(enabled, sid) and "✓ " or "　 "
                local source_id = sid
                table.insert(buttons, {
                    {
                        text = string.format("%s%s\n%s", mark, info.display_name, info.badge),
                        callback = function()
                            local next_list = toggleInList(Settings:getEnabledSources(), source_id)
                            Settings:setEnabledSources(next_list)
                            deps.UIManager:close(dialog)
                            notifyChanged(on_changed)
                            reopen()
                        end,
                    },
                })
            end
        end
        table.insert(buttons, {
            {
                text = "完成",
                callback = function()
                    deps.UIManager:close(dialog)
                end,
            },
        })
        dialog = deps.ButtonDialog:new {
            title = "啟用的搜尋書源（可複選）",
            title_align = "left",
            buttons = buttons,
        }
        deps.UIManager:show(dialog)
    end
    reopen()
    return dialog
end

local function editDownloadDirManually(on_changed)
    local deps = UIKit.loadDeps()
    local dialog
    dialog = deps.InputDialog:new {
        title = "手動輸入下載資料夾路徑",
        input = Settings:getDownloadDir(),
        buttons = {
            {
                {
                    text = "取消",
                    callback = function()
                        deps.UIManager:close(dialog)
                    end,
                },
                {
                    text = "儲存",
                    is_enter_default = true,
                    callback = function()
                        local dir = dialog:getInputText()
                        local ok, err = Settings:setDownloadDir(dir)
                        if not ok then
                            deps.UIManager:show(deps.InfoMessage:new { text = err })
                            return
                        end
                        deps.UIManager:close(dialog)
                        notifyChanged(on_changed)
                    end,
                },
            },
        },
    }
    deps.UIManager:show(dialog)
    if type(dialog.onShowKeyboard) == "function" then
        dialog:onShowKeyboard()
    end
    return dialog
end

local function showDownloadDirOptions(on_changed)
    local deps = UIKit.loadDeps()
    local dialog
    local buttons = {}

    if deps.PathChooser then
        table.insert(buttons, {
            {
                text = "從資料夾清單選擇",
                callback = function()
                    deps.UIManager:close(dialog)
                    local chooser = deps.PathChooser:new {
                        select_directory = true,
                        select_file = false,
                        path = Settings:getDownloadDir(),
                        onConfirm = function(dir_path)
                            local ok, err = Settings:setDownloadDir(dir_path)
                            if not ok then
                                deps.UIManager:show(deps.InfoMessage:new { text = err })
                                return
                            end
                            notifyChanged(on_changed)
                        end,
                    }
                    deps.UIManager:show(chooser)
                end,
            },
        })
    end

    table.insert(buttons, {
        {
            text = "手動輸入資料夾路徑",
            callback = function()
                deps.UIManager:close(dialog)
                editDownloadDirManually(on_changed)
            end,
        },
    })
    table.insert(buttons, {
        {
            text = "恢復預設資料夾",
            callback = function()
                deps.UIManager:close(dialog)
                Settings:resetDownloadDir()
                notifyChanged(on_changed)
                deps.UIManager:show(deps.InfoMessage:new {
                    text = "已恢復預設下載資料夾：\n" .. UIKit.shortenPath(Settings:getDownloadDir(), 42),
                })
            end,
        },
    })
    table.insert(buttons, {
        {
            text = "關閉",
            callback = function()
                deps.UIManager:close(dialog)
            end,
        },
    })

    dialog = deps.ButtonDialog:new {
        title = "下載儲存資料夾\n目前：" .. UIKit.shortenPath(Settings:getDownloadDir(), 40),
        title_align = "left",
        buttons = buttons,
    }
    deps.UIManager:show(dialog)
    return dialog
end

local function buildSettingCard(deps, width, opts)
    local sc = deps.sc
    return UIKit.createActionCard(deps, {
        width = width,
        pad_h = sc(12),
        pad_v = sc(10),
        btn_min_width = sc(110),
        btn_ratio = 0.28,
        btn_text = opts.button_text,
        btn_height = sc(44),
        btn_font_size = 17,
        btn_min_font_size = 14,
        btn_primary = opts.button_primary == true,
        show_parent = opts.show_parent,
        on_button = opts.callback,
        on_tap = opts.callback,
        build_left = function(left_w)
            return deps.VerticalGroup:new {
                align = "left",
                deps.TextWidget:new {
                    text = opts.title,
                    face = deps.getFace(20, true),
                    bold = true,
                    fgcolor = deps.Blitbuffer.COLOR_BLACK,
                    max_width = left_w,
                },
                deps.VerticalSpan:new { width = sc(3) },
                deps.TextBoxWidget:new {
                    text = opts.desc,
                    face = deps.getFace(16, false),
                    fgcolor = deps.Blitbuffer.COLOR_BLACK,
                    width = left_w,
                    alignment = "left",
                },
            }
        end,
    })
end

local function buildSettingsViewClass(deps)
    local View = UIKit.createScreenClass(deps, {
        paginated = false,
        defaults = { on_changed = nil },
    })

    function View:changed()
        self:refresh()
        notifyChanged(self.on_changed)
    end

    function View:buildLayout()
        local sc = deps.sc
        local sw = deps.Device.screen:getWidth()
        local sh = deps.Device.screen:getHeight()
        self.dimen = deps.Geom:new { w = sw, h = sh }

        local side_pad = sc(16)
        local content_w = sw - (side_pad * 2)

        local header_block = UIKit.createHeader(deps, {
            content_w = content_w,
            title = "中文書城設定",
            subtitle = "調整搜尋偏好與下載位置",
            show_parent = self,
            left_button = {
                text = "← 返回",
                width = sc(96),
                callback = function()
                    self:onClose()
                end,
            },
            right_buttons = {
                {
                    text = "關閉",
                    width = sc(76),
                    callback = function()
                        self:onClose()
                    end,
                },
            },
        })

        local expand = Settings:getExpandZhSearch()
        local script = Settings:getScript()
        local formats = Settings:getPreferredFileTypes()
        local all_ids = Sources.allIds()
        local enabled = Settings:getEnabledSources()
        local enabled_count = 0
        for __, sid in ipairs(enabled) do
            if Sources.get(sid) then
                enabled_count = enabled_count + 1
            end
        end
        local dir_short = UIKit.shortenPath(Settings:getDownloadDir(), 34)
        local history_count = #Settings:getSearchHistory()

        local card_gap = sc(9)
        local cards_col = deps.VerticalGroup:new {
            align = "center",
            buildSettingCard(deps, content_w, {
                title = "繁簡雙向搜尋",
                desc = "輸入繁體或簡體，自動同時搜尋兩邊書名",
                button_text = expand and "已開啟" or "已關閉",
                button_primary = expand,
                show_parent = self,
                callback = function()
                    Settings:setExpandZhSearch(not Settings:getExpandZhSearch())
                    self:changed()
                end,
            }),
            deps.VerticalSpan:new { width = card_gap },
            buildSettingCard(deps, content_w, {
                title = "偏好字體",
                desc = "維基文庫優先顯示繁體或簡體版本",
                button_text = SCRIPT_LABELS[script] or script,
                show_parent = self,
                callback = function()
                    showScriptPicker(function()
                        self:changed()
                    end)
                end,
            }),
            deps.VerticalSpan:new { width = card_gap },
            buildSettingCard(deps, content_w, {
                title = "偏好電子書格式",
                desc = "下載時優先挑選的格式，推薦 EPUB",
                button_text = formatSummary(formats),
                show_parent = self,
                callback = function()
                    showFormatPicker(function()
                        self:changed()
                    end)
                end,
            }),
            deps.VerticalSpan:new { width = card_gap },
            buildSettingCard(deps, content_w, {
                title = "啟用的搜尋書源",
                desc = "搜尋時要查詢哪些免費與私人書庫",
                button_text = string.format("%d / %d 個", enabled_count, #all_ids),
                show_parent = self,
                callback = function()
                    SettingsDialog.showSourcePicker(function()
                        self:changed()
                    end)
                end,
            }),
            deps.VerticalSpan:new { width = card_gap },
            buildSettingCard(deps, content_w, {
                title = "下載儲存資料夾",
                desc = dir_short,
                button_text = "變更",
                show_parent = self,
                callback = function()
                    showDownloadDirOptions(function()
                        self:changed()
                    end)
                end,
            }),
        }

        local bottom_area = deps.VerticalGroup:new {
            align = "center",
            deps.LineWidget:new {
                dimen = deps.Geom:new { w = content_w, h = sc(1) },
                background = deps.Blitbuffer.COLOR_DARK_GRAY,
            },
            deps.VerticalSpan:new { width = sc(10) },
            UIKit.createButton(deps, {
                text = string.format("清除最近搜尋紀錄 (%d)", history_count),
                width = content_w,
                height = sc(46),
                text_font_size = 18,
                min_font_size = 15,
                enabled = (history_count > 0),
                show_parent = self,
                callback = function()
                    Settings:clearSearchHistory()
                    self:changed()
                    deps.UIManager:show(deps.InfoMessage:new {
                        text = "已清除最近搜尋紀錄。",
                        timeout = 2,
                    })
                end,
            }),
            deps.VerticalSpan:new { width = sc(12) },
        }

        local main_col = deps.VerticalGroup:new {
            align = "center",
            header_block,
            deps.VerticalSpan:new { width = sc(12) },
            cards_col,
        }

        self[1] = UIKit.createFullScreenScaffold(deps, sw, sh, side_pad, main_col, bottom_area)
    end

    return View
end

function SettingsDialog.show(on_changed)
    local deps = UIKit.loadDeps()
    local View = buildSettingsViewClass(deps)
    local view = View:new { on_changed = on_changed }
    deps.UIManager:show(view)
    return view
end

SettingsDialog._buildSettingsViewClass = buildSettingsViewClass

return SettingsDialog
