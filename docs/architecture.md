# Architecture

LefthyTools is one addon made of switchable modules: **Mirage** (fades the HUD when idle),
**Misc Tweaks** (small fixes), **Beacon** (Battle.net friends on the map), **Chronicle** (a
journal per character), **Bestiary** (what mobs drop) and **Echoes** (records your path and what
happens on it). User-facing docs are
in the [README](../README.md); this file covers how the code is organised.

## Layout

```
LefthyTools/                 the addon (copied or junctioned into Interface\AddOns)
  LefthyTools.toc            Interface 16001, SavedVariables LefthyToolsDB, LefthyToolsChronicleDB,
                             LefthyToolsBestiaryDB, LefthyToolsEchoesDB, LefthyToolsWhyPoorDB; every file in load order
  Bindings.xml               LEFTHYTOOLS_MIRAGE_TOGGLE, LEFTHYTOOLS_MIRAGE_PEEK (hold),
                             LEFTHYTOOLS_CHRONICLE_TOGGLE
  Core/Locale.lua            ns.L localization table (English keys, falls back to English)
  Locales/deDE.lua           German settings texts (loaded only on a deDE client)
  Core/Core.lua              module registry, saved settings, enable/disable lifecycle, versions, the
                             beta or the release (the beta's saved data goes on the release),
                             shared helpers (secret values, combat, text, names, your own loot)
  Core/Window.lua            small movable windows (ButtonFrameTemplate): text, copy box, buttons,
                             our own popup list and dropdown (PopupList, AddPicker), minimap
                             buttons (MinimapButton), class colours, how many windows are open
  Core/MapArt.lua            a zone's map from the world map's art with what you've explored (LT.MapArt:
                             the Bestiary ledger's kill map, the fight stream's map without minimap tiles)
  Core/MapOverlay.lua        drawing on the world map without writing into it (LT.MapOverlay): our frames
                             on its canvas, the watcher, clicks, the controller's map cursor (forever-platform.md)
  Core/Errors.lua            error catcher: our Lua errors kept in LefthyToolsDB.errors, /lefthy errors
  Core/WhatsNew.lua          what's-new window after an update, /lefthy news (entries: Data/Changelog.lua)
  Core/Options.lua           the settings' data (overview + one page per module), option builder, /lefthy
  Core/Perf.lua              /lefthy perf: what slows the game, measured while it happens, a log to copy or send
  Core/SettingsWindow.lua    the settings window: pages, search, a row for each kind of setting
  Modules/Mirage/Groups.lua  frame names per group, window list, chat events (edit to add frames)
  Modules/Mirage/Mirage.lua  engine: frame adoption + alpha hooks, visibility, fading, events
  Modules/Mirage/Options.lua settings page, /mirage, keybinding labels
  Modules/Tweaks/Tweaks.lua  Misc Tweaks: settings, the tweak list and switching, /lefthy tweaks, status text, hiding the interface
  Modules/Tweaks/Bags.lua    movable bags, the bags' clean-up button
  Modules/Tweaks/GamepadBags.lua  the bags with a controller: the bag buttons in a row, the items in sorted sections, the tooltip beside them
  Modules/Tweaks/QuestAnnounce.lua  quest progress in party chat
  Modules/Tweaks/ComboPoints.lua  combo points: coloured by count, dots on the target's nameplate
  Modules/Tweaks/Aggro.lua   who has aggro, on enemy nameplates (role colours, role check); also the fight stream's tags
  Modules/Tweaks/RetailFrames.lua  retail unit frames (a tweak): retail's art and layout on
                             Forever's player, target, focus, party and pet frames
  Modules/Tweaks/ForeverQuests.lua  NEW badges for quests that are new in WoW: Forever
  Modules/Tweaks/AFK.lua     AFK screen (a tweak): interface hidden, camera circling, a panel with news
  Modules/Tweaks/FlightTime.lua  cinematic flights' time left: the route picked, flight path lengths, flights kept
  Modules/Tweaks/Flight.lua  cinematic flights (a tweak): letterbox, title cards, subtitles, friends in the bars
  Modules/Tweaks/LevelUp.lua  level-up window (a tweak): what a level brings (stat gains, trainer spells, talents, class quests), when it shows
  Modules/Tweaks/LevelUpWindow.lua  the level-up window itself: drawing, count-ups, pin, arrows
  Modules/Tweaks/QuestMap.lua  quests on continent and world maps: icons and areas (Core/MapOverlay.lua)
  Modules/Tweaks/WarnList.lua      warn list of players: warning on group join, tooltip note, the list window
  Modules/Tweaks/FlightPoints.lua  flight points not discovered yet, on zone and continent maps (Core/MapOverlay.lua)
  Data/Changelog.lua         what's new: one entry per player-visible change, English and German
  Data/ForeverQuests.lua     generated list of those quests (tools/update-forever-quests.ps1)
  Data/FlightPaths.lua       generated length of every flight path (tools/update-flight-paths.ps1)
  Data/FlightPoints.lua      generated flight points a character can discover: where, whose (the same tool)
  Data/ClassSpells.lua       generated trainer spells per class and level (tools/update-class-spells.js)
  Data/SpellSchools.lua      generated magic school of the class spells (tools/update-spell-schools.js)
  Data/MinimapTiles.lua      generated minimap tile file IDs (tools/update-minimap-tiles.js)
  Data/RetailUnitFrames.lua  generated retail unit frame atlases (tools/update-retail-frames.js)
  Data/Recipes.lua           generated professions' recipes, reagents and names (tools/update-recipes.js)
  Modules/Beacon/Beacon.lua  Beacon: transport (rate limiter, queues), finding friends, receiving, the tick
  Modules/Beacon/Protocol.lua  every message kind, B.Parse, highlights
  Modules/Beacon/Sharing.lua  what I tell friends about myself (state, quest, progress, level-ups)
  Modules/Beacon/Updates.lua  a friend's newer build, the what's-new exchange
  Modules/Beacon/Options.lua  Beacon's settings page, /lefthy beacon
  Modules/Beacon/Dots.lua    dot look, tooltip, world map dots (Core/MapOverlay.lua), minimap pins
  Modules/Beacon/Ding.lua    level-up messages and the on-screen toast
  Modules/Beacon/Alerts.lua  death alerts
  Modules/Beacon/Pings.lua   map pings: Alt+click, markers on both maps
  Modules/Beacon/Items.lua   showing and offering items (Need / Pass, the roll)
  Modules/Beacon/Handover.lua  tooltip reminder for won items until traded or mailed
  Modules/Beacon/Chat.lua    LTC, LefthyTools chat (/ltc, /l) and announcements (/lefthy announce), mentions
  Modules/Beacon/ChatMissed.lua  LTC lines friends missed while offline: kept, passed on, shown once
  Modules/Beacon/ChatCalls.lua   LTC's who's in (/ltc who): the call, answers, the tally, Invite all
  Modules/Beacon/Reports.lua error reports to friends who collect them (/lefthy report, /lefthy reports)
  Modules/Beacon/Stream.lua  fight stream: asking the game, the test, /lefthy stream
  Modules/Beacon/StreamHealth.lua  fight stream: health, estimated (yours and the mobs')
  Modules/Beacon/StreamSense.lua  fight stream: what's around you (learning mob directions)
  Modules/Beacon/StreamBattle.lua fight stream: the battle row (the one shown and the mobs they fight)
  Modules/Beacon/StreamMoments.lua fight stream: what happens to them in a window (numbers, loot, the fight's line)
  Modules/Beacon/StreamView.lua   fight stream windows (yours, the preview, friends')
  Modules/Beacon/StreamMap.lua    fight stream: the map under a window's radar
  Modules/Beacon/StreamPreview.lua fight stream: the preview's made-up fight
  Modules/Beacon/StreamNet.lua    fight stream between friends (kind O), the being-watched dot
  Modules/Beacon/StreamButton.lua the spyglass minimap button: friends to watch
  Modules/Beacon/QuestShare.lua  Lodestar between friends (B2;q...): their progress, learned quest data passed on
  Modules/Beacon/Beacon.xml  world map pin templates (friend dot, ping)
  Modules/Chronicle/Chronicle.lua  Chronicle: recording, statistics, session, /chronicle
  Modules/Chronicle/Live.lua       friends live through Beacon: highlights (E2), days (D2/K2), the feed
  Modules/Chronicle/Characters.lua  who is who: accounts, names, matching; characters, accounts, news
  Modules/Chronicle/Sync.lua       friends' journals passed on between friends (kind J)
  Modules/Chronicle/Recipes.lua    professions and known recipes: the scan, their sync (B2;c...), the tab's lists
  Modules/Chronicle/Recap.lua      in chat: catch-up, weekly recap, sharing; the leaderboards
  Modules/Chronicle/Canvas.lua     the pages' drawing kit: pooled canvas (bars, lines, text), cards, tables
  Modules/Chronicle/Graphs.lua     the Graphs page (yours, a friend's)
  Modules/Chronicle/Compare.lua    the Compare page: everyone in every graph, leaderboard, hall of fame
  Modules/Chronicle/Professions.lua  the Professions tab: everyone's professions and recipes (C.Recipes' data)
  Modules/Chronicle/CraftedBy.lua  "Craftable by" in item tooltips (C.Recipes' data)
  Modules/Chronicle/MailNames.lua  mail recipient completion from C.Characters
  Modules/Chronicle/Window.lua     the journal window (timeline, statistics, graphs, friends, professions)
  Modules/Chronicle/MinimapButton.lua  the book button on the minimap's edge
  Modules/Bestiary/Bestiary.lua    Bestiary: the module, shared helpers, reading records (LefthyToolsBestiaryDB), /bestiary
  Modules/Bestiary/Classic.lua     the classic drop database (LefthyTools_DropData), mob health
  Modules/Bestiary/Quests.lua      quest drops while questing
  Modules/Bestiary/Wishes.lua      the wish list and dry streak
  Modules/Bestiary/Recording.lua   counting kills and loot, XP and time per kill, the log
  Modules/Bestiary/Format.lua      how numbers and lines are written
  Modules/Bestiary/Cells.lua       drop cells, item tooltips
  Modules/Bestiary/Window.lua      its window (your target's drops), the minimap button
  Modules/Bestiary/Card.lua        the card beside the mouse
  Modules/Bestiary/LedgerMap.lua   the ledger's kill map
  Modules/Bestiary/Ledger.lua      the ledger: every mob, its statistics and drops, fuzzy search over mobs and items
  Modules/Echoes/Echoes.lua        Echoes: the module, settings, its saved table (LefthyToolsEchoesDB), its events and driver
  Modules/Echoes/Lines.lua         the line encoder: everything recorded as one line of text (the format: echoes.md)
  Modules/Echoes/Path.lua          the capture's path: polls, the store rule, travel modes, segments, the zone, sessions
  Modules/Echoes/Events.lua        the capture's events: level-ups, quests, deaths, kills, loot, gathering, ...
  Modules/Echoes/Changes.lua       what the capture compares with what it wrote: XP, group, gear, reputation, ...
  Modules/Echoes/Store.lua         the closed pages: packing, what's kept, the API for the delivery, the exporter's receipt, /lefthy echoes
  Modules/Echoes/Pages.lua         the open page: starting, joining, closing, going on after a /reload
  Modules/Echoes/Delivery.lua      pages from friends to the collector through Beacon: messages, pulling, relaying, what's safe, the budget
  Modules/Echoes/Admin.lua         the admin window (/lefthy echoes window): what a collector has of each friend, what's still coming
  Modules/Lodestar/Data.lua       Lodestar's quest data (LefthyTools_QuestData, loaded when a window opens): quests, zones, search, learned data
  Modules/Lodestar/Engine.lua     Lodestar's engine: a quest's status for me or a friend, what's missing, its chain, what's next
  Modules/Lodestar/Learn.lua     Lodestar's learning: givers, enders, prerequisites while playing (LefthyToolsDB.lodestar.learned)
  Modules/WhyPoor/                WhyPoor?: money ideas for the character (docs/whypoor.md has every file): the module,
                                  the auction house price engine, friends' prices, the money data's reader, crafting
                                  costs, the crafting margins (Margins.lua, the Crafting tab), who I am, the ideas, the
                                  goal, the bags, the window, the Stocks tab (a watch list of prices)
LefthyTools_DropData/        the Bestiary's classic drop database (and mobs' health, for the fight stream), an add-on of its own (load on demand), GPL v3
  Drops.lua                  generated (tools/update-drop-data.js); LICENSE.md, COPYRIGHT.md, README.md
LefthyTools_QuestData/       Lodestar's quest chains, givers and places (CMaNGOS Classic DB, EG Link's Forever data), an add-on of its own (load on demand), GPL v3
  QuestData.lua              generated (tools/update-quest-data.js); LICENSE.md, COPYRIGHT.md, README.md
LefthyTools_MoneyData/       WhyPoor?'s money data: farmable mobs and their spawns, gathering nodes, fishing, pickpocketing, disenchanting, limited vendor stock (CMaNGOS Classic DB), an add-on of its own (load on demand), GPL v3
  MoneyData.lua              generated (tools/update-money-data.js); LICENSE.md, COPYRIGHT.md, README.md
tests/                       fengari (Lua VM in JS) harness, see testing.md
tools/update-forever-quests.ps1  regenerates Data/ForeverQuests.lua from wago.tools
tools/update-flight-paths.ps1    regenerates Data/FlightPaths.lua and Data/FlightPoints.lua from wago.tools
tools/update-class-spells.js     regenerates Data/ClassSpells.lua from wago.tools (node)
tools/update-spell-schools.js    regenerates Data/SpellSchools.lua from wago.tools (node)
tools/update-minimap-tiles.js    regenerates Data/MinimapTiles.lua from wago.tools (node)
tools/update-retail-frames.js    regenerates Data/RetailUnitFrames.lua from wago.tools (node)
tools/update-recipes.js          regenerates Data/Recipes.lua from wago.tools (node)
tools/wago.js                    shared by the five node tools above: latest Forever build, tables (CSV, --cache, a locale), arguments
tools/update-drop-data.js    regenerates LefthyTools_DropData/Drops.lua from a classic world DB dump (node)
tools/update-quest-data.js   regenerates LefthyTools_QuestData/QuestData.lua: the classic dump, EG Link, Forever's client tables (node)
tools/update-money-data.js   regenerates LefthyTools_MoneyData/MoneyData.lua (the classic dump, Forever's client tables, the quest tool's placing) (node)
tools/build-installer.js     builds Update-LefthyTools.cmd from install.ps1 (npm run build-installer)
install.ps1                  installer/updater: players (download from GitHub) and devs (checkout, -Link)
Update-LefthyTools.cmd       players' one-file installer: batch header + install.ps1 (generated)
```

