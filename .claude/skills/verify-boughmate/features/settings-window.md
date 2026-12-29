# 設定視窗

「Boughmate」是獨立視窗，左側側欄分成「報告」（總覽、AI 用量、助理工作）和「設定」，右側是該頁內容。視窗開著時 App 會出現在 Dock 和 App 切換器，關閉後離開。使用者從選單列圖示、面板的齒輪或右鍵選單打開它，切換分類，並在「一般」改介面語言，語言會套用到面板、選單與設定。

## Sub-features

- `settings-open-menubar` 從選單列圖示的 `設定⋯` 開啟。
- `settings-open-gear` 從展開面板分頁列右側的齒輪開啟。
- `settings-category` 側欄切換 `一般`、`瀏海`、`音樂`、`系統狀態`、`AI 額度`、`行事曆`、`寵物`、`通知`。
- `settings-reports` 選單列的 `打開 Boughmate` 開在 `總覽`；`設定⋯` 一定開在設定頁。
- `settings-size-link` 「系統狀態」的 `調整摘要尺寸` 跳到「瀏海」的「狀態摘要尺寸」區塊。
- `settings-language` 在 `一般` 切換語言，App 選單、選單列項目和面板標籤一起換。

## How to get to it (user POV)

- 按選單列的 Boughmate 圖示，選 `設定⋯`。
- 展開面板後按分頁列右側的齒輪 `設定`。
- 在面板上按右鍵，選 `設定⋯`。

## Driving it with verify-boughmate

Preconditions:

- 以 `$V launch --display <使用者實例以外的螢幕>` 啟動，`$V doctor` 沒有 `FAIL`。

- **從選單列開啟。**執行 `$V ax press "設定⋯" --window menubar`。`$V ax windows` 出現 `title="Boughmate"` 的視窗，側欄是 `AXOutline label="設定分類"`，停在 `一般`。
- **切換分類。**執行 `$V ax select "系統狀態" --window "Boughmate"`。右側出現 `AXHeading label="收合預覽"`、`AXHeading label="顯示項目"` 和 `AXButton label="調整摘要尺寸"`。拍視窗用 `$V shot settings-status "Boughmate" --window "Boughmate" --role AXWindow`。
- **調整摘要尺寸連結。**執行 `$V ax press "調整摘要尺寸" --window "Boughmate"`。`AXHeading label="狀態摘要尺寸"` 捲到內容頂端（y 與內容區頂端相同），`AXSlider label="摘要寬度"` 可見。
- **切換語言。**執行 `$V ax select "一般" --window "Boughmate"`、`$V ax press "繁體中文" --role AXPopUpButton --window "Boughmate"`，選單出現 `English`、`繁體中文`、`日本語`，再執行 `$V ax press "English" --role AXMenuItem`。選單列項目變成 `Expand Panel`、`Timer`、`1 min`，面板按鈕變成 `Expand Boughmate`，`$V prefs notch.settingsLanguage` 為 `en`。切回：`$V ax press "English" --role AXPopUpButton --window "Boughmate"`，再 `$V ax press "繁體中文" --role AXMenuItem`。
- **從齒輪開啟。**照 [面板展開與分頁](./panel-expand.md) 展開面板，執行 `$V ax press "設定" --role AXButton`。`$V ax windows` 出現 `Boughmate` 視窗。
- **Proof.**保存設定視窗的截圖與 `.ax.txt`；語言切換附上切換前後的選單列樹與 `prefs` 值。

## Gotchas

- 開啟設定會呼叫 `NSApp.activate()`，焦點會從使用者正在用的 App 被拿走。
- 彈出選單（語言、顯示螢幕等）的標籤是目前的值，例如 `繁體中文`，要加 `--role AXPopUpButton`。打開後的項目用 `--role AXMenuItem`。
- 使用者自己的實例開過設定時，兩個「Boughmate」視窗會疊在同一個位置；`--window` 只找驗證實例的視窗，但截圖可能拍到對方的。
- 語言切換之後所有標籤都換了，後面的步驟要改用英文標籤，或切回繁中。
- 「登入時開啟」在原始碼建置一定是停用的，這不是錯誤。
- 2026-12-11 全部步驟驗證過。
