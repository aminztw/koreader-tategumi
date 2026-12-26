--[[--
繁中字型管理 (tcfontman.koplugin)

從官方 GitHub 來源下載、校驗並安裝繁體中文開源字型（SIL OFL 1.1），
提供新手友善的卡片式字型市集、即時繁中試讀預覽、白話引導與進階設定收合。
支援 Kindle / Kobo 第一階段原生共用與 KOReader 隔離模式，
並預留 Android（HyRead Gaze Pro XC / 文石 BOOX）平台適配層。

@module koplugin.tcfontman
--]]--

local ButtonDialog = require("ui/widget/buttondialog")
local ConfirmBox = require("ui/widget/confirmbox")
local Device = require("device")
local InfoMessage = require("ui/widget/infomessage")
local InputDialog = require("ui/widget/inputdialog")
local NetworkMgr = require("ui/network/manager")
local TextViewer = require("ui/widget/textviewer")
local Trapper = require("ui/trapper")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local lfs = require("libs/libkoreader-lfs")
local logger = require("logger")
local socketutil = require("socketutil")
local util = require("util")

local plugin_dir = debug.getinfo(1, "S").source:sub(2):match("^(.*)[/\\]") or "."
local Platform = dofile(plugin_dir .. "/platform.lua")
local Catalog = dofile(plugin_dir .. "/catalog.lua")
local Mirror = dofile(plugin_dir .. "/mirror.lua")
local Progress = dofile(plugin_dir .. "/progress.lua")
local Downloader = dofile(plugin_dir .. "/downloader.lua")
local UI = dofile(plugin_dir .. "/ui.lua")

local SETTING_INSTALL_MODE = "tcfontman_install_mode"
local SETTING_CATALOG_URL = "tcfontman_catalog_url"

local TCFontMan = WidgetContainer:extend{
    name = "tcfontman",
    is_doc_only = false,
}

local function formatBytes(bytes)
    if util.getFriendlySize and type(bytes) == "number" and bytes > 0 then
        return util.getFriendlySize(bytes)
    end
    return UI.formatBytes(bytes)
end

local function invokeCallback(cb)
    if type(cb) == "function" then
        cb()
    end
end

function TCFontMan:init()
    self.platform_info = Platform.detect()
    self.cache_dir = Platform.getCacheDir()
    self.state_dir = Platform.getStateDir()
    self.catalog = Catalog.new(plugin_dir, self.state_dir)
    self.ui.menu:registerToMainMenu(self)
end

function TCFontMan:getInstallMode()
    local saved = G_reader_settings and G_reader_settings:readSetting(SETTING_INSTALL_MODE)
    return Platform.normalizeMode(saved or self.platform_info.default_mode, self.platform_info)
end

function TCFontMan:getTargetDir()
    return Platform.getTargetDir(self:getInstallMode(), self.platform_info)
end

function TCFontMan:setInstallMode(mode, on_changed)
    local effective = Platform.normalizeMode(mode, self.platform_info)
    if G_reader_settings then
        G_reader_settings:saveSetting(SETTING_INSTALL_MODE, effective)
    end
    invokeCallback(on_changed)
    local target_dir = Platform.getTargetDir(effective, self.platform_info)
    local note = effective == Platform.MODE_SHARED
        and self.platform_info.shared_note
        or "字型將安裝於 KOReader 專用資料夾，不會影響原生系統書櫃。"
    UIManager:show(InfoMessage:new{
        text = "已切換安裝位置：\n" .. target_dir .. "\n\n" .. note,
    })
end

function TCFontMan:getMirrorSummaryLabel()
    local prefix = Mirror.getPrefix()
    if not prefix then
        return "未設定"
    end
    local host = tostring(Mirror.getDisplayName(prefix) or "已啟用")
    if Mirror.isAlwaysEnabled() then
        return "優先 · " .. host
    end
    return "備援 · " .. host
end

function TCFontMan:getCatalogSourceLabel()
    if util.fileExists(self.catalog.remote_path) then
        return "遠端快取"
    end
    return "內建"
end

function TCFontMan:addToMainMenu(menu_items)
    menu_items.tcfontman = {
        text = "繁中字型管理",
        sorting_hint = "more_tools",
        callback = function()
            self:openHome()
        end,
    }
end

function TCFontMan:openHome()
    return UI.openHome(self)
end

function TCFontMan:openFontDetail(font, home_view)
    return UI.openFontDetail(self, font, home_view)
end

function TCFontMan:openBeginnerGuide()
    return UI.showBeginnerGuide(self.platform_info)
end

