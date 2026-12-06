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
                    ["ㄅ"] = { "吧", "爸", "八", "巴", "把", "拔", "罷", "霸", "芭", "捌" },
                    ["ㄉ"] = {},
                    ["ㄍ"] = { "各種各樣的長詞", "更長更長的候選詞", "高", "個" },
                    ["ㄕˉ"] = { simplified and "诗" or "詩" },
                })[code] or {}
                if code == "ㄉ" then
                    for i = 1, 50 do entries[i] = "字" end
                end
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

    it("keeps the main keyboard in eleven equal-width columns", function()
        inputbox = InputText:new{}
        local keyboard = inputbox.keyboard
        for row = 2, 5 do
            assert.equals(11, #keyboard.layout[row])
            for _, key in ipairs(keyboard.layout[row]) do
                assert.equals(keyboard.layout[2][1].width, key.width)
            end
        end
        assert.equals("，", keyboard.layout[3][11].key)
        assert.equals("。", keyboard.layout[4][11].key)
        assert.equals("", keyboard.layout[5][11].label)
        local enter_key = keyboard.layout[6][6]
        assert.equals("\n", enter_key.key)
        assert.equals(2 * keyboard.layout[2][1].width + keyboard.key_padding, enter_key.width)
        press(keyboard, "，")
        press(keyboard, "。")
        assert.equals("，。", inputbox:getText())
    end)

    it("shows the script toggle only in the Zhuyin layer", function()
        inputbox = InputText:new{}
        local keyboard = inputbox.keyboard
        press(keyboard, "繁")
        for _, modes in ipairs{ { "ABC", "注音" }, { "符", "返回" } } do
            press(keyboard, modes[1])
            for _, key in ipairs(keyboard.layout[6]) do
                assert.is_not.equal("繁", key.label)
                assert.is_not.equal("←", key.label)
                assert.is_not.equal("→", key.label)
            end
            local bottom_row = keyboard.layout[6]
            assert.equals("↓⌨", bottom_row[#bottom_row].label)
            local enter_key = bottom_row[#bottom_row - 1]
            assert.equals("\n", enter_key.key)
            assert.equals(2 * keyboard.layout[2][1].width + keyboard.key_padding, enter_key.width)
            press(keyboard, modes[2])
            assert.equals("简", keyboard.layout[6][4].label_widget.text)
        end
    end)

    it("switches candidate script in place and remembers it for new keyboards", function()
        inputbox = InputText:new{ text = "詩" }
        local keyboard = inputbox.keyboard
        local script_key = keyboard.layout[6][4]
        assert.equals("繁", script_key.label_widget.text)
        for _, symbol in ipairs{ "ㄋ", "ㄧ", "ˇ" } do press(keyboard, symbol) end
        assert.equals("擬", keyboard.composition.candidates[3])
        script_key:onTapSelect(true)
        assert.equals("简", script_key.label_widget.text)
        assert.same({ "ㄋ", "ㄧ", "ˇ" }, keyboard.composition.parts)
        assert.equals("拟", keyboard.composition.candidates[3])
        assert.equals("詩", inputbox:getText())
        press(keyboard, "拟")
        assert.equals("詩拟", inputbox:getText())

        inputbox:initKeyboard()
        assert.equals("简", inputbox.keyboard.layout[6][4].label_widget.text)
    end)

    it("reserves the same strip geometry before and after the first lookup", function()
        inputbox = InputText:new{}
        local keyboard = inputbox.keyboard
        local panel
        local attach_panel = keyboard.composition.attachPanel
        keyboard.composition.attachPanel = function(composition, VirtualKey, group, ...)
            attach_panel(composition, VirtualKey, group, ...)
            panel = group[1]
        end
        keyboard:addKeys()
        local initial = panel:getSize()
        assert.equals(keyboard.layout[2][1].height + keyboard.key_padding, initial.h)
        press(keyboard, "ㄕ")
        assert.equals("ㄕ", keyboard.layout[1][1].label)
        assert.same({}, keyboard.composition.candidates)
        assert.same(initial, panel:getSize())
        press(keyboard, "")
        press(keyboard, "ㄅ")
        assert.equals("ㄅ", keyboard.layout[1][1].label)
        assert.is_true(#keyboard.composition.candidates > 0)
        assert.same(initial, panel:getSize())
        press(keyboard, "")
        assert.same(initial, panel:getSize())
    end)

    it("distributes the spare strip width among the visible candidates", function()
        inputbox = InputText:new{}
        local keyboard = inputbox.keyboard
        press(keyboard, "ㄅ")
        local strip = keyboard.layout[1]
        assert.equals("⌄", strip[#strip].label)
        local occupied = (#strip - 1) * keyboard.key_padding
        for _, key in ipairs(strip) do occupied = occupied + key.width end
        assert.equals(keyboard.width - 2 * keyboard.padding - 2 * keyboard.key_padding, occupied)
    end)

    it("expands candidates and returns to composition without committing it", function()
        inputbox = InputText:new{}
        local keyboard = inputbox.keyboard
        press(keyboard, "ㄅ")
        assert.is_true(#keyboard.composition.candidates <= 8)
        press(keyboard, "⌄")
        assert.is_true(keyboard.composition.expanded)
        assert.same({ "ㄅ" }, keyboard.composition.parts)
        assert.equals("", inputbox:getText())
        keyboard.composition:setExpanded(false)
        assert.is_nil(keyboard.composition.expanded)
        assert.same({ "ㄅ" }, keyboard.composition.parts)
        press(keyboard, "⌄")
        press(keyboard, "芭")
        assert.equals("芭", inputbox:getText())
        assert.is_nil(keyboard.composition.expanded)
    end)

    it("fills the five candidate rows above the expanded controls", function()
        inputbox = InputText:new{}
        local keyboard = inputbox.keyboard
        press(keyboard, "ㄉ")
        press(keyboard, "⌄")
        assert.equals(6, #keyboard.layout)
        for row = 1, 5 do
            assert.is_true(#keyboard.layout[row] > 0)
            assert.is_true(#keyboard.layout[row] <= 8)
        end
        assert.equals("↓⌨", keyboard.layout[6][#keyboard.layout[6]].label)
    end)

    it("sizes long candidates and keeps their order across pages", function()
        inputbox = InputText:new{}
        local keyboard = inputbox.keyboard
        press(keyboard, "ㄍ")
        local candidates = keyboard.composition.candidates
        assert.equals("各種各樣的長詞", candidates[1])
        if #candidates < 4 then
            press(keyboard, "⌄")
            assert.equals("各種各樣的長詞", keyboard.composition.candidates[1])
        end
        assert.equals("", inputbox:getText())
    end)

    it("uses space for first tone and confirms with enter or punctuation", function()
        inputbox = InputText:new{}
        local keyboard = inputbox.keyboard
        for _, symbol in ipairs{ "ㄋ", "ㄧ", "ˇ", "ㄏ", "ㄠ", "ˇ", "\n" } do
            press(keyboard, symbol)
        end
        assert.equals("你好", inputbox:getText())
        for _, symbol in ipairs{ " ", "ㄕ", " ", " " } do press(keyboard, symbol) end
        assert.same({ "ㄕ", "ˉ" }, keyboard.composition.parts)
        assert.equals("你好 ", inputbox:getText())
        press(keyboard, "，")
        assert.equals("你好 詩，", inputbox:getText())
        press(keyboard, "ㄕ")
        press(keyboard, "。")
        assert.same({ "ㄕ" }, keyboard.composition.parts)
    end)

    it("retains composition on explicit hide and clears it on cursor or layer changes", function()
        inputbox = InputText:new{ text = "original" }
        local keyboard = inputbox.keyboard
        for _, symbol in ipairs{ "ㄋ", "ㄧ", "" } do press(keyboard, symbol) end
        assert.same({ "ㄋ" }, keyboard.composition.parts)
        keyboard.composition.preserve_on_hide = true
        keyboard:onCloseWidget()
        keyboard.composition.preserve_on_hide = nil
        assert.same({ "ㄋ" }, keyboard.composition.parts)
        inputbox:leftChar()
        assert.same({}, keyboard.composition.parts)
        press(keyboard, "ㄋ")
        press(keyboard, "ABC")
        assert.same({}, keyboard.composition.parts)
        press(keyboard, "x")
        assert.equals("originaxl", inputbox:getText())
    end)

    it("leaves external input independent of composition", function()
        inputbox = InputText:new{}
        press(inputbox.keyboard, "ㄋ")
        inputbox:onTextInput("abc ")
        assert.equals("abc ", inputbox:getText())
        assert.same({}, inputbox.keyboard.composition.parts)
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
