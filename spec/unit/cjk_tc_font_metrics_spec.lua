describe("Built-in Noto Sans CJK TC font metrics #cjk_tc_font_metrics", function()
    local Blitbuffer, CreDocument, Font, FontList, ReaderUI, Registry, Screen, TextWidget, UIManager

    setup(function()
        require("commonrequire")
        disable_plugins()
        require("document/canvascontext"):init(require("device"))
        Blitbuffer = require("ffi/blitbuffer")
        CreDocument = require("document/credocument")
        Font = require("ui/font")
        FontList = require("fontlist")
        ReaderUI = require("apps/reader/readerui")
        Registry = require("document/documentregistry")
        Screen = require("device").screen
        TextWidget = require("ui/widget/textwidget")
        UIManager = require("ui/uimanager")
    end)

    it("registers Noto Sans CJK TC with vertical OpenType features", function()
        local cre = CreDocument:engineInit()
        local faces = {}
        for _, face in ipairs(cre.getFontFaces()) do
            faces[face] = true
        end
        assert.is_true(faces["Noto Sans CJK TC"], "Noto Sans CJK TC must be registered")
        assert.is_nil(faces["Noto Sans CJK SC"], "Noto Sans CJK SC should not be bundled")

        local file, index = cre.getFontFaceFilenameAndFaceIndex("Noto Sans CJK TC")
        assert.truthy(file, "missing font file for Noto Sans CJK TC")
        local info = FontList:getFaceInfo(file, index)
        assert.truthy(info, "missing FontList metadata for Noto Sans CJK TC")
        assert.is_true(info.has_vertical_metrics, "font must provide vertical metrics")
        assert.is_true(info.has_vert_gsub, "font must provide GSUB vert feature")
        assert.is_true(info.has_vrt2_gsub, "font must provide GSUB vrt2 feature")
    end)

    it("renders Traditional Chinese, Bopomofo, and Latin descenders in TextWidget without vertical clipping", function()
        local pad = 8
        local tw = TextWidget:new{
            text = "繁體中文 ㄅㄆㄇㄈ gjpqy。",
            face = Font:getFace("cfont", 22),
            fgcolor = Blitbuffer.COLOR_BLACK,
        }
        finally(function() tw:free() end)

        local size = tw:getSize()
        local bb = Blitbuffer.new(size.w + pad * 2, size.h + pad * 2)
        finally(function() bb:free() end)
        bb:fill(Blitbuffer.COLOR_WHITE)
        tw:paintTo(bb, pad, pad)

        local min_y, max_y
        for y = 0, bb:getHeight() - 1 do
            for x = 0, bb:getWidth() - 1 do
                local px = bb:getPixel(x, y)
                if px and px:getR() < 200 then
                    if not min_y or y < min_y then min_y = y end
                    if not max_y or y > max_y then max_y = y end
                end
            end
        end

        assert.truthy(min_y and max_y, "TextWidget must render visible ink")
        assert.is_true(min_y >= pad,
            string.format("ink overflowed top edge: min_y=%d pad=%d", min_y, pad))
        assert.is_true(max_y <= pad + size.h - 1,
            string.format("ink overflowed bottom edge: max_y=%d limit=%d", max_y, pad + size.h - 1))

        local ink_center = (min_y + max_y) / 2
        local widget_center = pad + (size.h - 1) / 2
        assert.is_true(math.abs(ink_center - widget_center) <= size.h * 0.25,
            string.format("ink is vertically off-center: ink=%.1f widget=%.1f height=%d",
                ink_center, widget_center, size.h))
    end)

    it("separates adjacent horizontal lines cleanly in CRE layout", function()
        local path = os.tmpname()
        os.remove(path)
        path = path .. ".xhtml"
        finally(function() os.remove(path) end)

        local f = assert(io.open(path, "wb"))
        f:write([[<?xml version="1.0" encoding="UTF-8"?>
<html xmlns="http://www.w3.org/1999/xhtml"><head><style>
html, body { margin: 0; padding: 0; }
body { font-family: "Noto Sans CJK TC"; font-size: 26px; }
p { margin: 0; }
</style></head><body><p>繁體中文 gjpqy ㄅㄆㄇ。</p><p>第二行測試 ÁÉÍÓÚ。</p></body></html>]])
        f:close()

        local reader = ReaderUI:new{ dimen = Screen:getSize(), document = Registry:openDocument(path) }
        local closed = false
        local function close()
            if closed then return end
            closed = true
            reader:onClose()
            UIManager:quit()
            UIManager._exit_code = nil
        end
        finally(close)

        UIManager:show(reader)
        fastforward_ui_events()

        local doc = reader.document
        local function find_box(target)
            local hits = doc:findAllText(target, false, 0, 10, false)
            assert.truthy(hits and hits[1], "missing text: " .. target)
            local y, x = doc:getScreenPositionFromXPointer(hits[1].start)
            local word = doc:getWordFromPosition({ x = x + 2, y = y + 2 })
            assert.truthy(word and word.sbox, "missing word box for: " .. target)
            return word.sbox
        end

        local box1 = find_box("繁體")
        local box2 = find_box("第二")
        assert.is_true(box2.y >= box1.y + box1.h - 1,
            string.format("adjacent line boxes overlapped: line1=(y=%d,h=%d) line2=(y=%d,h=%d)",
                box1.y, box1.h, box2.y, box2.h))

        local bb = Screen.bb
        local y_start = math.max(0, box1.y)
        local y_end = math.min(Screen:getHeight() - 1, box2.y + box2.h)
        local row_has_ink = {}
        for y = y_start, y_end do
            local dark = 0
            for x = 0, Screen:getWidth() - 1 do
                local px = bb:getPixel(x, y)
                if px and px:getR() < 200 then
                    dark = dark + 1
                end
            end
            row_has_ink[y] = dark > 0
        end

        local seen_first, gap_row, seen_second = false, false, false
        for y = y_start, y_end do
            if not seen_first then
                if row_has_ink[y] then seen_first = true end
            elseif not gap_row then
                if not row_has_ink[y] then gap_row = true end
            else
                if row_has_ink[y] then
                    seen_second = true
                    break
                end
            end
        end
        assert.is_true(seen_first and gap_row and seen_second,
            string.format("expected clear whitespace row between lines (first=%s gap=%s second=%s)",
                tostring(seen_first), tostring(gap_row), tostring(seen_second)))
    end)
end)
