describe("Bopomofo dictionary", function()
    local Dictionary

    setup(function()
        require("commonrequire")
        dofile("plugins/bopomofo.koplugin/main.lua")
        Dictionary = require("ui/data/keyboardlayouts/bopomofo_dictionary")
    end)

    it("finds common Taiwanese phrases with and without tone marks", function()
        assert.are.equal("悠遊卡", Dictionary.lookup("ㄧㄡˉㄧㄡˊㄎㄚˇ", 1, 0)[1])
        assert.are.equal("捷運", Dictionary.lookup("ㄐㄧㄝㄩㄣ", 1, 0)[1])
        assert.are.equal("資料夾", Dictionary.lookup("ㄗㄌㄧㄠˋㄐㄧㄚˊ", 1, 0)[1])
    end)

    it("respects explicit first and third tones", function()
        local first_tone, third_tone = {}, {}
        for _, candidate in ipairs(Dictionary.lookup("ㄇㄚˉ", 8, 0)) do
            first_tone[candidate] = true
        end
        for _, candidate in ipairs(Dictionary.lookup("ㄇㄚˇ", 8, 0)) do
            third_tone[candidate] = true
        end
        assert.is_true(first_tone["媽"])
        assert.is_nil(first_tone["馬"])
        assert.is_true(third_tone["馬"])
        assert.is_nil(third_tone["媽"])
        assert.are.equal("大家", Dictionary.lookup("ㄉㄚㄐㄧㄚˉ", 1, 0)[1])
        for _, candidate in ipairs(Dictionary.lookup("ㄋㄧˉ", 100, 0)) do
            assert.are_not.equal("鳥", candidate)
        end
    end)

    it("returns stable candidate pages without duplicates", function()
        local first = Dictionary.lookup("ㄇㄚ", 4, 0)
        local second = Dictionary.lookup("ㄇㄚ", 4, 4)
        local combined, seen = {}, {}
        for _, page in ipairs{ first, second } do
            assert.are.equal(4, #page)
            for _, candidate in ipairs(page) do
                assert.is_nil(seen[candidate])
                seen[candidate] = true
                table.insert(combined, candidate)
            end
        end
        assert.are.same(combined, Dictionary.lookup("ㄇㄚ", 8, 0))
    end)

    it("converts spellings while preserving Taiwanese vocabulary and tones", function()
        assert.are.equal("悠游卡", Dictionary.lookup("ㄧㄡˉㄧㄡˊㄎㄚˇ", 1, 0, true)[1])
        assert.are.equal("资料夹", Dictionary.lookup("ㄗㄌㄧㄠˋㄐㄧㄚˊ", 1, 0, true)[1])
        assert.are.equal("資料夾", Dictionary.lookup("ㄗㄌㄧㄠˋㄐㄧㄚˊ", 1, 0, false)[1])
        assert.are.equal("妈", Dictionary.lookup("ㄇㄚˉ", 8, 0, true)[2])
        assert.are.equal("马", Dictionary.lookup("ㄇㄚˇ", 1, 0, true)[1])
    end)

    it("uses phrase mappings for context-dependent characters", function()
        assert.are.equal("干燥", Dictionary.lookup("ㄍㄢˉㄗㄠˋ", 1, 0, true)[1])
        assert.are.equal("乾隆", Dictionary.lookup("ㄑㄧㄢˊㄌㄨㄥˊ", 1, 0, true)[1])
    end)

    it("deduplicates simplified forms before paging and retains candidate order", function()
        local code = "ㄊㄞˊㄨㄢˉ"
        assert.are.same({ "台灣", "臺灣" }, Dictionary.lookup(code, 2, 0))
        assert.are.same({ "台湾", "台湾人" }, Dictionary.lookup(code, 2, 0, true))
        assert.are.same({ "台湾省", "台湾鲑" }, Dictionary.lookup(code, 2, 2, true))
        assert.are.same({ "台湾", "台湾人", "台湾省", "台湾鲑" }, Dictionary.lookup(code, 4, 0, true))
    end)

    it("supports fast exact existence checks and exact-only lookup", function()
        assert.is_true(Dictionary.hasExact("ㄕˉ"))
        assert.is_false(Dictionary.hasExact("ㄋㄧˉ"))
        assert.is_false(Dictionary.hasExact("ㄖㄣˉ"))
        assert.are.same({ "你好", "妳好" }, Dictionary.lookup("ㄋㄧˇㄏㄠˇ", 9, 0, false, true))
    end)
end)
