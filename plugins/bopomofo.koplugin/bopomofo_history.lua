local ENABLED_SETTING = "keyboard_bopomofo_remember_choices"
local HISTORY_SETTING = "keyboard_bopomofo_choice_history"
local MAX_ENTRIES = 200

local History = {}

local function historyKey(code, simplified)
    return (simplified and "s:" or "t:") .. code
end

function History.get(code, simplified)
    if G_reader_settings:isFalse(ENABLED_SETTING) then return end
    local history = G_reader_settings:readSetting(HISTORY_SETTING)
    local entry = history and history.entries[historyKey(code, simplified)]
    return entry and entry.candidate
end

function History.remember(code, simplified, candidate)
    if code == "" or G_reader_settings:isFalse(ENABLED_SETTING) then return end
    local history = G_reader_settings:readSetting(HISTORY_SETTING)
    if not history then
        history = { entries = {}, count = 0, sequence = 0 }
        G_reader_settings:saveSetting(HISTORY_SETTING, history)
    end
    local key = historyKey(code, simplified)
    if not history.entries[key] then
        if history.count == MAX_ENTRIES then
            local oldest_key, oldest_sequence
            for entry_key, entry in pairs(history.entries) do
                if not oldest_sequence or entry.sequence < oldest_sequence then
                    oldest_key, oldest_sequence = entry_key, entry.sequence
                end
            end
            history.entries[oldest_key] = nil
        else
            history.count = history.count + 1
        end
    end
    history.sequence = history.sequence + 1
    history.entries[key] = { candidate = candidate, sequence = history.sequence }
end

function History.genMenuItems()
    local _ = require("gettext")
    local L = require("ui/data/keyboardlayouts/bopomofo_l10n")
    return {
        {
            text = L("Remember Zhuyin choices"),
            checked_func = function()
                return G_reader_settings:nilOrTrue(ENABLED_SETTING)
            end,
            callback = function()
                G_reader_settings:flipNilOrTrue(ENABLED_SETTING)
            end,
        },
        {
            text = L("Clear Zhuyin choice history"),
            enabled_func = function()
                return G_reader_settings:has(HISTORY_SETTING)
            end,
            callback = function(touchmenu_instance)
                local ConfirmBox = require("ui/widget/confirmbox")
                local UIManager = require("ui/uimanager")
                UIManager:show(ConfirmBox:new{
                    text = L("Clear remembered Zhuyin choices for both Traditional and Simplified Chinese?"),
                    ok_text = _("Clear"),
                    ok_callback = function()
                        G_reader_settings:delSetting(HISTORY_SETTING):flush()
                        if touchmenu_instance then touchmenu_instance:updateItems() end
                    end,
                })
            end,
        },
    }
end

return History
