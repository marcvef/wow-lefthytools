# LefthyTools

A collection of small interface tools for WoW: Forever, in one addon. Each tool is a
module you can switch on or off.

| Module | What it does |
|---|---|
| [Mirage](#mirage) | Fades the interface away when you're out of combat and not using it, like Dune: Awakening's Dynamic HUD. **Off by default**: switch it on on the overview page |
| [Misc Tweaks](#misc-tweaks) | Small fixes, each switchable: always-visible health/power values, combo points coloured by count and on your target's nameplate, who has aggro on enemy nameplates, movable bags, sorted bags with a controller, quest progress in party chat, markers for quests new in WoW: Forever, your quests on continent and world maps, a level-up window, an AFK screen, cinematic flights, flight points on zone maps, a warn list for players |
| [Beacon](#beacon) | Battle.net friends who also use LefthyTools see each other on the world map and minimap, with status and level-up messages, without needing a group |
| [Chronicle](#chronicle) | A journal for each character that writes itself: level-ups, deaths, dungeons, bosses, rares, loot, mounts and milestones, lots of statistics, and what your friends did, also while you weren't online, with all of you compared in graphs and leaderboards |
| [Bestiary](#bestiary) | What the mobs you kill drop: a window that follows your target with each drop, how many you got and its drop chance, from your own kills |
| [Echoes](#echoes) | Records where you go and what happens on the way, for a replay of the whole group on a map website. Records only; in game just a collector's window of what arrived |
| [Lodestar](#lodestar) | Quest chains for every zone: what's for your level, where quests start, where their objectives are and where to turn them in, the whole chain a quest is part of, your quest log sorted, the level and XP of a quest before you accept it, which quest an item in your bags is for, and how far your friends got |
| [WhyPoor?](#whypoor) | Ideas for making money with the character you play: what's worth doing at your level, class, professions and place (mobs to farm, herbs and ore, fishing, quests that pay, crafts, auction house deals), what your bags would fetch and when you'll afford your mount. Informational only |

## Settings

Type `/lefthy` (short: `/lt`), click LefthyTools in the minimap's addon compartment, or use the button
in **Options → AddOns → LefthyTools**. LefthyTools has its own settings window, with a search over all
settings; it also opens in a fight and in gamepad mode. A setting you changed has a gold dot and a
button that puts it back to its default; each module's page can be reset at its foot (it asks first).
Settings an update adds say **New** until you've opened their page. Settings are the same for all
your characters. The last page, **Commands**, lists every useful slash command by module (the
diagnostics too: Beacon's status, Echoes' pages, the Bestiary's log...): each button shows the
command and runs it; one that needs a name or an item ("...") opens the chat box with it.

- **LefthyTools** (overview): a switch for each module, **General** with *Combine minimap buttons*
  (on: one LefthyTools button on the minimap's edge, a click lists the modules' buttons with their
  names, right-click opens the settings; off: each module's button on the edge as before), and an
  **Info** section with your version, whether a newer one is out, and LefthyTools errors. LefthyTools can't go online
  itself, so it knows about updates from Battle.net friends who run it (Beacon).
- One page per module below it, e.g. **LefthyTools → Mirage**.

```
/lefthy                            open settings
/lefthy modules                    list modules and whether they're on
/lefthy enable | disable <module>  switch a module, e.g. /lefthy disable mirage
/lefthy <module> ...               module commands, e.g. /lefthy mirage status
/lefthy errors [clear]             LefthyTools' own errors, ready to copy
/lefthy perf [seconds]             the game stutters? measures what slows it (10 s), a log to copy or send
/lefthy news                       what's new (also opens by itself once after an update)
```

**If something breaks:** LefthyTools keeps its own Lua errors, also across sessions and with
Blizzard's error display off, and says so once in chat. Type `/lefthy errors`, click into the
text, press Ctrl+A and Ctrl+C, and send it to whoever gave you LefthyTools.

**If the game stutters:** type `/lefthy perf` while it happens and carry on for 10 seconds. A window
then shows what took the time: frames, every addon's share (the game's own profiler), memory,
events and what LefthyTools was doing. Send it with its button (friends who collect reports get
it) or copy it the same way.

Key bindings are under Options → Keybindings → AddOns → LefthyTools.

**Language:** the settings pages and Beacon's tooltips follow the game client's language. They're
available in English and German (German on a `deDE` client). Chat commands and chat messages stay
English, except what others see or what's meant for everyone: the quest announcements your party
reads and the default level-up message.

## Install and update (Windows)

1. Download [Update-LefthyTools.cmd](https://github.com/marcvef/wow-lefthytools/raw/main/Update-LefthyTools.cmd)
   (if the browser shows the text instead: right-click the link → *Save link as*) and keep it,
   e.g. on your desktop. It's the whole installer in one file, so you can pass it on to
   friends as it is.
2. Double-click it. It finds your WoW: Forever folder (and keeps using it while the game is
   there), downloads the latest LefthyTools from this page, installs it and checks every installed
   file against the download. While both the release and the beta are installed, it installs
   into both, so one update keeps both current. If Windows asks whether to run it, choose *Run*
   (or *More info* → *Run anyway*). If it can't find the game (it doesn't search network drives),
   it asks for your `World of Warcraft` folder once. If it finds the same one (release or beta)
   in more than one place, it uses the one you played most recently and lists the others.
3. In game, type `/reload`. If the installer says to restart the game (the update adds files or
   saved data), do that instead.
   `/lefthy version` should then show the version the installer printed.

To **update**, double-click it again: it installs the latest version, or tells you that you
already have it. Your settings are kept. The file updates itself too: when there's a newer
installer, it uses that one and replaces itself with it, so the copy you have (and pass on) never
goes out of date. (Copies from before mid-October 2026 can't do that yet: get the file once more.) `/lefthy version` shows what you're running, and Beacon
tells you when a friend has a newer one.

Without the file, the same in PowerShell:

```powershell
irm https://raw.githubusercontent.com/marcvef/wow-lefthytools/main/install.ps1 | iex
```

**Versions** look like `0.4.0` (a release) or `0.4.0-3-g1a2b3c4`: three changes after 0.4.0,
at commit `1a2b3c4`.

**From the beta to the release.** WoW: Forever's release gets a folder of its own, and LefthyTools
starts fresh there. Even if you copy the beta's `WTF` folder over, LefthyTools resets its own saved
data once (its settings, the Chronicle journal and the Bestiary; nothing else of the game's) and
says so in chat. Your data on the beta stays as it is.

### From a clone of this repo

```powershell
.\install.ps1            # install this checkout (version stamped from git)
.\install.ps1 -Link      # dev mode: junction to this folder, so edits only need /reload
.\install.ps1 -Download  # install the latest version from GitHub instead
.\install.ps1 -GameDir "D:\...\World of Warcraft"   # if it isn't found (...\_forever_: only that folder)
```

The installer also installs `LefthyTools_DropData` next to it (the Bestiary's drop database, also
mobs' health for the fight stream, an add-on of its own), `LefthyTools_QuestData` (Lodestar's quest
chains, another one), `LefthyTools_MoneyData` (WhyPoor?'s money data, a third) and removes the old standalone `Mirage`
addon, which is now part of LefthyTools. How it works inside (for developers): see
[docs/](docs/architecture.md).

## Known limitations (Forever beta)

- **Closing Blizzard's Options can freeze the game in gamepad mode** after changing one of its settings.
  LefthyTools' own settings window isn't part of that.

---

## Misc Tweaks

Small annoyances fixed. Each tweak has its own checkbox under **Options → AddOns →
LefthyTools → Misc Tweaks**, and all but Retail unit frames and Hide the experience bar are on by default.

| Tweak | What it does | Command |
|---|---|---|
| Always show health & power values | Health and power bars show `current / max` all the time, not only on mouseover. This applies to every unit frame (player, target, focus, pet, party). It's the same as Blizzard's Options → Interface → Status Text set to Numeric. Switching it off restores your previous Status Text setting. | `/lefthy tweaks statustext on\|off` |
| Hide the experience bar (off by default) | Keeps the experience and reputation bars hidden all the time, also while you play. | `/lefthy tweaks xpbar on\|off` |
| Retail unit frames (off by default) | Since its latest patch Forever draws the player, target, focus, party and pet frames in a classic style. This brings back retail's: their art, bars and layout (the game still has them). Bars that Forever moves in combat follow when it ends. Switching it off takes a /reload. | `/lefthy tweaks retailframes on\|off` |
| Colour combo points by count | The combo points on Forever's personal resource display change colour with their number: green with one, through yellow and orange, to red at full. Off: Blizzard's red. | `/lefthy tweaks combocolors on\|off` |
| Combo points on your target | Small dots in the middle of your target's health bar, one for each combo point you can have: lit ones in the colour of your points, the rest dark, each on a dark ring so it reads on a red bar. They take no room of their own, so nothing else on the nameplate moves. A slider sets their size; **Try it** (`/lefthy tweaks combopos`) shows them on a stand-in nameplate, counting up, no mob needed. | `/lefthy tweaks combo on\|off` |
| Who has aggro, on enemy nameplates | In a group, the left end of each enemy's health bar says who it's attacking: **>YOU<** when it's you, else the first three letters of their name in the colour of their role: tank blue, healer green, damage red (white when the group has no roles; a pet tan, someone outside the group grey). Small, outlined with a shadow, so the colour is what you see first. It follows the mob's target and threat: a mob casting at the healer while you tank it still says >YOU<. Roles come from the dungeon finder or a role check; in a group you made yourself, the leader starts one with **Start a role check** (`/lefthy tweaks rolecheck`) and everyone picks in Blizzard's window, with or without LefthyTools. Bear Form and Righteous Fury count as tank, and so does your own Defensive Stance. **Try it** (`/lefthy tweaks aggrotest`) shows examples on the enemy nameplates you see. Beacon's fight stream shows the same tags on the mobs in its battle row (also with this off). | `/lefthy tweaks aggro on\|off` |
| Controller button symbols | Show Xbox or PlayStation symbols for your controller's buttons, whichever you prefer, after a `/reload`. The buttons stay the same. `/lefthy tweaks padsymbols xbox`, `playstation` or `default` |
| Clean-up button on the bags | Forever's latest patch removed the bags' clean-up button with mouse and keyboard. This puts it back, at the left of the bags' search box. With a controller it's in the bag menu instead. | `/lefthy tweaks bagsort on\|off` |
| Sorted bags with a controller | In gamepad mode Blizzard's bag lists each bag's button and then its slots, bag after bag. This puts the bag buttons in a row at the top (they still open each bag's menu) and your items below in sections with a small header: gear, consumables, ammo, trade goods, quest items, other, junk and the free slots, each sorted by quality, item level and name. Each item is one button with all of it (ten stacks of Linen Cloth: one button saying 200; *Sorted bags: stacks combined*, on by default): selling, banking and trading still take one stack at a time, and its tooltip says how many stacks. To pick or split one stack, untick *Combine stacks* at the top right of the bag (mouse and keyboard; with a controller the setting). Ammo has its own section with one button for your quiver's or ammo pouch's free slots. With mouse and keyboard the reagent bag's items are in the sections whenever its window is open (open all bags, or at a vendor, the bank, the mailbox or the auction house); closing only the sorted bag leaves that window open, as Blizzard's bags do. The selected item's tooltip (and the comparison, with *Compare items* on in the bag menu) shows beside the bags instead of over them. In a fight the bag stays as it is and is sorted again when the fight ends. With mouse and keyboard nothing changes. Off: Blizzard's layout, from the next time the bags open. | `/lefthy tweaks padbags on\|off` |
| Mark quests that are new in WoW: Forever | Forever adds over a thousand quests to the Classic world, plus quests from Classic's later seasons (Season of Discovery and the like) that original Classic never had. They get a **NEW** right after their name in the quest log (hover the quest to see which kind it is), in the quest details and in the quest window when you accept or turn one in. The lists come from the game's own quest tables (about 1,800 new in Forever and 1,050 from the later seasons). | `/lefthy tweaks newquests on\|off` |
| Quests on continent and world maps | Blizzard's map shows your quests only on zone maps. This shows them on continent maps and the world map too: Blizzard's quest icon where to go (hover it for the objectives) and the area where the mobs and items are. Choose what each zoom level shows: *On continent maps* and *On the world map*: nothing, icons, areas, or both (the default). With icons only, hovering one shows its area. *Click an icon to select its quest* (on): as on zone maps, a click selects the quest (waypoint arrow and its area; tracked if it wasn't), a second click unselects it, Shift-click stops tracking it; off, a click zooms into the zone (with a controller the button always does). *Quest areas on zone maps*: the selected quest's area (Blizzard's) or every quest's, like Questie. The map's own filter for quest objectives hides them too. | `/lefthy tweaks questmap on\|off` |
| Movable bags | Drag a bag by its title bar or any empty spot. It reopens where you left it. A plain click on the title still opens the bag menu. | `/lefthy tweaks bags on\|off` |
| Announce quest progress in party chat | Like Questie: when you finish a quest objective, your character posts it in party chat, e.g. `[Kobold Camp Cleanup]: 10/10 Kobold Vermin slain`. When that completes the whole quest, you get one `[Quest]: quest complete!` line instead. Posts in party chat (instance chat in dungeon groups), never solo or in raids. Quests already done when accepted stay quiet. | `/lefthy tweaks quests on\|off` |
| Level-up window | Like the level-up screens of old RPGs: a moment after you level up, a window shows your portrait and the new level, what each stat gained (counting up from the old value: health, mana, Strength to Spirit), the spells your class trainer now has for you (new ones and higher ranks, no talents; hover one for its tooltip), a new talent row (at 10 the first row of every tree, then every 5 levels the next row of the tree you put the most points in), talent points, a class quest that opens at this level (Voidwalker, Bear Form, the shaman totems, ...), new dungeons, how long the last level took (with Chronicle on) and your Beacon friends' levels. It waits until a fight is over and Blizzard's level-up banner is gone, and closes by itself (not while the mouse is on it), with Escape or its X. The pin (or moving it) keeps it open; pinned, it steps aside during a fight and comes back after. The arrows next to the level show what other levels bring. To see it again: **`/levelup`** (or the settings' *Preview* button) shows it for your current level. | `/levelup`, `/lefthy tweaks levelup on\|off` |
| AFK screen | While you're AFK, the interface disappears, the camera slowly circles your character (*Circle the camera*, on), and a panel shows your character, how long you've been away, the time, your level progress, whispers and friends' news since then (level-ups, deaths, items they show or offer, LTC and announcements), your session (with Chronicle on) and your Beacon friends: where they are, what they're doing and which quest they're on. Moving, combat, a ready check or invite, opening a window, or a click brings everything back. Works without Mirage. | `/lefthy tweaks afk on\|off` |
| Cinematic flights | On a flight path the interface fades out, black bars slide in like in a film, and a title card names your destination and every zone you fly into, with its level range and the friends who are there. The bars show what your Beacon friends are doing, three lines each: their level and where they are, their quest, whom they're fighting (*Friends in the top bar*, on); three in the top bar and three more in the bottom one. The bottom bar shows the time left to landing (from the game's own flight path data, and exact once you've flown a route), and whispers, party chat and items your Beacon friends show (and who won an offer) appear as subtitles: hover an item for its tooltip, click it to open it (the film pauses until you close it). You can still move the camera; opening a window, typing in chat or a friend's offer waiting for your Need or Pass pauses it until you're done. Landing brings everything back. *What a flight hides*: everything (the default), or only the elements you tick (action bars, unit frames, minimap, chat, ...: the same list as Mirage's), so you can keep, say, chat and the minimap; works with Mirage on or off. | `/lefthy tweaks flights on\|off` |
| Flight points on zone maps | Your faction's flight points (and the ones both factions use) show on zone maps as a flight master icon: plain if you have it, on a gold glow if you haven't discovered it yet, faded while that isn't known yet; hover one for its name. LefthyTools learns which ones you have when you talk to any flight master (both continents at once when the game's own data matches what the flight master shows). `/lefthy tweaks flightinfo` says what it knows for the open map. | `/lefthy tweaks flightpoints on\|off` |
| Warn list | Put players on a list: a chat warning when one of them joins your group (once for each group) and a note in their tooltip. The list belongs to your account (all your characters use it) and is never shared with anyone. **Add** the player you target (`/lefthy tweaks warn [note]`), a name (`warnadd Name [note]`, or the window's name and note fields) or someone from your group, in the list's window (settings button, `/lefthy tweaks warnlist` or an optional minimap button), where each entry has a **Remove** button. | `/lefthy tweaks warnings on\|off` |

```
/lefthy tweaks             open the Misc Tweaks settings
/lefthy tweaks status      list tweaks and whether they're active
/lefthy tweaks resetbags   move all bags back to Blizzard's spot
```

The commands work in controller mode too.

---

## Beacon

Your Battle.net friends who also run LefthyTools show up as dots on your world map and
minimap, and you on theirs, without being in a group.

- **Dots** are in the friend's class colour. A **skull** means they're dead (faded: a
  ghost on the way back), a **red pulsing ring** means they're in combat, and a **number**
  how many enemies are on them (counted from the nameplates they see). Friends on the same
  spot move slightly apart so every dot shows, and hovering one shows all of them (with a controller,
  the map's cursor on a dot does too). On the minimap
  the dots glide smoothly; friends out of range wait faded at the edge, so you see which
  way they are.
- **Hover a dot** for name (with AFK/DND), BattleTag, level and progress on it ("Level 20
  (64%)"), their health as their LefthyTools estimates it ("~80% health"), zone and subzone, who
  they're fighting, the quest they're tracking with their progress (and whether you have it
  too), and how far away they are and in which direction ("240 yd north-east").
- **Death alerts:** a chat line when a friend dies, with where and what they were fighting
  ("Anna died in Duskwood - Raven Hill, fighting Stitches.").
- **Show an item:** **Ctrl+right-click** any item (bags, bank, character, loot, chat links) and
  your friends see "Anna shares [item]" at the top of the screen with the whisper sound (hover it
  for the item's tooltip), plus a clickable link in chat.
- **Offer an item:** **Ctrl+Shift+right-click** an item you can trade (not soulbound), and they
  get **Need** and **Pass** buttons under it. One Need gets it; several Needs are rolled out, with a drumroll, whirling
  numbers and the winner popping up in gold letters with a fanfare. Until you trade or mail it
  to the winner, the item is reserved for them: its tooltip says "Won by Anna: still to hand
  over", its bag slot has an orange border, a vendor asks before selling it, a trade with them
  reminds you in chat, and attaching it to a mail fills in their name (`/lefthy beacon handover`
  lists what you still owe). Given to someone else instead, it's no longer reserved. (For gear, Ctrl+click also opens the
  game's preview, as always.)
- **Without a click:** `/lefthy beacon show` or `/lefthy beacon offer`, then Shift-click the
  item into the chat box, for when a click doesn't reach it (some bag addons, gamepad). If an
  item can't be shared, chat always says why.
- **LTC (LefthyTools chat):** `/ltc <text>` (or `/l`), like `/g` or `/p`: a chat line for all your friends with
  LefthyTools, shown in their chat windows as `[LTC] [Anna]: text`, with a soft tick (can be
  switched off). Links work and can be clicked: items, map pins, professions, spells, quests,
  achievements and the like. The chat box stays on it ("LTC:") until you switch with
  `/s`, `/g`, `/p`, ...
  - **Missed lines:** if you were offline, you get the LTC lines of the last 24 hours when you come
    online, marked as missed with their time, from whichever friend was there, in the order they
    were written (they're collected for a moment first, about 20 seconds after logging in).
  - **Mentions:** a line with your character's name or your BattleTag's name stands out, flashes the
    game's taskbar icon and LTC's tab, and plays LTC's sound.
  - **Who's in:** `/ltc who <text>` (`/ltc who Deadmines`) asks everyone; they click **I'm in** or
    **Not now**, you see the tally under your line, and **Invite all** invites those who are in.
    Friends need this version or newer for these; older ones just see the line.
- **Announcements:** `/la <text>` (or `/lefthy announce <text>`) puts the line in the middle of their screens,
  where shared items show, with the whisper sound (and in their chat). On a cinematic flight
  both come as subtitles.
- **Invites:** **Shift+left click** a friend's dot on the world map to invite them to your group.
- **LTC in its own tab:** right-click a chat tab, **Settings**, and tick **LTC** at the top of the Chat page.
  Its colour and sound are in Beacon's settings. `/l` works from any tab.
- **Map pings:** **Alt+click** on the world map shows your friends a spot ("meet here"): a
  rippling marker on their world map and minimap for a minute, a chat line and a ping sound.
  The chat line has a map pin: click it and your waypoint arrow points there.
  `/lefthy beacon ping` pings where you stand. A ping goes away after a minute; **Alt+click
  your own marker** (or `/lefthy beacon ping clear`) takes it back sooner, for everyone.
- **Fight stream:** watch a friend's fight live, in a small window: them in the middle on the
  map of the place, the mobs around them (how far, which way, who attacks them, who casts), their
  group (exactly where they are, blue ring) and other players with a nameplate (white ring friendly,
  red enemy), what they're casting, their mana or rage. **Click a friend's dot on the world map** (again to close),
  or `/lefthy stream watch <name>`, or click the **spyglass on the minimap**: it lists the friends
  who share their fights, pick one. On a cinematic flight one friend's fight opens by itself (the
  one fighting), and the top bar has a Watch button next to each friend. Drag the window's corner
  to resize it. While friends watch you, a tiny red dot with their number sits right of the
  calendar button at the minimap. `/lefthy stream me` shows what they see; the game tells addons
  only how far a mob is, so the directions are learned as you move and turn (faint dots are still
  unsure). Under the map, **the battle row**: their model and the mobs they fight, and the fight
  played on them, Pokémon style: they cast or step up and strike, the mob flinches and its health
  goes down (a kind's health comes from the Bestiary's classic database, elites too, until two of
  your kills have measured it on Forever); mobs lunge at them, they flinch, the dead fall; spells glow in their school's colour as they fly
  and hit (fire orange, frost blue, shadow purple, ...), and a mob they polymorph turns into a sheep
  (or pig, turtle, cow) until it's hit. In a group, a tiny tag on each mob says who has
  its aggro, like on the nameplates: **>YOU<** in your own stream, else the first three letters of
  the name in the colour of their role (a friend on an older LefthyTools doesn't send it: there a
  mob attacking them shows their name in white). It's an approximation from what the game tells
  addons. Hover a mob in the row for your own Bestiary card: your kills and its three likeliest
  drops (not killed yet: what the drop database says, greyed). Loot floats up from them; a rare
  find (below 2% where it most likely came from, by the Bestiary's drop database or your own
  kills) says its drop chance in gold, e.g. "Cutthroat's Pants, 0.4%". After a fight, one line
  sums it up for a few seconds at the bottom: how long it took, the kills, the XP and the lowest
  health (or that they died). A friend near you in your group looks like themselves; one elsewhere
  is their class's emblem, "out of reach" under it (the game shows no player as they look from
  afar), with their party frame portrait on top as a bobblehead if they're in your group.
- **Level-ups:** when you level up, your friends get your own message in big letters
  with a sound, e.g. `{name} hit {level}, drinks on me!`. Leave it empty and they see
  "Anna reached level 21!" in their own language.
- **Error reports:** whoever looks after LefthyTools switches on *Collect my friends' error
  reports*. Then LefthyTools errors on their friends' computers reach them by themselves (each
  error once per session; a chat line says where it went), and anyone can write one:
  `/lefthy report <what happened>` adds the LefthyTools and WoW build, language, faction
  and the last links clicked. Reports wait until a collector is online; `/lefthy reports` shows
  the collected ones, ready to copy. A friend on an older build who reports an error that's
  already fixed gets one line in their chat (at most once a day per error): update with
  `Update-LefthyTools.cmd` and restart the game.
- **No server needed:** everything goes through the game's own Battle.net addon
  messages. Each player's LefthyTools sends their own position and status to friends
  who have the addon.
- **Light on the connection:** your position is only sent when you move (every 3 s
  by default) or your status changes. Standing still sends one tiny message every
  20 seconds. All messages go through a rate limit.
- **Who sees you:** only Battle.net friends who also run LefthyTools 0.3.0 or newer
  with Beacon on. Friends without the addon never get more than a short hello.
- **Friends in your group** keep their dot, with a **blue ring**, right on top of the game's
  own group dot, and the tooltip says "In your group" (switch this off to see only the
  game's dot).
- **Not shown:**
  - anyone in a dungeon or raid (the game hides positions there),
  - friends on another continent than the map you're looking at,
  - exact health: the game keeps health hidden from addons in Forever, and how much a hit takes
    too, so the health you see is an estimate: from how many hits and heals their game reports, set
    right after each fight from the damage meter (it can stay switched off). It's rough at first
    and gets better as they fight.

| Setting | Default | Command |
|---|---|---|
| Share my position | on | |
| Share the quest I'm tracking | on | |
| Update interval (while moving) | 3 s | `/lefthy beacon interval <1-10>` |
| Show friends on the world map | on | |
| Show friends on the minimap | on | |
| Keep far-away friends at the minimap edge | on | |
| Show friends in my group too | on | |
| Tell me when a friend dies | on | |
| Show items to friends (Ctrl+right-click) | on | |
| LTC (LefthyTools chat) | on | `/ltc <text>` (or `/l`), `/ltc who <text>` |
| Soft sound for LTC | on | |
| Mentions in LTC | on | |
| LTC lines you missed | on | |
| Announcements | on | `/la <text>`, `/lefthy announce <text>` |
| Map pings (Alt+click on the world map) | on | `/lefthy beacon ping` |
| Tell my friends when I level up | on | |
| Level-up message (`{name}` and `{level}` are filled in) | empty: default text | `/lefthy beacon ding <text>`, `ding reset` |
| Test your message: **Preview** | | `/lefthy beacon ding test` |
| Show my friends' level-ups | on | |
| Play a sound | on | |
| Level-up sound: boss defeated fanfare, world quest complete, legendary loot, epic loot, scenario complete or a gentle chime. Picking one plays it | boss defeated fanfare | `/lefthy beacon sound [<number>]` |
| Send my LefthyTools errors to friends who collect them | on | `/lefthy report <what happened>` |
| Collect my friends' error reports | off | `/lefthy reports` |
| Friends can watch my fights | on | `/lefthy stream me` (what they see) |
| Show when friends watch me | on | |
| Friends' fights on flights | on | |
| Click a friend on the world map to watch | on | `/lefthy stream watch <name>`, `stop [<name>]` |
| Minimap button for fight streams (drag it along the edge) | on | |
| Stream window: **Preview** | | `/lefthy stream preview` |

`/lefthy beacon status` lists friends with LefthyTools online, their LefthyTools version,
when their last position arrived, and how many messages were sent and received per minute.
**Update notice:** if a friend runs a newer LefthyTools than you, you're told once per login,
with how to update, whether a `/reload` is enough or the game needs a restart, and what's
coming: one line per change (the newest eight). This needs both of you on 0.5.0 or newer.
Friends on a much older LefthyTools (before 0.3.0) can't see you at all
and are listed with a hint to update. Switching Beacon off on the overview page stops
everything and removes your dot from your friends' maps.

---

## Chronicle

A journal for each of your characters that writes itself. Open it with the **book button on the
minimap** (drag it along the edge; right-click for the settings; `/chronicle minimap` hides it),
`/chronicle`, the button on its settings page, or a key binding (*Chronicle: open or close the
journal*).

**Characters and accounts are kept apart.** Every character shows up once, by the name the game
shows (with its surname), and an account goes by your BattleTag ("You") or a friend's. Your
Timeline, Statistics and Graphs, and a friend's graphs, are the account's: all its characters added
up (only a character's level, how long its levels took and the session you're playing now stay per
character). Compare, the leaderboards and the friends lists go by character, with the BattleTag
beside it. A friend's character whose surname hasn't reached you yet (their journal came from an
older LefthyTools) shows its first name with a grey **?**. The surname comes as soon as they play
that character while you, or another friend with an up-to-date LefthyTools, are online (whatever
version they have), or once they play it with an up-to-date LefthyTools.

- **Timeline**, newest first, by day, all your characters in one (each line says whose):
  level-ups (and how long each level took), deaths (where, and what killed you), zones
  discovered, first visits to dungeons, bosses defeated, rare elites killed, blue and better
  loot, new mounts, pets and toys, achievements, professions learned and their milestones, and
  milestones for quests (10, 25, 50, 100, ...) and gold (1, 10, 50, 100, ...).
- **Statistics:** this session, your characters and their levels, then all of them together:
  time played, days played, sessions, fastest and average level, quests (and how many were new in
  WoW: Forever), experience, zones discovered and your favourite zone, dungeon runs, killing blows,
  rare elites, bosses, deaths and your deadliest foe, distance on foot, riding, swimming and on
  flight paths, jumps, gold now, earned, spent and the most you ever had, loot by quality, mounts,
  pets, toys and achievements, and the **Martin tracker**: how long you've been AFK, its share of
  your play time, how often and the longest stretch, with a verdict from "Always there" to
  "Practically Martin".
- **Graphs:** the last 14 days (time played, XP, quests, kills or time AFK per day), this
  session's XP curve with XP per hour, how long each level of the character you play took (green
  fast, red slow), your favourite zones and deadliest foes, how you travel, and your loot by
  quality. Hover a bar for its value. Pick one of your **friends** in the dropdown at the top (one
  entry per friend, by BattleTag, with their characters): their last 14 days, their week in
  numbers, you and them side by side (this week and all time), and their latest news, also for
  the time you weren't online.
- **Compare:** every character, yours and your friends', in every graph, on one page: level, time
  played, XP, quests, killing blows, deaths, gold, distance, bosses and rares, time AFK and jumps,
  over the last 7, 14 or 30 days, a line per character in its class colour (hover a day for
  everyone's value; click a name in the legend to hide or show it). Plus a **leaderboard** over the same days (top three in nine
  categories, with the Martin award), a **hall of fame** of lifetime numbers (click a column to
  sort) and **records** (fastest level, longest session, most gold, everyone's nemesis). **Share**
  posts a ranking in LTC.
- **Friends:** who's online, **who isn't** (a row per character, its BattleTag beside it: its
  level, when it was last played, its week, its latest highlight; a friend who's online isn't
  listed again with their other characters), and on **News** what everybody did, one line per
  event: level-ups, deaths, bosses, rares, first dungeon visits, epic loot, mounts, achievements
  and milestones. A blue number on the tab (and a blue dot on the book) says what's new. Each kind
  of news keeps a share of its own, so a busy quest day doesn't push out a boss kill.
- **Also when they're offline:** friends' clients pass each other's journals on, so whoever is
  online brings you the news and graphs of those who aren't, and yours reach them the same way.
  Only to people who have that player as a Battle.net friend too (journals go by a hash of the
  BattleTag; the BattleTag itself never leaves your client). Up to 30 characters per friend are
  kept, the ones they played most recently. Needs Beacon.
- **Professions:** every friend's professions and known recipes in one place, also while they're
  offline (profession links don't open across realms). Pick a profession on top and a person on the
  left, ordered by skill, or Everyone. The recipes are sorted by slot and item level. Hover one for
  the item, what it would change against what you wear, what it needs against your bags and who else
  knows it; click to keep it there. A recipe you know opens in your own profession window with a
  button. **Search
  everyone** finds who can craft something in any profession, and a character or BattleTag name finds that
  person and lights up their professions. Lists update by themselves. Friends
  appear once they've updated and logged in.
- **Who can craft it:** an item's tooltip (bags, vendors, the auction house, quest rewards, chat
  links) says who of your characters and friends knows a recipe for it, with their profession and
  skill, best first: "Craftable by: Anna (Tailoring 152), ... +2 more". Hold Shift for the recipe's
  reagents.
- **Mail recipients:** type the first letters of a name in the mail's To box and the name of a
  character from your journal (yours or a friend's) is filled in; Tab or Enter keeps it.
- **Crafting margins** are WhyPoor?'s **Crafting** tab now (see WhyPoor?); `/chronicle margins` opens it.
- **While you were away:** a minute after you log in, a chat line per friend with what they did
  since you last played. Once a week, **last week's leaderboard** in chat.
- `/chronicle session` prints this session in one line; the AFK screen shows it too.
- **Stupid deaths:** a death that was your own doing is named in the timeline: a fall, lava, slime, fire, drowning, fatigue, your own spell, trap or explosive, Shadow Word: Death's backlash, or dying AFK. `/chronicle dumb` ranks this week's among you and your friends (`dumb last`, `dumb share` to LTC), and the weekly recap names the stupidest. Your pet, a mob pulled by accident or a guard can't be told apart: the game hides the combat log from addons.

Everything counts from when Chronicle first saw a character. It's recorded in the background
once a second, so it costs nothing you'd notice.

| Setting | Default |
|---|---|
| Share highlights with friends (and your days, for their graphs) | on |
| Share all my characters | on |
| Share my professions and recipes | on |
| Pass on friends' journals | on |
| Show friends' highlights in chat | on |
| While you were away | on |
| Weekly recap | on |
| Who can craft it, in item tooltips | on |

---

## Bestiary

What the mobs you kill drop. Right-click the loot bag on the minimap's edge (or type `/bestiary`) for a
small window that follows your target: its portrait, name and level (the levels you've seen of its
kind, "Level 9–10"), how many of it you killed and the coin each brought, and every item it
dropped: the icon, how many you got in its corner and the drop chance under it. Hover a drop for the item's tooltip with the numbers, Shift-click to
link it. The window stays open (Escape doesn't close it) and keeps the last mob when you clear
your target.

So the chances hold, only your own kills count (not in a group, where the loot is shared, nor a
mob someone else tagged first), and only once their corpse is looted or the game says it's empty. Pickpocketing, fishing, herbs, ore
and chests don't count as a mob's drops; **skinning** is kept apart, per skinning, and marked with
Skinning's pelt icon. All your characters add to the same database; it stays on your computer.

**The ledger** (the book in the window, a click on the minimap button, or `/bestiary ledger`)
lists every mob you've killed: kills, levels, its best drops at a glance, sortable. Pick one for
its turning model, kills, coin each and in all, first and last kill, and all its drops. The search
finds mobs and items with just some of their letters in order ("dfbnd" for Defias Bandit, "milk"
for every mob that dropped Ice Cold Milk) and picks the best match; click any other result to look
at it instead. At the top: everything in all, the coin per kill over all your kills, and your
rarest find.

**XP, time and worth per kill.** Each of your kills also notes the XP it gave and how long it took
(from the start of the fight, or from your last kill in it), and a kill's worth is its coin plus
what its drops sell for at a vendor. The window shows it in a small line under the portrait ("Per
kill: worth ~45s · 85 XP · 14 s"; hover it for more); the ledger adds the XP per hour of fighting
and sorts by worth, XP per kill or XP per hour, to see where farming pays and to compare leveling
spots. XP per kill depends on your level, so it's kept for your current level and starts again at
the next.

**Where you killed them.** The ledger also shows, beside a mob's details, a map of the zone where
you killed most of them with a dot for each kill (the last 50, not in dungeons); killed in more
than one zone, pick another from the dropdown above the map. The map shows as much of the zone as
you've explored, like your world map.

**Item tooltips** (anywhere: bags, chat links) list the three mobs an item comes from likeliest,
with the chance and how many kills that's from; a pelt marks skinning.

**Compared with a drop database.** Beside your own numbers, the Bestiary shows what a classic
world database ([CMaNGOS Classic DB](https://github.com/cmangos/classic-db)) says a mob drops. It
comes as an add-on of its own, `LefthyTools_DropData`, and loads only when first needed. Each of
your drops shows the database's chance next to yours, or that it doesn't list it. The ledger shows
how much of each mob's loot you've found, and a *Not seen yet* section for the mob you pick: what
you haven't had yet, faded; hovering one shows how many you'd have expected in your kills by now.
The window can show that too, under your drops, and the (still small) card beside the mouse can
show what a mob you haven't killed can drop (two settings, both off). Quest items
(they drop only while you're on the quest) are marked with a `!`. WoW: Forever is classic content
but may differ, so your own numbers are never mixed with the database's. Beacon's fight stream
takes mobs' health from it too. `/bestiary data` says whether the database is there.

**Quest drops.** While one of your quests wants an item a mob can drop (in your loot or the drop
database), the window says so under the mob: "Gnoll Paw: 3/8, 40% each, about 12 more kills". The
card beside the mouse gets one more small line for it, also over a mob you haven't killed yet.

**Wish list.** Alt-click a drop in the window or the ledger (or `/bestiary wish <item link or ID>`)
to pin an item you're after. It gets a small star wherever it shows, the card puts it first on any
mob that drops it, and the ledger shows your wishes as a strip at the top: hover one for where it
drops and how many kills since you pinned it, click to search for it. When it finally drops, one
quiet chat line says after how many kills (and how many you'd have expected), and it comes off the
list. `/bestiary wishes` lists them.

Minimap button: click for the ledger, right-click for the small window, **Shift-click** to switch
the drops next to the mouse on or off, Ctrl-click for the settings. `/bestiary log` shows what was
made of your last loot windows (to see why something wasn't counted).

| Setting | Default |
|---|---|
| Minimap button | on |
| Drops next to the mouse (an enemy you've killed before: its likeliest drops beside the mouse) | off |
| Hidden in combat (the drops next to the mouse) | on |
| Drop chances in item tooltips | on |
| Grey items | on |
| Compare with a drop database | on |
| Not seen yet in the window (the database's drops you haven't had, under yours) | off |
| Mobs not killed yet beside the mouse (what the database says they can drop) | off |

## Echoes

Records your journey for a replay outside the game: a website that shows the world map with every
friend's character as a dot moving along the way they went, on one shared clock, with what
happened where. Echoes only records; nothing of it shows in game (only the collector's window,
below).

**What it records:** your path (on foot, mounted, swimming, on a flight path, on a boat, as a
ghost), hearthstones, portals and summons, zones, level-ups, quests accepted, handed in and
abandoned, deaths and what killed you, every kill, loot of green quality and better, your group
(LefthyTools friends by name, anyone else only counted), XP and rested XP, gear changes, AFK,
reputation, herbs, ore, skinning and fishing, PvP and battlegrounds, dungeons and their bosses, and
new mounts, pets, toys, achievements and recipes. **Never:** chat and whispers, mail, trades, the
auction house, bags, gold, or anyone around you. Inside dungeons there's no position, so the path
stops at the entrance.

**Where it goes:** the recording is cut into pages (half an hour each, ten minutes while a friend
who collects is online), packed small (about 5-8 KB per hour of play) and kept in your saved data. A
friend who collects (switched on with `/lefthy echoes collect on`) gets them over Battle.net in the background
whenever you're both online, a few per second, never in combat and never ahead of anything else
LefthyTools sends; friends in between pass them on when you aren't online at the same time, like
Chronicle's journals. Your pages travel within minutes to a collector who's online, and from your
next login or `/reload` on (once the game has saved them) to everyone else. You keep each page until
the collector has it safely, then it's dropped. A page that reached a collector early stays with them
even if your game crashes before saving it; it counts as safe only once the copy your game saved
matches it. The collector's own program turns them into the website; that part isn't in this addon.

`/lefthy echoes` shows what's recorded and kept: how far your recording is safe at a collector (up
to which time) and what still waits to get there; for a collector, each friend's pages it has and
how far they're confirmed. Switched off, Echoes does nothing at all: it records nothing and sends
nothing, and pages you already have wait until it's on again.

`/lefthy echoes window` (or **Show** next to *Collected recordings* in Echoes' settings) opens the
same as a window, kept up to date every second while it's open: a row for your own pages and one per
friend, whether they're online with Echoes, how many pages you have and up to when (and gaps), how
many the exporter has, how many are saved and how many arrived this session (the exporter sees those
only after a `/reload` or logout: the window says so), how many came early, and what's still coming:
pages friends online offer that you don't have, and the ones being fetched right now with their
progress. Above the table: collecting and the inbox's size against its 8 MB cap, the traffic and any
pause, and when the exporter last wrote its receipt. Every cell is plain text, so it works the same
with a controller.

| Setting | Default |
|---|---|
| Echoes (the module) | on |
| Relay friends' recordings | on |
| Collecting (`/lefthy echoes collect on\|off`, no checkbox) | off |

## Lodestar

Quest chains for every zone, and what's worth doing at your level. Click the star on the minimap's
edge (or type `/lodestar browse`) for the quest browser; right-click it (or `/lodestar`) for the
small companion window. Its quest data comes as an add-on of its own, `LefthyTools_QuestData`
(every quest's chain, levels, givers, objectives and rewards, from a classic world database and
WoW: Forever's own quests), and loads only when first needed.

**The quest browser.** The zones on the left, by continent, with their levels and how much of each
you've done. In the middle the zone's map, uncovered (also what you haven't explored yet), with a
pin for every quest giver that has something for you: the game's own quest icons, a count where
one has several (click for a list), your own arrow. The wheel zooms where you point, drag to move
it; right-click or Shift-click a pin for the game's map pin there. On the right, nothing picked,
the zone's briefing: what to turn in now, what's in progress here, and the zone's quest chains as
cards (how far along, what's next and who gives it), done ones folded away.

Pick a quest (on the map, a card or a list) and the right side shows all of it: its level and why
you can or can't take it yet ("Needs Friendly with Darnassus", "Needs <the quest before>",
"Skipped: you took the other one"), its step in its chain with the steps around it, its objectives
(with your progress when it's in your log; hover one to light where it is on the map), where it
starts and ends, its rewards with the game's item tooltips, money and XP, what it needs first and
what it leads to, and friends who did it. Picked on the map, the map brings the quest's pins and
areas into sight and makes them pulse; a click on its giver, turn-in or an objective jumps there.
In a list (the quest list, My quests, a chain's steps) a click shows its details with a small map
first; **Show on map** (or Ctrl-click) opens it on the big map. **Chain** above the map shows the quest's whole chain as
cards joined by lines: which steps come first, "one of" where any of several will do, lead-ins
dashed, steps in other zones with a click to go there; pick a locked quest and the way to it lights
up, across zones. Every "2/4" badge opens its chain too.

By default only quests **for your level** show: the ones you can take now that aren't grey for you
or far above you (red), and the ones in your log. *All levels* shows the rest; *Show quests not for
you* also another race's, class's or faction's. A search at the top finds any quest by its title
or giver, in every zone.

More tabs: **Quest list** (the zone's quests by status: in progress, available, coming up, blocked,
done), **My quests** (your quest log in order: ready to turn in first, then your zone's quests
nearest first, each with its next objective and where to turn it in; sort by zone, level or chain;
under it the chains you've started whose next step you can take now), **Plan** (below) and
**Level path** (where to go next: the zones with quests for your level, each as a bar across its
levels with yours marked, the best one on top).

**Your plan.** The **+** before a quest (in the quest list, My quests, the details, a chain's steps;
Alt-click a pin) puts it on your plan, in the order you want to do them. Beside the big map, **Plan**
over the right pane lists every stop numbered as on the map (! pick up, ? turn in, a dot an objective;
done ones ticked, which is why the map's first number can be 3): hover one to light it on the map, click
it to go there, drag a quest to reorder. The Plan tab lists them
with what's next for each (pick up, objectives, turn in): drag them into the order you want, or take
one off. Alt-click on a quest in any list adds it or takes it off, as on the map. The big
map shows the plan's stops numbered and joined by a line, and the companion says where to go
next, with distance and direction. If you like, **Suggest a route** puts the stops of the quests
you picked in an order with less walking (pick-ups before objectives before turn-ins, a quest's
lead-in first) and says how much it saves; **Back to my order** undoes it. A quest leaves the plan
when you turn it in.

**The companion** follows what you do, in a slim window like the Bestiary's that's only as tall as
what it shows, with small tabs along its top: **Now**, the quest you're on with its step in its
chain, its objectives and where they are on its small map, and where to turn it in (how far and
which way); **Next**, what to pick up next nearby, nearest first; and **Plan** while you have one,
your next stops with their own map. It remembers the tab you picked, and a long list ends in "and N
more", which opens the big window. A click on a quest shows everything about it; a click on a giver
or a turn-in sets the game's map pin. It can shrink to one line, and hides itself when there's
nothing to do.

**In the game's quest windows.** Beside a quest's dialog a small panel shows its level, from which
level and the XP it gives (the game only says so once you've accepted it), and in a chain which part
it is, the steps around it and what it leads to, with a button to open it in Lodestar. Your quest
log shows each chain quest's step ("2/4") with the chain in its tooltip; Alt-click a quest there
to open it in Lodestar. A quest giver's tooltip says what they start and take back for you; a mob's says which quest items it drops that you still need ("2/5 Wolf Pelts").

**Quest items.** A quest item's tooltip (bags, the bank, chat links) says which quest it's for and
where that stands: in your log with your progress, not taken yet, or done. When no quest needs it
any more it says you can throw it away, and the sorted bags mark it with a small red x.

**Learning and friends.** Where the quest data has gaps (WoW: Forever's own quests), Lodestar notes
quest givers, turn-ins and what a quest needed first while you play, for all your characters.
Friends with LefthyTools pass that on, and see how far each of you got on a quest: their names on
quests and chains they've done.

Slash commands: `/lodestar` (the companion), `/lodestar <name or ID>` (show a quest; a quest link
works too), `/lodestar browse`, `/lodestar minimap`, `/lodestar settings`.

| Setting | Default |
|---|---|
| Minimap button | on |
| The small window keeps its place | on |
| Follow the quest log (the companion shows the quest you open there) | on |
| The small window hides when there's nothing to do | on |
| The small window as one line | off |
| Beside the quest dialog | on |
| Chain steps in the quest log | on |
| Quest lines in NPC tooltips | on |
| Quest items in tooltips | on |
| Low-level quests in item tooltips | off |
| Friends' progress | on |
| Learn while questing | on |

---

## WhyPoor?

Ideas for making money with the character you play, at its level, class, professions and place, and
roughly how much each brings. Open it with the coin on the minimap's edge (or `/whypoor`). It's
**informational only**: it never buys, sells or posts anything; auction house addons do that.

**Every number says what it rests on**: your own kills and sales, the auction house's prices (with
how old they are), WoW: Forever's own data, or the classic world database ("Classic data: Forever
may differ"). Your own numbers win over the database's. What isn't sure is written with "~" and
said why ("You haven't fought it: kills per hour are a careful guess"); without a price an idea
gets no number at all, never a made-up one.

**The window** (Lodestar's slim style): the list on the left, the details on the right, and a line
across the top with your goal: "Mount: 34g of 100g · ~3g/h · at this rate at level 44".

- **Ideas**: only what's **worth your time**: what brings more than playing normally (the bar: half
  again your own gold per hour played, from Chronicle; until it knows that, 10s an hour per level; or
  your own, set under your money goal's fields: click the goal line, or `/whypoor bar 1.5`) and whose
  money rests on solid prices (coin, vendors, or auction house prices steady for 3 days or more).
  Most of the time that's nothing, and it says so: "Nothing worth extra time right now: playing
  normally pays as well." Looked at for you: mobs that suit you (hostile to your side, a level you
  kill quickly; never a guard, a civilian or a faction you'd lose reputation with), herbs, ore and
  fishing at your skill, picking pockets for rogues, your recipes that make a profit, professions
  worth learning, auction house deals. An idea shows why it's worth it, what to do, the working, the
  items with their prices, the main item's **price graph** (its price on your auction house over
  the last month: hover a point for its price, click it for the big chart), and a small map of where ("Show on
  map" opens it in Lodestar). Bags items show their price graph too.
- **Bags**: each item, whether a vendor or the auction house pays more for it, and what they'd
  fetch in all. Quest items you still need and gear you might wear are kept apart.
- **Market**: auction house deals from your last scan: items listed below their usual price that
  sell often, below what a vendor pays, vendor items in limited stock that sell for more, and (for
  enchanters) greens worth more disenchanted. Each counts one item: a scan knows only the cheapest
  listing's price. **Will it sell?**: each deal's row says it in a few words ("sells ~20/day",
  "plenty listed", "falling", "slow ~0.4/day"), and its details show the verdict, the estimated sales a
  day, how many are listed and the days of supply that makes, the price over the last week, and the
  item's stock chart.
- **Items, anywhere in the window and the charts**: **right-click** for Copy name (a box with the name
  selected: Ctrl+C, then paste it in the auction house), Search on the AH (while it's open), Add to /
  Remove from watch list, Big chart, Add to dashboard. **Shift-click** does what it does on a bag item
  (a link in the chat, the name in the auction house's search box), and puts an item into the Stocks
  search or the dashboard's add box while one has the focus (from your bags too).
- **The goal**: **your own** (click the line, type the gold and a name, Set; or `/whypoor goal 150
  Swift ram`), else the riding skill and mount you're saving for: what you have, what your bags
  would add, your gold per hour played (from Chronicle) and when you'd have it. The mount's cost is
  what the riding trainer shows you (with your reputation discount) once you've opened their window;
  until then a guide figure, said so. `/whypoor goal clear` goes back to the mount.

**Prices**: opening the auction house reads every single listing (a full scan) once the game allows one again
(every 15 minutes; setting *Full scan when the auction house opens*). It is one request, read a little each frame,
so you can search, buy and sell right away and nothing stutters; if you close the auction house before it is read,
the next opening reads it without asking again. Your own searches and other addons' full scans (Auctionator...)
count too, and so does every browse list you or another addon load: Auctionator's normal scan gives every item's
lowest price and how many are listed, and your own Buy tab searches count for the items they show. The *Full scan*
button reads every listing whenever you want (the game may answer one only every 15 minutes, the button counts down
what is left). An older price never replaces a newer one. The
line above the list says what's going on ("Reading the auction house: 45%", "Working them out: step 7 of 11"). Two weeks of each item's lowest price give its
usual price; prices that jump around are marked unstable and left out of the ideas. A price with only one day of
scans counts too while it's fresh, marked as less sure. Items on your Stocks watch
list keep more: every scan's price for a month and each day's open, high, low and close for three years. Your Beacon
friends on the same server type (Normal, PvP, RP...) and side share their scans with you (and you yours), so one visit to the
auction house helps everyone; their scans of the items you watch also go into your charts (marked as theirs), so
the hours you weren't there are filled in. Chronicle's crafting margins use the same prices.

**Crafting** (the tab; it was Chronicle's crafting margins): your characters' recipes with what they
cost, bring and make per hour, by gold per hour or profit per craft, one profession or all; a recipe's details show
each reagent and where it comes from, "Check AH", **"Check all my recipes"** (every recipe's prices at once) and
"Show in my profession window"; the same "Check all my recipes" when nothing is picked. A **Margins** button on your profession window opens it on that recipe. A recipe's cost takes the cheapest way to get each reagent: the auction house, a
vendor, your bags, or crafting it yourself (a bolt of cloth from your linen, a miner's bars from
ore), several steps deep. "Sell the reagents" says when selling them brings more than crafting.
**Break even**: what the reagents may cost together, and under each reagent "buy up to X each": the most
you can pay for it (the others at today's prices) without the craft losing money; green while it's
cheaper now, red when it's over.

**Stocks** (the tab): your watch list of items with each one's latest lowest price on your auction house and how
it changed in a week. Search an item above the list (a name, an item link or `#id`): suggestions drop down as you
type, with each item's icon, quality colour and lowest price, names starting with what you typed first; Up/Down and
Enter or Tab pick one (or click it), Escape closes them, Enter alone lists every match. A pick shows the item's
price graph; add it to the list from there, open its **Big chart**, or **Add to dashboard**. With nothing picked,
the **Dashboard** button opens the dashboard.

**Price alerts** for your watched items: after each of your auction house scans, one line in chat with what crossed a
line, the items as links: "WhyPoor?: [Copper Bar] 14s 80c (under your 15s) · [Linen Cloth] 1s 20c (+42% today)". No
pop-ups. Set an item's own in its Stocks details (**Below**, **Above** a price for one, like `15s`, `2g 50s` or `1.5`;
**Moves over** a percent in a day), Set or Clear. Without any of your own, a watched item's price moving 30% or more
since the day before is told (setting *Tell me about big moves of watched items*; `/whypoor alerts off` switches it
off). Each is told once: again only after the price went back, a move once a day each way; in a fight the line waits
for its end. `/whypoor alerts` lists them.

**Charts**, like a stock app's: `/whypoor chart` with an item's link or `#ID`, or a click on any price graph,
opens an item's **big chart**: its price now, the change over the range in a green or red box, when it was last
scanned, + Watch, the ranges 1D 5D 1M 6M YTD 1Y Max (greyed until there are prices that far back) and a line chart
with the area under it, money and time on its axes, a dotted previous close (1D), the usual price as a gold line,
**volume**: how many were listed, as bars in a panel under the price (orange where fewer than before), with
"listed 120 -> 40 (-67%)" next to the price change, so a price going up from scarcity shows; and, for daily points,
each day's low-to-high band (the toggles above the chart); and **sold a day** (an estimate from listings that
went before they could expire between two of your whole scans) as a gold line in the same panel, with "sells ~25 a
day (est.)" and **days of supply** (how long the listings would last at that rate: "~4 days of supply"; under 2 is
scarce, over 14 flooded) next to it: supply and demand side by side. The dashboard's tiles and the small graphs show both too. Hover the chart for a point's time, price, quantity listed and a day's open, high, low and close; drag
across it to see the change between two points and zoom in there (right-click goes back). Under it: open, high,
low, listed now, the usual price, steady or not, the highest and lowest known, how many days of prices there
are and the days of supply (hover each for what it means). The window moves, resizes from its corner and remembers both.
`/whypoor dashboard` opens your **price dashboard**: a tile per item you pick (Edit: type a name, shift-click a
link or `#ID`, or add all your watched items; move and remove tiles), each with its price, its change and a small
chart over one range for all; a click opens the big chart. Its **Highlights** tab (or `/whypoor highlights`) lists
what's worth a look on your auction house now: prices **skyrocketing** or **falling** (over 1, 7 or 14 days),
items **scarce now** (far fewer listed, the price held), **flooded** (twice the usual count listed) and **below their
usual price**, ten each, with the change, the price, how many are listed, sold a day, days of supply and a sparkline;
a click opens the big chart. Noise is left out: cheap items (under the min price you pick, 1s at first), fewer than
5 listed, under 3 days of prices, prices that jump around or are more than a day old. A Stocks row shows its days of
supply too.

**Nothing outside the window**: no lines in item tooltips, no marks on your bags.

Its money data (where mobs, herbs and ore are, fishing, pickpocketing, disenchanting, vendors with
limited stock) comes as an add-on of its own, `LefthyTools_MoneyData`, from a classic world
database, and loads only when first needed.

| Setting | Default |
|---|---|
| Minimap button | on |
| Margins button on the profession window | on |
| Check prices when the auction house opens | on |
| Tell me about auction house scans (chat lines: scanning, done, nothing kept, aborted) | on |
| Show the progress of auction house scans (a small window: waiting, listings read, safe to close) | on |
| Share auction house prices with friends | on |
| Tell me about big moves of watched items (price alerts) | on, 30% |
| A sound with price alerts | off |
| Price trend in item tooltips | on |

With **Price trend in item tooltips** on, every item with auction house prices (watched or not) gets one trend line in its tooltip (the price now and its move over up to 7 days), a red warning when the newest price is over a day old, and a hint. Hold **Alt** while hovering for a panel at the side with the price chart of the last 30 days and, under it, how many were listed (orange where fewer than before). The chart is one box per day: the middle half of what was listed (counting each stack's items), a tick at the median, a dot for the mean, lines to the lowest and highest price that isn't far out, and dots for far outliers. It comes from the listings each full auction house scan sees, kept for every item scanned, one set a day; days from before that show as a point on the price line. The option *Price line instead of boxes in the Alt chart* gives the plain line.

`/whypoor` opens or closes the window; `/whypoor ideas`, `crafting`, `stocks`, `bags`, `market` or `goal` opens that
page; `/whypoor chart <item link or #ID>` an item's big chart; `/whypoor dashboard` the price dashboard; `/whypoor
highlights` its highlights; `/whypoor alerts` your price alerts (`/whypoor alerts on` or `off`: big moves of
watched items); `/whypoor data` how much price data is kept, per kind and per watched item; `/whypoor minimap` shows or hides the button.

## Mirage

Fades the interface away when you're out of combat and not using it, and brings it
back the moment you are. (The AFK screen is a [Misc Tweak](#misc-tweaks) and works without
Mirage.)

### What fades

Each element group fades as a unit and can be switched off individually:

| Group | Frames |
|---|---|
| `actionbars` | Main bar, extra bars 2–8, stance, pet, possess and totem bars |
| `controller` | The controller action bar cluster and its button-prompt legend |
| `reticle` | The controller aiming reticle (**off by default**: you aim interactions with it) |
| `unitframes` | Player, pet, target, focus, personal resource display |
| `party` | Party and raid frames |
| `cooldowns` | Cooldown Manager, swing timer |
| `buffs` | Buffs and debuffs |
| `minimap` | Minimap cluster |
| `objectives` | Quest / objective tracker |
| `menu` | Micro menu and bag bar |
| `xpbars` | Experience and reputation bars |
| `meter` | Built-in damage meter |
| `chat` | Chat windows, tabs, buttons |
| `misc` | Durability figure, vehicle seat indicator |

**Minimap quest areas** are drawn by the game engine and ignore transparency. Once the
minimap has faded down to the "Hide quest areas at" opacity, Mirage hides the minimap
entirely so the quest areas go with it, and shows it again as soon as it fades back
in. This only happens at 0% faded opacity, and you can turn it off ("Also hide
minimap quest areas"). If you turn the minimap off yourself with the Toggle Minimap
key, it stays off.

Popups, loot rolls, the cast bar, the extra action button, the breath timer and the
loss-of-control alert are never faded.

### What keeps it visible

The whole interface stays visible while any of these is true, and fades once none
has been true for the **idle delay**:

- in combat (and for the idle delay afterwards)
- casting or channeling, or using an ability
- a living target is selected (optionally: attackable targets only)
- a window is open: bags, map, character sheet, vendor, quest dialog, settings, …
- something is on the cursor (dragging a spell or item)
- Edit Mode is open
- on a controller: a trigger or shoulder modifier is held, or HUD mode, the radial
  menu, the action bar editor or a bar flyout is open
- in a vehicle, or dead / a ghost
- while moving (off by default, so running around counts as idle)

Some elements also reveal on their own for a few seconds:

- **Mouseover:** hovering over where a faded element sits reveals that group.
- **Player frame:** stays visible while health or mana regenerates.
- **Chat:** new whisper, party, raid, guild or instance messages reveal it; it also stays visible while you type.
- **Quest tracker:** shown when quest objectives progress.
- **XP bar:** shown when you gain experience or reputation.
- **Minimap:** shown when you enter a new zone.

### Mirage settings

**Options → AddOns → LefthyTools → Mirage**, or `/mirage`.

| Setting | Default | Command |
|---|---|---|
| Idle delay: inactivity before fading starts (0–30 s) | 5 s | `/mirage delay <seconds>` |
| Fade-out duration: how long the fade takes (0–10 s) | 1.5 s | `/mirage fade <seconds>` |
| Fade-in duration (0–2 s) | 0.25 s | `/mirage fadein <seconds>` |
| Faded opacity: sets every element at once | 0% | `/mirage alpha <0-100>` |
| Elements to fade: per element a switch and its own faded opacity, e.g. minimap only down to 50% | on, 0% | `/mirage group <name> on\|off\|<0-100>` |
| Hide quest areas at: minimap opacity at which the minimap and its quest overlay are hidden (only when the minimap fades to 0%) | 0% | `/mirage overlay <0-100>` |
| Minimap button: click **pauses** fading (the interface stays) and resumes it, Shift-click pauses it **for good** (also after a restart), right-click opens the settings, drag it along the edge | on | `/mirage pause`, `/mirage pause keep`, `/mirage resume` |

Other commands:

```
/mirage on | off | toggle     switch the module (same as the overview checkbox)
/mirage pause | resume        pause fading (the interface stays) or resume it, like the minimap button
/mirage pause keep            pause for good, also after a restart (Shift-click on the button)
/mirage groups                list element groups and how far each fades
/mirage group <name> on|off   fade (or stop fading) one group, e.g. /mirage group chat off
/mirage group <name> <0-100>  how visible one group stays when faded, e.g. /mirage group minimap 50
/mirage status                what's currently keeping the interface visible
/mirage reset                 restore defaults
/mirage help
```

**Key bindings** (Keybindings → AddOns → LefthyTools):
- *Mirage: toggle interface fading*: switches the module on or off. Off fades
  everything back in and stops Mirage completely.
- *Mirage: show interface (hold)*: shows everything while the key is held.

### Mirage limitations

- **No "show when damaged".** Health is a secret value for addons in Forever, so
  Mirage can't compare health to maximum. It uses the health-changed event instead,
  which covers regeneration and taking damage.
- Faded elements can still be clicked, just like mouseover bars in other addons.
  Hovering reveals them first.

---

## License

LefthyTools is under the BSD 2-Clause License ([LICENSE](LICENSE)). The drop database add-on,
[LefthyTools_DropData](LefthyTools_DropData/), is generated from CMaNGOS Classic DB and is under the GPL v3
like its source ([its LICENSE.md](LefthyTools_DropData/LICENSE.md) and
[COPYRIGHT.md](LefthyTools_DropData/COPYRIGHT.md)). It's rebuilt with
`node tools/update-drop-data.js` ([its README](LefthyTools_DropData/README.md)). The quest data
add-on, [LefthyTools_QuestData](LefthyTools_QuestData/), is generated from CMaNGOS Classic DB and EG
Link's WoW: Forever data (Data from [Efficient Games](https://efficient.games), licensed under
[CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)) and is under the GPL v3 too
([its LICENSE.md](LefthyTools_QuestData/LICENSE.md) and [COPYRIGHT.md](LefthyTools_QuestData/COPYRIGHT.md));
it's rebuilt with `node tools/update-quest-data.js` ([its README](LefthyTools_QuestData/README.md)). The
money data add-on, [LefthyTools_MoneyData](LefthyTools_MoneyData/), is generated from CMaNGOS Classic DB (and
EG Link's WoW: Forever data, as above) and is under the GPL v3 too ([its LICENSE.md](LefthyTools_MoneyData/LICENSE.md)
and [COPYRIGHT.md](LefthyTools_MoneyData/COPYRIGHT.md)); it's rebuilt with `node tools/update-money-data.js`
([its README](LefthyTools_MoneyData/README.md)).
World of Warcraft content and names belong to Blizzard.
