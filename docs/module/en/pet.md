# Pixel pet

[繁體中文](../pet.md)

The pixel pet lives on the right side of the notch, and moves to the left when [menu bar icons](../menu-bar.md) need the room. It walks while an agent (Codex or Claude Code) works, cheers when a turn finishes, and carries a letter when you have a notification.

Choose a pet in **Settings → Pet**, or [add one you drew](#make-your-own-pet). These fifteen are built in, and they also appear in [Quest](quest.md):

| | | |
| :---: | :---: | :---: |
| <img src="../../images/pets/snowSparrow-idle.gif" width="72" alt="Snow Sparrow"><br>Snow Sparrow | <img src="../../images/pets/waddlePenguin-idle.gif" width="72" alt="Little Penguin"><br>Little Penguin | <img src="../../images/pets/chubbyCat-idle.gif" width="72" alt="Chubby Cat"><br>Chubby Cat |
| <img src="../../images/pets/campFox-idle.gif" width="72" alt="Campfire Fox"><br>Campfire Fox | <img src="../../images/pets/napBear-idle.gif" width="72" alt="Sleepy Bear"><br>Sleepy Bear | <img src="../../images/pets/roundHedgehog-idle.gif" width="72" alt="Round Hedgehog"><br>Round Hedgehog |
| <img src="../../images/pets/pondFrog-idle.gif" width="72" alt="Pond Frog"><br>Pond Frog | <img src="../../images/pets/nightOwl-idle.gif" width="72" alt="Night Owl"><br>Night Owl | <img src="../../images/pets/meadowRabbit-idle.gif" width="72" alt="Long-Eared Rabbit"><br>Long-Eared Rabbit |
| <img src="../../images/pets/floppyDog-idle.gif" width="72" alt="Floppy-Eared Dog"><br>Floppy-Eared Dog | <img src="../../images/pets/borderCollie-idle.gif" width="72" alt="Clever Collie"><br>Clever Collie | <img src="../../images/pets/samoyed-idle.gif" width="72" alt="Smiling Samoyed"><br>Smiling Samoyed |
| <img src="../../images/pets/calicoCat-idle.gif" width="72" alt="Calico Cat"><br>Calico Cat | <img src="../../images/pets/tabbyCat-idle.gif" width="72" alt="Tabby Cat"><br>Tabby Cat | <img src="../../images/pets/tuxedoCat-idle.gif" width="72" alt="Tuxedo Cat"><br>Tuxedo Cat |

The pet's background follows the theme you choose in **Settings → Notch**, so the pet and the notch look like one panel.

## What each action looks like

| Action | Snow Sparrow | Little Penguin | Chubby Cat |
| --- | :---: | :---: | :---: |
| `mail` | <img src="../../images/pets/snowSparrow-mail.gif" width="72" alt="Snow Sparrow: Carry Mail"><br>Carry Mail | <img src="../../images/pets/waddlePenguin-mail.gif" width="72" alt="Little Penguin: Kick the Ball"><br>Kick the Ball | <img src="../../images/pets/chubbyCat-mail.gif" width="72" alt="Chubby Cat: Deliver Mail"><br>Deliver Mail |
| `poke` | <img src="../../images/pets/snowSparrow-poke.gif" width="72" alt="Snow Sparrow: Poke"><br>Poke | <img src="../../images/pets/waddlePenguin-poke.gif" width="72" alt="Little Penguin: Poke"><br>Poke | <img src="../../images/pets/chubbyCat-poke.gif" width="72" alt="Chubby Cat: Poke"><br>Poke |
| `cheer` | <img src="../../images/pets/snowSparrow-cheer.gif" width="72" alt="Snow Sparrow: Flap for Joy"><br>Flap for Joy | <img src="../../images/pets/waddlePenguin-cheer.gif" width="72" alt="Little Penguin: Flipper Hop"><br>Flipper Hop | <img src="../../images/pets/chubbyCat-cheer.gif" width="72" alt="Chubby Cat: Bounce for Joy"><br>Bounce for Joy |
| `run` | <img src="../../images/pets/snowSparrow-run.gif" width="72" alt="Snow Sparrow: Fly"><br>Fly | <img src="../../images/pets/waddlePenguin-run.gif" width="72" alt="Little Penguin: Belly Slide"><br>Belly Slide | <img src="../../images/pets/chubbyCat-run.gif" width="72" alt="Chubby Cat: Run and Leap"><br>Run and Leap |
| `walk` | <img src="../../images/pets/snowSparrow-walk.gif" width="72" alt="Snow Sparrow: Hop on Both Feet"><br>Hop on Both Feet | <img src="../../images/pets/waddlePenguin-walk.gif" width="72" alt="Little Penguin: Waddle"><br>Waddle | <img src="../../images/pets/chubbyCat-walk.gif" width="72" alt="Chubby Cat: Four-Paw Trot"><br>Four-Paw Trot |
| `idle` | <img src="../../images/pets/snowSparrow-idle.gif" width="72" alt="Snow Sparrow: Look Around"><br>Look Around | <img src="../../images/pets/waddlePenguin-idle.gif" width="72" alt="Little Penguin: Stand and Look"><br>Stand and Look | <img src="../../images/pets/chubbyCat-idle.gif" width="72" alt="Chubby Cat: Sit and Swish"><br>Sit and Swish |
| `sleep` | <img src="../../images/pets/snowSparrow-sleep.gif" width="72" alt="Snow Sparrow: Curled Up Asleep"><br>Curled Up Asleep | <img src="../../images/pets/waddlePenguin-sleep.gif" width="72" alt="Little Penguin: Huddled Breathing"><br>Huddled Breathing | <img src="../../images/pets/chubbyCat-sleep.gif" width="72" alt="Chubby Cat: Curled Up Asleep"><br>Curled Up Asleep |

The text below each picture is the action's name in Settings. The Calico, Tabby and Tuxedo Cats share the Chubby Cat's actions and names. The other nine pets mostly use default names such as "Sleep" and "Walk". The exceptions are the Night Owl's `run`, called "Fly", and some actions of the three dogs, such as the Floppy-Eared Dog's `idle`, called "Tilt and Wag".

## When each action appears

The pet does one action at a time. When several conditions are true, it does the one that comes first in this table.

| Order | Action | When | How long |
| :---: | --- | --- | --- |
| 1 | `mail` | There is a new or unread notification | Moves for 1.2 seconds, then holds the letter until you open it |
| 2 | `poke` | You click the pet when there is no notification | Once, about 1 second |
| 3 | `cheer` | An agent finishes a turn | Once, 1.2 seconds |
| 4 | `sleep` | The Mac is on battery at 10% or less | Until you connect power or the charge rises |
| 5 | `run` | The Mac is [under load](#when-the-mac-is-under-load) for 4 seconds | Until the load ends |
| 6 | `walk` | An agent is working | Until every session ends |
| 7 | `idle` | Work has just ended, or you just poked the pet | 2 minutes |
| 8 | `sleep` | None of the above, or Boughmate has just opened | Until something happens |

- **Opening a notification.** Click the pet while it holds a letter.
- **Following your agents.** `walk` needs the `UserPromptSubmit` and `SessionEnd` hooks. See [Turn on Codex or Claude Code notifications](ai.md#turn-on-codex-or-claude-code-notifications). The pet keeps walking while Claude Code has subagents in the background.
- **An agent that is force quit.** If it sends no end event, its work state clears 3 hours after its last event.
- **When the pet stays still.** The pet does not move while the notch is tucked above the screen or **Reduce Motion** is on in macOS. It still changes from one action to another.

### When the Mac is under load

The pet starts to run after any of these lasts for 4 seconds:

| Reading | Condition |
| --- | --- |
| CPU | Usage reaches 90% |
| Memory | Usage is above 80% |
| Thermal state | "Overheating" |
| Disk | 5% or less is free |

To save power, the pet does not run in Low Power Mode or on battery below 20%.

The pet uses only the readings that the panel is showing. It never reads the system on its own. `run` and the low-battery `sleep` do not appear unless the collapsed summary, Home, or the Status page shows readings. Disk space counts only while a disk reading is on screen. Readings pause while the display sleeps, and the pet does another action that applies.

### Cheering and carrying mail

If notifications are on, the reply that ends a turn also becomes a letter. The pet carries the letter first, and cheers after you open it or it goes away. With notifications off, the pet cheers at once. It does not cheer when a turn is interrupted, a turn fails, or a session ends.

| Situation | What the pet does |
| --- | --- |
| You do not open the letter | The reply goes away after 60 seconds, then the pet cheers. |
| The wait is longer than 90 seconds, for example behind an approval request | It does not cheer. |
| Another agent finishes during the wait | It cheers only once. |
| A letter or a poke arrives during a cheer | It does that action first, then cheers from the beginning. |
| The notch is tucked away or the screen is locked | It cheers when you can see it again, within the same 90 seconds. |

## Size

The pet has no size setting of its own. It fills the height of the collapsed bar, as the record on the left does.

| State | Size |
| --- | --- |
| Collapsed | 24 to 60 points. Set the thickness in **Settings → Notch**. |
| On a screen with a physical notch, with the collapsed status summary | The height of the notch |
| Expanded | Half the height of the panel's content, up to 96 points |

## Make your own pet

A custom pet is one JSON file in the same format as the built-in pets. Start from a copy of the Snow Sparrow, [`snowSparrow.json`](../../../Resources/Pets/snowSparrow.json).

1. Copy `snowSparrow.json` and give the copy any name, such as `my-sparrow.json`.
2. Change `id` to a value no other pet uses, such as `my-sparrow`. Change `name` to the name you want to see. If you keep the original `id`, the pet does not load.
3. Edit the pixels of each action in `motions`. See [Frame format](#frame-format).
4. In **Settings → Pet**, click the add button in the **Add a pet** row and choose the file, or drag the file onto that row. Boughmate checks the format, copies the file to `~/Library/Application Support/Boughmate/Pets/<id>.json`, and switches to the new pet.
5. After you change the JSON, add it again to replace the old copy. If the file does not follow the format, the same row says why.

You can also click **Open** in the **Pet Folder** row, put files there yourself, and click **Reload**. Add pets from other people in the same way.

### File structure

This is the Snow Sparrow without its frames:

```jsonc
{
  "version": 1,
  "id": "my-sparrow",
  "name": "My Sparrow",
  "size": 20,
  "motions": {
    "sleep": { "label": "Curled Up Asleep", "frames": [/* 4 frames */] },
    "walk": { "label": "Hop on Both Feet", "frames": [/* 4 frames */] },
    "run": { "label": "Fly", "frames": [/* 4 frames */] },
    "mail": { "label": "Carry Mail", "frames": [/* 4 frames */] },
    "poke": { "label": "Poke", "frameMilliseconds": 120, "frames": [/* 8 frames */] },
    "idle": { "label": "Look Around", "frames": [/* 16 frames */] },
    "cheer": { "label": "Flap for Joy", "frameMilliseconds": 120, "frames": [/* 10 frames */] }
  }
}
```

| Field | Required | Format |
| --- | --- | --- |
| `version` | Yes | `1` |
| `id` | Yes | A unique identifier of up to 64 letters, digits, hyphens, and underscores. It cannot match a built-in pet, such as `snowSparrow`, or another custom pet. |
| `name` | Yes | The name in the pet menu, up to 60 characters. |
| `size` | Yes | The side of the canvas, from 8 to 32. The Snow Sparrow uses `20`, which is 20 × 20 pixels. |
| `motions` | Yes | Must have `sleep`, `walk`, `run`, and `mail`. `idle`, `poke`, and `cheer` are [optional](#optional-actions). See [When each action appears](#when-each-action-appears). |
| `frames` | Yes | The frames of the action, 1 to 16, played in a loop. `poke` and `cheer` play once. |
| `label` | No | The action's name in Settings, up to 40 characters. Without it, Settings shows the default name. |
| `frameMilliseconds` | No | How long each frame stays, from 80 to 2000. The default is 320 for `sleep`, `idle`, and `walk`, 160 for `run` and `mail`, and 110 for `poke` and `cheer`. The Snow Sparrow uses 120 for `poke` and `cheer`. |
| `palette` | No | The colors, each with a one-letter key and a `#RRGGBB` value, such as `{"w": "#F4F7FD"}`. |
| `colors` | No | The action's frames in color, with the same count and size as `frames`. See [Color frames](#color-frames). |

### Optional actions

A pet loads without the optional actions and does something else instead. Pet files made before `idle` and `cheer` existed still work.

| Action | Without it |
| --- | --- |
| `idle` | The pet goes to sleep as soon as work ends. |
| `poke` | Nothing happens when you click the pet. |
| `cheer` | The pet does not cheer when a turn finishes. |

With **Reduce Motion** on, `idle` stops at its first frame. `poke` and `cheer` stop about two thirds of the way through, which is frame 7 of 10. Draw these frames so that each makes sense on its own.

### Frame format

A frame is an array of `size` strings, one for each row from top to bottom. Each string has exactly `size` characters. `#` is a white pixel and `.` is transparent.

This is the first `sleep` frame of the Snow Sparrow, curled up with its eyes closed. In the JSON, each row is a string such as `"........####........"`.

```text
....................
....................
....................
....................
....................
....................
....................
........####........
......########......
.....##########.....
....############....
....############....
...########...##....
...#########.######.
#######...#######...
.#######..#######...
..#######.#######...
.......########.....
....................
....................
```

Keep two things in mind as you draw:

- **Stay inside the original area.** All actions share one scale, which comes from the area that all frames cover together. If one action reaches further out, the pet becomes smaller in every action.
- **Keep the feet on the same row.** `cheer` and `poke` stand on the ground of `idle`, or of `walk` if there is no `idle`. A jump that goes too high is lowered to stay in the circle. Other actions are centered on their own.

### Color frames

A pet that has only `frames` is white. To color it, add `palette` and `colors`:

![One Snow Sparrow frame in three steps: frames draws a white shape, colors puts a color key in every pixel, and the result is the sparrow in color](../../images/pets/frames-and-colors-en.png)

1. In `palette`, give each color a one-letter key.
2. Copy `frames` to `colors`, and replace each `#` with a key. `.` is still transparent.
3. If you like, color the places that are empty in `frames`, such as the eyes.

The sparrow above uses these colors:

| Key | Color | Where |
| :---: | --- | --- |
| `w` | `#F4F7FD` | Body |
| `s` | `#BAC8DE` | Shadow under the belly |
| `g` | `#7E8EAC` | Wing |
| `d` | `#526080` | Dark part of the wing |
| `b` | `#F69E42` | Beak and feet |
| `p` | `#FFB0B2` | Cheeks |
| `o` | `#1E1C2C` | Eye |

For example, the row with the beak and the cheek is written like this in the two fields:

```jsonc
// One row of frames
"...###############.."
// The same row of colors
"...wwwwwwwwwwppbbb.."
```

Color frames are used next to the notch, in Settings, and in [Quest](quest.md). The circle on the left of the notch and animals that wait for approval still use the single-color `frames`.

### Files that do not load, and sharing

A file that does not follow the format is listed under **Files Not Loaded** in **Settings → Pet** with the reason, such as a repeated `id` or a wrong number of rows. Fix the file and click **Reload** in the **Pet Folder** row. A file can be up to 160 KB.

To share a pet, send its JSON file. If you delete the custom pet you are using and reload, Boughmate switches to a built-in pet for the time being.

### Built-in pets

Built-in pets are loaded from [`Resources/Pets/`](../../../Resources/Pets/) and use the same format as custom pets. To add or change one, add or edit a JSON file in that folder. The build and packaging scripts copy the whole folder.