## Installing, updating, versions

`install.ps1` is both the players' installer/updater and the dev installer:

- **Players** double-click `Update-LefthyTools.cmd`, a standalone copy of `install.ps1` that can
  be passed around on its own, or run
  `irm https://raw.githubusercontent.com/marcvef/wow-lefthytools/main/install.ps1 | iex`.
  The `.cmd` is a batch/PowerShell hybrid built by `tools/build-installer.js`: cmd.exe reads
  `<# :` as a label and runs only the batch header, which loads the whole file into PowerShell as
  a script block; PowerShell skips the header as a `<# ... #>` comment. The header passes the
  file's folder in `LEFTHYTOOLS_INSTALLER_DIR` (a script block has no `$PSScriptRoot`). After
  editing `install.ps1`, run `npm run build-installer`; `npm test` fails while the `.cmd` is out
  of date, and the build fails on non-ASCII text in `install.ps1` (cmd.exe reads the file in the
  console code page). Copies of an older `.cmd` keep working, they only run the code they carry.
  **It updates itself** (since 0.5.0-136, so nobody has to be sent a new installer again):
  started from a `.cmd` (`LEFTHYTOOLS_INSTALLER` set, not a clone, not `-Link`), it
  first fetches the newest `.cmd` (`raw.githubusercontent.com/.../<sha>/Update-LefthyTools.cmd`,
  the sha from the commits API so no CDN cache is in the way). Different: it runs that one in the
  same process (`[ScriptBlock]::Create`, the same arguments; `LEFTHYTOOLS_SELF_UPDATED` stops it
  from doing it again) and writes it over the file, but only when the batch header up to `#>` is
  the same bytes: cmd.exe re-reads the batch file by offset after PowerShell returns, so a header
  of another length would make it run garbage. Keep `HEADER` in `tools/build-installer.js` as it
  is. No GitHub: the local code carries on. Copies from before 0.5.0-136 don't have this and need
  one new file.
  With no checkout next to the script it downloads the repo:
  `api.github.com/repos/.../commits/main` for the commit, `codeload.github.com/.../zip/<sha>` for
  the files (if the API is unavailable, `zip/refs/heads/main`; git archive stores the commit id
  as the zip comment), and `compare/v<base>...<sha>` for the commit count. No GitHub releases
  and no login; unauthenticated API calls are limited to 60 per hour per IP, two per update.
