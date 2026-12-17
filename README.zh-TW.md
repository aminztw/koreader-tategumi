# KOReader 縱書版｜正體中文版

這個 KOReader 衍生版提供台灣繁體中文介面，支援中文與日文 EPUB 電子書直排，也能從右往左讀漫畫。

[下載穩定版](https://github.com/aminztw/koreader-tategumi/releases/latest) · [依機型選安裝包](#下載適合你裝置的安裝包) · [Kobo 安裝注意](#kobo-安裝與注意事項) · [檢查更新](#檢查更新) · [注音鍵盤](#注音輸入與繁簡切換) · [更新紀錄](CHANGELOG.zh-TW.md)

## 下載適合你裝置的安裝包

第一次安裝或從其他版本切換，請依下表選擇安裝包。已在使用本倉庫的版本，可直接到[檢查更新](#檢查更新)。

到 [GitHub Releases](https://github.com/aminztw/koreader-tategumi/releases/latest) 展開 **Assets（下載檔案）**，下載檔名有版本號的 ZIP 或 APK。如果不確定 Kindle 該下載哪個檔案，先在裝置資訊確認機型和韌體版本，再看下表。

| 裝置 | 安裝包檔名開頭 | 適用條件 |
| --- | --- | --- |
| KindleHF | `koreader-kindlehf-` | 韌體 5.16.3 以上 |
| Kindle PW2 | `koreader-kindlepw2-` | 第二代 Paperwhite（PW2）起的觸控機型，使用 5.16.3 以前的韌體 |
| 一般 Kindle | `koreader-kindle-` | Kindle 4、Kindle Touch（K5）、第一代 Paperwhite（PW1） |
| Kindle legacy | `koreader-kindle-legacy-` | 這個檔案目前和一般 Kindle 安裝包相同，使用更舊的 K2、DX 或 K3 時，請先核對上游相容性及安裝包 |
| Kobo | `koreader-kobo-`、`koreader-kobov5-` | Kobo 韌體 5.x / 6.x 選 `kobov5` |
| Android（含 BOOX） | `koreader-android-arm64-`、`koreader-android-` | 分別對應 ARM64 和 32 位元 ARM |
| PocketBook | `koreader-pocketbook-`、`koreader-pocketbookhf-` | 依機型選擇一般版或 HF 版 |
| Cervantes | `koreader-cervantes-` | 使用對應 ZIP |
| reMarkable | `koreader-remarkable-`、`koreader-remarkable-aarch64-` | 分別對應 armhf 和 aarch64 |

其他安裝步驟請依各平台指南操作。[Kindle 機型與安裝指南](https://github.com/koreader/koreader/wiki/Installation-on-Kindle-devices#err-there-are-four-kindle-packages-to-choose-from-which-do-i-pick) · [Kobo 安裝](https://github.com/koreader/koreader/wiki/Installation-on-Kobo-devices) · [Android 安裝](https://github.com/koreader/koreader/wiki/Installation-on-Android-devices)

## Kindle 手動安裝與啟動（接電腦 USB）

> 以下「接電腦 USB 手動安裝」與下方的「Kindle 免電腦安裝（Véra）」**二選一即可**，不需要兩個都做；安裝結果與路徑完全相同，之後都能在 KOReader 內直接檢查更新。

1. 確認越獄與必要的後續步驟已完成，再依機型與韌體下載 ZIP。已有 KOReader 時，先退出程式並備份安裝目錄、設定與閱讀進度。
2. 在電腦解壓縮 ZIP。打開 Kindle 磁碟，停在看得到 `documents` 資料夾的畫面，把解壓後的 `koreader/` 和 ZIP 裡附帶的 `documents/` 拖到這個畫面。請複製整個 `koreader/` 資料夾，裡面的所有檔案和子資料夾都要一起帶過去。如果系統詢問如何處理同名資料夾，請合併內容並保留原有書籍。下圖只列出幾個位置供你確認：

   ```text
   Kindle 磁碟
   ├── documents/
   │   ├── KOReader-TW.sh（ZIP 有附才會出現）
   │   └── …（原有書籍和其他檔案）
   ├── extensions/（使用 KUAL 或相容啟動器時才需複製）
   └── koreader/
       ├── koreader.sh
       └── …（其餘程式檔案與子資料夾，全部保留）
   ```

3. 安全退出 USB 連線後，依越獄環境啟動。支援書庫 scriptlet 的 Véra 裝置可在書庫點開 **KOReaderTW**。Véra 從書庫啟動時可以略過 ZIP 裡的 `extensions/`。如果用 KUAL 或相容啟動器開啟 KOReader，請一起複製 `extensions/`，它提供 KOReader 的啟動選單。

較新的 KindleHF 和 Kindle PW2 ZIP 會附上書庫啟動器。解壓縮後可確認是否有 `documents/KOReader-TW.sh`。一般 Kindle 和 legacy 安裝包沿用原有啟動方式。手動複製安裝無須設定 KPM。英文與日文指南中的現有 `kpm/` 指令會安裝上游 `m-tky/koreader-tategumi`；若要免電腦安裝本分支的繁中版，請改看下一節。

## Kindle 免電腦安裝（Véra）

適用已完成 Véra 越獄（內建 KPM）且連上 Wi-Fi 的 Kindle PW2 以上機型（含 KindleHF）。與上方的電腦 USB 手動安裝**二選一即可**，安裝完成後都會在書庫出現 **KOReaderTW**，後續更新直接進 KOReader 選「更新 → 檢查更新」即可。

### 方法一：一鍵安裝腳本（推薦）

1. 在 Kindle 首頁搜尋列依序執行以安裝終端機：

   ```text
   ;kpm update
   ;kpm install kterm
   ```

2. 從書庫開啟 **kTerm**（或搜尋列輸入 `;kpm launch kterm`），執行以下任一種方式即可：

   - **一行指令**：

     ```sh
     curl -fL https://aminztw.github.io/ko | sh
     ```

   - **兩行指令（若鍵盤不好找 `|` 符號）**：

     ```sh
     curl -fL https://aminztw.github.io/ko -o /tmp/k
     sh /tmp/k
     ```

   腳本會自動判斷 `kindlehf` 或 `kindlepw2`、下載最新穩定版並驗證壓縮檔完整性後解壓，保留既有設定與書籍 `.sdr`。

3. 看到安裝完成訊息後，離開 **kTerm**：輸入 `exit` 按 Enter（或**兩指輕點**終端機畫面叫出選單選 **Quit**），回到書庫點開 **KOReaderTW** 即可。

- **查核原始碼**：執行內容對應本倉庫的 [scripts/install-kindle.sh](scripts/install-kindle.sh)（正式版亦附於 GitHub Releases 的 `install-kindle.sh`）。
- **不想打指令（用 USB 傳單一腳本）**：也可以先用電腦 USB 傳入單一檔案 `install-kindle.sh` 到 Kindle 的 `documents/`，退出連線後在書庫點開 **Install KOReaderTW**，由 Kindle 自行連網下載並安裝最新版（無須在電腦解壓整個 ZIP）。

### 方法二：使用繁中版 KPM 來源（`kpm-tw`）

本分支另外維護獨立的 [kpm-tw/](kpm-tw/README.md) 套件來源，與上游 `kpm/` 分開。因 Amazon 搜尋列目前會攔截網址中的 `:` 與 `.`（[KindleModding/KPM#5](https://github.com/KindleModding/KPM/issues/5)），首次加入來源需在 **kTerm** 執行一次（以下任選一種寫法）：

- **一行指令**：

  ```sh
  curl -fL https://aminztw.github.io/kpm | sh
  ```

- **兩行指令（若鍵盤不好找 `|` 符號）**：

  ```sh
  curl -fL https://aminztw.github.io/kpm -o /tmp/a
  sh /tmp/a
  ```

> 想直接查看或手動執行完整指令，等同於在 kTerm 執行：
> `/var/local/kmc/bin/kpm add-repo "https://raw.githubusercontent.com/aminztw/koreader-tategumi/koreader-tw/product/kpm-tw/manifest.json"`

加入完成後輸入 `exit` 離開 kTerm，即可在 Kindle 首頁搜尋列安裝穩定版或開發測試版：

```text
;kpm install koreader-tw
;kpm install koreader-tw-nightly
```

## Kobo 安裝與注意事項

建議直接使用 **NickelMenu** 啟動 KOReader，避免依賴容易隨韌體更新失效的 KFMon。

### 一鍵安裝與修復腳本（macOS / Linux / Windows，推薦）

將 Kobo 接上電腦 USB 並點選連線後，執行對應系統的一行指令即可完成全新安裝或修復（保留既有書籍、設定與閱讀進度）：

- **macOS / Linux（終端機）**：

  ```sh
  curl -fsSL https://raw.githubusercontent.com/aminztw/koreader-tategumi/koreader-tw/product/scripts/install-kobo.sh | sh
  ```

  若只想重裝／修復 NickelMenu 與設定（不重抓 KOReader）：

  ```sh
  curl -fsSL https://raw.githubusercontent.com/aminztw/koreader-tategumi/koreader-tw/product/scripts/install-kobo.sh | sh -s -- --repair-only
  ```

- **Windows（PowerShell）**：

  ```powershell
  irm https://raw.githubusercontent.com/aminztw/koreader-tategumi/koreader-tw/product/scripts/install-kobo.ps1 | iex
  ```

  若只想重裝／修復 NickelMenu 與設定，可先下載該腳本再執行 `.\install-kobo.ps1 -RepairOnly`。

腳本會自動偵測 Kobo 磁碟與韌體版本（4.x 與 5.x／6.x 分流對應 `kobo`／`kobov5` 及對應版本 NickelMenu）、安裝 KOReaderTW 與 NickelMenu、建立或遷移 `.adds/nm/config`、修正 `ExcludeSyncFolders`、加入防藍牙退出補丁 `9-exit-to-reboot.lua`，並在 macOS 自動清除 `._*` 殘留檔。執行內容可查核 [scripts/install-kobo.sh](scripts/install-kobo.sh) 與 [scripts/install-kobo.ps1](scripts/install-kobo.ps1)。執行完成後，請安全退出 USB、讓 Kobo 自動重開機，並在進主畫面後等待超過 30 秒。

### 手動安裝與設定重點

1. 依韌體版本下載對應安裝包（一般 4.x 韌體選 `koreader-kobo-`，5.x / 6.x 選 `koreader-kobov5-`），解壓後將整個 `koreader/` 放到 Kobo 磁碟的 `.adds/koreader/`（確認內含 `.adds/koreader/koreader.sh`）。
2. 4.x 韌體請從 [NickelMenu Releases](https://github.com/pgaskin/NickelMenu/releases) 下載最新版 `KoboRoot.tgz` 放入 `.kobo/`；若裝置使用 5.x / 6.x（Qt6）韌體，請改用支援 Qt6 的社群分支（如 [nicoverbruggen/NickelMenu](https://github.com/nicoverbruggen/NickelMenu/releases) 的 `Kobo.tgz`）。使用 macOS Safari 下載時，請確認沒有被自動解壓成 `.tar`，檔名必須維持 `.tgz`。
3. 設定檔必須放在 **`.adds/nm/`** 內（例如 `.adds/nm/config`，純文字、無副檔名），不可放在 `.adds/` 外層：

   ```text
   menu_item : main : 啟動 KOReader : cmd_spawn : quiet : exec /mnt/onboard/.adds/koreader/koreader.sh
   ```

   若有設定自訂圖示（`experimental :menu_main_15505_icon`），請確認指定的圖片檔確實存在，否則請省略該行。
4. 安全退出 USB 後裝置會自動重開機並安裝 NickelMenu。**進主畫面後請先等待超過 30 秒再操作或重新開機**，避免誤觸 NickelMenu 的 failsafe 自我保護機制而自動卸載。

### 排除隱藏資料夾掃描（`ExcludeSyncFolders`）

編輯 `.kobo/Kobo/Kobo eReader.conf`，在 `[FeatureSettings]` 底下加入設定，避免原生書庫把 `.adds/` 內的系統圖片與檔案掃進書架：

```ini
[FeatureSettings]
ExcludeSyncFolders=(\\.(?!kobo|adobe).+|([^.][^/]*/)+\\..+)
```

注意兩個 `\\.` 反斜線不可遺漏；若少了開頭的 `\\.`，會連一般放書的資料夾也一併排除。

### 新版韌體（4.45 / 4.46+）開藍牙離開導致 NickelMenu 消失

在支援藍牙的機型（如 Clara Colour、Clara BW、Libra Colour）上，開啟藍牙後若從 KOReader 直接點選「離開（Exit）」切回原生介面，容易觸發系統重載異常，連帶觸發 NickelMenu 的 failsafe 而讓選單消失（`.adds/koreader/` 與閱讀紀錄通常仍在）。

- **操作避開**：離開 KOReader 時改選「**重新啟動裝置**」，或離開前先關閉藍牙。
- **補丁避開（推薦）**：在 `.adds/koreader/patches/` 新增 `9-exit-to-reboot.lua`，於所有結束回原生系統的路徑（包含一般「離開」、OTA 更新啟動腳本後點「Quit」等）自動改為安全重新開機，同時保留「重新啟動 KOReader」與線上更新流程：

  ```lua
  local Device = require("device")
  local UIManager = require("ui/uimanager")
  local logger = require("logger")

  if Device:isKobo() and Device:canReboot() then
      local rc = UIManager._exit_code
      if rc == nil or rc == 0 then
          logger.info("9-exit-to-reboot: converting exit code", rc, "to clean reboot")
          Device:reboot()
          os.exit(88, true)
      end
  end
  ```

### 官方韌體自動更新與 macOS 殘留檔

- **韌體自動更新**：Kobo 連上 Wi-Fi 同步時若自動更新韌體，會覆寫系統分區並清除 NickelMenu。遇到選單消失時，只要將最新版 `KoboRoot.tgz` 重新放進 `.kobo/` 並安全退出 USB 即可恢復，原有的 KOReader 設定與閱讀進度不會遺失。
- **macOS `._*` 隱藏檔**：在 macOS 複製或編輯 Kobo 檔案時，會在 `.adds/nm/` 等目錄留下 `._*` AppleDouble 檔案，可能造成 NickelMenu 設定解析錯誤。安全退出 USB 前，建議在終端機清理：

  ```sh
  dot_clean -m /Volumes/KOBOeReader
  find /Volumes/KOBOeReader/.adds /Volumes/KOBOeReader/.kobo -name '._*' -delete
  ```

## 從原版切換與更新

### 切換前先備份

退出 KOReader，備份既有 KOReader 目錄、設定、書籤與閱讀進度。手動升級時，將新版檔案覆蓋到原安裝位置，保留原有目錄及使用者資料。

- **電子書閱讀器**：依裝置的安裝指南，把對應 ZIP 的內容覆蓋到原安裝位置。若你確定裝置使用舊版更新器，也可以參考 [進階遷移說明（英文）](README.md#switching-from-vanilla-koreader)。
- **Kindle 測試包**：退出 KOReader 後，將 ZIP 解壓到裝置根目錄，合併既有的 `koreader/` 並覆蓋同名檔案。保留原有資料夾及書籍旁的 `.sdr`，以保留設定和閱讀進度。
- **Android**：下載對應架構的 APK。若 Android 因簽章不同而拒絕覆蓋，先確認資料已備份且可還原，再解除安裝舊版，接著安裝這裡下載的版本。後續版本可從應用程式內檢查更新，再由 Android 安裝程式完成更新。

### 檢查更新

在支援更新的裝置上，從選單選「更新 → 檢查更新」。可在「更新 → 設定 → 更新頻道」切換頻道。

- **穩定版（Stable）**適合日常使用，從本倉庫的[最新正式版](https://github.com/aminztw/koreader-tategumi/releases/latest)取得更新。
- **開發測試版（Development）**用來試用新功能，由維護者按需手動建置和發佈。舊版選單可能顯示「開發版（每夜建置）」。若發佈列表沒有開發測試版，請選擇穩定版。

如果舊版的開發版頻道仍指向上游，請先從本倉庫下載對應的 Development 安裝包，依上面的備份與手動安裝步驟更新，再切到開發測試版頻道。

本倉庫的[發佈列表](https://github.com/aminztw/koreader-tategumi/releases)提供最新穩定版，開發測試版僅在測試期間提供。歷史版本的 Git 標籤、變更與升級注意事項請查閱[繁中更新紀錄](CHANGELOG.zh-TW.md)。

## 繁中介面、直排與漫畫翻頁

- **繁中介面**：在「設定 → 語言」選擇「繁體中文（台灣）」，依提示重新啟動 KOReader。
- **中文與日文 EPUB 直排**：電子書已設定成直排時，開啟後就會直排。如果你想把橫排書改成直排，可點頁面圖示，再選「文件設定 → 直排閱讀」。設定會記在這本書上。原本為橫排設計的書，改成直排後可能需要調整樣式。
- **英數縱中橫**：手動開啟「直排閱讀」後，預設會將一至兩個連續的半形英文字母（大小寫皆可）或數字正向排在一格內，例如 `12`、`AI`、`aB`、`3D`、`A1`、`5G`。三個以上的連續英數字元（如 `USB`、`2026`）不會自動合排。
  - 要關閉時，在「文件設定」取消勾選「英數縱中橫」。每本書會記住自己的選擇。若選項呈灰色，請先開啟「直排閱讀」。書籍本身採用直排樣式時，不會因此自動啟用這項功能。
  - 從 `v2026.12.13-2-zh_TW` 起，像 `I have 3D books.` 這樣的英文句子會保留原排版。「支援 5G 網路」中的 `5G` 仍會合排。
- **直排字型**：可使用 Noto Sans CJK JP 或 Noto Serif CJK JP。字型應支援 OpenType 的 `vert` 和 `vrt2`，並將「字距調整」維持在「最佳」。
- **漫畫從右往左讀**：如果 EPUB 已標明翻頁方向，或 CBZ、CBR、CBT 的 `ComicInfo.xml` 有相應設定，第一次開啟時會自動套用。若方向不合，可以到「輕觸與手勢 → 翻頁 → 切換翻頁方向」手動調整。設定會記在這本書上。
- **排版限制**：同一本書可在不同頁使用橫排與直排，同頁混排仍可能顯示異常。若段首看起來縮排兩次，可試著在「樣式表調整」將「段落首行縮排」設為 0。直排注音群組間的空白也可能來自 EPUB 本身。

## 注音輸入與繁簡切換

### 開啟注音鍵盤

在「裝置 → 鍵盤 → 鍵盤配置」選擇「中文（ㄅ）」，或長按螢幕鍵盤的 🌐 切換配置。

- 鍵盤採四排等寬的大千鍵位。逗號、句號和退格分別在 ㄣ、ㄤ 和 ㄥ 的右側。組字時無聲調的注音可用空白鍵標一聲，點候選可確認字詞，按換行則確認首選。
- 候選列左側顯示尚未確認的注音，每排最多 8 個候選，候選鍵會平分剩餘寬度。點 `⌄` 可展開最多五排候選。點「返回注音」可繼續組字，右下角的 `↓⌨` 可收起鍵盤。

### 切換繁體與簡體

組字時可點地球鍵和空白鍵之間的 `繁` 或 `简`。例如輸入 `ㄒㄩㄝˊㄒㄧㄠˋ`，候選會顯示「學校」或「学校」。兩種模式都可離線使用。首次預設為繁體，KOReader 會記住你的選擇。

### 關閉或清除注音選字記憶

「記住注音選字」預設開啟。再次輸入完全相同的注音時，如果上次確認的字詞在候選第一排，就會移到最前面。紀錄只存在裝置上，繁體和簡體分開儲存。

1. 到「裝置 → 鍵盤 → 鍵盤配置設定」，開啟注音配置「中文（zh_TW_zhuyin）」的選單。
2. 取消勾選「記住注音選字」，或選「清除注音選字紀錄」清除繁體和簡體的紀錄。

## 常見問題與回報

| 現象 | 先檢查 |
| --- | --- |
| 書庫沒有 **KOReaderTW** | ZIP 是否隨附啟動器、`KOReader-TW.sh` 是否在 Kindle 根目錄下的 `documents/`、越獄環境是否支援書庫 scriptlet |
| 點開後立即退出 | 安裝包是否對應機型與韌體，以及程式是否位於 `koreader/koreader.sh`，有沒有多包一層解壓資料夾 |
| 直排標點仍是橫向 | 選用支援 `vert` 和 `vrt2` 的中日文字型，將「字距調整」設為「最佳」 |
| Android 無法覆蓋安裝 | 先核對 APK 架構。若系統提示簽章不同，按上面的備份與切換步驟處理 |
| Kobo 的 NickelMenu 選單消失 | 確認是否剛自動更新韌體、開藍牙時直接點 Exit 觸發 failsafe、設定檔是否放進 `.adds/nm/`，以及 macOS 是否留下 `._*` 檔；修正後重放 `KoboRoot.tgz` 到 `.kobo/` 即可恢復（詳見[Kobo 安裝與注意事項](#kobo-安裝與注意事項)） |

回報時請附上裝置型號、韌體、KOReader 版本、安裝包檔名和重現步驟。若是 Kindle 啟動問題，也請註明使用的是書庫、KUAL 或 KPM。[回報問題](https://github.com/aminztw/koreader-tategumi/issues)

## 英文與日文參考

英文與日文說明可參考直排、漫畫翻頁等共通功能。要安裝或更新本分支的繁中版，請依本頁選擇安裝包或免電腦安裝步驟。英日文說明中的 `kpm/` 指令會安裝上游 `m-tky/koreader-tategumi`。[English](README.md) · [日本語](README.md#日本語)
