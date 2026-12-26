-- 統一卡片式瀏覽視圖：搜尋結果篩選與載入更多 + OPDS 多層書架導覽（含返回堆疊）
local StringUtil = require("kaijuan.util.stringutil")
local Book = require("kaijuan.api.book")
local Sources = require("kaijuan.api.sources")
local Settings = require("kaijuan.settings.settings")
local BookDialog = require("kaijuan.ui.bookdialog")
local UIKit = require("kaijuan.ui.uikit")

local BrowserView = {}

-- 純資料輔助：依書源篩選搜尋結果，並回傳可顯示的書源分頁標籤
function BrowserView.filterResultItems(result, source_filter)
    result = result or {}
    local active = source_filter or "all"
    local counts = {}
    local source_order = {}

    local function recordSource(sid)
        sid = sid or "unknown"
        if not counts[sid] then
            counts[sid] = 0
            table.insert(source_order, sid)
        end
        counts[sid] = counts[sid] + 1
    end

    local all_folders = result.folders or {}
    local all_books = result.books or {}
    local items = {}

    for __, folder in ipairs(all_folders) do
        local sid = folder.source_id or "unknown"
        recordSource(sid)
        if active == "all" or active == sid then
            table.insert(items, { kind = "folder", data = folder, source_id = sid })
        end
    end

    for __, book in ipairs(all_books) do
        local sid = book.source or "unknown"
        recordSource(sid)
        if active == "all" or active == sid then
            table.insert(items, { kind = "book", data = book, source_id = sid })
        end
    end

    local total_count = #all_folders + #all_books
    local source_tabs = {
        { id = "all", label = string.format("全部 (%d)", total_count), count = total_count },
    }
    for __, sid in ipairs(source_order) do
        local src = Sources.get(sid)
        local info = UIKit.getSourceInfo(sid, src)
        table.insert(source_tabs, {
            id = sid,
            label = string.format("%s (%d)", info.short_name, counts[sid]),
            count = counts[sid],
        })
    end

    return items, source_tabs
end

-- 純資料輔助：合併「載入更多」結果並去重
function BrowserView.mergeMoreResults(current_result, more_result)
    current_result = current_result or {}
    more_result = more_result or {}

    local books = {}
    local folders = {}
    local errors = {}
    local seen_books = {}
    local seen_folders = {}

    local function addFolder(folder)
        local sid = folder.source_id or "unknown"
        local key = sid .. ":" .. tostring(folder.url or folder.id or folder.title)
        if not seen_folders[key] then
            seen_folders[key] = true
            table.insert(folders, folder)
            return true
        end
        return false
    end

    local function addBook(book)
        local sid = book.source or "unknown"
        local key = sid .. ":" .. tostring(book.id or book.title)
        if not seen_books[key] then
            seen_books[key] = true
            table.insert(books, book)
            return true
        end
        return false
    end

    for __, folder in ipairs(current_result.folders or {}) do
        addFolder(folder)
    end
    for __, book in ipairs(current_result.books or {}) do
        addBook(book)
    end
    for __, e in ipairs(current_result.errors or {}) do
        table.insert(errors, e)
    end

    local added_count = 0
    for __, folder in ipairs(more_result.folders or {}) do
        if addFolder(folder) then
            added_count = added_count + 1
        end
    end
    for __, book in ipairs(more_result.books or {}) do
        if addBook(book) then
            added_count = added_count + 1
        end
    end
    for __, e in ipairs(more_result.errors or {}) do
        table.insert(errors, e)
    end

    return {
        books = books,
        folders = folders,
        errors = errors,
        queries = current_result.queries,
        next_pages = more_result.next_pages or {},
    },
        added_count
end

local function buildFolderCard(deps, width, folder, show_parent, on_open)
    local sc = deps.sc
    local desc_text = StringUtil.assertValidString(folder.summary)
            and StringUtil.shorten(folder.summary, 42)
        or "分類目錄 · 點此瀏覽內容"
    return UIKit.createActionCard(deps, {
        width = width,
        btn_text = "開啟",
        btn_primary = false,
        show_parent = show_parent,
        on_button = on_open,
        on_tap = on_open,
        build_left = function(left_w)
            return deps.VerticalGroup:new {
                align = "left",
                deps.TextWidget:new {
                    text = "📁 " .. (folder.title or "未命名目錄"),
                    face = deps.getFace(20, true),
                    bold = true,
                    fgcolor = deps.Blitbuffer.COLOR_BLACK,
                    max_width = left_w,
                },
                deps.VerticalSpan:new { width = sc(2) },
                deps.TextWidget:new {
                    text = desc_text,
                    face = deps.getFace(16, false),
                    fgcolor = deps.Blitbuffer.COLOR_BLACK,
                    max_width = left_w,
                },
            }
        end,
    })
