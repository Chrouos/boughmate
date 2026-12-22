# 行事曆與會議提醒

面板的行事曆頁左邊是下一場有開始時間的活動（時間、倒數、會議連結），右邊依日期列出之後的行程，整天活動也在其中。開啟會議提醒後，到了提醒時間，瀏海下方跳出一次橫幅，收合列左側顯示倒數，活動開始 5 分鐘後消失。

## Sub-features

- `calendar-page` 行事曆頁：`下一場`、標題、時間範圍、倒數、`用 Zoom 加入會議` 這類加入按鈕，以及右側依日期的清單。
- `calendar-all-day` 整天活動列在日期底下，標籤是 `整天, <標題>`。
- `calendar-visibility` 設定 → 行事曆的 `顯示的行事曆`：依帳號列出每個行事曆的開關（`AXCheckBox`，標籤是行事曆名稱）。關閉後面板、首頁和提醒立刻排除它的活動，`calendar.hidden` 存著被關閉的識別碼。
- `reminder-settings` 設定 → 行事曆的 `會議開始前提醒` 開關與 `提醒時間` 選單。
- `reminder-banner` 提醒時間到，瀏海下方出現橫幅：標題、`即將開始`／剩餘時間、開始時間、加入按鈕。
- `reminder-countdown` 收合列左側的按鈕 `<標題> N 分鐘後開始，展開行事曆`，開始後變成 `<標題> 已開始，展開行事曆`。
- `reminder-once` 同一場活動只跳一次橫幅，重新開啟 App 也不會再跳。

## How to get to it (user POV)

- 選單列 → `設定⋯` → 側欄 `行事曆`：連接行事曆、開關提醒、選提醒時間。
- 展開面板 → `App 總管` → `行事曆`（或先 `釘選行事曆` 讓它出現在分頁列）。
- 提醒出現時，按收合列左側的倒數按鈕，直接打開行事曆頁。

## Driving it with verify-boughmate

Preconditions:

- 驗證實例要有行事曆的完整取用權限。設定 → 行事曆的 `存取權限` 顯示 `已連接`；沒有時按 `連接行事曆`，系統會跳出詢問，要使用者按允許。
- 測試活動放在專用的行事曆，結束後整個刪掉。這台 Mac 沒有本機行事曆，只能建在 iCloud（會同步到使用者的其他裝置），建之前要告訴使用者。用 EventKit 寫一個小工具：建一個名為 `Boughmate 驗證` 的行事曆，加一場幾分鐘後開始、`url` 設成 Zoom 連結的活動，再加明天的整天活動和一場有時間的活動。不要設提醒（alarm）。
- 面板會一起列出使用者真實的行程，截圖只留在 `.build/verify-evidence/`，回報時不要轉述。
- 提醒期間要使用者別動滑鼠：橫幅和展開的面板都會被其他 App 的點擊收起。

- **打開提醒。**`$V ax press "設定⋯" --window menubar`、`$V ax select "行事曆" --window "Boughmate 設定"`。`$V ax press "會議開始前提醒" --role AXCheckBox --window "Boughmate 設定"`；`$V prefs calendar.meetingReminder` 讀到 `1`。
- **選提醒時間。**`$V ax press "5 分鐘前" --role AXPopUpButton --window "Boughmate 設定"`，等 0.6 秒再 `$V ax press "1 分鐘前" --role AXMenuItem --window "Boughmate 設定"`；`calendar.meetingReminderLead` 讀到 `1`。
- **行事曆頁。**`$V ax press "展開 Boughmate"`、`$V ax press "App 總管"`、`$V ax press "行事曆" --role AXButton`。看到 `下一場`、活動標題、`下午1:22 – 下午1:52` 這類時間範圍、`3分鐘後`、`用 Zoom 加入會議`；右側 `AXHeading label="明天"` 底下有 `整天, 驗證整天活動` 和 `上午10:00, 驗證明天的會`。拍 `$V shot panel-calendar`。
- **提醒橫幅。**收合面板，等到開始前 1 分鐘。`$V ax windows` 的面板變成約 `391x72`，樹裡出現 `<標題> 1 分鐘後開始，展開行事曆` 按鈕和 `AXGroup label="<標題>"` 橫幅（含 `用 Zoom 加入會議`）。剩不到 60 秒時橫幅文字是 `即將開始`。拍 `$V shot meeting-reminder`。
- **從倒數打開。**`$V ax press "<標題> 1 分鐘後開始，展開行事曆"`，面板展開在行事曆頁。收合後橫幅不再出現，只剩倒數按鈕。
- **開始後。**活動開始後標籤變成 `<標題> 已開始，展開行事曆`；`$V restart` 之後一樣只有倒數按鈕，沒有橫幅（`calendar.remindedEvent` 記著這場活動）。開始 5 分鐘後倒數按鈕消失，面板回到原寬度。
- **Proof.**保存 `panel-calendar`、`meeting-reminder`、`meeting-started` 的截圖和 `.ax.txt`，以及 `calendar.meetingReminder`、`calendar.meetingReminderLead`、`calendar.remindedEvent` 的值。
- **清理。**`$V stop`，再用 EventKit 工具刪掉 `Boughmate 驗證` 行事曆，確認 `store.calendars(for: .event)` 裡已經沒有它。

## Gotchas

- `launch` 預設關閉會議提醒，要從設定打開，不要在執行中改 `defaults`。
- 彈出選單打開後要等約 0.6 秒，選單項目才出現在輔助使用樹裡，太快會找不到。
- 使用者自己的 Boughmate 如果也開著提醒，會同時跳出同一場活動的橫幅。
- 計時器時間到和會議倒數可以同時出現在收合列左側。
- 2026-12-11 在內建螢幕驗證過行事曆頁、整天活動、提醒設定、橫幅、從倒數打開、開始後、重啟不重跳。
