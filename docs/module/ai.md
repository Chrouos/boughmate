# AI Usage 與瀏海通知

## 查看 Codex 額度

安裝 Codex CLI 並用 ChatGPT 帳號登入後，在 Boughmate 的 **App 總管**開啟 **AI Usage**。可在總管釘選分頁，也可從 **首頁 → 編輯 → 新增小工具**加上「AI 額度」卡片。

AI Usage 為 Codex 和 Claude Code 各顯示一排：左側是方案與上次更新時間，右側是每個額度的已用比例、剩餘額度及重設時間。把游標停在 Codex 名稱上，可看到目前登入的帳號。剩餘額度在 20% 以下時圓環和卡片轉黃，10% 以下轉紅，與 Status 的電量警示一致。實際顯示哪些額度由各服務回報決定。部分方案只有每週額度，沒有 5 小時額度，這時頁面只會顯示每週額度。

首頁只有一張「AI 額度」卡片，會列出 Codex 和 Claude Code。到 **設定 → AI Usage** 可選擇卡片要顯示哪些服務，至少保留一個。小卡片只顯示最吃緊的一項，加寬後並排每個額度，加高後再加上進度條與重設時間。

開啟頁面或首頁的 AI 額度卡片時，Codex 用量預設每 5 分鐘更新。到 **設定 → AI Usage** 可改成 1、5、10、15 或 30 分鐘，也可以按頁面右上角的重新整理按鈕。

![微雪背景下的 AI Usage 頁面，使用範例帳號與用量](../images/ai-usage.png)

## 查看 Claude Code 額度

在 Claude Code 的使用者設定 `~/.claude/settings.json` 加入 `statusLine`，並換上 Boughmate 執行檔的絕對路徑。安裝版的常見路徑如下。原始碼版本請使用專案下的 `.build/Boughmate`。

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
2. 將 `Stop` 和 `PermissionRequest` 的 hook 加到對應助理的設定檔，並將命令中的路徑換成 Boughmate 執行檔的絕對路徑。從原始碼建置時，執行檔在 `.build/Boughmate`。安裝版則在 `Boughmate.app/Contents/MacOS/Boughmate`。[Codex hook 範例](../superpowers/plans/2026-12-08-notch-notifications.md#codex-接線) · [Claude Code hook 範例](../superpowers/plans/2026-12-08-notch-notifications.md#claude-code-接線)
3. 按 **測試通知**可預覽批准或回覆橫幅。要確認 hook 有接通，可在助理中完成一輪操作，查看瀏海是否收到回覆通知。

收到通知時，瀏海右側的像素寵物會叼著信。點寵物可查看來源與內容。在 **設定 → 通知** 可開啟自動橫幅，並調整橫幅尺寸與風格。收到批准提醒時，回原本的助理介面處理。

## 設定寵物

在 **設定 → 寵物** 可以預覽內建雪雀或選擇自訂角色。寵物的底色跟著 **設定 → 瀏海** 選的背景，看起來和瀏海是同一塊面板。

### 什麼時候出現哪個動作

寵物一次只做一個動作。同時符合多個條件時，依表格由上往下，取第一個符合的動作。「雪雀」欄是內建雪雀在設定頁顯示的動作名稱。

| 動作 | 雪雀 | 出現時機 | 持續多久 |
| --- | --- | --- | --- |
| `mail` | 叼信 | Codex 或 Claude Code 送來新通知，或還有未讀通知。需開啟「由寵物叼信提醒」。 | 收到通知的前 1.2 秒播放動畫，之後停在叼信的畫面，直到打開通知。點寵物會開信。 |
| `poke` | 戳一下 | 沒有通知時點一下寵物。角色沒有提供 `poke` 時，點擊沒有反應。 | 每格各播一次後結束。雪雀 8 格、每格 120 毫秒，約 1 秒。 |
| `run` | 飛行 | Status 連續 4 秒出現以下任一狀況：CPU 使用率達 90%、散熱狀態為「過熱」、電池未充電且電量 10% 以下、磁碟可用空間 5% 以下。 | 1.2 秒。之後即使狀況持續，也要隔 60 秒才會再出現。 |
| `walk` | 雙腳跳步 | Codex 或 Claude Code 有任一工作階段正在處理。`UserPromptSubmit` hook 開始，`Stop`、`SessionEnd` 或 Codex 的 `Interrupt` hook 結束。 | 直到所有工作階段都結束。 |
| `sleep` | 閉眼縮身睡覺 | 以上都不符合，也就是閒置時。 | 持續到其他條件成立。 |

若要讓寵物跟著助理的工作狀態活動，可把原本的 `--codex-notify` 或 `--claude-notify` 命令也註冊為 `UserPromptSubmit` 和 `SessionEnd` hook。既有的 `Stop` hook 會結束工作狀態。Codex 也可加上 `Interrupt` hook，在手動中斷時結束工作狀態。若助理被強制結束、沒送出結束事件，工作狀態會在開始 3 小時後自動清除。

瀏海收進螢幕上緣，或開啟系統的「減少動態效果」時，寵物會停在固定畫面，不播放動畫，但仍會依上表切換動作。

### 寵物大小

「寵物大小」最小 24 點，最大到收合橫條放得下的高度。寵物不會超出橫條，展開面板時也維持同樣大小。在有實體瀏海的螢幕顯示 Status 收合摘要時，上限就是瀏海高度。其他情況可在 **設定 → 瀏海** 加厚橫條，讓寵物變大。

### 自製像素寵物

1. 複製一份 [自訂寵物 JSON 範例](../examples/custom-pet.json)，改成自己的 `id` 和顯示名稱 `name`。
2. 修改 `motions` 中的像素格。`#` 代表白色，`.` 代表透明。畫布 `size` 可選 8 至 32，每一格圖都必須有 `size` 列、每列 `size` 個字元。內建雪雀使用 20。
3. 在 **設定 → 寵物 → 開啟寵物資料夾**，把 JSON 放進 `~/Library/Application Support/Boughmate/Pets/`。按 **重新載入寵物**，再從角色選單選取，就能預覽。

| 欄位 | 格式 |
| --- | --- |
| `version` | 目前填 `1`。 |
| `id` | 唯一識別碼，最多 64 字元，可用英數字、連字號及底線。內建雪雀使用 `snowSparrow`。 |
| `name` | 角色名稱，最多 60 字。 |
| `motions` | 必備 `sleep`、`walk`、`run`、`mail`。可另外提供 `poke` 來設定點擊反應。每個動作的 `frames` 可放 1 到 16 格。 |
| 動作選填欄位 | `label` 自訂動作名稱，例如把 `walk` 顯示為「跳步」。`frameMilliseconds` 設定每格停留時間，可用 80 到 2000 毫秒。 |

分享時傳這一份 JSON 就好。重複的 ID 或不合規格的檔案會列在「未載入的檔案」。刪除正在使用的自訂角色後重新載入，會暫時切回內建角色。

內建角色從專案的 [`Resources/Pets/`](../../Resources/Pets/) 載入，格式與自訂角色相同。要新增或修改內建角色，直接在這個資料夾新增或編輯 JSON。從原始碼建置或重新打包時，腳本會同步整個資料夾。

![收合面板下方的 Codex 等待批准通知](../images/notification.png)
