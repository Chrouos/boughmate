---
name: verify-boughmate
description: 在真實的 macOS 桌面上啟動隔離的 Boughmate（瀏海面板、選單列圖示、設定視窗），用輔助使用 API 像使用者一樣操作，並留下截圖與 UI 結構作為證據。修改面板尺寸、收合摘要、設定頁、首頁編輯、冒險頁、通知、計時器、行事曆等使用者看得到的行為後，要證明改動在實際 App 生效時使用。
---

# 驗證 Boughmate

Boughmate 是 macOS 選單列 App：瀏海位置的 `NSPanel`、選單列圖示、獨立的「Boughmate」視窗。這個 skill 建置一份偏好設定與使用者自己那份分開的實例，用 `bin/verify-boughmate` 操作它。所有指令都在 repo 根目錄執行：

```bash
V=.claude/skills/verify-boughmate/bin/verify-boughmate
```

`Tests/run.sh` 是程式內部的行為檢查，直接呼叫 controller；這裡驗證的是使用者路徑，兩者互補，不能互相取代。

## 啟動

```bash
$V build                                   # 約 90 秒；改了 Sources/ 之後要重跑
$V launch --display builtin \
  --pref notch.compactContent -string status \
  --pref notch.compactStatusMetrics -array cpu memory battery disk network
```

- `build` 以 `BOUGHMATE_BUILD_DIR=.build/verify`、`BOUGHMATE_BUNDLE_ID=io.github.chrouos.boughmate.verify` 呼叫 `run.sh --build-only`，再編譯 `bin/ax.swift` 成 `.build/verify/ax`。Bundle ID 決定 `UserDefaults` 網域，所以不會讀寫使用者的 `io.github.chrouos.boughmate.source`。
- `launch` 先清空 `io.github.chrouos.boughmate.verify`，再寫入固定值：略過首次引導、關閉會議提醒、關閉寵物、關閉自動隱藏、關閉避開選單列圖示、介面語言 `zh-TW`、四種提示音都設為 `none`。
  - `--display builtin|external|<UUID>` 寫入 `notch.preferredDisplayID`。`builtin` 是有瀏海（`notch>0`）的螢幕，`external` 是沒有瀏海的螢幕。
  - `--language en|ja|zh-TW` 改介面語言，標籤也會跟著換。功能地圖的標籤以 `zh-TW` 為準。
  - `--pref <key> <-bool|-int|-float|-string|-array> <值…>` 可重複，啟動前寫入。App 啟動後會快取偏好，執行中改 `defaults` 不會生效，要改就 `stop` 再 `launch`。
- 就緒的判斷：輔助使用樹裡出現 `AXButton label="展開 Boughmate"`（英文介面是 `Expand Boughmate`），代表面板已經畫好並能點擊。啟動成功會印出 `ready pid=… run=… evidence=…`。
- 重新開啟：`$V restart` 結束並重新啟動同一個實例，保留偏好，用來驗證重開後仍保存的狀態。
- 拆除：`$V stop`，見「清理」。

## Doctor

```bash
$V doctor
```

唯讀。依序檢查：實例的 pid 仍在執行 `.build/verify/Boughmate`、內嵌的建置版本是否等於 `HEAD`、`Sources/` 是否比建置還新、終端機是否有輔助使用權限、面板與設定視窗的位置、偏好網域的鍵數、所有螢幕（UUID、瀏海高度、位置），以及其他不是這次啟動的 Boughmate。任何操作結果看起來不對時先跑這個。出現 `FAIL` 就不要繼續驅動。

## 操作

所有操作都透過 `$V ax <指令> <標籤> [選項]`，pid 會自動帶入。標籤比對 `AXDescription`、`AXTitle`，或靜態文字的 `AXValue`，必須完全相同；結尾加 `*` 就只比對開頭，例如 `"CPU*"` 找得到 `CPU, 44%, 平均 41%`。

| 指令 | 用途 |
| --- | --- |
| `ax tree [--window <標題>] [--depth N]` | 印出輔助使用樹：角色、`label`、`title`、`value`、`@x,y 寬x高`（左上原點的螢幕座標） |
| `ax windows` | 列出視窗。第一個無標題的 `AXWindow` 就是瀏海面板，設定視窗標題是 `Boughmate` |
| `ax find <標籤> [--role R] [--window W]` | 找元素並印出位置。找不到時沒有輸出，但結束碼仍是 0，所以腳本要看輸出 |
| `ax press <標籤>` | 觸發 `AXPress`，按鈕、選單項目、勾選框都能用，不會移動游標 |
| `ax press <目前的值> --role AXPopUpButton` | 打開彈出選單（標籤是目前的值，例如 `繁體中文`），再用 `ax press <項目> --role AXMenuItem` 選擇 |
| `ax select <標籤> --window "Boughmate"` | 選取設定側欄的分類，例如 `瀏海`、`系統狀態` |
| `ax increment\|decrement <標籤> --role AXSlider [--times N]` | 一次移動滑桿一格，印出新值。拉到底就給大一點的 N |
| `ax set <標籤> <數字>` | 直接設定滑桿的值 |
| `ax click\|hover <標籤>` | 送出真的滑鼠事件，**會移動使用者的游標**。只在 `press` 無效時使用 |
| `ax menu <標籤> <項目>` | 打開元素的右鍵選單並按下項目，不會移動游標 |
| `ax drag <標籤> <dx> <dy> [--corner]` | 真的拖曳，`--corner` 從右下角的縮放把手開始。**會移動使用者的游標**，結束後放回原位，先執行 `$V wait-idle` |
| `ax displays` | 列出螢幕 UUID、瀏海高度、位置 |

