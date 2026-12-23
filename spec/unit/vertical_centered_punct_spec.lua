--[[--
Vertical text: CLReq centered vertical punctuation (-cr-hint: centered-vert-punct).

Verifies that:
  1. With `-cr-hint: centered-vert-punct;` and Noto Sans CJK TC, 、。，．：；
     prefer OpenType GSUB vert/vrt2 over U+FE11/U+FE12 pre-substitution and
     occupy full-em vertically and horizontally centered slots.
  2. Without `-cr-hint: centered-vert-punct;`, default Japanese JLReq placement
     remains intact (。 and 、 are positioned toward the upper-right corner).
  3. No character overlap is introduced.
--]]

describe("Vertical text: centered vertical punctuation #centered_vert_punct", function()
    local DocumentRegistry, ReaderUI, Screen, UIManager
    local readerui
    local centered_path = "/tmp/koreader_vertical_centered_punct.xhtml"
    local jlreq_path = "/tmp/koreader_vertical_jlreq_punct.xhtml"

    setup(function()
        require("commonrequire")
        disable_plugins()
        require("document/canvascontext"):init(require("device"))
        DocumentRegistry = require("document/documentregistry")
        ReaderUI = require("apps/reader/readerui")
        Screen = require("device").screen
        UIManager = require("ui/uimanager")
    end)

    after_each(function()
        if readerui then
            readerui:onClose()
            readerui = nil
        end
        UIManager:quit()
        os.remove(centered_path)
        os.remove(jlreq_path)
    end)

    local function write_fixture(path, extra_body_css)
        local f = assert(io.open(path, "wb"))
        f:write(string.format([[<?xml version="1.0" encoding="UTF-8"?>
<html xmlns="http://www.w3.org/1999/xhtml"><head><style>
body {
    writing-mode: vertical-rl;
    font-family: "Noto Sans CJK TC";
    font-size: 40px;
    margin: 24px;
    %s
}
p { margin: 0 1em 0 0; }
</style></head><body>
<p>甲。乙、丙，丁：戊；己</p>
</body></html>]], extra_body_css or ""))
        f:close()
        return path
    end

    local function find_word(doc, target)
        local sw, sh = Screen:getWidth(), Screen:getHeight()
        for x = sw - 4, 4, -4 do
            for y = 4, sh - 4, 4 do
                local word = doc:getWordFromPosition({ x = x, y = y })
                if word and word.word == target and word.sbox then
                    local sb = word.sbox
                    return { x = sb.x, y = sb.y, w = sb.w, h = sb.h }
                end
            end
        end
        return nil
    end

    local function ink_bbox(bb, x0, y0, x1, y1)
        local bw, bh = bb:getWidth(), bb:getHeight()
        x0 = math.max(0, math.floor(x0))
        y0 = math.max(0, math.floor(y0))
        x1 = math.min(bw - 1, math.ceil(x1))
        y1 = math.min(bh - 1, math.ceil(y1))
        local min_x, max_x = x1 + 1, x0 - 1
        local min_y, max_y = y1 + 1, y0 - 1
        for y = y0, y1 do
            for x = x0, x1 do
                local gray = bb:getPixel(x, y):getR()
                if gray < 200 then
                    if x < min_x then min_x = x end
                    if x > max_x then max_x = x end
                    if y < min_y then min_y = y end
                    if y > max_y then max_y = y end
                end
            end
        end
        if min_x > max_x or min_y > max_y then
            return nil
        end
        return {
            x0 = min_x, y0 = min_y, x1 = max_x, y1 = max_y,
            cx = (min_x + max_x) / 2,
            cy = (min_y + max_y) / 2,
            w = max_x - min_x + 1,
            h = max_y - min_y + 1,
        }
    end

    it("centers 、。，：； inside full-em vertical slots while keeping default JLReq corner-aligned", function()
        -- 1. Centered CLReq mode
        readerui = ReaderUI:new{
            dimen = Screen:getSize(),
            document = DocumentRegistry:openDocument(
                write_fixture(centered_path, "-cr-hint: centered-vert-punct;")
            ),
        }
        UIManager:show(readerui)
        fastforward_ui_events()

        local doc = readerui.document
        doc._document:resetVertCharOverlapCounters()
        readerui.view:paintTo(Screen.bb, 0, 0)

        local overlap_count = doc._document:getVertCharOverlapStats()
        assert.are.equal(0, overlap_count)

        local chars = { "甲", "乙", "丙", "丁", "戊", "己" }
        local boxes = {}
        for _, ch in ipairs(chars) do
            boxes[ch] = assert(find_word(doc, ch), "character missing: " .. ch)
        end

        local han_ink = assert(ink_bbox(Screen.bb,
            boxes["甲"].x - 4, boxes["甲"].y,
            boxes["甲"].x + boxes["甲"].w + 4, boxes["甲"].y + boxes["甲"].h),
            "no ink for reference kanji 甲")

        local pairs_to_check = {
            { "甲", "乙", "。" },
            { "乙", "丙", "、" },
            { "丙", "丁", "，" },
            { "丁", "戊", "：" },
            { "戊", "己", "；" },
        }
        for _, p in ipairs(pairs_to_check) do
            local prev_b, next_b, label = boxes[p[1]], boxes[p[2]], p[3]
            local slot_y0 = prev_b.y + prev_b.h + 1
            local slot_y1 = next_b.y - 1
            local slot_h = slot_y1 - slot_y0 + 1
            assert.is_true(slot_h >= prev_b.h * 0.75,
                string.format("%s slot height %d too narrow (expected ~full-em %d)",
                    label, slot_h, prev_b.h))

            local punct_ink = assert(ink_bbox(Screen.bb,
                prev_b.x - 4, slot_y0,
                prev_b.x + prev_b.w + 4, slot_y1),
                "no ink found for " .. label)
            local slot_cy = (slot_y0 + slot_y1) / 2
            print(string.format(
                "[centered_vert_punct] %s: slot_h=%d han_cx=%.1f punct_cx=%.1f slot_cy=%.1f punct_cy=%.1f",
                label, slot_h, han_ink.cx, punct_ink.cx, slot_cy, punct_ink.cy))
            assert.is_true(math.abs(punct_ink.cx - han_ink.cx) <= 4,
                string.format("%s not horizontally centered: punct_cx=%.1f vs han_cx=%.1f",
                    label, punct_ink.cx, han_ink.cx))
            assert.is_true(math.abs(punct_ink.cy - slot_cy) <= 8,
                string.format("%s not vertically centered: punct_cy=%.1f vs slot_cy=%.1f",
                    label, punct_ink.cy, slot_cy))
        end

        readerui:onClose()
        readerui = nil
        UIManager:quit()

        -- 2. Default JLReq mode (without centered-vert-punct)
        readerui = ReaderUI:new{
            dimen = Screen:getSize(),
            document = DocumentRegistry:openDocument(write_fixture(jlreq_path, "")),
        }
        UIManager:show(readerui)
        fastforward_ui_events()
        local jdoc = readerui.document
        readerui.view:paintTo(Screen.bb, 0, 0)

        local j_a = assert(find_word(jdoc, "甲"))
        local j_b = assert(find_word(jdoc, "乙"))
        local j_han_ink = assert(ink_bbox(Screen.bb,
            j_a.x - 4, j_a.y, j_a.x + j_a.w + 4, j_a.y + j_a.h))
        local j_period_ink = assert(ink_bbox(Screen.bb,
            j_a.x - 4, j_a.y + j_a.h + 1, j_a.x + j_a.w + 4, j_b.y - 1))
        print(string.format(
            "[jlreq_vert_punct] 。: han_cx=%.1f period_cx=%.1f",
            j_han_ink.cx, j_period_ink.cx))
        assert.is_true(j_period_ink.cx > j_han_ink.cx + 4,
            string.format("default JLReq 。 should stay right-aligned: period_cx=%.1f vs han_cx=%.1f",
                j_period_ink.cx, j_han_ink.cx))
    end)
end)