- **From a clone:** installs the checkout (`-Link`: junction for live editing, `-Download`: the
  GitHub version), version from `git describe --tags --long --dirty --match v[0-9]*`.
- It finds WoW: Forever by what the game says, not by folder name. A `World of Warcraft` folder
  holds a `_name_` folder per flavor and a `.build.info`: a `|`-separated table, a header of typed
  column names (`Branch!STRING:0|...|Version!STRING:0|KeyRing!HEX:16|Product!STRING:0`, looked
  up by name) and a row per installed product. A `_name_` folder whose `.flavor.info` product
  (its second line: `wowf`, `wow_classic_beta`) has a `Version` starting with `1.6` there is
  Forever (its client line is 1.60.x; Classic Era is 1.15.x, the other flavors 2.x and up), so a
  renamed folder still counts and a reused beta name with another version doesn't. Without a
  `.build.info` (or the product in it) the known names count: `_forever_` (the release, `wowf`,
  `Wow.exe`) and `_classic_beta_` (the beta, `WowB.exe`). The game must be there (`Wow.exe`,
  `WowB.exe` or `.flavor.info`, not just a leftover `Interface`); the release has no `Interface`
  or `WTF` until its first start, so the installer makes `Interface\AddOns`.
  **Release and beta** are kinds (a product, else folder name, with `beta`, `ptr`, `alpha` or
  `test` is the beta kind, anything else the release). It installs into one folder of each kind:
  until launch everyone plays the beta and the release can't start, after it the release, so
  while both are installed one update keeps both current (the output lists both, then each
  folder's install and check). Several copies of one kind: the one played most recently (newest
  of `WTF\Config.wtf`, `Logs`, `WTF\Account`, `Cache`), the others listed.
  Where it looks: the remembered folder (`%LOCALAPPDATA%\LefthyTools\game-folder.txt`) alone
  while the game is still in it and its `World of Warcraft` folder's `.build.info` (one small
  read; without one, the known names next to it) shows no other Forever product; with one (the
  release next to a remembered beta, or the beta still next to the release), every Forever folder
  in that `World of Warcraft` folder, without searching further. It remembers the release's
  folder when there is one. Otherwise it searches the remembered folder's parent, Battle.net's
  `product.db` and common folders on every fixed and USB drive, else asks; `-GameDir` overrides
  it (a `World of Warcraft` folder: the same choice inside it; a flavor folder: only that one,
  also an unrecognised folder with an `Interface` folder). Network drives aren't searched (their
  `DriveType` is known without touching them; a disconnected one held each look for ~20 s), and
  every drive or share a candidate is on is first asked on a thread-pool task
  (`DirectoryInfo.Exists`) that gets 10 s, all drives at once, so a dead one can't hold it up;
  what was left out is listed ("Not searched: ..."). The registry's WoW path isn't used (on some
  PCs it belongs to another launcher). In each folder it replaces `Interface\AddOns\LefthyTools`
  (settings live in `WTF`, untouched) and the add-ons that come with it (`$Companions`: folders
  next to `LefthyTools/` in the repo, `LefthyTools_DropData`, `LefthyTools_QuestData` and `LefthyTools_MoneyData`; checked the same way, not stamped
  with a version; a new one means "restart the game"), removes the old standalone `Mirage` addon,
  and skips the install if that exact version is already there and nothing is missing (`-Force`
  reinstalls). "/reload" or "restart the game" is said once at the end, a restart if any folder
  needs one.
