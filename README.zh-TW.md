<p align="center">
  <img src="Resources/AppIcon-transparent.png" width="144" alt="Boughmate">
</p>

<h1 align="center">Boughmate</h1>

<p align="center">
  住在 MacBook 瀏海旁的小夥伴<br>
  陪你工作、聽歌，順便照顧你的 Mac
</p>

<p align="center">
  macOS 14+ · Early Preview<br>
  <a href="#開始使用">開始使用</a> ·
  <a href="#隱私與權限">隱私與權限</a> ·
  <a href="README.md">English</a>
</p>

---

## 嗨，我是 Boughmate！

平常安靜地待在螢幕上方，需要我的時候，點一下就好
看看正在播放的音樂、Mac 的狀態和 AI 額度，也可以把常用的小工具放在首頁。

<p align="center">
  <img src="docs/images/home.png" width="488" alt="Boughmate 首頁的播放控制、CPU、記憶體和 Codex 小工具">
</p>

## 小小的空間，大大的用途

- 🎧 **聽點音樂** — 切歌、調整進度、旋轉唱片，還能看看同步歌詞。
- 🌱 **照顧你的 Mac** — CPU、記憶體、電池、散熱、磁碟與網路狀態，一眼掌握。
- 🧩 **打造自己的首頁** — 從小工具預覽點選或拖曳卡片到格線，再調整位置和尺寸。多數卡片能縮到一格，只留圖示和簡短讀值；磁碟和網路需要顯示單位，最少兩格。
- 📊 **查看 AI 額度** — Codex 與 Claude Code 各佔一排。圓環顯示剩餘額度，旁邊是已用比例和重設時間；快用完時圓環會轉黃、轉紅。首頁的「AI 額度」卡片可同時列出兩個服務。[設定指南](docs/module/ai.md)
- ⏱️ **倒數計時** — 從總管釘選「計時器」或加到首頁，選好時間就開始。計時中，收合橫條左側會以逐漸縮小的圓餅顯示剩餘分鐘；時間到會響一聲並顯示鈴鐺。關掉 App 再開也會接著倒數。切到「專注」可以一輪一輪專注和休息。[計時器與提示音](docs/module/timer.md)
- ☕ **保持喚醒** — 從選單列選 30 分鐘、1 小時、2 小時或一直開，期間螢幕不會因為閒置而睡眠。收合橫條左側會出現咖啡杯，點一下就關閉。App 總管裡有自己的頁面，也可以加到首頁，點卡片開關。[保持喚醒](docs/module/timer.md#保持喚醒)
- 📅 **下一場行程** — 從總管釘選「行事曆」或加到首頁，允許取用行事曆後，會顯示下一場有時間的活動、剩餘時間，以及 Zoom、Google Meet、Teams 等會議的「加入」按鈕，旁邊依日期列出之後的行程，整天活動也在其中。活動開始前，瀏海下方會跳出橫幅並響一聲，提前幾分鐘可在「設定 → 行事曆」調整。行程只在這台 Mac 上讀取。
- 🐤 **養一隻像素寵物** — 待在瀏海右側，閒置或電池快沒電時睡覺、助理工作時跳步、Mac 吃緊時一直飛，收到 Codex 或 Claude Code 的通知會叼信給你。也能自己畫角色。[動作與自製寵物](docs/module/pet.md)
- 📬 **分得出是哪個專案** — 通知會標出助理所在的專案資料夾。批准提醒在你看過之前不會被其他工作階段的回覆蓋掉，也不會自動消失，後面還有幾則會顯示在橫幅上。**AI 額度**頁會列出進行中的工作階段，哪個在等你批准一眼就看得到。按通知上的 App 圖示，就會切回助理所在的終端機或編輯器。
- ⌨️ **用鍵盤叫我** — 在「設定 → 瀏海」選一組快速鍵，在任何 App 都能開關面板。用快速鍵打開時，⌘1–⌘8 切換分頁、Esc 收合，不需要輔助使用權限。
- 🐦 **安靜地陪著你** — 收合時也能顯示音樂與系統資訊，不佔用多餘的桌面空間。全螢幕看影片時也可以讓我先躲起來。
- ✨ **照你的習慣生活** — 自訂面板尺寸、顯示位置、互動方式與音樂主題，支援外接螢幕。

<p align="center">
  <img src="docs/images/status.png" width="520" alt="展開的系統狀態面板顯示六項系統指標">
  <br>
  <img src="docs/images/compact.png" width="348" alt="收合的系統狀態摘要，左側顯示播放中的唱片">
</p>

<p align="center">
  <img src="docs/images/ai-usage.png" width="488" alt="使用微雪背景的 AI 額度頁面，顯示 Codex 與 Claude Code 範例額度">
  <br>
  <img src="docs/images/notification.png" width="348" alt="收合面板下方的 Codex 等待批准通知">
</p>

截圖來自原始碼建置，帳號、用量與讀值都是範例資料。執行 `bash Tests/run.sh DocScreenshots` 可重新產生首頁、系統狀態與 AI 額度截圖。

展開時，是你的工作空間
收起來的時候，就是一隻安靜的小鳥

## 開始使用

### 下載測試版

目前的測試版支援 macOS 14 以上的 Apple Silicon Mac。

1. 到 [GitHub Releases](https://github.com/Chrouos/boughmate/releases)，在測試版的 **Assets** 下載 `Boughmate-…-macOS-arm64.zip`。
2. 解壓縮，把 `Boughmate.app` 拖到「應用程式」，再從 Finder 開啟。

測試版尚未經 Apple 公證，首次開啟時 macOS 可能會顯示警告或阻擋。 [Apple 支援](https://support.apple.com/zh-hk/102445)

### 從原始碼啟動

需要 macOS 14 以上與 Xcode Command Line Tools。

```bash
git clone https://github.com/Chrouos/boughmate.git
cd boughmate
bash run.sh
```

啟動後，就能在螢幕上方找到我了！第一次開啟會打開設定，顯示簡短的「開始使用」說明和輔助使用權限。

| 想做什麼？ | 怎麼做？ |
| --- | --- |
| 打聲招呼 | 點擊面板，或將滑鼠停在上方（需啟用） |
| 用鍵盤找我 | 按「設定 → 瀏海」選好的快速鍵 |
| 讓我安靜一下 | 再點一下、按 Esc 或點擊外部 |
| 調整我的樣子 | 右鍵面板或從選單列開啟設定 |
| 今天先到這裡 | 選擇結束 Boughmate。如果是從終端機啟動，也可以按 Control-C。 |

### 調整面板

- **設定 → 一般**可指定螢幕、查看面板目前所在的螢幕，也可選擇 English、繁體中文或日本語。語言會套用到面板、選單與設定，重新啟動後會保留。打包好的 App 可在這裡開啟「登入時開啟」。
- **設定 → 一般 → 檢查更新**：下載的 App 會比對 GitHub 上最新的發行版，有新版時直接附上下載按鈕；從原始碼建置的版本則比對 `main` 最新的提交。
- **設定 → 瀏海**決定收合時的樣子與互動方式：
  - **收合時顯示**：自動、音樂、狀態、AI 額度或不顯示。自動模式在播放音樂時顯示音樂，其餘時間顯示狀態摘要；AI 額度以同樣的摘要版面顯示 Codex 與 Claude Code 的剩餘額度。
  - **展開方式**：點擊或停留展開。開啟自動隱藏時，面板在游標移到螢幕上緣中央時才出現。
  - **全螢幕時隱藏**：全螢幕 App 或影片蓋住螢幕時，把面板收到頂端。
  - **鍵盤快速鍵**：在任何 App 開關面板。
  - **背景主題**：經典黑、霧面玻璃、透明面與微雪。
- **設定 → 系統狀態**可勾選要顯示的指標，包括 Codex、Claude 的額度，並拖曳上方的範例預覽交換位置。按「調整摘要尺寸」可前往瀏海頁調整寬度與厚度，或恢復依螢幕和指標計算的自動尺寸。有實體瀏海時，部分指標可在游標停留後顯示於瀏海下方的補充列。
- **設定 → 寵物**可開關寵物、選擇角色並預覽每個動作。寵物和左側唱片的大小會跟著收合橫條的厚度，底色跟著瀏海的背景主題。
- **設定 → 通知**可在**橫幅 → 動畫**選擇：玻璃反光、柔和淡入、俐落滑入、微彈展開或靜態。切換時會預覽一次橫幅。**提示音**可為批准、回覆、計時器和會議提醒各選一個音效。
- **設定 → 音樂**可選擇同步歌詞的位置、換行效果、收合唱片和播放面板主題。主題選單旁會顯示當前的色票。[同步歌詞說明](docs/module/lyrics.md)

### 設定 AI 用量與通知

從 **App 總管**開啟 **AI 額度**。Boughmate 透過本機 Codex CLI 讀取已登入的 ChatGPT 帳號用量，Claude Code 的額度則由 statusLine 回報。把游標停在 Codex 名稱上可看到登入的帳號。AI 額度頁面或首頁卡片顯示時，Codex 用量預設每 5 分鐘更新。到 **設定 → AI 額度** 可調整間隔，以及首頁卡片要顯示哪些服務。

Claude Code 的額度要在 **設定 → AI 額度 → Claude Code** 按「設定狀態列」。

想在助理回覆完成或等待批准時收到通知：

1. 到 **設定 → 通知 → 來源**，打開想用的助理。Boughmate 會把 hook 加進助理的設定檔，保留檔案裡的其他設定，原檔另存為 `.boughmate-backup`。
2. 使用 Codex 時，在 Codex 執行 `/hooks` 檢查並信任它們。
3. 按「測試通知」預覽橫幅。在**橫幅**可選擇動畫，或開啟「收到時自動展開」。

平常通知由寵物叼信，點寵物即可展開橫幅。想自己改檔案時，可從設定按鈕的選單複製設定。[用量與通知設定指南](docs/module/ai.md)

## 隱私與權限

小鳥沒有偷看你生活的習慣

- 個人偏好儲存在本機
- 音樂資訊透過 macOS Now Playing 取得
- 同步歌詞預設關閉。開啟後，Boughmate 會把曲名與演出者送至 LRCLIB 查詢。
- AI 額度頁面透過本機 Codex app server 取得帳號和額度資訊。通知 hook 透過 macOS 分散式通知傳送事件類型、識別碼與助理工作資料夾的名稱。
- 用滑鼠打開面板後，要在其他 App 中按 Esc 收合，需要 macOS 輔助使用權限；用快速鍵打開時不需要。媒體橋接使用的 MediaRemote 介面可能隨 macOS 更新而變更。
- 「全螢幕時隱藏」只讀取視窗的位置與層級，不需要螢幕錄製權限。螢幕睡眠時會暫停系統狀態採樣。

## 開發

```bash
bash run.sh --build-only
bash Tests/run.sh --headless
```

編譯產物放在 `.build/`，執行 `./.build/Boughmate` 可啟動上次的建置。在已登入的 macOS 桌面執行 `bash Tests/run.sh`，會一併跑視窗互動與動畫檢查。GitHub Actions 會在每個 pull request 執行建置與 headless 檢查。

### 文件

| 功能說明 | 開發參考 |
| --- | --- |
| [系統狀態](docs/module/status.md) | [架構](docs/architecture.md) |
| [同步歌詞](docs/module/lyrics.md) | [開發進度與後續規劃](docs/handoff.md) |
| [AI 額度與瀏海通知](docs/module/ai.md) | [發行打包](docs/release.md) |
| [計時器與提示音](docs/module/timer.md) | [開源授權](docs/open-source.md) |
| [像素寵物](docs/module/pet.md) | [Commit 規範](docs/commit-conventions.md)（英文） |

感謝 [Dynamic Ledge](https://github.com/shandilyaswagat/dynamic_ledge) 啟發了瀏海互動與 README 版面。

## 授權

Boughmate 的原創核心採用 [MIT 授權](LICENSE)。歌詞實作的來源與授權仍待確認，適用範圍見[開源授權說明](docs/open-source.md)。
