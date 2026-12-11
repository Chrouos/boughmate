# 面板展開與分頁

使用者點一下瀏海面板就展開，上方是分頁列（`首頁`、已釘選的 App、`App 總管`），右側是設定齒輪。再點一次、按 Esc、或點面板與設定視窗以外的地方都會收合。

## Sub-features

- `expand-click` 點擊收合列展開，按鈕標籤從 `展開 Boughmate` 變成 `收合 Boughmate`。
- `expand-menubar` 選單列的 `展開面板` 展開。
- `expand-tabs` 分頁列切換頁面。
- `expand-pin` App 總管釘選或取消釘選分頁。
- `collapse-button` 再按一次面板收合。
- `collapse-escape` Esc 收合。
- `collapse-outside` 點其他 App 收合。

## How to get to it (user POV)

- 點瀏海面板，或在「設定 → 瀏海 → 展開方式」選停留時把游標移上去。
- 選單列圖示 → `展開面板`。
- 「設定 → 瀏海 → 鍵盤快速鍵」設定的快速鍵。

## Driving it with verify-boughmate

Preconditions:

- 以 `$V launch --display <使用者實例以外的螢幕>` 啟動，`$V doctor` 沒有 `FAIL`。
- 使用者沒有在操作滑鼠：`ioreg -c IOHIDSystem | awk '/HIDIdleTime/ {print int($NF/1000000); exit}'` 大於 5000。否則先請使用者暫停。

- **展開。**執行 `$V ax press "展開 Boughmate" --role AXButton`，等 0.8 秒後執行 `$V ax windows`。內建螢幕的面板從 `460x34` 長到 `488x222`，`$V ax find "收合 Boughmate"` 找得到按鈕，分頁列有 `首頁`、`音樂`、`系統狀態`、`App 總管` 和 `設定`。拍 `$V shot expanded-home`。
- **切換分頁。**執行 `$V ax press "App 總管"`，面板變成 `480x188`，出現 `釘選 AI 額度`、`取消釘選音樂` 這類按鈕。再執行 `$V ax press "系統狀態"`，面板變成 `520x322`，截圖有 CPU、記憶體、磁碟、網路、電池、散熱六張卡片。
- **收合。**執行 `$V ax press "收合 Boughmate"`。面板回到收合尺寸。
- **選單列展開。**執行 `$V ax press "展開面板" --window menubar`。面板展開。
- **Esc。**面板所屬的 App 在前景時（例如剛從齒輪開過設定），執行 `osascript -e 'tell application "System Events" to key code 53'`。面板收合。
- **Proof.**保存展開前、展開後、每個分頁的截圖，以及每一步 `ax windows` 的面板尺寸。

## Gotchas

- 面板展開時有全域滑鼠監聽，使用者在任何其他 App 按一下就會收合。2026-12-11 使用者操作中時，展開只維持約 1–2.5 秒；閒置時則一直保持。這是正常行為，不是 bug。
- 選單列選單的文字只在打開選單時更新，透過 AX 讀到的 `展開面板`／`收合面板` 可能是舊的。判斷狀態要看面板按鈕的標籤和視窗大小。
- `系統狀態` 同時是分頁按鈕和 App 總管裡的圖塊，`ax press` 會按到第一個（分頁）；要按圖塊加 `--index 1`。
- 展開有過場動畫，立即讀尺寸會拿到中間值，至少等 0.6 秒。
- 網路卡片在頁面剛打開時顯示 `—`，要等第二次採樣。
- 沒驗證點其他 App 收合，因為那需要真的點別的 App。
- 2026-12-11 展開、分頁、齒輪、收合、選單列展開、Esc 驗證過。
