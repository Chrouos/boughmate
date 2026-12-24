# 架構說明

這份說明 Boughmate 的程式怎麼分工，以及背後的取捨。查確切的檔案位置和數值，看[參考資料](reference.md)。

## 一個執行檔，四種身分

`Sources/Boughmate/Boughmate.swift` 的 `main()` 先看命令列參數：

- `--claude-usage`：當作 Claude Code 的狀態列命令。讀標準輸入的 JSON，存下額度後結束。
- `--codex-notify` 或 `--claude-notify`：當作 hook 命令。讀標準輸入的事件，送給執行中的 App 後結束。批准請求會等 App 回答，再印出助理要的決定；其他事件印出 `{}`。
- `--fan-helper <socket>`：以 root 身分執行的風扇輔助程序，由 App 在輸入管理員密碼後啟動。App 結束時它跟著結束，並把風扇交回系統。
- 沒有參數：啟動 App 本身，建立 `NotchController`，以 `.accessory` 身分執行，不出現在 Dock。

同一個執行檔兼任這些身分，所以使用者只要一個路徑就能設定 hook 和狀態列。hook 程序和 App 程序之間有兩條路：回合的開始與結束用分散式通知；批准請求，以及工具與子代理的動作，走只有同一個使用者能連的 Unix socket，因為它們會提到指令、檔名和檔案內容，而分散式通知任何程式都收得到。App 沒開，或批准請求必須留在助理那邊回答時，批准請求改用分散式通知送出，不含請求內容。App 沒開時，hook 照樣成功結束，不會卡住助理。

## AppKit 管視窗，SwiftUI 畫內容

`NotchController` 擁有 `NSPanel`，負責面板定位、展開收合、滑鼠和鍵盤事件、偏好設定。畫面由 SwiftUI 的 `NotchView` 組合，`NotchSettingsView` 負責獨立的設定視窗。

這個分工沿用參考專案 Dynamic Ledge 的做法。`NSPanel` 能浮在選單列層級、不搶焦點，SwiftUI 單獨做不到。代價是 `NotchController` 很大，約 2,030 行，跟面板有關的都經過它。選單列選單和 App 本身的設定狀態已分到 `StatusMenu` 與 `AppSetup`。`docs/architecture.md` 的「優先改善」把縮小中央模型列為第一項。

## 背景工作跟著畫面啟停

這是整個專案最一致的原則。凡是會耗電的工作，只在有人看得到結果時才跑：

- 系統採樣只在系統狀態頁、首頁指標或收合摘要顯示時進行。螢幕睡眠、鎖定、切換使用者，或收合橫條藏到螢幕上方時暫停。磁碟空間每 30 秒才重讀一次，因為讀一次要十幾毫秒，畫面又只顯示整數 GB。
- Codex 額度只在 AI 額度頁、首頁卡片或收合摘要顯示 Codex 時更新。面板收起、螢幕睡眠或鎖定時不更新。
- 媒體橋接依可見頁面、收合內容、唱片或同步歌詞的需求啟停。
- 寵物不自己採樣，只讀畫面上已有的讀值。
- 計時器只記結束時間，由一個工作睡到時間到，不逐秒計算。只有畫面上看得到的倒數才每秒重繪。
- 會議提醒只在下一場活動進入提醒時間、開始和提醒結束時各醒一次。
- 收合的唱片交給 Core Animation 轉動，不用 SwiftUI 逐格重繪。冒險的揮擊、擊退、進場、勝利和場景裝飾也是，圖只畫一次，動作由 `MovingSprite` 補間。重複的動作共用同一個節拍，只播一次的從事件發生的時間算起，所以面板中途打開也會接在對的地方。
- 歌詞、進度條、微雪和寵物這類 0.25 秒以下的更新用 `SteadyTimeline`。SwiftUI 的 `TimelineView` 在這個間隔會跟著螢幕更新率每秒喚醒約 100 次。畫面看不到時全部暫停。
- 設定視窗關閉時移除內容，寵物預覽才不會在背景繼續播放。

這條原則有實測數字支持。2026-12-10 播放音樂時，唱片用 SwiftUI 時間軸每秒重畫 15 到 30 次，CPU 約 4%。改成 Core Animation 後約 0.2%，和關掉唱片相同。收合時顯示狀態摘要、AI 額度或計時器，CPU 在 0.3% 以下。

