# 介紹影片與 Promo

影片裡的介面都是 Boughmate 自己的 SwiftUI 畫面，用範例資料在背景繪製，不會出現在桌面上，也不會讀到真實的帳號、專案或音樂。游標、背景和面板之間的過場是後製。配樂和音效由 `video/music.py` 合成。

| 檔案（`out/`） | 長度 | 用途 |
| --- | --- | --- |
| `boughmate-intro-{zh,en}-wide.mp4` | 66 秒，1920×1080 | README、Release、YouTube |
| `boughmate-promo-{zh,en}-wide.mp4` | 25 秒，1920×1080 | X、Threads 貼文 |
| `boughmate-promo-{zh,en}-tall.mp4` | 25 秒，1080×1920 | Shorts、Reels、限時動態 |

已上傳：[英文介紹影片（v0.5.0）](https://www.youtube.com/watch?v=9FHaqAD2fxQ)

## 重新產生

需要 ffmpeg、Node、Python（numpy）、`puppeteer-core` 和一份 Chrome。

```bash
clips=$(mktemp -d)
promo/capture/capture.sh zh "$clips/png/zh"
promo/capture/capture.sh en "$clips/png/en"
promo/capture/to-jpeg.sh "$clips/png" "$clips/jpg"
cp promo/video/icon.png "$clips/jpg/icon.png"

export CHROME="/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
export NODE_MODULES_ROOT=<裝有 puppeteer-core 的資料夾>/package.json
promo/video/make.sh "$clips/jpg" intro zh wide promo/out
```

文案、分鏡和時間都在 `video/player.html` 開頭的 `CUT` 區塊；一拍 0.6 秒。改了時間，音效會跟著移動。

## 貼文文案

**中文**

> Claude Code 又在等你按允許？
> Boughmate 把批准、提問和額度都放到 MacBook 瀏海，按一下就好。
> 工作中的 Agent 還會變成像素動物，出門打怪升級。
> 免費開源，macOS 14+（Apple Silicon），目前是早期測試版。
> https://github.com/Chrouos/boughmate

**English**

> Claude Code waiting on you again?
> Boughmate puts approvals, questions and usage limits in your MacBook notch. One click and it carries on.
> Meanwhile, your working agents fight monsters as pixel animals.
> Free and open source, macOS 14+ on Apple Silicon, early preview.
> https://github.com/Chrouos/boughmate