function TCFontMan:quickInstallFont(font, home_view)
    local installed_state = self.catalog:loadInstalled()
    local status, record = self.catalog:getFontStatus(font, installed_state, self:getTargetDir())
    local variant_keys = self.catalog:getVariantKeys(font)
    local on_done = function()
        if home_view and type(home_view.refresh) == "function" then
            home_view:refresh()
        end
    end

    if #variant_keys > 0 then
        UI.showVariantPicker(font, status, record, self, function(chosen_key)
            self:startInstallFlow(font, chosen_key, on_done)
        end)
    else
        self:startInstallFlow(font, nil, on_done)
    end
end

function TCFontMan:openInstallModePicker(on_changed)
    local current_mode = self:getInstallMode()
    local dialog
    local buttons = {}

    if self.platform_info.shared_supported and self.platform_info.shared_dir then
        local mark = (current_mode == Platform.MODE_SHARED) and "✓ " or ""
        table.insert(buttons, {
            {
                text = mark .. "與原生書櫃共用（推薦）\n" .. self.platform_info.shared_dir,
                callback = function()
                    UIManager:close(dialog)
                    self:setInstallMode(Platform.MODE_SHARED, on_changed)
                end,
            },
        })
    end

    local iso_mark = (current_mode == Platform.MODE_ISOLATED) and "✓ " or ""
    table.insert(buttons, {
        {
            text = iso_mark .. "僅供 KOReader 使用\nkoreader/fonts/tc_downloader/",
            callback = function()
                UIManager:close(dialog)
                self:setInstallMode(Platform.MODE_ISOLATED, on_changed)
            end,
        },
    })

    table.insert(buttons, {
        {
            text = "關閉",
            callback = function()
                UIManager:close(dialog)
            end,
        },
    })

    local hint = "選擇字型要放在哪裡："
    if self.platform_info.id == "android" then
        hint = hint .. "\n（Android 11+ 若選共用模式，請先開啟「所有檔案存取權限」）"
    end

    dialog = ButtonDialog:new{
        title = hint,
        title_align = "left",
        buttons = buttons,
    }
    UIManager:show(dialog)
end

function TCFontMan:openMirrorSettingsDialog(on_changed)
    local prefix = Mirror.getPrefix()
    local has_mirror = prefix ~= nil
    local host = Mirror.getDisplayName(prefix)
    local always = has_mirror and Mirror.isAlwaysEnabled()
    local dialog

    local buttons = {
        {
            {
                text = has_mirror
                    and ("修改鏡像網址（目前：" .. tostring(host) .. "）")
                    or "設定 HTTPS GitHub 鏡像網址",
                callback = function()
                    UIManager:close(dialog)
                    self:promptMirrorPrefix(on_changed)
                end,
            },
        },
    }

    if has_mirror then
        table.insert(buttons, {
            {
                text = (always and "✓ " or "") .. "優先使用鏡像（失敗自動退回直連）",
                callback = function()
                    UIManager:close(dialog)
                    local next_val = not Mirror.isAlwaysEnabled()
                    Mirror.setAlwaysEnabled(next_val)
                    invokeCallback(on_changed)
                    UIManager:show(InfoMessage:new{
                        text = next_val
                            and "已切換為「優先使用鏡像」，失敗時將自動退回 GitHub 直連。"
                            or "已切換為「直連失敗時自動切換鏡像」。",
                    })
                end,
            },
        })
    end

    table.insert(buttons, {
        {
            text = "測試鏡像與直連連線",
            callback = function()
                UIManager:close(dialog)
                self:testMirrorConnectivity()
            end,
        },
    })

    table.insert(buttons, {
        {
            text = "關閉",
            callback = function()
                UIManager:close(dialog)
            end,
        },
    })

    dialog = ButtonDialog:new{
        title = "下載加速鏡像設定\n若下載速度正常，留空不設定即可。",
        title_align = "left",
        buttons = buttons,
    }
    UIManager:show(dialog)
end

