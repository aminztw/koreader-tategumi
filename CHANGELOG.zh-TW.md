# KOReader-TW 更新紀錄

繁體中文版依版號由新到舊排列。日期以台灣時間為準，正式版採用 GitHub 發布日期，僅有 Git 標籤的版本採用標籤日期。[下載最新正式版](https://github.com/aminztw/koreader-tw/releases/latest)。

## 尚未發佈（開發測試版）

- 內建中文書城外掛 `kaijuan.koplugin`（同步自 [aminztw/kaijuan.koplugin](https://github.com/aminztw/kaijuan.koplugin) `v0.1.0`）：可從「搜尋 → 中文書城」連 Wi-Fi 搜尋、逛書架與下載寶島書庫（epub.tw）、維基文庫、古騰堡中文書庫與公開數位圖書館等四大合法免費中文書源，也支援連接自家 Calibre／Calibre-Web／Kavita／Komga 私人 OPDS 書庫、繁簡雙向自動搜尋、已下載標記、空間預檢、點螢幕取消下載與最近下載續讀；同步補齊同步腳本、自動同步工作流程、單元測試與說明文件。

## v2026.12.26-zh_TW（2026-12-26）

- 內建繁中字型管理外掛 `tcfontman.koplugin`（同步自 [aminztw/tcfontman.koplugin](https://github.com/aminztw/tcfontman.koplugin) `v1.0.0`）：可從「工具 → 繁中字型管理」連 Wi-Fi 下載並校驗 15 款免費開源字體（含簡轉繁、純繁體與注音字體，裝好可當場試讀，並支援與 Kindle／Kobo 原廠書櫃共用或改存 KOReader 專用資料夾），同步補齊同步腳本、自動同步工作流程與單元測試。
- 同步內建隨身辭典外掛至 `pocketdictionary.koplugin` `v1.4.0`（下載流程改為 `curl`／`wget` 退回鏈、磁碟空間預檢與 E-Ink 原地進度條，並支援 `v1.3.0+` 外掛內線上更新與修正語系檔重複鍵）。
- 同步內建注音鍵盤外掛至 `bopomofo.koplugin` `v2.0.3`（補齊 `_meta.lua` 版號與 `plugin-manifest.json` 發布清單）。
- 改版主頁 `README.md`（精簡新手導覽、補上繁中字型管理截圖與 [Véra 繁中越獄教學](https://github.com/aminztw/vera-tw) 連結），並將直排排版輔助程式獨立為 `readertypeset_tw.lua`、共用正式版／測試版 OTA 建置流程與新增每日自動同步內建外掛 PR 工作流程。

[Git 標籤](https://github.com/aminztw/koreader-tw/tree/v2026.12.26-zh_TW)

## v2026.12.24-zh_TW（2026-12-24）

- 修正 Kobo MediaTek（MTK）機型（Clara Colour／Clara BW／Libra Colour／Elipsa 2E，`wlan_drv_gen4m`）在重開機後未先於原生介面開啟 Wi-Fi 時，從 KOReader 冷啟動 Wi-Fi 觸發 kernel panic 重開機的問題：於 `platform/kobo/enable-wifi.sh` 自動檢查並安全啟動 `wmt_loader`／`wmt_launcher`（以 `/` 為工作目錄避免阻礙 USB 掛載）並加上節點保護判斷。
- 修正於「隨身辭典」下載、複製、刪除或重新整理字典後，KOReader 原生「搜尋 → 字典設定 → 管理字典」未即時重掃 `data/dict/` 快取、需重啟才看得到新字典的問題（新增 `RefreshDictionaries` 事件連動刷新）。
- 新增台灣繁體中文「直排標點置中」模式（`crengine` 支援 `-cr-hint: centered-vert-punct` 與 OpenType `vert`／`vrt2` 優先替換）：將 `、。，．：；` 以全形字格垂直與水平置中排版（支援繁中字型原生置中指標，並對非繁中／日文字型自動置中補位）；繁中介面開啟非日文書與繁中標記書籍預設啟用、日文書維持日文靠右上排版，並可在「文件設定 → 直排標點置中」依書切換。
- 內建獨立離線辭典外掛 `pocketdictionary.koplugin`（同步自 [aminztw/pocketdictionary.koplugin](https://github.com/aminztw/pocketdictionary.koplugin) `v1.2.0`），支援全螢幕查詞、一鍵下載教育部官方辭典、離線繁簡／異體字／兒化音與英文詞形還原，並整合 **Kobo 原生字典**（一鍵下載 `.kobo/custom-dict/dicthtml-TW.zip` 免改設定檔、免補丁，且含離線 Wi-Fi 防呆避免重開機）與 **Android 原生 StarDict 字典匯出**（BOOX `/storage/emulated/0/dicts`、HyRead `/storage/emulated/0/Dict` 及可選 `.dict.dz` 解壓），同時新增同步腳本與單元測試；若先前曾手動安裝舊版 `zhdict.koplugin/`，請刪除舊資料夾 `plugins/zhdict.koplugin/`。
- 同步內建注音外掛至 `bopomofo.koplugin` `v2.0.2`（強化 Android 鍵盤組字防呆與清理），修正 MuPDF 連續 `<ruby>` 注音換行與 `crengine` 直排嵌套容器軸向解析，並補強正式版／測試版 CI 重試、草稿說明擷取與本機測試腳本。
- 專案倉庫更名為 `aminztw/koreader-tw`，並將繁體中文安裝指南直接整合至主頁 `README.md`；同步更新 OTA、KPM-TW、安裝腳本與文件連結（既有的 Kindle `kpm-tw` 使用者若更新套件來源失敗，請重新執行 `curl -fL https://aminztw.github.io/kpm | sh`）。
- 內建 CJK 字型替換為同源的 `NotoSansCJKtc-Regular.otf`（`Noto Sans CJK TC` `v2.004`），幾乎不增加安裝包體積，全新安裝預設套用並自動遷移舊版 `Noto Sans CJK SC` 設定，同時涵蓋介面、直排 EPUB、PDF／字典與 Kobo USBMS。
- 補齊書籤瀏覽器與新聞下載器 26 條繁體中文翻譯；繁中 `.mo` 詞庫改於建置時由 `.po` 即時編譯。
- 將直排效能最佳化直接納入 `crengine` 原始碼，使測試版、單元測試與正式版全平台使用一致引擎，並將 CRE 磁碟排版快取上限恢復為預設 64 MB。
- 對齊上游 `platform/android/luajit-launcher` 子模組版本，移除重複的舊版建置工作流程與未使用死碼，並精簡 `Push / PR` CI 矩陣至模擬器與實際發佈平台。

[Git 標籤](https://github.com/aminztw/koreader-tw/tree/v2026.12.24-zh_TW)

## v2026.12.19-zh_TW（2026-12-19）

- 內建注音外掛更名為 `bopomofo.koplugin`（同步自獨立外掛 [aminztw/bopomofo.koplugin](https://github.com/aminztw/bopomofo.koplugin) `v2.0.1`），鍵盤識別碼改為 `zh_TW_bopomofo`，並自動遷移舊版 `zh_TW_zhuyin` 設定與選字記憶；若從 `v2026.12.18-zh_TW` 覆蓋升級，請刪除舊資料夾 `plugins/zhuyin.koplugin/`。
- 強化注音輸入體驗與反應速度：新增同音節內同位修正（打錯聲母／介音／韻母／聲調可直接覆寫）、多音節漸進選字、首排上滑輸入數字（含鍵面提示）與 `，`／`。` 滑動常用全形標點，並最佳化候選查詢、詞彙快取與畫面重繪效能。
- 更新繁中說明文件、注音鍵盤模擬器截圖與注音單元測試。

[Git 標籤](https://github.com/aminztw/koreader-tw/tree/v2026.12.19-zh_TW)

## v2026.12.18-zh_TW（2026-12-18）

- 注音輸入法改為內建外掛 `zhuyin.koplugin`（同步自獨立外掛 [aminztw/zhuyin.koplugin](https://github.com/aminztw/zhuyin.koplugin) `v1.0.0`），並還原上游鍵盤核心檔修改；全新安裝維持預設使用「中文（注音） (ㄅ)」，既有設定與選字記憶完整保留。
- 新增 Kobo USB 跨平台一鍵安裝／修復腳本（支援 macOS／Linux／Windows）與 Kobo 退出防呆說明，並重新整理繁中安裝指南與加入模擬器截圖。
- 同步上游 `m-tky/koreader-base` CJK 詞典切詞修正與每週自動同步上游流程。
- 升級分支 GitHub Actions 工作流程至 Node 24 版本並新增 `zhuyin.koplugin` 同步腳本。

[Git 標籤](https://github.com/aminztw/koreader-tw/tree/v2026.12.18-zh_TW)

## v2026.12.13-2-zh_TW（2026-12-13）

- 改善「英數縱中橫」對英文句子的判斷。例如 `I have 3D books.` 中的 `I` 和 `3D` 會沿用英文排版，中文「支援 5G 網路」中的 `5G` 仍會合排。
- 補上「英數縱中橫」選項與說明的日文及簡體中文翻譯。
- 補齊取消操作及雲端上傳、下載提示的繁中翻譯。

[Git 標籤](https://github.com/aminztw/koreader-tw/tree/v2026.12.13-2-zh_TW)

## v2026.12.13-1-zh_TW（2026-12-13）

- 直排閱讀時新增「英數縱中橫」，會將一至兩個半形英數字元（例如 12、AI、3D、A1、5G）自動合排在一格，可按書籍關閉。
- 手動切換直排時此功能預設開啟，並支援 KindleHF OTA 更新。

[Git 標籤](https://github.com/aminztw/koreader-tw/tree/v2026.12.13-1-zh_TW)

## v2026.12.12-1-zh_TW（2026-12-12）

- 新安裝的預設手勢可單點閱讀畫面左上角。在 EPUB 等可重排文件中切換橫排與直排，在 PDF、CBZ 等固定版面文件中切換快速翻頁模式。已有手勢設定會沿用原先的綁定。
- 已安裝的使用者可在「輕觸與手勢 → 手勢管理員 → 點擊角落 → 左上角」加入「切換直排閱讀」。

[Git 標籤](https://github.com/aminztw/koreader-tw/tree/v2026.12.12-1-zh_TW)

## v2026.12.12-zh_TW（2026-12-12）

- 手動開啟直排閱讀時，左側翻到下一頁；切回橫排時，恢復該書原本的翻頁方向。切換維持原地重排。
- 中文更新頻道改稱「開發測試版」，由維護者按需發佈。「回報錯誤」會顯示本倉庫的 Issues 網址。
- 開發測試版的 Kindle Basic 5 日誌已確認 OTA 安裝後的橫排、直排、橫排翻頁方向。大型 EPUB 首次直排仍可能需要較長的分頁時間。

[Git 標籤](https://github.com/aminztw/koreader-tw/tree/v2026.12.12-zh_TW)

## v2026.12.11-20-zh_TW（2026-12-11）

- 注音鍵盤名稱改為「中文（ㄅ）」。選擇過的候選會優先顯示，繁體與簡體各自記憶。可在鍵盤配置設定中停用或清除記憶。
- 同步 tategumi `5a8ecd788` 和 KOReader `ec89bf09b`，包含目錄長按展開與收合、KOSync 離線進度處理、閱讀紀錄刪除修正和 Kobo 韌體 6.0 的退出修正。
- 保留繁中的直排譯文，其他語系優先使用官方譯文，再由外加譯文補缺。

[Git 標籤](https://github.com/aminztw/koreader-tw/tree/v2026.12.11-20-zh_TW)

## v2026.12.11-zh_TW（2026-12-09）

- 整合 tategumi `f52fb7f61` 和 KOReader `e2c4915a3`。實體鍵盤插拔時會調整螢幕鍵盤的顯示與輸入焦點，日文詞典中的文字選取也已修正。
- 閱讀時若拖移方向轉成斜向，頁面會繼續捲動。Kindle 喚醒時，前光狀態在裝置恢復後才決定。
- 繁中版的「開發版」更新頻道改用本倉庫的測試套件，由維護者手動發布。若舊版仍指向上游，請依[繁中安裝指南](README.md#檢查更新)先手動更新一次。
- 模擬器的 163 組測試通過，包含注音與直排。此版略過真機 OTA 驗收。

[Git 標籤](https://github.com/aminztw/koreader-tw/tree/v2026.12.11-zh_TW)

## v2026.12.10-zh_TW（2026-12-07）

- 釐清檔案開啟與搜尋選項，以及書籍詮釋資料的掃描、儲存位置和搬移結果。
- 統一「已讀完」、「暫停閱讀」、「全畫面更新」、「字型微調」和「OPDS 書目」等介面用語。
- 修正時間同步提示的單位，說明可能需要數秒。全文搜尋選項簡化為「忽略變音符號」。
- 釐清 PDF 批次移除劃線的範圍，以及 Wi-Fi 連線與 OPDS 驗證提示。

[Git 標籤](https://github.com/aminztw/koreader-tw/tree/v2026.12.10-zh_TW)

## v2026.12.9-zh_TW（2026-12-06）

- 每排候選鍵平分剩餘寬度，增加觸控空間。
- 展開候選面板時最多顯示五排，每排最多八個，最下方保留返回、翻頁與收起鍵盤的控制鍵。

[Git 標籤](https://github.com/aminztw/koreader-tw/tree/v2026.12.9-zh_TW)

## v2026.12.8-zh_TW（2026-12-06）

- 繁中鍵盤的注音、英文與符號層都將換行鍵加寬為兩格，右側保留 `↓⌨` 收起鍵盤。
- 英文和符號層移除繁簡與左右游標鍵，保留較寬的空白鍵。可直接點選輸入框來定位游標。

[Git 標籤](https://github.com/aminztw/koreader-tw/tree/v2026.12.8-zh_TW)

## v2026.12.7-zh_TW（2026-12-06）

- 繁體中文注音鍵盤改為四排等寬鍵。組字時可用空白鍵標一聲，底列右側新增收起鍵盤按鈕。
- 候選每排最多 8 個，有更多候選時可展開多排選字，再回到注音鍵盤繼續輸入。
- 修正 v2026.12.6-zh_TW 的候選未顯示和組字預覽缺失，收起鍵盤改用 `↓⌨`。v2026.12.6-zh_TW 已撤下。

[Git 標籤](https://github.com/aminztw/koreader-tw/tree/v2026.12.7-zh_TW)

## v2026.12.5-zh_TW（2026-12-06）

- 新增「切換直排閱讀」，可在可重排文件的快捷鍵總目錄綁定鍵盤快捷鍵或手勢。
- 調整開啟檔案與書籍中繼資料動作的繁中用字。

[Git 標籤](https://github.com/aminztw/koreader-tw/tree/v2026.12.5-zh_TW)

## v2026.12.4-zh_TW（2026-12-04）

- 鍵盤配置選單中的注音鍵盤改名為「繁體中文」。
- 將 `繁`／`简` 切換鍵移到地球鍵與空白鍵之間，縮短空白鍵，並增加上方注音輸入列的顯示空間。

安裝包已下架。[Git 標籤](https://github.com/aminztw/koreader-tw/tree/v2026.12.4-zh_TW)

## v2026.12.3-zh_TW（2026-12-04）

- 鍵盤配置改名為「中文（注音）」，在候選欄按 `繁`／`简` 即可切換輸出字形。
- 切換時會保留正在輸入的注音，立即更新候選字詞，並記住上次選擇。首次使用預設輸出繁體。
- 新增離線簡體詞組轉換，保留台灣詞頻排序，並在候選翻頁前移除重複字形。
- 功能分支的 GCC 與 Clang 前端測試已通過。Kobo 和 KindleHF 測試包已建置並核對內容，發布時真機驗收尚未完成。

安裝包已下架。[Git 標籤](https://github.com/aminztw/koreader-tw/tree/v2026.12.3-zh_TW)

## v2026.12.2-zh_TW（2026-12-04）

- 未選過鍵盤布局時，各平台的螢幕鍵盤預設使用「繁體中文（注音）」。
- 保留使用者已選的布局。密碼與數字欄位沿用原本的輸入行為。

安裝包已下架。[Git 標籤](https://github.com/aminztw/koreader-tw/tree/v2026.12.2-zh_TW)

## v2026.12.1-zh_TW（2026-12-03）

- 新增可在「鍵盤布局」設定啟用的「繁體中文（注音）」。
- 支援大千鍵位、五種聲調，以及可點選與翻頁的候選字詞。
- 內附以小麥注音 3.1.1 資料生成的繁體中文詞庫，可離線查詢。
- GCC 與 Clang 模擬器的前端測試已通過，包含注音詞庫和鍵盤測試。KindleHF 和 Kobo 測試包已建置，發布時真機驗收尚未完成。

[Git 標籤](https://github.com/aminztw/koreader-tw/tree/v2026.12.1-zh_TW)

## v2026.11.8-zh_TW（2026-11-29）

- 修正在直排 EPUB 中使用芫荽等字型時，雙破折號（——）仍橫向顯示的問題。
- 隨安裝包提供自訂繁中詞庫，涵蓋檔案排序、目錄與 OPDS 同步等介面。
- KindleHF 和 Kindle PW2 安裝包附有 KOReaderTW 書庫啟動器，含自訂封面與快速啟動。支援 scriptlet 的 Véra 裝置可從書庫開啟，無須設定 KPM。
- 直排 EPUB 支援頁內註腳，並修正按鍵選取跨越振假名時的行為。修正 Kindle Oasis 2／3 橫向模式下的實體翻頁鍵方向。
- 各裝置可使用 KOReader 內的「更新 → 檢查更新」取得專案的穩定版。Android APK 使用本專案的發布金鑰簽署。

手動安裝前請退出 KOReader，備份設定與閱讀進度，再依機型選擇 ZIP 或 APK。安裝詳情可參考[該版的繁中安裝指南](https://github.com/aminztw/koreader-tw/blob/v2026.11.8-zh_TW/README.zh-TW.md)。

[Git 標籤](https://github.com/aminztw/koreader-tw/tree/v2026.11.8-zh_TW)

## v2026.11.7-zh_TW（2026-11-29）

- 整合繁中介面翻譯、Kindle 書庫啟動器、直排閱讀修正與穩定版 OTA。

[Git 標籤](https://github.com/aminztw/koreader-tw/tree/v2026.11.7-zh_TW)

## v2026.11.6-zh_TW（2026-11-29）

- 支援直排 EPUB 的頁內註腳。
- 修正按鍵選取跨越振假名時的行為。
- 修正 Kindle Oasis 2／3 在橫向模式下的實體翻頁鍵方向。

[Git 標籤](https://github.com/aminztw/koreader-tw/tree/v2026.11.6-zh_TW)

## v2026.11.5-zh_TW（2026-11-28）

- KindleHF 和 Kindle PW2 的書庫啟動器改以「KOReaderTW」顯示，附自訂封面並使用快速啟動。

[Git 標籤](https://github.com/aminztw/koreader-tw/tree/v2026.11.5-zh_TW)

## v2026.11.4-zh_TW（2026-11-28）

- KindleHF 和 Kindle PW2 安裝包新增 KOReader-TW 書庫啟動器。
- 擴充繁中指南，說明各平台的安裝包選擇、Véra 手動安裝、備份與遷移、OTA 更新及排錯。

[Git 標籤](https://github.com/aminztw/koreader-tw/tree/v2026.11.4-zh_TW)

## v2026.11.3-zh_TW（2026-11-28）

- 補齊 36 個繁體中文詞條，包含目錄、封面裁切、QR 碼、OPDS 同步和當機紀錄匯出。

[Git 標籤](https://github.com/aminztw/koreader-tw/tree/v2026.11.3-zh_TW)

## v2026.11-zh_TW（2026-11-09）

- 提供台灣繁體中文介面。此標籤對應的版本已包含 KindleHF 和 Kobo 的建置流程。

[Git 標籤](https://github.com/aminztw/koreader-tw/tree/v2026.11-zh_TW)
