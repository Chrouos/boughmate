# 開源授權提案

## 專案授權

建議用 **GPL-3.0-only**。你可以持有自己原創程式碼的著作權、使用自己的品牌，再用標準 GPL 授權大家使用、修改及散布。GPL 的重點是有人分發受 GPL 涵蓋的修改版時，收件人也能依 GPL 取得對應原始碼並享有相同自由。私人修改沒有公開義務。若希望收件人未來可自行選用新版 GPL，才選 `GPL-3.0-or-later`。本文件記錄暫定選擇，正式授權以發布前加入的 `LICENSE` 與檔案聲明為準。[GPL v3 條文](https://opensource.org/license/gpl-3.0)

## 參考與來源

- 以自己的實作、設計與素材建立獨立 repo。README 可致謝 Dynamic Ledge，並說明受到哪些功能與架構啟發。
- 媒體橋接由 Boughmate 的原始碼編譯，透過獨立程序讀取 macOS 的 Now Playing 資訊。Dynamic Ledge 是啟發來源。[Boughmate 媒體橋接原始碼](../Sources/SystemMedia/SystemMedia.m)
- 歌詞、封面及外部服務各有自己的權利與條款。挑選歌詞來源前，確認其 API、歌詞展示與快取條件。正式 repo 用自行撰寫的測試歌詞及自製素材。

## 首次發布

確認授權版本及著作權標示名稱後，把完整 GPL v3 條文放入 repo 根目錄的 `LICENSE`，並在 README 與原創程式碼使用一致的授權聲明。若發布 DMG，讓收件人可從該版本的發布頁依 GPL 條款取得對應原始碼及必要的建置腳本。第三方程式碼與素材照各自條款保留聲明。
