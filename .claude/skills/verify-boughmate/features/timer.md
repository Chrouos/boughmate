# 計時器

使用者從選單列或計時器頁選一個長度開始倒數。倒數時收合列左側出現縮小中的圓餅與剩餘時間，時間到會響鈴並顯示鈴鐺；倒數在重新開啟後仍會繼續。

## Sub-features

- `timer-start-menubar` 選單列 `計時器` 底下的 `1 分`…`25 分` 開始倒數。
- `timer-compact` 收合列顯示 `計時器剩餘 M:SS` 按鈕。
- `timer-pause` 暫停後標籤變成 `計時器已暫停，剩餘 M:SS`，時間停住。
- `timer-persist` 重新開啟 App 後，倒數或暫停的狀態仍在。
- `timer-cancel` 取消後收合列的計時器消失。

## How to get to it (user POV)

- 選單列圖示 → `計時器` → 選一個長度。
- 在 App 總管釘選計時器，展開面板的計時器頁。
- 首頁的計時器卡片。

## Driving it with verify-boughmate

Preconditions:

- 以 `$V launch --display <螢幕>` 啟動，`$V doctor` 沒有 `FAIL`。提示音已由 `launch` 設為 `none`。
- 讀計時器狀態用 `$V ax tree | grep -o 'label="計時器[^"]*"'`。

- **開始倒數。**執行 `$V ax press "5 分" --window menubar`。收合列出現 `label="計時器剩餘 5:00"`，面板變寬；拍 `$V shot timer-running`。
- **暫停。**執行 `$V ax press "暫停" --window menubar`。標籤變成 `計時器已暫停，剩餘 M:SS`，隔 3 秒再讀一次，數字相同。
- **重新開啟。**執行 `$V restart`（結束並重新啟動，保留偏好）。暫停中的倒數仍是同一個標籤；倒數中的則繼續少，例如開始 4 秒後重啟讀到 `計時器剩餘 4:56`。
- **取消。**執行 `$V ax press "取消" --window menubar`。收合列沒有 `計時器` 標籤，面板回到原寬度。
- **Proof.**保存倒數中、暫停、重啟後、取消後的截圖與 `.ax.txt`。

## Gotchas

- 選單列的 `計時器剩餘 …` 項目只在打開選單時更新，透過 AX 讀到的是舊值，暫停後還可能消失。以收合列按鈕為準。
- `暫停` 與 `繼續` 是同一個項目，選單沒更新時標題可能是舊的，但 `ax press "暫停"` 仍能觸發。
- 倒數會改變收合列的寬度，驗證尺寸前先取消倒數。
- 時間到（鈴鐺）沒有驗證：要等滿一分鐘。
- 2026-12-11 開始、暫停、重啟保存、取消驗證過。
