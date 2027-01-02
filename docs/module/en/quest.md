# Quest

[繁體中文](../quest.md)

The Quest page draws each agent (Codex or Claude Code) as an animal. Where the animal stands tells you what its agent is doing. Open it from **App Manager → Quest**.

![The Quest page: a camp on the left, three animals each fighting a monster, one of them waiting for approval, and a party facing a dragon at the lower right](../../images/quest.png)

[Connect Codex or Claude Code notifications](ai.md#turn-on-codex-or-claude-code-notifications) first.

## What the animals are doing

| Picture | Meaning |
| :---: | --- |
| <img src="../../images/quest-fight.png" width="180" alt="A cat with a sword facing a monster"> | **Fighting a monster.** The agent is working on its own. |
| <img src="../../images/quest-party.png" width="240" alt="A penguin and three other animals facing a dragon"> | **Fighting the dragon as a party.** The agent is working with subagents. The total is next to the name. |
| <img src="../../images/quest-approval.png" width="150" alt="A yellow bear with an exclamation mark above it"> | **Yellow, with an exclamation mark.** The agent is waiting for your approval. The request is at the bottom of the page. |
| <img src="../../images/quest-camp.png" width="180" alt="A tent and a campfire"> | **At the camp.** The agent by the fire is still thinking. The one by the tent has finished and is resting. |

Click an animal to go to its agent's app and [tab](ai.md#recognize-terminal-tabs).

A turn goes like this:

```mermaid
flowchart TB
    A[Prompt arrives] --> B[Thinking by the fire]
    B -->|Uses its first tool| C[Fighting a monster or the dragon]
    C -->|Asks for approval| D[Yellow, waiting]
    D -->|You answer| C
    C -->|Finishes| E[Wins and walks back to camp]
    B -->|Answers without a tool| E
    E --> F[Resting by the tent]
```

A turn that is interrupted or fails is not a win. The animal leaves at once.

## Names, icons, and weapons

Below each animal are the project's name, an icon for the current action, and a level. Each project has its own animal, and it usually keeps that animal after you reopen Boughmate. It gets a different one only when the animal is already at work for another project.

| You see | Meaning |
| --- | --- |
| Orange icon | Claude Code |
| Green icon | Codex |
| Sword | Editing a file |
| Magnifying glass | Reading, searching, or looking up a web page |
| Staff | Running a program |
| Paper plane | Sending a message to another agent with `SendMessage`. The hook gives only the conversation's name, so the picture does not show where the message goes. |

A Claude Code animal has a **stamina bar** at its feet. It shows how much conversation space is left.

| Stamina bar | Meaning |
| --- | --- |
| Green | There is enough space |
| Yellow | 20% or less is left |
| Red | 10% or less is left, and Claude Code is about to compact the conversation. The agent may forget earlier details after that. |
| Full again | The conversation was compacted |
| No bar | Claude Code has not reported yet, or the agent is Codex, which does not provide this. |

The bar needs the [status line](ai.md#see-your-claude-code-quota). If automatic compaction is off, it is based on the limit of the conversation instead. It shows how much the agent can still remember, not how far along the task is.

Hold the pointer over an animal to see the details: the action, how long it has taken, the conversation space left, and the turns left to the next level.

The monster changes every turn and is sometimes a golden slime. A treasure chest, a shooting star, or a merchant may also appear when a turn starts. These are only decoration. The monster has no health bar, because hooks do not say how far along a task is.

## Details for each situation

### Parties

- The page draws up to 2 parties with up to 4 subagents each. The agents of other parties fight on their own, and their subagents are shown as a number.
- When nobody stands behind the party, a bubble shows its latest action. Otherwise, hold the pointer over the animal to see it.
- After all subagents return, the agent faces the dragon alone until the turn ends.
- If subagents still work in the background after Claude Code replies, the party stays until they return.

### Thinking

Only one agent sits by the fire. Others think where they stand, and their monster appears once they use a tool. If the hooks are out of date or **Show What Agents Are Doing** is off, Boughmate cannot tell who is thinking, so nobody sits by the fire.

### Waiting for approval

The page lists up to 2 requests at a time. When you answer one, the next takes its place.

| Request | How to answer |
| --- | --- |
| Its full text fits | Press **Allow** or **Deny** |
| It does not fit, or it changes a file | Press **View Full Request** and answer on the [approval card](ai.md#approve-or-deny-from-the-notch) |

### Winning and going back to camp

When the monster falls, the animal jumps once and walks back to camp. A check mark appears next to the name, with an arrow if the project levels up. This takes less than 3 seconds, or about 4 seconds with a new level.

- An agent that answers without a tool has no monster. It jumps once and goes back.
- When several agents finish one after another, each walks back on its own. The others take new places after the last one finishes celebrating.
- If a new prompt arrives during the celebration, the animal stays and carries on. If it is already walking back, it turns around.

### Resting

- The agent that finished last sleeps by the tent, and a new level above the tent belongs to it. When nobody is working or resting, the Sleepy Bear sleeps there.
- When nobody is working, up to 4 agents that finished recently sit at the camp. Below each are its tab title or project name and how long ago it finished. Click one to go back to its app. A narrow page shows only those that fit.
- An agent leaves the camp when its session ends, its app closes, or 3 hours have passed. This list is not saved.

### When there is not enough room

- The page draws up to 6 agents working on their own, and fewer when there are parties. The upper left shows how many more there are. Click it to see them all.
- A page narrower than 480 points lists all the animals instead of drawing the scene.
- Everything on the page stays still when animation is off, when **Reduce Motion** is on in macOS, or when the panel is closed.

## Levels

Each finished turn is one win for the project. Interrupted and failed turns do not count.

| Finished turns | 0 | 1 | 4 | 9 | 16 |
| --- | :---: | :---: | :---: | :---: | :---: |
| Level | 1 | 2 | 3 | 4 | 5 |

Later levels follow the same pattern. The progress bar in the log and the number of turns to the next level come from this count.

## Quest log

The log shows how many turns finished this week, the three projects with the most turns, and their levels. It is at the bottom of the page when nobody is working. While agents work, click this week's turn count at the upper left to open or close it.

- Until a turn finishes in a new week, the log shows last week and says so. Only the latest week is kept.
- The top of the log shows how long agents worked and how long they waited for you. The bars on the right show the work time for each day, starting on the first day of the week set in macOS. Today's name is highlighted.
- Hold the pointer over a bar, a number, or a project card to see everything it says. A narrow page leaves out the bars first. A time that does not fit on its card appears only under the pointer.
- A reminder appears below the log when hooks need updating, are not trusted, or have not sent an event. Once one agent is connected, Boughmate does not remind you to set up the other.

### How time is counted

| Time | Included | Left out |
| --- | --- | --- |
| Work | Finished turns, including the wait for background subagents | Waiting for approval, interrupted, failed, or abandoned turns, and time while the Mac sleeps |
| Waiting for you | Time when a request certainly had no answer yet | Time when Boughmate cannot tell whether you had answered, and time while the Mac sleeps |

**Work time**

- A turn counts toward the day and week in which it finishes.
- Agents that work at the same time are counted separately, so a day can have more than 24 hours.
- A message you send during a turn belongs to that turn. A message you send while Claude Code writes its last reply, or before you press Esc, becomes a turn of its own. That turn is counted from its first tool, and is not counted if it uses none.
- A turn that Boughmate first sees partway through is counted from that moment.

**Waiting time**

- When you answer in the notch, the wait runs from the request to your click.
- When a Codex request goes back to the terminal, the wait ends at that moment.
- Several requests in one session at the same time count once. While any of them waits, the whole turn counts as waiting.
- When you answer in the agent's own window, the hook hears about it only after the command finishes. Boughmate cannot tell when you answered, so this time counts as neither. Work is counted again from the agent's next action or result.

For this reason the waiting time may read "at least 31 min". It reads "unknown" when less than 1 minute of waiting is certain.

Turns from before this feature existed have no time. The row is hidden when no turn in the log has one.

## While the notch is collapsed

Choose an option in **Settings → Notch → Collapsed Content**:

| Option | What the notch shows |
| --- | --- |
| Quest | The fight while agents work, and the camp with this week's turn count when they do not |
| Automatic | The fight only while agents work, then your music or status summary again |
| Any other content | That content, with an [agent circle](#the-agent-circle) on the left |

During a fight, the animal, its name, and its level are on the left. Its opponent and current action are on the right. Click to open Quest.

| Agent | What the right side shows |
| --- | --- |
| Has not used a tool | A campfire |
| Working | A monster and the current action |
| Asking for approval | The animal stops and turns yellow |
| Finished | The monster falls and becomes a check mark. If no tool was used, the campfire becomes a check mark. |
| Leveled up | A star and the new level, for about 4 seconds |

With several agents, the notch shows the one that started last. The paw print below the name says how many others there are. When several finish one after another, the notch returns to normal after the last celebration. A playing record always stays on the left.

### The agent circle

The circle shows a project's animal. With several agents, it shows the one that started last. Click it to open Quest, or hold the pointer over it to see the project and state of each session.

| You see | Meaning |
| --- | --- |
| Green ring | Codex |
| Orange ring | Claude Code |
| White ring | Both |
| Number at the lower right | How many agents there are |
| Yellow, with an exclamation mark | An agent asks for approval |
| Check mark | An agent finished |
| New level | A project leveled up. It shows for about 4 seconds. |

To hide the circle, turn off **Agents at Work** in **Settings → Notch → Left Icons**.

## What Quest reads and keeps

Quest changes only when a hook sends an event. It reads nothing in the background. After you reopen Boughmate, animals appear when you send your next prompt.

| Data | What happens to it |
| --- | --- |
| File names, program names and subcommands, search text, site names, tool names, message recipients, and subagent types or task titles | Sent to Boughmate over a local connection that only your account can use. Not written to a file and not sent over the network. |
| The Claude Code session identifier and the share of conversation space left | Sent to Boughmate by the status line. Kept only in memory, not written to a file and not sent over the network. |
| File contents, full paths, command arguments, conversations, and the text sent with `SendMessage` | Not used by Quest. The [approval card](ai.md#approve-or-deny-from-the-notch) shows the full request. |
| Win counts | Kept on this Mac under a hash of the project's name. |
| Project names and times for the latest week | Kept in Boughmate's preferences on this Mac. |

An action that Boughmate does not recognize shows only its tool name, such as "Running Bash". To hide file and program names, turn off **Show What Agents Are Doing** in **Settings → AI Usage → Connections & Notifications**. The page then shows only who is working.
