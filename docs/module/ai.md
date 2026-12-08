# AI Usage 與瀏海通知

## 查看 Codex 額度

安裝 Codex CLI 並用 ChatGPT 帳號登入後，在 Boughmate 的 **App 總管**開啟 **AI Usage**。可在總管釘選分頁，也可從 **首頁 → 編輯 → 新增小工具**加上 Codex 卡片。

AI Usage 顯示目前登入的帳號、方案與 Codex 回報的使用額度，包括已用比例、剩餘額度及重設時間。開啟頁面或首頁的 Codex 卡片時，預設每 5 分鐘更新。到 **設定 → AI Usage** 可改成 1、5、10、15 或 30 分鐘，也可以按頁面右上角的重新整理按鈕。

![微雪背景下的 AI Usage 頁面，使用範例帳號與用量](../images/ai-usage.png)

## 開啟 Codex 或 Claude Code 通知

1. 開啟 Boughmate，在 **設定 → 通知**啟用想用的來源。
2. 將 `Stop` 和 `PermissionRequest` 的 hook 加到對應助理的設定檔，並將命令中的路徑換成 Boughmate 執行檔的絕對路徑。從原始碼建置時，執行檔在 `.build/Boughmate`。安裝版則在 `Boughmate.app/Contents/MacOS/Boughmate`。[Codex hook 範例](../superpowers/plans/2026-12-08-notch-notifications.md#codex-接線) · [Claude Code hook 範例](../superpowers/plans/2026-12-08-notch-notifications.md#claude-code-接線)
3. 按 **測試通知**可預覽批准或回覆橫幅。要確認 hook 有接通，可在助理中完成一輪操作，查看瀏海是否收到回覆通知。

收合時，通知會出現在瀏海下方。點一下橫幅即可收起。八秒內沒有點擊時，瀏海右側會留下最近一則未讀標記，點標記可再看摘要。收到批准提醒時，回原本的助理介面處理。

![收合面板下方的 Codex 等待批准通知](../images/notification.png)
