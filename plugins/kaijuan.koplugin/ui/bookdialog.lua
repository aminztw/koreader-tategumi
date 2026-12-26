-- 書籍詳情全螢幕視圖與下載流程：驗證檔案完整性後提供一鍵「立即閱讀」
local Book = require("kaijuan.api.book")
local Sources = require("kaijuan.api.sources")
local Settings = require("kaijuan.settings.settings")
local FileCheck = require("kaijuan.util.filecheck")
local Http = require("kaijuan.util.http")
local Progress = require("kaijuan.ui.progress")
local StringUtil = require("kaijuan.util.stringutil")
local UIKit = require("kaijuan.ui.uikit")

local BookDialog = {}

-- 執行書籍下載、驗證完整性，成功後彈出「立即閱讀 / 繼續找書」確認框
function BookDialog.downloadBook(book, on_open_book, on_downloaded)
    local deps = UIKit.loadDeps()
    local source = Sources.get(book.source)
    if not source then
        deps.UIManager:show(deps.InfoMessage:new {
            text = "找不到對應的書源：" .. tostring(book.source),
        })
        return nil, "找不到對應的書源"
    end

    local title = book.display_title or book.title or "書籍"
    local source_info = UIKit.getSourceInfo(book.source, source)
    local dl_message = string.format("正在下載《%s》…", title)
    if source_info.download_waiting_note then
        dl_message = dl_message .. "\n" .. source_info.download_waiting_note
    end

    local download_dir = Settings:getDownloadDir()
    local dest_path = Book.path(book, download_dir)
    local part_path = dest_path .. ".part"
    local pid_file = dest_path .. ".pid"
    local total_bytes = book.bytes or Book.parseSize(book.file_size)

    local ok_space, space_info = FileCheck.checkDownloadSpace(download_dir, total_bytes)
    if not ok_space and space_info then
        deps.UIManager:show(deps.InfoMessage:new {
            text = string.format(
                "下載資料夾剩餘空間不足，已取消下載。\n\n需要：約 %s\n剩餘：%s\n位置：%s",
                Progress.formatBytes(space_info.required_bytes),
                Progress.formatBytes(space_info.free_bytes),
                UIKit.shortenPath(download_dir, 40)
            ),
        })
        return nil, "剩餘空間不足"
    end

    return UIKit.runAsyncTask(deps, {
        message = dl_message,
        watch = {
            part_path = part_path,
            total_bytes = total_bytes,
        },
        on_cancel_cleanup = function()
            Http.killPidFile(pid_file)
            os.remove(part_path)
        end,
        work = function()
            local download_url, resolve_err, opts = source:resolveDownload(book)
            if not download_url then
                return nil, resolve_err
            end
            opts = opts or {}
            opts.file_type = opts.file_type or book.file_type
            opts.part_path = part_path
            opts.pid_file = pid_file
            return Http.download(download_url, Book.path(book, download_dir), opts)
        end,
        on_done = function(completed, saved_path, dl_err)
            if not completed then
                deps.UIManager:show(deps.InfoMessage:new {
                    text = "已取消下載。",
                    timeout = 2,
                })
                return nil, "已取消下載"
            end
            if not saved_path then
                local friendly = UIKit.friendlyError(dl_err)
                deps.UIManager:show(deps.InfoMessage:new {
                    text = "下載失敗：\n" .. friendly,
                })
                return nil, dl_err
            end
            Settings:addRecentDownload({
                title = title,
                authors = book.authors or "",
                path = saved_path,
                source = book.source or "",
                downloaded_at = os.time(),
            })
            if type(on_downloaded) == "function" then
                on_downloaded(saved_path)
            end
            deps.UIManager:show(deps.ConfirmBox:new {
                text = string.format(
                    "下載完成！\n\n《%s》已存入書櫃：\n%s",
                    title,
                    UIKit.shortenPath(saved_path, 48)
                ),
                ok_text = "立即閱讀",
                cancel_text = "繼續找書",
                ok_callback = function()
                    if type(on_open_book) == "function" then
                        on_open_book(saved_path)
                    end
                end,
            })
            return saved_path, nil
        end,
    })
end

