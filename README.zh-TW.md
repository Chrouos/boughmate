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
看看正在播放的音樂、Mac 的狀態和 Codex 額度，也可以把常用的小工具放在首頁。

<p align="center">
  <img src="docs/images/home.png" width="488" alt="Boughmate 首頁的播放控制、CPU、記憶體和 Codex 小工具">
</p>

## 小小的空間，大大的用途

- 🎧 **聽點音樂** — 切歌、調整進度、旋轉唱片，還能看看同步歌詞。
- 🌱 **照顧你的 Mac** — CPU、記憶體、電池、散熱、磁碟與網路狀態，一眼掌握。
- 🧩 **打造自己的首頁** — 從小工具預覽點選或拖曳卡片到格線，再調整位置和尺寸。
- 📊 **查看 AI 額度** — Codex 與 Claude Code 各佔一排，已用比例、剩餘額度和重設時間一目了然；快用完時圓環會轉黃、轉紅。首頁的「AI 額度」卡片可同時列出兩個服務。[Claude Code 接線](docs/module/ai.md#查看-claude-code-額度)
- 🐤 **養一隻像素寵物** — 待在瀏海右側，閒置時睡覺、助理工作時跳步、Mac 吃緊時飛一下，收到 Codex 或 Claude Code 的通知會叼信給你。也能自己畫角色。[動作與自製寵物](docs/module/pet.md)
- 🐦 **安靜地陪著你** — 收合時也能顯示音樂與系統資訊，不佔用多餘的桌面空間。
- ✨ **照你的習慣生活** — 自訂面板尺寸、顯示位置、互動方式與音樂主題，支援外接螢幕。

<p align="center">
  <img src="docs/images/status.png" width="520" alt="展開的 Status 面板顯示六項系統指標">
  <br>
  <img src="docs/images/compact.png" width="348" alt="收合的 Status 摘要，左側顯示播放中的唱片">
</p>

<p align="center">
  <img src="docs/images/ai-usage.png" width="488" alt="使用微雪背景的 AI Usage 頁面，顯示 Codex 範例額度">
  <br>
  <img src="docs/images/notification.png" width="348" alt="收合面板下方的 Codex 等待批准通知">
</p>

截圖來自原始碼建置，Codex 帳號和用量為範例資料。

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

啟動後，就能在螢幕上方找到我了！

| 想做什麼？ | 怎麼做？ |
| --- | --- |
| 打聲招呼 | 點擊面板，或將滑鼠停在上方（需啟用） |
| 讓我安靜一下 | 再點一下、按 Esc 或點擊外部 |
| 調整我的樣子 | 右鍵面板或從選單列開啟設定 |
| 今天先到這裡 | 選擇結束 Boughmate。如果是從終端機啟動，也可以按 Control-C。 |

### 調整面板

- **設定 → 一般**可指定螢幕、查看面板目前所在的螢幕，也可選擇 English、繁體中文或日本語。語言會套用到面板、選單與設定，重新啟動後會保留。
- **設定 → 一般 → 檢查更新**會比對目前建置與 GitHub 上最新的原始碼提交。若要更新已安裝的 App，可從 Releases 下載新版。
- **設定 → 瀏海**可選自動、音樂、狀態或不顯示收合內容。自動模式會在播放音樂時顯示音樂，其餘時間顯示狀態摘要。也可以選擇點擊或停留展開，或開啟自動隱藏，讓面板在游標移到螢幕上緣中央時出現。
- **設定 → 瀏海 → 背景主題**提供經典黑、霧面玻璃、透明面與微雪。
- **設定 → Status**可勾選要顯示的指標，並拖曳上方的範例預覽交換位置。按「調整摘要尺寸」可前往瀏海頁調整寬度與厚度，或恢復依螢幕和指標計算的自動尺寸。有實體瀏海時，部分指標可在游標停留後顯示於瀏海下方的補充列。
- **設定 → 寵物**可開關寵物、選擇角色並預覽每個動作。寵物和左側唱片的大小會跟著收合橫條的厚度，底色跟著瀏海的背景主題。
- **設定 → 通知**可在**橫幅 → 動畫**選擇：玻璃反光、柔和淡入、俐落滑入、微彈展開或靜態。切換時會預覽一次橫幅。
- **設定 → 音樂**可選擇同步歌詞的位置、換行效果、收合唱片和播放面板主題。主題選單旁會顯示當前的色票。

### 設定 Codex 用量與通知

從 **App 總管**開啟 **AI Usage**。Boughmate 透過本機 Codex CLI 讀取已登入的 ChatGPT 帳號用量，Claude Code 的額度則由 statusLine 回報。把游標停在 Codex 名稱上可看到登入的帳號。AI Usage 或首頁 AI 額度卡片顯示時，Codex 用量預設每 5 分鐘更新。到 **設定 → AI Usage** 可調整間隔，以及首頁卡片要顯示哪些服務。

先到 **設定 → 通知**按「測試通知」，確認橫幅的樣式。平常通知由寵物叼信，點寵物即可展開橫幅；也可以在**橫幅**開啟「收到時自動展開」。要接收實際通知，再開啟想用的來源並設定完成與批准事件的 hook。[用量與通知設定指南](docs/module/ai.md)

## 隱私與權限

小鳥沒有偷看你生活的習慣

- 個人偏好儲存在本機
- 音樂資訊透過 macOS Now Playing 取得
- 同步歌詞預設關閉。開啟後，Boughmate 會把曲名與演出者送至 LRCLIB 查詢。
- AI Usage 透過本機 Codex app server 取得帳號和額度資訊。通知 hook 透過 macOS 分散式通知傳送事件類型與識別碼。
- 在使用其他 App 時透過 Esc 收合面板，需要 macOS 輔助使用權限。媒體橋接使用的 MediaRemote 介面可能隨 macOS 更新而變更。

## 授權

Boughmate 的原創核心採用 [MIT 授權](LICENSE)。歌詞實作的來源與授權仍待確認，適用範圍見[開源授權說明](docs/open-source.md)。
