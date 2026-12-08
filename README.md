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
  <a href="README.en.md">English</a>
</p>

---

## 嗨，我是 Boughmate！

平常安靜地待在螢幕上方，需要我的時候，點一下就好
看看正在播放的音樂、Mac 的狀態，或是打造一個屬於自己的小空間。

<p align="center">
  <img src="docs/images/home.png" width="488" alt="Boughmate Home">
</p>

## 小小的空間，大大的用途

- 🎧 **聽點音樂** — 切歌、調整進度、旋轉唱片，還能看看同步歌詞。
- 🌱 **照顧你的 Mac** — CPU、記憶體、電池、散熱、磁碟與網路狀態，一眼掌握。
- 🧩 **打造自己的首頁** — 自由新增、移動、縮放卡片，把喜歡的功能放在順手的位置。
- 🐦 **安靜地陪著你** — 收合時也能顯示音樂與系統資訊，不佔用多餘的桌面空間。
- ✨ **照你的習慣生活** — 自訂面板尺寸、顯示位置、互動方式與音樂主題，支援外接螢幕。

<p align="center">
  <img src="docs/images/status.png" width="520" alt="System Status">
  <br>
  <img src="docs/images/compact.png" width="515" alt="Compact Mode">
</p>

展開時，是你的工作空間
收起來得時候，就是一隻安靜的小鳥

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

## 隱私與權限

小鳥沒有偷看你生活的習慣

- 個人偏好儲存在本機
- 音樂資訊透過 macOS Now Playing 取得