固定入口：

- 選單列圖示：`--window menubar`。項目有 `展開面板`／`收合面板`、`計時器` 底下的 `1 分`…`25 分`、`設定⋯`、`同步歌詞（LRCLIB）`、`提示音`、`結束 Boughmate`。選單不用打開，直接 `ax press "設定⋯" --window menubar` 就能觸發。選單文字只在打開時更新，用 AX 讀到的標題（例如計時器剩餘時間、`展開面板`／`收合面板`）可能是舊的，狀態要看面板本身。
- 面板：`展開 Boughmate`／`收合 Boughmate` 按鈕；收合摘要的每個指標是一個 `AXUnknown`，`label` 是指標名稱，例如 `CPU`、`記憶體`。
- Hook 通知：`echo '<JSON>' | $V notify claude|codex`，走的是 App 自己的 `--claude-notify`／`--codex-notify` 入口，和 Claude Code、Codex 的 hook 呼叫方式相同。

各功能的完整操作方式見 [features/README.md](features/README.md)。

## 證據

```bash
$V shot <名稱>                       # 瀏海面板，四周留邊
$V shot <名稱> <標籤> [--window W]   # 只拍某個元素
```

每次 `shot` 會在 `.build/verify-evidence/<run-id>/` 寫入 `<名稱>.png` 截圖，以及 `<名稱>.ax.txt` 整個 App 的輔助使用樹。`$V evidence` 印出這個資料夾。`.build/` 已被 Git 忽略。

證明的標準：

- 走使用者的路徑：選單列、設定視窗、面板按鈕、hook 指令。不要改 controller 的屬性，也不要用 `Tests/` 的內部呼叫代替。
- 同時記錄操作和結果：改尺寸前後各拍一張，附上面板按鈕的 `@x,y 寬x高`。只拍最後的畫面不夠。
- 檢查副作用：用 `$V prefs [key]` 讀出偏好網域裡實際存的值（`notch.homeLayout` 這類資料會印成 JSON），例如滑桿拉到底後的 `notch.compactStatusWidthOffset`。
- 用眼睛看截圖：讀值與單位要完整，不能被裁掉或重疊。輔助使用標籤存在不代表畫得出來。
- 驗證尺寸時，依 `AGENTS.md` 的要求涵蓋最窄、最薄、預設與較大四種尺寸，以及內建（`--display builtin`）和外接（`--display external`）兩種螢幕。中心點 `x + 寬/2` 在調整前後要相同。

## 清理

```bash
$V stop
```

只結束 pid 檔記錄、而且執行檔確實是 `.build/verify/Boughmate` 的程序，也會結束它的媒體橋接子程序，接著刪除 `io.github.chrouos.boughmate.verify` 網域和 `.build/verify/run/`。`.build/verify-evidence/<run-id>/` 會保留，結束時印出路徑。絕不要用程序名稱結束程式：`pgrep -x Boughmate` 可能找到使用者自己的實例。每次失敗的嘗試之後也要跑 `stop`。

## 注意事項

- **使用者自己的 Boughmate 可能正在執行。**`launch` 和 `doctor` 會列出它，但不要驅動或結束它。兩個實例會同時接收 hook 通知，在同一個螢幕上也會互相重疊。使用者的面板在哪個螢幕，驗證實例就放到另一個（用 `--display` 指定）。要在同一個螢幕上驗證，先請使用者自己結束他們的實例。
- **面板展開後，任何其他 App 的點擊都會讓它收合**（全域滑鼠監聽，屬於正常行為）。使用者在操作電腦時，展開狀態可能只維持一兩秒。要驗證展開後的內容，先用 `$V wait-idle [毫秒] [最多等幾秒]`（預設閒置 3 秒、最多等 20 秒）等到空檔，再把整段操作放在同一個指令裡連續執行；等不到就請使用者暫停操作。不要誤判成 bug。設定視窗不受影響。
- **不要改到使用者的 hook。**App 啟動時，如果 `~/.claude/settings.json` 或 `~/.codex/hooks.json` 指向的 Boughmate 已經不存在，會把它們改成指向自己。`launch` 會先檢查，遇到這種情況就拒絕啟動，請使用者先修好自己的那份。`stop` 會比對這兩個檔案在期間有沒有變。介面上的 `更新 hook`、`設定 hook` 也會寫入這兩個檔案，不要按。
- 第一次採樣前 CPU 顯示 `—`，等一秒再拍。
- 設定視窗打開時 `NSApp.activate()` 會搶走焦點。
- 內建螢幕的收合摘要左右分開，中間是相機區；只有兩個指標放得下，其他指標在滑鼠停留時才出現在補充列（展開方式選「滑鼠停留」時沒有補充列，停留會展開面板）。
- `shot` 的 AX 樹包含所有視窗；設定視窗開著時，面板之外的內容也會出現在 `.ax.txt` 裡。
- 終端機需要「輔助使用」權限（`ax` 會回報 `FAIL … lacks Accessibility permission`）和「螢幕錄製」權限（沒有時截圖只有桌布）。
