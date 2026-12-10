# Boughmate 發行打包

## 打包

在 macOS 14 或更新版本安裝 Xcode Command Line Tools，切到 Boughmate 的 repo 根目錄，再執行 [打包腳本](../package-release.sh)。

```bash
bash package-release.sh 0.1.0-preview.1 2
```

- `0.1.0-preview.1` 是發行版本，會用在 ZIP 檔名。建立 GitHub Release 時可使用對應的 `v0.1.0-preview.1` tag。App 內的版本會記為 `0.1.0`。
- `2` 是 App 內的建置編號，接受 `1` 到 `9999` 的整數。如果同一個發行版本要交付修正後的新打包檔，就把建置編號加一。

腳本會在 `.build/releases/` 下為每次打包建立獨立目錄，並印出 `Boughmate.app` 和 ZIP 的完整路徑。打包會採用目前終端機執行的架構，Apple Silicon 原生終端機產出的 ZIP 檔名會以 `-macOS-arm64.zip` 結尾。

## 確認打包結果

打包完成後，從 ZIP 解壓縮並在 Finder 開啟 `Boughmate.app`，確認圖示與啟動正常。打包會一併放入 `Resources/Pets/` 與 `Resources/Localization/`，可在 **設定 → 寵物** 看到內建雪雀，並在 **設定 → 一般** 切換各語言確認翻譯有載入。

App 的 **設定 → 一般 → 檢查更新**使用 GitHub 上的原始碼提交比對目前建置。若要更新已安裝的 App，請從 Releases 下載新版 ZIP。

## 在 GitHub Releases 免費發行測試版

1. 到 [Boughmate Releases](https://github.com/Chrouos/boughmate/releases)，選 **Draft a new release**。
2. 選擇或建立版本 tag，例如 `v0.1.0-preview.1`，並確認它指向打包使用的 commit。
3. 上傳打包腳本產生的 ZIP，在發行說明填上支援的系統與架構，例如 **macOS 14+、Apple Silicon**。
4. 勾選 **This is a pre-release**，確認附件後按 **Publish release**。

GitHub 允許上傳未經 Developer ID 簽署及 Apple 公證的 ZIP。發行說明應註明目前的簽署與公證狀態，讓測試者知道從網路下載後，macOS Gatekeeper 可能提示警告或阻擋。可在另一台 Mac 上從 Release 頁面下載測試，確認實際的安裝體驗。 [GitHub 發行說明](https://docs.github.com/en/repositories/releasing-projects-on-github/managing-releases-in-a-repository) · [Apple 的開啟 App 說明](https://support.apple.com/zh-hk/102445)
