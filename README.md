# Boughmate

MacBook 瀏海旁的工作夥伴。平常收在上緣，需要時打開，就能繼續手上的工作。

**Boughmate** 是暫定英文名。*Bough*（讀音像 *bow*，與 *cow* 押韻）是樹枝，*mate* 是夥伴。「枝伴」是中文暫稱，取的是自然、陪在身邊的感覺。最初考慮的 Twigmate 已被同名的員工入職聊天工具使用。[同名案例](https://labs.letr.ai/blogs/llm-rag-onboarding-chatbot-twigmate-case-study)

Boughmate 是獨立開發的 macOS 瀏海工具，首版以即時歌詞、電腦狀態、下一場行事曆活動為核心。工作中瞄一眼就知道現在播到哪句、Mac 是否忙碌、離下一場會議還有多久。建議採用 SwiftUI、AppKit 與 Swift Package Manager，先以 macOS 14 作為暫定部署目標，待媒體相容性驗證後確認。

## 本地編譯與執行

需要 macOS 14 或更新版本，以及提供 `swiftc` 的 Xcode Command Line Tools。在專案根目錄執行以下指令，只編譯，不啟動程式。

```bash
mkdir -p .build
swiftc -target "$(uname -m)-apple-macosx14.0" \
    -module-cache-path .build/module-cache \
    -parse-as-library Sources/Boughmate/Boughmate.swift \
    -o .build/Boughmate
```

產物固定是 `.build/Boughmate`，目前是可執行檔。每次成功編譯都會覆寫同一路徑。Swift 模組快取放在 `.build/module-cache/`，會在後續編譯時重複使用。整個 `.build/` 已列入 `.gitignore`，清除這個目錄即可移除本地產物與快取。

執行現有產物用 `./.build/Boughmate`。要重新編譯並立即啟動，用 `bash run.sh`。啟動時游標所在的螢幕上方會出現黑色瀏海面板，點一下展開，再點一下收合。也可以按 Esc，或點面板與設定視窗以外的地方收合。其他 App 在前景時，Esc 收合需要 macOS 輔助使用權限。

從 Boughmate 選單列圖示或面板右鍵選單選「設定⋯」，即可開啟設定視窗。寬度和厚度滑桿會更新尺寸並保留目前的展收狀態，底部按鈕可試播展開和收合。也能切換展開方式、調整停留延遲及選擇動畫風格。選項會保留到下次啟動。可從兩個選單結束程式，也可以在終端機按 `Control-C`。

## 規劃文件

- [Dynamic Ledge 架構導讀與優化方向](docs/architecture.md)
- [第一版範圍、實作順序與驗收](docs/handoff.md)
- [開源授權與第三方來源](docs/open-source.md)
