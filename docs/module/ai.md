# AI 額度與瀏海通知

[English](en/ai.md)

Boughmate 可以顯示 Codex 與 Claude Code 的剩餘額度，也能在 Agent 回覆完成或等待批准時通知你。Agent 指 Codex 和 Claude Code。

| 想做什麼 | 需要準備 | 說明 |
| --- | --- | --- |
| 查看 Codex 額度 | 安裝 Codex CLI，並以 ChatGPT 帳號登入 | [查看 Codex 額度](#查看-codex-額度) |
| 查看 Claude Code 額度 | 讓 Claude Code 的 `statusLine` 回報給 Boughmate | [查看 Claude Code 額度](#查看-claude-code-額度) |
| 收到回覆與批准通知 | 在 Agent 的設定檔加入 Boughmate 的 hook | [開啟 Codex 或 Claude Code 通知](#開啟-codex-或-claude-code-通知) |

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
- 數字和進度條都是**剩餘**額度。只有一個額度時畫成圓環；兩個以上時一行一個，依序是剩餘比例、重設時間，以及這段期間的平均速度（每小時或每天用掉幾 %）。
- 照目前速度會在重設前用完時，重設時間下方多一行黃字，例如「照目前速度約 1 小時 10 分後用完」。速度是這段期間到目前為止的平均，只用最新一筆讀值計算，不會另外讀取資料。期間剛開始（不到 15%）時不估算，避免一開始用得多就誤報。用量忽快忽慢時，平均會低估衝刺中的速度。
- 剩餘 20% 以下時轉黃，10% 以下轉紅，與系統狀態的電量警示一致。
- 實際顯示哪些額度由服務回報決定。例如部分方案只有每週額度，頁面就只顯示每週額度。

### 用量紀錄

額度下方的方格是最近 17 週每天的 token 用量，顏色越亮用得越多。滑鼠停在方格上，右上角會顯示當天的數字。旁邊列出總量、連續使用天數、最忙的一天，以及 Claude Code 和 Codex 的占比。

- 數字來自兩個工具存在這台 Mac 的對話紀錄，只在打開 AI 額度頁時讀取。第一次要讀完全部紀錄，可能需要幾秒，之後只讀新增的部分。
- 計入輸入、寫入快取和輸出的 token。重複讀取的快取不算，否則會蓋過其他數字，因此會比有些工具顯示的總量少很多。
- Boughmate 只保存每日總數、讀取進度和用來避免重複計算的編號，不保存對話內容。
- Claude Code 預設約 30 天後刪除舊紀錄。已經加總的日子會留下；超過 30 天沒打開這一頁，中間可能會缺幾天。
- 不想顯示時，到 **設定 → AI 額度 → 用量紀錄** 關閉「顯示每日用量」。

### 首頁卡片與收合顯示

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

1. 開啟 Boughmate，到 **設定 → AI 額度**，在 **連線與通知** 打開想用的 Agent。
2. Boughmate 會把 hook 加進對應的設定檔，保留檔案裡的其他設定與 hook，原檔另存為 `.boughmate-backup`。

   | Agent | 設定檔 |
   | --- | --- |
   | Codex | `~/.codex/hooks.json` |
   | Claude Code | `~/.claude/settings.json` |

3. 使用 Codex 時，回到 Codex 執行 `/hooks`，檢查並信任這些 hook。

尚未設定，或 hook 指向其他位置的 Boughmate、由舊版寫入、重複出現時，來源旁會出現「設定 hook」或「更新 hook」。Boughmate 啟動時也會自動更新自己的 hook。Codex 會略過內容變過的 hook，所以每次更新後都要回到 Codex 執行 `/hooks` 重新信任，信任前來源下方會一直顯示提醒。設定檔不是有效的 JSON 時，Boughmate 不會修改它，請從按鈕選單複製設定，依[手動設定](#手動設定-hook)自行加入。

### 確認 hook 有接通

1. 在 **設定 → 通知** 按 **測試通知**，預覽批准或回覆橫幅的樣子。
2. 在 Agent 中完成一輪對話，再到 **設定 → AI 額度**，看每個 Agent 下方的狀態：

   | 狀態 | 意思 |
   | --- | --- |
   | 上次收到事件（例如「2 分鐘前」） | hook 已接通。 |
   | 已設定，請在 Codex 執行 /hooks 信任它們 | Codex 還沒信任這些 hook，或還沒有事件送來。 |
   | 已設定，等待第一個事件 | Claude Code 的 hook 已寫入，還沒收到事件。 |
   | 尚未設定 hook | 這個來源沒有 Boughmate 的 hook，不會收到通知。 |
   | hook 需要更新 | hook 指向另一份 Boughmate、由舊版寫入或重複出現，按「更新 hook」改成目前這份。 |

### 收到通知時

瀏海右側的[像素寵物](pet.md)會叼著信。點寵物可以查看來源、專案資料夾與內容。工作資料夾是家目錄或磁碟根目錄時，不顯示專案。

| 想做什麼 | 怎麼做 |
| --- | --- |
| 讓橫幅自動出現 | 到 **設定 → 通知 → 橫幅** 開啟「收到時自動展開」，並選擇動畫 |
| 切到 Agent 所在的 App | 按橫幅右側的 App 圖示。允許控制終端機後，會直接跳到 Agent 的[分頁](#認得終端機分頁)。 |
| 更換提示音 | 見[計時器與提示音](timer.md#提示音) |

hook 判斷不出 App，或那個 App 已經關掉時，橫幅不顯示圖示。

#### hook 會讀取什麼

| 內容 | 用途 |
| --- | --- |
| 事件類型，工作階段、回合和子代理的識別碼，工作資料夾的名稱 | 顯示通知和追蹤進度 |
| App 的識別碼和終端機的裝置名稱，例如 `/dev/ttys002` | 切到 Agent 所在的 App 和[分頁](#認得終端機分頁) |
| 工具名稱與輸入，例如要執行的指令 | 在[批准卡片](#在瀏海批准或拒絕)列出請求，在[冒險](quest.md)顯示簡短的動作 |
| 提示的開頭（Claude Code） | 分辨是不是 Claude Code 在背景子代理結束時自己送出的提示。是的話只取出哪個子代理，你輸入的內容不會傳給 Boughmate。 |
| 對話紀錄檔（Claude Code），只在等待批准時 | 知道你是否已經在終端機回答 |
| 計畫檔（Claude Code），只在等你接受計畫時 | 確認計畫和卡片顯示的一樣 |

Claude Code 不會通知 hook 你在終端機回答了，所以 hook 會讀對話紀錄檔的最後 1 MB 和等待期間新增的內容，只比對工具呼叫和結果。對話只留在 hook 的記憶體裡，Boughmate 只會收到「已回答」。Codex 的對話紀錄不會讀取。

工具的內容經過本機連線傳給 Boughmate 顯示。以上內容都不會寫入檔案，也不會送到網路。

### 在瀏海批准或拒絕

Agent 等待批准時，瀏海下方會出現一張卡片。不論「收到時自動展開」有沒有開，卡片都會出現。

<img src="../images/approval-card.png" width="380" alt="批准卡片，由上往下是執行指令、Agent 的說明、黃字提醒和完整指令">

| 卡片上的內容 | 說明 |
| --- | --- |
| 要做的事 | 例如「執行指令」「修改檔案」 |
| 粗體說明 | Agent 自己寫的原因，語言由 Agent 決定 |
| 黃字提醒 | Boughmate 從指令文字判斷的動作，例如刪除檔案、連線到網路 |
| 完整指令 | Agent 要執行的全部內容 |
| 修改的差異 | 紅底「-」是刪掉的，綠底「+」是新增的，離修改處遠的內容用「…」略過 |

黃字提醒只看指令本身。指令去執行另一個腳本時，看不到腳本裡做什麼，所以**沒有黃字不代表安全**。

覆寫整個檔案時，差異會和磁碟上目前的內容比較。讀不到原檔時標出 `overwrite: true`。

兩種 Agent 等待的方式不同：

| | Claude Code | Codex |
| --- | --- | --- |
| 終端機 | 同時詢問，兩邊都能回答 | 等 Boughmate 交回才詢問 |
| 期限 | 在終端機回答後，卡片自己收起 | 右上角倒數 60 秒，時間到就交回終端機 |
| [提問](#回答提問)和[計畫](#接受或退回計畫) | 可以在卡片回答 | 沒有這兩種請求 |

#### 避免誤按的設計

- **看完才能允許。** 內容放不下時要捲到底，「允許」才會亮起。
- **剛出現的卡片不接受點按。** 卡片落下，或被其他項目推動後，約半秒內的點按不算數。
- **不會自動允許。** 拒絕時，Agent 會知道是你在 Boughmate 拒絕的。
- **作答中的卡片不會被換掉。** 一次顯示一張，右上角標出還有幾則在等。你打開的，或已經開始作答的卡片，會留到答完。同一個工作階段的子代理這時提出的請求，留在終端機詢問。

#### 什麼時候交回終端機

| 狀況 | 結果 |
| --- | --- |
| 關掉或略過卡片，或按 Agent 的 App 圖示 | 立刻在終端機詢問 |
| Boughmate 沒有開啟，或會議進行中 | 照原本的方式在終端機詢問 |
| 請求超過 12,000 位元組或 600 行 | 只在終端機詢問 |
| 批准 hook 是舊版或手動寫的 | 可能只顯示通知，沒有按鈕。在設定裡重新設定 hook 即可。 |

不想用的話，到 **設定 → AI 額度 → 連線與通知** 關掉「在瀏海批准或拒絕」，不需要改 hook。提問和計畫也會一起關掉。

Boughmate 和 hook 之間透過只有你的帳號能存取的本機連線溝通，不經過網路，也不會寫入任何檔案。

#### 回答提問

Claude Code 提問時（`AskUserQuestion`），卡片列出題目，以及每個選項的名稱和說明。

| 題目 | 怎麼送出 |
| --- | --- |
| 一題單選 | 點選項就送出 |
| 可複選，或有好幾題 | 每一題都選好後，按「送出」 |
| 想自己輸入 | 按「到終端機輸入」。瀏海不會搶走目前 App 的鍵盤，所以沒有輸入框。 |

有好幾題時，單選題選完會跳到下一題，按「上一題」可以回去改。換題後約半秒內的點按不算數，連點兩下不會誤答下一題。

#### 接受或退回計畫

Claude Code 提出計畫時（`ExitPlanMode`），卡片顯示計畫全文，要捲到底才能接受。

| 按鈕 | 結果 |
| --- | --- |
| 接受計畫 | 等於終端機的「Yes, manually approve edits」。Claude 開始動手，修改檔案前仍會問你。 |
| 退回計畫 | Claude 留在計畫模式，並問你要改什麼 |

- 進入計畫模式前開著自動接受修改或略過權限時，接受後也會改成逐次詢問。想讓 Claude 自動修改，請在終端機接受。
- 少數用 Claude Agent SDK 做的 App 不會逐次詢問。在那些 App 裡，請直接在原本的視窗接受。
- 想直接寫下意見，請在終端機回答。
- 卡片出現後，如果有人在終端機修改了計畫，卡片會收起，改在終端機確認。

下列提問和計畫只顯示通知，要在 Agent 的視窗回答：

- 超過 12,000 位元組。
- 選項附有預覽畫面。
- 計畫附帶權限要求。
- 計畫來自 Claude 桌面版，因為它不會照卡片上說的逐次詢問。
- 出現 Boughmate 不認識的欄位。

### 認得終端機分頁

終端機開了很多分頁時，Boughmate 可以直接跳到 Agent 所在的那一個。

| 終端機 | 跳到分頁 | 用分頁標題稱呼動物 |
| --- | :---: | :---: |
| Ghostty（在 1.4 確認過） | 可以 | 可以 |
| iTerm2 | 可以 | 可以 |
| macOS 的「終端機」 | 可以 | 不行 |

- **跳到分頁。** 按通知或批准卡片上的 App 圖示，或點[冒險](quest.md)裡的動物。
- **分頁標題。** 冒險裡的動物改寫分頁標題，例如「修正登入」，同一個資料夾開好幾個 Agent 也分得出來。標題只在一輪開始和做完時讀一次，不會保存。標題只有資料夾或程式名稱時，照舊寫資料夾名稱。
- **正在看就不打擾。** Agent 的分頁在最前面的視窗時，不播提示音，也不自動展開橫幅，信封照樣留著。同一個分頁裡的分割窗格都算正在看。批准卡片仍會出現，只是沒有聲音。超過 2 分鐘沒動鍵盤或滑鼠時，照常通知。
- **判斷不出分頁時。** 通知照常出聲，點按只切到 App。終端機沒在 0.5 秒內回答、Agent 在 tmux 裡，或在 Warp、VS Code 等其他 App 裡執行時，都屬於這種情況。

#### 允許控制終端機

第一次點 App 圖示或動物時，macOS 會詢問是否允許 Boughmate 控制終端機。也可以到 **設定 → AI 額度 → 連線與通知** 打開「認得終端機分頁」，macOS 會逐一詢問目前開著的終端機。

這個權限的範圍很廣。Boughmate 只用它找出分頁在哪個終端機裝置上、讀分頁標題，以及選取分頁。它不會輸入文字，也不會讀取畫面內容。

| 設定裡出現 | 原因 | 處理方式 |
| --- | --- | --- |
| 打開系統設定 | 之前拒絕過 | 到「隱私權與安全性 → 自動化」允許 |
| 詢問權限 | 之後才第一次打開的終端機，或更新後 macOS 不再認得原本的允許 | 按下後重新允許 |

關掉「認得終端機分頁」後，Boughmate 完全不和終端機溝通，也不會再自動打開這項設定。

### 多則通知的順序

一次只顯示一則通知，其餘排在後面，最多 8 則。橫幅會顯示「+數量」，信封右上角也會出現小圓點。看完或收回目前這則後，下一則接著出現。

| 通知 | 什麼時候收起 |
| --- | --- |
| 回覆 | 收到 60 秒後 |
| 批准提醒 | 你在瀏海回答後，或同一個工作階段有新的提示、回覆、中斷或結束。3 小時都沒有新事件時也會收起。 |

- **批准提醒優先。** 其他工作階段的回覆排在它後面。
- **同一工作階段只留最新的。** 例如批准後的回覆會收掉原本的批准提醒。
- **在 Agent 自己的視窗回答時，** 提醒等那個工具有了結果才收起。Codex 的請求被拒絕時沒有結果，提醒會留到這一輪結束。
- **會議中保持安靜。** 行事曆上有附會議連結的活動正在進行時，通知不播提示音，也不自動展開橫幅，避免分享螢幕時被看到。這項功能需要開啟會議提醒，可在 **設定 → 通知 → 橫幅** 關掉。沒有排進行事曆的會議不算。
- **額度重設。** 額度用到 90% 以上時，到了重設時間會收到「Claude 額度已重設 · 5 小時」這類通知。平常的重設不通知。Boughmate 只在那個時間醒一次，不會另外讀取額度。

背景子代理的請求還在等你時，不會因為新的提示或回覆收起，Agent 這一輪的回覆也不另外通知。Claude Code 會等子代理都回來後，再通知最後的回覆。Codex 不會說還有哪些子代理在工作，所以只有還在瀏海等你回答的請求會留著。

### 冒險

冒險頁把每個 Agent 畫成一隻動物。自己工作的在打怪，帶著子代理的組隊打龍，等你批准的會變黃。

[![冒險頁的四隻動物、怪物和營地](../images/quest.png)](quest.md)

各種畫面的意思、等級、日誌和時間的算法，見[冒險](quest.md)。

### 各事件的用途

| Hook 事件 | 用途 | 必要 |
| --- | --- | --- |
| `Stop` | 回覆完成時送出通知，並結束寵物的工作狀態。 | 是 |
| `PermissionRequest` | 等待批准時送出通知，並讓你[在瀏海批准或拒絕](#在瀏海批准或拒絕)。Boughmate 要等你回答，所以這個 hook 不在背景執行。 | 是 |
| `UserPromptSubmit` | 送出提示時讓寵物開始跳步。 | 選用 |
| `SessionEnd` | 工作階段結束時讓寵物回去休息。 | 選用 |
| `Interrupt` | 手動中斷時結束工作狀態。Claude Code 需要 2.1.335 以上，較舊的版本會略過它，並在啟動時顯示設定警告。 | 選用 |
| `StopFailure` | 僅 Claude Code。API 錯誤讓回合中止時結束工作狀態。 | 選用 |
| `PreToolUse` | 在[冒險](quest.md)顯示 Agent 正在做什麼。在背景執行，不會拖慢 Agent。 | 選用 |
| `SubagentStart`、`SubagentStop` | 在冒險頁顯示子代理。在背景執行。 | 選用 |
| `PostToolBatch`（Claude Code）、`PostToolUse`（Codex） | 在 Agent 自己的視窗批准後，收起舉手和提醒。在背景執行。 | 選用 |

不需要寵物和冒險頁跟著 Agent 工作時，可以省略選用的事件。[開發伺服器](dev-servers.md)靠 Claude Code 的 `UserPromptSubmit`、`SessionEnd`、`Interrupt` 和 `StopFailure` 分辨 Agent 在工作還是閒置，用得到時請保留它們。

### 手動設定 hook

把下列設定加進 Agent 的設定檔，並把 `/absolute/path/to/Boughmate` 換成你的 Boughmate [執行檔路徑](#執行檔路徑)。設定檔已有其他 hook 時，把 Boughmate 的 handler 加進對應事件的陣列，不要覆蓋原有內容。

#### Codex

加進使用者層級的 `~/.codex/hooks.json`，加好後在 Codex 執行 `/hooks` 檢查並信任這些 hook。[Codex Hooks](https://learn.chatgpt.com/docs/hooks)

<details>
<summary>展開 Codex 的完整設定</summary>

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

</details>

#### Claude Code

加進 `~/.claude/settings.json`。Claude Code 的通知使用自己的圖示與顏色，不會顯示成 Codex。

<details>
<summary>展開 Claude Code 的完整設定</summary>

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

</details>
