# 開發與發行

所有指令都在 repo 根目錄執行。需要 macOS 14 以上和 Xcode Command Line Tools。CI 用 `macos-26` 和 Xcode 26，因為原始碼用到 Swift 6.2 的 `@concurrent`。

## 建置與啟動

1. 執行 `bash run.sh`，建置後直接啟動。
2. 只要建置，執行 `bash run.sh --build-only`。產物是 `.build/Boughmate`。
3. 要啟動上次的建置，執行 `./.build/Boughmate`。

`run.sh` 讀三個環境變數。`BOUGHMATE_RELEASE_BUILD=1` 由 `package-release.sh` 設定，平常不用自己設。

| 變數 | 預設 | 用途 |
| --- | --- | --- |
| `BOUGHMATE_BUILD_DIR` | `.build` | 產物位置 |
| `BOUGHMATE_BUNDLE_ID` | `io.github.chrouos.boughmate.source` | Bundle ID，也決定 `UserDefaults` 網域 |
| `BOUGHMATE_RELEASE_BUILD` | `0` | 設成 `1` 時做發行用的建置 |

## 跑測試

測試不是 XCTest，是一組小程式，直接呼叫 App 的程式碼。`Tests/run.sh` 把 App 編譯一次成程式庫，每個檢查各自編譯後連結它，再依序執行。

- 在已登入的桌面跑全部：`bash Tests/run.sh`。包含視窗互動和動畫檢查，約 1 分半（2026-12-22 在 M1 Pro 實測 86 秒）。
- 只跑不需要視窗的部分（CI 跑的就是這組）：`bash Tests/run.sh --headless`。
- 只跑某幾個：`bash Tests/run.sh CodexUsageCheck LocalizationCheck`。

| 檢查 | 範圍 |
| --- | --- |
| `PreferencesCheck` | 偏好的遷移、優先順序、邊界、保存 |
| `LocalizationCheck` | 翻譯完整、沒有多餘、`%@` 和 `%d` 的順序一致 |
| `LyricsCheck` | 歌詞解析與對時 |
| `StatusCheck` | 系統狀態採樣與格式化 |
| `FanCheck` | 風扇設定、輔助程序的連線、過熱與失敗時交回系統 |
| `CalendarCheck` | 行程排序、整天活動、會議連結、提醒時機 |
| `NotificationCheck` | hook 事件、排隊、hook 寫入 |
| `TerminalTabCheck` | 終端機分頁的辨認、安靜與切換，不會送事件給終端機 |
| `QuestCheck` | 動作的簡稱、子代理與批准狀態、站位、動物、等級、勝利、剛做完的助理與每週時間 |
| `FullScreenCheck` | 全螢幕偵測 |
| `CodexUsageCheck` | Codex 和 Claude Code 額度、首頁 AI 卡片的選擇 |
| `UpdateCheck` | 檢查更新 |
| `SystemMediaCheck` | 媒體橋接（Objective-C） |
| `InteractionCheck` | 面板互動，需要桌面 |
| `MotionCheck` | 動畫，需要桌面 |
| `HomeDragCheck` | 首頁編輯時放開卡片的移動路徑，需要桌面 |

每個檢查的偏好放在暫時的 `Boughmate.check.<UUID>` 網域。`Tests/run.sh` 結束時刪掉這些檔案，10 秒後在背景再刪一次，因為 `cfprefsd` 會在檢查結束後 1 到 3 秒才把清空的檔案寫回磁碟。

## 重新產生文件截圖

執行 `bash Tests/run.sh DocScreenshots`。它用範例資料產生 `docs/images/` 的首頁、系統狀態、AI 額度、冒險、收合預覽和通知截圖。後兩張要用真實面板，會在有瀏海的螢幕上出現幾秒；沒有這種螢幕時會略過。

冒險截圖會另外裁出 `quest-*.png` 四張小圖，用在[冒險](../module/quest.md)頁。

改了內建角色後，執行 `bash Tests/run.sh PetImages`，重新產生 `docs/images/pets/` 的動圖和彩色畫格圖解。

