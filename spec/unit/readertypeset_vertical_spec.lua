describe("ReaderTypeset vertical reading", function()
    local ReaderTypeset

    setup(function()
        require("commonrequire")
        ReaderTypeset = require("apps/reader/modules/readertypeset")
    end)

    local function new_typeset(tweak_css)
        return setmetatable({
            ui = {
                styletweak = {
                    getCssText = function() return tweak_css end,
                },
            },
            genStyleSheetMenu = function() return {} end,
        }, { __index = ReaderTypeset })
    end

    it("appends vertical layout CSS without discarding style tweaks", function()
        local typeset = new_typeset("p { text-align: justify; }")
        typeset.vertical_reading = true

        local css = typeset:getAppendedStyleSheet()

        assert.is_truthy(css:find("p { text%-align: justify; }"))
        assert.is_truthy(css:find("writing%-mode: vertical%-rl !important;"))
        assert.is_truthy(css:find("text%-orientation: mixed !important;"))
    end)

    it("leaves style tweaks unchanged when vertical reading is disabled", function()
        local typeset = new_typeset("body { font-family: serif; }")
        typeset.vertical_reading = false

        assert.are.equal("body { font-family: serif; }", typeset:getAppendedStyleSheet())
    end)

    it("adds auto-tcy hint only when vertical reading and its option are enabled", function()
        local typeset = new_typeset("")
        typeset.vertical_reading = true
        typeset.vertical_auto_tcy = true
        assert.is_truthy(typeset:getAppendedStyleSheet():find("%-cr%-hint: auto%-tcy;"))

        typeset.vertical_auto_tcy = false
        assert.is_nil(typeset:getAppendedStyleSheet():find("%-cr%-hint: auto%-tcy;"))

        typeset.vertical_auto_tcy = true
        typeset.vertical_reading = false
        assert.are.equal("", typeset:getAppendedStyleSheet())
    end)

    it("adds a dependent auto-tcy menu toggle and persists opt-out", function()
        local typeset = new_typeset("")
        typeset.vertical_reading = true
        typeset.vertical_auto_tcy = true
        local saved_setting
        local applied = 0
        typeset.ui.doc_settings = {
            saveSetting = function(_, key, value) saved_setting = { key, value } end,
        }
        typeset.ui.document = { setStyleSheet = function() applied = applied + 1 end }
        typeset.onApplyStyleSheet = function(self)
            self.ui.document:setStyleSheet()
        end
        local menu_items = { document_settings = { sub_item_table = {} } }
        typeset:addToMainMenu(menu_items)

        local item = menu_items.document_settings.sub_item_table[2]
        assert.are.equal("Combine short letters and numbers", item.text)
        assert.is_true(item.enabled_func())
        assert.is_true(item.checked_func())
        item.callback()
        assert.are.same({ "vertical_auto_tcy", false }, saved_setting)
        assert.is_false(typeset.vertical_auto_tcy)
        assert.is_false(item.checked_func())
        assert.are.equal(1, applied)

        item.callback()
        assert.are.same({ "vertical_auto_tcy", nil }, saved_setting)
        assert.is_true(typeset.vertical_auto_tcy)
        assert.is_true(item.checked_func())
        assert.are.equal(2, applied)

        typeset.vertical_reading = false
        assert.is_false(item.enabled_func())
        assert.is_false(item.checked_func())
    end)

    it("adds the toggle under Document settings", function()
        local typeset = new_typeset("")
        local menu_items = {
            document_settings = { sub_item_table = {} },
        }

        typeset:addToMainMenu(menu_items)

        assert.are.equal(3, #menu_items.document_settings.sub_item_table)
        assert.are.equal("Vertical reading", menu_items.document_settings.sub_item_table[1].text)
        assert.is_truthy(menu_items.document_settings.sub_item_table[1].help_text:find("horizontal reading", 1, true))
        assert.are.equal("Center vertical punctuation", menu_items.document_settings.sub_item_table[3].text)
    end)

    it("adds centered-vert-punct hint and persists per-book toggle", function()
        local typeset = new_typeset("")
        typeset.vertical_reading = false
        typeset.vertical_centered_punct = true
        assert.is_truthy(typeset:getAppendedStyleSheet():find("%-cr%-hint: centered%-vert%-punct;"))

        typeset.vertical_centered_punct = false
        assert.is_nil(typeset:getAppendedStyleSheet():find("%-cr%-hint: centered%-vert%-punct;"))

        local saved_setting
        local applied = 0
        local native_vertical = true
        typeset.ui.doc_settings = {
            saveSetting = function(_, key, value) saved_setting = { key, value } end,
        }
        typeset.ui.document = {
            setStyleSheet = function() applied = applied + 1 end,
            hasVerticalContent = function() return native_vertical end,
        }
        typeset.onApplyStyleSheet = function(self)
            self.ui.document:setStyleSheet()
        end
        local menu_items = { document_settings = { sub_item_table = {} } }
        typeset:addToMainMenu(menu_items)

        local item = menu_items.document_settings.sub_item_table[3]
        assert.are.equal("Center vertical punctuation", item.text)
        assert.is_true(item.enabled_func())
        assert.is_false(item.checked_func())

        item.callback()
        assert.are.same({ "vertical_centered_punct", true }, saved_setting)
        assert.is_true(typeset.vertical_centered_punct)
        assert.is_true(item.checked_func())
        assert.are.equal(1, applied)

        item.callback()
        assert.are.same({ "vertical_centered_punct", false }, saved_setting)
        assert.is_false(typeset.vertical_centered_punct)
        assert.is_false(item.checked_func())
        assert.are.equal(2, applied)

        native_vertical = false
        assert.is_false(item.enabled_func())
        assert.is_false(item.checked_func())
    end)

    it("defaults centered vertical punctuation on for zh_TW UI on non-Japanese books", function()
        local orig_lang = G_reader_settings:readSetting("language")
        local ok, err = pcall(function()
            local function make_config(props, saved)
                return {
                    readSetting = function(_, key)
                        if key == "doc_props" then return props end
                        if key == "vertical_centered_punct" then return saved end
                        if key == "css" then return "epub.css" end
                        return nil
                    end,
                    isTrue = function() return false end,
                    nilOrTrue = function() return true end,
                    has = function() return true end,
                }
            end
            local function run_read_and_ready(props, saved)
                local applied = 0
                local typeset = setmetatable({
                    configurable = {
                        embedded_fonts = 1,
                        embedded_css = 1,
                        render_dpi = 96,
                        h_page_margins = { 10, 10 },
                        t_page_margin = 10,
                        b_page_margin = 10,
                        sync_t_b_page_margins = 0,
                        smooth_scaling = 0,
                        nightmode_images = 0,
                    },
                    ui = {
                        styletweak = { getCssText = function() return "" end },
                        document = {
                            default_css = "epub.css",
                            setStyleSheet = function() applied = applied + 1 end,
                            setEmbeddedFonts = function() end,
                            setEmbeddedStyleSheet = function() end,
                            setBlockRenderingFlags = function() end,
                            setRenderDPI = function() end,
                            setTxtPreFormatted = function() end,
                            setImageScaling = function() end,
                            setNightmodeImages = function() end,
                            getDocumentFormat = function() return "EPUB" end,
                        },
                        handleEvent = function() end,
                    },
                    onSetPageMargins = function() end,
                    setBlockRenderingMode = function() end,
                }, { __index = ReaderTypeset })
                typeset:onReadSettings(make_config(nil, saved))
                typeset.ui.doc_props = props
                typeset:onReaderReady()
                return typeset, applied
            end

            G_reader_settings:saveSetting("language", "zh_TW")
            local t_tw, applied_tw = run_read_and_ready({ language = "zh-TW" }, nil)
            assert.is_true(t_tw.vertical_centered_punct)
            assert.are.equal(1, applied_tw) -- zero extra re-render

            local t_none = run_read_and_ready({}, nil)
            assert.is_true(t_none.vertical_centered_punct)

            local t_ja, applied_ja = run_read_and_ready({ language = "ja-JP" }, nil)
            assert.is_false(t_ja.vertical_centered_punct)
            assert.are.equal(2, applied_ja) -- adjusted onReaderReady for first-time JP book

            local t_override = run_read_and_ready({ language = "ja" }, true)
            assert.is_true(t_override.vertical_centered_punct)

            G_reader_settings:saveSetting("language", "en")
            local t_en = run_read_and_ready({}, nil)
            assert.is_false(t_en.vertical_centered_punct)

            local t_en_tw_book = run_read_and_ready({ language = "zh-Hant" }, nil)
            assert.is_true(t_en_tw_book.vertical_centered_punct)
        end)
        if orig_lang ~= nil then
            G_reader_settings:saveSetting("language", orig_lang)
        else
            G_reader_settings:delSetting("language")
        end
        assert.is_true(ok, err)
    end)

    it("applies vertical CSS in place and warns only when enabling", function()
        local UIManager = require("ui/uimanager")
        local original_show = UIManager.show
        local shown_message
        local applied_stylesheet
        local update_event
        local set_view_mode_event
        local saved_setting
        local rendered_vertical = false
        local typeset = setmetatable({
            vertical_reading = false,
            ui = {
                doc_settings = {
                    saveSetting = function(_, key, value)
                        saved_setting = { key, value }
                    end,
                    isTrue = function() return false end,
                    has = function(_, key) return key == "inverse_reading_order" end,
                },
                document = {
                    setStyleSheet = function(_, css, tweaks_css)
                        applied_stylesheet = { css, tweaks_css }
                    end,
                    hasVerticalContent = function() return rendered_vertical end,
                },
                view = setmetatable({
                    inverse_reading_order = true,
                    view_mode = "scroll",
                    syncProgressBarDirection = function() end,
                    refreshPageTurnInput = function() end,
                }, { __index = require("apps/reader/modules/readerview") }),
                handleEvent = function(_, event)
                    if event.handler == "onUpdatePos" then
                        update_event = event
                    elseif event.handler == "onSetViewMode" then
                        set_view_mode_event = event
                    end
                end,
                rolling = {},
                reloadDocument = function()
                    error("vertical toggle should not reload the document")
                end,
                styletweak = {
                    getCssText = function() return "p { text-align: justify; }" end,
                },
            },
        }, { __index = ReaderTypeset })

        typeset.ui.view.ui = typeset.ui

        UIManager.show = function(_, message) shown_message = message end
        local ok, err = pcall(function()
            assert.is_true(typeset:onToggleVerticalReading(true))
            assert.are.same({ "vertical_reading", true }, saved_setting)
            assert.are.equal(typeset.css, applied_stylesheet[1])
            assert.is_truthy(applied_stylesheet[2]:find("writing%-mode: vertical%-rl !important;"))
            assert.are.equal("onUpdatePos", update_event.handler)
            assert.are.equal("onSetViewMode", set_view_mode_event.handler)
            assert.are.equal("page", set_view_mode_event.args[1])
            assert.is_true(typeset.ui.view.reading_order_before_forced_vertical)
            assert.are.equal(not require("ui/bidi").mirroredUILayout(),
                typeset.ui.view.inverse_reading_order)
            assert.is_truthy(shown_message.text:find("horizontal reading", 1, true))
            assert.are.equal(5, shown_message.timeout)
            assert.are.equal("notice-warning", shown_message.icon)

            -- A partially rendered page list can still report vertical content.
            shown_message = nil
            rendered_vertical = true
            assert.is_true(typeset:onToggleVerticalReading(false))
            assert.are.same({ "vertical_reading", nil }, saved_setting)
            assert.is_nil(applied_stylesheet[2]:find("writing%-mode: vertical%-rl !important;"))
            assert.is_nil(typeset.ui.view.reading_order_before_forced_vertical)
            assert.is_true(typeset.ui.view.inverse_reading_order)
            assert.is_nil(shown_message)
        end)
        UIManager.show = original_show
        assert.is_true(ok, err)
    end)

end)