function TCFontMan:promptMirrorPrefix(on_changed)
    local current = Mirror.getPrefix() or ""
    local dialog
    dialog = InputDialog:new{
        title = "設定 HTTPS GitHub 鏡像前綴\n（僅套用於含 SHA-256 的下載；留空即停用）",
        input = current,
        input_hint = "https://mirror.example/",
        buttons = {
            {
                {
                    text = "取消",
                    id = "close",
                    callback = function()
                        UIManager:close(dialog)
                    end,
                },
                {
                    text = "儲存",
                    is_enter_default = true,
                    callback = function()
                        local raw = (dialog:getInputText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
                        if raw == "" then
                            Mirror.setPrefix("")
                            invokeCallback(on_changed)
                            UIManager:close(dialog)
                            UIManager:show(InfoMessage:new{
                                text = "已清除並停用 GitHub 下載鏡像。",
                            })
                            return
                        end
                        if not Mirror.setPrefix(raw) then
                            UIManager:show(InfoMessage:new{
                                text = "鏡像網址格式無效。\n僅接受 https:// 開頭且不含空白、? 或 # 的前綴網址。",
                            })
                            return
                        end
                        local saved = Mirror.getPrefix()
                        invokeCallback(on_changed)
                        UIManager:close(dialog)
                        UIManager:show(InfoMessage:new{
                            text = "已儲存 GitHub 鏡像：\n" .. tostring(saved)
                                .. "\n\n安全說明：僅套用於白名單 GitHub 網域且具備 SHA-256 校驗值的字型下載，並強制驗證雜湊。",
                        })
                    end,
                },
            },
        },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function TCFontMan:testMirrorConnectivity()
    local prefix = Mirror.getPrefix()
    local ua = socketutil.USER_AGENT or "KOReader-tcfontman"
    NetworkMgr:runWhenOnline(function()
        Trapper:wrap(function()
            collectgarbage("collect")
            local completed, res = Trapper:dismissableRunInSubprocess(function()
                local d_ok, d_code, d_err = Mirror.probeUrl(Mirror.PROBE_TEST_URL, {
                    timeout = 8,
                    user_agent = ua,
                })
                local out = {
                    direct = { ok = d_ok, code = d_code, err = d_err },
                }
                if prefix then
                    local m_ok, m_code, m_err = Mirror.probeUrl(prefix .. Mirror.PROBE_TEST_URL, {
                        timeout = 8,
                        user_agent = ua,
                    })
                    out.mirror = { ok = m_ok, code = m_code, err = m_err, host = Mirror.getDisplayName(prefix) }
                end
                return out
            end, "正在測試 GitHub 直連與鏡像連線...\n（點擊螢幕可取消）")

            if not completed or not res then
                UIManager:show(InfoMessage:new{ text = "已取消連線測試。" })
                return
            end

            local function fmt(r)
                if r.ok then
                    return "✓ 可連線（HTTP " .. tostring(r.code) .. "）"
                end
                return "✕ 失敗（" .. tostring(r.err or ("HTTP " .. tostring(r.code))) .. "）"
            end

            local lines = {
                "【連線測試結果】",
                "測試目標：GitHub 授權檔（OFL.txt）",
                "",
                "• GitHub 直連：" .. fmt(res.direct),
            }
            if res.mirror then
                table.insert(lines, "• 鏡像（" .. tostring(res.mirror.host) .. "）：" .. fmt(res.mirror))
                table.insert(lines, "• 目前策略：" .. (Mirror.isAlwaysEnabled() and "優先使用鏡像" or "直連失敗時自動切換鏡像"))
            else
                table.insert(lines, "• 鏡像：未設定")
            end
            UIManager:show(InfoMessage:new{ text = table.concat(lines, "\n") })
        end)
    end)
end

function TCFontMan:openRemoteCatalogDialog(on_changed)
    local saved_url = G_reader_settings and G_reader_settings:readSetting(SETTING_CATALOG_URL) or ""
    local has_remote = util.fileExists(self.catalog.remote_path)
    local dialog

    local buttons = {
        {
            {
                text = saved_url ~= "" and "修改遠端清單網址" or "設定遠端 fonts.json 網址",
                callback = function()
                    UIManager:close(dialog)
                    self:promptRemoteCatalogUrl(on_changed)
                end,
            },
        },
    }

    if saved_url ~= "" then
        table.insert(buttons, {
            {
                text = "立即從遠端更新清單",
                callback = function()
                    UIManager:close(dialog)
                    self:updateRemoteCatalog(saved_url, on_changed)
                end,
            },
        })
    end

    if has_remote then
        table.insert(buttons, {
            {
                text = "還原內建字型清單",
                callback = function()
                    UIManager:close(dialog)
                    local ok, err = self.catalog:clearRemoteCatalog()
                    if ok then
                        invokeCallback(on_changed)
                        UIManager:show(InfoMessage:new{
                            text = "已移除遠端快取，還原為外掛內建的字型清單。",
                        })
                    else
                        UIManager:show(InfoMessage:new{
                            text = "還原失敗：" .. tostring(err),
                        })
                    end
                end,
            },
        })
    end

    table.insert(buttons, {
        {
            text = "關閉",
            callback = function()
                UIManager:close(dialog)
            end,
        },
    })

    dialog = ButtonDialog:new{
        title = "遠端字型清單管理\n目前來源：" .. self:getCatalogSourceLabel(),
        title_align = "left",
        buttons = buttons,
    }
    UIManager:show(dialog)
end

function TCFontMan:promptRemoteCatalogUrl(on_changed)
    local current_url = G_reader_settings and G_reader_settings:readSetting(SETTING_CATALOG_URL) or ""
    local dialog
    dialog = InputDialog:new{
        title = "設定遠端 fonts.json 網址",
        input = current_url,
        input_hint = "https://.../fonts.json",
        buttons = {
            {
                {
                    text = "取消",
                    id = "close",
                    callback = function()
                        UIManager:close(dialog)
                    end,
                },
                {
                    text = "儲存",
                    is_enter_default = true,
                    callback = function()
                        local url = (dialog:getInputText() or ""):gsub("^%s+", ""):gsub("%s+$", "")
                        if url ~= "" and not url:match("^https?://") then
                            UIManager:show(InfoMessage:new{
                                text = "網址必須以 http:// 或 https:// 開頭。",
                            })
                            return
                        end
                        if G_reader_settings then
                            G_reader_settings:saveSetting(SETTING_CATALOG_URL, url)
                        end
                        invokeCallback(on_changed)
                        UIManager:close(dialog)
                        UIManager:show(InfoMessage:new{
                            text = url ~= "" and ("已儲存遠端清單網址：\n" .. url) or "已清除遠端清單網址。",
                        })
                    end,
                },
            },
        },
    }
    UIManager:show(dialog)
    dialog:onShowKeyboard()
end

function TCFontMan:updateRemoteCatalog(url, on_changed)
    NetworkMgr:runWhenOnline(function()
        Trapper:wrap(function()
            local tmp_path = self.cache_dir .. "/catalog_fetch.tmp"
            local pid_file = self.cache_dir .. "/catalog_fetch.pid"
            local status_file = self.cache_dir .. "/catalog_fetch.status"
            local dl_msg = "正在下載遠端字型清單...\n（點擊螢幕可取消）"

            if lfs.attributes(self.cache_dir, "mode") ~= "directory" then
                util.makePath(self.cache_dir)
            end
            os.remove(tmp_path)
            os.remove(pid_file)
            os.remove(status_file)

            collectgarbage("collect")

            local toast = Progress.Toast:new{ text = dl_msg }
            UIManager:show(toast)
            local stop_progress = Progress.start(toast, dl_msg, {
                dl_tmp = tmp_path,
                status_file = status_file,
            })

            local completed, ok, data_or_err = Trapper:dismissableRunInSubprocess(function()
                local raw, fetch_err = Downloader.fetchText(url, self.cache_dir, 1024 * 1024, {
                    tmp_path = tmp_path,
                    pid_file = pid_file,
                    status_file = status_file,
                    user_agent = socketutil.USER_AGENT or "KOReader-tcfontman",
                })
                if not raw then
                    return false, fetch_err
                end
                return true, raw
            end, toast)

            stop_progress()
            toast.dismiss_callback = nil
            toast:close()

            if not completed then
                Downloader.killSubprocessChild(pid_file)
                os.remove(tmp_path)
                os.remove(status_file)
                UIManager:show(InfoMessage:new{ text = "已取消更新遠端清單。" })
                return
            end
            if not ok then
                UIManager:show(InfoMessage:new{
                    text = "下載遠端清單失敗：\n" .. tostring(data_or_err),
                })
                return
            end
            local saved_ok, saved_or_err = self.catalog:saveRemoteCatalog(data_or_err)
            if saved_ok then
                invokeCallback(on_changed)
                local count = saved_or_err and saved_or_err.fonts and #saved_or_err.fonts or 0
                local ver = saved_or_err and saved_or_err.catalog_version or "未標記"
                UIManager:show(InfoMessage:new{
                    text = string.format("遠端清單更新完成！\n版本：%s\n共 %d 款字型。", ver, count),
                })
            else
                UIManager:show(InfoMessage:new{
                    text = "遠端清單驗證失敗：\n" .. tostring(saved_or_err),
                })
            end
        end)
    end)
end

function TCFontMan:adoptExistingFont(font, spec, mode, target_dir, on_done_callback)
    local final_path = target_dir:gsub("[/\\]+$", "") .. "/" .. spec.target_filename
    if not util.fileExists(final_path) then
        UIManager:show(InfoMessage:new{
            text = "找不到既有的字型檔案：\n" .. final_path,
        })
        return
    end

    local valid_ok, valid_err = Downloader.isValidFontBinary(final_path)
    if not valid_ok then
        UIManager:show(InfoMessage:new{
            text = "既有檔案無法納入管理：\n" .. tostring(valid_err or "不是有效的 TTF / OTF 字型檔"),
        })
        return
    end

    local size = tonumber(lfs.attributes(final_path, "size"))
    local ok_sha, actual_sha = pcall(Downloader.computeSha256, final_path)
    if not ok_sha or type(actual_sha) ~= "string" then
        actual_sha = nil
    end

    local expected_size = tonumber(spec.installed_size) or tonumber(spec.download_size)
    local sha_matched = type(spec.sha256) == "string" and spec.sha256 ~= ""
        and actual_sha ~= nil and actual_sha:lower() == spec.sha256:lower()
    local size_matched = (not spec.sha256 or spec.sha256 == "")
        and size ~= nil and expected_size ~= nil and size == expected_size
    local recorded_version = (sha_matched or size_matched) and spec.version or "手動既有"

    local state = self.catalog:loadInstalled()
    state.items[spec.id] = {
        id = spec.id,
        name = spec.name,
        version = recorded_version,
        variant = spec.variant,
        format = spec.font_format,
        mode = mode,
        target_dir = target_dir,
        target_filename = spec.target_filename,
        filepath = final_path,
        size = size,
        sha256 = actual_sha,
        source_url = spec.url,
        repo = spec.repo,
        license = spec.license,
        download_method = "adopted",
        installed_at = os.date("%Y-%m-%d %H:%M:%S"),
    }

    local saved_ok, saved_err = self.catalog:saveInstalled(state)
    if not saved_ok then
        logger.warn("tcfontman: failed to save adopted font to installed.json:", saved_err)
    end

    invokeCallback(on_done_callback)

    local variant_suffix = spec.variant and (" · " .. UI.formatVariantShort(spec.variant)) or ""
    local lines = {
        "✓ 已將既有字型納入管理：" .. spec.name .. variant_suffix,
        "檔案：" .. spec.target_filename .. (size and ("（" .. formatBytes(size) .. "）") or ""),
    }
    if sha_matched or size_matched then
        table.insert(lines, "版本確認：與清單版本 " .. tostring(spec.version) .. " 相符。")
    else
        table.insert(lines, "提醒：內容與清單最新版本不同（或無法確認雜湊），詳情頁可隨時下載更新。")
    end
    if not saved_ok then
        table.insert(lines, "")
        table.insert(lines, "提醒：寫入安裝紀錄失敗（" .. tostring(saved_err) .. "）。")
    end
    UIManager:show(InfoMessage:new{ text = table.concat(lines, "\n") })
end

function TCFontMan:startInstallFlow(font, variant_key, on_done_callback, opts)
    opts = opts or {}
    local spec = self.catalog:resolveFontTarget(font, variant_key)
    local mode = self:getInstallMode()
    local target_dir = Platform.getTargetDir(mode, self.platform_info)

    local writable, w_err = Platform.ensureWritableDir(target_dir)
    if not writable then
        local msg = tostring(w_err)
        if mode == Platform.MODE_SHARED and self.platform_info.id == "android" then
            msg = msg .. "\n\n請前往 Android 系統設定開啟 KOReader 的「所有檔案存取權限」，或切換為「僅供 KOReader 使用」。"
        end
        UIManager:show(InfoMessage:new{ text = msg })
        return
    end

    local function afterOverwriteCheck()
        self:executeInstall(font, spec, mode, target_dir, on_done_callback)
    end

    local function afterConflictCheck()
        local final_path = target_dir:gsub("[/\\]+$", "") .. "/" .. spec.target_filename
        if not opts.skip_overwrite_confirm and util.fileExists(final_path) then
            local existing_size = tonumber(lfs.attributes(final_path, "size"))
            local expected_size = tonumber(spec.installed_size) or tonumber(spec.download_size)
            local lines = {
                "裝置裡已經有同名檔案：",
                spec.target_filename,
                "",
                "現有檔案：" .. formatBytes(existing_size),
                "預計安裝：" .. formatBytes(expected_size),
            }
            if existing_size and expected_size and existing_size == expected_size then
                table.insert(lines, "（檔案大小相同，可能已是相同版本）")
            end
            table.insert(lines, "")
            table.insert(lines, "請選擇要怎麼處理：")

            local dialog
            dialog = ButtonDialog:new{
                title = table.concat(lines, "\n"),
                title_align = "left",
                buttons = {
                    {
                        {
                            text = "納入管理（不重下）",
                            callback = function()
                                UIManager:close(dialog)
                                self:adoptExistingFont(font, spec, mode, target_dir, on_done_callback)
                            end,
                        },
                    },
                    {
                        {
                            text = "下載並覆蓋",
                            callback = function()
                                UIManager:close(dialog)
                                afterOverwriteCheck()
                            end,
                        },
                    },
                    {
                        {
                            text = "取消",
                            callback = function()
                                UIManager:close(dialog)
                            end,
                        },
                    },
                },
            }
            UIManager:show(dialog)
        else
            afterOverwriteCheck()
        end
    end

    if mode == Platform.MODE_SHARED and Catalog.hasConflictOnPlatform(spec, self.platform_info.id) then
        UIManager:show(ConfirmBox:new{
            text = spec.conflict_warning or "此字型可能與原生系統內建字型撞名，是否仍要繼續安裝？",
            ok_text = "仍要安裝",
            cancel_text = "取消",
            ok_callback = afterConflictCheck,
        })
    else
        afterConflictCheck()
    end
end

function TCFontMan:executeInstall(font, spec, mode, target_dir, on_done_callback)
    -- Pre-check available disk space before starting the download (graceful if df unavailable).
    local dl_size = tonumber(spec.download_size)
    if dl_size and dl_size > 0 then
        local margin = 2 * 1024 * 1024 -- unscaled_size_check: ignore
        local inst_size = tonumber(spec.installed_size) or dl_size
        local need_cache = (spec.format == "zip") and (dl_size + inst_size + margin) or (dl_size + margin)
        local need_target = inst_size + margin

        local cache_free = Downloader.getFreeSpaceBytes(self.cache_dir)
        if cache_free and cache_free < need_cache then
            UIManager:show(InfoMessage:new{
                text = string.format(
                    "暫存空間不足，已取消下載。\n需要：約 %s\n剩餘：%s",
                    formatBytes(need_cache), formatBytes(cache_free)
                ),
            })
            return
        end

        local target_free = Downloader.getFreeSpaceBytes(target_dir)
        if target_free and target_free < need_target then
            UIManager:show(InfoMessage:new{
                text = string.format(
                    "裝置字型資料夾空間不足，已取消下載。\n需要：約 %s\n剩餘：%s",
                    formatBytes(need_target), formatBytes(target_free)
                ),
            })
            return
        end
    end

    NetworkMgr:runWhenOnline(function()
        Trapper:wrap(function()
            local fmt = (spec.format or "ttf"):lower()
            local dl_ext = fmt == "zip" and ".zip.tmp" or ("." .. fmt .. ".tmp")
            local dl_tmp = self.cache_dir .. "/" .. spec.id .. dl_ext
            local pid_file = self.cache_dir .. "/" .. spec.id .. ".pid"
            local status_file = self.cache_dir .. "/" .. spec.id .. ".status"

            local job = {
                id = spec.id,
                url = spec.url,
                format = spec.format,
                download_size = spec.download_size,
                sha256 = spec.sha256,
                extract_file = spec.extract_file,
                license_extract_files = spec.license_extract_files,
                target_filename = spec.target_filename,
                target_dir = target_dir,
                cache_dir = self.cache_dir,
                license_dir = self.state_dir .. "/licenses/" .. spec.id,
                user_agent = socketutil.USER_AGENT or "KOReader-tcfontman",
                mirror_prefix = Mirror.getPrefix(),
                mirror_always = Mirror.isAlwaysEnabled(),
                pid_file = pid_file,
                status_file = status_file,
            }

            local variant_suffix = spec.variant and (" · " .. UI.formatVariantShort(spec.variant)) or ""
            local display_name = spec.name .. variant_suffix
            local dl_msg = "正在下載並安裝：" .. display_name .. "\n（點擊螢幕可取消）"

            -- Trim LuaJIT heap before fork() to lower Copy-On-Write memory spike on Kindle/Kobo.
            collectgarbage("collect")

            local toast = Progress.Toast:new{ text = dl_msg }
            UIManager:show(toast)
            local stop_progress = Progress.start(toast, dl_msg, {
                dl_tmp = dl_tmp,
                status_file = status_file,
                total_bytes = spec.download_size,
            })

            local completed, res = Trapper:dismissableRunInSubprocess(function()
                return Downloader.runInstallJob(job)
            end, toast)

            stop_progress()
            toast.dismiss_callback = nil
            toast:close()

            if not completed then
                Downloader.killSubprocessChild(pid_file)
                Downloader.cleanupJobTemp(self.cache_dir, spec.id)
                UIManager:show(InfoMessage:new{
                    text = "已取消下載：" .. display_name .. "\n暫存檔案已清理完成。",
                })
                return
            end

            if not res or not res.ok then
                Downloader.cleanupJobTemp(self.cache_dir, spec.id)
                UIManager:show(InfoMessage:new{
                    text = "安裝失敗：\n" .. tostring(res and res.err or "未知錯誤")
                        .. "\n\n如果下載一直失敗，可到右上角「設定」→「下載加速鏡像」調整。",
                })
                return
            end

            local state = self.catalog:loadInstalled()
            local prev_record = state.items[spec.id]
            local prev_diff_path = nil
            if prev_record and prev_record.filepath and prev_record.filepath ~= res.filepath
                and util.fileExists(prev_record.filepath) then
                prev_diff_path = prev_record.filepath
            end

            state.items[spec.id] = {
                id = spec.id,
                name = spec.name,
                version = spec.version,
                variant = spec.variant,
                format = spec.font_format,
                mode = mode,
                target_dir = target_dir,
                target_filename = res.target_filename,
                filepath = res.filepath,
                size = res.size,
                sha256 = res.sha256,
                source_url = spec.url,
                repo = spec.repo,
                license = spec.license,
                license_files = res.license_files,
                download_method = res.method,
                installed_at = os.date("%Y-%m-%d %H:%M:%S"),
            }

            local saved_ok, saved_err = self.catalog:saveInstalled(state)
            if not saved_ok then
                logger.warn("tcfontman: failed to save installed.json:", saved_err)
            end

            invokeCallback(on_done_callback)

            local msg_lines = {
                "✓ 安裝完成：" .. display_name,
                "大小：" .. formatBytes(res.size),
                "",
                "接下來只要 2 步就能使用：",
                "1. 點下方「立即重啟 KOReader」",
                "2. 打開任一本書，點畫面下方「A」→「字型」切換！",
            }
            if self.platform_info.id == "kobo" and mode == Platform.MODE_SHARED then
                table.insert(msg_lines, "")
                table.insert(msg_lines, "小提醒：Kobo 原生書櫃需完整重開機才會出現新字型。")
            elseif self.platform_info.id == "kindle" and mode == Platform.MODE_SHARED then
                table.insert(msg_lines, "")
                table.insert(msg_lines, "小提醒：Kindle 原生書櫃主要支援 AZW3 / KFX 格式書籍。")
            end
            if prev_diff_path then
                table.insert(msg_lines, "")
                table.insert(msg_lines, "舊版本檔案仍保留於：\n" .. prev_diff_path)
            end
            if not saved_ok then
                table.insert(msg_lines, "")
                table.insert(msg_lines, "提醒：寫入安裝紀錄失敗（" .. tostring(saved_err) .. "）。")
            end

            local final_msg = table.concat(msg_lines, "\n")
            if Device:canRestart() then
                UIManager:show(ConfirmBox:new{
                    text = final_msg,
                    ok_text = "立即重啟 KOReader",
                    cancel_text = "稍後再說",
                    ok_callback = function()
                        UIManager:restartKOReader()
                    end,
                })
            else
                UIManager:show(InfoMessage:new{ text = final_msg })
            end
        end)
    end)
end

function TCFontMan:confirmRemoveFont(font, record, on_done_callback)
    local file_exists = record.filepath and util.fileExists(record.filepath)
    local prompt
    if file_exists then
        prompt = string.format("確定要移除「%s」嗎？\n\n移除後需要重啟 KOReader 才會更新字型選單。", font.name)
    else
        prompt = string.format("裝置裡已找不到「%s」的檔案。\n\n是否清除本地安裝紀錄？", font.name)
    end

    UIManager:show(ConfirmBox:new{
        text = prompt,
        ok_text = "確定移除",
        cancel_text = "取消",
        ok_callback = function()
            if file_exists then
                local ok, err = os.remove(record.filepath)
                if not ok then
                    UIManager:show(InfoMessage:new{
                        text = "刪除檔案失敗：" .. tostring(err),
                    })
                    return
                end
            end
            if type(record.license_files) == "table" then
                for _, lp in ipairs(record.license_files) do
                    if type(lp) == "string" and util.fileExists(lp) then
                        os.remove(lp)
                    end
                end
            end
            local state = self.catalog:loadInstalled()
            state.items[font.id] = nil
            self.catalog:saveInstalled(state)
            invokeCallback(on_done_callback)
            local msg = "已移除「" .. font.name .. "」。\n重啟 KOReader 後字型選單將更新。"
            if self.platform_info.id == "kobo" and record.mode == Platform.MODE_SHARED then
                msg = msg .. "\n（Kobo 原生書櫃需完整重開機才會更新索引。）"
            end
            UIManager:show(InfoMessage:new{ text = msg })
        end,
    })
end

function TCFontMan:showDirectoryStatus()
    local mode = self:getInstallMode()
    local target_dir = Platform.getTargetDir(mode, self.platform_info)
    local is_scanned, roots = Platform.isDirScannedByKOReader(target_dir)
    local installed_state = self.catalog:loadInstalled()

    local lines = {
        "【偵測平台】",
        self.platform_info.label .. "（" .. self.platform_info.id .. "）",
        "",
        "【目前安裝模式】",
        Platform.formatModeLabel(mode, self.platform_info),
        "實際目標路徑：" .. target_dir,
        "目錄狀態：" .. (lfs.attributes(target_dir, "mode") == "directory" and "已存在" or "尚未建立（首次安裝時自動建立）"),
        "KOReader 字型掃描：" .. (is_scanned and "✓ 已納入搜尋路徑" or "⚠ 未在目前掃描路徑中，請確認系統設定"),
        "",
        "【平台說明】",
        self.platform_info.shared_note,
        "",
        "【KOReader 目前掃描的字型根目錄】",
    }

    for _, root in ipairs(roots) do
        table.insert(lines, "• " .. root)
    end

    table.insert(lines, "")
    table.insert(lines, "【下載工具與鏡像狀態】")
    table.insert(lines, "• curl：" .. (Downloader.hasCurl() and "可用" or "不可用"))
    table.insert(lines, "• GNU wget：" .. (Downloader.hasGnuWget() and "可用" or "不可用（跳過 BusyBox wget）"))
    table.insert(lines, "• LuaSec/LuaSocket：內建備援可用")
    table.insert(lines, "• libarchive（ffi/archiver）：" .. (pcall(require, "ffi/archiver") and "可用" or "不可用"))
    table.insert(lines, "• unzip：" .. (Downloader.hasUnzip() and "可用" or "不可用"))
    table.insert(lines, "• GitHub 鏡像：" .. self:getMirrorSummaryLabel())

    local target_free = Downloader.getFreeSpaceBytes(target_dir)
    local cache_free = Downloader.getFreeSpaceBytes(self.cache_dir)
    local mem_info = Downloader.getMemoryInfo()
    if target_free or cache_free or mem_info then
        table.insert(lines, "")
        table.insert(lines, "【系統資源狀態】")
        if target_free then
            table.insert(lines, "• 目標目錄剩餘空間：" .. formatBytes(target_free))
        end
        if cache_free then
            table.insert(lines, "• 暫存目錄剩餘空間：" .. formatBytes(cache_free))
        end
        if mem_info and mem_info.total_kb > 0 then
            table.insert(lines, string.format(
                "• 可用記憶體：%s / %s",
                formatBytes(mem_info.available_kb * 1024),
                formatBytes(mem_info.total_kb * 1024)
            ))
        end
    end

    table.insert(lines, "")
    table.insert(lines, "【暫存與紀錄目錄】")
    table.insert(lines, "• 下載暫存：" .. self.cache_dir)
    table.insert(lines, "• 安裝紀錄：" .. self.catalog.installed_path)

    local count = 0
    for _ in pairs(installed_state.items or {}) do
        count = count + 1
    end
    table.insert(lines, "• 已記錄字型數：" .. tostring(count))

    local viewer = TextViewer:new{
        title = "進階：裝置狀態與診斷",
        text = table.concat(lines, "\n"),
        text_font_size = 20,
    }
    UIManager:show(viewer)
end

function TCFontMan:showLicensesAndSources()
    local catalog_data, source_type, err = self.catalog:loadCatalog()
    if not catalog_data then
        UIManager:show(InfoMessage:new{
            text = "無法讀取字型清單：\n" .. tostring(err),
        })
        return
    end

    local lines = {
        "【繁中字型管理｜授權與來源總覽】",
        "清單來源：" .. (source_type == "remote" and "遠端快取" or "內建 fonts.json"),
        "清單版本：" .. tostring(catalog_data.catalog_version or "未標記")
            .. "（更新日期：" .. tostring(catalog_data.updated_at or "未知") .. "）",
        "",
        "本外掛本體不包含任何字型檔，所有字型均從官方 GitHub 下載。",
        "多數字型採用 SIL OFL 1.1 授權，霞鶩新緻宋＋採用 IPA Font License 1.0，各字型授權如下。",
        "本外掛不修改任何字型二進位內容。",
        "",
    }

    for i, font in ipairs(catalog_data.fonts) do
        table.insert(lines, string.format("%d. %s（%s）", i, font.name, font.version))
        table.insert(lines, "   授權：" .. (font.license or "SIL OFL 1.1"))
        table.insert(lines, "   來源：" .. (font.homepage or font.repo or ""))
        if font.variants then
            for _, vkey in ipairs(self.catalog:getVariantKeys(font)) do
                local spec = self.catalog:resolveFontTarget(font, vkey)
                table.insert(lines, "   [" .. vkey .. "] " .. tostring(spec.target_filename))
                table.insert(lines, "        " .. tostring(spec.url))
            end
        else
            table.insert(lines, "   檔名：" .. tostring(font.target_filename))
            table.insert(lines, "   連結：" .. tostring(font.url))
        end
        table.insert(lines, "")
    end

    local viewer = TextViewer:new{
        title = "授權與官方來源總覽",
        text = table.concat(lines, "\n"),
        text_font_size = 20,
    }
    UIManager:show(viewer)
end

return TCFontMan
