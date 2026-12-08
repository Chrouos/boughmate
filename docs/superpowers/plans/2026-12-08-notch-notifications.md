# 瀏海通知實作計畫

- 驗證最新通知立即取代上一則、重複的回覆事件只顯示一次，以及收回後只保留最近一則未讀。
- 在收合瀏海下方顯示新通知，在右側顯示未讀標記，沿用螢幕錨點與現有尺寸設定。
- 在「設定 → 通知」提供來源開關。
- 加入本機 Codex Stop hook，驗證事件傳遞、建置及既有測試。

## Codex 接線

先建置並執行 Boughmate，前往「設定 → 通知」開啟 Codex 通知。原始碼建置的執行檔在 `.build/Boughmate`，安裝版的執行檔在 `Boughmate.app/Contents/MacOS/Boughmate`。

在本機 Codex 的使用者層級 `hooks.json`（預設為 `~/.codex/hooks.json`） 加入下列 Stop 與 PermissionRequest handler。若已有其他 hooks，把 handler 加進對應的現有事件陣列。將路徑換成 Boughmate 執行檔的絕對路徑，再於 Codex 使用 `/hooks` 檢查並信任該 hook。 [Codex Hooks](https://learn.chatgpt.com/docs/hooks)

```json
{
  "hooks": {
    "PermissionRequest": [
      {
        "matcher": "*",
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --codex-notify",
            "async": true
          }
        ]
      }
    ],
    "Stop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --codex-notify",
            "async": true
          }
        ]
      }
    ]
  }
}
```

等待批准會亮起黃色驚嘆號，請回 Codex 處理批准或拒絕。該輪結束時，回覆通知會取代這則批准提醒。Boughmate 接收本機事件時只使用事件類型、工作階段和回覆識別碼。提示與最近一則未讀保留在執行中的 App。

一般回覆中的問題和結構化問答都會留在 Codex。單獨的結構化問答走 app-server 的 `item/tool/requestUserInput`。 [Codex App Server](https://learn.chatgpt.com/docs/app-server)

AI Usage 顯示目前登入帳號、方案、用量百分比與重設時間。頁面開啟時預設每 5 分鐘更新，也可在「設定 → AI Usage」更改間隔或按頁面的重新整理按鈕。查詢透過同一個本機 `codex app-server` 的 `account/read` 和 `account/rateLimits/read` 執行。 [Codex App Server](https://learn.chatgpt.com/docs/app-server#auth-endpoints)

## Claude Code 接線

在「設定 → 通知」開啟 Claude 通知，再於 `~/.claude/settings.json` 的 `Stop` 與 `PermissionRequest` 加入下列 handler。Claude 通知使用自己的圖示與顏色，不會顯示成 Codex。

```json
{
  "type": "command",
  "command": "'/absolute/path/to/Boughmate' --claude-notify",
  "timeout": 5
}
```

新通知會從瀏海下方落下，顯示來源、狀態與經過時間。點一下即收回；未點擊時八秒後縮回瀏海右側的未讀標記，點標記會再次落下摘要。
