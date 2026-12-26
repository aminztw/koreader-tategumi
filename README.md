<div align="center">

# KOReader TW

把台灣繁中閱讀器的麻煩事一次裝好：繁中介面、直排標點置中、注音鍵盤、教育部辭典、中文書城，還能連 Wi-Fi 直接換 15 款免費中文字體。

[![Release](https://img.shields.io/github/v/release/aminztw/koreader-tw?label=Release&style=flat-square&color=2f363d)](https://github.com/aminztw/koreader-tw/releases/latest)
[![Platforms](https://img.shields.io/badge/Platforms-Kindle%20%7C%20Kobo%20%7C%20Android%20%7C%20PocketBook-586069?style=flat-square)](#快速安裝)
[![License](https://img.shields.io/badge/License-AGPL--3.0-586069?style=flat-square)](COPYING)

[⬇️ 下載穩定版](https://github.com/aminztw/koreader-tw/releases/latest) · [🚀 快速安裝](#快速安裝) · [⭐ 核心特色](#核心特色) · [🔄 線上更新](#線上更新) · [❓ 常見問題](#常見問題與回報) · [📝 更新紀錄](CHANGELOG.zh-TW.md) · [🌐 English](#english)

</div>

---

| <img src="doc/screenshots/zh-tw-vertical.png" width="240" alt="繁中直排（標點置中與英數縱中橫）" /> | <img src="doc/screenshots/zh-tw-zhuyin.png" width="240" alt="離線注音鍵盤（中文（注音））" /> | <img src="doc/screenshots/zh-tw-pocket-dictionary.png" width="240" alt="隨身辭典（教育部重編國語辭典修訂本）" /> |
| :---: | :---: | :---: |
| **繁中直排**<br />台灣標點置中，兩位英數自動合排 | **離線注音**<br />大千鍵盤，沒連網也能打字切繁簡 | **隨身辭典**<br />連 Wi-Fi 直接裝教育部官方辭典 |

## ✨ 為什麼選 KOReader TW？

跟原版 KOReader 相比，少了自己找字體、找字典、排錯的折騰：

| 項目 | 原版 KOReader | KOReader TW |
| --- | --- | --- |
| 介面與字體 | 裝完是英文，中文字體要自己傳 | 裝完就是繁體中文，內建 **Noto Sans CJK TC**，還能連 Wi-Fi 一鍵下載 15 款繁體、簡轉繁與注音字體 |
| 直排與漫畫 | 只能橫排 | 支援直排、台灣標點置中、兩位英數合排（如 `3D`、`5G`），漫畫也能右往左翻 |
| 注音輸入 | 沒有注音鍵盤 | 內建大千注音鍵盤，離線就能打字、切繁簡、記住常用選字 |
| 查中文辭典 | 要自己找檔轉成 StarDict 再複製 | 內建隨身辭典，連 Wi-Fi 就能裝教育部辭典，Kobo／BOOX／HyRead 原生系統也能共用 |
| 線上找書下載 | 要另外找書檔再接電腦傳入 | 內建中文書城，連 Wi-Fi 逛寶島書庫、維基文庫、古騰堡中文書庫、公開數位圖書館等 4 大合法中文書源，也能連自家 Calibre／OPDS 私人書庫 |
| 安裝與踩雷修補 | 啟動器、設定與機型問題都要自己查 | Kindle／Kobo 一行指令裝好或修復，已先修掉 Kobo 藍牙退出掉選單、部分機型開 Wi-Fi 重開機的問題 |
| 後續更新 | 跟隨原版更新 | 持續跟進原版功能，在閱讀器裡點「檢查更新」就能升級 |

<a id="快速安裝"></a>
## 🚀 快速安裝

| 裝置 | 安裝方式 | 備註 |
| --- | --- | --- |
| **Kindle** | [免電腦一鍵安裝](#kindle-安裝) | 須先越獄（參考 [Véra 繁中越獄教學](https://github.com/aminztw/vera-tw)；Véra 用一鍵安裝，其他越獄改用 USB 手動複製） |
| **Kobo** | [接電腦 USB 一行指令](#kobo-安裝) | 不用越獄，支援 macOS / Linux / Windows |
| **Android / BOOX** | [下載 APK 直接安裝](#android-與其他裝置) | 到 [Releases](https://github.com/aminztw/koreader-tw/releases/latest) 選 `arm64` 或 32 位元版 |
| **其他閱讀器** | [對照機型下載 ZIP](#android-與其他裝置) | PocketBook、Cervantes、reMarkable |

> [!TIP]
> 已在使用本分支者，直接從閱讀器選單「**更新 → 檢查更新**」升級即可，不用重裝。

### Kindle 安裝

適用已完成 [Véra 越獄](https://github.com/aminztw/vera-tw)（內建 KPM，還沒越獄可先看這份繁中教學）且連上 Wi-Fi 的 Kindle PW2 以上機型（含 KindleHF）；會自動判斷機型並保留原有書籍與設定：

1. 在 Kindle 首頁搜尋列依序執行以安裝終端機：

   ```text
   ;kpm update
   ;kpm install kterm
   ```

2. 從書庫開啟 **kTerm**（或搜尋列輸入 `;kpm launch kterm`），執行：

   ```sh
   curl -fL https://aminztw.github.io/ko | sh
   ```

   *(若螢幕鍵盤找不到 `|` 符號，改分兩行輸入：`curl -fL https://aminztw.github.io/ko -o /tmp/k` → `sh /tmp/k`。)*

3. 看到安裝完成訊息後，輸入 `exit` 按 Enter（或兩指輕點畫面選 **Quit**）離開 kTerm，回到書庫點開 **KOReaderTW** 即可。

<details>
<summary>其他 Kindle 安裝方式：USB 單檔免打指令、kpm-tw 套件來源、離線 USB 手動安裝</summary>

#### 方式 A：USB 傳單一腳本（免打指令、免解壓 ZIP）

先用電腦 USB 將 [GitHub Releases](https://github.com/aminztw/koreader-tw/releases/latest) 附帶的 `install-kindle.sh` 傳入 Kindle 的 `documents/`，退出連線後在書庫點開 **Install KOReaderTW**，即會自動下載並安裝最新版（原始碼可查核 [scripts/install-kindle.sh](scripts/install-kindle.sh)）。

#### 方式 B：使用繁中版 KPM 來源（`kpm-tw`）

本分支另外維護獨立的 [kpm-tw/](kpm-tw/README.md) 套件來源（與上游 `kpm/` 分開）。因 Amazon 搜尋列目前會攔截網址中的 `:` 與 `.`（[KindleModding/KPM#5](https://github.com/KindleModding/KPM/issues/5)），首次加入需在 **kTerm** 執行一次：

```sh
curl -fL https://aminztw.github.io/kpm | sh
```

若鍵盤不好找 `|` 符號，改用兩行指令：

```sh
curl -fL https://aminztw.github.io/kpm -o /tmp/a
sh /tmp/a
```

> 完整指令等同於：`/var/local/kmc/bin/kpm add-repo "https://raw.githubusercontent.com/aminztw/koreader-tw/koreader-tw/product/kpm-tw/manifest.json"`

離開 kTerm 後，即可在首頁搜尋列安裝穩定版或開發測試版：

```text
;kpm install koreader-tw
;kpm install koreader-tw-nightly
```

#### 方式 C：離線 USB 手動解壓複製（適合無 Wi-Fi、KUAL 或 PW1／K4／K5 舊機型）

1. 確認越獄已完成，依機型與韌體下載對應 ZIP（`kindlehf` 適用 5.16.3 以上；`kindlepw2` 適用 PW2 起且 5.16.3 以前）。已有 KOReader 時，先退出程式並備份目錄與設定。
2. 在電腦解壓縮 ZIP，將 `koreader/` 和附帶的 `documents/`（若使用 KUAL 才需一併複製 `extensions/`）拖到 Kindle 磁碟根目錄，合併同名資料夾並保留原有書籍：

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

3. 安全退出 USB 後，在書庫點開 **KOReaderTW**（或透過 KUAL）啟動。

</details>

### Kobo 安裝

接上電腦 USB 後執行一行指令即可完成安裝或修復（保留既有書籍、設定與閱讀進度）：

1. **接上 USB**：在 Kobo 螢幕點選「連接電腦」。
2. **執行一行指令**：

   - **macOS / Linux（終端機）**：

     ```sh
     curl -fsSL https://raw.githubusercontent.com/aminztw/koreader-tw/koreader-tw/product/scripts/install-kobo.sh | sh
     ```

   - **Windows（PowerShell）**：

     ```powershell
     irm https://raw.githubusercontent.com/aminztw/koreader-tw/koreader-tw/product/scripts/install-kobo.ps1 | iex
     ```

3. **安全退出與開機**：在電腦退出 `KOBOeReader` 磁碟後拔線，讓 Kobo 自動重開機。**進主畫面後請先靜置超過 30 秒再操作**，之後點右下角選單裡的 **KOReader** 即可啟動。

> [!NOTE]
> 若日後因系統更新導致 NickelMenu 選單消失，再跑一次上面指令即可修復（或展開下方使用只修選單的 `--repair-only`／`-RepairOnly` 指令）。

<details>
<summary>進階：修復指令、手動安裝與防消失細節（使用一鍵腳本可略過）</summary>

#### 只修復 NickelMenu 與設定（不重新下載 KOReader）

- **macOS / Linux（終端機）**：

  ```sh
  curl -fsSL https://raw.githubusercontent.com/aminztw/koreader-tw/koreader-tw/product/scripts/install-kobo.sh | sh -s -- --repair-only
  ```

- **Windows（PowerShell）**：

  ```powershell
  & ([scriptblock]::Create((irm https://raw.githubusercontent.com/aminztw/koreader-tw/koreader-tw/product/scripts/install-kobo.ps1))) -RepairOnly
  ```

  *(也可先下載再執行 `.\install-kobo.ps1 -RepairOnly`。)*

一鍵腳本會自動偵測 Kobo 磁碟與韌體版本（4.x 與 5.x／6.x 分流對應 `kobo`／`kobov5` 及對應版 NickelMenu）、建立或遷移 `.adds/nm/config`、修正 `ExcludeSyncFolders`、安裝 `9-exit-to-reboot.lua` 補丁，並在 macOS 自動清除 `._*` 殘留檔。原始碼可查核 [scripts/install-kobo.sh](scripts/install-kobo.sh) 與 [scripts/install-kobo.ps1](scripts/install-kobo.ps1)。

#### 手動安裝與設定重點

建議使用 **NickelMenu** 啟動 KOReader，避免依賴容易隨韌體更新失效的 KFMon。

1. 依韌體版本下載對應安裝包（一般 4.x 韌體選 `koreader-kobo-`，5.x / 6.x 選 `koreader-kobov5-`），解壓後將整個 `koreader/` 放到 Kobo 磁碟的 `.adds/koreader/`（確認內含 `.adds/koreader/koreader.sh`）。
2. 4.x 韌體請從 [NickelMenu Releases](https://github.com/pgaskin/NickelMenu/releases) 下載最新版 `KoboRoot.tgz` 放入 `.kobo/`；若裝置使用 5.x / 6.x（Qt6）韌體，請改用支援 Qt6 的社群分支（如 [nicoverbruggen/NickelMenu](https://github.com/nicoverbruggen/NickelMenu/releases) 的 `Kobo.tgz`）。使用 macOS Safari 下載時，請確認沒有被自動解壓成 `.tar`，檔名必須維持 `.tgz`。
3. 設定檔必須放在 **`.adds/nm/`** 內（例如 `.adds/nm/config`，純文字、無副檔名），不可放在 `.adds/` 外層：

   ```text
   menu_item : main : 啟動 KOReader : cmd_spawn : quiet : exec /mnt/onboard/.adds/koreader/koreader.sh
   ```

   若有設定自訂圖示（`experimental :menu_main_15505_icon`），請確認指定的圖片檔確實存在，否則請省略該行。
4. 安全退出 USB 後裝置會自動重開機並安裝 NickelMenu。**進主畫面後請先等待超過 30 秒再操作或重新開機**，避免誤觸 NickelMenu 的 failsafe 自我保護機制而自動卸載。

#### 排除隱藏資料夾掃描（`ExcludeSyncFolders`）

編輯 `.kobo/Kobo/Kobo eReader.conf`，在 `[FeatureSettings]` 底下加入設定，避免原生書庫把 `.adds/` 內的系統圖片與檔案掃進書架：

```ini
[FeatureSettings]
ExcludeSyncFolders=(\\.(?!kobo|adobe).+|([^.][^/]*/)+\\..+)
```

注意兩個 `\\.` 反斜線不可遺漏；若少了開頭的 `\\.`，會連一般放書的資料夾也一併排除。

#### 新版韌體（4.45 / 4.46+）開藍牙離開導致 NickelMenu 消失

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

#### MTK 機型（Clara Colour／Clara BW／Libra Colour／Elipsa 2E）冷啟動 Wi-Fi 重開機

採用 MediaTek（MTK）晶片（`wlan_drv_gen4m`）的 Kobo 機型開機時不會自動初始化 Wi-Fi 韌體，需先啟動 `/usr/bin/wmt_loader` 與 `/usr/bin/wmt_launcher`；若重開機後未曾在 Kobo 原生介面開啟過 Wi-Fi，直接從 KOReader 冷啟動 Wi-Fi 可能觸發 kernel panic 並直接重開機回主畫面。

- **本分支已內建修正**：`platform/kobo/enable-wifi.sh` 已自動檢查並於 `/` 目錄啟動 `wmt_loader`／`wmt_launcher`（避免佔用 `/mnt/onboard` 影響 USB 掛載），並於 `/proc/driver/wmt_dbg` 與 `/dev/wmtWifi` 就緒後才送出開啟指令。
- **舊版避開方式**：若仍使用尚未更新的舊版，每次重開機後請先在 Kobo 原生介面開啟一次 Wi-Fi，再進入 KOReader。

#### 官方韌體自動更新與 macOS 殘留檔

- **韌體自動更新**：Kobo 連上 Wi-Fi 同步時若自動更新韌體，會覆寫系統分區並清除 NickelMenu。遇到選單消失時，只要跑一次上方的修復指令（`--repair-only`／`-RepairOnly`），或手動將新版 `KoboRoot.tgz`（4.x）／`Kobo.tgz`（5.x–6.x）重新放進 `.kobo/` 並安全退出 USB 即可恢復，原有的 KOReader 設定與閱讀進度不會遺失。
- **macOS `._*` 隱藏檔**：在 macOS 複製或編輯 Kobo 檔案時，會在 `.adds/nm/` 等目錄留下 `._*` AppleDouble 檔案，可能造成 NickelMenu 設定解析錯誤。安全退出 USB 前，建議在終端機清理：

  ```sh
  dot_clean -m /Volumes/KOBOeReader
  find /Volumes/KOBOeReader/.adds /Volumes/KOBOeReader/.kobo -name '._*' -delete
  ```

</details>

### Android 與其他裝置

- **Android（含 BOOX）**：到 [GitHub Releases](https://github.com/aminztw/koreader-tw/releases/latest) 展開 **Assets**，依裝置處理器下載 `koreader-android-arm64-` 或 `koreader-android-`（32 位元 ARM）的 APK 直接安裝。若曾裝過原版而因簽章不同無法覆蓋，請先備份資料、解除安裝舊版再安裝。
- **PocketBook / Cervantes / reMarkable**：請展開下方完整對照表，依機型下載對應 ZIP 並參考官方安裝指南。

<details>
<summary>完整機型與安裝包對照表（Kindle / Kobo / Android / PocketBook / Cervantes / reMarkable）</summary>

到 [GitHub Releases](https://github.com/aminztw/koreader-tw/releases/latest) 展開 **Assets（下載檔案）**，下載檔名含有版本號的 ZIP 或 APK：

| 裝置 | 安裝包檔名開頭 | 適用條件 |
| --- | --- | --- |
| KindleHF | `koreader-kindlehf-` | 韌體 5.16.3 以上 |
| Kindle PW2 | `koreader-kindlepw2-` | 第二代 Paperwhite（PW2）起的觸控機型，使用 5.16.3 以前的韌體 |
| 一般 Kindle | `koreader-kindle-` | Kindle 4、Kindle Touch（K5）、第一代 Paperwhite（PW1） |
| Kindle legacy | `koreader-kindle-legacy-` | 目前和一般 Kindle 相同；更舊的 K2、DX、K3 請先核對上游相容性 |
| Kobo | `koreader-kobo-`、`koreader-kobov5-` | 4.x 選 `kobo`；5.x / 6.x 選 `kobov5` |
| Android（含 BOOX） | `koreader-android-arm64-`、`koreader-android-` | 分別對應 ARM64 和 32 位元 ARM |
| PocketBook | `koreader-pocketbook-`、`koreader-pocketbookhf-` | 依機型選擇一般版或 HF 版 |
| Cervantes | `koreader-cervantes-` | 使用對應 ZIP |
| reMarkable | `koreader-remarkable-`、`koreader-remarkable-aarch64-` | 分別對應 armhf 和 aarch64 |

官方平台說明：[Kindle 機型與安裝指南](https://github.com/koreader/koreader/wiki/Installation-on-Kindle-devices#err-there-are-four-kindle-packages-to-choose-from-which-do-i-pick) · [Kobo 安裝](https://github.com/koreader/koreader/wiki/Installation-on-Kobo-devices) · [Android 安裝](https://github.com/koreader/koreader/wiki/Installation-on-Android-devices)

</details>

<a id="線上更新"></a>
## 🔄 線上更新

- **內建線上更新**：在閱讀器選單點「**更新 → 檢查更新**」即可升級。可在「更新 → 設定 → 更新頻道」切換：
  - **穩定版（Stable）**：日常推薦，對應[最新正式版](https://github.com/aminztw/koreader-tw/releases/latest)。
  - **開發測試版（Development）**：測試新功能時使用，由維護者按需建置發佈；若列表沒有開發測試版，請切回穩定版。
- **從原版切換過來**：退出 KOReader 並備份設定與閱讀進度後，將本分支對應安裝包覆蓋到原安裝位置（Android 若簽章不同需先備份再重裝）。
- **版本異動紀錄**：請查閱[繁中更新紀錄](CHANGELOG.zh-TW.md)與[發佈列表](https://github.com/aminztw/koreader-tw/releases)。

<details>
<summary>進階：使用舊版原版（zsync）OTA 單檔遷移方式</summary>

僅適用仍在運作舊版 zsync 線上更新的檔案部署型裝置（不適用新版 kotasync 或 Android APK）：

1. 退出 KOReader，先完整備份原有 `koreader/` 目錄（含設定與閱讀進度）。
2. 下載一次性遷移檔 **[otamanager.lua](https://github.com/aminztw/koreader-tw/releases/latest/download/otamanager.lua)**（或另存 [tools/migration/otamanager.lua](https://raw.githubusercontent.com/aminztw/koreader-tw/koreader-tw/product/tools/migration/otamanager.lua)，檔名須維持 `otamanager.lua`）。
3. 複製覆蓋裝置上的 `<koreader>/frontend/ui/otamanager.lua`（請勿使用倉庫內一般版的 `frontend/ui/otamanager.lua`）。
4. 重啟 KOReader 後點「**更新 → 檢查更新**」，確認更新至本分支穩定版即可；升級完成後會自動換回一般更新器。

</details>

<a id="核心特色"></a>
## ⭐ 核心特色

### 📖 直排閱讀、台灣標點與漫畫

- **裝完就能看繁中**：全新安裝預設就是繁體中文介面與 **Noto Sans CJK TC** 字型（介面、直排 EPUB、PDF、字典都看得到字）；想換語言再到「設定 → 語言」調整。
- **橫排書一鍵轉直排**：原本就是直排的書會自動直排；橫排書只要**點一下閱讀畫面左上角**就能切直排（或到「頁面圖示 → 文件設定 → 直排閱讀」），每本書分開記住設定。
- **台灣標點置中**：直排看中文書時，句號、逗號（`、。，．：；`）會乖乖落在字格正中間，不會歪到右上角；看日文書時則維持原本的日文排版（可在「文件設定 → 直排標點置中」個別開關）。
- **兩位英數自動合排（縱中橫）**：手動開直排時，像 `12`、`AI`、`3D`、`5G` 這種 1–2 碼英數會自動橫著排在一格，不會倒成橫躺；3 碼以上（`USB`、`2026`）和英文句子照原樣顯示，也可在「文件設定」關閉。
- **想換明體、楷體或手寫字**：預設字型已支援直排標點；想換其他字體，可以直接用內建的「**繁中字型管理**」下載（像繁媛明朝、芫荽、霞鶩新緻宋＋），或手動把 `.ttf`／`.otf` 放進 `koreader/fonts/`（Kobo 為 `.adds/koreader/fonts/`），記得把「字距調整」維持在「最佳」。
- **漫畫右往左翻**：有標明閱讀方向的 EPUB 或 CBZ／CBR／CBT（`ComicInfo.xml`）會自動右往左翻；沒有標明也可以到「輕觸與手勢 → 翻頁 → 切換翻頁方向」切換。

<details>
<summary>進階：排版限制與舊版升級手動綁定左上角手勢</summary>

- **排版限制**：同一本書可在不同頁使用橫排與直排，同頁混排仍可能顯示異常；若段首縮排看起來兩次，可在「樣式表調整」將「段落首行縮排」設為 `0`。直排注音群組間的空白也可能來自 EPUB 本身。
- **舊版升級補加左上角手勢**：升級會保留原有手勢設定；可到「輕觸與手勢 → 手勢管理員 → 點擊角落 → 左上角」加入「切換直排閱讀」。

</details>

### ⌨️ 離線注音鍵盤

- **裝完就能打注音**：全新安裝已預設啟用「**中文（注音） (ㄅ)**」大千鍵盤，點密碼或數字欄會自動切回英文。若從舊版升級沒看到，到「裝置 → 鍵盤 → 鍵盤配置」勾選（長按可設預設），或長按鍵盤 🌐 切換。*(從 `v2026.12.18-zh_TW` 覆蓋升級者，請刪掉舊資料夾 `plugins/zhuyin.koplugin/`，原本設定與選字記憶會自動帶過去。)*
- **順手的小設計**：四排等寬好按，最上排上滑直接打數字，右側 `，`／`。` 滑動可輸入常用全形標點；打錯聲韻調不用刪字重打，直接按對的鍵就會覆寫；空白鍵可標一聲或直接送出首選。
- **離線切換繁簡**：輸入時點空白鍵左邊的 `繁` / `简` 就能即時切換（例如 `ㄒㄩㄝˊㄒㄧㄠˋ` →「學校」或「学校」），下次會記住你的選擇。

<details>
<summary>進階：關閉或清除注音選字記憶</summary>

「記住注音選字」預設開啟（繁體與簡體分開記錄於裝置上），再次輸入相同注音時，上次選過的字詞若在第一排候選會自動提前：

1. 到「裝置 → 鍵盤 → 鍵盤配置設定」，開啟「中文（注音） (zh_TW_bopomofo)」選單。
2. 取消勾選「記住注音選字」，或選「清除注音選字紀錄」清除紀錄。

</details>

### 🔍 隨身辭典（Pocket Dictionary）

- **隨時查字**：從頂部選單「**搜尋 → 隨身辭典**」、反白字詞點「**隨身辭典**」，或綁定手勢都能打開全螢幕辭典（不需要時可在「外掛管理」關閉）。*(曾手動裝過舊版 `zhdict.koplugin/` 的話，刪掉舊資料夾即可，歷史和收藏會保留。)*
- **連 Wi-Fi 裝教育部辭典**：打開後點「**下載官方中文辭典**」，就能直接裝《重編國語辭典修訂本（萌典）》、《國語辭典簡編本》、《教育部成語典》或《國語小字典》；裝進 `koreader/data/dict/` 後，原本的彈窗查字也會一起用到。
- **簡體、異體字、英文變化都查得到**：書裡是簡體字、異體字、兒化音，或像 `running` 這種英文變化形，沒連網也會自動幫你找回原字（如 `run`），還能看查字歷史、加收藏、點釋義裡的詞繼續追查。
- **順便裝給原廠書櫃用**：Kobo 用戶可在「管理字典 → 下載中文」一鍵裝好原廠介面也能查的繁中字典（`.kobo/custom-dict/dicthtml-TW.zip`，免改設定、免補丁）；BOOX／HyRead 也能把已下載的 StarDict 字典直接匯出到系統字典目錄。

### 🔤 繁中字型管理（tcfontman）

- **在哪裡打開**：頂部選單「**工具 → 繁中字型管理**」（不需要時可在「外掛管理」關閉）。
- **連 Wi-Fi 就能換字體**：收錄 15 款免費開源字體——包含 8 款讓簡體書直接變繁體的字體（其中 1 款附注音）、4 款純繁體質感字體，以及 3 款純繁體親子注音字體。點一下直接從字體作者官方頁面下載並自動檢查檔案完整度，裝好當場就能試讀；懶得挑的話，點首頁「`★精選`」裝那 3 套就夠看九成的書。
- **不佔兩份空間**：預設和 Kindle／Kobo 原廠書櫃共用同一個字體資料夾，原本自己放過的同名字體也能收進來一起管；不想動到原廠書櫃，也可以改存到 KOReader 專用資料夾（亦支援 Android 裝置）。

| <img src="doc/screenshots/zh-tw-tcfontman-home.png" width="240" alt="繁中字型管理主畫面（卡片式字型市集）" /> | <img src="doc/screenshots/zh-tw-tcfontman-detail.png" width="240" alt="繁中字型管理詳情頁（即時試讀預覽）" /> |
| :---: | :---: |
| **字型清單**<br />大字卡片，點 `★精選` 3 秒挑好 | **裝好當場試讀**<br />不用跳出去開書就能看效果 |

### 📚 中文書城（kaijuan）

- **在哪裡打開**：頂部選單「**搜尋 → 中文書城**」（也支援綁定手勢快速開啟或搜尋；不需要時可在「外掛管理」關閉）。
- **四大合法免費中文書源**：內建**寶島書庫（epub.tw）**、**維基文庫**、**古騰堡中文書庫**與**公開數位圖書館（Internet Archive）**，全部支援分類「逛書架」與跨源搜尋；下載前會先檢查剩餘空間，過程點螢幕就能取消，完成後一鍵「立即閱讀」並自動保留最近下載清單。
- **繁簡雙向搜尋＋私人 OPDS 書庫**：輸入繁體或簡體書名都會自動雙向查詢並去重，已下載的書籍自動標示 `✓ 已下載`；也能加入自家 Calibre／Calibre-Web／Kavita／Komga 私人 OPDS 書庫一起瀏覽下載。

| <img src="doc/screenshots/zh-tw-kaijuan-home.png" width="240" alt="中文書城找書首頁實機截圖" /> | <img src="doc/screenshots/zh-tw-kaijuan-browse.png" width="240" alt="中文書城逛書架實機截圖" /> |
| :---: | :---: |
| **找書首頁**<br />一鍵試搜與範圍切換，支援繁簡雙向查詢 | **逛書架**<br />四大合法中文書源分類瀏覽，已下載自動標記 |

## 🧩 獨立外掛（給原版 KOReader 使用者）

如果你習慣用原版 KOReader 或上游 `m-tky/koreader-tategumi`，這四支外掛也可以分開單獨安裝：

| 外掛 | 做什麼用 | 備註 |
| --- | --- | --- |
| [bopomofo.koplugin](https://github.com/aminztw/bopomofo.koplugin) | 離線大千注音鍵盤，支援繁簡切換、選字記憶與滑動標點 | 本分支已內建 |
| [pocketdictionary.koplugin](https://github.com/aminztw/pocketdictionary.koplugin) | 全螢幕離線辭典，可一鍵下載教育部辭典並支援 Kobo／BOOX／HyRead 原生字典 | 本分支已內建；獨立版 v1.3.0 起支援外掛內更新 |
| [tcfontman.koplugin](https://github.com/aminztw/tcfontman.koplugin) | 連 Wi-Fi 下載 15 款繁體、簡轉繁與注音開源字體，裝好可當場試讀 | 本分支已內建 |
| [kaijuan.koplugin](https://github.com/aminztw/kaijuan.koplugin) | 連 Wi-Fi 搜尋與瀏覽四大合法中文書源及私人 OPDS 書庫，支援繁簡雙向搜尋 | 本分支已內建 |

<a id="常見問題與回報"></a>
## ❓ 常見問題與回報

| 現象 | 先檢查 |
| --- | --- |
| Kindle 書庫沒有 **KOReaderTW** | ZIP 是否附啟動器、`KOReader-TW.sh` 是否在 `documents/`、越獄環境是否支援書庫 scriptlet |
| Kobo 的 NickelMenu 選單消失 | 是否剛自動更新韌體，或開藍牙直接點 Exit 觸發 failsafe；執行一鍵修復（`--repair-only`／`-RepairOnly`）即可恢復（詳見[Kobo 安裝](#kobo-安裝)） |
| 點開後立即退出 | 安裝包是否對應機型與韌體，以及 `koreader/koreader.sh` 路徑是否正確（勿多包一層資料夾） |
| 直排標點仍是橫向 | 確認使用內建的 **Noto Sans CJK TC** 或其他支援 `vert` 和 `vrt2` 的中日文字型，並將「字距調整」設為「最佳」 |
| 升級後沒看到注音或左上角直排手勢 | 升級會保留舊設定；請在「裝置 → 鍵盤 → 鍵盤配置」設「中文（注音） (ㄅ)」為預設，或在「輕觸與手勢」綁定左上角「切換直排閱讀」 |
| Android 無法覆蓋安裝 | 確認 APK 架構是否正確；若提示簽章不同，先備份資料再解除安裝舊版重裝 |

回報問題請附上裝置型號、韌體版本、KOReader 版本、安裝包檔名與重現步驟（Kindle 請註明啟動方式）：[前往回報](https://github.com/aminztw/koreader-tw/issues)。

## 🙏 致謝與上游專案

本分支建立於 [KOReader](https://github.com/koreader/koreader) 與 [m-tky/koreader-tategumi](https://github.com/m-tky/koreader-tategumi) 的基礎之上，並持續追蹤上游更新。若遇到本分支專屬的問題，請回報至[本專案 Issues](https://github.com/aminztw/koreader-tw/issues)，避免打擾上游維護者。

---

<a id="english"></a>
## 🌐 English

**KOReader TW** is a Traditional Chinese (Taiwan) soft fork of [m-tky/koreader-tategumi](https://github.com/m-tky/koreader-tategumi) and upstream [KOReader](https://github.com/koreader/koreader), preconfigured for e-ink readers.

- **Reading & typography**: Traditional Chinese (`zh-TW`) default UI with **Noto Sans CJK TC**, vertical EPUB (`writing-mode: vertical-rl`) with Taiwan centered vertical punctuation (`vert`/`vrt2`), automatic tate-chu-yoko (`英數縱中橫`), and right-to-left manga page order.
- **Bundled plugins**: Offline Bopomofo keyboard ([bopomofo.koplugin](https://github.com/aminztw/bopomofo.koplugin)), offline Pocket Dictionary with one-tap MOE downloads and Kobo/BOOX/HyRead native dictionary support ([pocketdictionary.koplugin](https://github.com/aminztw/pocketdictionary.koplugin)), a 15-font TC/S2T/Zhuyin open-source font manager ([tcfontman.koplugin](https://github.com/aminztw/tcfontman.koplugin)), and the KaiJuan Chinese ebook catalog ([kaijuan.koplugin](https://github.com/aminztw/kaijuan.koplugin)).
- **Device setup**: One-command Kindle and Kobo installers, with Kobo 4.45/4.46 Bluetooth exit and MTK cold-start Wi-Fi fixes built in.
- **Links**: [Latest stable](https://github.com/aminztw/koreader-tw/releases/latest) · [Development (nightly)](https://github.com/aminztw/koreader-tw/releases/tag/nightly) · [Changelog (zh-TW)](CHANGELOG.zh-TW.md) · [Issues](https://github.com/aminztw/koreader-tw/issues)
- **Upstream**: Vertical rendering and Japanese docs are maintained at [m-tky/koreader-tategumi](https://github.com/m-tky/koreader-tategumi). Please report fork-specific issues here rather than upstream.
