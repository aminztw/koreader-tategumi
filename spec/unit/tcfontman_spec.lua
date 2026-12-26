describe("TCFontMan built-in plugin #tcfontman", function()
    local PluginLoader, TCFontMan, Catalog, plugin_dir

    setup(function()
        require("commonrequire")
        PluginLoader = require("pluginloader")
        plugin_dir = "plugins/tcfontman.koplugin"
        TCFontMan = dofile(plugin_dir .. "/main.lua")
        Catalog = dofile(plugin_dir .. "/catalog.lua")
    end)

    it("is registered as a built-in plugin and exposes metadata", function()
        local found = false
        for _, entry in ipairs(PluginLoader:loadPlugins()) do
            if entry.name == "tcfontman" then
                found = true
                assert.equals("tcfontman", entry.name)
                break
            end
        end
        assert.is_true(found, "tcfontman must be discovered by PluginLoader")

        local meta = dofile(plugin_dir .. "/_meta.lua")
        assert.equals("tcfontman", meta.name)
        assert.equals("繁中字型管理", meta.fullname)
    end)

    it("registers Tools top-level menu entry in menu order while keeping standalone fallback", function()
        local menu_items = {}
        local plugin = TCFontMan:new{
            ui = {
                menu = {
                    registerToMainMenu = function() end,
                },
            },
        }
        plugin:init()
        plugin:addToMainMenu(menu_items)

        assert.truthy(menu_items.tcfontman)
        assert.equals("繁中字型管理", menu_items.tcfontman.text)
        assert.equals("more_tools", menu_items.tcfontman.sorting_hint)
        assert.equals("tcfontman", require("ui/elements/filemanager_menu_order").tools[1])
        assert.equals("tcfontman", require("ui/elements/reader_menu_order").tools[1])
        assert.equals("function", type(menu_items.tcfontman.callback))
    end)

    it("loads bundled fonts.json catalog", function()
        local lfs = require("libs/libkoreader-lfs")
        local tmp_dir = os.tmpname()
        os.remove(tmp_dir)
        assert(lfs.mkdir(tmp_dir))
        finally(function()
            lfs.rmdir(tmp_dir)
        end)

        local catalog = Catalog.new(plugin_dir, tmp_dir)
        local data, source, err = catalog:loadCatalog()
        assert.is_nil(err)
        assert.equals("bundled", source)
        assert.truthy(data and type(data.fonts) == "table" and #data.fonts > 0)
    end)
end)
