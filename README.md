<p align="center">
  <img src="Resources/AppIcon-transparent.png" width="144" alt="Boughmate icon, a small white bird on a pale blue tile">
</p>

<h1 align="center">Boughmate</h1>

<p align="center">A little companion for your MacBook notch.</p>

<p align="center">
  macOS 14+ · Early Preview<br>
  <a href="#get-started">Get started</a> ·
  <a href="#privacy">Privacy</a> ·
  <a href="README.zh-TW.md">繁體中文</a>
</p>

---

Boughmate puts music, Mac status, and AI usage at the top of your screen. Open it to work with them; collapse it to keep the current song or your chosen metrics in view.

<p align="center">
  <img src="docs/images/approval-demo.gif" width="720" alt="Codex asks to run a command, Allow is clicked beneath the notch, and Codex replies">
  <br>
  <a href="https://www.youtube.com/watch?v=9FHaqAD2fxQ">▶ Watch the 1-minute intro</a>
</p>

## What it does

- **Home** — drag widgets onto a grid, then move and resize them.
- **Music** — playback controls, a spinning record, and synced lyrics. [Lyrics](docs/module/lyrics.md)
- **Status** — CPU, memory, battery, heat, disk, and network, in full or as a collapsed summary, plus fan speed on Macs with fans. [Status](docs/module/status.md)
- **AI Usage** — Codex and Claude Code limits as rings, plus notifications when an agent finishes, and Allow or Deny right from the notch when it needs approval. Claude Code's questions and plans are answered there too. [Setup](docs/module/ai.md)
- **Quest** — your agents as animals on an adventure: fighting a monster when they work alone, a dragon with their subagents, yellow when they need approval, and recovering at the tent when they finish. Finished turns level a project up and fill a bestiary. Answer a request there, or click to jump to its app. [Quest](docs/module/ai.md#冒險)
- **Timer and Keep Awake** — countdowns and focus sessions with a banner when time is up, and keeping the Mac awake for a set time. [Timer](docs/module/timer.md)
- **Shelf** — drop files on the notch, then drag them to another folder or app. [Shelf](docs/module/shelf.md)
- **Mirror** — check how you look before a call. The camera runs only while the page is open. [Mirror](docs/module/mirror.md)
- **Calendar** — the next event with a Join button, and a heads-up before it starts. Choose which calendars to show.
- **Pixel pet** — sleeps, hops while agents work, and carries your notifications. [Pet](docs/module/pet.md)
- **Your way** — built-in or external display, click or hover, keyboard shortcut, four background themes, and hiding over full-screen apps.

The feature guides are in Traditional Chinese.

<p align="center">
  <img src="docs/images/home.png" width="488" alt="Boughmate Home with playback controls and CPU, memory, and AI usage widgets">
</p>

<p align="center">
  <img src="docs/images/status.png" width="520" alt="Boughmate Status expanded into six system metric cards above a fan speed control">
  <br>
  <img src="docs/images/compact.png" width="352" alt="Collapsed Status summary with a separate record on its left">
</p>

<p align="center">
  <img src="docs/images/ai-usage.png" width="488" alt="AI Usage showing example Codex and Claude Code limits with the Light Snow background">
  <br>
  <img src="docs/images/notification.png" width="419" alt="A Codex approval request beneath the collapsed notch, with the command and Allow and Deny buttons">
</p>

## Get started

**Homebrew** (Apple Silicon):

```bash
brew tap chrouos/boughmate https://github.com/Chrouos/boughmate
brew install --cask chrouos/boughmate/boughmate
```

The preview isn't notarized by Apple. The cask removes the quarantine mark macOS puts on downloads, so the app opens without a warning, after updates too.

Already using the ZIP? Quit Boughmate and move the old `Boughmate.app` to the Trash first, or Homebrew stops because the app is already there. Your settings are kept.

To update, run this, then quit and reopen Boughmate:

```bash
brew update && brew upgrade --cask chrouos/boughmate/boughmate
```

**Download:** get `Boughmate-…-macOS-arm64.zip` from [Releases](https://github.com/Chrouos/boughmate/releases) (Apple Silicon), unzip, and move `Boughmate.app` to Applications. The preview isn't notarized, so macOS blocks it the first time: try to open it once, then go to System Settings → Privacy & Security and click **Open Anyway**. You may need to do this again after an update. [Apple Support](https://support.apple.com/en-us/102445)

**From source** (needs the Xcode Command Line Tools):

```bash
git clone https://github.com/Chrouos/boughmate.git
cd boughmate
bash run.sh
```

Click the panel to open it; click again or press Esc to collapse it. Open **Settings…** from the menu bar icon or by right-clicking the panel.

## Privacy

Everything stays on your Mac, with these exceptions and permissions:

- Synced lyrics (off by default) send the track title and artist to LRCLIB.
- Opening Settings → General asks GitHub for the latest version.
- Codex limits are read through the Codex CLI on your Mac, which contacts OpenAI.
- Calendar and Mirror ask for Calendar and Camera access when you first use them. Events are never uploaded, and video is never recorded.
- Setting the fan speed asks for an administrator password.
- Recognize Terminal Tabs (off by default) needs Automation permission for your terminal. It only asks which tab is in front and switches to an agent's tab.
- Esc from another app needs Accessibility permission, unless you opened the panel with the keyboard shortcut.
- Music info comes from the private MediaRemote interface, which can change with macOS updates.

## Development

```bash
bash run.sh --build-only
bash Tests/run.sh --headless
```

See [Architecture](docs/architecture.md), [Roadmap](docs/handoff.md), [Releasing](docs/release.md), and [Commit conventions](docs/commit-conventions.md).

Thanks to [Dynamic Ledge](https://github.com/shandilyaswagat/dynamic_ledge) for inspiring the notch interactions.

## License

[MIT](LICENSE). See [licensing scope](docs/open-source.md) for third-party material and earlier versions.

## Support

If Boughmate is good company, you can buy me a boba.

<p align="center">
  <a href="https://chrouos.bobaboba.me"><img src="docs/images/boba.png" width="164" alt="Give me a Boba!"></a>
</p>
