# Agent 通知

Claude Code 或 Codex 的 hook 把事件送給 Boughmate，瀏海下方會出現橫幅，標出事件（需要批准、回覆完成）與專案資料夾名稱。批准優先顯示，其他通知排隊，橫幅會標示還有幾則。

## Sub-features

- `notice-reply` `Stop` 事件顯示「回覆完成」橫幅。
- `notice-approval` `PermissionRequest` 事件顯示需要批准，並優先於回覆。
- `notice-queue` 多則通知排隊，標籤附上 `· +N`。
- `notice-source-toggle` 「設定 → 通知 → 來源」關掉的來源不會顯示。

## How to get to it (user POV)

- 在「設定 → 通知 → 來源」打開 Claude Code 或 Codex，agent 回覆或要求批准時自動出現。
- 「設定 → 通知」的 `測試通知` 按鈕，隨機預覽批准或完成通知。

## Driving it with verify-boughmate

Preconditions:

- 以 `$V launch --display <螢幕> --pref notifications.claude -bool true --pref notifications.codex -bool true` 啟動。
- 先告訴使用者：通知是 macOS 分散式通知，使用者自己的 Boughmate 也會收到並顯示。

- **回覆完成。**執行 `echo '{"hook_event_name":"Stop","session_id":"verify-1","cwd":"/tmp/verify-project"}' | $V notify claude`。指令印出 `{}`；`$V ax tree` 出現包含 `verify-project` 的按鈕標籤；`$V shot notice-reply`。
- **需要批准。**執行 `echo '{"hook_event_name":"PermissionRequest","session_id":"verify-2","cwd":"/tmp/verify-project"}' | $V notify codex`。批准的橫幅排在回覆前面，標籤附上 `· +1` 或 `$V ax tree` 的值為 `還有 1 則通知`。
- **來源關閉。**`stop` 後不帶 `notifications.claude` 重新 `launch`，再送一次回覆事件。`$V ax tree` 沒有新的通知標籤。
- **Proof.**保存橫幅截圖與 `.ax.txt`，附上送出的 JSON 和 `notify` 的輸出。

## Gotchas

- 使用者自己的實例會一起收到，若它開著同一個來源也會跳出橫幅並響提示音。先跟使用者確認再做。
- `cwd` 只取最後一層資料夾名稱顯示。
- 寵物開著時通知會讓寵物叼著，不會自動展開橫幅；驗證實例預設把寵物關掉。
- 這個功能的步驟是依原始碼寫的，尚未實際跑過；第一次跑完請修正標籤並移除這一行。
