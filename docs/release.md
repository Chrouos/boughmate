# Boughmate 發行打包

## 打包

在 macOS 14 或更新版本安裝 Xcode Command Line Tools，切到 Boughmate 的 repo 根目錄，再執行 [打包腳本](../package-release.sh)。

```bash
bash package-release.sh 0.1.0-preview.1 2
```

- `0.1.0-preview.1` 是發行版本，會用在 ZIP 檔名。建立 GitHub Release 時可使用對應的 `v0.1.0-preview.1` tag。App 內的版本會記為 `0.1.0`。
- `2` 是 App 內的建置編號，接受 `1` 到 `9999` 的整數。如果同一個發行版本要交付修正後的新打包檔，就把建置編號加一。

腳本會在 `.build/releases/` 下為每次打包建立獨立目錄，並印出 `Boughmate.app` 和 ZIP 的完整路徑。打包會採用目前終端機執行的架構，Apple Silicon 原生終端機產出的 ZIP 檔名會以 `-macOS-arm64.zip` 結尾。

腳本會以臨時（ad hoc）簽章簽署整個 App 並驗證，驗證失敗就中止打包。這不是 Developer ID 簽署，也沒有經過 Apple 公證。

## 確認打包結果

打包完成後，從 ZIP 解壓縮並在 Finder 開啟 `Boughmate.app`，確認圖示與啟動正常。打包會一併放入 `Resources/Pets/` 與 `Resources/Localization/`，可在 **設定 → 寵物** 看到內建雪雀，並在 **設定 → 一般** 切換各語言確認翻譯有載入。

打包的 App 在 **設定 → 一般 → 檢查更新** 會比對 GitHub 上最新的 Release（含 pre-release，略過草稿），有新版時附上這台 Mac 架構的 ZIP 下載按鈕。比對方式是拿建置時的 commit 和 Release 的 tag 比較，所以 tag 一定要指向打包用的 commit。從原始碼建置的版本仍比對 `main` 最新的提交。

## 在 GitHub Releases 免費發行測試版

1. 到 [Boughmate Releases](https://github.com/Chrouos/boughmate/releases)，選 **Draft a new release**。
2. 選擇或建立版本 tag，例如 `v0.1.0-preview.1`，並確認它指向打包使用的 commit。
3. 上傳打包腳本產生的 ZIP，在發行說明填上支援的系統與架構，例如 **macOS 14+、Apple Silicon**。
4. 勾選 **This is a pre-release**，確認附件後按 **Publish release**。
5. 提交並推送 [Homebrew 安裝檔](../Casks/boughmate.rb)。打包腳本已經填好版本和 ZIP 的 SHA-256。要等 Release 發布後再推送，而且上傳的必須是同一次打包的 ZIP，否則安裝會失敗。

Homebrew 安裝檔會移除下載標記，所以 macOS 不會擋下沒有公證的 App。安裝時會說明這件事。

發行說明也要寫上更新方式：

- 用 Homebrew 安裝的人執行 `brew update && brew upgrade --cask chrouos/boughmate/boughmate`，再結束並重新打開 App。
- 用 ZIP 安裝的人要改用 Homebrew 時，先結束 App 並把舊的 `Boughmate.app` 丟到垃圾桶，否則安裝會因為 App 已經存在而停下。設定會保留。

GitHub 允許上傳未經 Developer ID 簽署及 Apple 公證的 ZIP。發行說明應註明目前的簽署與公證狀態，讓測試者知道從網路下載後，macOS Gatekeeper 可能提示警告或阻擋。可在另一台 Mac 上從 Release 頁面下載測試，確認實際的安裝體驗。 [GitHub 發行說明](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository) · [Apple 的開啟 App 說明](https://support.apple.com/zh-hk/102445)
