# Boughmate 知識筆記

Boughmate 是住在 MacBook 瀏海位置的 macOS 選單列 App。它用 AppKit 的 `NSPanel` 畫在瀏海上，內容用 SwiftUI。展開後可以控制音樂，查看系統狀態、Codex 和 Claude Code 的額度、計時器與行事曆。收合時顯示一條摘要，右側有一隻像素寵物。

這組筆記把 `README.md`、`README.zh-TW.md`、`AGENTS.md`、`docs/` 和 `Sources/` 的內容合併成一份，重複的說明只留一處。內容以 2026-12-11 的 `main`（`62d5ec1`）為準。

## 筆記的分工

每份筆記只做一件事。要查什麼，就開對應的那份：

| 筆記 | 用途 | 什麼時候讀 |
| --- | --- | --- |
| [功能清單](features.md) | 每個功能做了什麼、哪些已實作、哪些還沒做 | 想知道某個功能的行為或進度 |
| [架構說明](architecture.md) | 程式怎麼分工、資料怎麼流動、為什麼這樣設計 | 要改程式之前 |
| [參考資料](reference.md) | 檔案位置、命令列入口、hook 事件、偏好鍵、門檻數值 | 需要查一個確切的名稱或數字 |
| [開發與發行](development.md) | 建置、測試、在實際 App 驗證、打包、commit | 要動手開發或發版 |

## 專案現況

- 版本：Early Preview。最近的預覽版見 [Releases](https://github.com/Chrouos/boughmate/releases)。
- 平台：macOS 14 以上。預覽版只提供 Apple Silicon 的 ZIP，沒有經過 Apple 公證。
- 規模：`Sources/Boughmate/` 有 49 個 Swift 檔，約 16,600 行（2026-12-22）。最大的是 `NotchController.swift`（約 2,280 行）。
- 授權：原創程式碼採 MIT。歌詞程式碼在 2026-12-22 重寫後納入，細節見[開源授權](../open-source.md)。

要重新計算規模和還沒發版的 commit，執行：

```bash
ls Sources/Boughmate/*.swift | wc -l
wc -l Sources/Boughmate/*.swift | tail -1
git log --oneline "$(git describe --tags --abbrev=0)"..HEAD | wc -l
```

## 原始文件

這組筆記是摘要。要改使用者看得到的說明時，改原始文件：

- 使用者說明：`README.md`（英文）、`README.zh-TW.md`、`docs/module/*.md`。
- 開發說明：`docs/architecture.md`、`docs/handoff.md`、`docs/release.md`、`docs/open-source.md`、`docs/commit-conventions.md`。
- 介面規範：`AGENTS.md`。
- 實際 App 的驗證步驟：`.claude/skills/verify-boughmate/`。
