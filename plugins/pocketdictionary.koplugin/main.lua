--[[--
Standalone offline Chinese dictionary plugin with Traditional/Simplified,
variant-character, and erhua lookup support.

Zero background hooks during reading: opens as a dedicated full-screen
dictionary UI from the Tools menu or via a Dispatcher gesture/shortcut.

@module koplugin.zhdict
--]]--

local Dispatcher = require("dispatcher")
local UIManager = require("ui/uimanager")
local WidgetContainer = require("ui/widget/container/widgetcontainer")

local src = debug.getinfo(1, "S").source
local PLUGIN_DIR = src:sub(1, 1) == "@" and src:sub(2):match("^(.*)[/\\][^/\\]+$") or "."

local l10n = dofile(PLUGIN_DIR .. "/zhdict_l10n.lua")

local SETTING_DIRECTION = "zhdict_direction"
local SETTING_DISPLAY_SCRIPT = "zhdict_display_script"
local SETTING_VARIANTS = "zhdict_variants"
local SETTING_ERHUA = "zhdict_erhua"
local SETTING_ACTIVE_DICT = "zhdict_active_dict"
local SETTING_DISABLED_DICTS = "zhdict_disabled_dicts"
local SETTING_CATALOG_ALIASES = "zhdict_catalog_aliases"
local SETTING_FONT_SIZE = "zhdict_font_size"
local SETTING_BODY_FONT_SIZE = "zhdict_body_font_size"
local SETTING_UI_FONT = "zhdict_ui_font"
local SETTING_BODY_FONT = "zhdict_body_font"
local SETTING_UI_LANG = "zhdict_ui_lang"
local SETTING_NATIVE_ANDROID_PRESET = "zhdict_native_android_preset"
local SETTING_NATIVE_ANDROID_DIR = "zhdict_native_android_dir"
local SETTING_NATIVE_ANDROID_UNPACK_DZ = "zhdict_native_android_unpack_dz"
local SETTING_KOBO_SLOT_FILENAME = "zhdict_kobo_slot_filename"
local SETTING_KOBO_NATIVE_INSTALLED = "zhdict_kobo_native_installed"

local VALID_DIRECTIONS = { both = true, s2t = true, t2s = true }
local VALID_DISPLAY_SCRIPTS = { raw = true, trad = true, simp = true }
local VALID_FONT_SIZES = { small = true, medium = true, large = true, xlarge = true }
local BODY_FONT_PX_MIN = 20
local BODY_FONT_PX_MAX = 48
local VALID_UI_LANGS = { auto = true, zh_TW = true, zh_CN = true, en = true, ja = true, ko = true }
local VALID_NATIVE_ANDROID_PRESETS = { auto = true, boox = true, hyread = true, custom = true }
local VALID_KOBO_SLOT_FILENAMES = {
    ["dicthtml-TW.zip"] = true,
    ["dicthtml-zh.zip"] = true,
    ["dicthtml-zh-TW.zip"] = true,
}

-- Module-level singletons so opening/closing books never reloads conversion tables.
local shared_converter = nil
local shared_backend = nil
local shared_history = nil
local shared_favorites = nil
local shared_ui = nil
local shared_fonts = nil
local shared_dictmgr = nil
local shared_updater = nil

local function getSharedConverter()
    if not shared_converter then
        local Converter = dofile(PLUGIN_DIR .. "/zhdict_converter.lua")
        shared_converter = Converter:new(PLUGIN_DIR .. "/zhdict_tables.tsv")
    end
    return shared_converter
end

local function getSharedBackend()
    if not shared_backend then
        local SdcvBackend = dofile(PLUGIN_DIR .. "/zhdict_sdcv.lua")
        shared_backend = SdcvBackend:new{
            plugin_dir = PLUGIN_DIR,
        }
    end
    return shared_backend
end

local function resolveKoreaderDictDir(reader_dictionary)
    local reader_dir = reader_dictionary and reader_dictionary.data_dir
    if type(reader_dir) == "string" and reader_dir ~= "" then
        return reader_dir
    end
    local ok_defaults, G_defaults = pcall(function() return _G.G_defaults end)
    if ok_defaults and G_defaults and G_defaults.readSetting then
        local ok_read, configured = pcall(G_defaults.readSetting, G_defaults, "STARDICT_DATA_DIR")
        if ok_read and type(configured) == "string" and configured ~= "" then
            return configured
        end
    end
    local env_dir = os.getenv("STARDICT_DATA_DIR")
    if type(env_dir) == "string" and env_dir ~= "" then
        return env_dir
    end
    local ok_ds, DataStorage = pcall(require, "datastorage")
    if ok_ds and DataStorage and DataStorage.getDataDir then
        return DataStorage:getDataDir() .. "/data/dict"
    end
    return "./data/dict"
