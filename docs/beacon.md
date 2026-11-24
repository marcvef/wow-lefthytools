# Beacon design

Battle.net friends who also run LefthyTools see each other on the world map and minimap, with
status (dead/ghost, in combat, who they're fighting), and get each other's level-ups. Only
Battle.net friends; each player writes their own level-up message.

Files, in load order:

- `Beacon.lua`: the module and its settings' defaults, `B` (below) and the helpers every file uses
  (`B.Clean`, `B.CutUTF8`, `B.MyName` / `B.IsMe`, `B.ClassColor` / `B.ColouredName`, group
  members), sending (one rate limiter, the queues), finding friends, receiving (`OnMessage`, the
  limits per friend), the driver tick, switching on and off, `/lefthy beacon status` (`B.PrintStatus`).
- `Protocol.lua`: every message kind, what it says, and `B.Parse`, which reads them.
- `Sharing.lua`: what I tell friends about myself: my position (Core's `LT.MapRoutePosition`) and state,
  tracked quest, level progress, enemies on me, level-ups, Chronicle highlights, my build every 10
  minutes; its event handlers only mark what changed, `B.SharingTick` sends it.
- `Updates.lua`: a friend on a newer build (the notice, "What's coming"), and answering what's new
  in mine (`U2` / `W2`).
- `Options.lua`: the settings page and `/lefthy beacon` (each command is done by its own file).
- `Dots.lua` (dot look, tooltip, world map dots, minimap pins), `Ding.lua` (level-up messages,
  toast, sounds), `Alerts.lua` (death alerts; a friend in a few lines for lists: `B.FriendLines`,
  `B.FriendRows`, `B.FriendStatus`), `Pings.lua` (map pings), `Items.lua` (showing and offering
  items), `Handover.lua` (reserved items), `Chat.lua` (LTC, announcements), `ChatMissed.lua` (LTC lines
  friends missed), `ChatCalls.lua` (LTC's who's in), `Reports.lua` (error
  reports), `Stream*.lua` (the fight stream).
  reports), `Stream*.lua` (the fight stream), `Beacon.xml` (world map pin templates), `QuestShare.lua`
  (Lodestar between friends: their progress, learned quest data; below).

They share state through `ns.Beacon` (`B`): `B.peers` (`gameAccountID -> peer`), the queues
(`B.Queue`, `B.QueueToPeers`, `B.QueueLatest`, `B.QueueLow`, ...), and hooks
the later files set, which Beacon.lua calls when they're there (`if B.X then B.X() end`): on the
driver tick through `LT.Guard` (`B.UpdateCalls`, `B.UpdatePings`, `B.TickReports`, `B.StreamHealthTick`,
`B.RefreshMaps`, `B.UpdateMinimap`, `B.TickQuests`, `B.TickPrices`), for a friend's message (`B.ShowDing`, `B.ShowDeath`,
`B.ReceivePing`, `B.ReceiveItem`, `B.ReceiveChat`, `B.ReceiveReportPart`, `B.ReceiveStream`,
`B.ReceiveJournal`, `B.ReceiveEchoes`, `B.ReceiveLodestar`, `B.ReceivePrices`, `B.ReceiveProbe`), with an answer (`B.CollectorMessage`,
`B.StreamHello`, `B.JournalHello`, `B.EchoesAnswer`), for a friend gone (`B.StreamForget`,
`B.JournalForget`, `B.EchoesForget`, `B.QuestForget`, `B.PricesForget`, `B.RemovePing`), and on switching (`B.Attach` / `B.Detach`,
`B.StreamStart` / `B.StreamStop`, `B.JournalStop`, `B.EchoesStop`, `B.QuestStop`, `B.PricesStop`, `B.OnSettingChanged`).
Other modules (Chronicle, Misc Tweaks, Echoes) use the same `B` fields, and `B.listeners` (`B.Notify`).
`Chat.lua`, `Reports.lua` and `Stream.lua` add their own `/lefthy` words (`announce`, `report`,
`reports`, `stream`) with `LT:AddCommand` (architecture.md); they answer while Beacon is off too.

## Transport and protocol

