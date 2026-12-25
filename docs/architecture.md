# 架構參考與優化方向

這份文件說明 Boughmate 目前的程式分工、資料存放位置，以及參考 Dynamic Ledge 時保留的筆記。功能的使用方式見 `docs/module/` 下的各篇說明。

## 目前的實作

### 面板與設定

- [NotchController](../Sources/Boughmate/NotchController.swift) 管面板定位、互動和偏好，可選的偏好值定義在 [NotchOptions](../Sources/Boughmate/NotchOptions.swift)。
- [StatusMenu](../Sources/Boughmate/StatusMenu.swift) 是選單列圖示和選單，每次打開時依目前狀態重建。
- [AppSetup](../Sources/Boughmate/AppSetup.swift) 管初次設定、輔助使用權限、登入時開啟和檢查更新，只有設定視窗會用到。
- [NotchView](../Sources/Boughmate/NotchView.swift) 組合分頁、收合內容和通知，[NotchSettingsView](../Sources/Boughmate/NotchSettingsView.swift) 負責設定側欄。
- [NotchBackground](../Sources/Boughmate/NotchBackground.swift) 在展開與收合時套用背景主題，沿用面板外形和定位。
- 偏好保存在 `UserDefaults`，包含顯示器、收合尺寸、背景主題、首頁配置、通知與語言。[SettingsLanguage](../Sources/Boughmate/SettingsLanguage.swift) 提供面板、選單與設定共用的字串。
- [HoverHighlight](../Sources/Boughmate/HoverHighlight.swift) 是面板控制項共用的游標回饋。面板以環境值告知是否關閉動態，關閉或開啟「減少動態」時不播放過場。
- [GlobalHotKeys](../Sources/Boughmate/GlobalHotKeys.swift) 以 Carbon 熱鍵註冊開關面板的快速鍵，不需要輔助使用權限。Esc 與 ⌘1–⌘9 只在用快速鍵打開面板時註冊，避免攔截其他 App 的按鍵。
- [FullScreenDetector](../Sources/Boughmate/FullScreenDetector.swift) 在切換 Space 或 App 時讀取視窗層級與位置，判斷全螢幕 App 是否蓋住面板所在的螢幕，不做輪詢。
- [LoginItem](../Sources/Boughmate/LoginItem.swift) 透過 `SMAppService` 管理登入時開啟，只在打包好的 App 可用。

### 首頁

- [HomeLayout](../Sources/Boughmate/HomeLayout.swift) 儲存卡片的格線位置與尺寸。
- [NotchHomeView](../Sources/Boughmate/NotchHomeView.swift) 負責小工具預覽及編輯，[HomeMetricCard](../Sources/Boughmate/HomeMetricCard.swift) 依可用空間顯示指標。各張卡片共用的圖示、進度條和一格寬版面放在 [CardPieces](../Sources/Boughmate/CardPieces.swift)。

### 音樂與歌詞

- [SystemMedia](../Sources/SystemMedia/SystemMedia.m) 在獨立程序中讀取 macOS 的 Now Playing 狀態，並用 JSON 行向主程式回報。
- [MediaBridge](../Sources/Boughmate/MediaBridge.swift) 啟動這個程序、傳送播放指令，並把收到的資料接回完整的行。[NowPlaying](../Sources/Boughmate/NowPlaying.swift) 解析每一行。
- [Lyrics](../Sources/Boughmate/Lyrics.swift) 解析 LRC 歌詞，並向 LRCLIB 查詢。
- [LyricsPlayback](../Sources/Boughmate/LyricsPlayback.swift) 保存目前的曲目、封面與歌詞，決定何時啟停橋接、查詢歌詞和清除曲目。
- 媒體橋接依可見頁面、收合內容、唱片或同步歌詞的需求啟停。LRCLIB 查詢由同步歌詞開關控制。
- 收合時的唱片由 [SpinningDisc](../Sources/Boughmate/SpinningDisc.swift) 交給 Core Animation 轉動，不逐格重繪。