`docs/images/approval-card.png` 是 `BOUGHMATE_PREVIEW_ONLY=approval bash Tests/run.sh PagePreview` 產生的 `card-script-zh-TW.png`，`approval-card-en.png` 是同一次產生的 `card-script-en.png`。

## 中英文文件

`ai.md`、`pet.md`、`quest.md` 在 `docs/module/en/` 有英文版。改了其中一種語言，就在同一次提交改另一種。英文介面的用詞以 `Resources/Localization/en.lproj/Localizable.strings` 為準。

## 不開視窗看畫面

改了版面或動畫時，先用這兩支程式產生圖片。它們在背景繪製，只有 `PagePreview` 最後會短暫顯示真正的收合面板，加上 `BOUGHMATE_PREVIEW_ONLY=agents` 或 `stats` 就不會。用 `BOUGHMATE_PREVIEW_DIR` 指定輸出資料夾。

- `bash Tests/run.sh PagePreview`：每個展開頁面和收合預覽。加上 `BOUGHMATE_PREVIEW_ONLY=agents` 時只畫冒險，`stats` 只畫沒有人工作時的每週時間。
- `bash Tests/run.sh QuestMotionPreview`：冒險的 Core Animation 動作。把同一段動作的幾個時間點由上到下排成一張圖。

## 在實際 App 驗證

改了使用者看得到的行為後，用 `.claude/skills/verify-boughmate/` 證明改動在實際 App 生效。它啟動一份偏好和你自己那份分開的實例，用輔助使用 API 操作，留下截圖和 UI 結構。

```bash
V=.claude/skills/verify-boughmate/bin/verify-boughmate
$V build
$V launch --display builtin
$V doctor
$V ax press "展開 Boughmate"
$V shot expanded
$V stop
```

- 終端機需要「輔助使用」和「螢幕錄製」權限。
- 你自己的 Boughmate 開著時，把驗證實例放到另一個螢幕（`--display builtin` 或 `--display external`）。
- 驗證期間別點其他 App，面板會收起來。
- 每個功能的確切步驟在 `.claude/skills/verify-boughmate/features/`。

依 `AGENTS.md`，改到尺寸時要驗證最窄、最薄、預設、較大四種尺寸，以及內建和外接兩種螢幕。

## 新增介面文字

1. 在程式裡用繁體中文寫文字，包在 `language.text("…")` 或 `tr("…")` 裡。含數值的用 `language.format("…%@…", 值)`，不要用 `+` 拼接。
2. 在 `Resources/Localization/en.lproj/Localizable.strings` 和 `ja.lproj` 各加一行翻譯。
3. 執行 `bash Tests/run.sh LocalizationCheck`。

## 打包與發行

1. 執行 `bash package-release.sh <版本> <建置編號>`，例如 `bash package-release.sh 0.1.0-preview.1 2`。建置編號是 1 到 9999 的整數。同一版本重新打包時加一。
2. 從 `.build/releases/` 解壓縮 ZIP，在 Finder 開啟，確認圖示、內建雪雀和各語言的翻譯都在。
3. 到 GitHub Releases 選 **Draft a new release**，建立 `v<版本>` tag，指向打包用的 commit。
4. 上傳 ZIP，註明 **macOS 14+、Apple Silicon** 和尚未公證。
5. 勾選 **This is a pre-release**，再按 **Publish release**。

App 內的版本號只取 `-` 前面的部分，例如 `0.1.0-preview.1` 記為 `0.1.0`。

## Commit

主旨以一個 Gitmoji 開頭，接一句英文祈使句。

| Gitmoji | 用途 |
| --- | --- |
| ✨ | 新功能 |
| 🐛 | 修錯誤 |
| 💄 | 介面與樣式 |
| 💫 | 動畫與轉場 |
| ♻️ | 重構 |
| ⚡️ | 效能 |
| ✅ | 測試 |
| 📝 | 文件 |
| 🍱 | 圖片、圖示等素材 |
| 🔨 | 開發或建置腳本 |
| 🔧 | 設定檔 |
| 👷 | CI |

一個 commit 包含好幾種改動時，選說明「為什麼改」的那一個。
