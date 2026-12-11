# 設定視窗

「Boughmate 設定」是獨立視窗，左側是分類側欄，右側是該分類的設定。使用者從選單列圖示、面板的齒輪或右鍵選單打開它，切換分類，並在「一般」改介面語言，語言會套用到面板、選單與設定。

## Sub-features

- `settings-open-menubar` 從選單列圖示的 `設定⋯` 開啟。
- `settings-open-gear` 從展開面板右上角的齒輪開啟。
- `settings-category` 側欄切換 `一般`、`瀏海`、`音樂`、`系統狀態`、`AI 額度`、`行事曆`、`寵物`、`通知`。
- `settings-language` 在 `一般` 切換語言，視窗標題、選單列項目和面板標籤一起換。

## How to get to it (user POV)

- 按選單列的 Boughmate 圖示，選 `設定⋯`。
- 展開面板後按右上角的齒輪 `設定`。
- 在面板上按右鍵，選 `設定⋯`。

## Driving it with verify-boughmate

Preconditions:

- 以 `$V launch --display <使用者實例以外的螢幕>` 啟動，`$V doctor` 沒有 `FAIL`。

- **從選單列開啟。**執行 `$V ax press "設定⋯" --window menubar`。`$V ax windows` 出現 `title="Boughmate 設定"` 的視窗，側欄 `AXOutline label="設定分類"` 選在 `一般`，右側有 `AXStaticText value="目前建置"` 和建置的短 commit。
- **切換分類。**執行 `$V ax select "系統狀態" --window "Boughmate 設定"`。右側內容換成系統狀態的設定；`$V shot settings-status "Boughmate 設定" --window "Boughmate 設定" --role AXWindow` 可只拍視窗。
- **切換語言。**回到 `一般`，執行 `$V ax press "繁體中文" --role AXPopUpButton --window "Boughmate 設定"`，再執行 `$V ax press "English"`（選單打開後的項目）。視窗標題變成 `Boughmate Settings`，`$V ax tree --window menubar` 的項目變成英文，`$V prefs notch.settingsLanguage` 為 `en`。
- **從齒輪開啟。**關掉設定視窗後，照 [面板展開與分頁](./panel-expand.md) 展開面板，執行 `$V ax press "設定"`。設定視窗重新出現。
- **Proof.**保存設定視窗的截圖與 `.ax.txt`，語言切換要附上切換前後的選單列樹與 `prefs` 值。

## Gotchas

- 開啟設定會呼叫 `NSApp.activate()`，焦點會從使用者正在用的 App 被拿走。
- 使用者自己的實例開過設定時，兩個「Boughmate 設定」視窗會疊在同一個位置；`--window` 只會找驗證實例的視窗，但截圖可能拍到對方的。拍之前用 `$V ax windows` 確認位置。
- 語言切換之後所有標籤都換了，後面的步驟要改用英文標籤，或 `stop` 後重新 `launch`。
- 「登入時開啟」在原始碼建置一定是停用的，這不是錯誤。
- 尚未實際跑過「切換語言」和「從齒輪開啟」；第一次跑完請更新這份檔案。
