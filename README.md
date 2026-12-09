# MQ Cmd

A floating command box for MacroQuest with autocomplete. Start typing a command and it suggests
the rest: the command itself, the options its syntax allows next, and live values from the game
such as your other characters, nearby spawns, zones, memorized spells, clickies and Lua scripts.
Press Tab to take a suggestion and Enter to run the line. It learns which commands and arguments
you use most and puts them first.

## Installation

Copy the `mqcmd` folder into your MacroQuest `lua` folder, so that you have
`lua\mqcmd\init.lua`, then in game:

```
/lua run mqcmd
```

**Requires** MacroQuest. **Optional:** MQ2DanNet or EQBC (your characters' names), Magellan (zone
list), MQ2CustomBinds (ships with MacroQuest; used for the hotkey, see below).

**Coming from eq-autocomplete?** That was MQ Cmd's old name. Stop it (`/lua stop eq-autocomplete`)
on every character and start `mqcmd` instead. On its first start it moves over what your
characters learned, their settings and your key; `/mqcmd` replaces `/eqac`. Then delete the old
`lua\eq-autocomplete` folder.

## What it knows

- **Every publicly listed EverQuest and MacroQuest command**, from the RedGuides command docs,
  including the plugins documented there (MQ2Nav, MQ2DanNet, MQ2MoveUtils...), with their
  documented abbreviations (`/nav`, `/dex`, `/dgge`...). A plugin's commands show up if the
  plugin is loaded when the script starts (KissAssist's, RGMercs', GuildClicky's and Lootly's always do). A plugin loaded later shows
  up after the script is restarted.
- **Common commands for popular plugins and scripts.** I'm adding these over time. Already in:
  - the CWTN class plugins (`/shd`, `/shm`, `/brd`...), with the commands listed on each plugin's
    RedGuides page. Your own class's command comes first.
  - RGMercs (`/rgl`), with the commands it lists when you type `/rgl` in game (pull modes,
    assist and heal lists, chase and camp, pause...). Its settings (`/rgl set <setting>`) aren't
    listed.
  - GuildClicky (`/gc`, or `/guildclicky`), with every guild hall portal it knows (118 zones). Each
    one shows where it goes and the item to click, and matches on where it goes too: `/gc cabilis`
    offers `cabeast` and `cabwest`. All of them are offered, not only the portals in your guild hall.
  - Lootly (`/lootly`): on/off, sell and cleanup (with `dry`), raidloot, sort, reload, log levels,
    set (its delays), convert and ini. Its `/setitem` offers the preferences (`Keep`, `Sell`,
    `Destroy`, `Ignore`; `Keep|#` and `Class|#|WAR,BRD...` are shown in the syntax) and stays
    offered when Lootly has unloaded MQ2AutoLoot.
- **Your aliases** from MacroQuest.ini, read when the script starts. An alias that wraps another command, like
  `/cwtn = /dgge /docommand /$\{Me.Class.ShortName}`, completes like the command it runs.
- **What comes next:** after `/nav` it offers `spawn`, `target`, `loc`...; after `/hidecorpse`
  its options. The command's syntax is shown under the list.
- **Live values**, picked by what the command expects at that point:
  - your logged-in characters, group and raid members: `/tell`, `/dex`, `/invite`, `/assist`, `/bct`
  - spawns within 100 units, after your own characters: `/nav spawn`, `/target`
  - zone short names from Magellan's travel list (or every zone MacroQuest knows), matched on the
    long name too: `/travelto knowl` offers `poknowledge`
  - spells in your gems (`/cast`), clickies you carry (`/useitem`), combat abilities (`/disc`),
    buffs (`/removebuff`), abilities (`/doability`)
  - Lua scripts (`/lua run`), running scripts (`/lua stop`), macros (`/mac`), plugins (`/plugin`),
    DanNet groups (`/dgt`, `/dgae`)
- **Commands sent to other characters, and other nested commands:** after a DanNet broadcast
  (`/dex Name`, `/dge` and `/dgae` with or without a group, `/dgge`, `/dgza`...), EQBC's
  (`/bca //`, `/bct Name //`...), MQRemote's (`/rc group`, `/rc +self zone`...), and `/timed 10`,
  `/squelch`, `/noparse` and the like, the rest of the line completes exactly like the command on
  its own: `/dgae /nav spawn Alice`, `/dex Bob /rgl pullmode camp`. Completing a DanNet broadcast
  (`/dgae`, `/dgge`, `/dgza`...) leaves `/dgae /`, ready for the command it sends.