local function buildBookDetailViewClass(deps)
    local View = UIKit.createScreenClass(deps, {
        paginated = false,
        defaults = {
            book = nil,
            on_open_book = nil,
            on_downloaded = nil,
            saved_path = nil,
        },
    })

    function View:startDownload()
        BookDialog.downloadBook(self.book, self.on_open_book, function(path)
            self.saved_path = path
            if type(self.on_downloaded) == "function" then
                self.on_downloaded(path)
            end
            self:refresh()
        end)
    end

    function View:buildLayout()
        local sc = deps.sc
        local sw = deps.Device.screen:getWidth()
        local sh = deps.Device.screen:getHeight()
        self.dimen = deps.Geom:new { w = sw, h = sh }

        local side_pad = sc(18)
        local content_w = sw - (side_pad * 2)
        local book = self.book or {}
        local source = Sources.get(book.source)
        local source_info = UIKit.getSourceInfo(book.source, source)

        local header_block = UIKit.createHeader(deps, {
            content_w = content_w,
            title = "書籍詳情",
            center_title = true,
            show_parent = self,
            left_button = {
                text = "← 返回",
                width = sc(96),
                callback = function()
                    self:onClose()
                end,
            },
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

        -- 書籍重點摘要卡（加粗黑框突顯主視覺）
        local card_pad = sc(14)
        local card_inner_w = content_w - (card_pad * 2) - sc(4)
        local meta_line = StringUtil.joinDetails(source_info.display_name, UIKit.formatBookMeta(book))
        local summary_card = UIKit.createCardFrame(
            deps,
            content_w,
            deps.VerticalGroup:new {
                align = "left",
                deps.TextBoxWidget:new {
                    text = book.display_title or book.title or "未命名書籍",
                    face = deps.getFace(23, true),
                    bold = true,
                    fgcolor = deps.Blitbuffer.COLOR_BLACK,
                    width = card_inner_w,
                    alignment = "left",
                },
                deps.VerticalSpan:new { width = sc(8) },
                deps.TextBoxWidget:new {
                    text = "作者：" .. (StringUtil.assertValidString(book.authors) and book.authors or "未知作者"),
                    face = deps.getFace(19, false),
                    fgcolor = deps.Blitbuffer.COLOR_BLACK,
                    width = card_inner_w,
                    alignment = "left",
                },
                deps.VerticalSpan:new { width = sc(6) },
                deps.TextBoxWidget:new {
                    text = meta_line,
                    face = deps.getFace(17, false),
                    fgcolor = deps.Blitbuffer.COLOR_BLACK,
                    width = card_inner_w,
                    alignment = "left",
                },
            },
            {
                padding = card_pad,
                bordersize = sc(2),
                color = deps.Blitbuffer.COLOR_BLACK,
            }
        )

        -- 底部全寬動作按鈕（避免文字被壓縮）
        local btn_items = { align = "center" }
        if book.is_indirect then
            table.insert(
                btn_items,
                UIKit.createButton(deps, {
                    text = "返回列表",
                    width = content_w,
                    height = sc(52),
                    text_font_size = 20,
                    min_font_size = 17,
                    primary = true,
                    show_parent = self,
                    callback = function()
                        self:onClose()
                    end,
                })
            )
        elseif self.saved_path then
            table.insert(
                btn_items,
                UIKit.createButton(deps, {
                    text = "立即閱讀",
                    width = content_w,
                    height = sc(52),
                    text_font_size = 20,
                    min_font_size = 17,
                    primary = true,
                    show_parent = self,
                    callback = function()
                        if type(self.on_open_book) == "function" then
                            self.on_open_book(self.saved_path)
                        end
                    end,
                })
            )
            table.insert(btn_items, deps.VerticalSpan:new { width = sc(10) })
            table.insert(
                btn_items,
                UIKit.createButton(deps, {
                    text = "重新下載",
                    width = content_w,
                    height = sc(48),
                    text_font_size = 19,
                    min_font_size = 16,
                    primary = false,
                    show_parent = self,
                    callback = function()
                        self:startDownload()
                    end,
                })
            )
        else
            local fmt_label = StringUtil.assertValidString(book.file_type) and book.file_type:upper() or "EPUB"
            local dl_label = "立即下載（" .. fmt_label .. "）"
            if StringUtil.assertValidString(book.file_size) then
                dl_label = string.format("立即下載（%s · %s）", fmt_label, book.file_size)
            end
            table.insert(
                btn_items,
                UIKit.createButton(deps, {
                    text = dl_label,
                    width = content_w,
                    height = sc(52),
                    text_font_size = 20,
                    min_font_size = 17,
                    primary = true,
                    show_parent = self,
                    callback = function()
                        self:startDownload()
                    end,
                })
            )
            table.insert(btn_items, deps.VerticalSpan:new { width = sc(10) })
            table.insert(
                btn_items,
                UIKit.createButton(deps, {
                    text = "返回列表",
                    width = content_w,
                    height = sc(48),
                    text_font_size = 19,
                    min_font_size = 16,
                    primary = false,
                    show_parent = self,
                    callback = function()
                        self:onClose()
                    end,
                })
            )
        end

        local bottom_area = deps.VerticalGroup:new {
            align = "center",
            deps.LineWidget:new {
                dimen = deps.Geom:new { w = content_w, h = sc(1) },
                background = deps.Blitbuffer.COLOR_DARK_GRAY,
            },
            deps.VerticalSpan:new { width = sc(10) },
            deps.VerticalGroup:new(btn_items),
            deps.VerticalSpan:new { width = sc(14) },
        }

        -- 簡介與下載提醒（超出可用高度時自動切換為 ScrollTextWidget）
        local desc_parts = {}
        if StringUtil.assertValidString(book.description) then
            table.insert(desc_parts, "書籍簡介\n" .. book.description)
        end
        if book.is_indirect then
            table.insert(
                desc_parts,
                "取得方式："
                    .. (book.indirect_title or "前往外部網頁取得")
                    .. "\n網址："
                    .. tostring(book.indirect_url or "")
                    .. "\n\n此書由外部平台提供，無法在閱讀器內直接下載；請於手機或電腦開啟上方網址取得書檔。"
            )
        else
            if StringUtil.assertValidString(source_info.download_tip) then
                table.insert(desc_parts, source_info.download_tip)
            end
            table.insert(desc_parts, "儲存資料夾：" .. UIKit.shortenPath(Settings:getDownloadDir(), 42))
            if self.saved_path then
                table.insert(desc_parts, "已下載至：" .. UIKit.shortenPath(self.saved_path, 42))
            end
        end
        local desc_text = table.concat(desc_parts, "\n\n")

        local top_section = deps.VerticalGroup:new {
            align = "center",
            header_block,
            deps.VerticalSpan:new { width = sc(14) },
            summary_card,
            deps.VerticalSpan:new { width = sc(14) },
        }

        local avail_desc_h = math.max(sc(100), sh - top_section:getSize().h - bottom_area:getSize().h - sc(16))
        local desc_box = deps.TextBoxWidget:new {
            text = desc_text,
            face = deps.getFace(19, false),
            fgcolor = deps.Blitbuffer.COLOR_BLACK,
            width = content_w,
            alignment = "left",
        }
        local desc_block = desc_box
        if desc_box:getSize().h > avail_desc_h and deps.ScrollTextWidget then
            desc_block = deps.ScrollTextWidget:new {
                text = desc_text,
                face = deps.getFace(19, false),
                fgcolor = deps.Blitbuffer.COLOR_BLACK,
                width = content_w,
                height = avail_desc_h,
                dialog = self,
            }
        end

        local main_col = deps.VerticalGroup:new {
            align = "center",
            top_section,
            desc_block,
        }

        self[1] = UIKit.createFullScreenScaffold(deps, sw, sh, side_pad, main_col, bottom_area)
    end

    return View
end

function BookDialog.show(book, on_open_book, on_downloaded)
    local deps = UIKit.loadDeps()
    local View = buildBookDetailViewClass(deps)
    local existing_path = (book and not book.is_indirect)
            and Book.existingPath(book, Settings:getDownloadDir())
        or nil
    local view = View:new {
        book = book,
        on_open_book = on_open_book,
        on_downloaded = on_downloaded,
        saved_path = existing_path,
    }
    deps.UIManager:show(view)
    return view
end

BookDialog._buildBookDetailViewClass = buildBookDetailViewClass

return BookDialog