end

local function getSharedHistory()
    if not shared_history then
        local History = dofile(PLUGIN_DIR .. "/zhdict_history.lua")
        shared_history = History:new(50, "zhdict_history")
    end
    return shared_history
end

local function getSharedFavorites()
    if not shared_favorites then
        local History = dofile(PLUGIN_DIR .. "/zhdict_history.lua")
        shared_favorites = History:new(200, "zhdict_favorites")
    end
    return shared_favorites
end

local function readBoolSetting(key, default_true)
    if not G_reader_settings then
        return default_true and true or false
    end
    if default_true then
        return G_reader_settings:nilOrTrue(key)
    end
    return G_reader_settings:readSetting(key) == true
end

local function saveSetting(key, value)
    if G_reader_settings and G_reader_settings.saveSetting then
        G_reader_settings:saveSetting(key, value)
    end
end

local function getDirection()
    local val = G_reader_settings and G_reader_settings:readSetting(SETTING_DIRECTION)
    if val and VALID_DIRECTIONS[val] then
        return val
    end
    return "both"
end

local function getDisplayScript()
    local val = G_reader_settings and G_reader_settings:readSetting(SETTING_DISPLAY_SCRIPT)
    if val and VALID_DISPLAY_SCRIPTS[val] then
        return val
    end
    return "raw"
end

local function getFontSize()
    local val = G_reader_settings and G_reader_settings:readSetting(SETTING_FONT_SIZE)
    if val and VALID_FONT_SIZES[val] then
        return val
    end
    return "medium"
end

local function getBodyFontSize()
    local val = G_reader_settings and G_reader_settings:readSetting(SETTING_BODY_FONT_SIZE)
    local n = tonumber(val)
    if n and n >= BODY_FONT_PX_MIN and n <= BODY_FONT_PX_MAX then
        return math.floor(n)
    end
    return nil
end

local function getActiveDict()
    local val = G_reader_settings and G_reader_settings:readSetting(SETTING_ACTIVE_DICT)
    if type(val) == "string" and val ~= "" then
        return val
    end
    return nil
end

local function getFontSetting(key)
    local val = G_reader_settings and G_reader_settings:readSetting(key)
    if type(val) == "string" and val ~= "" then
        return val
    end
    return nil
end

local function getUiLang()
    local val = G_reader_settings and G_reader_settings:readSetting(SETTING_UI_LANG)
    if val and VALID_UI_LANGS[val] then
        return val
    end
    return "auto"
end

local function getDisabledDicts()
    local val = G_reader_settings and G_reader_settings:readSetting(SETTING_DISABLED_DICTS)
    if type(val) == "table" then
        return val
    end
    return {}
end

local function getNativeAndroidPreset()
    local val = G_reader_settings and G_reader_settings:readSetting(SETTING_NATIVE_ANDROID_PRESET)
    if val and VALID_NATIVE_ANDROID_PRESETS[val] then
        return val
    end
    return "auto"
end

local function getNativeAndroidDir()
    local val = G_reader_settings and G_reader_settings:readSetting(SETTING_NATIVE_ANDROID_DIR)
    if type(val) == "string" and val ~= "" then
        return val
    end
    return ""
end

local function getKoboSlotFilename()
    local val = G_reader_settings and G_reader_settings:readSetting(SETTING_KOBO_SLOT_FILENAME)
    if val and VALID_KOBO_SLOT_FILENAMES[val] then
        return val
    end
    return "dicthtml-TW.zip"
end

local function getKoboNativeInstalled()
    local val = G_reader_settings and G_reader_settings:readSetting(SETTING_KOBO_NATIVE_INSTALLED)
    if type(val) == "table" then
        return val
    end
    return nil
end

local ZhDict = WidgetContainer:extend{
    name = "pocketdictionary",
    is_doc_only = false,
    pretty_name = l10n("Pocket Dictionary"),
}

function ZhDict:onDispatcherRegisterActions()
    Dispatcher:registerAction("zhdict_open", {
        category = "none",
        event = "ZhDictOpen",
        title = l10n("Pocket Dictionary"),
        general = true,
    })
end

