<p align="center">
  <img src="Resources/AppIcon-transparent.png" width="144" alt="Boughmate icon, a small white bird on a pale blue tile">
</p>

<h1 align="center">Boughmate</h1>

<p align="center">A little companion for your MacBook notch.</p>

<p align="center">
  macOS 14+ · Run from source<br>
  <a href="#get-started">Get started</a> ·
  <a href="#privacy-and-permissions">Privacy</a> ·
  <a href="README.md">繁體中文</a>
</p>

---

Wondering what's playing? Click the top edge of your screen to see the track, skip ahead, or jump to a different part of the song. With synced lyrics enabled, you can read the current line beside the notch even when the panel is collapsed.

## What it does

- **Control your music.** Open the panel to see the track, artist, and artwork. Play, pause, switch tracks, or seek to a specific point.
- **Follow the lyrics.** Turn on synced lyrics in the Music settings. When lyrics are available, they appear in both panel sizes. Lines can slide up, crossfade, or change without a transition.
- **Put the panel where you want it.** Adjust the collapsed size, change the playback theme, or open the panel by hovering. External displays work too. If your chosen display disconnects, the panel moves to an available screen and returns when that display reconnects.

## Get started

You'll need macOS 14 or later and the Xcode Command Line Tools. This early version runs from source.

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
