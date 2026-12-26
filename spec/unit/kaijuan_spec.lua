describe("KaiJuan built-in plugin #kaijuan", function()
    local Dispatcher, PluginLoader, KaiJuan, plugin_dir

    setup(function()
        require("commonrequire")
        Dispatcher = require("dispatcher")
        PluginLoader = require("pluginloader")
        plugin_dir = "plugins/kaijuan.koplugin"
        KaiJuan = dofile(plugin_dir .. "/main.lua")
    end)

    it("is registered as a built-in plugin and exposes metadata", function()
        local found = false
        for _, entry in ipairs(PluginLoader:loadPlugins()) do
            if entry.name == "kaijuan" then
                found = true
                assert.equals("kaijuan", entry.name)
                break
            end
        end
        assert.is_true(found, "kaijuan must be discovered by PluginLoader")

        local meta = dofile(plugin_dir .. "/_meta.lua")
        assert.equals("中文書城", meta.fullname)
        assert.truthy(type(meta.version) == "string" and meta.version ~= "")
    end)

    it("registers Search menu entry at top and Dispatcher actions", function()
        local fm_order = require("ui/elements/filemanager_menu_order")
        local rd_order = require("ui/elements/reader_menu_order")
        local orig_fm_search = {}
        local orig_rd_search = {}
        for i, v in ipairs(fm_order.search) do
            orig_fm_search[i] = v
        end
        for i, v in ipairs(rd_order.search) do
            orig_rd_search[i] = v
        end

        local registered_actions = {}
        local reg_stub = stub(Dispatcher, "registerAction", function(_, name, def)
            registered_actions[name] = def
        end)

        finally(function()
            reg_stub:revert()
            for i = #fm_order.search, 1, -1 do
                fm_order.search[i] = nil
            end
            for i, v in ipairs(orig_fm_search) do
                fm_order.search[i] = v
            end
            for i = #rd_order.search, 1, -1 do
                rd_order.search[i] = nil
            end
            for i, v in ipairs(orig_rd_search) do
                rd_order.search[i] = v
            end
        end)

        local menu_items = {}
        local plugin = KaiJuan:new{
            ui = {
                menu = {
                    registerToMainMenu = function() end,
                },
            },
        }
        plugin:init()
        plugin:addToMainMenu(menu_items)
        plugin:onDispatcherRegisterActions()

        assert.truthy(menu_items.kaijuan)
        assert.equals("中文書城", menu_items.kaijuan.text)
        assert.equals("search", menu_items.kaijuan.sorting_hint)
        assert.equals("function", type(menu_items.kaijuan.callback))
        assert.equals("kaijuan", fm_order.search[1])
        assert.equals("kaijuan", rd_order.search[1])

        assert.truthy(registered_actions.kaijuan_open_action)
        assert.equals("KaiJuanOpen", registered_actions.kaijuan_open_action.event)
        assert.truthy(registered_actions.kaijuan_search_action)
        assert.equals("KaiJuanSearch", registered_actions.kaijuan_search_action.event)
    end)

    it("loads isolated kaijuan.* modules for sources and bidirectional zh query expansion", function()
        local Sources = require("kaijuan.api.sources")
        local ids = Sources.allIds()
        local id_set = {}
        for _, id in ipairs(ids) do
            id_set[id] = true
        end
        assert.is_true(id_set.epubtw)
        assert.is_true(id_set.wikisource)
        assert.is_true(id_set.gutenberg)
        assert.is_true(id_set.archive)

        local ZhUtil = require("kaijuan.util.zhutil")
        local expanded = ZhUtil.expandQuery("紅樓夢")
        local expanded_set = {}
        for _, q in ipairs(expanded) do
            expanded_set[q] = true
        end
        assert.is_true(expanded_set["紅樓夢"])
        assert.is_true(expanded_set["红楼梦"])
    end)
end)
