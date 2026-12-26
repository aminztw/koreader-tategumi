-- 新手使用指南：4 頁、每頁 3 張大字高對比卡片（免捲動，支援左右滑動與翻頁鍵）
local UIKit = require("kaijuan.ui.uikit")

local GuideView = {}

function GuideView.getPages()
    return {
        {
            key = "steps",
            tab = "3步驟",
            subtitle = "跟著做 3 步，馬上找書來看",
            cards = {
                {
                    title = "① 搜尋或逛書架",
                    body = "在「找書」輸入書名或作者，或直接點下方推薦書名試搜；"
                        .. "也可以切換到「逛書架」免搜尋直接挑書。",
                },
                {
                    title = "② 點書看介紹並下載",
                    body = "點書籍卡片查看作者、來源與檔案格式，或直接點右側「下載」按鈕，系統會自動檢查檔案是否完整。",
                },
                {
                    title = "③ 一鍵立即閱讀",
                    body = "下載完成後會跳出提示，點「立即閱讀」就能馬上打開看書；"
                        .. "點「繼續找書」則可以繼續逛更多書籍。",
                },
            },
        },
        {
            key = "sources",
            tab = "找書來源",
            subtitle = "內建 4 大免費合法中文書源",
            cards = {
                {
                    title = "寶島書庫",
                    body = "台灣精選創用 CC 與公開授權繁體中文電子書，可依分類直接逛書架。",
                },
                {
                    title = "維基文庫",
                    body = "免費古典名著、詩詞與史書，下載時即時打包乾淨 EPUB 3。",
                },
                {
                    title = "古騰堡中文書庫 & 公開數位圖書館",
                    body = "國際免費公領域中文館藏與海量免借閱中文掃描／電子文本。",
                },
            },
        },
        {
            key = "libraries",
            tab = "私人書庫",
            subtitle = "把家裡的書庫也加進來（OPDS）",
            cards = {
                {
                    title = "什麼是 OPDS 書庫？",
                    body = "如果你平常有用 Calibre、Calibre-Web、Kavita 或 Komga 整理電子書，"
                        .. "就能直接連線過來逛與下載。",
                },
                {
                    title = "如何新增書庫？",
                    body = "切到首頁「我的書庫」，點「＋ 新增私人書庫」並填入網址（例如 "
                        .. "http://192.168.1.10:8080/opds），系統會自動探測目錄。",
                },
                {
                    title = "需要帳號密碼嗎？",
                    body = "公開書庫留空即可；若書庫有設定登入保護再填寫帳號與密碼，"
                        .. "中文書城會安全地傳遞驗證資訊。",
                },
            },
        },
        {
            key = "tips",
            tab = "小提醒",
            subtitle = "讓找書更順手的實用小技巧",
            cards = {
                {
                    title = "繁簡雙向自動查詢",
                    body = "預設開啟繁簡雙向搜尋：輸入「紅樓夢」或「红楼梦」都會同時查詢兩邊書名並自動合併去重。",
                },
                {
                    title = "維基文庫需要稍等一下",
                    body = "維基文庫會在你按下下載時即時匯出電子書，長篇或卷數多的作品可能需要 10～60 秒，請耐心等待。",
                },
                {
                    title = "調整偏好格式與存檔位置",
                    body = "點首頁右上角「設定」，可以切換偏好字體、電子書格式（推薦 EPUB）、"
                        .. "啟用書源與下載儲存資料夾。",
                },
            },
        },
    }
end

local function buildGuideViewClass(deps)
    local View = UIKit.createScreenClass(deps, {
        paginated = true,
        defaults = { page = 1 },
    })

    function View:onInit()
        self.pages = GuideView.getPages()
        self.total_pages = #self.pages
    end

    function View:buildLayout()
        local sc = deps.sc
        local sw = deps.Device.screen:getWidth()
        local sh = deps.Device.screen:getHeight()
        self.dimen = deps.Geom:new { w = sw, h = sh }

        local side_pad = sc(16)
        local content_w = sw - (side_pad * 2)
        self.pages = self.pages or GuideView.getPages()
        self.total_pages = math.max(1, #self.pages)
        if self.page < 1 then
            self.page = 1
        elseif self.page > self.total_pages then
            self.page = self.total_pages
        end
        local cur = self.pages[self.page]

        local header_block = UIKit.createHeader(deps, {
            content_w = content_w,
            title = "新手使用指南",
            subtitle = cur.subtitle,
            show_parent = self,
            right_buttons = {
                {
                    text = "關閉",
                    width = sc(76),
                    callback = function()
                        self:onClose()
                    end,
                },
            },
        })

        local tab_items = {}
        for i, p in ipairs(self.pages) do
            table.insert(tab_items, { key = i, label = p.tab })
        end
        local tab_bar = UIKit.createSegmentedBar(deps, {
            items = tab_items,
            active_key = self.page,
            content_w = content_w,
            gap = sc(6),
            height = sc(40),
            font_size = 18,
            min_font_size = 15,
            show_parent = self,
            on_select = function(target_page)
                if self.page ~= target_page then
                    self.page = target_page
                    self:refresh()
                end
            end,
        })

        local card_gap = sc(10)
        local card_pad_h = sc(14)
        local card_pad_v = sc(12)
        local card_inner_w = content_w - (card_pad_h * 2) - sc(2)
        local cards_col = deps.VerticalGroup:new { align = "center" }
        for i, c in ipairs(cur.cards or {}) do
            local card = UIKit.createCardFrame(
                deps,
                content_w,
                deps.VerticalGroup:new {
                    align = "left",
                    deps.TextWidget:new {
                        text = c.title or "",
                        face = deps.getFace(20, true),
                        bold = true,
                        fgcolor = deps.Blitbuffer.COLOR_BLACK,
                        max_width = card_inner_w,
                    },
                    deps.VerticalSpan:new { width = sc(6) },
                    deps.TextBoxWidget:new {
                        text = c.body or "",
                        face = deps.getFace(18, false),
                        fgcolor = deps.Blitbuffer.COLOR_BLACK,
                        width = card_inner_w,
                        alignment = "left",
                    },
                },
                {
                    padding_left = card_pad_h,
                    padding_right = card_pad_h,
                    padding_top = card_pad_v,
                    padding_bottom = card_pad_v,
                }
            )
            table.insert(cards_col, card)
            if i < #cur.cards then
                table.insert(cards_col, deps.VerticalSpan:new { width = card_gap })
            end
        end

        local is_last = (self.page >= self.total_pages)
        local footer = UIKit.createFooterPagination(deps, {
            content_w = content_w,
            page = self.page,
            total_pages = self.total_pages,
            right_text = is_last and "完成" or "下一頁",
            right_primary = is_last,
            right_enabled = true,
            show_parent = self,
            on_prev = function()
                self:onPrevPage()
            end,
            on_next = function()
                if is_last then
                    self:onClose()
                else
                    self:onNextPage()
                end
            end,
        })

        local main_col = deps.VerticalGroup:new {
            align = "center",
            header_block,
            deps.VerticalSpan:new { width = sc(8) },
            tab_bar,
            deps.VerticalSpan:new { width = sc(12) },
            cards_col,
        }

        self[1] = UIKit.createFullScreenScaffold(deps, sw, sh, side_pad, main_col, footer)
    end

    return View
end

function GuideView.show()
    local deps = UIKit.loadDeps()
    local View = buildGuideViewClass(deps)
    local viewer = View:new()
    deps.UIManager:show(viewer)
    return viewer
end

GuideView._buildGuideViewClass = buildGuideViewClass

return GuideView