end

local function buildBookCard(deps, width, book, show_parent, on_open_detail, on_quick_download)
    local sc = deps.sc
    local source = Sources.get(book.source)
    local source_info = UIKit.getSourceInfo(book.source, source)
    local subtitle = UIKit.formatBookSubtitle(book, source_info)
    local meta = UIKit.formatBookMeta(book)
    local existing_path = (not book.is_indirect) and Book.existingPath(book, Settings:getDownloadDir()) or nil
    if existing_path then
        meta = "✓ 已下載 · " .. meta
    end

    local is_indirect = book.is_indirect == true
    local btn_text = is_indirect and "查看" or (existing_path and "閱讀" or "下載")
    local btn_primary = (not is_indirect) and (not existing_path)
    local btn_cb
    if is_indirect then
        btn_cb = on_open_detail
    elseif existing_path then
        btn_cb = function()
            if type(show_parent) == "table" and show_parent.on_open_book then
                show_parent.on_open_book(existing_path)
            else
                on_open_detail()
            end
        end
    else
        btn_cb = on_quick_download
    end

    return UIKit.createActionCard(deps, {
        width = width,
        btn_text = btn_text,
        btn_primary = btn_primary,
        show_parent = show_parent,
        on_button = btn_cb,
        on_tap = on_open_detail,
        build_left = function(left_w)
            return deps.VerticalGroup:new {
                align = "left",
                deps.TextWidget:new {
                    text = book.display_title or book.title or "未命名書籍",
                    face = deps.getFace(20, true),
                    bold = true,
                    fgcolor = deps.Blitbuffer.COLOR_BLACK,
                    max_width = left_w,
                },
                deps.VerticalSpan:new { width = sc(2) },
                deps.TextWidget:new {
                    text = subtitle,
                    face = deps.getFace(17, false),
                    fgcolor = deps.Blitbuffer.COLOR_BLACK,
                    max_width = left_w,
                },
                deps.VerticalSpan:new { width = sc(2) },
                deps.TextWidget:new {
                    text = meta,
                    face = deps.getFace(16, true),
                    bold = true,
                    fgcolor = deps.Blitbuffer.COLOR_BLACK,
                    max_width = left_w,
                },
            }
        end,
    })
end

-- 取樣最多一張目錄卡與一張書籍卡的實際渲染高度（加 2px 安全邊距），確保每頁排滿且絕不裁切
local function measureSampleCardHeight(deps, content_w, items, show_parent)
    local sample_folder = nil
    local sample_book = nil
    for __, entry in ipairs(items or {}) do
        if entry.kind == "folder" and not sample_folder then
            sample_folder = entry.data
        elseif entry.kind == "book" and not sample_book then
            sample_book = entry.data
        end
        if sample_folder and sample_book then
            break
        end
    end

    local max_h = 0
    local noop = function() end
    if sample_folder then
        local card = buildFolderCard(deps, content_w, sample_folder, show_parent, noop)
        local sz = card and card.getSize and card:getSize()
        if sz and tonumber(sz.h) and sz.h > max_h then
            max_h = sz.h
        end
    end
    if sample_book then
        local card = buildBookCard(deps, content_w, sample_book, show_parent, noop, noop)
        local sz = card and card.getSize and card:getSize()
        if sz and tonumber(sz.h) and sz.h > max_h then
            max_h = sz.h
        end
    end
    if max_h <= 0 then
        return deps.sc(100)
    end
    return max_h + deps.sc(2)
end

