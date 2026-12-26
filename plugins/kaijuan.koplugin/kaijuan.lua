-- 開卷（KaiJuan）KOReader 外掛主控模組
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local Dispatcher = require("dispatcher")
local ReaderUI = require("apps/reader/readerui")
local Libraries = require("kaijuan.api.libraries")
local MainMenu = require("kaijuan.ui.mainmenu")
local SearchDialog = require("kaijuan.ui.searchdialog")
local _ = require("gettext")

local KaiJuan = WidgetContainer:new {
    name = "kaijuan",
    is_doc_only = false,
}

function KaiJuan:init()
    Libraries.register()
    self.ui.menu:registerToMainMenu(self)
end

function KaiJuan:openBook(path)
    ReaderUI:showReader(path)
end

function KaiJuan:onDispatcherRegisterActions()
    Dispatcher:registerAction("kaijuan_open_action", {
        category = "none",
        event = "KaiJuanOpen",
        title = _("中文書城：開啟書城"),
        general = true,
    })
    Dispatcher:registerAction("kaijuan_search_action", {
        category = "none",
        event = "KaiJuanSearch",
        title = _("中文書城：搜尋合法中文書"),
        general = true,
    })
end

function KaiJuan:onKaiJuanOpen()
    MainMenu.openHome(function(path)
        self:openBook(path)
    end)
    return true
end

function KaiJuan:onKaiJuanSearch()
    SearchDialog.show(function(path)
        self:openBook(path)
    end)
    return true
end

local function placeAtTopOfSearchMenu()
    local order_modules = {
        "ui/elements/filemanager_menu_order",
        "ui/elements/reader_menu_order",
    }
    for __, mod_name in ipairs(order_modules) do
        local ok, order = pcall(require, mod_name)
        if ok and type(order) == "table" and type(order.search) == "table" then
            local list = order.search
            local existing_idx = nil
            for i, id in ipairs(list) do
                if id == "kaijuan" then
                    existing_idx = i
                    break
                end
            end
            if existing_idx ~= 1 then
                if existing_idx then
                    table.remove(list, existing_idx)
                end
                table.insert(list, 1, "kaijuan")
            end
        end
    end
end

function KaiJuan:addToMainMenu(menu_items)
    placeAtTopOfSearchMenu()
    menu_items.kaijuan = {
        text = _("中文書城"),
        sorting_hint = "search",
        callback = function()
            MainMenu.openHome(function(path)
                self:openBook(path)
            end)
        end,
    }
end

return KaiJuan
