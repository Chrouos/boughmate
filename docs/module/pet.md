# 像素寵物

[English](en/pet.md)

像素寵物待在瀏海右側，右邊的[選單列圖示](menu-bar.md)太多時移到左側。Agent（Codex 或 Claude Code）工作時牠跟著走，做完一輪時歡呼，有通知時叼信給你。

在 **設定 → 寵物** 選一隻，或[加入自己畫的角色](#自製像素寵物)。這十五隻是內建的，也會出現在[冒險](quest.md)頁：

| | | |
| :---: | :---: | :---: |
| <img src="../images/pets/snowSparrow-idle.gif" width="72" alt="雪雀"><br>雪雀 | <img src="../images/pets/waddlePenguin-idle.gif" width="72" alt="小企鵝"><br>小企鵝 | <img src="../images/pets/chubbyCat-idle.gif" width="72" alt="胖胖貓"><br>胖胖貓 |
| <img src="../images/pets/campFox-idle.gif" width="72" alt="營火狐狸"><br>營火狐狸 | <img src="../images/pets/napBear-idle.gif" width="72" alt="愛睏熊"><br>愛睏熊 | <img src="../images/pets/roundHedgehog-idle.gif" width="72" alt="圓刺蝟"><br>圓刺蝟 |
| <img src="../images/pets/pondFrog-idle.gif" width="72" alt="池塘青蛙"><br>池塘青蛙 | <img src="../images/pets/nightOwl-idle.gif" width="72" alt="貓頭鷹"><br>貓頭鷹 | <img src="../images/pets/meadowRabbit-idle.gif" width="72" alt="長耳兔"><br>長耳兔 |
| <img src="../images/pets/floppyDog-idle.gif" width="72" alt="垂耳狗狗"><br>垂耳狗狗 | <img src="../images/pets/borderCollie-idle.gif" width="72" alt="機靈邊牧"><br>機靈邊牧 | <img src="../images/pets/samoyed-idle.gif" width="72" alt="微笑薩摩耶"><br>微笑薩摩耶 |
| <img src="../images/pets/calicoCat-idle.gif" width="72" alt="三花貓"><br>三花貓 | <img src="../images/pets/tabbyCat-idle.gif" width="72" alt="虎斑貓"><br>虎斑貓 | <img src="../images/pets/tuxedoCat-idle.gif" width="72" alt="賓士貓"><br>賓士貓 |

寵物的底色跟著 **設定 → 瀏海** 選的背景，看起來和瀏海是同一塊面板。

## 每個動作的樣子

| 動作 | 雪雀 | 小企鵝 | 胖胖貓 |
| --- | :---: | :---: | :---: |
| `mail` | <img src="../images/pets/snowSparrow-mail.gif" width="72" alt="雪雀叼信"><br>叼信 | <img src="../images/pets/waddlePenguin-mail.gif" width="72" alt="小企鵝踢球"><br>踢球 | <img src="../images/pets/chubbyCat-mail.gif" width="72" alt="胖胖貓叼信送信"><br>叼信送信 |
| `poke` | <img src="../images/pets/snowSparrow-poke.gif" width="72" alt="雪雀戳一下"><br>戳一下 | <img src="../images/pets/waddlePenguin-poke.gif" width="72" alt="小企鵝戳一下"><br>戳一下 | <img src="../images/pets/chubbyCat-poke.gif" width="72" alt="胖胖貓戳一下"><br>戳一下 |
| `cheer` | <img src="../images/pets/snowSparrow-cheer.gif" width="72" alt="雪雀拍翅歡呼"><br>拍翅歡呼 | <img src="../images/pets/waddlePenguin-cheer.gif" width="72" alt="小企鵝拍鰭跳躍"><br>拍鰭跳躍 | <img src="../images/pets/chubbyCat-cheer.gif" width="72" alt="胖胖貓開心蹦跳"><br>開心蹦跳 |
| `run` | <img src="../images/pets/snowSparrow-run.gif" width="72" alt="雪雀飛行"><br>飛行 | <img src="../images/pets/waddlePenguin-run.gif" width="72" alt="小企鵝肚皮滑行"><br>肚皮滑行 | <img src="../images/pets/chubbyCat-run.gif" width="72" alt="胖胖貓奔跑跳躍"><br>奔跑跳躍 |
| `walk` | <img src="../images/pets/snowSparrow-walk.gif" width="72" alt="雪雀雙腳跳步"><br>雙腳跳步 | <img src="../images/pets/waddlePenguin-walk.gif" width="72" alt="小企鵝左右搖擺"><br>左右搖擺 | <img src="../images/pets/chubbyCat-walk.gif" width="72" alt="胖胖貓四腳踏步"><br>四腳踏步 |
| `idle` | <img src="../images/pets/snowSparrow-idle.gif" width="72" alt="雪雀東張西望"><br>東張西望 | <img src="../images/pets/waddlePenguin-idle.gif" width="72" alt="小企鵝站著張望"><br>站著張望 | <img src="../images/pets/chubbyCat-idle.gif" width="72" alt="胖胖貓坐著搖尾巴"><br>坐著搖尾巴 |
| `sleep` | <img src="../images/pets/snowSparrow-sleep.gif" width="72" alt="雪雀閉眼縮身睡覺"><br>閉眼縮身睡覺 | <img src="../images/pets/waddlePenguin-sleep.gif" width="72" alt="小企鵝縮身呼吸"><br>縮身呼吸 | <img src="../images/pets/chubbyCat-sleep.gif" width="72" alt="胖胖貓蜷縮睡覺"><br>蜷縮睡覺 |

圖片下方是設定頁顯示的動作名稱。三花貓、虎斑貓和賓士貓的動作與名稱都和胖胖貓相同。其他九種角色大多使用「睡覺」「走路」這類預設名稱。例外是貓頭鷹的 `run` 叫「飛行」，三隻狗的部分動作也有自己的名稱，例如垂耳狗狗的 `idle` 叫「歪頭搖尾巴」。

## 什麼時候出現哪個動作

寵物一次只做一個動作。同時符合多個條件時，做順序最前面的那個。

| 順序 | 動作 | 出現時機 | 持續多久 |
| :---: | --- | --- | --- |
| 1 | `mail` | 有新通知或未讀通知 | 動 1.2 秒，然後叼著信，直到你打開通知 |
| 2 | `poke` | 沒有通知時點一下寵物 | 播一次，約 1 秒 |
| 3 | `cheer` | Agent 完成一輪工作 | 播一次，1.2 秒 |
| 4 | `sleep` | 使用電池，電量 10% 以下 | 直到接上電源或電量回升 |
| 5 | `run` | [Mac 吃緊](#mac-吃緊的條件)連續 4 秒 | 直到狀況解除 |
| 6 | `walk` | 有 Agent 正在工作 | 直到所有工作階段結束 |
| 7 | `idle` | 剛忙完，或剛被戳過 | 2 分鐘 |
| 8 | `sleep` | 以上都沒有，或剛開啟 Boughmate | 直到有事發生 |

- **打開通知。** 點叼著信的寵物。
- **跟著 Agent 工作。** `walk` 需要 `UserPromptSubmit` 與 `SessionEnd` hook，設定方式見[開啟 Codex 或 Claude Code 通知](ai.md#開啟-codex-或-claude-code-通知)。Claude Code 還有子代理在背景工作時，寵物會繼續走。
- **Agent 被強制結束。** 沒有送出結束事件時，工作狀態在最後一個事件的 3 小時後清除。
- **不播放動畫的時候。** 瀏海收進螢幕上緣，或系統開啟「減少動態效果」時，寵物停在固定畫面，但仍會切換動作。

### Mac 吃緊的條件

下列任一狀況連續 4 秒，寵物就開始跑：

| 讀值 | 條件 |
| --- | --- |
| CPU | 使用率達 90% |
| 記憶體 | 使用超過 80% |
| 散熱 | 狀態為「過熱」 |
| 磁碟 | 可用空間 5% 以下 |

使用電池且電量低於 20%，或開啟低耗電模式時，寵物不跑，以免動畫耗電。

寵物只看面板正在顯示的讀值，不會另外讀取系統狀態。收合摘要、首頁或系統狀態頁沒有顯示讀值時，`run` 和低電量的 `sleep` 不會出現。磁碟空間也只在畫面上有磁碟時判斷。螢幕睡眠時讀值暫停，寵物改做其他符合條件的動作。

### 歡呼和叼信的順序

Agent 完成一輪時，如果開著通知，同一個回覆也會變成信。寵物先叼信，等你打開或信自動消失後才歡呼。沒有開通知時立刻歡呼，中斷、出錯和結束工作階段都不歡呼。

| 狀況 | 寵物怎麼做 |
| --- | --- |
| 信一直沒打開 | 回覆 60 秒後自動消失，接著歡呼。 |
| 等了超過 90 秒，例如被批准提醒擋住 | 不補歡呼。 |
| 等待時又有 Agent 完成 | 只歡呼一次。 |
| 歡呼到一半有新的信，或被戳一下 | 先做那個動作，之後從頭歡呼。 |
| 瀏海收進螢幕上緣，或螢幕鎖定 | 等看得見寵物再歡呼，一樣最多等 90 秒。 |

## 寵物大小

寵物沒有單獨的大小設定，會填滿收合橫條的高度。左側唱片也一樣。

| 狀態 | 大小 |
| --- | --- |
| 收合 | 24 到 60 點，在 **設定 → 瀏海** 調整厚度 |
| 有實體瀏海，且顯示系統狀態收合摘要 | 等於瀏海高度 |
| 展開 | 面板內容高度的一半，最大 96 點 |

## 自製像素寵物

自訂角色是一份 JSON 檔，格式和內建角色相同。最簡單的做法是複製內建雪雀 [`snowSparrow.json`](../../Resources/Pets/snowSparrow.json)，再修改成自己的角色。

1. 複製 `snowSparrow.json`，檔名可以自己取，例如 `my-sparrow.json`。
2. 把 `id` 改成不重複的值，例如 `my-sparrow`，並把 `name` 改成要顯示的名稱，例如「我的雪雀」。`id` 沒有改的話，會和內建雪雀重複而無法載入。
3. 依下方[畫格格式](#畫格格式)修改 `motions` 中各動作的像素圖。
4. 在 **設定 → 寵物** 按 **加入寵物⋯** 選擇這份 JSON，或直接把檔案拖到「加入寵物」那一列。Boughmate 會檢查格式，複製到 `~/Library/Application Support/Boughmate/Pets/<id>.json`，並立刻換成新角色。
5. 之後修改了 JSON，再加入一次就會取代舊的那份。不合規格時，同一列會說明原因。

也可以在「寵物資料夾」那一列按 **開啟**，自己放檔案，再按 **重新載入**。別人分享的角色也用同樣的方式加入。

### 檔案結構

以雪雀為例，省略畫格內容後的結構如下：

```jsonc
{
  "version": 1,
  "id": "my-sparrow",
  "name": "我的雪雀",
  "size": 20,
  "motions": {
    "sleep": { "label": "閉眼縮身睡覺", "frames": [/* 4 格 */] },
    "walk": { "label": "雙腳跳步", "frames": [/* 4 格 */] },
    "run": { "label": "飛行", "frames": [/* 4 格 */] },
    "mail": { "label": "叼信", "frames": [/* 4 格 */] },
    "poke": { "label": "戳一下", "frameMilliseconds": 120, "frames": [/* 8 格 */] },
    "idle": { "label": "東張西望", "frames": [/* 16 格 */] },
    "cheer": { "label": "拍翅歡呼", "frameMilliseconds": 120, "frames": [/* 10 格 */] }
  }
}
```

| 欄位 | 必填 | 格式 |
| --- | --- | --- |
| `version` | 是 | 目前填 `1`。 |
| `id` | 是 | 唯一識別碼，最多 64 字元，只能用英數字、連字號及底線。內建雪雀是 `snowSparrow`，自訂角色不可與它或其他角色重複。 |
| `name` | 是 | 角色選單顯示的名稱，最多 60 字。 |
| `size` | 是 | 畫布邊長，可填 8 至 32。雪雀是 `20`，也就是 20 × 20 像素。 |
| `motions` | 是 | 必須有 `sleep`、`walk`、`run`、`mail` 四個動作。`idle`、`poke`、`cheer` 選填，見[選填的動作](#選填的動作)。各動作何時出現見[什麼時候出現哪個動作](#什麼時候出現哪個動作)。 |
| `frames` | 是 | 該動作的畫格，1 到 16 格，依序循環播放。`poke` 和 `cheer` 只播一次。 |
| `label` | 否 | 設定頁顯示的動作名稱，最多 40 字，例如雪雀把 `walk` 顯示為「雙腳跳步」。沒填時顯示預設名稱。 |
| `frameMilliseconds` | 否 | 每格停留的毫秒數，可填 80 到 2000。沒填時 `sleep`、`idle`、`walk` 為 320，`run`、`mail` 為 160，`poke`、`cheer` 為 110。雪雀的 `poke` 和 `cheer` 設為 120。 |
| `palette` | 否 | 顏色表，一個英文字母對應一個 `#RRGGBB`，例如 `{"w": "#F4F7FD"}`。 |
| `colors` | 否 | 該動作的彩色畫格，格數和大小與 `frames` 相同，見[彩色畫格](#彩色畫格)。 |

### 選填的動作

少了選填的動作，角色一樣能載入，寵物會改做原本的事。加入 `idle` 和 `cheer` 之前做的角色檔不用修改。

| 動作 | 沒有提供時 |
| --- | --- |
| `idle` | 忙完直接睡覺。 |
| `poke` | 點擊寵物沒有反應。 |
| `cheer` | 完成一輪工作時不歡呼。 |

「減少動態效果」開啟時，`idle` 停在第一格，`poke` 和 `cheer` 停在約三分之二處的那一格（10 格時是第 7 格）。畫的時候讓這幾格能單獨看懂。

### 畫格格式

每一格是由 `size` 個字串組成的陣列，由上往下各代表一列。每個字串剛好 `size` 個字元，`#` 代表白色像素，`.` 代表透明。

雪雀 `sleep` 動作的第一格如下，是一隻縮成一團、閉眼睡覺的雪雀。實際寫在 JSON 時，每一列是一個字串，例如 `"........####........"`。

```text
....................
....................
....................
....................
....................
....................
....................
........####........
......########......
.....##########.....
....############....
....############....
...########...##....
...#########.######.
#######...#######...
.#######..#######...
..#######.#######...
.......########.....
....................
....................
```

畫的時候注意兩件事：

- **留在原本的範圍內。** 所有動作共用同一個縮放比例，由全部畫格的像素合起來的範圍決定。某個動作畫得比其他動作更外面，寵物在每個動作都會變小。
- **腳畫在同一列。** `cheer` 和 `poke` 踩在 `idle` 的地面上，沒有 `idle` 時用 `walk`。跳得太高時會降低一點，留在圓框裡。其他動作各自置中。

### 彩色畫格

只寫 `frames` 的寵物是白色的。要上色時，加上 `palette` 和 `colors`：

![同一格雪雀的三個步驟：frames 畫出白色形狀，colors 在每個像素填上顏色代號，最後畫出彩色的雪雀](../images/pets/frames-and-colors.png)

1. 在 `palette` 替每個顏色取一個英文字母當代號。
2. 把 `frames` 複製成 `colors`，再把每個 `#` 換成代號。`.` 仍是透明。
3. 替 `frames` 裡挖空的地方上色，例如眼睛。這一步可以省略。

上圖的雪雀用了這些顏色：

| 代號 | 顏色 | 用在哪裡 |
| :---: | --- | --- |
| `w` | `#F4F7FD` | 身體 |
| `s` | `#BAC8DE` | 肚子下方的陰影 |
| `g` | `#7E8EAC` | 翅膀 |
| `d` | `#526080` | 翅膀的深色部分 |
| `b` | `#F69E42` | 嘴和腳 |
| `p` | `#FFB0B2` | 腮紅 |
| `o` | `#1E1C2C` | 眼睛 |

以有嘴和腮紅的那一列為例，兩個欄位這樣對應：

```jsonc
// frames 的一列
"...###############.."
// colors 的同一列
"...wwwwwwwwwwppbbb.."
```

彩色畫格用在瀏海旁、設定頁和[冒險](quest.md)。瀏海左側的圓圈，以及等待批准的動物，仍用單色的 `frames`。

### 載入失敗與分享

不合規格的檔案不會載入，會列在 **設定 → 寵物** 的「未載入的檔案」，並說明原因，例如 `id` 重複或某個動作的列數不對。修正後在「寵物資料夾」那一列按 **重新載入** 即可。單一檔案上限 160 KB。

分享角色時傳這一份 JSON 就好。刪除正在使用的自訂角色後重新載入，會暫時切回內建角色。

### 內建角色

內建角色從專案的 [`Resources/Pets/`](../../Resources/Pets/) 載入，格式與自訂角色相同。要新增或修改內建角色，直接在這個資料夾新增或編輯 JSON。從原始碼建置或重新打包時，腳本會同步整個資料夾。