local function buildResultsViewClass(deps)
    local View = UIKit.createScreenClass(deps, {
        paginated = true,
        defaults = {
            title = "搜尋結果",
            result = nil,
            source_filter = "all",
            page = 1,
            on_open_book = nil,
            on_downloaded = nil,
            on_browse_folder = nil,
            on_load_more = nil,
            on_new_search = nil,
        },
    })

    function View:onInit()
        self.result = self.result or { books = {}, folders = {}, errors = {}, next_pages = {} }
    end

    function View:hasMore()
        return self.result
            and self.result.next_pages
            and next(self.result.next_pages) ~= nil
            and type(self.on_load_more) == "function"
    end

    function View:loadMore()
        if not self:hasMore() then
            return
        end
        local handled = false
        local function applyMore(more)
            if handled or type(more) ~= "table" then
                return
            end
            handled = true
            local merged, added_count = BrowserView.mergeMoreResults(self.result, more)
            self.result = merged
            if added_count > 0 then
                self.page = self.page + 1
            end
            self:refresh()
        end
        local sync_more = self.on_load_more(self.result.next_pages, applyMore)
        if type(sync_more) == "table" then
            applyMore(sync_more)
        end
    end

    function View:showErrorDetails()
        local lines = {}
        for __, e in ipairs((self.result and self.result.errors) or {}) do
            table.insert(
                lines,
                string.format("• %s：%s", tostring(e.name or e.source_id), UIKit.friendlyError(e.error))
            )
        end
        deps.UIManager:show(deps.InfoMessage:new {
            text = "以下書源暫時無法連線：\n\n" .. table.concat(lines, "\n"),
        })
    end

    function View:buildLayout()
        local sc = deps.sc
        local sw = deps.Device.screen:getWidth()
        local sh = deps.Device.screen:getHeight()
        self.dimen = deps.Geom:new { w = sw, h = sh }

        local side_pad = sc(16)
        local content_w = sw - (side_pad * 2)

        local items, source_tabs = BrowserView.filterResultItems(self.result, self.source_filter)
        -- 若篩選後只剩單一書源結果不存在，退回全部
        local filter_valid = (self.source_filter == "all")
        for __, st in ipairs(source_tabs) do
            if st.id == self.source_filter then
                filter_valid = true
                break
            end
        end
        if not filter_valid then
            self.source_filter = "all"
            items, source_tabs = BrowserView.filterResultItems(self.result, "all")
        end

        local total_all = #(self.result.folders or {}) + #(self.result.books or {})
        local subtitle = (self.source_filter == "all")
                and string.format("共 %d 筆結果", total_all)
            or string.format("目前篩選 %d 筆（全部 %d 筆）", #items, total_all)

        local right_btns = {}
        if type(self.on_new_search) == "function" then
            table.insert(right_btns, {
                text = "重搜",
                width = sc(76),
                callback = function()
                    deps.UIManager:close(self)
                    self.on_new_search()
                end,
            })
        else
            table.insert(right_btns, {
                text = "關閉",
                width = sc(76),
                callback = function()
                    self:onClose()
                end,
            })
        end

        local header_block = UIKit.createHeader(deps, {
            content_w = content_w,
            title = self.title,
            subtitle = subtitle,
            show_parent = self,
            left_button = {
                text = "← 返回",
                width = sc(96),
                callback = function()
                    self:onClose()
                end,
            },
            right_buttons = right_btns,
        })

        -- 若有 2 個以上書源回傳結果，顯示書源篩選列
        local filter_bar = nil
        local filter_h = 0
        if #source_tabs > 2 then
            local show_tabs = {}
            for i = 1, math.min(#source_tabs, 4) do
                table.insert(show_tabs, { key = source_tabs[i].id, label = source_tabs[i].label })
            end
            filter_bar = UIKit.createSegmentedBar(deps, {
                items = show_tabs,
                active_key = self.source_filter,
                content_w = content_w,
                gap = sc(6),
                height = sc(38),
                font_size = 17,
                min_font_size = 14,
                show_parent = self,
                on_select = function(chosen_id)
                    if self.source_filter ~= chosen_id then
                        self.source_filter = chosen_id
                        self.page = 1
                        self:refresh()
                    end
                end,
            })
            filter_h = filter_bar:getSize().h + sc(8)
        end

        -- 若有部分書源連線失敗，顯示可點擊的提示橫幅
        local err_bar = nil
        local err_h = 0
        local errs = (self.result and self.result.errors) or {}
        if #errs > 0 then
            local banner_btn = UIKit.createButton(deps, {
                text = string.format("⚠ %d 個書源暫時無法連線（點此查看詳情）", #errs),
                width = content_w,
                height = sc(38),
                text_font_size = 16,
                min_font_size = 14,
                bold = false,
                bordersize = sc(1),
                border_color = deps.Blitbuffer.COLOR_DARK_GRAY,
                show_parent = self,
                callback = function()
                    self:showErrorDetails()
                end,
            })
            err_bar = banner_btn
            err_h = err_bar:getSize().h + sc(8)
        end

        local footer_h = UIKit.measureFooterHeight(deps, content_w)
        local top_used_h = header_block:getSize().h + sc(8) + filter_h + err_h
        local body_h = math.max(sc(180), sh - top_used_h - footer_h - sc(10))

        local card_gap = sc(8)
        local per_page = 1
        if #items > 0 then
            local sample_h = measureSampleCardHeight(deps, content_w, items, self)
            per_page = UIKit.computePerPage(body_h, sample_h, card_gap)
        end
        self.per_page = per_page

        local paged = UIKit.paginate(items, self.page, per_page)
        self.page = paged.page
        self.total_pages = paged.total_pages

        local cards_col = deps.VerticalGroup:new { align = "center" }
        if #paged.items == 0 then
            cards_col = UIKit.createEmptyStateCard(deps, {
                content_w = content_w,
                title = "找不到符合的書籍",
                body = "試試看換個較短的書名或作者關鍵字，或到「設定」確認已開啟想要的書源。",
                top_span = sc(24),
                padding = sc(24),
                show_parent = self,
                button = (type(self.on_new_search) == "function") and {
                    text = "重新搜尋",
                    width = sc(180),
                    height = sc(46),
                    callback = function()
                        deps.UIManager:close(self)
                        self.on_new_search()
                    end,
                } or nil,
            })
        else
            for idx, entry in ipairs(paged.items) do
                local card
                if entry.kind == "folder" then
                    local folder = entry.data
                    card = buildFolderCard(deps, content_w, folder, self, function()
                        if type(self.on_browse_folder) == "function" then
                            self.on_browse_folder(folder)
                        end
                    end)
                else
                    local book = entry.data
                    local refresh_cb = function(path)
                        if type(self.on_downloaded) == "function" then
                            self.on_downloaded(path)
                        end
                        self:refresh()
                    end
                    card = buildBookCard(deps, content_w, book, self, function()
                        BookDialog.show(book, self.on_open_book, refresh_cb)
                    end, function()
                        BookDialog.downloadBook(book, self.on_open_book, refresh_cb)
                    end)
                end
                table.insert(cards_col, card)
                if idx < #paged.items then
                    table.insert(cards_col, deps.VerticalSpan:new { width = card_gap })
                end
            end
        end

        local can_load_more = (self.page >= self.total_pages) and self:hasMore()
        local footer = UIKit.createFooterPagination(deps, {
            content_w = content_w,
            page = self.page,
            total_pages = self.total_pages,
            right_text = can_load_more and "載入更多" or "下一頁",
            right_primary = can_load_more,
            right_enabled = can_load_more or (self.page < self.total_pages),
            show_parent = self,
            on_prev = function()
                self:onPrevPage()
            end,
            on_next = function()
                if can_load_more then
                    self:loadMore()
                else
                    self:onNextPage()
                end
            end,
        })

        local main_items = {
            align = "center",
            header_block,
            deps.VerticalSpan:new { width = sc(8) },
        }
        if filter_bar then
            table.insert(main_items, filter_bar)
            table.insert(main_items, deps.VerticalSpan:new { width = sc(8) })
        end
        if err_bar then
            table.insert(main_items, err_bar)
            table.insert(main_items, deps.VerticalSpan:new { width = sc(8) })
        end
        table.insert(main_items, cards_col)

        self[1] = UIKit.createFullScreenScaffold(deps, sw, sh, side_pad, deps.VerticalGroup:new(main_items), footer)
    end

    return View
end

-- 顯示多書源搜尋結果
function BrowserView.showSearchResults(title, result, on_open_book, on_browse_folder, on_load_more, opts)
    opts = opts or {}
    local deps = UIKit.loadDeps()
    local View = buildResultsViewClass(deps)
    local view = View:new {
        title = title or "搜尋結果",
        result = result,
        on_open_book = on_open_book,
        on_downloaded = opts.on_downloaded,
        on_browse_folder = on_browse_folder,
        on_load_more = on_load_more,
        on_new_search = opts.on_new_search,
    }
    deps.UIManager:show(view)
    return view
end

local function buildShelfViewClass(deps)
    local View = UIKit.createScreenClass(deps, {
        paginated = true,
        defaults = {
            source = nil,
            current = nil,
            stack = nil,
            page = 1,
            on_open_book = nil,
            on_downloaded = nil,
        },
        on_close = function(self)
            return self:goBackOrClose()
        end,
    })

    function View:onInit()
        self.stack = self.stack or {}
    end

    function View:openFolder(folder)
        local need_online = true
        if self.source and type(self.source.needsOnline) == "function" then
            need_online = self.source:needsOnline(folder.url)
        end
        UIKit.runAsyncTask(deps, {
            message = "正在載入書架目錄…",
            require_online = need_online,
            work = function()
                return self.source:browse(folder.url)
            end,
            on_done = function(completed, data, err)
                if not completed then
                    return
                end
                if not data then
                    deps.UIManager:show(deps.InfoMessage:new {
                        text = "載入目錄失敗：\n" .. UIKit.friendlyError(err),
                    })
                    return
                end
                table.insert(self.stack, {
                    url = self.current.url,
                    title = self.current.title,
                    data = self.current.data,
                    page = self.page,
                })
                self.current = {
                    url = folder.url,
                    title = data.title or folder.title or self.source.NAME,
                    data = data,
                }
                self.page = 1
                self:refresh()
            end,
        })
    end

    function View:goBackOrClose()
        if self.stack and #self.stack > 0 then
            local prev = table.remove(self.stack)
            self.current = {
                url = prev.url,
                title = prev.title,
                data = prev.data,
            }
            self.page = prev.page or 1
            self:refresh()
            return true
        end
        deps.UIManager:close(self)
        return true
    end

    function View:loadMore()
        local data = self.current and self.current.data
        if not (data and data.next_url) then
            return
        end
        UIKit.runAsyncTask(deps, {
            message = "正在載入更多書籍…",
            work = function()
                return self.source:browse(data.next_url)
            end,
            on_done = function(completed, more, err)
                if not completed then
                    return
                end
                if not more then
                    deps.UIManager:show(deps.InfoMessage:new {
                        text = "載入更多失敗：\n" .. UIKit.friendlyError(err),
                    })
                    return
                end
                local merged, added_count = BrowserView.mergeMoreResults({
                    folders = data.folders or {},
                    books = data.books or {},
                }, {
                    folders = more.folders or {},
                    books = more.books or {},
                })
                self.current.data = {
                    title = data.title,
                    folders = merged.folders,
                    books = merged.books,
                    next_url = more.next_url,
                }
                if added_count > 0 then
                    self.page = self.page + 1
                end
                self:refresh()
            end,
        })
    end

    function View:buildLayout()
        local sc = deps.sc
        local sw = deps.Device.screen:getWidth()
        local sh = deps.Device.screen:getHeight()
        self.dimen = deps.Geom:new { w = sw, h = sh }

        local side_pad = sc(16)
        local content_w = sw - (side_pad * 2)
        local data = (self.current and self.current.data) or { folders = {}, books = {} }

        local items = {}
        for __, folder in ipairs(data.folders or {}) do
            table.insert(items, { kind = "folder", data = folder })
        end
        for __, book in ipairs(data.books or {}) do
            table.insert(items, { kind = "book", data = book })
        end

        local depth = #(self.stack or {})
        local subtitle = (depth > 0)
                and string.format("第 %d 層 · %d 個項目", depth + 1, #items)
            or string.format("%d 個項目", #items)

        local header_block = UIKit.createHeader(deps, {
            content_w = content_w,
            title = (self.current and self.current.title) or (self.source and self.source.NAME) or "書架",
            subtitle = subtitle,
            show_parent = self,
            left_button = {
                text = (depth > 0) and "← 上一層" or "← 返回",
                width = (depth > 0) and sc(108) or sc(96),
                callback = function()
                    self:goBackOrClose()
                end,
            },
            right_buttons = {
                {
                    text = "關閉",
                    width = sc(76),
                    callback = function()
                        deps.UIManager:close(self)
                    end,
                },
            },
        })

        local footer_h = UIKit.measureFooterHeight(deps, content_w)
        local body_h = math.max(sc(180), sh - header_block:getSize().h - sc(8) - footer_h - sc(10))
        local card_gap = sc(8)
        local per_page = 1
        if #items > 0 then
            local sample_h = measureSampleCardHeight(deps, content_w, items, self)
            per_page = UIKit.computePerPage(body_h, sample_h, card_gap)
        end
        self.per_page = per_page

        local paged = UIKit.paginate(items, self.page, per_page)
        self.page = paged.page
        self.total_pages = paged.total_pages

        local cards_col = deps.VerticalGroup:new { align = "center" }
        if #paged.items == 0 then
            cards_col = UIKit.createEmptyStateCard(deps, {
                content_w = content_w,
                title = "此目錄目前沒有內容",
                body = "你可以返回上一層瀏覽其他分類或書架。",
                top_span = sc(24),
                padding = sc(24),
            })
        else
            for idx, entry in ipairs(paged.items) do
                local card
                if entry.kind == "folder" then
                    local folder = entry.data
                    card = buildFolderCard(deps, content_w, folder, self, function()
                        self:openFolder(folder)
                    end)
                else
                    local book = entry.data
                    local refresh_cb = function(path)
                        if type(self.on_downloaded) == "function" then
                            self.on_downloaded(path)
                        end
                        self:refresh()
                    end
                    card = buildBookCard(deps, content_w, book, self, function()
                        BookDialog.show(book, self.on_open_book, refresh_cb)
                    end, function()
                        BookDialog.downloadBook(book, self.on_open_book, refresh_cb)
                    end)
                end
                table.insert(cards_col, card)
                if idx < #paged.items then
                    table.insert(cards_col, deps.VerticalSpan:new { width = card_gap })
                end
            end
        end

        local can_load_more = (self.page >= self.total_pages) and (data.next_url ~= nil)
        local footer = UIKit.createFooterPagination(deps, {
            content_w = content_w,
            page = self.page,
            total_pages = self.total_pages,
            right_text = can_load_more and "載入更多" or "下一頁",
            right_primary = can_load_more,
            right_enabled = can_load_more or (self.page < self.total_pages),
            show_parent = self,
            on_prev = function()
                self:onPrevPage()
            end,
            on_next = function()
                if can_load_more then
                    self:loadMore()
                else
                    self:onNextPage()
                end
            end,
        })

        local main_col = deps.VerticalGroup:new {
            align = "center",
            header_block,
            deps.VerticalSpan:new { width = sc(8) },
            cards_col,
        }

        self[1] = UIKit.createFullScreenScaffold(deps, sw, sh, side_pad, main_col, footer)
    end

    return View
end

-- 瀏覽單一支援 browse() 的書源（OPDS 多層資料夾堆疊）
function BrowserView.browseSource(source, initial_url, on_open_book, opts)
    opts = opts or {}
    local deps = UIKit.loadDeps()
    local need_online = true
    if source and type(source.needsOnline) == "function" then
        need_online = source:needsOnline(initial_url)
    end
    return UIKit.runAsyncTask(deps, {
        message = "正在載入書架目錄…",
        require_online = need_online,
        work = function()
            return source:browse(initial_url)
        end,
        on_done = function(completed, data, err)
            if not completed then
                return nil
            end
            if not data then
                deps.UIManager:show(deps.InfoMessage:new {
                    text = "載入目錄失敗：\n" .. UIKit.friendlyError(err),
                })
                return nil
            end
            local View = buildShelfViewClass(deps)
            local view = View:new {
                source = source,
                current = {
                    url = initial_url,
                    title = data.title or source.NAME,
                    data = data,
                },
                stack = {},
                page = 1,
                on_open_book = on_open_book,
                on_downloaded = opts.on_downloaded,
            }
            deps.UIManager:show(view)
            return view
        end,
    })
end

BrowserView._buildResultsViewClass = buildResultsViewClass
BrowserView._buildShelfViewClass = buildShelfViewClass

return BrowserView
