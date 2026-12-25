# 參考資料

## 原始碼

| 領域 | 檔案 | 負責 |
| --- | --- | --- |
| 入口 | `Sources/Boughmate/Boughmate.swift` | 依命令列參數決定身分，啟動 App |
| 面板 | `NotchController.swift` | 面板定位、互動、偏好、尺寸計算 |
| 面板 | `NotchOptions.swift` | 分頁、收合內容、主題等可選值 |
| 面板 | `StatusMenu.swift` | 選單列圖示和選單 |
| 面板 | `NotchView.swift` | 分頁、收合內容、通知橫幅 |
| 面板 | `NotchBackground.swift` | 背景主題 |
| 面板 | `HoverHighlight.swift` | 控制項的游標回饋 |
| 面板 | `GlobalHotKeys.swift` | Carbon 全域快速鍵 |
| 面板 | `FullScreenDetector.swift` | 判斷全螢幕 App 是否蓋住面板的螢幕 |
| 面板 | `LoginItem.swift` | 用 `SMAppService` 管登入時開啟 |
| 設定 | `NotchSettingsView.swift` | 設定視窗 |
| 設定 | `AppSetup.swift` | 初次設定、輔助使用權限、登入時開啟、檢查更新 |
| 設定 | `SettingsLanguage.swift` | 介面語言與翻譯查詢 |
| 首頁 | `HomeLayout.swift` | 卡片的格線位置和尺寸 |
| 首頁 | `NotchHomeView.swift` | 首頁、小工具預覽、編輯、AI 額度卡片 |
| 首頁 | `HomeMetricCard.swift` | 依空間顯示的指標卡片 |
| 首頁 | `CardPieces.swift` | 各張卡片共用的圖示、進度條和一格寬版面 |
| 首頁 | `HomeGalleryWheelScroll.swift` | 小工具預覽的捲動 |
| 音樂 | `LyricsPlayback.swift` | 目前的曲目、封面、歌詞與對時 |
| 音樂 | `MediaBridge.swift` | 媒體橋接程序與播放指令 |
| 音樂 | `NowPlaying.swift` | 解析橋接回報的曲目與封面 |
| 音樂 | `Lyrics.swift` | LRC 解析與 LRCLIB 查詢 |
| 音樂 | `SpinningDisc.swift` | Core Animation 轉動的唱片 |
| 音樂 | `Sources/SystemMedia/SystemMedia.m` | 獨立程序，讀 Now Playing |
| 系統狀態 | `SystemStatus.swift` | 採樣與格式化，`StatusTone` |
| 系統狀態 | `NotchStatusView.swift` | 系統狀態頁、收合摘要 `CompactStatusSummary` |
| 系統狀態 | `Fans.swift` | 透過 SMC 讀寫風扇、讀取處理器溫度 |
| 系統狀態 | `FanControl.swift` | 風扇設定、以 root 執行的輔助程序 |
| 系統狀態 | `FanViews.swift` | 系統狀態頁的風扇列、首頁的風扇卡片 |
| 系統狀態 | `SteadySchedule.swift` | 不跟螢幕更新率的定時更新 |
| AI 額度 | `CodexUsage.swift` | 透過 `codex app-server` 讀額度，`AIUsageFocus` |
| AI 額度 | `ClaudeUsage.swift` | 接收 Claude Code 狀態列回報、本機快取 |
| AI 額度 | `NotchAIUsageView.swift` | AI 額度頁 |
| 冒險 | `NotchQuestView.swift`、`QuestLayout.swift`、`QuestScene.swift`、`QuestWin.swift`、`QuestBestiaryView.swift`、`QuestLog.swift`、`QuestStatsView.swift`、`MovingSprite.swift` | 冒險頁：助理的動物、站位、批准、場景、動作、勝利、怪物圖鑑、等級與每週時間 |
| 助理 | `ApprovalRequestText.swift`、`RequestDiff.swift` | 批准卡片裡可捲動的完整請求、檔案修改的逐行差異 |
| 助理 | `AgentActivity.swift`、`AgentSession.swift`、`TurnMeter.swift` | 動作與子代理事件、工作階段狀態、每一輪的工作與等待時間 |
| 通知 | `NotchNotice.swift` | 解讀 hook 事件、`NotchNotices` 排隊 |
| 通知 | `TerminalTab.swift` | 問終端機哪個分頁在前面、切到助理的分頁、自動化權限 |
| 通知 | `HookSetup.swift` | 把 hook 和狀態列合併寫進助理的設定檔 |
| 計時器 | `TimerModel.swift` | `CountdownTimer`、`TimerModel` |
| 計時器 | `NotchTimer.swift` | 計時器頁、收合的圓餅 |
| 提示音 | `AlertSounds.swift` | `AlertEvent`、`AlertSoundPlayer` |
| 行事曆 | `CalendarModel.swift` | EventKit 讀取、`CalendarAgenda`、`MeetingReminder` |
| 行事曆 | `NotchCalendar.swift` | 行事曆頁、會議提醒橫幅 |
| 寵物 | `NotchPetDefinition.swift` | 讀取並驗證寵物 JSON |
| 寵物 | `NotchPetView.swift` | 選動作、繪製像素圖 |
| 更新 | `UpdateChecker.swift` | 比對 GitHub 上的最新提交 |

