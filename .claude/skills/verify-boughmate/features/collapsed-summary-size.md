# 收合摘要尺寸

收合時，面板以系統狀態摘要顯示選取的指標。使用者在「設定 → 瀏海」調整摘要寬度與厚度，面板會即時改變大小並保持中心位置，內容依空間從圖示、讀值、標籤到進度條逐步增加。「恢復自動尺寸」會回到依指標和螢幕算出的預設值。

## Sub-features

- `size-width` 摘要寬度滑桿改變實際面板寬度，中心點不動。
- `size-thickness` 厚度滑桿（內建螢幕是「補充列厚度」，外接螢幕是「摘要厚度」）改變高度。
- `size-density` 最窄時只剩圖示與讀值，變寬後加上標籤，夠高且有比例時加上進度條。
- `size-restore` 「恢復自動尺寸」回到預設寬度，按鈕之後變成停用。
- `size-display` 內建螢幕為瀏海留空、指標分到左右兩側，外接螢幕置中。
- `size-icon-fallback` 磁碟和網路放不下完整讀值和單位時退回圖示。
- `size-a11y` 圖示模式的指標仍保有輔助使用名稱。

## How to get to it (user POV)

- 選單列圖示 → `設定⋯` → 側欄 `瀏海` → 「狀態摘要尺寸」區塊。
- 面板展開後右上角的齒輪 `設定` → 側欄 `瀏海`。
- 「設定 → 系統狀態」的「調整摘要尺寸」會跳到同一個區塊。

## Driving it with verify-boughmate

Preconditions:

- 以 `$V launch --display builtin --pref notch.compactContent -string status --pref notch.compactStatusMetrics -array cpu memory battery disk network` 啟動。驗外接螢幕時改用 `--display external`。
- `$V doctor` 沒有 `FAIL`，使用者自己的實例不在同一個螢幕。
- 等一秒，讓 CPU 從 `—` 變成百分比。

- **預設尺寸。**拍下起點。執行 `$V ax find "展開 Boughmate" --role AXButton` 和 `$V shot size-default`。內建螢幕的按鈕是 `313x32`，截圖左邊是 CPU、右邊是記憶體，都有圖示、標籤和百分比。
- **開啟設定。**執行 `$V ax press "設定⋯" --window menubar` 和 `$V ax select "瀏海" --window "Boughmate 設定"`。`$V ax tree --window "Boughmate 設定"` 出現 `AXHeading label="狀態摘要尺寸"` 與 `AXSlider label="摘要寬度" value="313 點"`。
- **最窄。**執行 `$V ax decrement "摘要寬度" --role AXSlider --window "Boughmate 設定" --times 60`，再執行 `$V shot size-narrowest`。滑桿值為 `261 點`，面板按鈕變成 `261x32`，`x + 寬/2` 和預設時相同。截圖只剩圖示和百分比，沒有被裁切。`$V prefs notch.compactStatusWidthOffset` 回報 `-52`。
- **最寬。**執行 `$V ax increment "摘要寬度" --role AXSlider --window "Boughmate 設定" --times 80`，再執行 `$V shot size-widest`。滑桿值為 `341 點`，按鈕 `341x32`，中心點不變，截圖重新出現 `CPU`、`記憶體` 標籤。
- **厚度（外接螢幕）。**執行 `$V ax decrement "摘要厚度" --role AXSlider --window "Boughmate 設定" --times 60`，拍 `size-thinnest`；再 `increment --times 80`，拍 `size-thickest`。面板按鈕的高度跟著滑桿變（16 點到 88 點），寬度與中心點不變。最薄時是一行圖示加讀值，網路只剩圖示；最厚時加上標籤和進度條，網路沒有比例所以沒有進度條。
- **厚度（內建螢幕）。**標籤是 `補充列厚度`，只影響滑鼠停留時出現的第二列。展開方式要選「點擊」，選「滑鼠停留」時沒有這條滑桿。調整後執行 `$V ax hover "瀏海" --window "Boughmate 設定"`、等 1.5 秒，再執行 `$V ax hover "展開 Boughmate" --role AXButton`、等 1.5 秒，然後 `$V shot`。面板視窗變高，第二列出現電池、磁碟、網路。
- **恢復自動尺寸。**執行 `$V ax press "恢復自動尺寸" --window "Boughmate 設定"`，再執行 `$V shot size-restored`。按鈕回到 `313x32`，滑桿回到 `313 點`，`$V prefs notch.compactStatusWidthOffset` 為 `0`。
- **輔助使用名稱。**最窄時讀 `size-narrowest.ax.txt`。每個指標仍有 `AXUnknown label="CPU"`、`label="記憶體"`。
- **Proof.**保存 `size-default`、`size-narrowest`、`size-widest`、`size-restored` 的 `.png` 與 `.ax.txt`，並記錄每一步的按鈕座標和中心點。

## Gotchas

- 上面的數字是 2026-12-11、五個指標的結果。內建 Retina（1512 點寬）：寬度 261–341 點、預設 313，補充列厚度 16–88、預設 30。外接 BenQ（1920 點寬）：寬度 280–480 點、預設 400，厚度 16–88、預設 30，中心點 x=960。換螢幕或換指標，預設值和範圍都會不同，要比較的是「前後相對」和中心點，不是固定數字。
- 外接螢幕在預設厚度 30 點時，拉到最寬也不會出現標籤；標籤要靠高度。驗證「加上標籤」要調厚度，不是寬度。
- 內建螢幕的 `ax hover` 若游標原本就在面板上，不會觸發停留，補充列不出現。先把游標移到別處再移回來。這一步會移動使用者的游標，先確認使用者沒有在操作。
- 滑桿每次只移動一格；`--times` 給大一點，到底後會停在邊界。
- 內建螢幕只顯示兩個指標，其餘在補充列。只看收合列會誤以為其他指標不見了。
- 設定視窗中的「範例資料」預覽不是實際面板。一定要量 `展開 Boughmate` 按鈕的尺寸，並拍面板本身。
- 收合內容是「自動」時，播放音樂會改顯示曲名，所以啟動時要固定 `notch.compactContent` 為 `status`。
