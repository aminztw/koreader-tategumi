local _ = require("gettext")

local AUTO_TCY_CSS = [[
html, body { -cr-hint: auto-tcy; }
]]

local CENTERED_VERT_PUNCT_CSS = [[
html, body { -cr-hint: centered-vert-punct; }
]]

local function isTraditionalChineseLocale(lang)
    if type(lang) ~= "string" then
        return false
    end
    local lower = lang:lower()
    return lower:match("^zh[_%-]tw") ~= nil
        or lower:match("^zh[_%-]hk") ~= nil
        or lower:match("^zh[_%-]mo") ~= nil
        or lower:match("^zh[_%-]hant") ~= nil
end

local function isJapaneseDocLanguage(doc_props)
    local lang = doc_props and doc_props.language
    if type(lang) ~= "string" then
        return false
    end
    local lower = lang:lower()
    return lower == "ja" or lower:match("^ja[_%-]") ~= nil or lower == "jpn"
end

local function defaultVerticalCenteredPunct(doc_props)
    if isTraditionalChineseLocale(doc_props and doc_props.language) then
        return true
    end
    local ui_lang = G_reader_settings and G_reader_settings:readSetting("language")
    if not isTraditionalChineseLocale(ui_lang) then
        return false
    end
    return not isJapaneseDocLanguage(doc_props)
end

local ReaderTypesetTW = {}

function ReaderTypesetTW.readSettings(typeset, config)
    typeset.vertical_auto_tcy = config:nilOrTrue("vertical_auto_tcy")
    local saved_centered_punct = config:readSetting("vertical_centered_punct")
    if saved_centered_punct == nil then
        typeset.vertical_centered_punct_is_default = true
        typeset.vertical_centered_punct = defaultVerticalCenteredPunct(config:readSetting("doc_props"))
    else
        typeset.vertical_centered_punct_is_default = false
        typeset.vertical_centered_punct = saved_centered_punct == true
    end
end

function ReaderTypesetTW.onReaderReady(typeset)
    if typeset.vertical_centered_punct_is_default then
        local resolved = defaultVerticalCenteredPunct(typeset.ui.doc_props)
        if resolved ~= typeset.vertical_centered_punct then
            typeset.vertical_centered_punct = resolved
            typeset:onApplyStyleSheet()
        end
    end
end

function ReaderTypesetTW.isVerticalActive(typeset)
    return typeset.vertical_reading
        or (typeset.ui.document and typeset.ui.document.hasVerticalContent
            and typeset.ui.document:hasVerticalContent())
        or false
end

function ReaderTypesetTW.appendStyleSheet(typeset, tweaks_css)
    if typeset.vertical_reading and typeset.vertical_auto_tcy then
        tweaks_css = tweaks_css .. "\n" .. AUTO_TCY_CSS
    end
    if typeset.vertical_centered_punct then
        tweaks_css = tweaks_css .. "\n" .. CENTERED_VERT_PUNCT_CSS
    end
    return tweaks_css
end

function ReaderTypesetTW.toggleVerticalCenteredPunct(typeset, toggle)
    if toggle == nil then
        toggle = not typeset.vertical_centered_punct
    end
    typeset.vertical_centered_punct = toggle
    typeset.vertical_centered_punct_is_default = false
    typeset.ui.doc_settings:saveSetting("vertical_centered_punct", toggle)
    typeset:onApplyStyleSheet()
    return true
end

function ReaderTypesetTW.toggleVerticalAutoTcy(typeset, toggle)
    if toggle == nil then
        toggle = not typeset.vertical_auto_tcy
    end
    typeset.vertical_auto_tcy = toggle
    if toggle then
        typeset.ui.doc_settings:saveSetting("vertical_auto_tcy", nil)
    else
        typeset.ui.doc_settings:saveSetting("vertical_auto_tcy", false)
    end
    typeset:onApplyStyleSheet()
    return true
end

function ReaderTypesetTW.addToMainMenu(typeset, document_settings)
    table.insert(document_settings.sub_item_table, {
        text = _("Combine short letters and numbers"),
        checked_func = function() return typeset.vertical_reading and typeset.vertical_auto_tcy end,
        enabled_func = function() return typeset.vertical_reading end,
        callback = function()
            typeset:onToggleVerticalAutoTcy()
        end,
        help_text = _("Keep short runs of 1–2 ASCII letters or digits horizontal in vertical text, such as 3D, AI, or 12."),
    })
    table.insert(document_settings.sub_item_table, {
        text = _("Center vertical punctuation"),
        checked_func = function() return typeset:isVerticalActive() and typeset.vertical_centered_punct end,
        enabled_func = function() return typeset:isVerticalActive() end,
        callback = function()
            typeset:onToggleVerticalCenteredPunct()
        end,
        help_text = _("Center fullwidth punctuation marks (、。，．：；) in vertical text per Traditional Chinese (Taiwan) conventions."),
    })
end

return ReaderTypesetTW
