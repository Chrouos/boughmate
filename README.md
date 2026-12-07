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

Boughmate 把音樂控制和 Mac 狀態放在螢幕上緣。點開可以切歌、調整進度或查看系統總覽，收合後也能瞄一眼目前播放的曲目或想看的數據。

<p align="center">
  <img src="docs/images/home.png" width="488" alt="Boughmate 首頁，左側是有進度條和播放控制的音樂卡，右側是記憶體、CPU 和散熱卡片">
</p>

## 現在可以做什麼

- **編排自己的首頁。** 按「編輯」就能新增、移動及調整卡片尺寸。音樂卡有足夠空間時會顯示上一首、下一首和可拖曳的進度條。也可從「總管」把常用頁面釘到分頁列。
- **看 Mac 狀態。** Status 一次顯示 CPU、記憶體、電池、散熱、磁碟可用空間和網路上下行速率。正常數值用綠色提示，低電量、磁碟空間不足或過熱時會變色。
- **自訂收合預覽。** 自動模式播放時優先顯示音樂，其餘時間顯示狀態。也可固定預覽類別，在「設定 → Status」挑選指標。收合尺寸小時只顯示圖示，放大後會增加讀值、標籤或進度條。開啟「在收合面板左側顯示唱片」後，播放中會在面板左側看到轉動的唱片，即使主面板固定顯示 Status。
- **跟著音樂看歌詞。** 在「設定 → 音樂」開啟同步歌詞，找到歌詞後可在展開或收合時顯示。同一頁也能調整唱片、播放面板主題和歌詞換行方式。
- **把面板放在順手的位置。** 支援內建瀏海與外接螢幕，可設定點擊或滑鼠停留展開，並在「設定 → 瀏海」調整收合寬度與厚度。

<p align="center">
  <img src="docs/images/status.png" width="520" alt="Boughmate Status 展開後的六項系統數據">
  <br>
  <img src="docs/images/compact.png" width="515" alt="收合的 Status 摘要，左側有獨立唱片，右側是選取的系統指標">
</p>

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
