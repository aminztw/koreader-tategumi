describe("HtmlBoxWidget module", function()
    local HtmlBoxWidget, Geom, Screen

    setup(function()
        require("commonrequire")
        HtmlBoxWidget = require("ui/widget/htmlboxwidget")
        Geom = require("ui/geometry")
        Screen = require("device").screen
    end)

    local function new_widget(body)
        local widget = HtmlBoxWidget:new{
            dimen = Geom:new{ x = 0, y = 0, w = Screen:scaleBySize(400), h = Screen:scaleBySize(200) },
        }
        widget:setContent(body, nil, 20)
        return widget
    end

    -- Select the whole first line the same way the hold gestures do: the text
    -- is built from the word boxes MuPDF laid out.
    local function select_first_line(widget)
        -- page_boxes are only collected once a hold starts.
        widget:onHoldStartText(nil, { pos = { x = 0, y = 0 } })
        local line = widget.page_boxes[1]
        local y = (line.y0 + line.y1) / 2
        local first_word, last_word = line[1], line[#line]

        local selected_text
        widget:onHoldStartText(nil, { pos = { x = first_word.x0 + 1, y = y } })
        widget:onHoldReleaseText(function(text) selected_text = text end,
            { pos = { x = last_word.x1 - 1, y = y } })
        return selected_text
    end

    it("should not put spaces between adjacent CJK characters", function()
        local widget = new_widget("<p>倉庫</p>")
        assert.is.same("倉庫", select_first_line(widget))
    end)

    it("should keep separating english words with a space", function()
        local widget = new_widget("<p>hello world</p>")
        assert.is.same("hello world", select_first_line(widget))
    end)

    it("should wrap consecutive ruby elements across lines without clipping", function()
        local narrow_w = Screen:scaleBySize(220)
        local widget = HtmlBoxWidget:new{
            dimen = Geom:new{ x = 0, y = 0, w = narrow_w, h = Screen:scaleBySize(300) },
        }
        local body = "<p>"
            .. "<ruby>由<rt>ㄧㄡˊ</rt></ruby>"
            .. "<ruby>各<rt>ㄍㄜˋ</rt></ruby>"
            .. "<ruby>種<rt>ㄓㄨㄥˇ</rt></ruby>"
            .. "<ruby>形<rt>ㄒㄧㄥˊ</rt></ruby>"
            .. "<ruby>狀<rt>ㄓㄨㄤˋ</rt></ruby>、"
            .. "<ruby>線<rt>ㄒㄧㄢˋ</rt></ruby>"
            .. "<ruby>條<rt>ㄊㄧㄠˊ</rt></ruby>、"
            .. "<ruby>色<rt>ㄙㄜˋ</rt></ruby>"
            .. "<ruby>彩<rt>ㄘㄞˇ</rt></ruby>"
            .. "<ruby>所<rt>ㄙㄨㄛˇ</rt></ruby>"
            .. "<ruby>組<rt>ㄗㄨˇ</rt></ruby>"
            .. "<ruby>成<rt>ㄔㄥˊ</rt></ruby>"
            .. "<ruby>的<rt>˙ㄉㄜ</rt></ruby>"
            .. "<ruby>畫<rt>ㄏㄨㄚˋ</rt></ruby>"
            .. "<ruby>面<rt>ㄇㄧㄢˋ</rt></ruby>。"
            .. "<ruby>如<rt>ㄖㄨˊ</rt></ruby>："
            .. "</p>"
        widget:setContent(body, nil, 20)
        widget:onHoldStartText(nil, { pos = { x = 0, y = 0 } })

        assert.is_true(widget.page_boxes ~= nil and #widget.page_boxes >= 2,
            "consecutive ruby units should wrap across multiple lines")

        local max_x = widget.dimen.w + Screen:scaleBySize(4)
        for i = 1, #widget.page_boxes do
            local line = widget.page_boxes[i]
            assert.is_true(#line >= 1)
            assert.is_true(line[#line].x1 <= max_x,
                string.format("line %d overflows right bound (%.1f > %.1f)", i, line[#line].x1, max_x))
            local first_text = line[1].word or ""
            assert.is_false(first_text:sub(1, #"、") == "、" or first_text:sub(1, #"。") == "。",
                string.format("line %d must not begin with closing/pause punctuation: %s", i, first_text))
        end
    end)
end)
