# 編輯首頁

使用者在首頁按 `編輯`，面板變高並露出 6×6 的格線。卡片可以拖曳移動、拉右下角縮放、用右鍵選單微調或移除，也能從小工具列新增。`復原` 逐步退回這次編輯的變更，`完成` 或 Esc 結束編輯。版面立刻存下，重新開啟後保留。

## Sub-features

- `home-edit-enter` `編輯` 變成 `完成`，出現格線、`新增小工具`、`復原上一個變更` 和每張卡片的 `移除<名稱>`。
- `home-edit-add` 從小工具列點選新增，放在第一個空位。
- `home-edit-drag` 拖曳卡片移到別的格子。
- `home-edit-resize` 拉右下角縮放。
- `home-edit-menu` 右鍵選單的 `往左移`、`往右移`、`往上移`、`往下移`、`加寬`、`縮窄`、`加高`、`縮短`。
- `home-edit-remove` 移除卡片。
- `home-edit-undo` 復原這次編輯的上一個變更；結束編輯後紀錄清空。
- `home-edit-exit` `完成` 或 Esc 結束編輯，面板仍展開。
- `home-edit-persist` 重新開啟 App 後版面不變。

## How to get to it (user POV)

- 展開面板 → `首頁` → 左上角 `編輯`。
- 首頁沒有任何卡片時，按 `新增首頁卡片`。

## Driving it with verify-boughmate

Preconditions:

- 以 `$V launch --display <使用者實例以外的螢幕>` 啟動，不帶 `notch.homeLayout`，版面就是預設的音樂、CPU、記憶體。`$V doctor` 沒有 `FAIL`。
- 每段操作前先 `$V wait-idle`，並把整段寫成一個指令連續執行。使用者在別處按一下，面板就會收合、編輯結束，這時從 **進入編輯** 重來。
- 版面一律用 `$V prefs notch.homeLayout` 讀，印出每張卡片的 `kind`、`column`、`row`、`width`、`height`。

- **進入編輯。**`$V ax press "展開 Boughmate" --role AXButton`，等 0.7 秒，`$V ax press "編輯"`。`$V ax windows` 第一個視窗從 `488x222` 變成 `488x516`（內建螢幕），出現 `AXButton label="完成"`、`新增小工具`（值 `可新增 9`，沒有風扇的 Mac 是 8）、`移除音樂`、`移除CPU`、`移除記憶體`。拍 `$V shot home-edit`。
- **新增。**`$V ax press "新增小工具"`，等 0.4 秒，出現 `新增電池`、`新增計時器` 等按鈕。`$V ax press "新增計時器"`。版面多了 `timer`，在 `column 0, row 2`，寬 2。
- **右鍵選單。**`$V ax menu "CPU*" "縮窄"`。`cpu` 的 `width` 從 3 變 2。再 `$V ax menu "CPU*" "往下移"`，`cpu` 的 `row` 變 2，計時器被讓到 `row` 1。
- **復原。**`$V ax press "復原上一個變更"`。`cpu` 回到 `row` 1，計時器回到 `row` 2。
- **移除。**`$V ax press "移除記憶體"`。版面沒有 `memory`。
- **拖曳移動。**`$V wait-idle` 成功後執行 `$V ax drag "CPU*" 156 0`（一欄約 78 點，兩欄是 156）。`cpu` 的 `column` 從 0 變 2。前後各拍一張。
- **拖曳縮放。**`$V ax drag "CPU*" 78 0 --corner`。`cpu` 的 `width` 從 2 變 3，`column` 不變。
- **結束。**`$V ax press "完成"`。`$V ax tree | grep -c "移除"` 是 0，`完成` 變回 `編輯`，面板縮回剛好放得下卡片的高度。Esc 的路徑：再進一次編輯，執行 `osascript -e 'tell application "System Events" to key code 53'`，結果相同，而且面板仍展開。
- **重新開啟。**`$V restart` 後 `$V prefs notch.homeLayout` 不變，展開後看到同樣的卡片。
- **Proof.**保存 `home-edit`、每個變更前後的截圖與 `.ax.txt`，附上每一步的 `notch.homeLayout`。

## Gotchas

- 卡片按鈕的標籤帶著即時讀值，例如 `CPU, 44%, 平均 41%`，要用 `"CPU*"` 比對開頭。音樂卡片和計時器卡片沒有單一標籤，用 `移除音樂` 這類按鈕定位。
- `ax menu` 有時會先打開面板自己的選單（`設定⋯`、`結束 Boughmate`），指令會關掉它再試，所以一次可能要 1–3 秒。放不下的移動是停用的，指令會回報 `is disabled`。
- `復原` 停用時 `ax press` 仍然不報錯。要在同一次編輯裡先做一個變更，再看版面有沒有退回。
- 編輯期間 Esc 是全域快速鍵，使用者在別的 App 按 Esc 會被攔走，做完就按 `完成`。
- `ax drag` 會移動使用者的游標，結束後放回原位。
- 從小工具列拖到格線、放不下時的 `放不下` 提示、放下時不彈回原位的動畫，還沒在實際 App 驗證過；動畫由 `Tests/HomeDragCheck.swift` 檢查。
- 2026-12-30 在內建螢幕驗證過其他全部步驟。
