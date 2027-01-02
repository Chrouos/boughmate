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

住在螢幕上方的小面板，點一下就展開。音樂、Mac 狀態和 AI Agent 都在這裡。

<p align="center">
  <img src="docs/images/approval-demo.gif" width="720" alt="Codex 要求執行指令，在瀏海下方按允許後，Codex 回覆完成">
  <br>
  <a href="https://www.youtube.com/watch?v=9FHaqAD2fxQ">▶ 看 1 分鐘介紹影片（英文字幕）</a>
</p>

## 開始使用

需要 macOS 14 以上和 Apple Silicon：

```bash
brew tap chrouos/boughmate https://github.com/Chrouos/boughmate
brew install --cask chrouos/boughmate/boughmate
```

點面板展開，再點一下或按 Esc 收合。設定在選單列圖示裡，也可以在面板按右鍵打開。

<details>
<summary>更新</summary>

執行指令後，結束並重新打開 Boughmate：

```bash
brew update && brew upgrade --cask chrouos/boughmate/boughmate
```

</details>

<details>
<summary>下載 ZIP</summary>

1. 到 [Releases](https://github.com/Chrouos/boughmate/releases) 下載 `Boughmate-…-macOS-arm64.zip`。
2. 解壓縮，把 `Boughmate.app` 拖到「應用程式」。
3. 打開一次。測試版尚未經 Apple 公證，macOS 會阻擋。
4. 到「系統設定 → 隱私權與安全性」按「強制打開」。更新後可能要再做一次。[Apple 支援](https://support.apple.com/zh-hk/102445)

之後想改用 Homebrew，先結束 Boughmate，把舊的 `Boughmate.app` 丟到垃圾桶再安裝。設定會保留。

</details>

<details>
<summary>從原始碼啟動</summary>

需要 Xcode Command Line Tools：

```bash
git clone https://github.com/Chrouos/boughmate.git
cd boughmate
bash run.sh
```

</details>

## 功能

### AI Agent

支援 Codex 和 Claude Code。先照[設定指南](docs/module/ai.md)接上 Agent。

| 功能 | 做什麼 |
| --- | --- |
| [AI 額度](docs/module/ai.md) | 用圓環顯示剩餘額度和重設時間 |
| [批准](docs/module/ai.md#在瀏海批准或拒絕) | 在瀏海允許或拒絕請求，回答 Claude Code 的提問和計畫 |
| [冒險](docs/module/quest.md) | 把每個 Agent 畫成動物，點一下就切到牠那裡 |
| [開發伺服器](docs/module/dev-servers.md) | 提醒你有幾個伺服器 Agent 忘了關，讓你打開或停止 |

<p align="center">
  <img src="docs/images/quest.png" width="600" alt="冒險頁：兩隻動物各自打怪，一隻變黃等待批准，一隊動物面對巨龍">
</p>

| 冒險裡的動物 | 代表 Agent |
| --- | --- |
| 自己打怪 | 正在工作 |
| 組隊打龍 | 帶著子代理工作 |
| 變黃，頭上有驚嘆號 | 等你批准 |
| 在營地休息 | 做完了 |

### Mac 與日常

| 功能 | 做什麼 |
| --- | --- |
| 首頁 | 把小工具拖到格線上，調整位置和大小 |
| 音樂 | 控制播放，顯示[同步歌詞](docs/module/lyrics.md) |
| [系統狀態](docs/module/status.md) | 看 CPU、記憶體、磁碟、網路、電池和散熱，有風扇的 Mac 能調轉速 |
| [計時器](docs/module/timer.md) | 倒數、專注模式，以及讓 Mac 暫時不睡眠 |
| [檔案暫存](docs/module/shelf.md) | 把檔案拖到瀏海暫放，再拖到別的地方 |
| [選單列圖示](docs/module/menu-bar.md) | 瀏海自動讓開圖示，不常用的圖示可以收起來 |
| [鏡子](docs/module/mirror.md) | 視訊會議前看看自己 |
| 行事曆 | 提醒下一場行程，按「加入」進會議 |
| [像素寵物](docs/module/pet.md) | 叼信送通知，也能換成自己畫的角色 |

瀏海的位置、尺寸、背景、展開方式和快速鍵都能在設定裡調整，也支援外接螢幕。

| 首頁 | AI 額度 |
| --- | --- |
| <img src="docs/images/home.png" alt="首頁的播放控制、CPU、記憶體和 Codex 小工具"> | <img src="docs/images/ai-usage.png" alt="AI 額度頁面，顯示 Codex 與 Claude Code 範例額度"> |
| **系統狀態** | **收合時** |
| <img src="docs/images/status.png" alt="系統狀態面板的六項指標和風扇控制"> | <img src="docs/images/compact.png" alt="收合的系統狀態摘要，左側是播放中的唱片"><br><br><img src="docs/images/notification.png" alt="收合面板下方的 Codex 批准請求"> |

## 隱私

資料都留在你的 Mac 上，只有這些功能會連線：

| 功能 | 連到哪裡 |
| --- | --- |
| 同步歌詞（預設關閉） | 把曲名和演出者送到 LRCLIB |
| 設定 → 一般 | 向 GitHub 查詢最新版本 |
| Codex 額度 | 由你 Mac 上的 Codex CLI 連到 OpenAI |

用到下列功能時才需要權限：

| 功能 | 權限 | 用途 |
| --- | --- | --- |
| 行事曆 | 行事曆 | 顯示行程 |
| 鏡子 | 相機 | 只在頁面打開時顯示畫面，不會錄影 |
| 風扇轉速 | 管理員密碼 | 調整轉速 |
| [認得終端機分頁](docs/module/ai.md#認得終端機分頁) | 自動化 | 切到 Agent 的分頁，讀取分頁標題，不讀畫面內容 |
| 在其他 App 按 Esc 收合 | 輔助使用 | 接收 Esc 鍵，用快速鍵打開面板時不需要 |

音樂資訊來自 macOS 的私有介面 MediaRemote，可能隨系統更新而失效。

## 開發

```bash
bash run.sh --build-only
bash Tests/run.sh --headless
```

參考[架構](docs/architecture.md)、[開發進度](docs/handoff.md)、[發行打包](docs/release.md)和 [Commit 規範](Tests/check-commits.sh)（英文）。

感謝 [Dynamic Ledge](https://github.com/shandilyaswagat/dynamic_ledge) 啟發了瀏海互動。

## 授權

採用 [MIT 授權](LICENSE)。第三方素材與較早版本的範圍見[開源授權說明](docs/open-source.md)。

## 支持

喜歡 Boughmate 的話，可以請我喝杯珍奶。

<p align="center">
  <a href="https://chrouos.bobaboba.me"><img src="docs/images/boba.png" width="164" alt="請我喝珍奶"></a>
</p>
