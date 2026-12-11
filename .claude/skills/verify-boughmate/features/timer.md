# 計時器

使用者從選單列或計時器頁選一個長度開始倒數。倒數時收合列左側出現縮小中的圓餅與剩餘分鐘，時間到會響鈴並顯示鈴鐺；倒數在重新開啟後仍會繼續。

## Sub-features

- `timer-start-menubar` 選單列 `計時器` 底下的 `1 分`…`25 分` 開始倒數。
- `timer-compact` 收合列顯示倒數。
- `timer-pause-cancel` 選單列在倒數中換成 `暫停`、`取消`。
- `timer-persist` 重新啟動 App 後倒數仍在。

## How to get to it (user POV)

- 選單列圖示 → `計時器` → 選一個長度。
- 在 App 總管釘選計時器，展開面板的計時器頁。
- 首頁的計時器卡片。

## Driving it with verify-boughmate

Preconditions:

- 以 `$V launch --display <螢幕>` 啟動，`$V doctor` 沒有 `FAIL`。提示音已由 `launch` 設為 `none`。

- **開始倒數。**執行 `$V ax press "1 分" --window menubar`。`$V ax tree --window menubar` 的 `計時器` 子選單變成 `暫停`、`取消`，收合列出現 `label="計時器"` 的元素，值是剩餘時間；`$V shot timer-running`。
- **暫停。**執行 `$V ax press "暫停" --window menubar`。項目變成 `繼續`，剩餘時間不再減少（隔兩秒讀兩次）。
- **保存。**執行 `$V prefs` 確認有進行中倒數的鍵，記下來；`stop` 會刪除網域，所以要驗證重新開啟，只能結束程序後不清網域直接再啟動，這個流程目前 helper 不支援。
- **取消。**執行 `$V ax press "取消" --window menubar`。子選單回到五個長度，收合列沒有計時器。
- **Proof.**保存倒數中與取消後的截圖、`.ax.txt` 和選單列樹。

## Gotchas

- 倒數會改變收合列的寬度與位置，驗證尺寸前先取消倒數。
- `1 分` 到期會觸發時間到的狀態，即使靜音也會顯示鈴鐺。要拍倒數中的畫面就在一分鐘內完成。
- 這個功能的步驟是依原始碼寫的，尚未實際跑過；第一次跑完請修正並移除這一行。
