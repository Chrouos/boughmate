# 架構參考與優化方向

## 目前的實作

- [NotchController](../Sources/Boughmate/NotchController.swift) 管面板定位、互動和偏好。[NotchView](../Sources/Boughmate/NotchView.swift) 負責播放畫面，[NotchSettingsView](../Sources/Boughmate/NotchSettingsView.swift) 負責設定側欄。
- [SystemMedia](../Sources/SystemMedia/SystemMedia.m) 在獨立程序中讀取 macOS 的 Now Playing 狀態，並用 JSON 行向主程式回報。[LyricsPlayback](../Sources/Boughmate/Lyrics.swift) 管理橋接生命週期、播放指令、歌詞查詢與對時。
- 偏好保存在 `UserDefaults`，包含顯示器、收合尺寸、首頁配置與設定語言。[SettingsLanguage](../Sources/Boughmate/SettingsLanguage.swift) 提供設定與 Status 面板共用的字串。
- 媒體橋接依可見頁面、收合內容、唱片或同步歌詞的需求啟停。LRCLIB 查詢由同步歌詞開關控制。[SystemStatus](../Sources/Boughmate/SystemStatus.swift) 依可見的 Status 或首頁指標啟停採樣。行事曆仍在後續規劃。

## 參考版本

- 上游 `main` 為 `9c5dd4d`，可見的最新正式版是 2026-11-09 的 1.5.0。以這個 commit 作為穩定參考點。[上游版本](https://github.com/shandilyaswagat/dynamic_ledge/releases/tag/v1.5.0)
- 同層 `../dynamic_ledge` 目前位於 `preview/home-dashboard` 的 `8df2862`（2026-11-27）。雙列 Home 卡片、調整尺寸與版面保存是這個 checkout 的參考素材。從 [HomeDashboardWidget.swift](../../dynamic_ledge/Sources/NotchKit/Core/HomeDashboardWidget.swift) 和 [HomeDashboardEditor.swift](../../dynamic_ledge/Sources/NotchKit/Views/HomeDashboardEditor.swift) 開始讀。

## 值得沿用的分工

| 原專案 | 責任 | Boughmate 建議 |
| --- | --- | --- |
| [AppDelegate](../../dynamic_ledge/Sources/NotchKit/App/AppDelegate.swift) | 建立 App、選單列與視窗，管理啟停 | 由 App 入口組裝依賴，讓媒體、系統狀態與行事曆能各自用假資料執行 |
| [IslandWindowManager](../../dynamic_ledge/Sources/NotchKit/Island/IslandWindowManager.swift)、[IslandWindowController](../../dynamic_ledge/Sources/NotchKit/Island/IslandWindowController.swift)、[IslandWindow](../../dynamic_ledge/Sources/NotchKit/Island/IslandWindow.swift) | 管理顯示器、AppKit panel、滑鼠事件與點擊範圍 | 保留 AppKit 管視窗、SwiftUI 畫內容的分工，優先驗證不搶焦點與文字輸入切換 |
| [PresentationResolver](../../dynamic_ledge/Sources/NotchKit/Core/Presentation.swift)、[LayoutEngine](../../dynamic_ledge/Sources/NotchKit/Core/IslandLayout.swift) | 依活動與互動選出呈現狀態，再換算幾何 | 保留可獨立測試的狀態優先順序與幾何規則 |
| [IslandRootView](../../dynamic_ledge/Sources/NotchKit/Views/IslandRootView.swift) | 呈現狀態與轉場 | 讓畫面消費算好的狀態與版面，點擊回傳使用者意圖 |

資料流採「功能狀態與使用者操作 → 呈現狀態 → 版面幾何 → SwiftUI」，滑鼠和鍵盤由視窗層傳回對應操作。

## 優先改善

1. **縮小中央模型。** 本機預覽版的 [IslandModel.swift](../../dynamic_ledge/Sources/NotchKit/Island/IslandModel.swift) 約 1,278 行，含視窗互動、提醒、功能導覽和服務啟停。新版本讓 panel 管展開與收合，媒體、電腦狀態與行事曆各自管理資料和生命週期。跨功能的呈現規則集中在 resolver。
2. **讓背景工作隨畫面與功能啟停。** 歌詞以播放位置對齊，在切歌時取消舊查詢，並防止過期結果蓋掉新曲目。系統狀態在卡片可見時採樣，收合時停止，除非使用者明確釘選指標。行事曆在 EventKit 資料改變、喚醒或時區變更時重新整理。
3. **先用固定 Home 版面。** 卡片內部的功能狀態獨立於卡片位置。確定每天會用哪些功能後，再參考預覽分支的碰撞處理、拖曳和尺寸保存。若加入版面編輯，設定檔應可讀取前一版並對缺失卡片回到合理預設。
4. **用實測確認成本。** App 可執行後記錄三組資料：閒置 60 秒的 CPU 與喚醒、連續開關 panel 是否殘留監聽、睡眠喚醒後的歌曲位置、狀態卡片與下一場活動。原專案的 [PresentationTests](../../dynamic_ledge/Tests/NotchKitTests/PresentationTests.swift) 和 [LayoutTests](../../dynamic_ledge/Tests/NotchKitTests/LayoutTests.swift) 可作為測試範圍參考。

## 三項功能的原始碼入口

| 功能 | 參考入口 | 自己做時優先驗證 |
| --- | --- | --- |
| 音樂與同步歌詞 | [NowPlayingService](../../dynamic_ledge/Sources/NotchKit/Services/NowPlayingService.swift)、[MediaBridgeClient](../../dynamic_ledge/Sources/NotchKit/Services/MediaBridgeClient.swift)、[LyricsService](../../dynamic_ledge/Sources/NotchKit/Services/LyricsService.swift)、[SyncedLyrics](../../dynamic_ledge/Sources/NotchKit/Core/SyncedLyrics.swift) | 媒體來源能否穩定回報曲目與播放位置。先驗證一個來源，再擴充支援。 |
| 電腦狀態 | [StatsService](../../dynamic_ledge/Sources/NotchKit/Services/StatsService.swift)、[SystemStats](../../dynamic_ledge/Sources/NotchKit/Core/SystemStats.swift) | 分開採樣與格式化。第一筆、喚醒及取樣中斷後的差值應合理。 |
| 行事曆 | [CalendarService](../../dynamic_ledge/Sources/NotchKit/Services/CalendarService.swift)、[MeetingLinks](../../dynamic_ledge/Sources/NotchKit/Core/MeetingLinks.swift) | 驗證活動排序、全天活動、重疊會議和授權變更。 |

## 開發路線

採獨立重做。從 Dynamic Ledge 觀察瀏海視窗、同步歌詞和狀態切換的行為，為 Boughmate 自行設計程式、介面、圖示和互動。以三個明確的選項安排首頁：聽歌、看 Mac、看行程。展開顯示固定區塊，收合只顯示使用者釘選的一項。這是待實機驗證的介面提案，開源授權與第三方來源的處理見 [開源授權](open-source.md)。
