# Agent 通知

Claude Code 或 Codex 的 hook 把事件送給 Boughmate，收合列右側出現通知徽章，點開後瀏海下方出現橫幅，標出事件（需要批准、已回覆）與專案資料夾名稱。批准優先顯示，其他通知排隊。

## Sub-features

- `notice-reply` `Stop` 事件顯示 `Claude 已回覆 · <資料夾>`。
- `notice-approval` `PermissionRequest` 事件顯示 `Codex 等待批准 · <資料夾>`，排在回覆前面。
- `notice-queue` 排隊的通知數以 `還有 N 則通知`（AX 值）和橫幅上的 `+N` 顯示。
- `notice-open` 點徽章展開橫幅。
- `notice-source-toggle` 「設定 → 通知 → 來源」關掉的來源不會顯示。

## How to get to it (user POV)

- 在「設定 → 通知 → 來源」打開 Claude Code 或 Codex，agent 回覆或要求批准時自動出現。
- 「設定 → 通知」的 `測試通知` 按鈕，隨機預覽批准或完成通知。

## Driving it with verify-boughmate

Preconditions:

- 以 `$V launch --display <螢幕> --pref notifications.claude -bool true --pref notifications.codex -bool true` 啟動。
- 使用者自己的 Boughmate 沒在執行，或已經告訴使用者它也會收到通知。

- **回覆完成。**執行 `echo '{"hook_event_name":"Stop","session_id":"verify-1","cwd":"/tmp/verify-project"}' | $V notify claude`。指令印出 `{}`，`$V ax tree` 出現 `AXButton label="Claude 已回覆 · verify-project"`，面板變寬容納徽章。
- **需要批准。**執行 `echo '{"hook_event_name":"PermissionRequest","session_id":"verify-2","turn_id":"t1","cwd":"/tmp/verify-approval"}' | $V notify codex`。徽章換成 `label="Codex 等待批准 · verify-approval" value="還有 1 則通知"`。
- **展開橫幅。**執行 `$V ax press "Codex 等待批准 · verify-approval"`，等 1 秒後 `$V shot notice-opened`。面板變高（內建螢幕 `460x74`），截圖有 `Codex 等待批准`、專案名稱（排隊時截成 `verify…proval`）、`+1` 和黃色驚嘆號；放不下時先拿掉相對時間。
- **排隊的下一則。**批准的橫幅收起後，徽章回到 `Claude 已回覆 · verify-project`。
- **來源關閉。**`$V stop` 後不帶 `--pref notifications.claude` 重新 `launch`，送 `echo '{"hook_event_name":"Stop","session_id":"verify-3","cwd":"/tmp/verify-off"}' | $V notify claude`。`$V ax tree | grep -c verify-off` 為 `0`。
- **Proof.**保存徽章、橫幅截圖與 `.ax.txt`，附上送出的 JSON 和 `notify` 的輸出。

## Gotchas

- Codex 事件一定要有非空的 `turn_id`，否則會被靜靜丟掉，`notify` 仍印 `{}`。Claude 事件可以省略。
- 使用者自己的實例和這個工作階段的 Claude Code hook 都走同一個分散式通知；使用者的實例開著時會一起跳出。
- 打開的橫幅過幾秒會自己收回，要在 1 秒內拍。
- `cwd` 只取最後一層資料夾名稱。橫幅放不下時先拿掉相對時間，再從中間截斷專案名稱。單則通知時 `verify-project` 和「現在」都完整顯示。
- 寵物開著時通知改由寵物叼著；驗證實例預設把寵物關掉。
- 2026-12-11 全部步驟驗證過。
