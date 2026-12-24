# AI 額度與瀏海通知

Boughmate 可以顯示 Codex 與 Claude Code 的剩餘額度，也能在助理回覆完成或等待批准時通知你。

| 想做什麼 | 需要準備 | 說明 |
| --- | --- | --- |
| 查看 Codex 額度 | 安裝 Codex CLI，並以 ChatGPT 帳號登入 | [查看 Codex 額度](#查看-codex-額度) |
| 查看 Claude Code 額度 | 讓 Claude Code 的 `statusLine` 回報給 Boughmate | [查看 Claude Code 額度](#查看-claude-code-額度) |
| 收到回覆與批准通知 | 在助理的設定檔加入 Boughmate 的 hook | [開啟 Codex 或 Claude Code 通知](#開啟-codex-或-claude-code-通知) |

`statusLine` 與 hook 都可以在設定頁一鍵寫入，不必手動編輯。

## 執行檔路徑

手動設定 `statusLine` 或 hook 時，命令裡要填 Boughmate 執行檔的絕對路徑：

| 執行方式 | 執行檔路徑 |
| --- | --- |
| 安裝版 | `/Applications/Boughmate.app/Contents/MacOS/Boughmate` |
| 從原始碼建置 | 專案資料夾下的 `.build/Boughmate` |

## 查看 Codex 額度

1. 安裝 Codex CLI，並用 ChatGPT 帳號登入。
2. 在 Boughmate 的 **App 總管** 開啟 **AI 額度**。常用的話可以在總管釘選這個分頁，或從 **首頁 → 編輯 → 新增小工具** 加入「AI 額度」卡片。

![微雪背景下的 AI 額度頁面，使用範例帳號與用量](../images/ai-usage.png)

AI 額度頁面為 Codex 和 Claude Code 各顯示一排：

- 上方是方案與上次更新時間。把游標停在 Codex 名稱上，可看到目前登入的帳號。
- 下方每個圓環是一個額度。圓環和中間的數字是**剩餘**額度，旁邊列出已用比例和重設時間。
- 照目前速度會在重設前用完時，重設時間下方多一行黃字，例如「照目前速度約 1 小時 10 分後用完」。速度是這段期間到目前為止的平均，只用最新一筆讀值計算，不會另外讀取資料。期間剛開始（不到 15%）時不估算，避免一開始用得多就誤報。用量忽快忽慢時，平均會低估衝刺中的速度。
- 剩餘 20% 以下時轉黃，10% 以下轉紅，與系統狀態的電量警示一致。
- 實際顯示哪些額度由服務回報決定。例如部分方案只有每週額度，頁面就只顯示每週額度。

首頁只有一張「AI 額度」卡片，會同時列出 Codex 和 Claude Code。到 **設定 → AI 額度** 可選擇卡片顯示哪些服務，至少保留一個。卡片依尺寸調整內容：小卡片只顯示一項，加寬後並排每個額度，加高後再加上進度條與重設時間。小卡片預設顯示最近使用的服務，可在 **設定 → AI 額度 → 空間不足時優先顯示** 改成剩最少的額度、固定 Claude Code 或固定 Codex；任何額度用到 80% 以上時一律改顯示那一項。

AI 額度頁面或首頁卡片顯示時，Codex 用量預設每 5 分鐘更新一次；面板收起或螢幕睡眠時不更新。到 **設定 → AI 額度** 可改成 1、5、10、15 或 30 分鐘，也可以按頁面右上角的重新整理按鈕立即更新。

收合的瀏海也能顯示 AI 額度：在 **設定 → 瀏海** 把收合內容選為「AI 額度」，或在 **設定 → 系統狀態** 勾選 Codex、Claude，和系統讀值放在一起。

## 查看 Claude Code 額度

### 自動設定

在 **設定 → AI 額度 → Claude Code** 按「設定狀態列」。Boughmate 會把 `statusLine` 寫進 `~/.claude/settings.json`，指向目前執行中的 Boughmate，原檔另存為 `settings.json.boughmate-backup`。還沒收到額度時，AI 額度頁面的 Claude Code 列有 **前往設定** 按鈕，直接開到這裡。

如果你已經有自己的狀態列，Boughmate 會把它接在後面：Boughmate 先記下額度，再把同一份資料交給你原本的命令，Claude Code 裡顯示的仍是你原本的狀態列。寫進設定檔的命令會變成 `Boughmate --claude-usage --chain '<原本的命令>'`。想拿掉 Boughmate 時，在同一列按 **還原原本的狀態列**。

### 手動設定

從「設定狀態列」按鈕的選單可以複製設定。把下列 `statusLine` 加進 `~/.claude/settings.json`，並把路徑換成你的 Boughmate [執行檔路徑](#執行檔路徑)：

```json
{
  "statusLine": {
    "type": "command",
    "command": "'/Applications/Boughmate.app/Contents/MacOS/Boughmate' --claude-usage"
  }
}
```

已有自訂狀態列時，自動設定會替你串接，不需要手動處理。想自己寫的話，在命令後面加上 `--chain '<原本的命令>'`。

### 確認有收到

設定好後，在使用支援方案的 Claude Code 工作階段取得一次回覆，再到 **App 總管 → AI 額度** 查看。Claude Code 只在提供資料時更新，頁面會標出上次更新時間。最近一次收到的額度保存在本機 `~/Library/Application Support/Boughmate/claude-usage.json`。

## 開啟 Codex 或 Claude Code 通知

### 自動設定

1. 開啟 Boughmate，到 **設定 → AI 額度**，在 **連線與通知** 打開想用的助理。
2. Boughmate 會把 hook 加進對應的設定檔，保留檔案裡的其他設定與 hook，原檔另存為 `.boughmate-backup`。

   | 助理 | 設定檔 |
   | --- | --- |
   | Codex | `~/.codex/hooks.json` |
   | Claude Code | `~/.claude/settings.json` |

3. 使用 Codex 時，回到 Codex 執行 `/hooks`，檢查並信任這些 hook。

尚未設定，或 hook 指向其他位置的 Boughmate、由舊版寫入、重複出現時，來源旁會出現「設定 hook」或「更新 hook」。Boughmate 啟動時也會自動更新自己的 hook。Codex 會略過內容變過的 hook，所以每次更新後都要回到 Codex 執行 `/hooks` 重新信任，信任前來源下方會一直顯示提醒。設定檔不是有效的 JSON 時，Boughmate 不會修改它，請從按鈕選單複製設定，依[手動設定](#手動設定-hook)自行加入。

### 確認 hook 有接通

1. 在 **設定 → 通知** 按 **測試通知**，預覽批准或回覆橫幅的樣子。
2. 在助理中完成一輪對話，再到 **設定 → AI 額度**，看每個助理下方的狀態：

   | 狀態 | 意思 |
   | --- | --- |
   | 上次收到事件（例如「2 分鐘前」） | hook 已接通。 |
   | 已設定，請在 Codex 執行 /hooks 信任它們 | Codex 還沒信任這些 hook，或還沒有事件送來。 |
   | 已設定，等待第一個事件 | Claude Code 的 hook 已寫入，還沒收到事件。 |
   | 尚未設定 hook | 這個來源沒有 Boughmate 的 hook，不會收到通知。 |
   | hook 需要更新 | hook 指向另一份 Boughmate、由舊版寫入或重複出現，按「更新 hook」改成目前這份。 |

### 收到通知時

瀏海右側的[像素寵物](pet.md)會叼著信。點寵物可以查看來源、專案與內容。想讓橫幅自動出現，在 **設定 → 通知 → 橫幅** 開啟「收到時自動展開」，並選擇橫幅的動畫。收到批准提醒時，按橫幅右側的 App 圖示，就會切到助理所在的 App，例如終端機、編輯器或 Codex，同時收起通知。只會切到 App，不會切到其中的分頁或視窗。hook 判斷不出 App 時，或那個 App 已經關掉時，就不顯示圖示。提示音的設定見 [計時器與提示音](timer.md#提示音)。

通知會標出助理所在的專案資料夾；工作資料夾是家目錄或磁碟根目錄時不顯示專案。

hook 會讀取這些內容：

- **事件本身。** 事件類型、工作階段、回合和子代理的識別碼，以及工作資料夾的名稱，用來顯示通知和追蹤進度。
- **工具名稱與輸入。** 例如要執行的指令、要修改的內容。用來在[批准卡片](#在瀏海批准或拒絕)列出請求，並在[冒險](#冒險)顯示簡短的動作。
- **Claude Code 的對話紀錄檔，只在等待批准時。** 你可能直接在終端機回答，而 Claude Code 不會通知 hook，所以 hook 會讀紀錄檔的最後 1 MB 和等待期間新增的內容，找出這次工具呼叫有沒有結果。這段紀錄包含對話，但 hook 只比對工具呼叫和結果，找到後只告訴 Boughmate「已回答」。Codex 的對話紀錄不會讀取。

對話紀錄的內容只留在 hook 的記憶體裡，不會保存，也不會傳給 Boughmate 或送到網路。工具的內容只經過本機連線傳給 Boughmate 顯示，不會寫入檔案，也不會送到網路。

![收合面板下方的 Codex 等待批准通知](../images/notification.png)

### 在瀏海批准或拒絕

助理等待批准時，瀏海下方會出現一張卡片，列出助理要執行的內容，例如指令、修改的內容或網址，以及「允許」「拒絕」兩個按鈕。不論「收到時自動展開」有沒有開，卡片都會出現。按下後助理就照你的決定繼續，拒絕時會告訴助理是你在 Boughmate 拒絕的。

- **Claude Code** 會同時在終端機詢問，兩邊都能回答。在終端機回答後，卡片會自己收起。
- **Codex** 要等 Boughmate 回覆才會在終端機詢問。卡片右上角會倒數 60 秒，時間到或按下助理的 App 圖示，就交回終端機詢問。
- **看完才能允許。** 卡片會依內容變高，也會列出助理說明的原因。內容更長時要往下捲到底，「允許」才會亮起。超過 12,000 位元組或 600 行的請求直接交回助理。
- **看得到改了什麼。** 修改檔案的請求逐行列出差異：紅底「-」是刪掉的，綠底「+」是新增的，離修改處遠的內容用「…」略過。覆寫整個檔案時，會和磁碟上目前的內容比較；讀不到原檔時標出 `overwrite: true`。差異只在本機傳給 Boughmate 顯示，不會保存。
- **不會自動允許。** Boughmate 沒有開啟、會議進行中，或關掉了這個功能時，助理會立刻照原本的方式在終端機詢問。
- **hook 要是最新的。** 舊版或手動寫的批准 hook 可能在背景執行，或太早被助理結束，助理收不到按鈕的回答。遇到這種情況只顯示通知，不出現按鈕；在設定裡重新設定 hook 即可。
- **剛出現的卡片不接受點按。** 卡片落下後約半秒內的點按不算數，避免原本要點別處的滑鼠剛好按到「允許」。
- **關掉卡片就交回。** 關掉或略過卡片時，助理會立刻在終端機詢問。多個工作階段同時請求時，一次顯示一張，回答後接著顯示下一張。
- **需要更多回答的請求留在助理。** Claude Code 的提問（`AskUserQuestion`）和計畫確認（`ExitPlanMode`）只顯示通知，要回到終端機回答。

不想用的話，到 **設定 → AI 額度 → 連線與通知** 關掉「在瀏海批准或拒絕」。關掉後不需要改 hook，助理會立刻在終端機詢問。

Boughmate 和 hook 之間透過只有你的帳號能存取的本機連線溝通，不經過網路，也不會寫入任何檔案。

### 多則通知的順序

一次只顯示一則通知，其餘排在後面。橫幅會顯示「+數量」，信封右上角也會出現小圓點。

- **批准提醒優先。** 其他工作階段的回覆不會蓋掉還沒看過的批准提醒，而是排在它後面。
- **同一工作階段只留最新的。** 例如批准後的回覆會收掉原本的批准提醒。背景子代理的請求還在等你回答時例外：請求會留著，助理這一輪的回覆不另外通知，等子代理都回來後再通知最後的回覆。
- **依序出現。** 看完或收回目前這則後，下一則接著出現。回覆通知收到 60 秒後自動收起，最多排 8 則。
- **會議中保持安靜。** 行事曆上有附會議連結的活動正在進行時，助理的通知不播提示音，也不自動展開橫幅，只留在寵物或瀏海旁，避免分享螢幕時被所有人看到。可在 **設定 → 通知 → 橫幅** 關掉。只能從行事曆判斷，所以要開啟會議提醒；沒有排進行事曆的會議不算。
- **額度重設通知。** 額度用到 90% 以上時，到了重設時間會收到「Claude 額度已重設 · 5 小時」這類通知。平常的重設不打擾。重設時間來自最後一筆讀值，Boughmate 只在那個時間醒一次，不會另外讀取。
- **批准提醒會等你。** 批准提醒不會在 60 秒後消失，會留到同一個工作階段的下一個事件：新的提示、回覆、中斷或結束。還在背景工作的子代理所提的請求，不會因為新的提示或回覆收起。在瀏海按下允許或拒絕時，提醒會馬上收起。在助理自己的視窗回答時，等那個工具有了結果就收起。Codex 的請求被拒絕時沒有結果，提醒會留到這一輪結束。工作階段 3 小時都沒有新事件時，也會一併清掉。

### 冒險

**App 總管 → 冒險** 把還沒完成的工作階段畫成夜裡出門冒險的動物，站在哪裡就代表在做什麼。每個專案有自己的動物，重新打開 Boughmate 後通常還是同一種，只有撞到正在工作的動物時才換下一種。

- **打怪。** 自己工作的助理。下面寫專案名稱（工作資料夾的名字）、動作圖示和等級，圖示橘色是 Claude Code，綠色是 Codex。武器跟著動作換：修改檔案用劍，讀取、搜尋和查網頁用放大鏡，執行程式用法杖。收到提示的動物從帳篷走到自己的位置，再開始揮擊。游標停在動物上會顯示「執行 npm test · 5 分鐘 · 再 2 輪升級」。
- **組隊打龍。** 有子代理的助理帶著牠們，輪流出手。子代理都回來後，助理會留下來獨自面對巨龍，直到這一輪結束。後面沒有別人時，泡泡寫最近一個動作，例如「Explore · 搜尋 SaveSlot」；有別人時，游標停在動物上才顯示。這是牠們正在做的事，不是對話。最多畫 4 個子代理，總數寫在名稱旁。最多兩隊，再多的就自己打怪，子代理寫成數字。Claude Code 回覆後如果還有子代理在背景工作，隊伍會留到牠們回來。
- **火堆旁思考。** 收到提示、還沒用任何工具的助理，一動手就從火堆旁出發。火堆旁只坐一個，其他人直接站在野外想，用了第一個工具，怪物才出現。hook 沒更新或關掉工作內容時分不出來，所以不會出現。
- **紙飛機。** 助理用 `SendMessage` 傳訊息給另一個助理時出現。hook 只提供對話名稱，對不到畫面上的動物，所以不畫飛到哪裡，也不顯示訊息內容。
- **變黃，頭上有驚嘆號。** 等待批准。請求列在下方，放得下全文時直接按「允許」或「拒絕」，放不下或要修改檔案時，按「查看完整請求」打開批准卡片。一次最多列兩個，答完換下一個。
- **打贏回營。** 一輪做完時，怪物倒下化成一陣煙，動物跳一下就走回營地，名稱旁換成勾號，升級時加上箭頭，動物離開後名稱才消失。整段不到 3 秒，升級時約 4 秒。沒用任何工具就答完的，沒有怪物可打，跳一下就回營。好幾個接連做完時各走各的，場上等最後一個慶祝完才重新排位置。帳篷前只有一個位子，先到的在那裡慶祝，下一個走到時才讓位，進帳篷去。中斷或出錯不算打贏，動物直接離場。還在場上慶祝就收到新提示的，留在原地接著做；已經往回走的，從走到的地方折返。別人要求批准時，請求照常立刻出現。
- **帳篷前回血。** 最近一個做完的助理睡在這裡，收到新的提示就會起來。帳篷上方的新等級，寫的就是睡在這裡的那隻。沒有人工作也沒有人休息時，睡在那裡的是愛睏熊。
- **升級。** 每做完一輪算一次勝利，中斷或出錯不算。專案做完 1、4、9、16 輪時升到 2、3、4、5 級，依此類推。日誌卡片下緣的進度條和「再 4 輪升級」從這個次數算出來，游標停在動物上也看得到。勝利次數存在這台 Mac，用專案名稱的雜湊值記錄。
- **怪物圖鑑。** 沒有人工作時，八種怪物排在營地右邊。打敗過的有顏色，下面寫次數，還沒打敗過的只看得到黑影，游標停在上面會顯示名稱。用過工具的每一輪算打敗一隻，有子代理的那一輪算打敗巨龍。只回答問題、沒用工具的那一輪沒有怪物，等級和日誌照算。hook 沒更新或關掉工作內容時看不出用了什麼，一律算打敗一隻。圖鑑只存每種怪物的次數，從這個功能推出後開始算，所以總數通常比等級對應的輪數少。
- **小驚喜。** 每一輪都會換怪物，偶爾遇到金色史萊姆。新的一輪開始時，畫面上也可能出現發亮的寶箱、劃過的流星或提著燈籠的商人。這些只是裝飾，和工作內容無關。畫面沒有血條，因為 hook 不會說任務做到哪裡。
- **切換過去。** 點動物會切到那個助理所在的 App。
- **冒險日誌。** 沒有人工作時，下方寫這週完成幾輪，列出完成最多的三個專案和升級情形。新的一週還沒完成任何一輪時，先顯示上週的。日誌只留最近一週，專案名稱存在這台 Mac 的偏好設定。
- **hook 提醒。** 沒有人工作時，hook 需要更新、還沒信任，或還沒收到任何事件，才會列在日誌下方。已經有一個助理接好時，不會提醒你設定另一個。

自己工作的助理最多畫 6 個，有隊伍時會少一些。其餘在左上寫「還有 2 個助理」，點開看全部。頁面寬度不到 480 點時放不下場景，改列出全部的動物。關掉動畫、系統開啟「減少動態效果」或面板收起時，頁面上的一切都靜止。

不想顯示檔名和程式名稱時，到 **設定 → AI 額度 → 連線與通知** 關掉「顯示助理的工作內容」，就只顯示誰在工作。

收起面板時也看得到。**設定 → 瀏海 → 收合時顯示** 選「冒險」時，瀏海固定顯示冒險：有工作階段進行中就演出戰況，沒有人工作時顯示營地和本週完成的輪數。選「自動」時，只在有工作階段進行中時演出。畫面左邊是專案的動物、名稱和等級，右邊是牠的對手和正在做的事，攻擊會穿過鏡頭打到對面。還沒動手時對面是營火，要求批准時停手變黃，做完時怪物倒下，換成勾號，升級時換成星星和新等級，約 4 秒後收起。沒用工具就答完的，對面的營火直接換成勾號或星星。好幾個接連做完時，會等最後一個慶祝完才一起收起。有好幾個時顯示最新開始的那隻，名稱下方的腳印寫著另外還有幾個。這時音樂文字和狀態摘要會讓位，做完就回來，播放中的唱片仍在左側。點一下打開冒險。

「收合時顯示」選其他內容時，那個內容保持不變，瀏海左側多一個圓圈。裡面是那個專案的動物，外框綠色是 Codex，橘色是 Claude Code，兩種都有時是白色。有好幾個時顯示最新開始的那隻，右下角寫數量。有人要求批准時換成牠，變黃並標上驚嘆號。有人做完時換成牠，標上勾號，專案升級時顯示新等級約 4 秒，好幾個接連做完時會久一點。動物平常不動，換一種動作時才跳一下。游標停在圓圈上可以看到每個工作階段的專案和狀態，剛做完的也會列出來，升級時寫上新等級，點一下打開冒險。不需要的話，到 **設定 → 瀏海 → 左側圖示** 關掉「工作中的助理」。

冒險只靠 hook 事件更新，不會在背景讀取任何資料。重新打開 Boughmate 後，場上從空的開始，等你送出下一個提示才會出現。

動作只傳檔名、程式名稱與子指令、搜尋的文字、網站名稱、工具名稱、訊息的收件對象，以及子代理的類型或任務標題，不含檔案內容、完整路徑、指令參數或對話。這些內容經過只有你的帳號能存取的本機連線傳給 Boughmate，不寫入檔案，也不經過網路。

### 各事件的用途

| Hook 事件 | 用途 | 必要 |
| --- | --- | --- |
| `Stop` | 回覆完成時送出通知，並結束寵物的工作狀態。 | 是 |
| `PermissionRequest` | 等待批准時送出通知，並讓你[在瀏海批准或拒絕](#在瀏海批准或拒絕)。Boughmate 要等你回答，所以這個 hook 不在背景執行。 | 是 |
| `UserPromptSubmit` | 送出提示時讓寵物開始跳步。 | 選用 |
| `SessionEnd` | 工作階段結束時讓寵物回去休息。 | 選用 |
| `Interrupt` | 手動中斷時結束工作狀態。Claude Code 需要 2.1.335 以上，較舊的版本會略過它，並在啟動時顯示設定警告。 | 選用 |
| `StopFailure` | 僅 Claude Code。API 錯誤讓回合中止時結束工作狀態。 | 選用 |
| `PreToolUse` | 在[冒險](#冒險)顯示助理正在做什麼。在背景執行，不會拖慢助理。 | 選用 |
| `SubagentStart`、`SubagentStop` | 在冒險頁顯示子代理。在背景執行。 | 選用 |
| `PostToolBatch`（Claude Code）、`PostToolUse`（Codex） | 在助理自己的視窗批准後，收起舉手和提醒。在背景執行。 | 選用 |

不需要寵物和冒險頁跟著助理工作時，可以省略選用的事件。

### 手動設定 hook

把下列設定加進助理的設定檔，並把 `/absolute/path/to/Boughmate` 換成你的 Boughmate [執行檔路徑](#執行檔路徑)。設定檔已有其他 hook 時，把 Boughmate 的 handler 加進對應事件的陣列，不要覆蓋原有內容。

#### Codex

加進使用者層級的 `~/.codex/hooks.json`，加好後在 Codex 執行 `/hooks` 檢查並信任這些 hook。[Codex Hooks](https://learn.chatgpt.com/docs/hooks)

```json
{
  "hooks": {
    "Stop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --codex-notify",
            "async": true
          }
        ]
      }
    ],
    "PermissionRequest": [
      {
        "matcher": "*",
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --codex-notify",
            "timeout": 75
          }
        ]
      }
    ],
    "UserPromptSubmit": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --codex-notify",
            "async": true
          }
        ]
      }
    ],
    "SessionEnd": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --codex-notify",
            "timeout": 5
          }
        ]
      }
    ],
    "Interrupt": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --codex-notify",
            "async": true
          }
        ]
      }
    ],
    "PreToolUse": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --codex-notify",
            "async": true
          }
        ]
      }
    ],
    "SubagentStart": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --codex-notify",
            "async": true
          }
        ]
      }
    ],
    "SubagentStop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --codex-notify",
            "async": true
          }
        ]
      }
    ],
    "PostToolUse": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --codex-notify",
            "async": true
          }
        ]
      }
    ]
  }
}
```

#### Claude Code

加進 `~/.claude/settings.json`。Claude Code 的通知使用自己的圖示與顏色，不會顯示成 Codex。

```json
{
  "hooks": {
    "Stop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --claude-notify",
            "timeout": 5
          }
        ]
      }
    ],
    "PermissionRequest": [
      {
        "matcher": "*",
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --claude-notify",
            "timeout": 600
          }
        ]
      }
    ],
    "UserPromptSubmit": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --claude-notify",
            "timeout": 5
          }
        ]
      }
    ],
    "SessionEnd": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --claude-notify",
            "timeout": 5
          }
        ]
      }
    ],
    "PreToolUse": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --claude-notify",
            "async": true
          }
        ]
      }
    ],
    "SubagentStart": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --claude-notify",
            "async": true
          }
        ]
      }
    ],
    "SubagentStop": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --claude-notify",
            "async": true
          }
        ]
      }
    ],
    "PostToolBatch": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --claude-notify",
            "async": true
          }
        ]
      }
    ],
    "Interrupt": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --claude-notify",
            "timeout": 5
          }
        ]
      }
    ],
    "StopFailure": [
      {
        "hooks": [
          {
            "type": "command",
            "command": "'/absolute/path/to/Boughmate' --claude-notify",
            "timeout": 5
          }
        ]
      }
    ]
  }
}
```
