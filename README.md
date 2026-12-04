<p align="center">
  <img src="Resources/AppIcon-transparent.png" width="144" alt="Boughmate 圖示，一隻蹲在淺藍底上的白色小鳥">
</p>

<h1 align="center">Boughmate</h1>

<p align="center">住在 MacBook 瀏海旁的工作夥伴。</p>

<p align="center">
  macOS 14+ · 目前從原始碼啟動<br>
  <a href="#開始使用">開始使用</a> ·
  <a href="#隱私與權限">隱私與權限</a> ·
  <a href="README.en.md">English</a>
</p>

---

想知道現在播的是哪一首？點一下螢幕上緣，就能看曲名、切歌或拖曳進度。開啟同步歌詞後，收合時也能在瀏海下緣看一句。

## 現在可以做什麼

- **控制正在播放的音樂。** 展開就能看曲名、演出者和封面，並播放、暫停、切歌或跳到指定位置。
- **跟著音樂看歌詞。** 開啟「設定 → 音樂 → 同步歌詞」，找到同步歌詞後，展開和收合都能看。換行可選上滑、淡入淡出或關閉轉場。
- **把面板放在順手的位置。** 可調整收合尺寸、切換播放主題，或用滑鼠停留展開。外接螢幕也適用。指定的螢幕離線時，面板會暫移到其他螢幕，重新連線後再移回去。

## 開始使用

需要 macOS 14 或更新版本，以及 Xcode Command Line Tools。這是從原始碼執行的早期版本。

```bash
git clone https://github.com/Chrouos/boughmate.git
cd boughmate
bash run.sh
```

啟動後，面板會出現在游標所在螢幕的上緣。用過「顯示螢幕」設定的話，會優先使用已儲存的螢幕。

| 操作 | 做法 |
| --- | --- |
| 展開 | 點一下面板，或在啟用滑鼠停留後把游標移到面板上。 |
| 收合 | 再點一下、按 Esc，或點面板與設定視窗以外的地方。 |
| 打開設定 | 點選單列的 Boughmate 圖示，或在面板按右鍵，再選「設定⋯」。 |
| 結束 | 從任一選單選「結束 Boughmate」，或在啟動用的終端機按 Control-C。 |

## 隱私與權限

偏好儲存在這台 Mac。Boughmate 透過 macOS 的 Now Playing 讀取本機播放資訊。同步歌詞預設關閉，開啟後才會把曲名和演出者送至 LRCLIB 查詢。

若要在其他 App 使用中按 Esc 收合，macOS 需要輔助使用權限。點擊面板或外部區域收合可以照常使用。播放器須向 macOS 回報曲目與播放位置，媒體橋接使用的私有 MediaRemote 介面也可能隨系統更新而變動。

## 開發

```bash
bash run.sh --build-only
bash Tests/run.sh --headless
```

建置結果在 `.build/`。可用 `./.build/Boughmate` 啟動上次建置的版本。登入 macOS 桌面後，執行 `bash Tests/run.sh` 可加跑視窗互動與動畫測試。

[後續規劃](docs/handoff.md) · [架構](docs/architecture.md) · [授權與第三方來源](docs/open-source.md) · [提交規則](docs/commit-conventions.md)

感謝 [Dynamic Ledge](https://github.com/shandilyaswagat/dynamic_ledge) 提供瀏海互動和 README 版面的靈感。