### 系統狀態

- [SystemStatus](../Sources/Boughmate/SystemStatus.swift) 依可見的系統狀態頁或首頁指標啟停採樣，螢幕睡眠或切換到其他使用者時也會暫停。
- [Fans](../Sources/Boughmate/Fans.swift) 透過 SMC 讀寫風扇，讀取不需權限，寫入只有 root 可以。轉速和處理器溫度只在畫面有顯示時讀取。溫度是 `Tp` 開頭感測器的平均，沒有這組感測器的機型退回文字狀態。
- [FanControl](../Sources/Boughmate/FanControl.swift) 在第一次調整風扇時，以系統的密碼視窗用管理員身分啟動同一個執行檔（`--fan-helper`）。輔助程序連回 App 的 Unix socket，App 只接受 root 的連線；它只收「自動」或 0 到 1 的速度，連線一斷就把風扇交回系統並結束。模式寫入後約 0.2 秒才讀得到新值（M1 Pro 實測），所以要等它生效才判斷成敗。不安裝常駐服務，也不輪詢：過熱與喚醒都靠系統通知。以 root 執行的是 App 自己的執行檔，所以能改寫它的程式也能在輸入密碼時取得 root；目前的發行版沒有開發者簽章可供核對。
- 收合摘要的版面在 [CompactStatusSummary](../Sources/Boughmate/NotchStatusView.swift)，系統狀態指標與 AI 額度共用。
- 只需定時更新的畫面改用 [SteadySchedule](../Sources/Boughmate/SteadySchedule.swift)，不隨螢幕更新率喚醒。

### AI 額度與通知

- [CodexUsage](../Sources/Boughmate/CodexUsage.swift) 透過本機 `codex app-server` 讀取帳號與額度。AI 額度頁面、首頁卡片或收合摘要顯示 Codex 時，控制器按設定的間隔更新；面板收起或螢幕睡眠時不更新。收合摘要只顯示 AI 額度時不啟動系統採樣。
- [ClaudeUsage](../Sources/Boughmate/ClaudeUsage.swift) 接收 Claude Code 狀態列回報的額度，寫入本機快取，再送出分散式通知。多個工作階段會同時回報，所以讀寫快取時鎖住旁邊的 `claude-usage.json.lock`。控制器重新讀取後，AI 額度頁面與首頁卡片共用同一份資料。
- [NotchNotice](../Sources/Boughmate/NotchNotice.swift) 解讀 Codex 或 Claude Code 從標準輸入傳來的 hook 事件，附上工作資料夾的名稱，透過 macOS 分散式通知交給執行中的 App。批准請求和動作走下面兩項的 socket。
- [NotchNotices](../Sources/Boughmate/NotchNotice.swift) 一次顯示一則通知，其餘依批准優先、時間新者優先排隊，同一工作階段的新事件取代舊的。控制器依來源開關顯示提示，並依 `UserPromptSubmit` 與結束事件追蹤進行中的工作階段，超過 3 小時未結束就自動清除。
- [TerminalTab](../Sources/Boughmate/TerminalTab.swift) 用 tty 認出助理的分頁，向 Ghostty、終端機和 iTerm2 問「現在顯示的是不是它」，或請它們選取那個分頁。tty 由 hook 沿著父程序找到，送出和收到時各驗證一次。直接組 Apple event 而不執行 AppleScript：事件只送給執行中的程序，不會打開已關閉的終端機；每個事件都帶著不得詢問權限的選項；tty 是事件裡的資料，不會變成指令。整次詢問在主執行緒之外進行，最多 0.5 秒。通知先安靜地進入佇列，答案是「沒在看」或沒有答案時，控制器才補上提示音和橫幅。
- [AgentApproval](../Sources/Boughmate/AgentApproval.swift) 讓 `PermissionRequest` hook 透過只有使用者能連的 Unix socket 把請求交給 App，等瀏海上的允許或拒絕再印出助理要的回答；App 沒開、功能關閉、會議中或逾時都印出 `{}`，交回助理自己詢問。Claude Code 的 hook 同時追蹤工作階段紀錄，在終端機答覆後就離開。
- [AgentReport](../Sources/Boughmate/AgentActivity.swift) 把 `PreToolUse`、`SubagentStart`、`SubagentStop` 縮成動作與檔名，把 `PostToolBatch`（Codex 是 `PostToolUse`）當成等待中的請求已有結果，走同一個 socket。它們會提到檔名與程式名稱，所以不用任何程式都收得到的分散式通知。hook 在背景執行、可能晚到，因此只更新已有的[工作階段](../Sources/Boughmate/AgentSession.swift)，不會新增。[QuestLayout](../Sources/Boughmate/QuestLayout.swift) 決定每個助理站在哪裡，[NotchQuestView](../Sources/Boughmate/NotchQuestView.swift) 放上動物與文字，[QuestScene](../Sources/Boughmate/QuestScene.swift) 畫出場景、怪物和武器。一輪真的做完時，控制器加入一筆 [QuestWin](../Sources/Boughmate/QuestWin.swift)，寫著誰在什麼時候打敗了哪隻怪物，沒用工具的那一輪就沒有怪物。頁面、收合的戰況和圓圈都從這份清單演出勝利，全部慶祝完或收到新提示時移除，不另外記錄動畫的狀態。同一個檔案裡的 `QuestBed` 從這份清單算出帳篷前的位子什麼時候屬於誰。頁面只在有人到達、離開或換人躺下的時刻重畫，走路和跳躍都交給 Core Animation。
- [HookSetup](../Sources/Boughmate/HookSetup.swift) 把 hook 與 statusLine 合併寫入助理的設定檔：保留其他內容、取代舊的 Boughmate 項目、先備份原檔，無法解析的檔案不動；也提供可複製的設定。