- Everything runs inside a script block, so `irm | iex` in someone's PowerShell window leaves no
  variables or preference changes behind. TLS 1.2 is enabled for old Windows PowerShell setups;
  the progress bar is off (it slows downloads a lot in PowerShell 5). `.gitattributes` keeps the
  `.cmd` byte-for-byte with CRLF, also when downloaded raw.

**Versions** (Lustre style): the repo's TOC holds the base version `X.Y.Z`, tagged `vX.Y.Z`
(lightweight tag, pushed with `git push --tags`). A version exists only once it's tagged, and only
when the player who owns the project asks for one (patch for fixes, minor for features, their
call); never pick the next version number in advance. Between tags the builds are just
`X.Y.Z-N-gHASH`. The release commit bumps the TOC and gives the changelog entries since the last
tag that version; until then they have none. Between tags a build is `X.Y.Z-N-gHASH` (N commits after the
tag), written into the installed TOC by the installer; `X.Y.Z-gHASH` when N is unknown.
`LT.version` reads it, `LT.CompareVersions` orders builds, `/lefthy version` shows it, and Beacon
tells friends on older builds to update. Beacon also reports every friend's build to
`LT:NoteFriendVersion`, which keeps the newest one above ours in `LT.newerVersion`: addons can't go
online, so friends are the only source. The overview settings page has an Info section with two
read-only rows (kind `info`, whose `getValue` is read each time the row is shown): Version, and
Updates (`Options.UpdateStatus`: newer version available / up to date compared with N friends /
unknown, no friend with LefthyTools online or Beacon off). The Updates row's tooltip is a
function (`Options.UpdateTooltip`; a row calls a function tooltip each time it
opens): your build, then every Beacon friend's build marked newer / same / older.