- **What you type:** every argument is remembered in its place, so the names and commands you use
  most rise to the top, and commands it doesn't know yet get suggestions too. Messages (the text
  of a `/tell`) are not remembered word by word.
- **Not your typos:** a word it only knows because you typed it shows up once you've used it
  twice. If it's one slip away from a word it does know there (`/tlel` for `/tell`, `spwan` for
  `spawn`: a letter extra, missing or wrong, or two swapped), it needs three uses. Words of three
  letters or fewer aren't checked for slips. Anything that still gets through has an **x** on its
  line in the list: click it to forget that word (a command is forgotten with what you typed after
  it). Up/Down still recalls your lines exactly as you sent them.

## Keys

| Key | What it does |
| --- | --- |
| Tab | Complete the word with the highlighted suggestion |
| Right arrow | The same, when the cursor is at the end of the line |
| Up / Down | Move through the suggestions. With none showing, step through lines you sent before |
| Enter | Run the line (a missing leading `/` is added). If you moved to a suggestion with Up/Down, it is taken first |
| Escape | Clear the line; press again to leave the box |

While you type, the box opens into a list: each suggestion with an icon for its kind (command,
character, group, spawn, zone, spell...) and a line describing it, and under them the command's
syntax and the keys. The highlighted suggestion also shows as grey text after the cursor, and
clicking a suggestion completes it. The x at the end of a line forgets a word it learned from you.
Drag the prompt icon at the left of the line to move the box, and its right edge to resize it.
Right-click the icon for options: keep focus after Enter, hide after sending (on to start with;
the key or `/mqcmd show` brings it back), show what was sent (on to start with: as the box hides,
the line you sent shows for a moment where it was), show syntax, lock position, number of rows,
move to the center, hide. The box first appears in the center of the screen, like a command
palette.

## Commands

| Command | |
| --- | --- |
| `/mqcmd` | Show or hide the box |
| `/mqcmd show` | Show it, ready to type on a fresh line starting with `/` |
| `/mqcmd hide` | Hide it |
| `/mqcmd key ctrl+/` | Change the key that opens the box ready to type (`\` to start with; any key combination). `/mqcmd key off` removes it; `/mqcmd key` says what is set |

`/lua stop mqcmd` closes it. What it learned is saved 5 seconds after the last line you
sent, so a line sent just before stopping may not be remembered.

You can camp and log in another character without restarting it: it saves when the character
leaves the world, hides the box at character select, and switches to the new character's learned
usage and settings when that one enters the world.

## Opening it with a key

The box starts with `\` as its key: the first time the script runs, `\` opens the box with `/`
already typed, unless another MacroQuest bind already uses `\` or MQ2CustomBinds isn't loaded
(then there is no key until you set one). `/mqcmd key ctrl+/` changes it to ctrl+/; any MacroQuest key combination works (`ctrl+/`,
`shift+enter`...). `/mqcmd key off` removes it, and it stays off. Each time the script starts,
the MacroQuest console says which key opens the box. If the script isn't running, the key starts
it. Plain `/` can't be used: EverQuest itself opens its chat line on `/`, and that isn't
one of its key settings.

The key is a MacroQuest key bind, so MacroQuest saves it for all your characters. A game window
that is already running gets it the next time the script starts there.

The key uses MQ2CustomBinds. It ships with MacroQuest and is loaded by default; if you have
unloaded it, the script loads it when it needs it with `noauto`, for that session only, so your
list of plugins loaded at start stays as you set it. In that case the key works while the script
runs, but can only start the script if MQ2CustomBinds is loaded when the game starts.

## Your data

Each character keeps its own: what it learned and your recent lines in
`learned_<server>_<name>.lua`, and the box's options in `settings_<server>_<name>.lua`, both in
`<MacroQuest>\config\mqcmd\` on your PC. Characters don't learn from each other, and you
can, say, lock the box on one and not on another. Nothing is sent anywhere. Delete a character's
files to start it over.

## Notes

- Spawn names with spaces are inserted in quotes.
- Bug reports, and commands it gets wrong or doesn't know, are welcome.