### 檔案暫存

- [FileShelf](../Sources/Boughmate/FileShelf.swift) 保存暫存區的檔案路徑與書籤，存在 `UserDefaults` 的 `shelf.items`，不複製檔案。打開頁面時解析書籤，跟上改名或搬走的檔案，並移除已刪除或在垃圾桶裡的檔案。不監看檔案。
- 拖出檔案用 AppKit 的 `NSDraggingSession`，因為 SwiftUI 的拖曳一次只能帶一個項目，也不回報結果。拖曳結束約 1 秒後檢查原路徑，檔案不在了就當作已移走，從暫存區移除。
- 面板整體接受檔案拖放。拖到螢幕最上緣會叫出「指揮中心」，所以控制器另外用全域的滑鼠按下、拖曳、放開監聽：拖曳中的內容含檔案、游標進到瀏海下方 160 點內時，先展開檔案暫存頁。只有按住滑鼠時才收到事件，每次拖曳只讀一次拖曳剪貼簿。因拖曳而展開的面板在放下或離開後收合，並回到原本的分頁。

### 鏡子

- [CameraMirror](../Sources/Boughmate/CameraMirror.swift) 持有一個 `AVCaptureSession`，狀態只有關閉、啟動中、畫面中、沒有權限、找不到相機五種。控制器在 `updatePanelObservation()` 依面板展開、目前分頁是鏡子、螢幕醒著三個條件決定開關，頁面本身不開關相機。
- `startRunning` 與 `stopRunning` 會卡住呼叫的執行緒，所以 session 只在自己的序列佇列上設定、啟動和停止。每次開關都有編號，權限詢問或啟動在離開頁面後才回來時直接忽略，不會打開相機。
- 沒有 `NSCameraUsageDescription` 的程式一碰相機就會被 macOS 結束。檢查程式沒有 Info.plist，所以這時不碰相機，直接當作找不到相機。`run.sh` 與 `package-release.sh` 的 Info.plist 都有這段說明。
- 預覽用 `AVCaptureVideoPreviewLayer`，關掉自動鏡像並固定左右翻轉。拔掉正在用的相機時改用系統偏好的下一台；執行中出錯就停下，回到頁面時再試。

