<p align="center">
  <img src="Resources/AppIcon-transparent.png" width="144" alt="Boughmate icon, a small white bird on a pale blue tile">
</p>

<h1 align="center">Boughmate</h1>

<p align="center">A little companion for your MacBook notch.</p>

<p align="center">
  macOS 14+ · Early Preview<br>
  <a href="#get-started">Get started</a> ·
  <a href="#privacy-and-permissions">Privacy</a> ·
  <a href="README.zh-TW.md">繁體中文</a>
</p>

---

Boughmate puts music controls, Mac status, and Codex usage at the top of your screen. Open it to switch tracks, check system metrics, or see when your Codex limits reset. Collapse it to keep the current song or your chosen metrics in view.

<p align="center">
  <img src="docs/images/home.png" width="488" alt="Boughmate Home with playback controls and CPU, memory, and Codex widgets">
</p>

## What it does

- **Arrange your Home.** Click or drag widgets from the gallery onto the grid, then move and resize them. Give the music card enough room for track controls and a seekable timeline. Use App Manager to pin the tabs you open most.
- **Check your Mac.** Status shows CPU, memory, battery, thermal state, free disk space, and network download and upload rates. Green marks normal readings, with warning colors for low battery, low disk space, or heat.
- **Choose what stays visible.** Automatic mode shows music during playback and system metrics the rest of the time. You can also fix the preview category and choose individual metrics in Status settings. The preview adapts from icons to values, labels, and progress bars as space allows. With the record enabled, it spins to the left of the panel during playback, including alongside a fixed Status preview.
- **Follow the lyrics.** Enable synced lyrics in Music settings and choose whether they appear inside or below the notch. The same page controls the record, playback theme, and lyric transitions. The theme picker shows a swatch for the current theme.
- **Check AI usage.** AI Usage gives Codex and Claude Code one row each, with the share used, what remains, and when each limit resets. Rings turn yellow below 20% remaining and red below 10%. Add the AI Usage card to Home to see both services at a glance. [Claude Code setup](docs/module/ai.md#查看-claude-code-額度)
- **Keep a pixel pet.** A small pet sits beside the notch. It sleeps when idle, hops while Codex or Claude Code is working, flies briefly when your Mac is under strain, and carries new notifications in its beak. Click it to read a notice, or enable automatic banners. You can draw your own pet, too. [Poses and custom pets](docs/module/pet.md) (Traditional Chinese)
- **Set up your display.** Use the built-in notch or an external display. Choose click or hover to expand, or enable Auto-Hide to reveal the panel when the pointer moves to the top center of the screen. Select Classic Black, Frosted Glass, Transparent, or Light Snow in **Settings → Notch → Background Theme**.

<p align="center">
  <img src="docs/images/status.png" width="520" alt="Boughmate Status expanded into six system metric cards">
  <br>
  <img src="docs/images/compact.png" width="348" alt="Collapsed Status summary with a separate record on its left">
</p>

<p align="center">
  <img src="docs/images/ai-usage.png" width="488" alt="AI Usage showing example Codex limits with the Light Snow background">
  <br>
  <img src="docs/images/notification.png" width="348" alt="A Codex approval request beneath the collapsed notch">
</p>

Screenshots show the source build with sample Codex data.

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

The panel appears at the top of your selected display. In automatic mode, Boughmate keeps its current display when possible. Open **Settings → General** to see the active display or switch between English, Traditional Chinese, and Japanese. The choice applies to the panel, menu, and settings and is saved for the next launch.

Use **Settings → General → Check for Updates** to compare your build with the latest source commit on GitHub. Download packaged updates from Releases.

| To do this | Use this |
| --- | --- |
| Open the panel | Click it, or hover if you've enabled hover to open. |
| Collapse it | Click again, press Esc, or click outside the panel and settings window. |
| Open settings | Click the menu bar icon or right-click the panel, then choose **Settings…** (**設定⋯** in Traditional Chinese, **設定…** in Japanese). |
| Quit | Choose **Quit Boughmate** from either menu, or press Control-C in the terminal that launched it. |

### Customize the collapsed panel

1. In **Settings → Notch**, choose **Automatic**, **Music**, **Status**, or **None**. Automatic shows music during playback and the system summary otherwise.
2. In **Settings → Status**, turn metrics on or off and drag the sample preview to swap their positions. The list below the preview keeps a fixed order for easy selection.
3. Use **Adjust Summary Size** to open the width and height controls in **Notch**. Restore Automatic Size returns to the dimensions calculated for your selected metrics and display. On a MacBook with a physical notch, some metrics can appear on an additional row below the camera area when you hover.

4. In **Settings → Pet**, turn the pet on or off, choose a character, and preview each pose. The pet can grow up to the height of the collapsed bar, and its background follows the notch's background theme.

### Set up Codex usage and notifications

Open **AI Usage** from **App Manager**. Boughmate reads usage through the local Codex CLI with your existing ChatGPT sign-in, and Claude Code reports its limits through its status line. Hover over the Codex name to see the signed-in account. While the page or the Home card is visible, Codex usage refreshes every five minutes by default. In **Settings → AI Usage**, change the interval and choose which services the Home card shows.

In **Settings → Notifications → Banner**, choose an animation: Glass Reflection, Soft Fade, Quick Slide, Gentle Bounce, or Static. Changing the animation plays a preview, and **Test Notification** plays it again. Day to day, the pet carries notifications; click it to open the banner, or turn on **Expand Automatically**. Enable each source you want to use and configure its completion and approval hooks. [Hook setup guide](docs/module/ai.md)

## Privacy and permissions

Preferences stay on your Mac. Boughmate reads local playback information through macOS Now Playing. Synced lyrics are off by default. If you enable them, Boughmate sends the track title and artist to LRCLIB to look up lyrics.

AI Usage queries the local Codex app server for account information and rate limits. Notification hooks pass the event type and identifiers to Boughmate through macOS distributed notifications.

macOS requires Accessibility permission for Esc to collapse the panel while you use another app. Clicking the panel or clicking outside it works as usual. Your player needs to report track and position information to macOS. The media bridge uses the private MediaRemote interface, which can change with macOS updates.

## Development

```bash
bash run.sh --build-only
bash Tests/run.sh --headless
```

Build output lives in `.build/`. Run `./.build/Boughmate` to launch the last build. From a logged-in macOS desktop, run `bash Tests/run.sh` to include window interaction and animation checks.

[Roadmap](docs/handoff.md) · [Architecture](docs/architecture.md) · [Licensing and third-party sources](docs/open-source.md) (Traditional Chinese) · [Commit conventions](docs/commit-conventions.md)

Thanks to [Dynamic Ledge](https://github.com/shandilyaswagat/dynamic_ledge) for inspiring the notch interactions and README layout.

## License

Boughmate's original core is licensed under the [MIT License](LICENSE). The lyrics implementation is excluded from this grant while its provenance and licensing are under review. See the [licensing scope](docs/open-source.md) for details.
