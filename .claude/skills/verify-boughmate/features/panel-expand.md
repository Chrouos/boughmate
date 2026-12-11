# 面板展開與分頁

使用者點一下瀏海面板就展開，上方是分頁選擇器（`首頁`、已釘選的 App、`App 總管`），右上角是設定齒輪。再點一次、按 Esc、或點面板與設定視窗以外的地方都會收合。

## Sub-features

- `expand-click` 點擊收合列展開，按鈕標籤從 `展開 Boughmate` 變成 `收合 Boughmate`。
- `expand-menubar` 選單列的 `展開面板` 展開，項目變成 `收合面板`。
- `expand-tabs` 分頁選擇器切換頁面。
- `collapse-outside` 點其他 App 收合。
- `collapse-escape` Esc 收合。

## How to get to it (user POV)

- 點瀏海面板，或在「設定 → 瀏海 → 展開方式」選停留時把游標移上去。
- 選單列圖示 → `展開面板`。
- 「設定 → 瀏海 → 鍵盤快速鍵」設定的快速鍵。

## Driving it with verify-boughmate

Preconditions:

- 以 `$V launch --display <使用者實例以外的螢幕>` 啟動，`$V doctor` 沒有 `FAIL`。
- 使用者沒有在操作滑鼠：`ioreg -c IOHIDSystem | awk '/HIDIdleTime/ {print int($NF/1000000); exit}'` 大於 5000。否則先請使用者暫停。

- **展開。**執行 `$V ax press "展開 Boughmate" --role AXButton`，等 0.6 秒後執行 `$V ax windows`。面板從 `352x32` 左右長到約 `488x222`，`$V ax find "收合 Boughmate"` 找得到按鈕。立刻 `$V shot expanded-home`。
- **切換分頁。**執行 `$V ax press "App 總管"`，再 `$V shot expanded-app-manager`。內容換成 App 總管；用 `$V ax tree` 確認分頁選擇器裡的按鈕。
- **選單列展開。**收合後執行 `$V ax press "展開面板" --window menubar`。面板展開，`$V ax tree --window menubar` 的第一項變成 `收合面板`。
- **收合。**執行 `$V ax press "收合 Boughmate"`。面板回到收合尺寸。
- **Proof.**保存展開前、展開後、切換分頁後的截圖，以及每一步 `ax windows` 的面板尺寸。

## Gotchas

- 面板展開時有全域滑鼠監聽，使用者在任何其他 App 按一下就會收合。2026-12-11 使用者操作中時，展開只維持約 1–2.5 秒。這是正常行為，不是 bug；請在閒置時驗證。
- `ax click` 也會送出真的滑鼠按下事件，不會被當成「外部點擊」，但會移動使用者的游標。
- 展開有過場動畫，立即讀尺寸會拿到中間值，至少等 0.6 秒。
- 使用者的 Codex／Claude Code 送來通知時，面板的狀態也可能改變。
- 尚未完整跑過分頁切換和 Esc；第一次跑完請更新這份檔案。
