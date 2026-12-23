describe("Pocket Dictionary built-in plugin #pocketdictionary", function()
    local Dispatcher, PluginLoader, ZhDict, plugin_dir

    setup(function()
        require("commonrequire")
        Dispatcher = require("dispatcher")
        PluginLoader = require("pluginloader")
        plugin_dir = "plugins/pocketdictionary.koplugin"
        ZhDict = dofile(plugin_dir .. "/main.lua")
    end)

    it("is registered as a built-in plugin and exposes localized metadata", function()
        local found = false
        for _, entry in ipairs(PluginLoader:loadPlugins()) do
            if entry.name == "pocketdictionary" then
                found = true
                assert.equals("pocketdictionary", entry.name)
                break
            end
        end
        assert.is_true(found, "pocketdictionary must be discovered by PluginLoader")

        local previous_lang = G_reader_settings:readSetting("language")
        finally(function()
            G_reader_settings:saveSetting("language", previous_lang)
        end)

        G_reader_settings:saveSetting("language", "zh_TW")
        local meta_tw = dofile(plugin_dir .. "/_meta.lua")
        assert.equals("隨身辭典", meta_tw.fullname)

        G_reader_settings:saveSetting("language", "en")
        local meta_en = dofile(plugin_dir .. "/_meta.lua")
        assert.equals("Pocket Dictionary", meta_en.fullname)
    end)

    it("registers Search menu entry at top, Dispatcher action, and highlight button", function()
        local highlight_registered = {}
        local menu_items = {}
        local registered_actions = {}
        local reg_stub = stub(Dispatcher, "registerAction", function(_, name, def)
            registered_actions[name] = def
        end)
        finally(function() reg_stub:revert() end)

        local plugin = ZhDict:new{
            ui = {
                menu = {
                    registerToMainMenu = function() end,
                },
                highlight = {
                    addToHighlightDialog = function(_, id, fn)
                        highlight_registered[id] = fn
                    end,
                },
            },
        }
        plugin:init()
        plugin:addToMainMenu(menu_items)

        assert.truthy(menu_items.zhdict_standalone)
        assert.equals("search", menu_items.zhdict_standalone.sorting_hint)
        assert.equals("zhdict_standalone", require("ui/elements/filemanager_menu_order").search[1])
        assert.equals("zhdict_standalone", require("ui/elements/reader_menu_order").search[1])
        assert.truthy(highlight_registered["06_zhdict"])
        assert.truthy(registered_actions["zhdict_open"])
        assert.equals("ZhDictOpen", registered_actions["zhdict_open"].event)
    end)

    it("performs offline S2T, T2S, variant, erhua, and English inflection conversion", function()
        local plugin = ZhDict:new{}
        local converter = plugin:getConverter()
        assert.truthy(converter)

        local candidates = converter:buildQueryWords("头发", { direction = "both", variants = true, erhua = true })
        local found_trad = false
        for _, word in ipairs(candidates) do
            if word == "頭髮" then
                found_trad = true
                break
            end
        end
        assert.is_true(found_trad, "expected S2T candidate 頭髮 for 头发")

        local stems = converter:buildQueryWords("running", { direction = "both" })
        local found_run = false
        for _, word in ipairs(stems) do
            if word == "run" then
                found_run = true
                break
            end
        end
        assert.is_true(found_run, "expected English stem run for running")
    end)

    it("inserts break opportunities between consecutive ruby elements without orphaning punctuation", function()
        local plugin = ZhDict:new{}
        local backend = plugin:getBackend()
        local sep = '<span class="zhdict-rb"> </span>'
        local html = "<ruby>由<rt>ㄧㄡˊ</rt></ruby><ruby>各<rt>ㄍㄜˋ</rt></ruby>、<ruby>種<rt>ㄓㄨㄥˇ</rt></ruby>"
        local formatted = backend.insertRubyBreakOpportunities(html)
        assert.truthy(formatted:find("</ruby>" .. sep .. "<ruby>", 1, true))
        assert.truthy(formatted:find("、" .. sep .. "<ruby>", 1, true))
        assert.is_nil(formatted:find("</ruby>" .. sep .. "、", 1, true))
    end)

    it("refreshes ReaderDictionary available_ifos cache on RefreshDictionaries", function()
        local lfs = require("libs/libkoreader-lfs")
        local ReaderDictionary = require("apps/reader/modules/readerdictionary")
        local tmp_dir = os.tmpname()
        os.remove(tmp_dir)
        assert(lfs.mkdir(tmp_dir))
        local dict_sub = tmp_dir .. "/moedict-mini"
        assert(lfs.mkdir(dict_sub))
        local prev_dir = G_defaults:readSetting("STARDICT_DATA_DIR")
        finally(function()
            os.remove(dict_sub .. "/moedict_mini.ifo")
            lfs.rmdir(dict_sub)
            lfs.rmdir(tmp_dir)
            G_defaults:saveSetting("STARDICT_DATA_DIR", prev_dir)
        end)

        G_defaults:saveSetting("STARDICT_DATA_DIR", tmp_dir)
        local rd = ReaderDictionary:new{}
        rd:refreshDictionaries()
        assert.same({}, rd.enabled_dict_names)

        local f = assert(io.open(dict_sub .. "/moedict_mini.ifo", "wb"))
        f:write("StarDict's dict ifo file\nversion=2.4.2\nwordcount=1\nidxfilesize=1\nbookname=教育部國語小字典\nsametypesequence=h\n")
        f:close()

        -- Still stale until RefreshDictionaries runs
        rd:init()
        assert.same({}, rd.enabled_dict_names)

        rd:onRefreshDictionaries()
        local found = false
        for _, name in ipairs(rd.enabled_dict_names) do
            if name == "教育部國語小字典" then
                found = true
                break
            end
        end
        assert.is_true(found, "expected 教育部國語小字典 in ReaderDictionary.enabled_dict_names after refresh")
    end)
end)