除了最後一列 `SystemMedia.m`，路徑都在 `Sources/Boughmate/` 底下。

## 命令列入口

| 參數 | 用途 | 誰呼叫 |
| --- | --- | --- |
| 無 | 啟動 App | 使用者、`run.sh` |
| `--claude-usage` | 讀標準輸入的狀態列 JSON，存下額度 | Claude Code 的 `statusLine` |
| `--claude-usage --chain <命令>` | 存下額度後，把同一份輸入交給使用者原本的狀態列命令，輸出和結束碼都用它的 | Claude Code 的 `statusLine`，使用者原本就有狀態列時 |
| `--claude-notify` | 讀標準輸入的 hook 事件，送給 App | Claude Code 的 hook |
| `--codex-notify` | 同上 | Codex 的 hook |
| `--fan-helper <socket>` | 以 root 身分設定風扇，連線中斷就交回系統 | App，輸入管理員密碼後 |

執行檔路徑：

| 執行方式 | 路徑 |
| --- | --- |
| 安裝版 | `/Applications/Boughmate.app/Contents/MacOS/Boughmate` |
| 從原始碼建置 | `.build/Boughmate` |

## Hook 事件

| 事件 | 用途 | 必要 |
| --- | --- | --- |
| `Stop` | 回覆完成時通知，結束寵物的工作狀態 | 是 |
| `PermissionRequest` | 等待批准時通知，並等瀏海上的允許或拒絕 | 是 |
| `UserPromptSubmit` | 寵物開始跳步 | 選用 |
| `SessionEnd` | 寵物回去休息 | 選用 |
| `Interrupt` | 手動中斷時結束工作狀態。Claude Code 需要 2.1.335 以上 | 選用 |
| `StopFailure` | 只有 Claude Code。API 錯誤時結束工作狀態 | 選用 |
| `PreToolUse`、`SubagentStart`、`SubagentStop` | 冒險頁顯示動作與子代理，在背景執行 | 選用 |
| `PostToolBatch`（Claude Code）、`PostToolUse`（Codex） | 在助理的視窗批准後收起舉手，在背景執行 | 選用 |

| 助理 | 設定檔 | 命令的寫法 |
| --- | --- | --- |
| Codex | `~/.codex/hooks.json` | `"async": true`；`PermissionRequest` 改為 `"timeout": 75`。寫入或更新後在 Codex 執行 `/hooks` 信任它們 |
| Claude Code | `~/.claude/settings.json` | `"timeout": 5`；`PermissionRequest` 改為 `"timeout": 600` |

Codex 事件沒有 `turn_id` 會被丟掉，但命令照樣印出 `{}`。

批准請求經 `~/Library/Application Support/<bundle id>/approval.sock`（權限 600）交給 App。瀏海最多等 Codex 60 秒、Claude Code 590 秒；沒有回答時 hook 印出 `{}`，助理照原本的方式詢問。

## 資料位置

