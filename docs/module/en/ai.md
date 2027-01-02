# AI usage and notch notifications

[繁體中文](../ai.md)

Boughmate shows how much of your Codex and Claude Code quota is left. It can also tell you when an agent replies or waits for your approval. An agent is Codex or Claude Code.

| To do this | You need | Guide |
| --- | --- | --- |
| See your Codex quota | The Codex CLI, signed in with a ChatGPT account | [See your Codex quota](#see-your-codex-quota) |
| See your Claude Code quota | Claude Code's `statusLine` reporting to Boughmate | [See your Claude Code quota](#see-your-claude-code-quota) |
| Get reply and approval notifications | Boughmate's hooks in the agent's settings file | [Turn on Codex or Claude Code notifications](#turn-on-codex-or-claude-code-notifications) |

Boughmate can write the `statusLine` and the hooks for you from Settings, so you do not have to edit the files.

## Path to the executable

If you set up `statusLine` or hooks by hand, the command needs the absolute path to the Boughmate executable:

| How you run Boughmate | Path |
| --- | --- |
| Installed app | `/Applications/Boughmate.app/Contents/MacOS/Boughmate` |
| Built from source | `.build/Boughmate` in the project folder |

## See your Codex quota

1. Install the Codex CLI and sign in with your ChatGPT account.
2. In Boughmate, open **AI Usage** from **App Manager**. If you use it often, pin the tab there, or add the AI Usage card from **Home → Edit → Add Widgets**.

![The AI Usage page on the snow background, with a sample account and usage](../../images/ai-usage.png)

The page has one section for Codex and one for Claude Code:

- The top shows your plan and when the reading was updated. Hold the pointer over the Codex name to see the signed-in account.
- Numbers and bars show the quota that is **left**. A single quota is a ring. Two or more are listed one per line with the share left, the reset time, and the average rate so far, in percent per hour or per day.
- If your quota would run out before it resets, a yellow line says when, such as "Runs out in about 1 h 10 min at this pace". The rate is the average for the period so far and comes only from the latest reading. There is no estimate in the first 15% of a period, because early use would cause false warnings. If your use is uneven, the average is lower than your rate during a burst.
- A quota turns yellow at 20% left and red at 10%, like the battery warning in Status.
- The service decides which quotas appear. Some plans have only a weekly quota, so the page shows only that.

### Usage history

The squares below the quotas show the tokens you used each day over the last 17 weeks. A brighter square means more use. Hold the pointer over a square to see that day's number at the upper right. Next to the squares are the total, your streak, your busiest day, and the shares of Claude Code and Codex.

- The numbers come from the conversation logs that both tools keep on this Mac. Boughmate reads them only when you open the AI Usage page. The first read covers every log and may take a few seconds. Later reads cover only what is new.
- The count includes input, cache writes, and output. Repeated cache reads are left out, because they would hide the other numbers. The total is therefore much lower than in some other tools.
- Boughmate keeps only the daily totals, its place in each log, and identifiers that prevent double counting. It does not keep conversations.
- By default, Claude Code deletes logs after about 30 days. Days that are already counted stay. If you do not open this page for more than 30 days, some days in between may be missing.
- To hide the history, turn off **Show Daily Usage** in **Settings → AI Usage → Usage History**.

### The Home card and the collapsed notch

Home has one AI Usage card for both services. In **Settings → AI Usage**, choose which services it shows. At least one stays on.

The card changes with its size. A small card shows one quota, a wider one shows the quotas side by side, and a taller one adds bars and reset times. A small card shows the service you used last. To show the quota with the least left, or always Claude Code or Codex, change **Show first when space is tight**. A quota that is at least 80% used always takes that place.

While the page or the card is visible, Codex usage updates every 5 minutes. It does not update while the panel is closed or the display sleeps. In **Settings → AI Usage**, you can choose 1, 5, 10, 15, or 30 minutes. The refresh button at the upper right of the page updates it at once.

The collapsed notch can show your quota too. Choose AI Usage as the collapsed content in **Settings → Notch**, or select Codex and Claude in **Settings → Status** to show them with the system readings.

## See your Claude Code quota

### Automatic setup

In **Settings → AI Usage → Claude Code**, click **Set Up Status Line**. Boughmate writes a `statusLine` for the running copy of Boughmate to `~/.claude/settings.json`, and saves the original as `settings.json.boughmate-backup`. Until a reading arrives, the Claude Code section of the AI Usage page has an **Open Settings** button that leads here.

If you already have a status line, Boughmate keeps it. Boughmate records the quota, then passes the same data to your command, so Claude Code still shows your own status line. The command in the settings file becomes `Boughmate --claude-usage --chain '<your command>'`. To remove Boughmate, click **Restore My Status Line** in the same row.

### Manual setup

You can copy the settings from the menu of the **Set Up Status Line** button. Add this `statusLine` to `~/.claude/settings.json`, and replace the path with your [path to the executable](#path-to-the-executable):

```json
{
  "statusLine": {
    "type": "command",
    "command": "'/Applications/Boughmate.app/Contents/MacOS/Boughmate' --claude-usage"
  }
}
```

Automatic setup keeps a custom status line for you. To do it by hand, add `--chain '<your command>'` to the end of the command.

### Check that it works

Get one reply in a Claude Code session on a supported plan, then open **App Manager → AI Usage**. The reading changes only when Claude Code provides data, and the page shows when it was last updated. The latest reading is kept on this Mac in `~/Library/Application Support/Boughmate/claude-usage.json`.

## Turn on Codex or Claude Code notifications

### Set up hooks automatically

1. In Boughmate, go to **Settings → AI Usage**. Under **Connections & Notifications**, turn on the agents you want.
2. Boughmate adds its hooks to the settings file and keeps your other settings and hooks. The original is saved with the ending `.boughmate-backup`.

   | Agent | Settings file |
   | --- | --- |
   | Codex | `~/.codex/hooks.json` |
   | Claude Code | `~/.claude/settings.json` |

3. For Codex, run `/hooks` in Codex, then review and trust the hooks.

**Set Up Hooks** or **Update Hooks** appears next to an agent when its hooks are missing, repeated, written by an older version, or set to another copy of Boughmate. Boughmate also updates its own hooks when it starts.

Codex skips hooks that have changed. After each update, run `/hooks` in Codex again to trust them. A reminder stays below the agent until you do.

Boughmate does not change a settings file that is not valid JSON. In that case, copy the settings from the button's menu and [add them by hand](#set-up-hooks-by-hand).

### Check that the hooks work

1. In **Settings → Notifications**, click **Test Notification** to preview an approval or reply banner.
2. Finish one turn in your agent, then look at the status below each agent in **Settings → AI Usage**:

   | Status | Meaning |
   | --- | --- |
   | Last event, such as 2 minutes ago | The hooks work. |
   | Set up. Run /hooks in Codex to trust them | Codex does not trust the hooks yet, or no event has arrived. |
   | Set up. Waiting for the first event | The Claude Code hooks are in place, but no event has arrived. |
   | Hooks not set up | This agent has no Boughmate hooks and sends no notifications. |
   | The hooks need updating | The hooks are for another copy of Boughmate, come from an older version, or are repeated. Click **Update Hooks**. |

### When a notification arrives

The [pixel pet](pet.md) on the right side of the notch carries a letter. Click the pet to see the agent, the project folder, and the message. No project is shown when the working folder is your home folder or the root of a disk.

| To do this | Do this |
| --- | --- |
| Make the banner appear on its own | Turn on **Expand Automatically** in **Settings → Notifications → Banner** and choose an animation |
| Go to the agent's app | Click the app icon on the right of the banner. If you allow Boughmate to control the terminal, it goes straight to the agent's [tab](#recognize-terminal-tabs). |
| Change the sounds | See [Timer and sounds](../timer.md#提示音) (in Chinese) |

The banner has no app icon when the hook cannot identify the app or the app has closed.

#### What the hooks read

| Data | Used for |
| --- | --- |
| The event type, the identifiers of the session, turn, and subagent, and the name of the working folder | Showing notifications and following progress |
| The app's identifier and the terminal device, such as `/dev/ttys002` | Going to the agent's app and [tab](#recognize-terminal-tabs) |
| The tool's name and input, such as the command to run | Listing the request on the [approval card](#approve-or-deny-from-the-notch), and showing a short action in [Quest](quest.md) |
| The beginning of a prompt (Claude Code) | Telling whether Claude Code sent the prompt itself when a background subagent ended. If so, the hook takes only which subagent it was. What you type is not sent to Boughmate. |
| The conversation log (Claude Code), only while waiting for approval | Knowing whether you have answered in the terminal |
| The plan file (Claude Code), only while a plan waits for you | Checking that the plan matches the card |

Claude Code does not tell the hook that you answered in the terminal. The hook therefore reads the last 1 MB of the conversation log and what is added during the wait, and looks only for tool calls and their results. The conversation stays in the hook's memory. Boughmate learns only that the request was answered. Codex conversation logs are not read.

Tool contents reach Boughmate over a local connection. None of this data is written to a file or sent over the network.

### Approve or deny from the notch

When an agent waits for approval, a card appears below the notch. It appears whether **Expand Automatically** is on or off.

<img src="../../images/approval-card-en.png" width="380" alt="An approval card with, from top to bottom, the kind of action, the agent's description, a yellow warning, and the full command">

| On the card | What it is |
| --- | --- |
| The action | For example, "Run a command" or "Edit a file" |
| Bold description | The agent's own reason, in the language the agent chose |
| Yellow warning | What Boughmate finds in the command, such as deleting files or using the network |
| Full command | Everything the agent wants to run |
| Changes to a file | Removed lines are red with "-", and added lines are green with "+". Lines far from a change are replaced with "…". |

The yellow warning covers only the command itself. If the command runs a script, Boughmate does not see what the script does. **A card without a warning is not necessarily safe.**

When a whole file is replaced, the card compares it with the file on disk. If Boughmate cannot read that file, the card says `overwrite: true`.

The two agents wait in different ways:

| | Claude Code | Codex |
| --- | --- | --- |
| Terminal | Asks at the same time. You can answer in either place. | Asks only after Boughmate hands the request back |
| Time limit | The card closes when you answer in the terminal | A 60-second countdown at the upper right, then back to the terminal |
| [Questions](#answer-questions) and [plans](#accept-or-send-back-a-plan) | You can answer on the card | Does not have them |

#### How the card prevents mistakes

- **You must see it all first.** If the request does not fit, **Allow** works only after you scroll to the end.
- **A new card ignores clicks at first.** Clicks do not count for about half a second after the card lands or something pushes it.
- **Nothing is allowed automatically.** When you deny a request, the agent is told that you denied it in Boughmate.
- **A card you are answering is not replaced.** One card shows at a time, and the upper right says how many more wait. A card that you opened or started to answer stays until you finish. Requests from subagents in the same session go to the terminal in the meantime.

#### When a request goes back to the terminal

| Situation | Result |
| --- | --- |
| You close or skip the card, or click the agent's app icon | The terminal asks at once |
| Boughmate is not open, or you are in a meeting | The terminal asks as usual |
| The request is over 12,000 bytes or 600 lines | Only the terminal asks |
| The approval hook is old or was written by hand | You may see a notification without buttons. Set up the hooks again in Settings. |

To turn this off, use **Approve or Deny from the Notch** in **Settings → AI Usage → Connections & Notifications**. You do not need to change the hooks. Questions and plans are turned off too.

Boughmate and the hooks talk over a local connection that only your account can use. Nothing goes over the network or into a file.

#### Answer questions

When Claude Code asks a question (`AskUserQuestion`), the card shows the question and the name and description of each option.

| Question | How to send the answer |
| --- | --- |
| One question with one choice | Click an option |
| Several choices or several questions | Answer every question, then click **Send** |
| You want to type your own answer | Click **Type in Terminal**. The notch never takes the keyboard from the app you are using, so it has no text field. |

With several questions, choosing an option in a single-choice question moves to the next one. Click **Back** to change an answer. Clicks do not count for about half a second after the question changes, so a double-click cannot answer the next one.

#### Accept or send back a plan

When Claude Code presents a plan (`ExitPlanMode`), the card shows the whole plan. Scroll to the end before you accept it.

| Button | Result |
| --- | --- |
| **Accept Plan** | The same as "Yes, manually approve edits" in the terminal. Claude starts, and still asks before it edits files. |
| **Send Back** | Claude stays in plan mode and asks what you want to change |

- If edits were accepted automatically or permissions were skipped before plan mode, Claude asks each time after you accept here. To let Claude edit without asking, accept the plan in the terminal.
- A few apps built with the Claude Agent SDK do not ask each time. In those apps, accept the plan in their own window.
- To write a comment, answer in the terminal.
- If someone changes the plan in the terminal while the card is open, the card closes and you confirm in the terminal.

These questions and plans show only a notification, and you answer them in the agent's window:

- They are over 12,000 bytes.
- An option comes with a preview.
- The plan asks for permissions.
- The plan comes from the Claude desktop app, which would not ask each time as the card promises.
- They contain a field that Boughmate does not recognize.

### Recognize terminal tabs

When your terminal has many tabs, Boughmate can go straight to the one with your agent.

| Terminal | Goes to the tab | Names animals after the tab |
| --- | :---: | :---: |
| Ghostty (checked with 1.4) | Yes | Yes |
| iTerm2 | Yes | Yes |
| Terminal in macOS | Yes | No |

- **Going to a tab.** Click the app icon on a notification or an approval card, or click an animal in [Quest](quest.md).
- **Tab titles.** Animals in Quest use the tab's title, such as "Fix login", so you can tell apart several agents in one folder. The title is read once when a turn starts and once when it ends, and is not saved. If the title is only a folder or program name, the animal keeps the folder's name.
- **No interruption while you are looking.** When the agent's tab is in the frontmost window, there is no sound and the banner does not open on its own. The letter still arrives. Every split in the tab counts. An approval card still appears, but without a sound. After 2 minutes without the keyboard or mouse, notifications work as usual.
- **When the tab is unknown.** Notifications make a sound as usual, and a click goes only to the app. This happens when the terminal does not answer within 0.5 seconds, when the agent runs in tmux, and in other apps such as Warp and VS Code.

#### Allow control of the terminal

The first time you click an app icon or an animal, macOS asks whether Boughmate may control the terminal. You can also turn on **Recognize Terminal Tabs** in **Settings → AI Usage → Connections & Notifications**. macOS then asks about each terminal that is open.

This permission is broad. Boughmate uses it only to find which tab belongs to which terminal device, read tab titles, and select tabs. It does not type anything and does not read what is on the screen.

| Settings shows | Why | What to do |
| --- | --- | --- |
| **Open System Settings** | You denied it before | Allow it in **Privacy & Security → Automation** |
| **Ask for Permission** | You opened this terminal for the first time later, or macOS no longer recognizes the permission after an update | Click it and allow again |

When **Recognize Terminal Tabs** is off, Boughmate does not talk to the terminal at all and does not turn the setting on again by itself.

### Order of notifications

One notification shows at a time, and up to 8 wait behind it. The banner shows how many more there are, and the letter has a small dot. The next one appears after you read or dismiss the current one.

| Notification | When it goes away |
| --- | --- |
| Reply | 60 seconds after it arrives |
| Approval | After you answer in the notch, or when the same session has a new prompt, reply, interruption, or end. It also goes away after 3 hours without an event. |

- **Approvals come first.** Replies from other sessions wait behind them.
- **Each session keeps only its latest.** For example, the reply after an approval replaces that approval.
- **When you answer in the agent's own window,** the approval goes away once the tool has a result. A denied Codex request has no result, so it stays until the turn ends.
- **Quiet in meetings.** During a calendar event with a meeting link, notifications make no sound and the banner does not open on its own, so people do not see it when you share your screen. This needs meeting reminders to be on. Turn it off in **Settings → Notifications → Banner**. Meetings that are not in your calendar do not count.
- **Quota resets.** If a quota was at least 90% used, you get a notification such as "Claude quota reset" when it resets. Other resets do not notify you. Boughmate wakes once at that time and does not read the quota again.

A request from a background subagent does not go away with a new prompt or reply, and the agent's reply for that turn sends no notification of its own. Claude Code sends its last reply after all subagents return. Codex does not say which subagents are still working, so only requests that still wait for you in the notch stay.

### Quest

The Quest page draws each agent as an animal. One that works alone fights a monster, one with subagents fights a dragon as a party, and one that waits for your approval turns yellow.

[![Four animals, their monsters, and the camp on the Quest page](../../images/quest.png)](quest.md)

See [Quest](quest.md) for what each picture means, levels, the log, and how time is counted.

### What each event does

| Hook event | What it does | Required |
| --- | --- | --- |
| `Stop` | Sends a notification when a reply is finished and ends the pet's work. | Yes |
| `PermissionRequest` | Sends a notification when approval is needed and lets you [approve or deny from the notch](#approve-or-deny-from-the-notch). Boughmate waits for your answer, so this hook does not run in the background. | Yes |
| `UserPromptSubmit` | Makes the pet walk when you send a prompt. | Optional |
| `SessionEnd` | Lets the pet rest when a session ends. | Optional |
| `Interrupt` | Ends the work when you interrupt it. Claude Code needs 2.1.335 or later. Older versions skip it and show a settings warning when they start. | Optional |
| `StopFailure` | Claude Code only. Ends the work when an API error stops the turn. | Optional |
| `PreToolUse` | Shows in [Quest](quest.md) what the agent is doing. Runs in the background and does not slow the agent. | Optional |
| `SubagentStart`, `SubagentStop` | Show subagents in Quest. Run in the background. | Optional |
| `PostToolBatch` (Claude Code), `PostToolUse` (Codex) | Clear the request after you approve in the agent's own window. Run in the background. | Optional |

You can leave out the optional events if the pet and Quest do not need to follow your agents. Keep `UserPromptSubmit`, `SessionEnd`, `Interrupt` and `StopFailure` for Claude Code if you use [Dev Servers](../dev-servers.md), which needs them to tell a working agent from an idle one.

### Set up hooks by hand

Add these settings to the agent's settings file, and replace `/absolute/path/to/Boughmate` with your [path to the executable](#path-to-the-executable). If the file already has hooks, add Boughmate's handler to the array for each event. Do not replace what is there.

#### Codex

Add this to `~/.codex/hooks.json` in your home folder. Then run `/hooks` in Codex to review and trust the hooks. See [Codex Hooks](https://learn.chatgpt.com/docs/hooks).

<details>
<summary>Show all settings for Codex</summary>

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

Add this to `~/.claude/settings.json`. Claude Code notifications have their own icon and color, so they do not look like Codex.

<details>
<summary>Show all settings for Claude Code</summary>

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
