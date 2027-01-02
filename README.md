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

A small panel at the top of your screen. Click it to open your music, Mac status, and AI agents.

<p align="center">
  <img src="docs/images/approval-demo.gif" width="720" alt="Codex asks to run a command, Allow is clicked beneath the notch, and Codex replies">
  <br>
  <a href="https://www.youtube.com/watch?v=9FHaqAD2fxQ">▶ Watch the 1-minute intro</a>
</p>

## Get started

You need macOS 14 or later and Apple Silicon:

```bash
brew tap chrouos/boughmate https://github.com/Chrouos/boughmate
brew install --cask chrouos/boughmate/boughmate
```

Click the panel to open it. Click again or press Esc to collapse it. Open **Settings…** from the menu bar icon, or right-click the panel.

<details>
<summary>Update</summary>

Run this command, then quit and reopen Boughmate:

```bash
brew update && brew upgrade --cask chrouos/boughmate/boughmate
```

</details>

<details>
<summary>Download the ZIP</summary>

1. Get `Boughmate-…-macOS-arm64.zip` from [Releases](https://github.com/Chrouos/boughmate/releases).
2. Unzip it and move `Boughmate.app` to Applications.
3. Open the app once. Apple has not notarized the preview, so macOS blocks it.
4. Go to System Settings → Privacy & Security and click **Open Anyway**. You may need to do this again after an update. [Apple Support](https://support.apple.com/en-us/102445)

To switch to Homebrew later, quit Boughmate and move the old `Boughmate.app` to the Trash before you install. Your settings are kept.

</details>

<details>
<summary>Run from source</summary>

You need the Xcode Command Line Tools:

```bash
git clone https://github.com/Chrouos/boughmate.git
cd boughmate
bash run.sh
```

</details>

## What it does

The linked guides are in Traditional Chinese.

### AI agents

Boughmate works with Codex and Claude Code. Follow the [setup guide](docs/module/en/ai.md) to connect them.

| Feature | What you can do |
| --- | --- |
| [AI Usage](docs/module/en/ai.md) | See the limits you have left and when they reset |
| [Approvals](docs/module/en/ai.md#approve-or-deny-from-the-notch) | Allow or deny requests in the notch, and answer Claude Code's questions and plans |
| [Quest](docs/module/en/quest.md) | See each agent as an animal, and click it to go to the agent |
| [Dev Servers](docs/module/dev-servers.md) | See how many servers your agents left running, then open or stop them |

<p align="center">
  <img src="docs/images/quest.png" width="600" alt="Quest: two animals each fight a monster, a yellow one waits for approval, and a party faces a dragon">
</p>

| Animal in Quest | What the agent is doing |
| --- | --- |
| Fights a monster | Working |
| Leads a party against a dragon | Working with subagents |
| Turns yellow under an exclamation mark | Waiting for your approval |
| Rests at the camp | Done |

### Your Mac and your day

| Feature | What you can do |
| --- | --- |
| Home | Drag widgets onto a grid, then move and resize them |
| Music | Control playback and follow [synced lyrics](docs/module/lyrics.md) |
| [Status](docs/module/status.md) | Check CPU, memory, disk, network, battery, and heat, and set the fan speed on Macs with fans |
| [Timer](docs/module/timer.md) | Run countdowns and focus sessions, or keep the Mac awake for a while |
| [Shelf](docs/module/shelf.md) | Drop files on the notch, then drag them somewhere else |
| [Menu bar icons](docs/module/menu-bar.md) | Keep the notch clear of your icons, and tuck away the ones you rarely need |
| [Mirror](docs/module/mirror.md) | Check how you look before a call |
| Calendar | Get a reminder for the next event, and join the meeting |
| [Pixel pet](docs/module/en/pet.md) | Let it carry your notifications, or draw your own |

You can change the position, size, background, opening gesture, and keyboard shortcut in Settings. External displays work too.

| Home | AI Usage |
| --- | --- |
| <img src="docs/images/home.png" alt="Home with playback controls and CPU, memory, and Codex widgets"> | <img src="docs/images/ai-usage.png" alt="AI Usage with example Codex and Claude Code limits"> |
| **Status** | **Collapsed** |
| <img src="docs/images/status.png" alt="Status with six system metrics above the fan speed control"> | <img src="docs/images/compact.png" alt="Collapsed status summary with a record on its left"><br><br><img src="docs/images/notification.png" alt="A Codex approval request beneath the collapsed notch"> |

## Privacy

Your data stays on your Mac. Only these features go online:

| Feature | Where it connects |
| --- | --- |
| Synced lyrics (off by default) | Sends the track title and artist to LRCLIB |
| Settings → General | Asks GitHub for the latest version |
| Codex limits | The Codex CLI on your Mac contacts OpenAI |

These features need a permission when you use them:

| Feature | Permission | Used for |
| --- | --- | --- |
| Calendar | Calendar | Showing your events |
| Mirror | Camera | Showing the picture while the page is open. It is never recorded |
| Fan speed | Administrator password | Setting the speed |
| [Recognize Terminal Tabs](docs/module/en/ai.md#recognize-terminal-tabs) | Automation | Going to an agent's tab and reading tab titles, never the contents |
| Esc from another app | Accessibility | Receiving the Esc key. The keyboard shortcut does not need it |

Music info comes from MediaRemote, a private macOS interface that a system update can break.

## Development

```bash
bash run.sh --build-only
bash Tests/run.sh --headless
```

See [Architecture](docs/architecture.md), [Roadmap](docs/handoff.md), [Releasing](docs/release.md), and [Commit conventions](Tests/check-commits.sh).

Thanks to [Dynamic Ledge](https://github.com/shandilyaswagat/dynamic_ledge) for inspiring the notch interactions.

## License

[MIT](LICENSE). See [licensing scope](docs/open-source.md) for third-party material and earlier versions.

## Support

If Boughmate is good company, you can buy me a boba.

<p align="center">
  <a href="https://chrouos.bobaboba.me"><img src="docs/images/boba.png" width="164" alt="Give me a Boba!"></a>
</p>