- Addons have no network access, so there's no server. Messages go through
  `C_BattleNet.SendGameData(gameAccountID, "LTBeacon", data)` and the `BN_CHAT_MSG_ADDON` event
  (prefix, text, channel, senderID = sender's gameAccountID); the prefix is registered with
  `C_ChatInfo.RegisterAddonMessagePrefix`. Results `AddonMessageThrottle` (3) and
  `AddOnMessageLockdown` (11) pause sending for 2 s and keep the message (so a level-up isn't
  lost); other failures (e.g. `TargetOffline`) drop it (the next state or heartbeat covers it).
- **Protocol v2** (`;`-separated; the digit after the kind is the version): `H2` hello,
  `S2;<flags>;<continent>;<north>;<west>;<subzone>;<target>` state (flags D dead, G ghost,
  C combat; position empty in instances or with sharing off; target only in combat),
  `L2;<level>;<text>` level-up, `V2;<version>` the sender's LefthyTools build (`LT.version`; with every answer, and to every
  friend every 10 minutes, low priority), `F2;<files>` just before each `V2`: which files that
  build loads (`LT.FILES`, see architecture.md), so the notice can say restart or `/reload` (a
  message of its own because older builds reject a `V2` with another field), `U2;<after>;<de|en>`
  "what's new in your build after changelog id <after>", sent once per login to the first friend
  seen on a newer build, answered with `W2;<id>;<module>;<title>` per entry (the newest 8 above
  <after>, oldest first, title in the asker's language) and `W2;0;;<left out>` (at most once a
  minute per friend; only the friend asked is listened to, at most 8 lines),
  `P2;<continent>;<north>;<west>;<uiMapID>` map ping, `G2` my ping taken back,
  `T2;<questID>;<done>;<title>;<objective>` tracked quest, `E2;<kind>;<a>;<b>` a Chronicle
  highlight (see [chronicle.md](chronicle.md); at most 6 per friend per minute, known kinds only),
  `C2;<count>` enemies on them in combat, `X2;<percent>` progress on their level,
  `I2;<item string>[;<call id>]` an item shown or offered, `N2`/`R2` Need / Pass and the verdict,
  `M2;<text>` an LTC line, `A2;<text>` an announcement (see below), `K2;<YYYYMMDD>;<minutes>`
  a day's AFK time (Chronicle), `D2;<YYYYMMDD>;...` a day of Chronicle numbers for
  friends' graphs (see chronicle.md), `Y2;<1|0>` I collect error reports (or stopped),
  `Z2;<id>;<n>;<of>;<text>` part of an error report (see "Error reports"), `O2;<h|w|f|n>;...`
  the fight stream (see "Fight stream"), `J2;<h|s|q|p|d|n|e>;...` Chronicle's journals, passed on between friends (see chronicle.md),
  `B2;<module letter><word>;...` other modules' messages, a family (every other letter is taken):
  the word's first letter is the module's, `e` Echoes (echoes.md, Delivery: only to friends whose
  build reads them; Beacon hands them over after its own guard, at most 400 a minute from one
  friend; the one exception to 255 bytes is Echoes' probe, `B2;ex;`, from a friend it knows, up to
  4100 bytes, 10 a minute), `c` Chronicle's recipes (chronicle.md, Recipes: `B2;co;<acct>,<u>/...` what I hold,
  `B2;cq;<acct>;<since>` send me what's newer, `B2;ct;<acct>;<char>;<u>;<class>;<level>;<line:skill:max,...>` a
  character's professions, `B2;cr;<acct>;<char>;<line>;<v>;<k>;<of>;<text>` part k of a list,
  `B2;ce;<acct>;<u>;<count>` that's all; only to builds from `RECIPES_SINCE` on, at most 700 a minute from one
  friend), `q` Lodestar (QuestShare.lua, below: `qp` / `qs` friends' progress, `qo` / `qq` / `qr` / `qe` learned
  quest data; only to builds from `LODESTAR_SINCE` on, at most 300 a minute from one friend), `w` WhyPoor?'s
  prices (WhyPoor/Share.lua, below: `wo` / `wq` / `wp` / `we`, and `ww` / `wf` friends' scans of watched items from
  `POINTS_SINCE` on; only to builds from `PRICES_SINCE` on, at most 300 a
  minute from one friend), `b` Beacon's own (`B2;bl` my level, below; `bf;<build>;<1|0>;<what>` the error you reported is fixed in
  that build, see "Error reports", only to builds from `FIXED_SINCE` on; LTC's `bo`/`bq`/`bm` missed lines and `bw`/`ba` who's in,
  only to builds from Chat.lua's `LTC_SINCE` on: a call counts as a chat line, the rest at most 80 a minute from one
  friend; see LTC), `Q2` switched off. A build that doesn't
  know a kind ignores it (`Parse` returns nil before the sender is registered), so new kinds
  don't break older friends. A hello is answered with the version and the state (at most every 5 s per friend; one that
  comes sooner, say after a quick `/reload`, is answered once the 5 s are up, not dropped);
  if a friend's build is newer (`LT.CompareVersions`), the player gets one chat notice per login
  telling them to run `Update-LefthyTools.cmd`, then `/reload` or restart the game, followed by
  "What's coming:" and one line per change (module: title, "and N more"). The notice waits for
  the `W2` end, at most 5 s (builds before this one don't answer `U2`). Builds
  before 0.4.0 ignore `V2`. A message
  with another version marks the sender in `otherVersion` (shown by `/lefthy beacon status`)
  instead of making them a peer; v1 (0.2.0) and v2 can't see each other. `Parse` validates the
  whole message *before* touching state, so a malformed message doesn't register its sender.
  Free text (subzone, target, level-up text) goes through `B.Clean`: colour codes, `|`, `;` and
  control characters removed, cut at a UTF-8 boundary.

## Finding friends

`Sweep` greets online WoW game accounts (`clientProgram == BNET_CLIENT_WOW`, `isInCurrentRegion`,
`wowProjectID == WOW_PROJECT_ID`) via `BNGetNumFriends` / `C_BattleNet.GetFriendGameAccountInfo`,
once a minute and at most every 10 s after `BN_FRIEND_ACCOUNT_ONLINE`; the same friend at most
every 120 s. Forever reports `WOW_PROJECT_ID == 1` like retail, which is why the handshake exists.
The hellos go into their own queue (`helloOutbox`), sent after one-off messages and states and
before bulk data: a friend list full of WoW players without LefthyTools never holds up a chat line
or a Need answer (they all go within seconds, ten a second). A friend whose hello is still waiting
(sending held up by a throttle or a busy queue) isn't queued again (`helloWaiting`); the sweep
counts it as greeted, so a long hold-up doesn't end in a burst of hellos.
A friend first heard from has no name until the next `Validate` (a second later, or a little more
while Battle.net fills it in): what they sent that needs a name (chat lines, items and answers,
level-ups, deaths, pings, Chronicle days and highlights) waits in its queue for it, up to 10 s
(`Each` in the tick), instead of being dropped.
`Validate` re-reads only the known peers (`GetGameAccountInfoByID`) every 15 s and, coalesced to
once a second, after `BN_FRIEND_INFO_CHANGED`/`BN_FRIEND_ACCOUNT_OFFLINE`; offline peers are
dropped at once. `BN_FRIEND_INFO_CHANGED` fires whenever *any* friend changes zone in any game, so
it must never trigger a full friend-list walk.

## Traffic (never lag the client)

Bulk data (Chronicle's journals and days for friends' graphs, error reports, the versions sent
every 10 minutes, Echoes) goes into a low-priority queue (`B.QueueLow`) that `Drain` only empties
when no one-off message, state or hello is waiting. `B.QueueLow(id, message, onSent, live)`: onSent
is called once it actually went (error reports are kept until then).

**Not in a fight:** while `LT.InFight()` (Core/Core.lua: in combat, for up to 15 minutes unbroken;
the game's combat flag can stick, and then it goes as out of combat) the low-priority queue waits
where it is and goes after the fight, in order, at the usual rate (the token bucket below: ten at
once, then ten a second, no burst). Everything else is unchanged in a fight: one-off messages (chat,
items, pings, level-ups, death alerts), states, hellos and the fight stream. `live` marks what goes
in a fight too: only the fight stream's hello (`O2;h`) and my health (`O2;v`) with a hello answer,
so a friend who comes online during my fight can watch it (a count of the live ones waiting,
`liveLow`, lets `Drain` skip the queue in a fight without looking through it when there are none). A
held message isn't sent and its onSent isn't called; it still counts in `B.Waiting()` and
`B.LowWaiting()`, so Echoes adds nothing meanwhile (it takes its own back out at
PLAYER_REGEN_DISABLED anyway) and an error report isn't queued twice. A friend who goes offline
meanwhile: what waits for them is dropped when `Drain` gets to it after the fight, as before. The
queue is memory only: a /reload in a fight loses what waits, as it always did (error reports stay
saved until they went; Chronicle's days and offers are sent again after a reload). What can pile up
in a long fight is bounded by what queues it: one answer per friend and account (Chronicle's
`Serve`, up to SERVE_MAX records; asked again, the one still waiting is replaced, `B.DropLowFor`),
offers at most once a minute per friend, the versions every 10 minutes, at most 10 error reports
(Echoes queues nothing in combat). Chronicle's answers are the only ones a friend waits for: their
request gives up after 90 s (Sync.lua `PENDING_TIMEOUT`, in every build with journals; without
progress in newer ones). An answer held longer still arrives and its records are kept, but its end
isn't taken (the account isn't marked complete), so they ask again on the next offer: one more
round, not a loop (they only ask after an offer, and mine wait for the fight's end too).

Echoes adds its pages to it only when nothing else waits in any queue (`B.Waiting()`: every
message still waiting) and stays silent for a while after the server said slow down
(`B.throttledAt`, `B.throttleResult`: when, and 3 or 11). A refusal of a message sent past the
queues (Echoes' probe) goes through `B.Throttled(result)`: the same pause as after Beacon's own.
The driver's tick resets its timer before running, so an error in it can't make it run every frame.
The other files' hooks it calls (`B.SharingTick`, `B.StreamHealthTick`, `B.UpdateCalls`,
`B.UpdatePings`, `B.TickReports`, `B.TickUpdates`, `B.RefreshMaps`, and every frame
`B.UpdateMinimap` and `B.UpdateWorldMapGroupPins`) go through `LT.Guard` (architecture.md): one
that fails is reported once and rests, and the rest of the tick, sending included, goes on.

Values that only matter in their newest form (tracked quest `T2`, enemy count `C2`, level
progress `X2`) replace a message of the same kind still waiting in the queue for that friend
instead of lining up behind it (`B.QueueToPeers(message, true)`), so a busy fight or a throttle
can't build a backlog in front of position updates.

The state is checked every `interval` s (1-10, default 3) and only sent when it changed, plus a
heartbeat every 20 s; status events (combat, death, target, zone) send early but at most once a
second. Standing still out of combat costs one ~30-byte message per friend per 20 s. All sends go
through one token bucket (10/s, burst 10). Incoming: at most 20 messages per second per friend
(flood guard), level-ups at most one per 10 s per friend. Peers silent for 65 s (three
heartbeats) are forgotten. A forgotten friend who comes back with anything but a hello gets a
hello from me (low priority, at most every 5 s): their version, tracked quest and level progress
only come in answers, and they don't see me as new, so without it their version stayed unknown
("0.3.0 or older") until one of us reloaded. `/lefthy beacon status` prints sent/received per
minute and throttle hits.

## Positions

Each client can only read its own (`C_Map.GetPlayerMapPosition` works for the player and party
only; nil in instances). The sender converts map coordinates with `C_Map.GetWorldPosFromMapPos`;
a world vector is (north, west) in yards (as in HereBeDragons, and `UnitPosition` returns north,
west, z, instanceID). The receiver converts back with `C_Map.GetMapPosFromWorldPos(continent,
vector, openMapID)`. The minimap needs the own position every frame: `UnitPosition("player")`
doesn't allocate and is used once it has been seen to agree (same continent, < 2 yd) with the map
route; until then the map route is used. Both are Core's (Core.lua): `LT.Position()` (the dots,
the minimap, pings; checked against the map route again after every loading screen) and
`LT.MapRoutePosition()` (the map route alone: what the state message sends).

## World map

Frames of our own on the map's canvas, through `LT.MapOverlay` (`Core/MapOverlay.lua`), never the
map's pins: no data provider, no `AcquirePin`, no hook on the map (forever-platform.md, "The world
map", has the taint chain this avoids). A dot is made with no parent and then put on the canvas,
14 px, scaled as a pin with `SetScalingLimits(1, 1.0, 1.2)` (`Overlay.PinScale`), at the frame
level the map gives `PIN_FRAME_LEVEL_VEHICLE_ABOVE_GROUP_MEMBER`. Mouse motion only (`OnEnter` /
`OnLeave`, no click script), so every click still reaches the map. Dots are kept per friend and
updated in place (released only when a friend disappears, or the map closes), so a hovered dot
keeps its tooltip. Drawn when the map opens or shows another map, again on zoom (the overlay's
watcher compares the map, the canvas and the zoom each frame while the map is open, and nothing
while it's closed), and on Beacon's changes at most twice a second.

**Controller:** the map's own cursor doesn't see our dots any more (it hovers only the map's
pins), so the overlay looks for it itself: every 0.05 s while `SoftCursor` is shown, the dot (or
ping marker, quest icon) within 12 UI units of it shows its tooltip, on `LefthyToolsMapTooltip`
(a tooltip of our own: `GameTooltip` from there would taint the controller UI), following changes
like the mouse's. Not with the right stick's tooltips off (CVar `GamepadDisableTooltips`). The
controller's button is the map's: it doesn't watch or invite.

## Minimap

Plain frames parented to `Minimap` (so Mirage's fade/hide applies), placed with
`SetPoint("CENTER", Minimap, "CENTER", x, y)`: yards to pixels via `C_Minimap.GetViewRadius()` and
`Minimap:GetWidth() / 2`; with CVar `rotateMinimap`, rotated by `GetPlayerFacing()`
(x' = e·cos f + n·sin f, y' = n·cos f − e·sin f, as HereBeDragons-Pins). Forever's minimap is
round (Camelot `Skin.lua`); `GetMinimapShape() == "SQUARE"` clamps to a square. Out of range:
clamped to the edge at 60% alpha, or hidden with `minimapEdge` off. Dots glide from the previous
report to the latest over the time between reports (snap on jumps > 300 yd). The per-frame update
returns at once unless the own position, facing, zoom, a glide or the data changed
(`B.minimapDirty`), and only calls `SetPoint` when the offset changed. Hover via
`SetMouseMotionEnabled(true)` / `SetMouseClickEnabled(false)`, so minimap pings still work.

## Dots on top of each other

Friends standing together would hide each other's dot, and only the top one could be hovered.
`B.Spread` groups dots whose centres are closer than 0.8 x the dot size, measured in screen
pixels (world map: map units x canvas width/height x the canvas' effective scale, dot size =
14 x the pin's effective scale, so it holds at every zoom; minimap: its own pixel offsets, dot
size 10). Each group is spread around its middle: two side by side (0.4 x the size from the
middle), more in a small ring; the order is by gameAccountID, so dots don't swap. Each pin keeps
its group (`pin.group`); hovering any of them shows all of them in one tooltip (the hovered
friend first, the others below with their name as a line), and an open tooltip is rebuilt when
anyone in it changes (`Signature`: the revs of everyone in it). World map: the spread is
recomputed on every refresh and on zoom (the overlay's `"scale"`); friends in my group keep the
offset on their live position (`pin.fanX/fanY`). Minimap: the per-frame update first checks for
any overlap without making tables (`AnyOverlap`) and only then groups; the per-dot records are
reused. The grouping depends only on where the dots are relative to each other, so it's cached
(`SpreadMinimap`: offsets relative to the dot with the lowest key) and reused while those stay
within a pixel: walking, or friends in my group walking together (their dots redraw every frame),
make no tables; only dots moving apart or together work it out again.

## Dots and tooltip

- **Look** (both maps): black ring + class-colour dot (`C_ClassColor.GetClassColor`), masked round
  with `Interface\CharacterFrame\TempPortraitAlphaMask`; dead: the skull
  `Interface\TargetingFrame\UI-TargetingFrame-Skull` (60% for ghosts); in combat: red ring with a
  BOUNCE alpha animation. Restyled only when the friend's `rev` changed.
- **Friends in my group** (`showGroup`, on by default): Blizzard draws its own group dot for them
  (one engine `UnitPositionFrame`, `GroupMembersDataProvider`, frame level
  `PIN_FRAME_LEVEL_GROUP_MEMBER`). Ours stays on top of it: our pins use
  `PIN_FRAME_LEVEL_VEHICLE_ABOVE_GROUP_MEMBER`, the next level up, with a blue ring (combat red
  and the skull still win) and "In your group" in the tooltip. `peer.groupUnit` (party1-4 /
  raid1-40, matched by `UnitGUID` against the friend's `playerGuid`, checked with
  `C_PartyInfo.IsGUIDInGroup`) is refreshed on the tick after `GROUP_ROSTER_UPDATE` and after
  each Battle.net check. Their position is live, not the last Beacon report:
  `C_Map.GetPlayerMapPosition(mapID, unit)` (works for group members) on the world map, updated
  every frame while the map is open (`B.UpdateWorldMapGroupPins`), and `UnitPosition(unit)` on the
  minimap. Off: they're left to Blizzard's dot as before.
- **Tooltip:** name in class colour (+ `<AFK>`/`<DND>`), BattleTag without the number (from
  `C_BattleNet.GetAccountInfoByGUID`, which also gives the current level and zone), level, zone -
  subzone, dead/ghost, in combat / fighting X, tracked quest, and distance + 8-way direction (German: "m" and
  "nördlich" etc.). No race/class (the colour says it). Health can't be shared (secret);
  a secret target name becomes "".

## Death alerts and listeners

`ApplyState` notices a friend going from alive to dead or ghost (only after a first state from
them, so someone already dead when first heard of isn't announced; nor after a blank state, what
sharing off sends: switched on while dead, they may have died before) and returns whom they were
fighting: the target of their *previous* state if it was a combat state. A long fight sends no
new state, so the time since then doesn't matter; dying out of combat (a fall) has no killer. At
most one alert per friend per 10 s (kept in the inbox guard, so `Q2` can't reset it). On the next
tick `Alerts.lua` prints "<skull> Anna died in Duskwood - Raven Hill, fighting Stitches." (English,
like all chat output; zone from Battle.net, subzone from the state) when `deathAlert` is on.

`B.Notify(kind, peer, data)` tells other modules about friends' events on the driver tick:
`"level"` (`{ level }`), `"death"` (`{ where, foe, level }`), `"highlight"` (`{ kind, a, b }`),
`"item"` (`{ itemString, link, offer }`, once the link has loaded and only while shown),
`"chat"` and `"announce"` (`{ text }`, only while shown), and `"online"`/`"offline"` (a friend's name became known more than
a minute after Beacon started / a known friend was forgotten), also when the chat line or toast
is switched off. Register with `table.insert(ns.Beacon.listeners, fn)`.

## How many enemies

In combat the sender counts the enemies that have them on their threat list: nameplate units
(kept in a set from `NAME_PLATE_UNIT_ADDED`/`REMOVED`, the handlers only touch the set) that
`UnitCanAttack` and for which `UnitThreatSituation("player", unit)` isn't nil. Once a second at
most, only in combat and with `share` on; `C2;<count>` goes out when the number changes (a fight
starts at 0, so a fight without nameplates sends nothing). If the game keeps threat secret
(`SecretWhenUnitThreatStateRestricted`, e.g. in some instances) there's no count. Limits: only
mobs with a nameplate (enemy nameplates on, in nameplate range) are counted. Switched on
mid-session, `OnEnable` adds the nameplates already up (`C_NamePlate.GetNamePlates`). Receivers keep
`peer.mobs` until a state without the combat flag clears it; the dot shows the number at its
bottom right, the tooltip "Fighting Hogger and 2 more" / "In combat with 3 enemies".

## Showing and offering items (Items.lua)

Ctrl+right-click on an item shows it to every friend with Beacon; Ctrl+Shift+right-click offers
it (Need / Pass, rolled out). Every modified click on an item (bags, character slots, bank,
loot, merchant, quest rewards, chat links: about 60 callers) goes through Blizzard's
`HandleModifiedItemClick(link, itemLocation)`; a `hooksecurefunc` post-hook there checks
`GetMouseButtonClicked() == "RightButton"` with Ctrl and no Alt (Shift = offer). Blizzard's
handling runs first and untainted; for gear Ctrl+click also opens the game's preview, and Shift
puts the link into an open chat box, as always (that can't be stopped without replacing
Blizzard's function). At most one share every 3 s.

Every way a click can't share says so in chat (Beacon off, "Show items to friends" off, one share
per 3 s, no friends online, a link it can't read: printed with its escape codes), since a silent
click looks broken. `/lefthy beacon show <item>` and `/lefthy beacon offer <item>` (Shift-click
the item into the chat box) do the same without a click, for items no click reaches (bag addons
that don't call `HandleModifiedItemClick`, gamepad); without a location, offers go by bind type.

Any item can be shown (Ctrl+right-click). Only items that can change hands can be offered
(Ctrl+Shift+right-click; `Shareable` in Items.lua); otherwise chat says why.
Bags, the bank and the character frame pass the item's location as `HandleModifiedItemClick`'s
second argument (Handover.lua's sell guard passes its slot's); other callers (bag addons) get the
bag slot under the mouse (`GetMouseFoci`) if it holds this link. With a location:
`IsEquipmentSlot()` means worn, so bound; `C_Item.IsBound(location)` tells the rest, and a bound
item still counts while its loot trade timer runs (a tooltip line matching
`BIND_TRADE_TIME_REMAINING`, from `C_TooltipInfo.GetBagItem`). Without one (chat links, the loot
window) it goes by the 14th return of `C_Item.GetItemInfo`, the bind type: on pickup, quest and
account-bound items aren't shared. An empty slot (no link) is ignored.

- **Messages:** `I2;<item string>[;<call id>]` (what follows `item:` in the link: id, enchant,
  suffix, ...; numeric fields only: a crafted item's crafter GUID, `Player-<realm>-<id>`, is left
  empty, since every build's check takes only digits, `-` and `:`; at most 200 bytes; the call id
  only when offered), `N2;<call id>;<1|0>` (a
  friend's Need or Pass, to the sharer), `R2;<call id>;<name>:<roll>,...` (the verdict, from the
  sharer to everyone: highest roll first, roll 0 = the only Need, nothing = nobody).
- **Referee:** the sharer's client. The call ends after 20 s or when every friend who got it has
  answered (one answer each, no changing it). Several Needs: a roll 1-100 each, ties rolled again.
  Verdicts from anyone but the sharer are ignored.
- **Receiving:** at most one share per friend per 2 s (they send one per 3 s; the margin is for
  their queue and the network); answers and verdicts at most 10 per friend per 10 s. The link is
  built in the receiver's language: `Item:CreateFromItemLink` + `ContinueOnItemLoad` (the client
  asks the server for unknown items), then `C_Item.GetItemInfo`; nothing is shown if Beacon or the
  setting was switched off meanwhile. A chat line "Anna shares [item]." and the whisper sound
  (`SOUNDKIT.TELL_MESSAGE`).
- **The notice** (one frame per call, up to 3 stacked under the level-up toast; a finished one,
  else the oldest, makes room and is unlinked from its call): no box, one line of shadowed text
  (`GameFontNormalLarge` at 1.15) with the item's icon inline: "Anna shares [item]", "Anna offers
  [item]" or "You offer [item]". An invisible button over the line (`SetAllPoints` on the font
  string, so it's as wide as the text) shows the item's tooltip on hover (`GameTooltip:SetHyperlink`)
  and passes Shift/Ctrl-clicks to `HandleModifiedItemClick`; frame hyperlinks
  (`SetHyperlinksEnabled`) are protected in Forever. Offers add a status line, Need and Pass buttons (group loot dice
  and pass icons) and a thin timer bar underneath; the sharer sees the answers live. Results:
  nobody (grey), one Need ("Bob wins!"), or a roll: the bonus roll spinner sound
  (`UI_BONUS_LOOT_ROLL_START` + the looping `..._LOOP`, stopped with `StopSound`) while the numbers
  whirl for 2.5 s, then `..._END`, the final rolls, the winner popping in (scale + alpha
  animation) with `UI_EPICLOOT_TOAST`, and a chat line "Anna wins [item] with 87 (Bob 12).". A
  shown-only item fades after 7 s; results stay 7 s too. All of it runs on Beacon's tick
  (`B.UpdateCalls`), and only while a notice is up.
- **On a cinematic flight** (Misc Tweaks) the interface, notices included, is hidden: a friend's
  share and every offer's outcome also go to the flight's subtitles (`ns.CinematicFlight.Subtitle`),
  and `B.AwaitingAnswer()` (a friend's open offer without my answer) makes the film pause so the
  Need and Pass buttons show.
- Setting `shareItems` switches sending and showing.

### LTC (LefthyTools chat) and announcements (Chat.lua)

- **LTC** (LefthyTools chat, once "LTC"; `/ltc <text>`, also `/l`, `/lchat`; setting `lefthyChat`): `M2;<text>` to every peer;
  everyone prints `[LTC] [Name]: text` (builds before the rename `[Lefthy]`) (orange, the name in its class colour) to the chat
  window, the sender too, like guild chat. At most 5 lines per 5 s are taken from one friend;
  sending at most 5 lines in any 6 s (the second to spare is for the way there). A friend's line plays a very soft tick (`SOUNDKIT.IG_CHAT_SCROLL_UP`
  on the SFX channel, at most every 1.5 s, never for my own; setting `lefthyChatSound`).
- **Sticky, like `/g`:** the box can't get a chat type of ours (`ChatTypeInfo` and
  `hash_ChatTypeInfoList` are Blizzard's; writing to them would taint everyone's chat). Instead
  `/l` (in a chat box: the slash handler gets the edit box) or typing `/l ` (a post-hook on the
  box's `HandleChatType`, `send` 0) puts it in LTC mode for the chat type it showed: a post-hook
  on `UpdateHeader` paints the header "LTC: " in our colour (and the text insets, as Blizzard's
  does), and a plain line is taken in Blizzard's `ChatFrame.OnEditBoxPreSendText` event
  (`EventRegistry`, which calls callbacks through `securecallfunction`, so `SendText` stays
  untainted): sent to LTC, added to the box's history, and the box emptied so the game
  sends nothing. Another sticky chat type typed in the box (`/s`, `/g`, `/p`, `/1`:
  `ChatTypeInfo[type].sticky == 1`) ends it and repaints the header; whispers don't, as in the
  game. Temporary whisper windows keep their own type. Hooks on `ChatFrame1-10EditBox` at login.
- **Tabs and colour:** a line goes through `ShowInChat`: per character `LefthyToolsDB.ltcTabs[GUID] = {
  [window] = true }`; none chosen: `print`, so the main window, as ever. It can't be a real chat type
  (above), and a real channel would take a numbered slot, could be joined by anyone and wouldn't reach other realms.
  So the choice is a `CheckButton` of ours, parented to `ChatConfigChatSettings` (nothing of ours in Blizzard's
  `CHAT_CONFIG_*` lists), for `FCF_GetCurrentChatFrame()`; `/lefthy beacon ltctab` does the same for the tab
  in front. The last one unticked: the main window again, a line is never shown nowhere. `FCF_Close`
  forgets that window. A chosen tab out of sight flashes (`FCF_StartAlertFlash`). `lefthyChatSoundKit`:
  the sound of a friend's line (`LTCSounds`, the game's own; picking one plays it; one it can't play: the
  tick). `lefthyChatColour`
  (hex, Blizzard's `ColorPickerFrame`) colours new lines and the box's header.
- **Mentions** (setting `lefthyChatMentions`, on): a friend's line (live, missed, a call) with my character's
  first name or my BattleTag's name part (`BNGetInfo`, "Me" of "Me#1234"), each at least 3 bytes, as a word
  of its own (no letter, digit or UTF-8 byte on either side; case ignored for ASCII), outside links
  (`|H...|h...|h` is skipped, so a link's text and data stay whole): the name in white, then LTC's
  colour again. It flashes the game's taskbar icon (`FlashClientIcon`) and LTC's tabs out of sight
  (chosen tabs flash for every line anyway; with none chosen the main window's tab flashes for a
  mention), and plays LTC's sound when `lefthyChatSound` is on: even right after a plain line's tick,
  but not twice within 1.5 s. My own lines are never mentions.
- **Lines a friend missed** (`ChatMissed.lua`, setting `lefthyChatMissed`, on): a friend who wasn't online
  when lines were written gets them when they come online, as `[LTC] (missed, 14:05) [Anna]: text`
  ("yesterday 23:50" for the day before), with links rebuilt and mentions as usual, no sound unless
  it's a mention. Only between builds from `LTC_SINCE` on (`B.ReadsLTC(peer)`, Chat.lua; a build that
  doesn't say, or one without its commit count, counts as older).
  - *Who keeps them:* the writer, and every friend who got the line live (a relay: so a line reaches
    a friend who comes online after its writer left), each for their own friends who aren't online
    now (not a Beacon peer): friends seen on such a build in the last 30 days
    (`LefthyToolsDB.ltcFriends`, account -> server time; an account is `LT.Hash32` of the lowercased
    BattleTag, as Chronicle's) who are still Battle.net friends, never the line's writer or me. A friend
    online on an older build gets the line live and isn't kept for; one never seen on a new build
    neither. Lines from friends on older builds are kept by relays too (their writers keep nothing).
    A call goes in as the plain line "Who's in? <text>". Kept in `LefthyToolsDB.ltcHeld`
    (account-wide: another character passes on what this one kept): `{ a, n, c, t, x, f }` (writer's
    account, name, class, server time, the text as LTC sends it to new builds, the friends still to
    get it). The last 24 hours, at most 50 per friend (the newest), 300 in all.
  - *Passing them on* (`B.TickMissed` on Beacon's tick; friends online looked at every 2 s, once per
    peer): `B2;bo;<acct>/<acct>/...` whose lines I keep for you (up to 20 writers); the friend answers
    `B2;bq;<acct>/...` with the writers they take, only their Battle.net friends' and not their own (so
    no one is sent lines from someone who isn't their friend; the others are forgotten for them), and
    with LTC or missed lines off they don't answer, so the lines stay for later; then
    `B2;bm;<acct>;<time>;<class>;<name>;<text>` per line, oldest first, one every 0.5 s through the
    normal queue (in a fight too: it's chat), each forgotten for that friend once queued. The text is
    cut to keep the message within 255 bytes (a long line with a long name; a link cut in half goes).
    Receivers take 80 a minute of these from one friend; a line whose time is more than 24 hours (and
    10 minutes) old, or in the future, from an account that isn't their friend's, or their own, is
    dropped.
  - *Once only:* a line is known by its writer's account and the first 100 bytes of its text, and by its
    time: copies less than 30 s apart (the holders' times differ by the way there) are one. What was
    shown (lines that came live too) is kept in `LefthyToolsDB.ltcSeen` for 25 hours (key ->
    the last 4 times). The cost: the same words from the same friend twice within 30 s show once if
    both were missed; two holders online at once both send (each friend's copy is dropped on arrival).
  - *In order:* several friends send their lists at the same time, so a line isn't shown when it comes but
    collected (`LefthyToolsDB.ltcWaiting`: `{ a, n, c, t, x }` sorted by `t`, then as they came; saved, since
    the holders forget a line once queued, so a `/reload` while they wait loses none) and all are shown once
    no line came and no offer was answered for `QUIET` (8 s), at the earliest `SETTLE` (20 s) after Beacon's
    first tick (friends answer a login one after the other), at the latest `MAX_WAIT` (90 s) after the first
    one, `SHOW_AT_ONCE` (10) a tick. A later copy of a line that still waits gives it the earlier time (a
    relay's is when it got the line). Live lines aren't held back; a friend who comes online after that
    brings a batch of their own, sorted too. With LTC off they wait (25 hours at most).
  - Not handled: a friend who `/reload`s while lines come loses the ones on their way (they're forgotten
    once queued).
- **Who's in** (`ChatCalls.lua`): `/ltc who <text>` (`/ltc` only: `/l who wants to come?` stays a line;
  `/ltc` has a slash command of its own, `LEFTHYTOOLS_LTC`, which passes everything else to `/l`'s).
  Counts as a chat line for the limits. `B2;bw;<call id>;<text>` (id 1-999, per session) to friends on
  new builds, who see `[LTC] [Anna]: Who's in? text [I'm in] [Not now]`; older builds get
  `M2;Who's in? <text>` (the caller's language) and answer by typing. The links are `addon` links
  (`|Haddon:lefthytools:who:in|out:<gameAccountID>:<id>|h`): Blizzard's `SetItemRef` hands them to
  `EventRegistry`'s `"SetItemRef"` event (ItemRefHandlersShared.lua), which ChatCalls.lua listens to; they're
  local lines only. A click sends `B2;ba;<call id>;<1|0>` to the caller (one a second; the last
  answer counts) and says so in chat. The caller's tally line under their own: "Who's in? text: 2 in
  (Anna, Bob), 1 not now (Cedric). [Invite all]", redrawn in place (`ScrollingMessageFrame:
  TransformMessages`, found by its Invite all link's data, at most once a second; a window without it,
  or with the line gone, gets a new line). Answers count only from friends the call went to.
  [Invite all] invites, from the click, everyone who's in, online and not in my group
  (`C_BattleNet.InviteFriend`, as the map's Shift+click). After 15 minutes a call ends: the tally says so
  without its link, and a friend's links answer "The call has ended."
- **Announcements** (`/la <text>` or `/lefthy announce <text>`, quotes optional; setting `announcements`):
  `A2;<text>`; `B.ShowAnnouncement` puts "Name: text" into the notice stack of shared items
  (`call.message`, already "done", `hold` 10 s instead of 7; the line wraps at 700 px), with the
  whisper sound for friends' and a chat line. One per 3 s is taken from a friend; one per 4 s goes.
- Text goes through `B.Clean` (200 bytes): no colour codes, `|`, `;` or control characters. So
  links are packed first (`PackLinks`): an item link becomes `{item:<numbers>}` (`B.ItemString`:
  numeric fields only, as for shared items; trailing empty fields dropped); map pins
  (`worldmap`), professions (`trade`), enchants, spells, talents, mounts, quests, achievements,
  journal entries, currencies, battle pets, transmog, keystones, ... (`LINK_KINDS`) become
  `{<type>:<data>[<text>]<rrggbb>}`: data only letters, digits and `:-_.+/=`; the text without
  textures and atlases (the map pin's icon), brackets, braces or escapes, in the sender's
  language; the link's colour (`|cffrrggbb` before `|H`; none for `|cn` colour names). Any other
  link becomes its "[text]"; colour codes, textures and atlases go; a token cut in half by the
  size limit is dropped. The receiver (and the sender, for its own echo) rebuilds the links:
  `Relink` the listed kinds, in the sent colour or the kind's usual one (an unknown kind stays
  text); a map pin gets this client's `MAP_PIN_HYPERLINK` (icon and text) back, so a click sets
  the waypoint; items from the item cache (`UnpackLinks` via `B.WithLink`, in its own language);
  a line waits until unknown items have loaded. Each friend gets the line their build understands
  (`LinkLevel` from their `V2` version, one queue entry per friend): from 0.5.0-16 everything; 0.5.0-15
  the nine kinds it knows (trade, enchant, spell, talent, mount, quest, achievement, journal,
  currency) as tokens without colour; 0.5.0-10 to -14 items only; older builds, or a friend whose
  version hasn't arrived yet, every link as "[text]", as before link tokens. So no build ever shows
  a token as raw text. Sending such a line names friends who get less than the full line, once
  per friend and build.
  Both go to the cinematic flight's subtitles too. Each setting switches sending and showing; with
  one off, a send says why.

### Hand-over reminder (Handover.lua)

When my offer has a winner, `B.AddHandover` saves `{ itemID, link, winner, guid, at }`
in `LefthyToolsDB.handover`: the item is reserved for them. The winner's GUID comes from their
answer's peer; `winner` is their full name as Battle.net shows it ("Anna Brook"), which is also
who a mail goes to: on the release a mail needs name and surname, and no realm. An offer from
the bags (or bank) records the copy's own GUID (`C_Item.GetItemGUID` of the clicked location) as
`itemGUID`: the reservation follows that copy, so two copies won by two people are two entries, and
the tooltip (its data's `guid`), the bag border and the vendor question only apply to that copy.
Offers without a location (chat links) reserve any copy of the item. Rolled again (same copy, or
same item when copies aren't known), the newest winner replaces the old one (chat says who no
longer has it; a roll nobody wins changes nothing). "Sell anyway" ends a copy's reservation, and
an any-copy one only with the last copy. At most 20 entries, dropped after 7 days at load. A `TooltipDataProcessor` post-call for item tooltips adds
"Won by Anna: still to hand over" to every tooltip of that item ID; it returns right away while
nothing is owed, and post-calls run before the tooltip is sized, so no `Show()` is needed.

- **Bag border:** a post-hook on each bag frame's `UpdateItems` (`ContainerFrameCombinedBags` and
  `ContainerFrameContainer.ContainerFrames`, hooked at login; the mixin is copied into the frames,
  so hooking `ContainerFrameMixin` wouldn't reach them) walks `EnumerateValidItems` and puts an
  orange glow (`UI-ActionButton-Border`, ADD blend) on reserved slots. It returns right away while
  nothing is reserved or marked. List changes and the vendor opening or closing redraw open bags on
  the next frame. The glow is a texture on a frame of ours over the slot (made without a parent, then
  put on Blizzard's item button two levels above it), and the vendor's guard below is ours too; both
  are kept in tables of ours keyed by the button (`borders`, `guards`, weak). Nothing is made on or
  written into Blizzard's button: they were fields on it (`LefthyToolsReserved`, `LefthyToolsSellGuard`),
  and a field of ours in a Blizzard table is read by Blizzard's code as ours (taint). Misc Tweaks' sorted
  bags ask `ns.BeaconReservedSlot(button)` (a reserved copy keeps its own button); the tests
  `ns.BeaconBagMarks(button)` (border, guard).
- **Vendor question:** right-clicking a bag item at a vendor sells it inside Blizzard's own click
  handler (`C_Container.UseContainerItem`), which can't be stopped from outside. So while a vendor
  is open, an invisible button sits over each reserved slot: `SetPassThroughButtons("LeftButton")`
  lets left-clicks and drags reach the slot, `SetPropagateMouseMotion(true)` lets hovering reach it
  (tooltip, highlight). Both are protected in combat, so the button is made out of combat only (if
  either fails, it picks the item up and shows the tooltip itself). A right-click opens our own
  popup (`DialogBorderTemplate`, Escape closes it, not `StaticPopup`, to stay out of Blizzard's
  popup taint): "[item] is reserved for Anna: they won it. Sell it anyway?" with an alert sound.
  "Sell anyway" checks that the vendor is still open and the item still in that slot, ends the
  reservation and sells it (`UseContainerItem` is free to call). Ctrl/Shift+right-clicks go to
  `HandleModifiedItemClick` as usual.
- **Sold another way** (dragged onto the vendor, a bag addon): at `MERCHANT_SHOW` the reserved
  items are counted (`C_Item.GetItemCount`); `BAG_UPDATE_DELAYED` while the vendor is open
  recounts on the next frame and, if one went, warns in chat with an alert sound: buy it back on
  the Buyback tab.
- **Mail:** `MAIL_SEND_INFO_UPDATE` (attachments changed) checks on the next frame: reserved
  attachments for one winner and an empty recipient field fill in `winner` (chat says so);
  another name in the field gets one warning per name and attachment set.

- **Trade:** `TRADE_SHOW` reads the partner (`UnitName("NPC")`, whose second return is a surname in Forever, and `UnitGUID("NPC")`) and, if they
  won something, says so in chat ("Anna won [item]: put it in the trade."). `TRADE_PLAYER_ITEM_CHANGED`
  / `TRADE_ACCEPT_UPDATE` read my slots 1-6 (`GetTradePlayerItemLink`; slot 7 is "will not be
  traded"); `TRADE_ACCEPT_UPDATE` with my side accepted also keeps them as `trade.accepted`, since
  the slots may empty as the trade completes. `UI_INFO_MESSAGE` with `ERR_TRADE_COMPLETE` removes
  the matching reminders (the slots as read, else what I accepted); it can come after
  `TRADE_CLOSED`, so the snapshot lives until the next `TRADE_SHOW`.
- **Mail:** a post-hook on `SendMail` keeps the recipient and the attachments' item IDs
  (`HasSendMailItem` / `GetSendMailItem`; if they're already gone, the attachments as
  `MAIL_SEND_INFO_UPDATE` last saw them); `MAIL_SEND_SUCCESS` removes the matching reminders,
  `MAIL_FAILED` drops the snapshot.
- **Matching:** by GUID when both are known, else by name, ignoring case, realm and surname (`strcmputf8i`); if the game won't say
  (a secret value), the item counts as handed over. Given to anyone else (traded or mailed), the
  reservation of what went ends too, a second later (a trade's items may still be in the bags):
  one for a known copy if that copy is no longer in my bags (`InBags`: the bags' slots by item
  GUID; I may have given another copy), else one for any copy. Chat says so ("[item] went to Bob,
  not to Anna who won it: no longer reserved."). A note that stayed would stick to the item's
  other copies, and crafted items are all alike.
  Chat output waits for the next frame (`C_Timer.After(0)`), never inside the event handler.
- **Beacon off:** borders, vendor guards and the question go (`B.HandoverRefresh` on the next
  frame after switching), and the warnings, trade nudges and mail help stay quiet; trades and
  mails to the winner still end reservations, and they come back when Beacon does.
- `/lefthy beacon handover` lists what's owed, `/lefthy beacon handover clear` (or the Clear
  button "Hand-over reminders" on Beacon's settings page) forgets it.

## Level progress

`B2;bl;<level>`: my level, once a second if a friend hasn't got this one, only to builds from 0.7.0-1 on (`LEVEL_SINCE`,
Sharing.lua), again after their hello, and every 5 minutes (a friend drops it if it arrives before Battle.net shows my new
character's name; messages can get lost). Battle.net's `characterLevel` was 0 on the release and is often wrong since, so the real
level wins: `B.TellLevel` sets `peer.toldLevel` (and `peer.level`) from `B2;bl`, `L2` or the group, and `CopyInfo` keeps it until
they change character. Only a friend who hasn't told theirs (a build before 0.7.0-1, and no level-up or group yet) shows Battle.net's.

`X2;<percent>`: whole percent of the current level (`UnitXP / UnitXPMax`, at most 99), empty at
max level (`IsPlayerAtEffectiveMaxLevel`) or with `share` off. `PLAYER_XP_UPDATE` and
`PLAYER_LEVEL_UP` only set a flag; the tick checks at most every 2 s and sends only when the
message differs (a kill rarely moves the whole percent). Hellos are answered with it. Tooltip:
"Level 20 (64%)", or just the level without it.

## Health

`O2;v;<percent>` (StreamNet.lua; a fight stream word, so builds before it ignore it, and the
last free kind letter, B, stays free): my health as the fight stream estimates it
(StreamHealth.lua), in steps of 5, empty when not known or with `share` off. To every friend, not
only watchers: on Beacon's tick (`B.StreamHealthTick`, looked at every 0.5 s) when it changed, at
most every 2 s, a waiting one replaced (`B.QueueLatest`); hellos are answered with it. Kept as
`peer.health` (0-1; `B.PeerChanged` so open tooltips follow). `B.HealthText(peer)`: "~80% health",
green from half, yellow from a quarter, red below; nothing while not known or dead. Shown on an
existing line, never one of its own: beside the level in the dot's tooltip, and in
`B.FriendLines` / `B.FriendRows`' first line (the AFK screen, Chronicle's Friends hover, the
cinematic flight's bars).

## Tracked quest

The quest a friend is on, for the tooltip: the super-tracked one (`C_SuperTrack.
GetSuperTrackedQuestID`, the arrow), else the first on the tracker
(`C_QuestLog.GetQuestIDForQuestWatchIndex(1)`), as `T2;<questID>;<done>;<title>;<objective>`:
done 1 = ready to turn in (`C_QuestLog.IsComplete`), objective = the first unfinished one's text,
title and objective cleaned to 64 bytes; `T2;0;;;` = none, or `shareQuest` off. Its own message
rather than more `S2` fields: older builds parse `S2` strictly and would drop the whole state.
`QUEST_LOG_UPDATE` (which fires often), `QUEST_WATCH_LIST_CHANGED` and `SUPER_TRACKING_CHANGED`
only set a flag; the tick builds the message at most every 2 s and sends it only when it
differs from the last one. A hello is answered with it too. Tooltip: "Quest: <title>" in gold,
then the objective or "Ready to turn in", and "You have this quest too" when it's in my log
(`C_QuestLog.GetLogIndexForQuestID`).

## Map pings

Alt+click on the world map (or `/lefthy beacon ping` for where you stand) sends
`P2;<continent>;<north>;<west>;<uiMapID>` to every peer: the world position as in the state
message, and the zone for its name (`C_Map.GetMapInfoAtPosition` picks the zone under the cursor
on a continent map; receivers name it with `C_Map.GetMapInfo` in their own language). The click
is read from `GLOBAL_MOUSE_DOWN` (`Overlay.OnMouse`, registered only while the map is open), when
the mouse is on the map's canvas (`IsCanvasMouseFocus`, or one of our frames there, or a Blizzard
pin that takes no clicks: the click goes through them), with `GetNormalizedCursorPosition`; so
Blizzard's click handling (canvas click handlers, navigation, zoom) runs on its own, untouched.
Mouse *down* because mouse up may zoom into the zone and move what's under the cursor. Not a canvas
click handler and not a hook on the scroll container: both run inside Blizzard's click code, which
would carry on tainted. The click on a friend's dot (watch, Shift+click invite) is read the same
way.
Own pings at most every 2.5 s (else "not so fast"); received ones at most one per friend per 2 s, malformed ones
dropped by `Parse`.

Every ping (`B.pings[gameAccountID or "me"]`, a newer one from the same sender replaces it) shows
for 60 s on the world map (frames of our own like the dots, 20 px) and the minimap
(frames placed by `Dots.lua`'s minimap update through `B.MinimapOffset`, the same projection and
edge rule as the dots): the game's "look here" ping icon (`Ping_Marker_Icon_NonThreat`; a plain
round marker if the atlas is missing) over a ripple in the sender's class colour (scale + alpha
animation, first 10 s), fading out over the last 10 s. Hover: whose, how old, zone, distance.
Receiving prints "Anna pinged a spot in Elwynn Forest: see your map. [Map Pin Location]" and plays
`SOUNDKIT.MAP_PING`; the last part is the game's own map pin link for the spot on the zone map
(`worldmap:<uiMapID>:<x*10000>:<y*10000>`, text `MAP_PIN_HYPERLINK`; left out where
`C_Map.CanSetUserWaypointOnMap` says no), so a click sets the waypoint arrow there and opens the
map. Alt+click on my own marker (the click handler checks whether the `"me"` marker is under the
mouse first; the markers take only mouse motion, so the click reaches the map) or
`/lefthy beacon ping clear` takes it back: removed here and `G2` to everyone, whose clients drop
my ping (and one still waiting for their tick). My marker's tooltip says so. `B.UpdatePings` on the driver tick expires and fades them and redraws the open
map when the list changed. Setting `pings` switches sending, showing and the Alt+click off (the
listener stays, it checks the setting); switching it off also removes the markers up at the time. A
friend who's forgotten (`Q2`, offline, silent) takes their marker along.

## Level-ups

`PLAYER_LEVEL_UP` → `L2` to every peer with the own `dingText` (empty = each receiver's localized
default "{name} reached level {level}!"; the text is edited in a settings text field or with
`/lefthy beacon ding`). Receiving: a toast (own frame, `GameFontNormalHuge`, top centre, 5 s +
1.5 s fade), a chat line, and the sound picked on the "Level-up sound" slider (`dingSoundKit`, `Builder:Choice`),
falling back to 18019 (`UI_BNET_TOAST`) if `PlaySound` returns false. `{name}` becomes the
class-coloured name, as Battle.net shows it: with the surname WoW: Forever gives every character.
My own lines (the preview, my LTC echo and announcements, my ping marker) name me the same way
(`B.MyName`: `UnitName`'s two returns), and `B.IsMe` takes either form (a roll's verdict). Sounds offered are ones Forever's own UI plays, so the client has them: boss
defeated fanfare 50111 (default; `BossBannerToast.lua`), world quest complete 73277, legendary
loot 63971, epic loot 31578, scenario complete 31754, garrison follower chime 46893. Not offered:
the level-up fanfare 888, which sounds like the player levelled. Picking one plays it on the next
frame.

## Error reports (Reports.lua)

For whoever looks after LefthyTools: they switch on `collectReports` ("Collect my friends' error
reports", off by default), and their client says so with every hello answer (`Y2;1`, after `V2`)
and to everyone when it's switched (`Y2;1` / `Y2;0`, from the tick). Receivers mark that peer
`collects`. No name or BattleTag is built in.

Sending (`sendReports`, on by default): every LefthyTools error new this session
(`LT.Errors.listeners`, told on the next frame) becomes a report on the tick: a context line
(LefthyTools version and `LT.FILES`, WoW build, client language, realm, faction, level and class),
kind, count, first time, message and stack. `/lefthy report <what happened>` adds a hand-written
one: the player's words, the context, Beacon on/off and friends with their versions, the last 8
links clicked (a post-hook on `SetItemRef`: the link and, for professions after 2 s,
whether `ProfessionsFrame`/`TradeSkillFrame` opened; for map pins whether a waypoint is set) and
how many errors are kept. Reports wait in `LefthyToolsDB.reportsOut` (at most 10, across
sessions) until a collector is online; every 2 s the tick sends waiting ones to every collector
online, oldest first and each one whole, as `Z2` parts (up to 16 of 180 bytes; colour codes, `|`
and `;` removed, newlines as `^`) at low priority, at most 45 parts in any 65 s (collectors take
60 a minute from each friend; the count is saved, `LefthyToolsDB.reportParts` with `GetTime()`,
which goes on over a /reload), and prints "N report(s) sent to Anna" (", M more in a moment"). A
report stays in `reportsOut` until its last part to a collector has actually gone (`QueueLow`'s
onSent): a /reload or the collector going offline first doesn't lose it; one not gone after 120 s
is sent again, unless its parts still wait in the queue (`B.LowWaiting`: a long journal sync ahead
of them, a fight, the server holding everything back), so a collector never gets it twice. An overlong report is cut without splitting a UTF-8 character.

Profession links get a closer look, since the game handles them itself: Blizzard's UI only passes
a `trade:<GUID>:<spell>:<skill line>` link to `ItemRefTooltip:SetHyperlink`, the client asks the
server for the linker's recipes and the profession window opens when they arrive; if the server
says no, nothing happens and no Lua error is raised (items and spells, shown from the client's
own data, aren't affected). On such a click Reports.lua notes the linker's server id (from the
GUID) against mine, whether this client knows the linker (`GetPlayerInfoByGUID`), the linker's
realm and faction if they're a Beacon friend (Battle.net game account info), my realm, faction,
combat and modifier keys, and listens 3 s to `UI_ERROR_MESSAGE`, `UI_INFO_MESSAGE`,
`CHAT_MSG_SYSTEM` and the trade skill events; on `TRADE_SKILL_DATA_SOURCE_CHANGED`, `LIST_UPDATE`
and `SHOW` it also notes what `C_TradeSkillUI` holds right then (linked, how many recipes, the
profession, ready) and which profession window exists. If no profession window opened from a link that
should have opened one (not mine, on my server id), that's a report by itself (once per session): from
another realm nothing ever opens, and my own link is closed again (seen in game, also on the release). An
`enchant:` link shows a tooltip, so it's only listed. `/lefthy beacon status` lists each friend's realm and faction
and mine, to compare who can open profession links with who can't. Found so far (1.60.1.70291):
links from another realm (ClassicBetaPvE2 vs Classic Beta PvE) open nothing; even a player's own
link, in any chat, goes `DATA_SOURCE_CHANGED`, `LIST_UPDATE`, `CLOSE`, `CLOSE` without
`TRADE_SKILL_SHOW`: the game closes it again, not LefthyTools (nothing of ours closes profession
windows). The probe is to show whether the recipes are there for that moment (then a window of
our own could list them). Sending a link other than an item to a
friend on a build before 0.5.0-16 (links arrive as tokens, shown as text there) names them once.

Collecting: parts are put together per sender and report id (in any order; at most 60 parts per
friend per minute); complete ones, or after 120 s with "[part n of m missing]", are kept in
`LefthyToolsDB.friendReports` (newest 40) with the sender's name and time, and a chat line says
so. `/lefthy reports` (or the settings button) shows them newest first in a copy box, with Clear.
Not collecting: parts are ignored.

**Already fixed:** friends on old builds keep hitting errors fixed since, so a collected report is
looked up in `B.FIXED_ERRORS` (Reports.lua): a plain-text `pattern` found in the report's error
line (its third line, after the context and "kind, count"), optionally `also` anywhere in the
report (where it happened, e.g. `SettingsPanel` for an unnamed blocked call), the first build
without it (`fixed`, `X.Y.Z-N-gHASH` so `LT.CompareVersions` reads it), `sure` (false: worded
"should be fixed") and what it was in English and German. `B.FixedFor(text)` matches only
`Error:` reports from a build before the fix. The sender is then told in one line, unless their
build (`peer.version`, from `V2`; the report may have waited since an older session) has the fix
already: once per friend (by name), fix and day (`LefthyToolsDB.fixedTold`, keys of other days
dropped when one is added), never while I'm `LT.InFight()` or their state says combat (it waits),
one line every 5 s at most, only while `collectReports` is on (switched off, what waits goes); the
collector gets a chat line saying whom it told. How it gets there (`B.FixedMessage`):

- **Older builds** (before `FIXED_SINCE`, or a build not known yet): an LTC line, `M2;<text>`, in
  the language the report names (deDE: German), e.g. "LefthyTools note: the error you reported (a
  blocked action in Blizzard's settings panel) is fixed in build 0.7.0-34. Update with
  Update-LefthyTools.cmd and restart the game." `M2`'s parsing (Protocol.lua) and showing (Chat.lua
  `ReceiveChat`: "[LTC] [Name]: text", cleaned to 200 bytes) are the same in every build that sends
  reports, back past 0.7.0-24, so they show it as it is: no `;`, `|` or braces (no link tokens),
  at most 200 bytes (tests check every entry in both languages). It needs their LTC on (the
  default); with it off they see nothing.
- **Builds from `FIXED_SINCE` on:** `B2;bf;<build>;<1|0>;<what>` (Beacon's own word, like
  `B2;bl`; older builds ignore an unknown `b` word), taken only from a friend who `collects`, at
  most one per 3 s, and only while my build is older than `<build>`; printed on the tick as a
  Beacon line in English like all chat output ("the error you reported (...) is fixed in build
  0.7.0-34 (you have ...). Update with Update-LefthyTools.cmd and restart the game.").
  `FIXED_SINCE` must not be lower than the first build with this code (a build between would get a
  word it ignores); a higher one only means more friends get the LTC line.

Listed so far (from `git log v0.7.0..`): `ADDON_ACTION_FORBIDDEN: IsUserOAuthed()` (Blizzard's
settings panel, fixed in 0.7.0-34 when the settings moved to a window of our own), and as "should
be fixed" the same build's `ADDON_ACTION_FORBIDDEN: UNKNOWN()` and `ADDON_ACTION_BLOCKED: Frame:...`
with `SettingsPanel` in the report, and `ADDON_ACTION_BLOCKED: UNKNOWN()` (the fight stream's item
and interact range checks about a friendly player's nameplate in a fight, 0.7.0-62: Blizzard's rule since
10.2.0 blocks those in combat for units you can't attack. First put down to the combo point dots, then, wrongly,
to enemies (0.7.0-52 / -60 dropped enemies' distances in fights for nothing); every report's stack went through
StreamSense's friendly-player branch). A fix that removes an error with recognisable text gets
an entry here.

## Fight stream (Stream*.lua)

A small live view of a friend's fight from above: them in the middle on the map of the place, the
mobs around them (how far, which way, who attacks, who casts), what they're casting. Watch any
friend who shares (`streamShare`, "Friends can watch my fights", on by default): `/lefthy stream
watch <name>`, a click on their world map dot (`streamMapClick`), or a cinematic flight
(`streamFlights`). Files:

- `Stream.lua`: asking the game (`B.Stream` = `S`: `S.Api`, `S.Value`, range checks, `S.Bounds`,
  `S.YardsFrom`, `S.CreatureOf` = Core's `LT.CreatureOf`), what a mob is called (`S.LevelText`, `S.MobTitle`,
  `S.ClassLabel`), the test (`/lefthy stream test` / `results`), the commands.
- `StreamHealth.lua`: health, estimated: yours (`S.Health()`, while Beacon is on) and the mobs'
  (`S.MobHealth`, `S.MobMaxOf`, while the sensor runs); below.
- `StreamSense.lua`: the sensor, your own picture (`S.Sensed()`), looked at every 0.5 s while
  someone needs it (`S.SenseNeed("me" | "stream", on)`: your window, friends watching you).
- `StreamBattle.lua`: the battle row under the spells (their model and the mobs they fight, the
  fight played on them; below).
- `StreamMoments.lua`: what happens to them, in a window (`S.Happenings`: each moment once, as
  numbers floating up, `S.Float`; loot and rare finds; kills) and the line after a fight
  (`S.FightLook`).
- `StreamView.lua`: the windows (`S.OpenView("me" | "preview")`, `S.OpenFriend(id, origin)`,
  `S.CloseView`, `S.ToggleFriend`, `S.CloseFlightViews`).
- `StreamMap.lua`: the map under a window's radar (`S.MoveMap`, every frame).
- `StreamPreview.lua`: the preview's made-up fight (`S.FeedPreview(view)`, its next picture).
- `StreamNet.lua`: between friends (protocol below), the "being watched" dot, flights.
- `StreamButton.lua`: the spyglass minimap button (below).

Known from the API docs (1.60.1): `UnitHealth`, `UnitHealthPercent` and `GetRaidTargetIndex` are
always secret, `UnitPosition` answers for group members only, the combat log is closed to addons.
Found by the tests on Forever (`/lefthy stream test`: 60 s of notes on what answers, in and out of
combat, kept in `LefthyToolsDB.streamTests`, the last 3): range checks answer in combat (harmful
spells you know, two per range, melee as 5 yd; items of known range via `C_Item.IsItemInRange`:
8149 5-10 yd (used as 8), 17626 11-20 (15), 10645 20, 13289 20-28 (24), 835 30;
`CheckInteractDistance` 3/2/1 = 10/11/28 yd); every way to measure where a nameplate is on the
screen fails ("Can't measure restricted regions"); a mob has a nameplate only while it's on your
screen; your own place and facing are exact; nameplate size doesn't tell distance; in combat the
game keeps your target's nameplate up while it's behind you. So distances come from the range
checks (beyond 30 yd: on the rim, "more than 30 yd away"; 40 yd is the outer ring) and directions
are **learned**. The sensor reads its range checks when it starts, and again when your spellbook
changes while it runs (`SPELLS_CHANGED`, `LEARNED_SPELL_IN_SKILL_LINE`: a spell learned, a new rank,
a talent): once for a burst of them, at the first look 1 s after the first one, and only out of a
fight (nothing is learned in one, and the event may come for other things then).

**Learning a direction** (StreamSense.lua): each mob is a cloud of 48 possible places in the world
(by GUID); every look keeps the places that fit: the distance band (2 yd slack); a nameplate = on
screen = within 50 degrees of your facing (your target's nameplate never counts); the soft target
within its arc (`SoftTargetEnemyArc` 0: 15 degrees, 1: 35, 2: tells nothing); your target without
a nameplate though nearer than `nameplateMaxDistance`: outside the view; a harmful spell of yours
that went off at your target (`UNIT_SPELLCAST_SUCCEEDED`): in front (110 degrees); "Target needs to
be in front of you" / "You are facing the wrong way!" (`UI_ERROR_MESSAGE`): behind (both count for
1.5 s). Moving and turning narrow the cloud (a mob that stays on screen as you turn right is on the
right). Places drift 1 yd per look (3 yd closer for one attacking you); fewer than 6 fit: start
over. The dot sits at the cloud's middle; how closely its places point one way is how sure (faint
while unsure). Mobs that left the screen stay 8 s, fading, outside the view. The camera is assumed
to look where the character faces. In an instance (no place) it learns by turning only. The
picture also has your cast (`UnitCastingInfo` / `UnitChannelInfo`, read every look and at once on
the cast events), your last 5 spells, power (`UnitPowerType`: mana, rage, energy, focus) and form
(`GetShapeshiftForm`).

**Health, estimated** (StreamHealth.lua, `S.Health()`, `picture.health`). `UnitHealth` is always
secret, but what changes it isn't (the test in game, 1.60.1.70425): `UNIT_COMBAT` on the player
gives every hit and heal with its amount (also in combat; `MISS`, `DODGE` with 0), and
`UnitHealthMax` answers (it's secret only where `C_Secrets.ShouldUnitHealthMaxBeSecret` says so;
then the last one known stays, also across a `/reload`: `LefthyToolsDB.streamHealthMax[GUID] =
{ max, level }`, used at the same level). So what you lack is added up from hits (`WOUND`) and heals
(`HEAL`), between nothing and the maximum (overhealing does nothing). Checkpoints set it right
again: out of combat health comes back in ticks (`UNIT_HEALTH` without a hit or heal at the same
moment; one that came first is given back), and when none came for 4 s you're full (180 s out of
combat: full anyway); dead is empty; alive again about half; a level-up full. Unknown after a
`/reload` until the first checkpoint (a `/reload` in combat: until after the fight; seen in game),
and while no maximum is known (`S.HealthWhy`: "wait" or "max"). What a tick gives starts as a guess (3% of the maximum) and
is learned from each full regeneration (what you lacked when the ticks began, over how many).
Changes in combat without a hit or heal (drains, some regeneration) aren't seen until the next
checkpoint. It runs while Beacon is on (`S.LifeStart` / `S.LifeStop`), not only while someone
watches, so it's known when someone starts. Mob casts, for comparison, are secret through and
through (`UnitCastingInfo`: name, times, interruptible; tested on the target), so a mob's cast
comes from its events instead: `UNIT_SPELLCAST_START` / `CHANNEL_START` of a nameplate or your
target begin it, `STOP`, `CHANNEL_STOP`, `INTERRUPTED`, `FAILED` end it (10 s at most), kept per
mob key while the sensor runs; such a mob is casting "a spell" (no spell ID goes out, so a
friend's client says "a spell" too).

**When the game hides what a hit takes** (StreamHealth.lua, `S.AmountsHidden`). Since build
1.60.1.70755 `UNIT_COMBAT`'s amount is secret (tested in game, 70790); the unit and the kind of hit
aren't. Also secret in combat: `UnitHealth`, `UnitHealthPercent`, `UnitHealthMissing` for me and my
target, my target's `UnitHealthMax` and a status bar's value, fill width and position when it holds
a secret. My own `UnitHealthMax` answers. The combat log can't be registered (a `ForceTaint_Strong`
"blocked" dialog: don't try it). What's left is `C_DamageMeter.GetCombatSessionFromType(1, kind)`:
secret in combat, exact once out of it, the last fight only, also with Blizzard's meter switched off
(all seen in game). So a hit with a hidden amount counts as a usual one: its weight (crit 2, crushing
1.5, glancing 0.7, a `WOUND` flagged as avoided 0) times the average in
`LefthyToolsDB.streamHitSize[GUID]` = `{ dealt = { size, fights }, taken = ..., heal = ... }`, the
last 5 fights, kept per character; until learned 6% of my maximum for a hit on me, 25% for a heal, and
a sixth of a mob's health for a hit on it. An estimate stays at 5% while its owner lives. From
`PLAYER_REGEN_DISABLED` a fight counts its hits; 1 s after it (once more 2 s later if the meter doesn't
answer) `ReadFight` divides the totals by them, sets `life.missing` right (what I lacked before it,
plus what I took, less what I healed; alone the meter's healing, in a group the count) unless I died,
and when I killed the one mob I hit, alone and seen from full, teaches its kind's ratio (`LearnKind`, as
a readable amount would). A group's total and hits are everyone's, so a hit's average is too; on me only
my `isLocalPlayer` entry counts (not yet tested in a group). A session longer than the fight is left
alone. Hits on my target count while the sensor is off too, so what a hit takes is known when someone
starts watching. No meter: just the estimate. An amount that can be read is used as before.

**What happens to you** (StreamSense.lua, `picture.moments`, while the sensor runs): hits and
heals from `UNIT_COMBAT` (added up per look; big: 15% of the maximum or more), what you avoided
(`MISS`, `DODGE`, `PARRY`, `BLOCK`, `RESIST`, `IMMUNE`, `EVADE`, `DEFLECT`, `REFLECT`, `ABSORB`; a
`WOUND` of 0 by its flag), XP (`PLAYER_XP_UPDATE`, the difference; with the mob it came from when
a `PARTY_KILL` was within 1.5 s, either way round), your killing blows (`PARTY_KILL` with you as
the attacker) and loot of green and better (`LT.OwnLoot`, Core.lua: the same reading of
`CHAT_MSG_LOOT` that Chronicle counts). Amounts hidden: a hit is a moment with amount 0 (`w0`, a crit
`W0`; its animation plays without a number, builds before this one float "-0"), a heal none, and what
you avoided comes as ever. Each moment gets a number (1-99, going round) and stays
2.5 s in the picture.

**Mobs' health, estimated** (StreamHealth.lua, `mob.health`, while the sensor runs). A mob's
`UnitHealthMax` is secret too (seen in game), but `UNIT_COMBAT` on your target and on nameplates
gives every hit and heal on it with its amount, anyone's (seen in game; a hit comes for both its
nameplate and `target`: counted once, by GUID, time and amount). What it lost is added up per GUID
and set back to nothing whenever it's seen out of combat (full; also after evading). Its maximum:
what a normal mob of its level usually has (`EXPECTED_HEALTH`, from ExpectedStat.db2's
CreatureHealth for classic content, levels 1-63, via wago.tools; checked in game: a kind had 620
at level 20 against 629 there, another 874 at 22 against 731) times its kind's ratio to that,
learned: a mob seen out of combat before its fight and then dead (seen dead at a look, or a
`PARTY_KILL`) lost all of it. One ratio per creature ID serves all its levels (per level, mobs a
level apart stayed unknown): `LefthyToolsDB.streamMobHealth[<creature ID>] = { ratio, kills }`,
the average of the last 5, kept for good, each player's own (not synced: friends get the percent).
0.5.0-119/120 kept `["<creature>:<level>"] = { maximum, kills }`: turned into ratios when the sensor
starts. Beside it **the classic database's health** (the Bestiary's `LefthyTools_DropData`,
`ns.Bestiary.Health`, see bestiary.md; nothing while the Bestiary or its `dropData` setting is off,
or without the add-on; loaded the first time a maximum is asked for). Which one (`MobMax`, also
`S.MobMaxOf` -> maximum, `"learned"` / `"database"` / `"usual"`): a ratio learned from 2 kills or
more (it's measured on Forever, the database is classic), else the database (a level outside the
creature's range there: its nearest end scaled like a usual mob, `EXPECTED_HEALTH`; a boss's "??":
its highest level's), else a ratio from 1 kill, else a normal (or trivial) mob is taken as usual
(ratio 1); an elite, rare or boss known by none isn't known. So elites and rares in the database
get a percent from the start, and the battle row's numbers too. Learning stays against
`EXPECTED_HEALTH`, the database doesn't change it. Not seen: hits while it has neither a nameplate
nor is your target; a killing blow counts in full (a little high). Mobs not looked at for 5 minutes
are forgotten, and so are hits on units never looked at (every nameplate's are counted as they come:
a player's, mobs past the ones looked at) and mob casts not seen to end.

**Players.** Your group (`party1-4` / `raid1-40`): `UnitPosition` answers for group members, so
they're placed exactly, no learning (`Group`: same continent, within 120 yd, the nearest 8; beyond
the 40 yd ring on its rim, the tooltip says the exact yards); name, level, class, dead, in combat,
casting or channelling (like a mob, `UnitCast`). Other players with a nameplate: enemy ones come with the hostile nameplates (`UnitIsPlayer`
marks them), friendly ones (friendly nameplates on, not in your group, at most 6) are learned like
mobs (their range checks: whatever answers for a friendly unit). In the window a player's dot is
in their class colour with a ring: blue your (their) group, white friendly, red enemy; group
members always named. The bottom line counts enemies only. Over the network: flags `p` (player),
`f` (friendly), `g` (group: exact) and `O2;u;<id>;<level>;<classFile>;<name>` instead of the
mob's `n`: builds before it ignore `u` and show such a player as an unnamed mob.

**The window** (StreamView.lua; 250 x 432 at scale 1): the map under a radar (StreamMap.lua), north
up, to scale (2.55 px per yard for rings, dots and map): the minimap's own terrain tiles where
`Data/MinimapTiles.lua` has one under them (the continents and Zephras Isle, map 2991: `world/minimaps/<continent>/mapX_Y.blp`, 256 px for
533.33 yd, X = floor(32 - west / 533.33), Y = floor(32 - north / 533.33), the 3 x 3 around; `node
tools/update-minimap-tiles.js` from wago.tools' file list; the open sea has none: the first version
showed an empty map there), else the world map's art of the zone with what you've explored of it,
as your world map shows it (`LT.MapArt`, Core/MapArt.lua, like the Bestiary ledger's map:
`C_Map.GetMapArtLayers` / `GetMapArtLayerTextures` laid like `Blizzard_MapCanvasDetailLayer`, the
explored overlays like `MapExplorationPin`; the zone's yards from its corners,
`C_Map.GetWorldPosFromMapPos`; yours also on a friend's stream: the game tells only your own; laid
when the zone changes, the window opens or you've explored more, never per frame) while the radar
sees some of it (the place on it or less than the outer ring off it), else plain rings (never an
empty map); cut round, a little darker. In the middle an arrow turning with their facing (a
skull when dead, the name greyed). A dot per mob (red: attacking them, orange: in combat, grey:
not; gold ring: elite, silver: rare; white ring and a yellow name: their target; purple glow:
casting; a skull that fades: dead; faint: direction unsure), names for the 4 nearest and the
target with their level ("??" where the game says -1: a boss, or far above; `S.LevelText`), a
tooltip per dot. Top: name (class colour), where, thin bars for health (green,
estimated: "~80%" beside it in steps of 5, the tooltip says how; none from builds before it) and
power (health not known: an empty bar and a grey "~?", the hover says why: not known yet, the
maximum hidden there, or a friend's build too old to send it: older than 0.5.0-114 by
`peer.version`), the form's icon, "LIVE" (a breathing red dot) or "DEMO", under it their kills since the
window opened ("3 kills"). What happens to them floats up from their model in the battle row
(below), each moment once (its number, remembered 6 s): hits in red, heals in green (bigger when
big), a miss or dodge in the game's own word, XP in violet from the mob it came from (else from
them), loot rising through them with its icon and name in its quality's colour (3.5 s; an item the
client doesn't know yet is asked for and says "an item"). At most 10 at once. **Rare finds**
(`RareChance`: the database's drop chance pops up with the item): a loot moment carries only
the item and its quality, so the watcher's client works the chance out, nothing more goes over the
network. Where it may have come from: the mobs killed lately (kill and XP moments with a mob, the
last 45 s, at most 8; a creature ID from the picture's mob, else your own GUID, else a friend's
`O2;c` names, `S.FriendCreature`, kept after the mob left their frames) and the dead mobs in the
picture now. Of those the one likeliest to drop it counts: the Bestiary's classic database
(`Bt.Known(creature).items[item]`), else your own record of that kind with 10 kills or more
(`Bt.Mob`, `Bt.Chance`). Below 2%: ", 0.4%" after its name in gold (`Bt.Percent`), the float a little
bigger and 5 s. Looked up when the moment comes; the classic database loads the first time it's
asked (as for the Bestiary's window). The Bestiary switched off: plain loot. The preview's Malachite
carries a made-up 1.28% (the classic database's for a Defias Bandit). Under the radar: the spell being cast with its bar, the
last spells fading over 12 s. Bottom: "2 on Anna · 5 near · X casts Y"; a friend's stream with no
frame for 6 s says "Waiting for Anna's stream...". **After a fight** (`FightLook`; it stays in the
stream, nothing in chat) a line takes the bottom line's place: a fight seen
from its start (a picture out of combat, then one in combat; one going on when the window opened,
before a friend's first frame or before your sensor's first look, isn't summed up: its numbers would
be short) is followed per window: how long, its kill moments, its XP moments, the lowest
`picture.health`. Out of combat or dead it ends; 1 s later (the last kill's XP can come a moment
after the combat flag goes; in combat again meanwhile: the same fight, pulled on) the line shows
for 6 s, fading in and out while the bottom line and the hint fade the other way: "38 s · 3 kills ·
420 XP · lowest ~10%" in gold (the health in steps of 5, like the bar), only what's known; a death:
"Died after 38 s · ..." in red. Shorter than 4 s with no kill, XP or death: no line. The preview's
fight ends at 21.5 s of its 24 s loop. Under the spells, **the battle row**
(StreamBattle.lua; below). In it **the foes**: up to four mobs (more: "+2" at the right)
fighting them or their target (`S.Foes`: not dead, not players; `mob.engaged`: they're on its
threat list, `UnitThreatSituation("player", unit)` not nil, or it attacks them; flag `h`, and from
builds before it "attacking"; a mob merely in combat may fight someone else and isn't shown; the
target first, then the ones attacking, then the nearest), each the whole mob
(`PlayerModel:SetCreature` with the creature ID from the GUID, portrait zoom 0, turned -0.45 rad
towards their model, `RefreshCamera` once loaded, moving: ready while it fights, lying once dead;
38 x 50 px; checked in game: a creature the client never saw loads too). A model's camera is set for the size it loaded at (smaller, the window showed an
empty box): it loads again when the slot's effective scale changes (the grip, the UI scale) and
when the window opens. A creature this client hasn't met loads nothing at first (in game: the first
`SetCreature` of an unseen creature gave no model, the next one did, once the game had asked for
it), and nothing tries again by itself: a slot without a model (`GetModelFileID`, or no
`OnModelLoaded` yet) asks again every second, 5 times, and shows a faint question mark with the
mob's initials ("DB") meanwhile. A gold edge for the target, a health bar under it. In your
own window the bar is the real health: `UnitHealthMax` / `UnitHealth` of the mob's unit go
straight into `StatusBar:SetMinMaxValues` / `SetValue`, which take hidden values (AllowedWhenTainted;
the unit checked against the GUID first). In a friend's: their estimate; not known: "?" (the hover
says how it's learned). The hover of an estimate says where its kind's health comes from, as this
client knows it (`S.MobMaxOf`: "learned from kills", "the classic database", "usual for its level";
a friend's percent may rest on their own kills); known only to the friend: "Estimated by their
client". Under the rest of a foe's hover, **your own Bestiary card** for its kind
(`FoeBestiary`: hovering a foe in the row shows your own card for it, kills and
drops), short: "Bestiary" and your kills and the coin each (`Bt.KillsLine`, short form), then its 3
likeliest drops (`Bt.Drops`, the world drops' group left out) with their chances in their quality's
colour (`Bt.ListDrops`); a kind you haven't killed: "Not killed yet: classic database" and the
database's 3 likeliest (`Bt.Compare`), greyed, or only "Not killed yet". Grey items as the
Bestiary's `showPoor` says; an item the client doesn't know yet is asked for (named on the next
hover). Read on hover only; the Bestiary switched off: nothing of it.

**Who has aggro** on each foe, in a group (each foe gets the tiny role-coloured tag of the
nameplate aggro tweak): Misc Tweaks' nameplate tag (misc-tweaks.md, `aggroNameplate`),
the same look through `ns.AggroTag`: `>YOU<` (deDE `>DU<`) in your own window, else the first three
letters of the holder's name in their role's colour (tank blue, healer green, damage red, no role
white, a pet tan, outside the group grey), 8 px outlined with a shadow, no backing, on the top edge of
the foe's box at the left (`LEFT` on its `TOPLEFT`: half over the gap above, the mob's head mostly
free), on a frame two levels above its model. Yours: read at the sensor's look (`Holders`,
StreamSense.lua: `ns.AggroHolder(mob.unit)`, Aggro.lua's holder and roles, for the first 5 foes in
combat), also with that tweak or Misc Tweaks off (while the sensor runs, `ns.AggroWatch` keeps the
group's roster fresh); a mob off your screen keeps what was last known. A friend's: from their frame
(the `@` part, below); the one shown holding it is named (theirs, "Ann"), not `>YOU<`. Not in a group
or nobody known (target and threat hidden): no tag. A friend's build from before it, in a group (a
`g` member in their frame): a mob attacking them (`a`) says their name, white (no role known); without
a group member near, nothing. A dead mob has none. Set only when text or colour changes
(`ShowAggro`). The preview: her Fireball pulls the leader ("Ann", red) until Bob, the tank, takes it at
8 s (blue); the bandit is on her; the mage on Cedric, passing by (grey).

**The battle row** (StreamBattle.lua): a Pokémon-style fight, their model acting on the foes'
models, in the foes' row, the radar staying above; not exact, only an approximation from the data
already there, and no more data goes over the network for it.
Left their model (50 x 58 px), the foes right of it, the space between the stage. Played from what
the picture already holds, one action after another like turns (about half a second each; at most
4 waiting, an older one goes but its number still floats; one waiting over 2.5 s goes too):
- **A cast**: a casting pose (animation 51) while the bar fills; one that went off (it ended within
  0.4 s of its end, not channelled; or the next cast began then, chain casting, before a picture saw
  the gap: a cast pushed back by a hit keeps its start): harmful (`C_Spell.IsSpellHarmful`) at their
  target, the cast (53) and its icon flying over; else a cast in place (54). An **instant** one (new in their last
  spells, not the cast that just went off): harmful, a special attack (57) on the target, its icon
  popping on it. **Spell colours**: the icon glows in its spell's school's colour
  (`Spells\GenericGlow64`, added, 32 px behind the 14 px icon) and the hit flashes in it instead of
  red: fire orange, frost icy blue, nature green, shadow purple, arcane pink-violet, holy gold;
  physical spells and swings as before. The game tells addons no spell's school, so it comes from
  the client's tables: `ns.SPELL_SCHOOLS[school]` (Data/SpellSchools.lua, made by
  `tools/update-spell-schools.js` from SpellMisc's `SchoolMask`, SkillLineAbility and SkillLine on
  wago.tools): every spell of the class skill lines (no pets, mounts, runes; Season of Discovery IDs
  left out), all ranks, physical ones not listed; several schools: the first in the game's order
  (holy, fire, nature, frost, shadow, arcane: Frostfire Bolt is fire); consecutive IDs as `{ first,
  last }` (1289 spells, 8 KB, from 1.60.1.70862; the launch build 1.60.1.70790 gave the same). Turned into `[spell ID] =
  school` the first time a spell is looked at (`S.SpellSchool`, when an action starts; nothing per
  frame). The preview casts Fireballs and a Frostbolt and a Fire Blast now and then.
- **Polymorph** (polymorphed mobs show as sheep in the battle row): their own
  Polymorph that went off at their target (the cast, or new in their last spells when the cast
  wasn't seen; a mob's debuffs aren't read, nothing more goes over the network; only a foe that is
  their target: other spells go to the first foe when it isn't in the row) turns it into the animal
  when it lands (`PlayerModel:SetDisplayInfo`, the slot's `display`). The animal: the creature the
  spell transforms into (SpellEffect: aura 56, `EffectMiscValue_0`), its first model; the
  creatures' models are server data, not in the client's tables (taken from AzerothCore's
  `creature_template_model`; each display checked in this client's CreatureDisplayInfo and
  CreatureModelData): 16372 -> 856 the white sheep, 16371 -> 16358 a pink pig, 16377 -> 16361 a
  turtle, 16779 -> 1060 a cow (the server picks one of a creature's models; the others are a black
  sheep, other pigs and turtles). By spell ID: 118, 12824, 12825, 12826 (ranks 1-4: 20, 30, 40,
  50 s; SpellMisc's DurationIndex), 28272 Pig, 28271 Turtle, 28270 Cow (50 s); other IDs by name
  (the first of that name: rank 1). It lasts until it takes damage (a loss on it; one after the
  spell went off but before it landed cancels it), dies (it falls as itself), the spell's time runs
  out (from when it went off) or it leaves the row. A sheep stands and never strikes, and keeps its
  place while it's in combat (a sheep may not count as fighting them: off their target, perhaps off
  its threat list). The preview: once a loop she targets the mage at 11.5 s, polymorphs it
  (12-13.5 s, instead of a Fireball) and goes back to the leader at 14.5 s; the mage joins the fight
  1 s into the loop, so it's itself again when the loop starts over.
- **Their target loses health** (the estimate, a drop of 0.4% or more): theirs. It joins their
  spell or ability on the way (its number lands with it), else a swing at it still waiting its turn
  (what it lost adds up), else it's a swing: they step forward 16 px and strike (17). The mob flinches (9) with a red flash, and (not while `S.AmountsHidden`: then it's only a count of hits) what it lost floats up from it in gold:
  the loss times what its kind has (`S.MobMaxOf`, StreamSense's maximum: learned, the classic
  database or usual for its level), a percent when that isn't known (an elite in neither). The
  combat log is closed, so who hit isn't known: their target's loss is taken as theirs; **another
  mob's** only flinches, its number smaller and grey. A foe out of the row for 10 s is forgotten:
  back later, what it lost meanwhile isn't counted (a friend's mob id comes round again for another
  mob after a minute).
- **They're hit** (moment `w`/`W`): the mob attacking them (their target first) lunges 10 px and
  strikes (16), they flinch (9; a big hit 10, harder flash), the red number floats up from them. A
  dodge, parry or block (`a`): that move (30, 21, 24) and the word. A heal floats up green from them,
  loot rises through them, XP from the mob it came from.
- **Deaths** take precedence (a death seen on a nameplate comes first): a mob seen
  dead, or their killing blow on it (`k`, read before the row is laid out: its mob may be gone from
  the picture already), falls at once (1); turns still waiting at it go (their numbers float now)
  and it doesn't flinch any more. It keeps its place 1.4 s lying (6), then fades over 1.2 s, from a
  copy of it (`st.last`, kept while it's alive) when it's gone from the picture. They die: they fall
  and lie until they're up. Standing: ready (26) in a fight, else stand (0), casting (51) while they
  or a mob cast; **kneeling** (50, the loot animation) while they skin, mine, gather herbs or pick a
  pocket (`GATHER` by spell ID, other ranks by name; a casting pose looked wrong for skinning),
  with no cast at anyone when it's done. Animation IDs from AnimationData (1.60.1.70425, checked by
  their fallbacks: Attack2H falls back to Attack1H, then AttackUnarmed; CombatCritical to
  CombatWound; SpellCastDirected to SpellCastOmni ...), all seen playing in game.

**Their model**: yours is you (`DressUpModel:SetUnit("player", false, false)`; in a form a
`PlayerModel:SetUnit` instead: in game the DressUpModel kept the native form even so, and a
PlayerModel showed the bear, and a druid in cat form should show as a cat); a
friend whose character your client has (in your group, nearby: `UnitTokenFromGUID(peer.guid)` and
`UnitIsVisible`) is them; a model loads anew when their form changes. The camera just a little back
(`SetCamDistanceScale(1.05)`; 1.4 was too far for a character, in game); per form, from what fit
in game: a bear 1.4 (closer it didn't fit), a cat 1 (at 1.4 too small), Travel Form 2 for a
Skyborne (race 95/96: a bird, too large at 1.4) and 1 for other races (a cheetah, as a cat; not
seen in game), other forms 1.4; turned 0.75 rad towards the foes; reloaded like the foes (when who it is or the
window's size changes, retried while nothing's there). **Weapons** (`SetSheathed`; a cast
looks right with the weapon sheathed): sheathed while they cast and out of a fight, drawn for a
swing; a caster (mage, priest, warlock) keeps them sheathed and casts their instant spells (53, no
lunge).

A friend **out of reach** (their character isn't on your client) is **their class's emblem**
(`GetClassAtlas`, else `UI-Classes-Circles` with `CLASS_ICON_TCOORDS`; a ring of their class
colour behind it read as a blue disc in game and went), "out of reach" in small letters under it,
its tooltip saying why. In your group (a unit token, not visible) **their face** sits on it: the
portrait their party frame has from afar (`SetPortraitTexture`, round through
`TempPortraitAlphaMask`, asked for again every 5 s: their look may come late), 26 px on a 24 px
emblem, a bobblehead (the head of the party frame's 2D portrait, the class emblem as the
body). The preview's made-up friend is that too, with your face. It steps up,
flashes when hit, pulses while they cast and greys when they die (the head nods forward as they
step up, jolts back when hit, lolls over when they die: `SetRotation`); the numbers float up from
it. Tried first, in game, and given up (the class emblem stands
in when their actual model can't be rendered): a race's plain model (ChrRaceXChrModel -> ChrModel.DisplayID)
comes out white in a default outfit of its own (a staff, a robe, a cloak with red squares inside)
and gear tried on (`TryOn`) doesn't show; a class trainer NPC of their race and sex (it didn't look
like them); a form's own model; a ModelScene actor of your own character with a `customRaceID` and
their gear (not looked at: "all not satisfying"). The game shows no player as they look unless
their character is loaded on your client.
Dots follow their mob and glide; a friend's map
glides between their frames. Drag to move; the grip at the bottom right resizes (0.35 to 1.3;
kept per kind in `LefthyToolsDB.streamWindows`: `me`, `friend`). Yours (`LefthyToolsStreamFrame`,
"me" or the preview, scale 0.8, right of the middle) lives in the interface and pauses a cinematic
flight like any LefthyTools window. Friends' windows (`LefthyToolsStreamFriend1..`, scale 0.55)
have no parent (scaled with UIParent's scale themselves, and again when it changes:
`UI_SCALE_CHANGED`, `DISPLAY_SIZE_CHANGED` for the game's window or resolution, listened to while one
is open; 0.2 s after the first of a burst, kept where they are in UIParent's units, as yours is),
`FULLSCREEN_DIALOG` strata, so they float above a flight's film without pausing it; they open side by side from the left edge, centred from top to
bottom (the first free place; the top left has overlays such as Discord's), several at once. Escape or the X closes any. Frames are kept for reuse.

**Between friends** (StreamNet.lua), kind `O` (older builds ignore it):

- `O2;h;<1|0>` I can be watched: low priority with every answer, and to everyone when
  `streamShare` changes. Only friends who said 1 (`peer.streamable`) can be watched.
- `O2;w;<1|0>` to a friend: I watch you, again every 5 s; 0 = stopped. A watcher not heard from for
  12 s is dropped. Frames from someone I don't watch (after my `/reload`) are answered with `w;0`
  (at most every 10 s). Not sharing: `w;1` is ignored.
- `O2;f;<frame>` to watchers only, after each look of the sensor: every 0.5 s per watcher (all
  watchers together at most 4 a second), every second when nothing's going on (no mobs, no cast, not
  in combat). A waiting frame for the same friend is replaced (`B.QueueLatest`), never piled up.
  Frame: `continent;uiMapID;north;west;facing(degrees);state[cdg];power(M/R/E/F + %);form spellID;
  cast spellID,elapsed,total (tenths)[,c];recent spellID,seconds ago/...;mobs`, mobs
  `id,degrees from north,yards,sure 0-9,flags[,cast spellID]/...` (flags: a attacking them, c in
  combat, t their target, d dead, e elite, x rare elite, r rare, m off their screen, b beyond (yards =
  the range it's beyond), s casting, h fighting them: they're on its threat list or it attacks
  them; builds before it ignore the letter). Mobs that matter first (target, attacking, in combat,
  nearest) until 245 bytes; the message stays under 255. First among the mobs, always:
  `v<health percent, empty if unknown>` (estimated; unknown: then `,?m` the maximum is hidden
  there, `,?w` no checkpoint yet; 0.5.0-116 ignores those), then the moments of the last 2.5 s,
  newest first, up to 90 bytes: `,<number><letter><value>[.<extra>]` (`w` hurt, `W` big, `h`
  healed, `H` big, `a` + m miss, d dodge, p parry, b block, r resist, i immune, e evade, f deflect,
  x reflect, a absorb; `x` XP `.mob id`; `k` killing blow `[mob id]`; `l` item ID `.quality`), e.g.
  `v82,14w52,13H300,12am`; before the moments, the health of up to 5 foes, `,<mob id>=<percent>`
  (estimated; only ones with an id already). Each moment comes in every frame while it's recent, so a frame replaced in the
  queue loses none; the windows show each number once. It rides there because builds before it
  skip a mob entry that doesn't start with a number, while a 12th field would make them drop the
  whole frame (they want exactly 11). In a group, after the foes' health and before the moments,
  **who has their aggro**: `,<mob id>@<role><name>`, role `t` tank, `h` healer, `d` damage, `n`
  none, `p` a pet, `o` outside the group; name the first three letters of theirs (whole UTF-8
  letters, `,` `/` `;` `=` `@` `|` and control characters stripped), none when it's the sender:
  `v82,3=45,3@tBob,4@d,14w52`. 5 to 9 bytes each (ASCII names), only for foes with an id, the
  same 5 as the health; within `MAX_VITALS - MOMENT_ROOM` (80 of the 120 bytes: the newest moments
  keep 40, since each moment rides in every frame for 2.5 s anyway while a tag left out of a frame
  would flicker); the vitals stay within 120, the frame within 245. Builds before it skip the part
  (`DecodeVitals`: not `?x`, not `<id>=<n>`, and a moment needs a letter right after its number,
  `^(%d%d?)(%a)`: `@` isn't one, whatever bytes the name has), and its entry, mobs and 11 fields are
  unchanged (`tests/stream.lua` reads such vitals with the old decoder: the same health, foes' health
  and moments). A receiver shows a role letter it doesn't know white; the name is cleaned
  (`B.Clean`) and cut to three letters again.
- `O2;n;<id>;<level>;<name>` a mob's name (40 bytes), once per watcher before the first frame with
  that id (ids 1-999 per GUID, reused after 60 s).
- `O2;c;<id>;<creatureID>` a mob's creature ID (from its GUID), right after its name: the watcher's
  window shows its model. Builds before it ignore the word.
- `O2;v;<percent>` my health, to every friend (see "Health" above).

Spells go as IDs; the watcher's client names them in its own language. Guard: 80 `O` messages per
friend per 10 s. Watching: the sensor runs only while someone watches you (or your own window is
open). Being watched: a tiny red dot with the count under it (narrow: side by side ran off the screen; clamped to it), right of the minimap's calendar button
(`GameTimeFrame`; `streamWatchedDot`), hover for who. A friend who stops sharing (`h;0`) or goes
offline: their window closes with a chat line. Beacon switched off: every stream closes.

**Flights** (`streamFlights`, Flight.lua): at takeoff one friend's stream opens: the one in combat
with the most mobs on them (`peer.combat`, `peer.mobs`), else a random one who can be watched. Each
friend in the top bar who can be watched has a small button right of their name ("Watch" grey /
"Live" red) to open or close theirs. Streams opened on the flight close when the film ends.
**World map** (`streamMapClick`, Dots.lua): a plain left click on a friend's dot opens or closes
their stream (read from `GLOBAL_MOUSE_DOWN` on the open map, Core/MapOverlay.lua; the dots themselves
take no clicks), and the dot's tooltip says so. Shift+left click invites them instead, whatever
`streamMapClick` says and whether or not they can be watched: `C_BattleNet.InviteFriend(gameAccountID)`, as
Forever's friends list does, with a chat line; the tooltip says so and neither happens for a friend already in my
group. `/lefthy stream stop [<name>]` closes them. A typed name
(`watch`, `stop`) is the friend's as Battle.net shows it ("anna brook") or their first name alone.
**Minimap button** (`streamButton`, StreamButton.lua; `LT.Window.MinimapButton`, angle `streamButtonAngle`, 235): a spyglass on the minimap's edge, a red dot on it while you watch
someone. Click: our own list (`LT.Window.PopupList`; Blizzard's menu taints gamepad mode) titled
"Stream": the online friends who can be watched (level, where, dead or in combat; ticked while
watching; a click opens or closes theirs), then your own stream and "Close all streams". Right-click:
Beacon's settings. The tooltip says whom you watch and who watches you.

## Lodestar (QuestShare.lua)

Lodestar's words in the B family, letter `q` (what's shared and why: [lodestar.md](lodestar.md),
"Learning and friends"). Only to friends whose build is from `LODESTAR_SINCE` (`0.7.0-69`) on, by
their `V2` (`B.ReadsLodestar(peer)`: a build that doesn't say, or one without its commit count, counts
as older and gets nothing; older builds also ignore an unknown `q` word), and only while the Lodestar
module and its `friends` setting are on. Beacon.lua takes at most 300 of them a minute from one friend
(`LODESTAR_LIMIT`, on top of the 20 a second of all kinds) and hands them to `B.ReceiveLodestar`, which
only notes them; `B.TickQuests` (Beacon's tick, through `LT.Guard`) does the rest, at most 25 a tick, and
nothing in a fight (`LT.InFight`).

- `B2;qp;<req>;<questID>,...` what of these quests have you done (up to 40: the quest a window shows and its
  chain; req 1-999 per session). Normal queue, at most one every 2 s (the latest wins).
- `B2;qs;<req>;<letters>` the answer, a letter per quest in the order asked: `d` done, `r` ready to turn in,
  `a` in the quest log, `n` none; no letters: not shared. The latest request of a friend, at most one a second.
- `B2;qo;<acct>;<epoch>;<seq>` the learned records I hold, up to my store's stamp `seq` (`acct`: my
  BattleTag's hash, as Chronicle's; `epoch`: 8 hex digits made with the store). Low priority, after the
  friend's build is known, when it grew (at most once a minute) and every 10 minutes.
- `B2;qq;<epoch>;<since>;<acct>` send me yours changed after `since` (`acct`: mine, so what came from me isn't
  sent back). One friend asked at a time.
- `B2;qr;<questID>;<level>;<giver>;<ender>;<pre>;<not>;<title>` one record; giver and ender
  `<k><id>:<uiMapID>:<x>:<y>:<name>` (`k`: `n` NPC, `o` object, `i` item; x and y in thousandths, empty
  without a point; empty when unknown), `pre` `<questID>[*],...` (`*` weak, at most 4), `not` `<questID>,...`
  (proven not before it, at most 8); names and titles without `|`, `;`, `:`, `,` or control characters, the
  title cut to keep the message within 250 bytes. Low priority, 4 a second at most, and only while fewer
  than 8 messages wait in all of Beacon's queues.
- `B2;qe;<epoch>;<upto>;<count>` that's all: you hold mine up to `upto` if `count` records came (at most
  100 an answer; the rest is asked for at once).

## WhyPoor?'s prices (WhyPoor/Share.lua)

WhyPoor?'s words in the B family, letter `w` (what's shared and why: [whypoor.md](whypoor.md), "Friends'
prices"). Only to friends whose build is from `PRICES_SINCE` on, by their `V2` (`S.Reads(peer)`: a build that
doesn't say, or one without its commit count, counts as older and gets nothing; older builds also ignore an
unknown `w` word), and only while WhyPoor? with its `sharePrices` setting and Beacon are on. Beacon.lua takes at
most 300 of them a minute from one friend (`PRICES_LIMIT`) and hands them to `B.ReceivePrices`, which only notes
them; `B.TickPrices` (Beacon's tick, through `LT.Guard`) does the rest, at most 25 a tick, nothing in a fight.
`<house>` is `LT.Hash32("<realm>-<faction>")`; ages are seconds (the clocks of two computers differ).

- `B2;wo;<house>;<age>` my last full scan of that auction house was age seconds ago. Low priority, after my full
  scan and to a friend first seen, at most every 10 minutes per friend.
- `B2;wq;<house>` send me your prices (only for the asker's own house; I answer only for mine). Normal queue;
  one friend asked at a time, each at most every 30 minutes, and only when their scan is more than 10 minutes
  newer than my newest data.
- `B2;wp;<house>;<age>;<item>:<value>:<low>:<qty>:<days>:<unstable>,...` prices (base 36; value or low empty:
  none; unstable `1` or empty; age: the oldest entry's), within 250 bytes. Low priority, 4 a second at most,
  only while fewer than 8 messages wait in Beacon's queues, at most 2000 items an answer; a friend's request
  answered at most every 30 minutes.
- `B2;we;<house>;<count>` that's all.

Friends' scans of watched items (whypoor.md, "Friends' scans of watched items"): only to builds from `POINTS_SINCE`
on (`S.ReadsPoints(peer)`; a build between `PRICES_SINCE` and it gets the words above only), the same setting and
house rule; Beacon's 300 a minute covers them too.

- `B2;ww;<house>;<ask>;<item>,...` the items I watch (base 36, the first 40 of my list that fit; none: empty);
  `ask` `1`: I have none of yours, send me yours (answered unless mine went the last 30 s). Low priority, to a
  friend first seen and when my list changes, at most every minute per friend; taken at most every 20 s. 20 items:
  95 bytes.
- `B2;wf;<house>;<age>;<item>:<low>:<qty>:<gone>:<span>:<older>,...` my own data of items they watch (base 36):
  the price for one at my scan (empty: none listed), how many were listed, my flow that day so far (gone, span;
  both empty: none), the entry's scan `older` seconds before the message's `age` (empty: 0). After my full scans,
  after my searches of their items and when their list comes; data at most 6 hours old, at most every minute per
  friend, low priority, within 250 bytes (20 entries at most; 20 items with flow make 2 messages, 248 and 206
  bytes). Taken only for my house and items I watch; a broken entry, half a flow, an age over 6 hours or more than
  20 entries drop the whole message; at most 20 from one friend in 10 minutes.

## Open questions (check in game)

- The settings text field (custom list element), `SendGameData` limits, and whether
  `UnitPosition` agrees with the map route on Forever (otherwise the minimap uses the slower map
  route every frame).