### 計時器與提示音

- [CountdownTimer](../Sources/Boughmate/TimerModel.swift) 只記錄結束時間，由 `TimerModel` 的一個工作睡到時間到為止，不逐秒計算。
- 顯示倒數的畫面直接觀察 `TimerModel`，面板只在倒數出現、消失或時間到時收到通知；只有畫面上看得到的倒數才每秒重繪。
- 進行中的倒數存在 `UserDefaults`，重新開啟後接著算，關閉期間已結束的顯示為時間到但不補響。
- [MeetingReminder](../Sources/Boughmate/CalendarModel.swift) 決定何時提醒會議，只看有開始時間的活動。控制器只在下一場活動進入設定的提醒時間與提醒結束時各醒一次，行程重新讀取或喚醒時重排；只使用已取得的行事曆權限，不會主動詢問。提醒出現時響一聲並在瀏海下方顯示橫幅，橫幅借用通知橫幅的空間，出現時優先於 Codex、Claude 的通知。
- [AlertSoundPlayer](../Sources/Boughmate/AlertSounds.swift) 管理提示音，設定頁直接觀察它。每個 `AlertEvent`（需要批准、回覆完成、計時器時間到、會議即將開始）各自選擇 macOS 內建音效或靜音，新的提示音會中斷仍在播放的上一個。

### 像素寵物

- [NotchPetDefinition](../Sources/Boughmate/NotchPetDefinition.swift) 讀取並驗證內建與自訂寵物的 JSON。
- [NotchPetView](../Sources/Boughmate/NotchPetView.swift) 依通知、點擊、系統狀態與工作階段選出動作，並以共用比例繪製像素圖。
- [NotchPetMood](../Sources/Boughmate/NotchPetMood.swift) 記住寵物是否還醒著、有沒有還沒歡呼的完成。面板展開和收合會重建寵物的畫面，所以放在控制器。

## 介面語言

介面文字直接以繁體中文寫在程式中，同時作為翻譯的鍵。其他語言的翻譯放在 [`Resources/Localization/<語言代碼>.lproj/Localizable.strings`](../Resources/Localization/)，建置時由 `run.sh` 複製到 App 內。

- 一般文字用 `language.text("…")`。含數值的文字用 `language.format("上次更新 %@", 時間)`，讓各語言自行決定數值的位置，不要用 `+` 拼接。
- 新增語言時，在 `SettingsLanguage` 加一個 case，再複製一份 `en.lproj` 改成新的語言代碼並翻譯。
- `Tests/LocalizationCheck.swift` 會檢查每段介面文字都有各語言的翻譯、沒有留下已不使用的翻譯，以及 `%@` 的數量一致。歌詞製作名單等非介面文字，在該行加上 `// i18n-ignore`。

## 專案與資料位置

| 內容 | 位置 |
| --- | --- |
| Swift 應用程式與 Objective-C 媒體橋接 | `Sources/Boughmate/` 與 `Sources/SystemMedia/` |
| 行為驗證、卡片預覽與文件截圖產生器 | `Tests/`，CI 設定在 `.github/workflows/` |
| App 圖示與文件截圖 | `Resources/` 與 `docs/images/` |
| 內建寵物與翻譯 | `Resources/Pets/` 與 `Resources/Localization/`，建置時複製到 App |
| 文件 | `docs/`，各功能說明在 `docs/module/`；自訂寵物以內建雪雀 `Resources/Pets/snowSparrow.json` 為範本 |
| 本機編譯產物、Swift 模組快取與打包產物 | `.build/`、`.build/module-cache/` 與 `.build/releases/`，由 Git 忽略 |
| 首頁配置、App 偏好、進行中的倒數與檔案暫存的位置 | macOS `UserDefaults` |
| 狀態趨勢與本次讀到的 Codex 額度 | App 程序記憶體 |
| 最近一次 Claude Code 額度回報 | `~/Library/Application Support/Boughmate/claude-usage.json` |
| 自訂寵物 | `~/Library/Application Support/Boughmate/Pets/` |

