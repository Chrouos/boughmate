<p align="center">
  <img src="Resources/AppIcon-transparent.png" width="144" alt="Boughmate icon, a small white bird on a pale blue tile">
</p>

<h1 align="center">Boughmate</h1>

<p align="center">A little companion for your MacBook notch.</p>

<p align="center">
  macOS 14+ · Early Preview<br>
  <a href="#get-started">Get started</a> ·
  <a href="#privacy-and-permissions">Privacy</a> ·
  <a href="README.md">繁體中文</a>
</p>

---

Boughmate puts music controls and Mac status at the top of your screen. Open it to switch tracks, seek, or see the full system overview. Collapse it to keep the current song or your chosen metrics in view.

<p align="center">
  <img src="docs/images/home.png" width="488" alt="Boughmate Home with a music widget, playback controls, and memory, CPU, and thermal cards">
</p>

## What it does

- **Arrange your Home.** Add, move, and resize cards. Give the music card enough room for track controls and a seekable timeline. Use App Manager to pin the tabs you open most.
- **Check your Mac.** Status shows CPU, memory, battery, thermal state, free disk space, and network download and upload rates. Green marks normal readings, with warning colors for low battery, low disk space, or heat.
- **Choose what stays visible.** Automatic mode shows music during playback and system metrics the rest of the time. You can also fix the preview category and choose individual metrics in Status settings. The preview adapts from icons to values, labels, and progress bars as space allows. With the record enabled, it spins to the left of the panel during playback, including alongside a fixed Status preview.
- **Follow the lyrics.** Enable synced lyrics in Music settings to show available lyrics in either panel size. The same settings page controls the record, playback theme, and lyric transitions.
- **Set up your display.** Use the built-in notch or an external display. Choose click or hover to open and adjust the collapsed width and thickness in Notch settings.

<p align="center">
  <img src="docs/images/status.png" width="520" alt="Boughmate Status expanded into six system metric cards">
  <br>
  <img src="docs/images/compact.png" width="515" alt="Collapsed Status summary with a separate record on its left">
</p>

## Get started

### Download the preview

The current preview supports Apple Silicon Macs running macOS 14 or later.

1. Open [GitHub Releases](https://github.com/Chrouos/boughmate/releases) and download `Boughmate-…-macOS-arm64.zip` under **Assets**.
2. Unzip the download, drag `Boughmate.app` into Applications, and open it in Finder.

Apple has not notarized the preview. macOS may display a warning or block it the first time you open it. [Apple Support](https://support.apple.com/en-us/102445)

### Run from source

You'll need macOS 14 or later and the Xcode Command Line Tools.

```bash
git clone https://github.com/Chrouos/boughmate.git
cd boughmate
bash run.sh
```

The panel appears at the top of the screen your pointer is on, or on the display you previously selected. The in-app settings are currently labeled in Traditional Chinese.

| To do this | Use this |
| --- | --- |
| Open the panel | Click it, or hover if you've enabled hover to open. |
| Collapse it | Click again, press Esc, or click outside the panel and settings window. |
| Open settings | Click the menu bar icon or right-click the panel, then choose **設定⋯**. |
| Quit | Choose **結束 Boughmate** from either menu, or press Control-C in the terminal that launched it. |

## Privacy and permissions

Preferences stay on your Mac. Boughmate reads local playback information through macOS Now Playing. Synced lyrics are off by default. If you enable them, Boughmate sends the track title and artist to LRCLIB to look up lyrics.

macOS requires Accessibility permission for Esc to collapse the panel while you use another app. Clicking the panel or clicking outside it works as usual. Your player needs to report track and position information to macOS. The media bridge uses the private MediaRemote interface, which can change with macOS updates.

## Development

```bash
bash run.sh --build-only
bash Tests/run.sh --headless
```

Build output lives in `.build/`. Run `./.build/Boughmate` to launch the last build. From a logged-in macOS desktop, run `bash Tests/run.sh` to include window interaction and animation checks.

[Roadmap](docs/handoff.md) · [Architecture](docs/architecture.md) · [Licensing and third-party sources](docs/open-source.md) (Traditional Chinese) · [Commit conventions](docs/commit-conventions.md)

Thanks to [Dynamic Ledge](https://github.com/shandilyaswagat/dynamic_ledge) for inspiring the notch interactions and README layout.