**Reload or restart:** the game reads a TOC only at startup, so an update that adds or removes
files (or saved variables) needs a restart; everything else a `/reload`. `LT.FILES`
(`Core/Core.lua`) is a hash of the TOC's file lines and `## SavedVariables` lines (SHA-1, first 8
hex digits); `npm test` fails with the right value when the TOC changed, so set it then. Beacon
sends it (`F2`) before every `V2`; `LT:NoteFriendVersion(version, files)` keeps the newest
build's files in `LT.newerFiles`, and `LT.UpdateHint(files)` words the advice: restart when they
differ from ours, `/reload` when they match, "or restart if the updater says so" when the friend's
build doesn't send them. The friend notice, `/lefthy version` and the Updates row use it.
`install.ps1` independently says "restart" when an update adds files, saved variables or a
companion add-on (comparing the installed TOC with the new one).

## Error catcher (Core/Errors.lua)

Every Lua error goes through Blizzard's handler (`Blizzard_ScriptErrors`: `HandleLuaError`, which
only Blizzard code may extend with `AddLuaErrorHandler`) to
`ScriptErrorsFrame:DisplayMessageInternal(message, messageType, stack, locals)`, also with "Show
Lua errors" off. A `hooksecurefunc` post-hook there sees each error with its stack, without
replacing the error handler. Errors whose message or stack contains `AddOns/LefthyTools/` are kept
in `LefthyToolsDB.errors` (at most 25, the same message counted instead of repeated, with the
build and first/last time), and so are `ADDON_ACTION_BLOCKED`/`FORBIDDEN` events naming
LefthyTools. Each new one also keeps `context`, so a report can be understood without asking the player: state (combat, controller UI,
instance, what's under the mouse, panels and our windows open), `LT.Trail` (the last 16 things: windows, panels, `/lefthy` words, settings, modules,
fights, zones, logins), modules off, settings not at their default (strings by key only) and other addons loaded. No chat text, typed words or names.
Secret messages are skipped; locals are never kept (they can hold chat text). The
hook body runs in `pcall`, so it can't cause errors itself. Errors before the saved variables load
wait in a list; the first one per session prints one chat line, on the next frame (never from
inside the error handler). `/lefthy errors` shows a plain-text report (build, client, every error
newest first) in a read-only edit box to copy; `/lefthy errors clear` (or the window's Clear)
empties it; the overview's Info section shows the count, with a Show button that opens the report
while there is one (info rows take an optional `button = { text, onClick, shown }`). Core parts that aren't modules hook in through `LT.onLoad` (saved
variables ready) and `LT.onLogin`.

## What slows the game (Core/Perf.lua)