function ZhDict:init()
    self:onDispatcherRegisterActions()
    if self.ui and self.ui.menu and self.ui.menu.registerToMainMenu then
        self.ui.menu:registerToMainMenu(self)
    end
    if self.ui and self.ui.highlight and self.ui.highlight.addToHighlightDialog then
        self.ui.highlight:addToHighlightDialog("06_zhdict", function(this)
            return {
                text = l10n("Pocket Dictionary"),
                enabled = true,
                callback = function()
                    local raw = this.selected_text and this.selected_text.text or ""
                    if this.onClose then
                        pcall(function() this:onClose() end)
                    end
                    local ok_u, util = pcall(require, "util")
                    if ok_u and util and util.cleanupSelectedText then
                        local cleaned = util.cleanupSelectedText(raw)
                        if type(cleaned) == "string" then
                            raw = cleaned
                        end
                    end
                    local trimmed = type(raw) == "string" and raw:match("^%s*(.-)%s*$") or ""
                    self:onZhDictOpen(trimmed)
                end,
            }
        end)
    end
end

function ZhDict:getConverter()
    return getSharedConverter()
end

function ZhDict:getBackend()
    return getSharedBackend()
end

function ZhDict:getHistory()
    return getSharedHistory()
end

function ZhDict:getFavorites()
    return getSharedFavorites()
end

function ZhDict:getOptions()
    return {
        direction = getDirection(),
        display_script = getDisplayScript(),
        variants = readBoolSetting(SETTING_VARIANTS, true),
        erhua = readBoolSetting(SETTING_ERHUA, true),
        active_dict = getActiveDict(),
        disabled_dicts = getDisabledDicts(),
        catalog_aliases = (G_reader_settings and G_reader_settings:readSetting(SETTING_CATALOG_ALIASES)) or {},
        font_size = getFontSize(),
        body_font_size = getBodyFontSize(),
        ui_font = getFontSetting(SETTING_UI_FONT),
        body_font = getFontSetting(SETTING_BODY_FONT),
        ui_lang = getUiLang(),
        native_android_preset = getNativeAndroidPreset(),
        native_android_dir = getNativeAndroidDir(),
        native_android_unpack_dz = readBoolSetting(SETTING_NATIVE_ANDROID_UNPACK_DZ, false),
        kobo_slot_filename = getKoboSlotFilename(),
        kobo_native_installed = getKoboNativeInstalled(),
    }
end

function ZhDict:toggleOption(name)
    if name == "variants" then
        saveSetting(SETTING_VARIANTS, not readBoolSetting(SETTING_VARIANTS, true))
    elseif name == "erhua" then
        saveSetting(SETTING_ERHUA, not readBoolSetting(SETTING_ERHUA, true))
    elseif name == "native_android_unpack_dz" then
        saveSetting(SETTING_NATIVE_ANDROID_UNPACK_DZ, not readBoolSetting(SETTING_NATIVE_ANDROID_UNPACK_DZ, false))
    end
end

function ZhDict:setOption(name, value)
    if name == "direction" and VALID_DIRECTIONS[value] then
        saveSetting(SETTING_DIRECTION, value)
    elseif name == "display_script" and VALID_DISPLAY_SCRIPTS[value] then
        saveSetting(SETTING_DISPLAY_SCRIPT, value)
    elseif name == "font_size" and VALID_FONT_SIZES[value] then
        saveSetting(SETTING_FONT_SIZE, value)
        saveSetting(SETTING_BODY_FONT_SIZE, nil)
    elseif name == "body_font_size" then
        local n = tonumber(value)
        if n and n >= BODY_FONT_PX_MIN and n <= BODY_FONT_PX_MAX then
            saveSetting(SETTING_BODY_FONT_SIZE, math.floor(n))
        else
            saveSetting(SETTING_BODY_FONT_SIZE, nil)
        end
    elseif name == "active_dict" then
        if type(value) == "string" and value ~= "" then
            saveSetting(SETTING_ACTIVE_DICT, value)
        else
            saveSetting(SETTING_ACTIVE_DICT, "")
        end
    elseif name == "disabled_dicts" and type(value) == "table" then
        saveSetting(SETTING_DISABLED_DICTS, value)
    elseif name == "catalog_aliases" and type(value) == "table" then
        saveSetting(SETTING_CATALOG_ALIASES, value)
    elseif name == "ui_font" then
        saveSetting(SETTING_UI_FONT, (type(value) == "string" and value ~= "") and value or "")
    elseif name == "body_font" then
        saveSetting(SETTING_BODY_FONT, (type(value) == "string" and value ~= "") and value or "")
    elseif name == "ui_lang" and VALID_UI_LANGS[value] then
        saveSetting(SETTING_UI_LANG, value)
    elseif name == "native_android_preset" and VALID_NATIVE_ANDROID_PRESETS[value] then
        saveSetting(SETTING_NATIVE_ANDROID_PRESET, value)
    elseif name == "native_android_dir" then
        saveSetting(SETTING_NATIVE_ANDROID_DIR, (type(value) == "string") and value or "")
    elseif name == "native_android_unpack_dz" then
        saveSetting(SETTING_NATIVE_ANDROID_UNPACK_DZ, value == true)
    elseif name == "kobo_slot_filename" and VALID_KOBO_SLOT_FILENAMES[value] then
        saveSetting(SETTING_KOBO_SLOT_FILENAME, value)
    elseif name == "kobo_native_installed" then
        saveSetting(SETTING_KOBO_NATIVE_INSTALLED, (type(value) == "table") and value or nil)
    end
