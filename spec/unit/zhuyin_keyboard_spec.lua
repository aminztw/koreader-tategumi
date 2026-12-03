describe("Zhuyin virtual keyboard", function()
    local InputText
    local settings
    local previous_layout
    local previous_remember
    local previous_simplified
    local previous_dictionary
    local inputbox

    local dictionary_module = "ui/data/keyboardlayouts/zhuyin_dictionary"
    local layout = "zh_TW_zhuyin"
    local simplified_setting = "keyboard_zhuyin_simplified"

    local function press(keyboard, name)
        for _, row in ipairs(keyboard.layout) do
            for _, key in ipairs(row) do
                if key.key == name or key.label == name then
                    key:onTapSelect(true)
                    return
                end
            end
        end
        error("Missing virtual key " .. name)
    end

    setup(function()
        require("commonrequire")
        InputText = require("ui/widget/inputtext")
        settings = G_reader_settings
    end)

    before_each(function()
        previous_layout = settings:readSetting("keyboard_layout")
        previous_remember = settings:readSetting("keyboard_remember_layout")
        previous_simplified = settings:readSetting(simplified_setting)
        settings:saveSetting("keyboard_layout", layout)
        settings:saveSetting("keyboard_remember_layout", true)
        settings:delSetting(simplified_setting)
        previous_dictionary = package.loaded[dictionary_module]
        package.loaded[dictionary_module] = {
            lookup = function(code, limit, offset, simplified)
                local entries = ({
                    ["ㄋㄧˇ"] = simplified and { "你", "妳", "拟", "倪", "旎" }
                        or { "你", "妳", "擬", "倪", "旎" },
                    ["ㄋㄧˇㄏㄠˇ"] = { "你好" },
                    ["ㄕˉ"] = { simplified and "诗" or "詩" },
                })[code] or {}
                local result = {}
                for i = offset + 1, math.min(#entries, offset + limit) do
                    table.insert(result, entries[i])
                end
                return result
            end,
        }
    end)

    after_each(function()
        if inputbox then inputbox:onCloseWidget() end
        inputbox = nil
        package.loaded[dictionary_module] = previous_dictionary
        settings:saveSetting("keyboard_layout", previous_layout)
        settings:saveSetting("keyboard_remember_layout", previous_remember)
        settings:saveSetting(simplified_setting, previous_simplified)
    end)

    it("switches candidate script in place and remembers it for new keyboards", function()
        inputbox = InputText:new{ text = "詩" }
        local keyboard = inputbox.keyboard
        local panel = keyboard.layout[1]
        local script_key = keyboard.layout[6][4]
        assert.equals("繁", script_key.label_widget.text)
        for _, symbol in ipairs{ "ㄋ", "ㄧ", "ˇ" } do
            press(keyboard, symbol)
        end
        assert.equals("擬", panel[5].label_widget.text)
        panel[7]:onTapSelect(true)
        assert.equals("‹", panel[2].label_widget.text)

        script_key:onTapSelect(true)
        assert.equals("简", script_key.label_widget.text)
        assert.equals("ㄋㄧˇ", panel[1].label_widget.text)
        assert.equals("", panel[2].label_widget.text)
        assert.equals("拟", panel[5].label_widget.text)
        assert.equals("zh-cn", panel[5].label_widget.lang)
        assert.equals("詩", inputbox:getText())
        panel[5]:onTapSelect(true)
        assert.equals("詩拟", inputbox:getText())

        inputbox:initKeyboard()
        script_key = inputbox.keyboard.layout[6][4]
        assert.equals("简", script_key.label_widget.text)
        script_key:onTapSelect(true)
        assert.equals("繁", script_key.label_widget.text)
        for _, symbol in ipairs{ "ㄕ", "ˉ", " " } do
            press(inputbox.keyboard, symbol)
        end
        assert.equals("詩拟詩", inputbox:getText())
    end)

    it("commits a candidate from a later page without inserting preedit", function()
        inputbox = InputText:new{}
        local keyboard = inputbox.keyboard
        press(keyboard, "ㄋ")
        press(keyboard, "ㄧ")
        press(keyboard, "ˇ")
        assert.equals("ㄋㄧˇ", keyboard.layout[1][1].label_widget.text)
        assert.equals("", inputbox:getText())
        local panel = keyboard.layout[1]
        panel[7]:onTapSelect(true)
        assert.equals("旎", panel[3].label_widget.text)
        assert.equals("", inputbox:getText())
        panel[3]:onTapSelect(true)
        assert.equals("旎", inputbox:getText())
        assert.equals("", panel[1].label_widget.text)
    end)

    it("commits multi-syllable words and handles explicit first tone and normal space", function()
        inputbox = InputText:new{}
        local keyboard = inputbox.keyboard
        for _, symbol in ipairs{ "ㄋ", "ㄧ", "ˇ", "ㄏ", "ㄠ", "ˇ", " " } do
            press(keyboard, symbol)
        end
        assert.equals("你好", inputbox:getText())
        for _, symbol in ipairs{ " ", "ㄕ", "ˉ", " " } do
            press(keyboard, symbol)
        end
        assert.equals("你好 詩", inputbox:getText())
    end)

    it("clears composition on deletion, cursor movement, close and layer changes", function()
        inputbox = InputText:new{ text = "original" }
        local keyboard = inputbox.keyboard
        press(keyboard, "ㄋ")
        press(keyboard, "ㄧ")
        press(keyboard, "")
        assert.equals("ㄋ", keyboard.layout[1][1].label_widget.text)
        keyboard:delToStartOfLine()
        assert.equals("original", inputbox:getText())
        assert.equals("", keyboard.layout[1][1].label_widget.text)
        press(keyboard, "ㄋ")
        inputbox:leftChar()
        assert.equals("", keyboard.layout[1][1].label_widget.text)
        press(keyboard, "ㄋ")
        keyboard:onCloseWidget()
        assert.equals("", keyboard.layout[1][1].label_widget.text)
        press(keyboard, "ㄋ")
        press(keyboard, "ABC")
        assert.equals("", keyboard.layout[1][1].label_widget.text)
        press(keyboard, "x")
        assert.equals("originaxl", inputbox:getText())
    end)

    it("leaves external input and other fields independent", function()
        inputbox = InputText:new{}
        local keyboard = inputbox.keyboard
        press(keyboard, "ㄋ")
        inputbox:onTextInput("abc ")
        assert.equals("abc ", inputbox:getText())
        assert.equals("", keyboard.layout[1][1].label_widget.text)
        press(keyboard, "ㄋ")
        inputbox:unfocus()
        assert.equals("", keyboard.layout[1][1].label_widget.text)
        inputbox:initKeyboard()
        assert.equals("", inputbox.keyboard.layout[1][1].label_widget.text)
        inputbox.keyboard:setKeyboardLayout("en")
        inputbox:addChars("x")
        assert.equals("abc x", inputbox:getText())
    end)

    it("uses the standard keyboard for passwords and numeric input", function()
        inputbox = InputText:new{ text_type = "password", show_password_toggle = false }
        assert.is_nil(inputbox.keyboard.composition)
        press(inputbox.keyboard, "a")
        assert.equals("a", inputbox:getText())
        inputbox:onCloseWidget()
        inputbox = InputText:new{ input_type = "number" }
        assert.is_nil(inputbox.keyboard.composition)
        press(inputbox.keyboard, "1")
        assert.equals("1", inputbox:getText())
    end)
end)
