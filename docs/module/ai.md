# AI Usage 與瀏海通知

像素寵物的動作與自製方式見 [像素寵物](pet.md)。

## 查看 Codex 額度

安裝 Codex CLI 並用 ChatGPT 帳號登入後，在 Boughmate 的 **App 總管**開啟 **AI Usage**。可在總管釘選分頁，也可從 **首頁 → 編輯 → 新增小工具**加上「AI 額度」卡片。

AI Usage 為 Codex 和 Claude Code 各顯示一排：上方是方案與上次更新時間，下方是每個額度的圓環。圓環和中間的數字是剩餘額度，旁邊列出已用比例及重設時間。首頁卡片也以剩餘額度為主。把游標停在 Codex 名稱上，可看到目前登入的帳號。剩餘額度在 20% 以下時圓環和卡片轉黃，10% 以下轉紅，與 Status 的電量警示一致。實際顯示哪些額度由各服務回報決定。部分方案只有每週額度，沒有 5 小時額度，這時頁面只會顯示每週額度。

首頁只有一張「AI 額度」卡片，會列出 Codex 和 Claude Code。到 **設定 → AI Usage** 可選擇卡片要顯示哪些服務，至少保留一個。小卡片只顯示最吃緊的一項，加寬後並排每個額度，加高後再加上進度條與重設時間。

開啟頁面或首頁的 AI 額度卡片時，Codex 用量預設每 5 分鐘更新。到 **設定 → AI Usage** 可改成 1、5、10、15 或 30 分鐘，也可以按頁面右上角的重新整理按鈕。

![微雪背景下的 AI Usage 頁面，使用範例帳號與用量](../images/ai-usage.png)

## 查看 Claude Code 額度

在 **設定 → AI Usage → Claude Code** 按「設定狀態列」，Boughmate 會把 `statusLine` 寫進 `~/.claude/settings.json`，指向目前執行中的 Boughmate，原檔另存為 `settings.json.boughmate-backup`。已有其他狀態列時不會覆蓋，請從按鈕選單複製設定手動串接。手動設定時，加入下列 `statusLine` 並換上 Boughmate 執行檔的絕對路徑。安裝版的常見路徑如下。原始碼版本請使用專案下的 `.build/Boughmate`。

```json
{
  "statusLine": {
    "type": "command",
    "command": "'/Applications/Boughmate.app/Contents/MacOS/Boughmate' --claude-usage"
  }
}
```

如果已有自訂狀態列，可在既有腳本中把收到的同一份 JSON 也傳給上述命令，並將該命令的 stdout 導向 `/dev/null` 以保留原來的顯示。

設定後，在使用支援方案的 Claude Code 工作階段取得第一個回覆，接著到 **App 總管 → AI Usage** 查看已用比例、剩餘額度和重設時間。Claude Code 提供資料時才更新，頁面會標出上次更新時間。最近一次收到的額度保存在本機 `~/Library/Application Support/Boughmate/claude-usage.json`。

## 開啟 Codex 或 Claude Code 通知

1. 開啟 Boughmate，在 **設定 → 通知**啟用想用的來源。
2. 打開來源時，Boughmate 會把 hook 加進對應的設定檔（Codex 為 `~/.codex/hooks.json`，Claude Code 為 `~/.claude/settings.json`），保留其他設定與 hook，原檔另存為 `.boughmate-backup`。尚未設定或指向其他位置的 Boughmate 時，來源旁會出現「設定 hook」或「更新 hook」。設定檔不是有效的 JSON 時不會修改，請從按鈕選單複製設定。手動設定時，將下方的 hook 加到設定檔，並將命令中的路徑換成 Boughmate 執行檔的絕對路徑。從原始碼建置時，執行檔在 `.build/Boughmate`。安裝版則在 `Boughmate.app/Contents/MacOS/Boughmate`。
3. 按 **測試通知**可預覽批准或回覆橫幅。要確認 hook 有接通，可在助理中完成一輪操作，再回到 **設定 → 通知**：每個來源下方會顯示「上次收到事件」的時間。顯示「尚未收到事件」代表該助理的 hook 還沒設定好，這時也不會出現該來源的通知。

收到通知時，瀏海右側的[像素寵物](pet.md)會叼著信。點寵物可查看來源、專案與內容。在 **設定 → 通知** 可開啟自動橫幅，並選擇橫幅出現的風格。收到批准提醒時，回原本的助理介面處理。Boughmate 只讀取事件類型、工作階段和回合識別碼，以及助理工作資料夾的名稱，不會讀取對話內容。工作資料夾是家目錄或磁碟根目錄時不顯示專案。

一次只顯示一則通知，其餘的排在後面，橫幅會顯示「+數量」，信封右上角也會出現小圓點：

- 批准提醒優先。其他工作階段的回覆不會蓋掉還沒看過的批准提醒，而是排在它後面。
- 同一個工作階段的新事件會取代舊的，例如批准後的回覆會收掉原本的批准提醒。
- 看完或收回目前這則通知後，下一則會接著出現。每則通知收到 60 秒後就會收起，最多排 8 則。

![收合面板下方的 Codex 等待批准通知](../images/notification.png)

### 各事件的用途

| Hook 事件 | 用途 | 必要 |
| --- | --- | --- |
| `Stop` | 回覆完成時送出通知，並結束寵物的工作狀態。 | 是 |
| `PermissionRequest` | 等待批准時送出通知。 | 是 |
| `UserPromptSubmit` | 送出提示時讓寵物開始跳步。 | 選用 |
| `SessionEnd` | 工作階段結束時讓寵物回去休息。 | 選用 |
| `Interrupt` | 僅 Codex。手動中斷時讓寵物回去休息。 | 選用 |

### Codex

在使用者層級的 `~/.codex/hooks.json` 加入下列設定。不需要寵物跟著工作時，可省略選用的事件。已有其他 hooks 時，把 handler 加進對應事件的陣列。加好後在 Codex 執行 `/hooks` 檢查並信任這些 hook。[Codex Hooks](https://learn.chatgpt.com/docs/hooks)

```json
{
  "hooks": {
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
    ],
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
    "UserPromptSubmit": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --codex-notify",
            "async": true
          }
        ]
      }
    ],
    "SessionEnd": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --codex-notify",
            "async": true
          }
        ]
      }
    ],
    "Interrupt": [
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

### Claude Code

在 `~/.claude/settings.json` 加入下列設定。不需要寵物跟著工作時，可省略選用的事件。已有其他 hooks 時，把 handler 加進對應事件的陣列。Claude 通知使用自己的圖示與顏色，不會顯示成 Codex。

```json
{
  "hooks": {
    "Stop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --claude-notify",
            "timeout": 5
          }
        ]
      }
    ],
    "PermissionRequest": [
      {
        "matcher": "*",
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --claude-notify",
            "timeout": 5
          }
        ]
      }
    ],
    "UserPromptSubmit": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --claude-notify",
            "timeout": 5
          }
        ]
      }
    ],
    "SessionEnd": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --claude-notify",
            "timeout": 5
          }
        ]
      }
    ]
  }
}
```
