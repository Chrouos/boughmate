# 開源授權

## 專案授權

Boughmate 的原創核心程式碼採用 [MIT 授權](../LICENSE)，範圍為 `Sources/Boughmate/` 的原創程式碼，以及原創的媒體橋接 `Sources/SystemMedia/SystemMedia.m`。

歌詞與播放的程式碼在 2026-12-22 依既有行為重寫，過程中沒有閱讀 Dynamic Ledge（GPL-3.0）的原始碼，從這時起納入 MIT 授權範圍。`v0.4.2-preview.1` 以前的版本含重寫前的 `Lyrics.swift`，那個檔案曾參考 Dynamic Ledge，不在 MIT 授權範圍內。第三方程式碼與素材依各自的授權條款處理。

## 參考與來源

- 以自己的實作、設計與素材建立獨立 repo。README 可致謝 Dynamic Ledge，並說明受到哪些功能與架構啟發。
- 媒體橋接由 Boughmate 的原始碼編譯，透過獨立程序讀取 macOS 的 Now Playing 資訊。Dynamic Ledge 是啟發來源。[Boughmate 媒體橋接原始碼](../Sources/SystemMedia/SystemMedia.m)
- 歌詞、封面及外部服務各有自己的權利與條款。挑選歌詞來源前，確認其 API、歌詞展示與快取條件。正式 repo 用自行撰寫的測試歌詞及自製素材。

## 首次發布

散布 MIT 核心時，附上著作權聲明與 MIT 授權全文。第三方程式碼與素材照各自條款保留聲明。