`/lefthy perf [seconds]` (10 by default, 3 to 60; `show`, `send`, `stop`) measures while the stutter happens and
writes a plain-text log (a copy window like the errors', kept in `LefthyToolsDB.perfLogs`, the last 5):

- **Frames:** count, average and worst frame time, frames over 50 / 100 / 250 ms.
- **Every addon's time** from the game's own profiler, `C_AddOnProfiler` (on Forever, always on, no `/reload`
  or `scriptProfile`): each addon's `RecentAverageTime` (the last 60 frames) read once a second, averaged and
  its worst second; its `CountTimeOver10Ms` / `CountTimeOver50Ms` before and after (its stutters while
  measuring); all addons each frame (`GetOverallMetric(LastTime)`), the whole game's average
  (`GetApplicationMetric`). Blizzard's own addons are counted too.
- **Memory:** the Lua heap each second (`collectgarbage("count")`) and every addon's before and after
  (`UpdateAddOnMemoryUsage`, twice only: it takes a few ms with many addons): who makes garbage.
- **Events:** a frame of ours with `RegisterAllEvents` while measuring counts each event (names only).
- **LefthyTools inside:** `LT.Guard` times every guarded hook while `LT.MeasureGuards(fn)` is set (nil the
  rest of the time: one local looked at per call), with the hooks it calls; only the outermost ones add up to
  LefthyTools' guarded time. Handlers that don't go through `LT.Guard` show only in the profiler's total.
- **State:** `LT.PerfState(name, fn)` lines (Beacon's queues, WhyPoor?'s scan, jobs, index, windows, sharing),
  asked at the start and the end only.
- **Each second** on its own line (fps, worst frame, addons' time a frame, the three slowest addons, hooks,
  Lua memory, events and the most frequent one).

`/lefthy perf send` sends it like `/lefthy report` (Beacon's `B.SendReportText(kind, text, more)`): in pieces of
whole lines (2700 bytes, at most 3: Beacon's 16 parts a report), the each-second lines last, so they're what's
cut. Nothing runs until asked; while measuring, one OnUpdate, one profiler call a frame and one per addon a second.

## What's new (Core/WhatsNew.lua, Data/Changelog.lua)

`ns.CHANGELOG` lists every change players notice: `{ id, version, module, en = { title,
sentence }, de = { title, sentence } }`, ids 1, 2, 3, ... in order; module is `mirage`, `tweaks`,
`beacon`, `chronicle`, `bestiary`, `echoes`, `lodestar` or `general` (the tests check all of that, and titles stay short). The
window groups them: per version (newest first) a large gold heading with a divider, then a
section per module in a fixed order (Mirage, Misc Tweaks, Beacon, Chronicle, Bestiary, Echoes, Lodestar, General; module
names untranslated), then each entry as a bullet with its title and, below it in grey, the
sentence; wrapped lines stay under the text. Drawn with pooled font strings (`Render`);
`WhatsNew.Text` gives the same as plain text. Ids instead of versions, because
builds between releases (`0.4.0-12-g...`) have news too. `LefthyToolsDB.changelogSeen` is the
highest id shown: a fresh install (`LT.freshInstall`: no saved variables before) starts with
everything seen, an older install without the field sees every entry once. Three seconds after
login (later if in combat) the window lists the unseen entries and marks them seen. Entries
without a version (made after the last tag) come first, under the installed build
(`LefthyTools 0.5.0-4-g1a2b3c4`); the release commit gives them the new version. "All
changes", `/lefthy news` and the overview's What's new button show the whole list. **Add an
entry, in English and German, with every change players notice.**

## The beta and the release (Core/Core.lua)

WoW: Forever's release is an install of its own (`_forever_`, product `wowf`) beside the beta's
(`_classic_beta_`), and saved variables live per install (`WTF`), so LefthyTools starts empty there.
A player can still copy the beta's `WTF` folder over; the release starts fresh all the same (no
data from the beta is used, even from a copied WTF folder). At
`ADDON_LOADED`, first of all (before `LT.onLoad` and the modules read anything):

1. **Which client** (`LT.WhichWorld()`, the one rule, kept in `LT.world`): `"beta"` when
   `IsBetaBuild()`, `IsTestBuild()` or `IsPublicTestClient()` answers true (Blizzard's own code asks
   `IsTestBuild()`); `"release"` when all three answer false and the build (`GetBuildInfo`) is
   `LT.FIRST_RELEASE_BUILD` (70532, the release's first) or later; unknown (nil) otherwise: an
   answer missing, broken or secret, or a client that says it's none of them on an older build (a
   beta that doesn't say so).
2. **On the release** each of the saved tables (`SAVED`: the TOC's four) whose `world` isn't
   `"release"` (the beta's, or none: written before the stamps, so on the beta) is dropped, as if
   LefthyTools had never been installed: every module's defaults, a new journal, Bestiary and
   Echoes recording, no errors, and `LT.freshInstall`
   (what's new counts everything as seen). Each table on its own: a copy of only one of them
   replaces only that one. At `PLAYER_LOGIN` one chat line says so ("LefthyTools: data from the
   beta was reset; WoW: Forever starts fresh.").
3. **Then every table gets its `world`**, where it's written; one that isn't there yet is made now
   (a table a module makes later would carry none, and count as the beta's at the next load). So
   the release resets once: what it wrote says `"release"` and stays for good. On the beta nothing
   goes and the tables say `"beta"`. Unknown: nothing changes, no table is stamped.

Only our own saved variables: nothing else of the game's (its settings, other addons' data) is
touched. Not verified in game yet: what the beta answers (`/dump IsBetaBuild(), IsTestBuild(),
IsPublicTestClient()`). If it answered false to all three, a beta build from 70532 on would count
as the release.

**Friends' data:** a friend on an older LefthyTools (without this) who copied the beta's saved data
still passes the beta's journals on through Chronicle's sync. `LT.LAUNCH_DAY` is Forever's launch
day, UTC (`"YYYY-MM-DD"`, `"2026-11-04"`; nil: not known, and then nothing changes): on the release
`LT.BeforeLaunch(day or time)` says what's dated before it, and Chronicle leaves that out of
friends' journals and old-style days (chronicle.md). Only what we take changes; nothing new goes
over the network, older builds send as before. A time is compared with the launch day's first
second (UTC), worked out once, so it's cheap for every record.

## Module framework (Core/)

- A module is `LT:NewModule(key, { title, description, defaults, defaultEnabled })` plus any of
  `OnInitialize` (once, `module.db` ready), `OnEnable` (at PLAYER_LOGIN if on, or when switched
  on), `OnDisable`, `BuildOptions(builder)`, `OnSettingChanged` and `OnSlashCommand(msg)`
  (`/lefthy <key> ...`). Lifecycle calls go through `pcall` + `geterrorhandler()`, so one broken
  module can't take down the others.
- **Adding a module:** create `Modules/<Name>/`, register with `ns.LT:NewModule` in its first
  file, add the files to the TOC after the Core files. It gets a switch on the overview page, a
  settings sub-page (with `BuildOptions`), saved settings and `/lefthy` routing. Keybindings go
  in `Bindings.xml` as `LEFTHYTOOLS_<MODULE>_<ACTION>` with `BINDING_NAME_...` globals.
- **Saved variables:** `LefthyToolsDB = { modules = { <key> = bool }, settings = { <key> = {...} } }`,
  plus Core's `errors`, `changelogSeen` and `settingsSeen` (Settings window) and a few top-level keys of modules' own (data, not
  settings); Chronicle, Bestiary and Echoes keep their data in `LefthyToolsChronicleDB`,
  `LefthyToolsBestiaryDB` and `LefthyToolsEchoesDB`. Each of the four says where it was written (`world`: `"beta"` or
  `"release"`; the release drops the beta's, see The beta and the release). Core parts that aren't
  modules get the table through `LT.onLoad`.
  Defaults are merged on load; `defaultEnabled` only applies when no on/off choice is saved
  (Mirage defaults to off, the others to on). `LT:ResetModuleSettings(m)` resets in place,
  keeping the same tables, because the settings hold references to them.
- **Module switch:** single source of truth `LefthyToolsDB.modules[key]`. `LT:SetModuleEnabled`
  goes through the switch's setting object, so the overview checkbox stays in sync when a
  keybinding or slash command flips it. `LT:ApplyModuleState` is idempotent and only runs after
  `PLAYER_LOGIN`.
- `/lefthy` and `/lt`: open settings, `modules`, `enable|disable|toggle <key>`, `<key> ...`
  forwarded to the module (`OnSlashCommand`). A module's file can add a word of its own with
  `LT:AddCommand(word, run, help, after)` (`Core/Options.lua`): `/lefthy <word> ...` runs
  `run(rest)`, and `help` is its line in `/lefthy`'s list, right after the line of the word `after`
  (Beacon's `announce`, `report`, `reports` and `stream`; Core's own words are registered the same
  way). Words are registered when the file loads, so they answer while their module is off too.
  Modules may add an alias (Mirage keeps `/mirage`).
- **Shared helpers** (`Core/Core.lua`), for code in any module. One copy each: a module keeps at
  most a short local name for one (`local issecret = LT.IsSecret`, `B.CutUTF8`, `C.Ago`), never a
  copy of its own. `LT.Print(msg, source)`; secret values (forever-platform.md) with
  `LT.IsSecret(v)`, `LT.Readable(v)` (there and not a secret) and `LT.Value(f, ...)` (a call's
  first answer if the call works and the answer isn't a secret, else nil, always one value: for
  APIs that may be missing, broken or hidden); `LT.InCombat()` (the combat lockdown or the moment
  before it, inside `PLAYER_REGEN_DISABLED`; never a secret); text: `LT.CutUTF8(text, maxBytes)`
  (a byte limit cut on a whole UTF-8 letter), `LT.Decimal(text, english)` (a number's decimal
  point as the client writes it, "4,5" in German; `english` keeps the point for chat lines),
  `LT.Ago(t)` ("just now", "5 min ago", ..., localized), `LT.Hash32(text)` (8 lowercase hex
  digits, case-sensitive; Chronicle's account hash is it of the lowercased BattleTag, so it must
  never change); names with Forever's surnames in
  `LT.Names`: `First` ("Anna" of "Anna Brook" or "Anna-Realm"), `HasSurname`, `Same` (the same
  character however typed), `Mine` (my name as the game shows it, then the first name and the
  surname) and `IsMine`; `LT.SafeCall(m, method, ...)`; `LT.OwnLoot(text)` (your own loot from a
  `CHAT_MSG_LOOT` line: link, item ID, count, quality (the game's, else the link's: `|cnIQ<n>:`
  or its colour, `|cff1eff00`, by `ITEM_QUALITY_COLORS` and classic's colours), and last whether
  it was pushed, "You receive item:", a quest reward or a purchase, rather than looted); where I am: `LT.Position()` (continent, north, west in world yards, nil
  where the game hides positions: `UnitPosition` once it has been seen to agree with the map route,
  checked again after every loading screen, else the map route) and `LT.MapRoutePosition()` (the
  map route alone); `LT.CreatureOf(guid)` (a creature's ID from its GUID); versions (`LT.ParseVersion`, `LT.CompareVersions`). UI building blocks
  are in `Core/Window.lua` (`LT.Window`), with `LT.Window.OpenCount()`: how many windows are open
  (Blizzard's panels, the bags, Mirage's window lists with ours), for Mirage, the AFK screen and
  flights. `LT.Window.MinimapButton(name, options)` makes a module's button on the minimap's edge
  (`options.label`: its name); with `LT.db.minimapCombined` (on by default, the overview's
  **General**) `LT.Window.Dock` moves every such button into the list of one LefthyTools button
  (`LefthyToolsMinimapButton`, its angle `LT.db.minimapAngle`): rows of the module's own button and
  its name (a click on the row is the button's click, hovering it its tooltip), by name, only the
  buttons the modules show (their own settings), no LefthyTools button when none is; the list is
  an open list for `Window.PopupOpenIn` (Mirage keeps the minimap in view) and closes on a click
  elsewhere. A docked button's `Place()` lays the list again instead; off, each goes back on the
  edge, draggable. The tests run the modules with it off (helpers.lua), core.lua checks the list.

## Settings window

`Core/Options.lua` keeps the data, `Core/SettingsWindow.lua` draws it, in a window of our own (`LT.Window.Create`), not Blizzard's settings panel. That panel's list reuses its rows from page to page, so our pages could leave Blizzard's own (Social, Audio) running tainted, and the game blamed LefthyTools for what they did then (friends' reports: `IsUserOAuthed`, `Frame:SetPoint`, with `SettingsPanel` open). Blizzard's AddOns list keeps one canvas page of ours with a button to the window (`Settings.RegisterCanvasLayoutCategory`).

A module's `BuildOptions(o)` calls the builder: `Header`, `Checkbox`, `Slider`, `CheckboxSlider`, `Choice` (a dropdown, `LT.Window.AddPicker`), `TextInput` and `Button`. Each adds a row to the page, and a setting (`Options.registered`, `module.settings`) reading and writing the module's saved table directly, so the saved format is what it always was. `setting:SetValue` and `NotifyUpdate` run the module's `OnSettingChanged` and refresh what's shown; `LT:SetModuleSetting` goes through them. A `Choice` setting's value is its position among the values, the saved table keeps the value itself.

The **Commands** page (`Options.COMMANDS`, last in the list, `Options.commandsPage`): per module a header and a button row per slash command (the name what it does, the button the command; `Options.RunCommand` calls its handler from `SlashCmdList` by its first word, `Options.TypeCommand` opens the chat box with it for those that need something typed after them, marked "..."). settings_window.lua checks every listed command still has a handler (`Options.CommandHandler`, `Options.KnownWord` for `/lefthy <word>`): a renamed or dropped command fails the tests; add new commands there.

The window: the pages on the left, each with whether its module is on; a search over every page's names and text tooltips; a page's own switch first. Built when first opened, a row's frame when it's first shown. It's a plain frame, so it opens in a fight and in gamepad mode and nothing goes through `ShowUIPanel`.

**Defaults and resets.** A builder setting knows its default (`setting.default`: the value `Describe` found, a `Choice`'s position of it; table defaults and the module switches have none, so a module's on or off is never "changed"). `setting:IsDefault()` (numbers within 1e-6, a slider's steps are rounded) and `setting:Reset()` (through `SetValue`, so the module and every row hear). A row not at its default has a gold dot before its name and a button with the `common-icon-undo` atlas, made the first time it's needed: at a checkbox row's end, left of the other rows' controls (one column, next to the slider's -, so a controller's nearest-button navigation passes it without being caught; it's not marked ignored, so a controller can reach it). A module page with any default ends with a `reset` row (`Options.ResetPage`): the first click turns the button into "Yes, reset" for 5 s, the second resets (only within those 5 s, also if the timer that puts the button back is late); leaving the page or closing the window forgets the question. It uses the module's own `ResetSettings` where there is one (Mirage's, as `/mirage reset`), else resets each setting the page shows, so nothing else in the saved table (positions, lists, learned data) and no module switch changes. `Options.holding` keeps the window from redrawing for each of them; it refreshes once at the end. Searches don't list the resets.

**New settings.** `LefthyToolsDB.settingsSeen = { [variable] = true }` (the setting variables, `LefthyTools_<module>_<id>`, which never change). `Options.FindNew()` runs once at login: without the table (a fresh install, or the first build with it) every setting counts as seen; after that a setting missing from it is `row.new` (a "New" tag after its name) and its page `page.new` (a tag in the sidebar). Opening the page (`Options.Seen`, not a search) writes them as seen; the tags stay while the page is shown and go when it's left or the window closes (`Options.Forget`). Settings a later build removes stay in the table (a few bytes): pruning could lose a page whose `BuildOptions` failed once.

**Per character?** No: `## SavedVariables` only, no `SavedVariablesPerCharacter`, so every setting is the account's (all characters share them). The few things kept per character (Beacon's LTC chat tabs, `LefthyToolsDB.ltcTabs[GUID]`; Chronicle's journals) aren't settings rows, so there's nothing to copy from another character.

## Localization

- `Core/Locale.lua` creates `ns.L`, keyed by the English text; missing translations fall back to
  the key. `Locales/deDE.lua` returns early unless `GetLocale() == "deDE"` and sets
  `ns.DECIMAL_COMMA` (read by `LT.Decimal`: "1,5 s"). Both load first in the TOC.
- **Scope:** everything in the settings panel (titles, descriptions, headers, labels, tooltips,
  Mirage group labels, keybinding names) and Beacon's tooltips. Chat commands and chat output
  stay English, except texts other players or the toast show: party quest announcements and
  the default level-up message. Module keys, setting variables and command words never change.
- **German style:** write the way German WoW players talk, not Blizzard's formal translations.
  Keep the English terms players use: Interface, Minimap, Buffs/Debuffs, Cooldown Manager,
  Swing-Timer, Raid, Mouseover, Pet, HP, Damage Meter, Quest-Tracker, Unitframes, EP, Level-Up.
  **Never translate module or addon names** (Mirage, Misc Tweaks, Beacon, LefthyTools); titles
  are plain strings, not `L[...]`. `tests/test_de.lua` fails on formal terms (Minikarte,
  Oberfläche, Schlachtzug, …) and on translated module names.
- **Adding a text:** write `L["English text"]` (one literal per key, `%s` for variable parts) and
  add the German line to `Locales/deDE.lua`, under its module's heading (the blocks go in module
  order; a text several modules use sits with one of them). `npm test` fails if a used key has no
  German entry or a German entry is unused, and on any runtime fallback in the German run
  (`ns.L_MISSING`).
- **Adding a language:** `Locales/<locale>.lua` like `deDE.lua`, listed in the TOC after
  `Core/Locale.lua`.

## Rule for all modules: no frame work inside event handlers

Almost every WoW event is a `SynchronousEvent`: the engine fires it from inside its own code.
Handlers and settings callbacks only record state; frame work (alpha, Show/Hide, anchoring,
sending messages) happens on the next frame, in an OnUpdate driver or `C_Timer.After(0)`.
Blizzard's `PlayerMovementFrameFader.lua` follows the same rule. Drivers that only need to run
after a change are shown for one frame and hide themselves, so they cost nothing while idle.

A driver resets its timer before its tick, so an error in the tick can't make it run every
frame. A tick that calls other files' hooks (Beacon's, Chronicle's) calls each through
`LT.Guard(name, fn, ...)` (`Core/Core.lua`): in `xpcall`, so one that fails doesn't stop the rest
of the tick (Beacon's sending, say). Its error goes to the error handler, and so to the error
catcher with the stack where it happened, once per message and session; then that hook rests:
skipped for 1 s, twice as long each time it fails again (at most a minute), until a call works.
`LT.Guard` returns true and the hook's answers if it ran and worked, nothing if it failed, rested
or isn't there (a file not loaded: `fn` nil). It makes no garbage, so it's fine for every frame.
