-- 開卷選單入口：直開全螢幕主畫面，並保留舊有函式以相容呼叫
local HomeView = require("kaijuan.ui.homeview")
local SearchDialog = require("kaijuan.ui.searchdialog")
local SettingsDialog = require("kaijuan.ui.settingsdialog")

local MainMenu = {}

function MainMenu.openHome(on_open_book, opts)
    return HomeView.show(on_open_book, opts)
end

function MainMenu.showBrowseShelf(on_open_book)
    return HomeView.show(on_open_book, { initial_tab = "browse" })
end

function MainMenu.subMenuItems(on_open_book)
    return {
        {
            text = "開啟中文書城",
            callback = function()
                MainMenu.openHome(on_open_book)
            end,
        },
        {
            text = "搜尋中文書",
            callback = function()
                SearchDialog.show(on_open_book)
            end,
        },
        {
            text = "瀏覽中文書架",
            callback = function()
                MainMenu.showBrowseShelf(on_open_book)
            end,
        },
        {
            text = "管理 OPDS 書庫",
            callback = function()
                HomeView.show(on_open_book, { initial_tab = "libraries" })
            end,
        },
        {
            text = "設定",
            callback = function()
                SettingsDialog.show()
            end,
        },
    }
end

return MainMenu
