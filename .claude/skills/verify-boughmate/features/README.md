# Boughmate 驗證地圖

這個資料夾是驗證 Boughmate 使用者行為的維護來源。驅動 App 之前先讀這份索引，再以對應的功能檔當作操作步驟。

## 基準前提

- 在 repo 根目錄設定 `V=.claude/skills/verify-boughmate/bin/verify-boughmate`。
- `$V build` 之後的建置版本要等於 `HEAD`，`Sources/` 沒有比建置更新。
- 用 `$V launch --display <螢幕>` 啟動，偏好寫在獨立的 `io.github.chrouos.boughmate.verify` 網域，介面語言為 `zh-TW`。
- `$V doctor` 沒有 `FAIL`，而且列出的其他 Boughmate 實例不在你要驗證的螢幕上。
- 絕不驅動不是這次 `launch` 啟動的實例。

## 操作慣例

- 每個步驟都從基準狀態開始，除非該功能的前提另有說明。
- 優先用 `ax press`、`ax select`、`ax increment` 這類輔助使用動作。`ax click`／`ax hover` 會移動使用者的游標，只在動作無效時使用。
- 指令照字面執行，引號內的標籤不要改。
- 需要不同偏好時，`$V stop` 之後帶 `--pref` 重新 `launch`。不要在執行中改 `defaults`。
- 清理時不刪證據。

## 證明與略過的回報

- 記錄使用者的操作和產生的狀態，不只最後的畫面。
- 介面的證明包含 `$V shot` 產生的截圖和 `.ax.txt`，以及相關元素的 `@x,y 寬x高`。
- 改設定的證明要另外讀一次存下的值（`$V prefs <key>`），並確認實際面板有變。
- 每個證據都註明功能 ID 和使用的入口。
- 走不到的路徑要回報嘗試的指令和缺少的前提。
- 不能把略過的入口說成已經從另一條路徑驗證過。

## 功能檔格式

每個功能檔以 H1 標題開頭，接一段說明使用者看到的行為，再依序使用四個 H2：

1. `Sub-features`：每個行為一行，附短 ID。
2. `How to get to it (user POV)`：列出使用者的每個入口。
3. `Driving it with verify-boughmate`：先寫 `Preconditions:`，再用帶標題的項目把每個使用者動作配上確切的指令和看得到的結果。
4. `Gotchas`：會浪費時間或讓驗證失效的陷阱。

地圖只寫使用者路徑、穩定的標籤、需要的狀態、指令和看得到的證明，不寫實作細節。

## 功能

- [收合摘要尺寸](./collapsed-summary-size.md)：設定 → 瀏海的摘要寬度、厚度、恢復自動尺寸，以及資訊密度如何隨空間變化。2026-12-11 在內建與外接螢幕驗證過最窄、最薄、預設、最寬、最厚與恢復。
- [設定視窗](./settings-window.md)：從選單列與面板齒輪開啟設定、切換分類、尺寸連結、切換語言。2026-12-11 驗證過。
- [面板展開與分頁](./panel-expand.md)：展開、分頁切換、收合、Esc。2026-12-11 驗證過，點其他 App 收合除外。
- [Agent 通知](./agent-notifications.md)：Claude Code／Codex 的 hook 事件、批准優先、排隊與來源開關。2026-12-11 驗證過。
- [計時器](./timer.md)：從選單列啟動、暫停、重新開啟後保存、取消。2026-12-11 驗證過，時間到除外。
