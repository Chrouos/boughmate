# 冒險

冒險頁把每個工作中的 Agent 畫成一隻動物：用工具時打怪、帶著子代理時面對巨龍、做完後睡在帳篷前。沒有人工作時，下方是本週的工作時間、各專案的完成次數與等級，以及 hook 狀態。

## Sub-features

- `quest-empty` 沒有 Agent 時顯示 `目前沒有 Agent 在工作`。
- `quest-fight` Agent 用工具時出現動物、怪物和動作泡泡，例如 `執行 npm test`。
- `quest-party` 有子代理時顯示 `2 隻一起做` 和巨龍，每個子代理有自己的標籤。
- `quest-rest` 做完後動物回到營地，升級時顯示新等級。
- `quest-log` `本週完成 N 輪`、工作時間圖和各專案的次數。
- `quest-hooks` hook 需要更新或設定時的提示。

## How to get to it (user POV)

- 展開面板 → `App 總管` → `冒險`。
- 在 App 總管釘選後，直接按分頁列的 `冒險`。

## Driving it with verify-boughmate

Preconditions:

- 以 `$V launch --display <使用者實例以外的螢幕> --pref notifications.codex -bool true --pref notifications.claude -bool false --pref notch.pinnedApps -array 樹屋 音樂` 啟動。`樹屋` 是冒險頁存檔用的名稱。
- 用 Codex 事件驅動，畫面才不會混進使用者正在跑的 Claude Code 工作階段。
- 先設定共用欄位：`S='"session_id":"verify-q1","turn_id":"t1","cwd":"/tmp/verify-quest"'`。
- 每次讀畫面前確認面板還開著，收合了就再執行 **打開**。

- **打開。**`$V ax press "展開 Boughmate" --role AXButton`，等 0.7 秒，`$V ax press "冒險" --role AXButton`。
- **開始工作。**`echo "{\"hook_event_name\":\"UserPromptSubmit\",$S}" | $V notify codex`，再送 `echo "{\"hook_event_name\":\"PreToolUse\",$S,\"tool_name\":\"Bash\",\"tool_input\":{\"command\":\"npm test\"}}" | $V notify codex`。樹裡出現 `AXButton label="verify-quest · Codex · 執行 npm test · 剛剛 · Lv.1 · 再 1 輪升級"`。拍 `$V shot quest-fight`，有動物、怪物和泡泡。
- **組隊。**`echo "{\"hook_event_name\":\"SubagentStart\",$S,\"agent_id\":\"h1\",\"agent_type\":\"Explore\"}" | $V notify codex`。標籤結尾多了 `2 隻一起做`，並出現 `AXUnknown label="Explore"`。拍 `$V shot quest-party`，對手變成巨龍。
- **做完。**依序送 `{"hook_event_name":"SubagentStop",…,"agent_id":"h1"}` 和 `{"hook_event_name":"Stop",…}`，等 5 秒。出現 `目前沒有 Agent 在工作`、`本週完成 1 輪`，以及 `AXButton label="verify-quest · 做完了，在休息 · 升級了 Lv.2 · 再 3 輪升級"`。`$V prefs quest.wins` 有一筆值為 `1`。拍 `$V shot quest-rest`。
- **Proof.**保存 `quest-fight`、`quest-party`、`quest-rest` 的截圖與 `.ax.txt`，附上送出的事件和 `quest.wins`。

## Gotchas

- **不要按 `更新 hook` 或 `設定 hook`。**它會把使用者真正的 `~/.claude/settings.json` 或 `~/.codex/hooks.json` 改成指向驗證實例。
- 使用者的 hook 指向他們自己的 Boughmate，所以驗證實例一定顯示 `hook 需要更新`，這是正常的。因此也看不到火堆旁的「思考中」：要 hook 狀態是已安裝才會出現。
- 收合時面板有另一種標籤 `Codex · verify-quest · 工作中`，不是冒險頁的動物。
- 動物的標籤有即時的經過時間，比對時用 `"verify-quest*"`。
- 按動物會切換到事件來源的 App 和終端機分頁，會搶走焦點。
- 等待批准、體力條、超過 6 個 Agent 和窄面板還沒驗證過。批准卡片的驅動方式見 [Agent 通知](./agent-notifications.md)。
- 2026-12-30 在內建螢幕驗證過上面全部步驟。