| 內容 | 位置 |
| --- | --- |
| 偏好、首頁配置、進行中的倒數 | `UserDefaults`，網域見下方 |
| 狀態趨勢、本次讀到的 Codex 額度 | App 程序的記憶體 |
| 最近一次 Claude Code 額度 | `~/Library/Application Support/Boughmate/claude-usage.json` |
| 自訂寵物 | `~/Library/Application Support/Boughmate/Pets/` |
| 內建寵物、翻譯 | `Resources/Pets/`、`Resources/Localization/`，建置時複製到 App |
| 編譯產物 | `.build/`，打包產物在 `.build/releases/` |
| 驗證證據 | `.build/verify-evidence/<run-id>/` |

| 建置方式 | `UserDefaults` 網域 |
| --- | --- |
| `bash run.sh` | `io.github.chrouos.boughmate.source` |
| 驗證工具 | `io.github.chrouos.boughmate.verify` |
| 測試 | `Boughmate.check.<UUID>` 等暫時網域，測試結束後刪除 |

## 常用的偏好鍵

| 鍵 | 內容 |
| --- | --- |
| `notch.preferredDisplayID` | 面板所在螢幕的 UUID |
| `notch.compactContent` | 收合時顯示的內容 |
| `notch.compactStatusMetrics` | 收合摘要勾選的指標 |
| `notch.compactStatusWidthOffset` | 摘要寬度的調整量，0 是自動 |
| `notch.compactStatusHeight` | 摘要厚度 |
| `notch.homeLayout` | 首頁卡片配置，JSON 資料 |
| `notch.pinnedApps` | 釘選在分頁列的頁面 |
| `notch.settingsLanguage` | 介面語言 |
| `notch.autoHide`、`notch.hideInFullScreen` | 自動隱藏、全螢幕時隱藏 |
| `home.ai.codex`、`home.ai.claude` | 首頁 AI 卡片顯示哪些服務 |
| `home.ai.focus` | 卡片只放得下一項時的選擇：`recent`、`tightest`、`claude`、`codex` |
| `codex.usage.refreshMinutes` | Codex 額度更新間隔 |
| `notifications.codex`、`notifications.claude` | 通知來源開關 |
| `notifications.agentActivity` | 冒險頁顯示工作內容，預設開 |
| `notifications.terminalTabs` | 認得終端機分頁，預設關 |
| `quest.wins` | 每個專案做完的輪數，鍵是專案名稱的雜湊值 |
| `quest.log` | 最近一週的冒險日誌，含專案名稱，以及每個專案和每一天的工作與等待時間 |
| `quest.bestiary` | 每種怪物打敗的次數，鍵是怪物的代號 |
| `notifications.lastEvent.<來源>` | 該來源最後一次 hook 事件的時間 |
| `calendar.meetingReminder`、`calendar.meetingReminderLead` | 會議提醒開關、提前分鐘數 |
| `calendar.remindedEvent` | 已經提醒過的活動，避免重複 |
| `timer.duration`、`timer.state` | 計時器長度、進行中的狀態 |
| `onboarding.completed` | 已看過「開始使用」 |
| `pet.enabled`、`pet.species` | 寵物開關、角色 |

要列出程式用到的所有鍵，執行：

```bash
grep -oh 'forKey: "[a-zA-Z.]*"' Sources/Boughmate/*.swift | sort -u
```

## 門檻數值

| 項目 | 數值 |
| --- | --- |
| AI 額度轉黃 | 剩餘 20% 以下（已用 80% 以上） |
| AI 額度轉紅 | 剩餘 10% 以下（已用 90% 以上） |
| 首頁 AI 卡片蓋過選擇 | 任一額度已用 80% 以上 |
| 通知自動收起 | 60 秒 |
| 通知最多排隊 | 8 則 |
| 工作階段自動清除 | 最後一個事件後 3 小時 |
| 會議提醒提前時間 | 0、1、5、10、15、30 分鐘，預設 5 |
| 會議倒數消失 | 活動開始後 5 分鐘 |
| 行事曆讀取範圍 | 先讀 14 天，之後每次多 30 天，最遠 366 天 |
| 計時器範圍 | 1 到 99 分鐘 |
| 鈴鐺閃動 | 10 秒 |
| 寵物大小 | 24 到 60 點 |
| 寵物 `run` | 連續 4 秒 CPU 90%、記憶體 80%、或磁碟可用 5% 以下 |
| 寵物 `sleep`（電量） | 使用電池且 10% 以下 |
| 首頁格線 | 6 欄 × 6 列 |
