-- 自訂 OPDS 私人書庫管理對話框（新增探測、安全管理與移除確認）
local Settings = require("kaijuan.settings.settings")
local Libraries = require("kaijuan.api.libraries")
local OpdsSource = require("kaijuan.api.opds")
local Sources = require("kaijuan.api.sources")
local UIKit = require("kaijuan.ui.uikit")

local LibraryDialog = {}

function LibraryDialog.showAdd(on_done)
    local deps = UIKit.loadDeps()
    local dialog
    dialog = deps.MultiInputDialog:new {
        title = "新增私人書庫（OPDS）",
        fields = {
            {
                hint = "書庫網址（例如 http://192.168.1.10:8080/opds）",
                input_type = "string",
            },
            {
                hint = "書庫名稱（可留空，會自動抓取）",
                input_type = "string",
            },
            {
                hint = "帳號（書庫需要登入再填）",
                input_type = "string",
            },
            {
                hint = "密碼（書庫需要登入再填）",
                input_type = "string",
                text_type = "password",
            },
        },
        buttons = {
            {
                {
                    text = "取消",
                    callback = function()
                        deps.UIManager:close(dialog)
                    end,
                },
                {
                    text = "連線並加入",
                    is_enter_default = true,
                    callback = function()
                        local fields = dialog:getFields()
                        local url = fields[1] or ""
                        local custom_name = fields[2] or ""
                        local username = fields[3] or ""
                        local password = fields[4] or ""
                        local login = username ~= "" and { username = username, password = password } or nil

                        UIKit.runAsyncTask(deps, {
                            message = "正在連線探測書庫…\n請稍候",
                            work = function()
                                return OpdsSource.discover(url, login)
                            end,
                            on_done = function(completed, found, err)
                                if not completed then
                                    deps.UIManager:show(deps.InfoMessage:new {
                                        text = "已取消連線探測。",
                                        timeout = 2,
                                    })
                                    return
                                end
                                if not found then
                                    deps.UIManager:show(deps.InfoMessage:new {
                                        text = "無法加入書庫：\n" .. UIKit.friendlyError(err),
                                    })
                                    return
                                end
                                local added, add_err = Libraries.add(found, login, custom_name)
                                if not added then
                                    deps.UIManager:show(deps.InfoMessage:new {
                                        text = "儲存失敗：\n" .. tostring(add_err),
                                    })
                                    return
                                end
                                deps.UIManager:close(dialog)
                                deps.UIManager:show(deps.InfoMessage:new {
                                    text = string.format(
                                        "已成功加入《%s》！\n現在可以直接逛書庫，搜尋時也會一起找。",
                                        added.name
                                    ),
                                    timeout = 4,
                                })
                                if type(on_done) == "function" then
                                    on_done(added)
                                end
                            end,
                        })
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

-- 單一書庫安全管理視窗（取代舊版誤按取消即刪除的 ConfirmBox）
function LibraryDialog.showManageLibrary(lib, on_browse, on_changed)
    local deps = UIKit.loadDeps()
    local dialog
    dialog = deps.ButtonDialog:new {
        title = string.format("書庫：%s\n%s", lib.name, UIKit.shortenPath(lib.url, 42)),
        title_align = "left",
        buttons = {
            {
                {
                    text = "前往逛書庫",
                    callback = function()
                        deps.UIManager:close(dialog)
                        local src = Sources.get(Libraries.sourceId(lib))
                        if src and type(on_browse) == "function" then
                            on_browse(src, lib.url)
                        end
                    end,
                },
            },
            {
                {
                    text = "移除此書庫",
                    callback = function()
                        deps.UIManager:close(dialog)
                        deps.UIManager:show(deps.ConfirmBox:new {
                            text = string.format(
                                "確定要移除私人書庫《%s》嗎？\n（只會從我的書庫清單移除，不會刪除書庫裡的任何檔案）",
                                lib.name
                            ),
                            ok_text = "確認移除",
                            cancel_text = "取消",
                            ok_callback = function()
                                Libraries.remove(lib.id)
                                if type(on_changed) == "function" then
                                    on_changed()
                                end
                            end,
                        })
                    end,
                },
            },
            {
                {
                    text = "關閉",
                    callback = function()
                        deps.UIManager:close(dialog)
                    end,
                },
            },
        },
    }
    deps.UIManager:show(dialog)
    return dialog
end

-- 向後相容的彈窗清單入口
function LibraryDialog.show(on_browse)
    local deps = UIKit.loadDeps()
    local dialog
    local function openList()
        local buttons = {
            {
                {
                    text = "＋ 新增私人書庫（OPDS）",
                    callback = function()
                        deps.UIManager:close(dialog)
                        LibraryDialog.showAdd(function()
                            openList()
                        end)
                    end,
                },
            },
        }
        for __, lib in ipairs(Settings:getLibraries()) do
            local entry = lib
            table.insert(buttons, {
                {
                    text = string.format("%s（%s）", entry.name, UIKit.shortenPath(entry.url, 28)),
                    callback = function()
                        deps.UIManager:close(dialog)
                        LibraryDialog.showManageLibrary(entry, on_browse, function()
                            openList()
                        end)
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
            title = "管理私人書庫（OPDS）",
            title_align = "center",
            buttons = buttons,
        }
        deps.UIManager:show(dialog)
    end
    openList()
    return dialog
end

return LibraryDialog
