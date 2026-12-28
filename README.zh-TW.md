<p align="center">
  <img src="Resources/AppIcon-transparent.png" width="144" alt="Boughmate">
</p>

<h1 align="center">Boughmate</h1>

<p align="center">住在 MacBook 瀏海旁的小夥伴</p>

<p align="center">
  macOS 14+ · Early Preview<br>
  <a href="#開始使用">開始使用</a> ·
  <a href="#隱私">隱私</a> ·
  <a href="README.md">English</a>
</p>

---

平常安靜地待在螢幕上方，點一下就展開：音樂、Mac 狀態和 AI 額度都在這裡。收起來時，也能繼續看著正在播的歌或挑好的指標。

<p align="center">
  <img src="docs/images/approval-demo.gif" width="720" alt="Codex 要求執行指令，在瀏海下方按允許後，Codex 回覆完成">
  <br>
  <a href="https://www.youtube.com/watch?v=9FHaqAD2fxQ">▶ 看 1 分鐘介紹影片（英文字幕）</a>
</p>

## 功能

- 🧩 **首頁** — 把小工具拖到格線上，自由調整位置和大小。
- 🎧 **音樂** — 播放控制、旋轉唱片和同步歌詞。[同步歌詞](docs/module/lyrics.md)
- 🌱 **系統狀態** — CPU、記憶體、電池、散熱、磁碟與網路，收合時也看得到。有風扇的 Mac 還能調整轉速。[系統狀態](docs/module/status.md)
- 📊 **AI 額度** — 用圓環顯示 Codex 與 Claude Code 的剩餘額度，助理完成時會通知你，等待批准時可以直接在瀏海允許或拒絕，也能回答 Claude Code 的提問、接受或退回計畫。[設定指南](docs/module/ai.md)
- ⚔️ **冒險** — 助理是出門冒險的動物：自己工作的打怪，帶著子代理的組隊打龍，等你批准的會變黃，做完的打倒怪物、回帳篷休息，還會升級、收集怪物圖鑑。可以直接回答請求，點一下就切到牠的 App。[冒險](docs/module/ai.md#冒險)
- ⏱️ **計時器與保持喚醒** — 倒數和專注模式，時間到會跳出橫幅，也能讓 Mac 在一段時間內不睡眠。[計時器](docs/module/timer.md)
- 📥 **檔案暫存** — 把檔案拖到瀏海暫放，之後再拖到別的資料夾或 App。[檔案暫存](docs/module/shelf.md)
- 🪞 **鏡子** — 視訊會議前看看自己的樣子，相機只在打開頁面時開著。[鏡子](docs/module/mirror.md)
- 📅 **行事曆** — 下一場行程和「加入」會議按鈕，開始前會提醒，也可以選擇要顯示哪些行事曆。
- 🐤 **像素寵物** — 閒著會睡、助理工作時跳步，還會叼信送通知。[像素寵物](docs/module/pet.md)
- ✨ **照你的習慣** — 支援外接螢幕、點擊或停留展開、鍵盤快速鍵、四種背景主題，以及全螢幕時自動隱藏。

<p align="center">
  <img src="docs/images/home.png" width="488" alt="Boughmate 首頁的播放控制、CPU、記憶體和 Codex 小工具">
</p>

<p align="center">
  <img src="docs/images/status.png" width="520" alt="展開的系統狀態面板顯示六項系統指標和風扇控制">
  <br>
  <img src="docs/images/compact.png" width="352" alt="收合的系統狀態摘要，左側顯示播放中的唱片">
</p>

<p align="center">
  <img src="docs/images/ai-usage.png" width="488" alt="使用微雪背景的 AI 額度頁面，顯示 Codex 與 Claude Code 範例額度">
  <br>
  <img src="docs/images/notification.png" width="419" alt="收合面板下方的 Codex 等待批准通知，列出指令和允許、拒絕按鈕">
</p>

## 開始使用

**Homebrew**（Apple Silicon）：

```bash
brew tap chrouos/boughmate https://github.com/Chrouos/boughmate
brew install --cask chrouos/boughmate/boughmate
```

測試版尚未經 Apple 公證。用 Homebrew 安裝時會移除 macOS 加在下載檔案上的標記，所以第一次開啟和更新後都不會被阻擋。

原本用 ZIP 安裝的話，先結束 Boughmate，把舊的 `Boughmate.app` 丟到垃圾桶再安裝，否則 Homebrew 會因為 App 已經存在而停下。設定會保留。

更新時執行下面的指令，再結束並重新打開 Boughmate：

```bash
brew update && brew upgrade --cask chrouos/boughmate/boughmate
```

**下載：**到 [Releases](https://github.com/Chrouos/boughmate/releases) 下載 `Boughmate-…-macOS-arm64.zip`（Apple Silicon），解壓縮後把 `Boughmate.app` 拖到「應用程式」。測試版尚未經 Apple 公證，第一次開啟時 macOS 會阻擋：先打開一次，再到「系統設定 → 隱私權與安全性」按「強制打開」。更新後可能要再做一次。[Apple 支援](https://support.apple.com/zh-hk/102445)

**從原始碼啟動**（需要 Xcode Command Line Tools）：

```bash
git clone https://github.com/Chrouos/boughmate.git
cd boughmate
bash run.sh
```

點面板展開，再點一下或按 Esc 收合。從選單列圖示或在面板按右鍵開啟「設定⋯」。

## 隱私

資料都留在你的 Mac 上，例外和權限只有這些：

- 同步歌詞（預設關閉）會把曲名和演出者送到 LRCLIB 查詢。
- 打開「設定 → 一般」時，會向 GitHub 查詢最新版本。
- Codex 額度透過你 Mac 上的 Codex CLI 讀取，它會連線到 OpenAI。
- 第一次使用行事曆和鏡子時，會要求行事曆和相機權限。行程不會上傳，畫面不會錄影。
- 調整風扇轉速需要輸入管理員密碼。
- 「認得終端機分頁」（預設關閉）需要自動化權限，只會問終端機哪個分頁在前面，並切到助理的分頁。
- 在其他 App 裡按 Esc 收合需要輔助使用權限；用快速鍵打開時不需要。
- 音樂資訊來自私有的 MediaRemote 介面，可能隨 macOS 更新而改變。

## 開發

```bash
bash run.sh --build-only
bash Tests/run.sh --headless
```

參考[架構](docs/architecture.md)、[開發進度](docs/handoff.md)、[發行打包](docs/release.md)和 [Commit 規範](docs/commit-conventions.md)（英文）。

感謝 [Dynamic Ledge](https://github.com/shandilyaswagat/dynamic_ledge) 啟發了瀏海互動。

## 授權

採用 [MIT 授權](LICENSE)。第三方素材與較早版本的範圍見[開源授權說明](docs/open-source.md)。

## 支持

喜歡 Boughmate 的話，可以請我喝杯珍奶。

<p align="center">
  <a href="https://chrouos.bobaboba.me"><img src="docs/images/boba.png" width="164" alt="請我喝珍奶"></a>
</p>