## 媒體橋接放在獨立程序

`Sources/SystemMedia/SystemMedia.m` 是 Objective-C 程式，在獨立程序裡讀 macOS 的 Now Playing 狀態，用一行一個 JSON 回報給主程式。`MediaBridge.swift` 啟動這個程序並傳送播放指令，`NowPlaying.swift` 解析回報，`Lyrics.swift` 解析和查詢歌詞，`LyricsPlayback.swift` 保存目前的曲目、封面和歌詞。

放在獨立程序的原因是它用到 MediaRemote 私有介面。macOS 更新可能改掉這個介面，獨立出來可以讓主程式不受影響。

## 自適應版面

`AGENTS.md` 規定所有面板、收合預覽和狀態卡片都以系統狀態收合摘要為基準：

1. 先依內容和螢幕空間算出預設尺寸。
2. 尺寸改變時保留錨點。內建螢幕要為實體瀏海留空，外接螢幕讓內容置中。
3. 依實際的寬和高決定資訊密度：圖示，再加讀值，再加標籤，高度夠且數據有比例時加進度條。
4. 每個項目有自己的門檻。磁碟和網路需要較寬的空間。

SwiftUI 的 `ViewThatFits` 是主要工具：列出由寬到窄的幾種排法，讓系統挑第一個放得下的。收合摘要的版面在 `NotchStatusView.swift` 的 `CompactStatusSummary`，系統指標和 AI 額度共用。

## 通知的資料流

1. 助理執行 hook 命令，例如 `Boughmate --claude-notify`，把事件 JSON 從標準輸入傳進來。
2. `NotchNotice` 解讀事件，附上工作資料夾的名稱，用分散式通知送出。批准請求連同內容走本機 socket，在瀏海回答不了時才改用分散式通知，而且不含內容。
3. 執行中的 App 收到後，記下這個來源最後一次事件的時間（`notifications.lastEvent.<來源>`），再交給 `NotchNotices` 排隊。
4. `NotchNotices` 一次顯示一則：批准優先，其次時間新的優先，同一工作階段的新事件取代舊的。背景子代理的請求還在等瀏海回答時，助理的回覆不送進佇列，以免蓋掉請求。
5. 控制器依 `UserPromptSubmit` 和結束事件追蹤進行中的工作階段，讓寵物跳步。3 小時沒有新事件就自動清除。Claude Code 的 `Stop` 若列出還在背景的子代理，工作階段會保留到它們結束。
6. 工具與子代理的事件走本機 socket，更新冒險頁那隻動物的動作。

Codex 事件一定要有 `turn_id`，沒有就丟掉。這是驗證時最容易踩到的地方。

## 偏好設定

所有偏好存在 `UserDefaults`，網域由 Info.plist 的 `CFBundleIdentifier` 決定。從原始碼建置時是 `io.github.chrouos.boughmate.source`。`run.sh` 的 `BOUGHMATE_BUNDLE_ID` 環境變數可以換掉它，驗證工具靠這點讓驗證實例和使用者的設定分開。

App 啟動時讀一次偏好，之後放在記憶體。執行中用 `defaults write` 改值不會生效。

## 介面文字與翻譯

介面文字直接用繁體中文寫在程式裡，同時當作翻譯的鍵。`SettingsLanguage` 的 `language.text("…")` 查翻譯，`language.format("上次更新 %@", 時間)` 處理含數值的文字，讓各語言自己決定數值的位置。翻譯放在 `Resources/Localization/<語言>.lproj/Localizable.strings`。

`Tests/LocalizationCheck.swift` 檢查每段文字都有翻譯、沒有多餘的翻譯、`%@` 和 `%d` 的順序一致。不是介面文字的字串，在那一行加 `// i18n-ignore`。

## 參考專案

Boughmate 參考 Dynamic Ledge 的瀏海視窗、同步歌詞和狀態切換，自己設計程式、介面、圖示和互動。穩定參考點是上游 `main` 的 `9c5dd4d`（1.5.0）。首頁格線編輯參考同層 `../dynamic_ledge` 的 `preview/home-dashboard` 分支（`8df2862`）。
