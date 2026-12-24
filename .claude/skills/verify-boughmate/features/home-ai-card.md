# 首頁 AI 額度卡片

首頁的 AI 額度卡片把勾選的服務（Codex、Claude Code）放在同一張卡片。卡片太小、只放得下一項時，依設定 → AI 額度的 `空間不足時優先顯示` 決定顯示哪個服務；任何額度用到 80% 以上時，一律改顯示那個額度。

## Sub-features

- `ai-card-focus-recent` 預設 `最近使用的服務`：最後一次送出 hook 事件的服務；Claude Code 的狀態列寫入額度也算使用。都還沒用過時顯示剩最少的。
- `ai-card-focus-fixed` `剩最少的額度`、`Claude Code`、`Codex` 三個固定選項。
- `ai-card-alert` 額度用到 80% 以上（變黃或變紅）時，蓋過上面的選擇。
- `ai-card-a11y` 卡片的輔助使用名稱永遠列出所有服務的讀值。

## How to get to it (user POV)

- 展開面板 → `首頁`，卡片在使用者的首頁版面裡。
- 選單列 → `設定⋯` → 側欄 `AI 額度` → `空間不足時優先顯示`。只勾一個服務時這個選單停用。

## Driving it with verify-boughmate

Preconditions:

- 預設的首頁版面沒有小尺寸的 AI 卡片。用使用者的版面啟動：把 `notch.homeLayout` 的 JSON 轉成十六進位，`$V launch --display builtin --pref notch.homeLayout -data <hex>`；JSON 裡放一張 `{"width":2,"height":1,"kind":"codex",...}`。
- Codex 讀值來自實際的 Codex CLI；Claude Code 讀值來自 `~/Library/Application Support/Boughmate/claude-usage.json`（使用者自己的狀態列寫的，唯讀）。兩者都要有讀值才看得出差別。

- **預設。**`$V ax press "展開 Boughmate"`，等 3 秒讓 Codex 讀值到。卡片顯示 `Claude · 每週` 和剩餘百分比（驗證實例沒有 hook 事件，但 Claude 的額度檔有寫入時間）。拍 `$V shot home-ai-recent`。
- **改成剩最少。**`$V ax press "設定⋯" --window menubar`、`$V ax select "AI 額度" --window "Boughmate 設定"`、`$V ax press "最近使用的服務" --role AXPopUpButton --window "Boughmate 設定"`，等 0.7 秒，`$V ax press "剩最少的額度" --role AXMenuItem --window "Boughmate 設定"`。`$V prefs home.ai.focus` 讀到 `tightest`；首頁卡片變成用量較高的那個服務。
- **Proof.**兩張首頁截圖、`home.ai.focus` 的值、卡片按鈕的 `label`（列出所有服務）。

## Gotchas

- 卡片的 `label` 不管顯示哪個服務都列出全部讀值，要看截圖才知道畫面上是哪一個。
- 額度到 80% 會蓋過選擇；兩個服務都低於 80% 才看得出設定的差別。
- 2026-12-11 在內建螢幕驗證過預設（顯示 Claude）和改成剩最少（顯示 Codex）。