end

local function placeAtTopOfSearchMenu()
    local order_modules = {
        "ui/elements/filemanager_menu_order",
        "ui/elements/reader_menu_order",
    }
    for m = 1, #order_modules do
        local ok, order = pcall(require, order_modules[m])
        if ok and type(order) == "table" and type(order.search) == "table" then
            local list = order.search
            local existing_idx = nil
            for i = 1, #list do
                if list[i] == "zhdict_standalone" then
                    existing_idx = i
                    break
                end
            end
            if existing_idx ~= 1 then
                if existing_idx then
                    table.remove(list, existing_idx)
                end
                table.insert(list, 1, "zhdict_standalone")
            end
        end
    end
end

function ZhDict:addToMainMenu(menu_items)
    placeAtTopOfSearchMenu()
    menu_items.zhdict_standalone = {
        text = l10n("Pocket Dictionary"),
        sorting_hint = "search",
        callback = function()
            self:onZhDictOpen()
        end,
    }
end

function ZhDict:onZhDictOpen(initial_query)
    local ok, err = pcall(function()
        shared_ui = shared_ui or dofile(PLUGIN_DIR .. "/zhdict_ui.lua")
        shared_fonts = shared_fonts or dofile(PLUGIN_DIR .. "/zhdict_fonts.lua")
        shared_dictmgr = shared_dictmgr or dofile(PLUGIN_DIR .. "/zhdict_dictmgr.lua")
        local ok_upd, loaded_upd = pcall(function()
            shared_updater = shared_updater or dofile(PLUGIN_DIR .. "/zhdict_updater.lua")
            return shared_updater
        end)
        local ZhDictWindow = shared_ui
        local Fonts = shared_fonts
        local DictMgr = shared_dictmgr
        local Updater = ok_upd and loaded_upd or nil
        local query = (type(initial_query) == "string") and (initial_query:match("^%s*(.-)%s*$") or "") or ""
        local reader_dictionary = (self.ui and self.ui.dictionary) or nil
        local koreader_dict_dir = resolveKoreaderDictDir(reader_dictionary)
        local backend = getSharedBackend()
        if backend.dictionary_dir ~= koreader_dict_dir then
            backend:clearCache()
            backend.data_dirs = nil
            backend.dictionary_dir = koreader_dict_dir
        end
        backend.reader_dictionary = reader_dictionary
        local dict_mgr = DictMgr:new{
            plugin_dir = PLUGIN_DIR,
            koreader_dict_dir = koreader_dict_dir,
        }
        local updater = Updater and Updater:new{
            plugin_dir = PLUGIN_DIR,
            dict_mgr = dict_mgr,
        } or nil
        local win = ZhDictWindow:new{
            plugin_dir = PLUGIN_DIR,
            converter = getSharedConverter(),
            backend = backend,
            history = getSharedHistory(),
            favorites = getSharedFavorites(),
            fonts = Fonts,
            dict_mgr = dict_mgr,
            updater = updater,
            reader_dictionary = reader_dictionary,
            get_options = function() return self:getOptions() end,
            toggle_option = function(name) self:toggleOption(name) end,
            set_option = function(name, value) self:setOption(name, value) end,
            l10n = l10n,
        }
        if query ~= "" then
            win.auto_input_shown = true
        end
        UIManager:show(win)
        if query ~= "" then
            win:performLookup(query, true)
        end
    end)
    if not ok then
        local ok_log, logger = pcall(require, "logger")
        local short_err = tostring(err or "unknown error")
        if #short_err > 3000 then
            short_err = short_err:sub(1, 3000) .. "\n..."
        end
        if ok_log and logger and logger.err then
            logger.err("zhdict: failed to open dictionary window:", short_err)
        end
        local ok_msg, InfoMessage = pcall(require, "ui/widget/infomessage")
        if ok_msg and InfoMessage then
            UIManager:show(InfoMessage:new{
                text = l10n("Pocket Dictionary") .. "\n" .. short_err,
            })
        end
        return false
    end
    return true
end

return ZhDict