## 效能實測

2026-12-10 在播放音樂時，每種狀態量測 15 秒：

| 狀態 | CPU |
| --- | --- |
| 收合，唱片以 SwiftUI 時間軸每秒重畫 15–30 次（舊做法） | 約 4% |
| 收合，唱片改由 Core Animation 轉動 | 約 0.2%，與關掉唱片時相同 |
| 收合，顯示狀態摘要、AI 額度或計時器 | 0.3% 以下 |
| 展開首頁 | 約 3%，來自卡片的系統採樣，只在展開時發生 |

尚待量測：閒置 60 秒的 CPU 與喚醒次數、連續開關面板是否殘留監聽、睡眠喚醒後的歌曲位置、狀態卡片與下一場活動。

## 參考 Dynamic Ledge

Boughmate 參考 Dynamic Ledge 的瀏海視窗、同步歌詞和狀態切換行為，自行設計程式、介面、圖示和互動。開源授權與第三方來源的處理見 [開源授權](open-source.md)。

### 參考版本

- 上游 `main` 為 `9c5dd4d`，可見的最新正式版是 2026-11-09 的 1.5.0。以這個 commit 作為穩定參考點。[上游版本](https://github.com/shandilyaswagat/dynamic_ledge/releases/tag/v1.5.0)
- 同層 `../dynamic_ledge` 目前位於 `preview/home-dashboard` 的 `8df2862`（2026-11-27）。雙列 Home 卡片、調整尺寸與版面保存是這個 checkout 的參考素材。從 [HomeDashboardWidget.swift](https://github.com/shandilyaswagat/dynamic_ledge/blob/8df2862433b890c37c586c98ce1436feea38f75d/Sources/NotchKit/Core/HomeDashboardWidget.swift) 和 [HomeDashboardEditor.swift](https://github.com/shandilyaswagat/dynamic_ledge/blob/8df2862433b890c37c586c98ce1436feea38f75d/Sources/NotchKit/Views/HomeDashboardEditor.swift) 開始讀。

### 值得沿用的分工

| 原專案 | 責任 | Boughmate 建議 |
| --- | --- | --- |
| [AppDelegate](https://github.com/shandilyaswagat/dynamic_ledge/blob/v1.5.0/Sources/NotchKit/App/AppDelegate.swift) | 建立 App、選單列與視窗，管理啟停 | 由 App 入口組裝依賴，讓媒體、系統狀態與行事曆能各自用假資料執行 |
| [IslandWindowManager](https://github.com/shandilyaswagat/dynamic_ledge/blob/v1.5.0/Sources/NotchKit/Island/IslandWindowManager.swift)、[IslandWindowController](https://github.com/shandilyaswagat/dynamic_ledge/blob/v1.5.0/Sources/NotchKit/Island/IslandWindowController.swift)、[IslandWindow](https://github.com/shandilyaswagat/dynamic_ledge/blob/v1.5.0/Sources/NotchKit/Island/IslandWindow.swift) | 管理顯示器、AppKit panel、滑鼠事件與點擊範圍 | 保留 AppKit 管視窗、SwiftUI 畫內容的分工，優先驗證不搶焦點與文字輸入切換 |
| [PresentationResolver](https://github.com/shandilyaswagat/dynamic_ledge/blob/v1.5.0/Sources/NotchKit/Core/Presentation.swift)、[LayoutEngine](https://github.com/shandilyaswagat/dynamic_ledge/blob/v1.5.0/Sources/NotchKit/Core/IslandLayout.swift) | 依活動與互動選出呈現狀態，再換算幾何 | 保留可獨立測試的狀態優先順序與幾何規則 |
| [IslandRootView](https://github.com/shandilyaswagat/dynamic_ledge/blob/v1.5.0/Sources/NotchKit/Views/IslandRootView.swift) | 呈現狀態與轉場 | 讓畫面消費算好的狀態與版面，點擊回傳使用者意圖 |

資料流採「功能狀態與使用者操作 → 呈現狀態 → 版面幾何 → SwiftUI」，滑鼠和鍵盤由視窗層傳回對應操作。

### 各功能的原始碼入口

| 功能 | 參考入口 | 自己做時優先驗證 |
| --- | --- | --- |
| 音樂與同步歌詞 | [NowPlayingService](https://github.com/shandilyaswagat/dynamic_ledge/blob/v1.5.0/Sources/NotchKit/Services/NowPlayingService.swift)、[MediaBridgeClient](https://github.com/shandilyaswagat/dynamic_ledge/blob/v1.5.0/Sources/NotchKit/Services/MediaBridgeClient.swift)、[LyricsService](https://github.com/shandilyaswagat/dynamic_ledge/blob/v1.5.0/Sources/NotchKit/Services/LyricsService.swift)、[SyncedLyrics](https://github.com/shandilyaswagat/dynamic_ledge/blob/v1.5.0/Sources/NotchKit/Core/SyncedLyrics.swift) | 媒體來源能否穩定回報曲目與播放位置。先驗證一個來源，再擴充支援。 |
| 電腦狀態 | [StatsService](https://github.com/shandilyaswagat/dynamic_ledge/blob/v1.5.0/Sources/NotchKit/Services/StatsService.swift)、[SystemStats](https://github.com/shandilyaswagat/dynamic_ledge/blob/v1.5.0/Sources/NotchKit/Core/SystemStats.swift) | 分開採樣與格式化。第一筆、喚醒及取樣中斷後的差值應合理。 |
| 行事曆 | [CalendarService](https://github.com/shandilyaswagat/dynamic_ledge/blob/v1.5.0/Sources/NotchKit/Services/CalendarService.swift)、[MeetingLinks](https://github.com/shandilyaswagat/dynamic_ledge/blob/v1.5.0/Sources/NotchKit/Core/MeetingLinks.swift) | 驗證活動排序、全天活動、重疊會議和授權變更。 |

原專案的 [PresentationTests](https://github.com/shandilyaswagat/dynamic_ledge/blob/v1.5.0/Tests/NotchKitTests/PresentationTests.swift) 和 [LayoutTests](https://github.com/shandilyaswagat/dynamic_ledge/blob/v1.5.0/Tests/NotchKitTests/LayoutTests.swift) 可作為測試範圍參考。

### 優先改善

1. **縮小中央模型。** 本機預覽版的 [IslandModel.swift](https://github.com/shandilyaswagat/dynamic_ledge/blob/8df2862433b890c37c586c98ce1436feea38f75d/Sources/NotchKit/Island/IslandModel.swift) 約 1,278 行，含視窗互動、提醒、功能導覽和服務啟停。Boughmate 讓 panel 管展開與收合，媒體、電腦狀態與行事曆各自管理資料和生命週期，跨功能的呈現規則集中在 resolver。
2. **讓背景工作隨畫面與功能啟停。** 歌詞以播放位置對齊，在切歌時取消舊查詢，並防止過期結果蓋掉新曲目。系統狀態在卡片可見時採樣，收合時停止，除非使用者明確釘選指標。行事曆在 EventKit 資料改變、喚醒或時區變更時重新整理。
3. **驗證 Home 版面編輯。** 用不同尺寸的卡片驗證碰撞處理、拖曳，以及重啟後的位置保存。
4. **用實測確認成本。** 結果與待量測項目記錄在[效能實測](#效能實測)。

## 開發路線

首頁目前可配置音樂、系統指標、AI 額度、計時器與行事曆卡片。待辦清單見 [開發進度與後續規劃](handoff.md)。
