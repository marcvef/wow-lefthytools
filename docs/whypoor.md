# WhyPoor?

Ideas for making money with the character you play, at its level, class, professions and place, and
roughly how much each brings. **Informational only**: it never buys, sells, bids or posts (auxForever
and Auctioneer for Forever do that); it tells you what's worth your time, and it must not tell you
anything wrong.

> This file starts as the design and the contracts between the module's parts (built in parallel);
> each part's section is filled in by whoever builds it and then describes what is there, like the
> other docs.

## Files

| File | What | Global |
|---|---|---|
| `WhyPoor.lua` | the module, its settings page, `/whypoor` and `/lefthy whypoor`, the minimap button, `W.DB()` | `ns.WhyPoor` = `W`, `W.module` |
| `Prices.lua` | auction house and vendor prices for every item, their history, how sure they are, how well an item sells; the auction house scans (taking over Margins'), Margins reads its prices from here | `W.Prices` = `P` |
| `Share.lua` | friends' prices over Beacon (a new message kind) and ours to them | `W.Share` |
| `Data.lua` | the money data add-on `LefthyTools_MoneyData` (load on demand), read into tables | `W.Data` = `Dt` |
| `Crafts.lua` | the cheapest way to get an item, also crafting it (and its reagents) yourself; what a recipe brings, "sell the reagents instead"; Margins uses it | `W.Crafts` = `Cr` |
| `Context.lua` | who I am now | `W.Context()` |
| `Methods.lua` | the ideas: each way of making money worked out and ranked | `W.Ideas` = `I` |
| `Goal.lua` | the money goal (the mount) | `W.Goal` = `G` |
| `Bags.lua` | each bag item's best sale (the Bags tab, the ideas) | `W.Bags` |
| `Window.lua` | the window (Lodestar's style): Ideas, Bags, Market, the goal's strip | `W.Window` |
| `Chart.lua` | the price charts: the chart widget (also the details' small graph, `D.Graph`), the big chart window, the dashboard; days of supply (`Ch.Supply`) | `W.Chart` = `Ch` |
| `Highlights.lua` | the dashboard's Highlights page: items skyrocketing, falling, scarce, flooded or under their usual price | `W.Highlights` = `Hl` |
| `Crafting.lua` | the window's Crafting tab (the crafting margins), the profession window's Margins button | `W.Crafting` = `Cf` |
| `Stocks.lua` | the window's Stocks tab: a watch list of items, a search with instant suggestions (a name index), each item's price over time | `W.Stocks` = `St` |
| `Tooltip.lua` | item tooltips (`priceTip`, on by default): a trend line, a red warning when the newest price is over a day old, and with Alt a price chart panel at the side | `W.Tip` = `Tp` |
| `ScanWindow.lua` | the small progress window at the auction house during a whole scan (setting `scanWindow`) | `W.ScanWindow` = `S` |
| `Alerts.lua` | price alerts for watched items: one line in chat after your scans (under or over a price, a big move in a day); set in the Stocks tab's details | `W.Alerts` = `A` |

Data add-on: `LefthyTools_MoneyData/` (GPL v3 like its source, CMaNGOS Classic DB, as
LefthyTools_DropData and LefthyTools_QuestData), made by `tools/update-money-data.js`; the installer
copies it as a companion. Saved: `LefthyToolsWhyPoorDB` (account-wide; `prices`, `goal`, `ui` (the charts' windows and
the dashboard: `ui.chart`, `ui.dashboard`), `watch`, `alerts` and `alertsFired` (price alerts: Alerts.lua)).

## Rules for every part

- **Never wrong.** A number is shown only with what it rests on, and only when it rests on something:
  - `basis`: `"yours"` (your own kills, loot, sales: Bestiary, Chronicle, your auctions), `"prices"`
    (auction house scans; with their age), `"forever"` (Forever's own data: client tables, EG Link),
    `"classic"` (the classic world database: Forever is classic content but may differ, so it's said),
    `"estimate"` (worked out from rules, e.g. kills per hour for a mob you never fought).
  - Your own numbers win over the database's; the database's are labelled as such.
  - No price, no number: an idea missing a price it needs is not ranked with a made-up one (it may be
    listed as "needs a price: open the auction house").
  - Prices carry their age; old prices (more than 3 hours: `P.STALE`) are greyed and lower an idea's
    confidence; prices from a friend say so.
  - What isn't sure is said ("~", "about", "estimate"), never rounded into certainty.
- **Never lag.** Nothing runs idle; events only note; work happens on a driver a few ms a frame
  (Margins' and Lodestar's patterns, docs/architecture.md's rule). A full auction house scan is read
  in slices. Ranking all ideas is done in steps, cached by revision, and only while the window or
  something that shows it is open.
- Lua 5.1: under 200 locals per chunk and 60 upvalues per function: keep a file's functions in its
  table.
- Secret values: `LT.Value`, `LT.IsSecret` (docs/forever-platform.md).
- Every user-visible text `L["..."]` with German (German gamer words), in `Locales/deDE.lua` under
  the WhyPoor? heading of its part (the headings are there).

## Contracts

All money in copper, times as `time()`, per hour as copper per hour of play.

### Prices (`W.Prices`, Prices.lua)

```lua
P.Vendor(item)        -- what a vendor pays for one (copper; 0: vendors don't buy it), nil while the client doesn't know it yet (asked for)
P.VendorBuy(item)     -- what a vendor asks for one: seen at a merchant, else Data/Recipes.lua's list; nil: not sold by vendors we know; 2nd: seen
P.Get(item)           -- nil: never seen on my faction's auction house (P.HomeKey); else {
                      --   low,    -- the lowest buyout for one at the last scan that covered it, whole copper (nil: none
                      --           -- listed then; 0: under half a copper each); my own listings left out
                      --   qty,    -- how many were listed then
                      --   seen,   -- when that was (time())
                      --   value,  -- the robust price: a time-weighted median of each day's lowest (up to 14 days); nil: too little
                      --   days,   -- how many days that rests on
                      --   sells,  -- 0..1: how many of my own auctions of it sold, of those that sold or expired (the game's
                      --           -- notifications; 3 at least, any price); nil: not known
                      --   perDay, -- about how many leave the auction house a day before they could expire: bought OR taken
                      --           -- back (scans can't tell them apart), from full scans of one session; nil: not known
                      --   confidence, -- "high", "medium", "low" (few days, thin or unstable market, old)
                      --   unstable,   -- true: prices jump around too much to rank on
                      --   friend,     -- the friend's name when the newest data is theirs
                      -- }
P.AHSale(item, n)     -- what selling n on the auction house is expected to bring, after the 5% cut and the
                      -- deposit lost on what doesn't sell: copper, or nil (no price); 2nd: the unit price it assumes;
                      -- 3rd: the sell chance used (nil: not known, so it's what n bring IF they sell, no deposit lost);
                      -- 4th: the deposit counted (nil: none)
P.Best(item, n)       -- the better way to sell n: "vendor" | "ah" | nil (neither known), the copper, and the reason key
P.Deposit(item, n)    -- the deposit for n: the game's when the auction house is open (2nd "game"), else what the game
                      -- said for this item before (2nd "seen"); nil: unknown (no rule of its own)
P.IsOpen()            -- the auction house is open
P.LastScan()          -- when my faction's auction house's last full scan was
P.History(item)       -- its days on this auction house for a graph: { { day, low, qty }, ... } oldest first, the value,
                      -- unstable
P.Series(item, from, to) -- its prices between two times (time(); nil: no bound) on my faction's auction
                      -- house, oldest first: points = { { t, price (the lowest for one then), qty (how many listed),
                      -- open, high, low, close (day points only: the day's first, highest, lowest, last scan's price
                      -- for one) }, ... }, and res: "scan" (every scan's own point: from lies at or after the watched
                      -- item's oldest kept scan point) or "day" (one a day; t = the day's last scan, else its noon;
                      -- price = the day's low). from: a friend's name on their scan's point, or on a day whose last
                      -- scan was theirs (Friends' scans of watched items). A new list each call
P.SeriesSpan(item)    -- the first and last point's time known of it here (nil, nil: none), and whether its history is
                      -- kept long (it's on the watch list)
P.SoldSeries(item, from, to) -- estimated sales a day: { { t (noon), day, gone, span, perDay, friend } } oldest first,
                      -- the days touching from..to watched an hour or more (flow's 14 days, a watched item's sold for 3
                      -- years; an unwatched item, without a sold text, its flow alone; a day a friend watched longer:
                      -- theirs, friend = true); then over them: perDay (nil under
                      -- 2 hours watched in all), gone, span
P.Items()             -- every item with auction house data on my faction's auction house (mine or a friend's): a new
                      -- sorted list of item IDs (the ideas' market pass goes over it)
P.Revision()          -- goes up when any price changed (for caches)
P.AH_CUT, P.STALE
-- Also (Margins and tests): P.AHPrice(item) ({ p, q, t }: Margins' old shape), P.ScanItems(items, { front, spell }),
-- P.ScanFull(fallback), P.Status(), P.Cancel(), P.Busy(), P.Refresh(), P.levelHint (a function: gear's item level),
-- P.Decode / P.Encode (an item's saved text), P.Today(), P.WatchSet() (the watch list as a set), P.Record(h, item, t,
-- low, qty[, who]), P.RecordFriend(h, item, t, low, qty, who, gone, span), P.Who(h, name) / P.WhoName(h, i),
-- P.AddPoint / P.AddDay / P.AddFriendSold, P.DecodeScans / P.DecodeDaily / P.ScanText / P.DayText (the long
-- history's texts), P.SCAN_KEEP, P.SCAN_MAX, P.SCAN_MERGE, P.LONG_DAYS, P.UNWATCH_KEEP, P.FRIEND_GAP, P.WHO_MAX
```

### Crafts (`W.Crafts`, Crafts.lua)

```lua
Cr.Cost(item, n, opts) -- the cheapest way to get n: {
                       --   item, n, total, unit, how = "ah" | "vendor" | "craft" | "bags" | "mixed",
                       --   recipe = { spell, line, yield, data } (how == "craft"), crafts (n / yield: may be a
                       --   fraction), parts = { the same for each reagent; one without any way: { item, n,
                       --   complete = false } }, bags = { n, total, way } and rest (the rest's answer) for "bags"/
                       --   "mixed", complete (every part priced; false: total isn't a cost), oldest (oldest AH price
                       --   used), basis (the weakest), friend, seconds (the casts of it and below; 0: bought),
                       --   castKnown, few (an AH-bought part has fewer listed than for 5), q, mayVary (a craft
                       --   making several: the data's count is the middle of a range when it varies)
                       -- } or nil (no way known). opts: { who = the crafter's known spells { [spell] = true }, or
                       -- crafter = an R.People entry (that character's recipes of every profession; default: this
                       -- character's), bags = true (what's in the bags counts at what it would sell for; default
                       -- off), depth = 4 (crafted reagents at most this deep; no loops) }
Cr.Recipe(spell, opts) -- a recipe's numbers like Margins' Compute (cost from Cr.Cost, revenue vendor/AH via
                       -- P.AHSale), plus verdict: "craft" | "sell reagents" | "no" | nil (not known: a price
                       -- missing), reason ("profit", "reagents", "loss", "price") and why (its localized line).
                       -- opts: Cost's, and recipe, line (when the caller has them); r.who = opts.crafter
Cr.Mine(ms)            -- this character's recipes worked out (Cr.Recipe each), best gold per hour first, those
                       -- without a number last; and done: works ms (default 2) a call and goes on at the next
                       -- call; until done it answers the last list (empty the first time) and false. Cached by
                       -- Cr.Revision() (a list waiting for items' data: again 5 s later)
Cr.Revision()          -- the prices' and the recipes' revisions together
Cr.Walk(cost, fn)      -- fn(step, level) for an answer and every step below it
Cr.AHBuy, Cr.VendorBuy, Cr.VendorSell, Cr.AHSale, Cr.SaleValue, Cr.CastTime, Cr.KnownOf(id), Cr.MyId()
```

### Money data (`W.Data`, Data.lua; the add-on's format in its README)

```lua
Dt.Load()               -- true when LefthyTools_MoneyData is loaded (loads it the first time; the others load it too)
Dt.Mob(creature)        -- { name, rank ("normal","elite","rare","rareelite","boss"), type ("Humanoid","Beast",...),
                        --   skin = "leather"|"herb"|"ore"|nil, reactA, reactH ("hostile","neutral","friendly": to a new
                        --   character of that side; nil unknown), respawn (seconds), instance (true: only in a dungeon or
                        --   raid), civilian, rep (its faction's ID when it reacts by reputation: killing it costs
                        --   standing; never suggest one that isn't hostile), seenA/seenH (that reaction is what players
                        --   saw on Forever), basis = "classic" } or nil
                        -- (drops, coin, levels, health: the drop data's, Bt.Known(creature))
Dt.Spots(creature)      -- { { map = uiMapID, x, y, r, n, up }, ... }: where it spawns, in clusters (x, y 0..1 on that map,
                        -- r its radius 0..1 of the map's width, n spawn points, up about how many are up at once:
                        -- pools); nil: nowhere outdoors known
Dt.MobsOn(map)          -- creature IDs that spawn on that zone map
Dt.Nodes(map)           -- gathering nodes on a zone map: { { object, name, kind = "herb"|"ore"|"chest"|"fish" (a school),
                        --   skill (needed: Herbalism, Mining, a locked chest's Lockpicking, 0 anyone; a school: the
                        --   zone's fishing), respawn, uses = { min, max } (times one node can be looted),
                        --   loot = { { item, chance, min, max } }, spots = { { x, y, r, n, up } }, n, up, basis }, ... }
Dt.Object(object)       -- one of those objects: { name, kind, skill, respawn, uses, loot } or nil
Dt.Fishing(map)         -- { skill (to fish there without getaways: base + 95), low (the least that catches anything),
                        --   base, loot = { { item, chance, min, max } }, areas = { { area, name, skill, low, base, loot } }
                        --   (subzones that differ), basis } or nil
Dt.Pickpocket(creature) -- { { item, chance, min, max } } or nil
Dt.Disenchant(item)     -- { skill (Enchanting), results = { { item, chance, min, max } }, basis } or nil
Dt.Limited(item)        -- vendors selling it in limited stock: { { npc, name, map, x, y, reactA, reactH, stock,
                        --   restock (seconds), price (copper for count items), count, basis ("forever"|"classic") } } or nil
Dt.LimitedItems()       -- every item some vendor sells in limited stock (sorted)
Dt.IsLoaded(), Dt.Problem() (why it isn't there: "MISSING", ...), Dt.Info() ({ source, build })
-- loot entries may carry event = true (only while a game event is on) or side = "Alliance"|"Horde" (only for it)
-- (every chance in these lists is 0..1, as Bt.Known's: the ideas read them so)
```

### Context (`W.Context()`, Context.lua)

```lua
{ level, class (classFile), race (raceFile), faction ("Alliance"|"Horde"), gold (copper), map (uiMapID now),
  professions = { [skillLine] = rank }, -- gathering and crafting, Fishing, First Aid, Cooking, Lockpicking
  recipes = { [spell] = true },         -- this character's known recipes (Chronicle's record)
  canSkin, canHerb, canMine, canFish, canPick (rogue), canDisenchant,
  group (how many in my group, 1 alone), grouped, primaries (primary professions), freePrimary (fewer than two) }
```

### Ideas (`W.Ideas`, Methods.lua)

```lua
I.Get()         -- the ideas worked out last, ranked (a list, maybe empty), and ready: a run finished and none is
                -- working now (what they rest on may have changed since: then the next run comes by itself)
I.Progress()    -- { step, steps } while a run works (nil when none), and whether the last run failed
I.Request()     -- (re)work them out for W.Context() if anything they rest on changed (prices, data, level,
                -- professions, place, recipes, your kills): on a driver a few ms a frame, never at once
I.Watch(fn)     -- fn() runs (on the next frame) whenever I.Get()'s list changed; the window redraws then
I.Revision()
I.All()         -- every idea worked out, worth it or not (I.Get's list is those worth your time: X.Worth)
I.Hidden()      -- what I.Get leaves out: { n, young (only because a price is too new), bar = { hour, once, how } }
I.Bar()         -- the bar now: { hour, once, how = "own"|"rate"|"least"|"spent"|"level", rate }
I.BarChanged()  -- your own bar changed: worked out again
-- an idea:
{ key,              -- stable ("grind:1234", "gather:herb:1439", "craft:3275", "sell:bags", ...)
  kind,             -- "grind" | "gather" | "fish" | "pickpocket" | "quest" | "craft" | "flip" | "vendorflip"
                    -- | "limited" | "disenchant" | "sell" | "learn" | "saving"
  title, sub,       -- localized one-liners
  perHour, once,    -- copper per hour (repeatable) or once (a one-off); one of them
  confidence,       -- "high" | "medium" | "low"
  basis,            -- the weakest basis it rests on (see Rules)
  why, how,         -- lists of localized lines: why it's here, what to do
  numbers,          -- lines of the working ({ label, value (text, "~" when not sure), basis, copper (money's) })
  items,            -- { { item, n (an hour for per-hour ideas, else how many), each, source ("ah","vendor","drop",...), age } }
  place,            -- { map, name, points = { { x, y, r } } } or nil (shown on a small map; "Show on map")
  needs,            -- what it needs that you don't have ("Skinning 1", "level 24")
  warnings,         -- lines ("prices 5 h old", "classic data: Forever may differ")
  oldest,           -- the oldest price used
  missing }         -- items it needs a price for (then it has neither perHour nor once: listed, not ranked)
```

### Goal (`W.Goal`, Goal.lua) and Bags (`W.Bags`, Bags.lua)

```lua
G.Current()   -- { name, cost, have, bags (what the bags would fetch), rate (copper per hour played, Chronicle),
              --   eta (hours), etaLevel, basis } or nil; also key, level, spell, about (the cost isn't the
              --   game's), seen, played/how/xp (what the rate rests on), mounts (seen at vendors)
G.Why()       -- why there's no goal: "class", "done", nil
W.Bags.List() -- { { item, count, best, value, vendor, ah, keep (a reason not to sell) } }, total (entries also:
              -- bound, unit (the AH price for one), price (P.Get's), quality, link); W.Bags.Total()
W.Money(c), W.Age(t) -- "1g 20s", "2 h" (WhyPoor.lua, for every part)
```

## Parts

### Prices

`Prices.lua` (`W.Prices`, `P`) is the suite's one auction house engine: Chronicle's Margins reads its prices
from it and asks it to scan (chronicle.md, Crafting margins). It runs while WhyPoor? or Chronicle's `margins`
setting is on (`P.Refresh`, looked at again after every module switch through a post-hook on
`LT:ApplyModuleState`, and by Margins' own switches); off, no event is registered and nothing runs.

**Saved** (`LefthyToolsWhyPoorDB.prices`, account-wide), kept small: an item's history is one string, numbers
in base 36 (`P.B36`, `tonumber(s, 36)`), since the game writes every array element of a saved table on a
line of its own.

- `houses["<ruleset>-<faction>"]`: each auction house its own (no realm in it: Which auction house, below). `items[item] = "<seen>,<low>,<qty>;<day>,<low>,<qty>;..."`:
  the last scan that covered it (low empty: none listed), then the lowest for one and how many of each day
  (`day` = `time() / 86400`, newest first, 90 at most (`P.LOW_DAYS`); days older than 14 lose their distribution field); `flow[item]` (listings gone early, below),
  `own[item]` (my auctions sold and expired, per day), `friends[item]` (Friends' prices), `scan` (the last
  full scan read), `friendScan` (the newest friend's data taken); for watched items `scans`, `daily`, `sold`,
  `friendSold`, `who` and `unwatched` (Long history, below).
- `replicated`: when the last ReplicateItems the game answered was asked (one for all houses: the game's limit isn't
  documented as per realm, so the safe reading); `summarized`: when the last whole browse list was read (Browse lists, below); `unread = { at, n }`: our full scan the
  house closed on while it was read, read from the game's list on the next opening (`P.ResumeHeld`).
- `vendor[item]`: what a merchant asked for one, in gold only (`C_MerchantFrame.GetItemInfo`'s `price` for
  `stackCount`, not `hasExtendedCost`), every item a merchant's window showed, any realm. It's the price this
  character was asked: a reputation discount is in it.
- `posted[auctionID]`, `deposit[item]`: below. `imported`: Margins' old prices taken over.

**Margins' old prices** (`LefthyToolsDB.margins`: `ah[house][item] = { p, q, t }`, `vendor`, `replicated`) are
taken over once when the engine first starts (each price as its scan and as a day of history), then
`LefthyToolsDB.margins` goes.

**Which auction house.** My faction's, `P.HomeKey()` = `"<ruleset>-<faction>"`; opened in Stranglethorn Vale,
Tanaris or Winterspring (classic uiMapIDs 1434, 1446, 1452, also as a parent of the map I'm on), where classic's
three neutral auction houses are (Booty Bay, Gadgetzan, Everlook), it's `"<ruleset>-Neutral"` (looked at on the
frame after `AUCTION_HOUSE_SHOW`, and at once by a scan). Neutral prices are kept apart and not used by
`P.Get` (whose cut there is unknown, below).

- **No realm.** On Forever the realm doesn't matter: the sub-realms of a server ("CAMWOW EU1 Realm 2 PvE") are
  hidden and share its auction houses, and since about 2026-11-20 the game names none (`GetRealmName()` is
  `""`). So a key never holds a realm (`LT.REALM`, Core.lua), whatever the game answers.
- **The ruleset** (`P.Ruleset()`, asked once a session): each ruleset is a server of its own with its own
  auction houses. `""` on a normal server, so its keys are `"-Horde"`, `"-Alliance"`, `"-Neutral"`: exactly what
  builds since the realm went empty use, so the data and the share hash stay those of friends' builds. Else
  `"PvP"`, `"RP"`, `"RPPvP"` (both rules) or `"Hardcore"`: `C_GameRules.IsGameRuleActive(Enum.GameRule.PvPRuleset)`,
  `.RPRuleset`, `.HardcoreRuleset` (and `C_GameRules.IsHardcoreActive()`), each looked for before it's called and
  called in a `pcall`; anything missing, failing or secret counts as not active (normal). Not verified in game:
  these rule names come from other authors' reports.
- **The merge, once** (`P.MergeOld`, the first thing the engine's start-up job does, over frames within its
  budget): houses saved under a realm before (`"CAMWOW EU1 Realm 2 PvE-Horde"`, until about 2026-11-17) are the
  same auction house, so each is merged into its key of now (`P.NewKey`: the realm name's last word says the
  ruleset: `PvP`, `RP`, `RP-PvP`, `Hardcore`; `PvE` and anything else the normal server's) and goes. Item by
  item, each taken out of the old house as it's merged (a logout halfway never merges one twice):
  `items` every day of both (90 at most, those over 14 days old without a distribution), a day both have its lowest of both and the newer's count, the last
  scan the newer's; `flow`, `own`, `sold` the days of both, a day both have added up (other scans, other
  auctions: what one house would have counted); `friendSold` a day both have the one watched longer;
  `friends` the newer; `scans` the points of both (a time both have: the target's), `daily` the days of both (a
  day both have: the high and low of both, the open of the one whose last scan was earlier, the close, count,
  time and whose of the later), their `who` indices turned into the target's `who` (names added, `WHO_MAX`; a
  name without room: its points go); `unwatched`, `scan`, `friendScan` the later; anything else the target
  doesn't have is kept. My auctions' `posted` house and the price alerts' `alertsFired` marks move along. With no
  old house left it's a look at the keys.

**Scanning**, only with the auction house open, never in a fight (`LT.InFight`), on the driver frame (hidden
while there's nothing to do):

- Item by item (`P.ScanItems`): `C_AuctionHouse.SendSearchQuery(itemKey, price ascending, true)` one at a time,
  polite: 2 s apart (`POLITE_GAP`), only when `IsThrottledMessageSystemReady` isn't
  false, never within 5 s of the player's own request or while they list an auction (`P.Paused`, status `paused`); the
  answer read 0.2 s after its event: the first 50 rows' lowest for one, my own auctions left out
  (`numOwnerItems`, `containsOwnerItem`), and the listed quantity; no rows: none listed; no answer in 3 s: the
  price stays. Gear is searched with its item level (`GetDetailedItemLevelInfo`, else `P.levelHint`: Margins'
  recipe's). Margins' recipe checks and its fallback use this.
- **Scan notes** (setting `scanNotes`, on): `P.Note` prints a short chat line when a scan starts, finishes (`P.Finish`)
  and when the house closes after a note. Closing during a scan says after how many seconds it was aborted (since
  the scan was asked) and whether the game had answered yet: the numbers to find out whether an aborted
  `ReplicateItems` still counts for the game's 15-minute limit (not known yet).
- A scan that keeps nothing says so (`P.Fallback`, a `P.Note` line): no answer in time (90 s), or an empty one.
  `P.lastEnd = { kind = "done" | "cancelled" | "aborted" | "noanswer" | "empty" | "held", n, at, secs, came }`
  records how the last scan ended (aborted: the house closed before it was kept, `secs` after the ask, `came`: the
  game's answer had come). The 15-minute limit is the game's; WhyPoor? stores its own time (`replicated`) and
  only says what is left of it. It can't block another addon (Auctionator...) from asking (replacing
  `ReplicateItems` would taint their calls); it reads their answer instead (Others' requests, below).
- **Progress window** (`ScanWindow.lua`, setting `scanWindow`, on): a small window above the auction house frame
  while a scan runs (`S.State`: waiting for the game with seconds, listings read of total with a bar, keeping
  it), then 8 s with how it ended (done: you can close; no answer / empty: nothing kept; aborted: also shown after the house closed). Hidden when the house closes otherwise. Built on the first scan; `P.ShowProgress` (from the driver tick and scan start/end) refreshes it, its own
  OnUpdate (4 a second) runs only while shown.
- **On opening** (`AUCTION_HOUSE_SHOW` sets `P.autoScan`; the driver's next tick, never in a fight): a full scan
  (`P.ScanFull()`, below) when WhyPoor? is on, its setting `autoScan` (on) and the game's 15 minutes since the last
  answered one are over (`replicated`). It is one request, then read locally, so the throttle stays free for the
  player (the Post button and searches need it: Blizzard's sell frame only posts while
  `IsThrottledMessageSystemReady()`). Within the 15 minutes nothing is asked, but `P.ResumeHeld()` reads a list of
  ours the house closed on while it was read (`unread = { at, n }`, saved on closing; only while the game holds a
  list of that same size and within the 15 minutes; it keeps the list's own time). Margins alone scans only when its
  button asks, as before. The buttons on the auction house window (`Wn.MakeScanButton`, left of the WhyPoor?
  button): *Full scan* calls `P.ScanFull(nil, true)`, which doesn't wait for our 15 minutes (its label counts down
  what is left of them, `nextFull`, a hint only; while the game holds a list it didn't answer with, `Status().held`,
  the same button is *Use game's list*). There's no price check button any more (browse lists are read as they
  come, below). `P.Status()` says what's going
  on (`running`, `kind`, `waiting` for the game's answer, `paused` for the player, `foreign`, `done` of `total` rows
  read, `committing` while it's kept, `nextFull`, `held`): the window's line.
- **Others' requests** (`P.Hook`, once at the engine's start): post-hooks (`hooksecurefunc`, nobody's call is
  touched or tainted) on the auction house's requests (`SendSearchQuery`, `SendSellSearchQuery`, `SendBrowseQuery`,
  `RequestMore...`, `Post...`, `PlaceBid`, the commodity purchase, `CancelAuction`, `Query...`). Ours go through
  `P.Ask`, which marks them; anyone else's is the player's (Blizzard's UI) or another addon's: `P.Acted` notes the
  time (`P.acted`, our item-by-item searches hold back for it) and someone else's `SendBrowseQuery` starts a browse
  session (`P.BrowseAsked`, with its query: Browse lists, below). Another
  addon's `ReplicateItems` (Auctionator, TSM...) is read too (`P.Foreign`, then `P.StartForeign` once nothing of ours
  runs, kind `replicate` with `foreign`): the same waiting and polling as ours, silent when it gets no answer, and
  its answer starts the game's 15 minutes for us as well (the limit is the client's, whoever asked).
- **The player's own searches** (Buy and Sell tabs, other addons): every `COMMODITY_SEARCH_RESULTS_UPDATED` /
  `ITEM_SEARCH_RESULTS_UPDATED` that isn't our search's answer is noted (`P.seen`, 50 at most) and read by the
  driver 0.2 s later, one a frame (`P.ReadSeen`), like one of ours (`P.Store`). A commodity's rows come cheapest
  first (the first 50); an item's come in the player's sort, so only a complete answer
  (`HasFullItemSearchResults`) is read, all its rows. No AH traffic of our own.
- **Browse lists** (`P.browse`; Auctionator's default scan, the Buy tab's searches): WhyPoor? sends no browse
  search of its own (the old price check button is gone), it reads the lists others ask for, so it costs no traffic.
  Auctionator's default scan is an empty `SendBrowseQuery` paged with `RequestMoreBrowseResults` to the end (its
  `ReplicateItems` scan only when its "replicate scan" setting is on: Others' requests, above). A session starts at
  someone's `SendBrowseQuery` (`P.BrowseAsked`; an answer whose ask we didn't see starts one too, never whole). The
  first `AUCTION_HOUSE_BROWSE_RESULTS_UPDATED` after the ask is its answer (`GetBrowseResults`, copied once), each
  `..._ADDED` brings its page; a later UPDATED (the list refreshed or replaced unseen) only marks it `dirty`. The
  events only queue (`P.BrowseEvent`); the driver takes `BROWSE_ROWS` (500) a frame (`P.TakeBrowse`): per item the
  lowest `minPrice` of its item keys (my own listings included: the rows don't say) and the sum of
  `totalQuantity`, at the time the page came. Once the list held still `BROWSE_SETTLE` (2 s), or the house closed,
  what's new is kept (`P.KeepBrowse`, a coroutine, 2 ms a frame, never while a scan of ours or the prune job runs:
  they go over the same items): each item like a single search's answer (`P.Merge`; a watched item's point too,
  `P.Record`). A **whole** list (`P.WholeQuery`: no search text, item classes or level range, no filter but all
  qualities or none; read to the end, `HasFullBrowseResults`, not dirty) also says "none listed" for every other
  item of its house, at the time it was asked (`summarized`, a `P.Note`). It is not a full scan: `h.scan` and the
  last full scan (for the flow) stay, no listings, spread or flow, and `W.Share.Scanned` isn't called, so friends
  get no offer of the house from it. Only items a friend watches go to them, as after a search
  (`W.Share.Searched`: the `wf` points, a few small messages a minute at most per friend; Share.lua's limits).
- **Older never over newer** (`P.Merge`): an answer older than the item's last kept one (a held list read late, a
  browse page kept after a search) doesn't replace `seen`, `low` or `qty`; it only lowers its own day's lowest (and
  gives the day a distribution where it has none). An older "none listed" changes nothing.
- Everything (`P.ScanFull`): `ReplicateItems` (automatic callers like Margins' button only when the last answered
  one was 15 minutes ago, `replicated`; the button always), then `REPLICATE_ITEM_LIST_UPDATE`, which is when
  `replicated` is saved (an aborted ask that got no answer doesn't hold the next back), then every row read in a coroutine 2 ms a frame (a look at the
  clock every 50 rows): `GetReplicateItemInfo(i)` (0-based) gives a stack's `count` and `buyoutPrice` (for the
  whole stack), the `owner` and the `itemID`; rows without a buyout (bids only) aren't counted; my own
  (`owner` is my name) count in how many are listed, not in the lowest. Then it's kept, also in slices: every
  item in it, and every item known here that wasn't (none listed); an item not seen for 14 days goes. The
  auction house closing while the rows are read drops the scan; once they're read it's kept. No answer in
  `FULL_WAIT` (90 s; the clock restarts whenever the list's size changes, never past `FULL_CAP`, 180 s) or no rows:
  the caller's fallback items, searched one by one. The event can come late or never (a 400k-listing house), so
  `P.PollReplicate` also looks at `GetNumReplicateItems()` each tick: a size different from before the ask that
  held still `POLL_STABLE` (1 s) counts as the answer (the same size could be an older list: no proof). No answer
  but the game holds a list (`P.HeldCount() > 0`: other addons, e.g. Auctionator, ask `ReplicateItems` too, which
  our `replicated` stamp doesn't see): `lastEnd.kind = "held"`, a chat note, `Status().held`, and the *Full scan*
  button turns into *Use game's list*, which calls `P.ReadHeld()`: reads it as it is, only on that click, the
  chat note says "from the game's current list", `replicated` stays untouched. Closing the house drops the offer.
- A price for one is rounded to whole copper (0: under half a copper each).

**History and judgement** (`P.Get`):

- `value`: the time-weighted median of the daily lows of the last 14 days, each day weighing
  `0.5 ^ (age in days / 7)` (aux's way of judging a price: the daily minimum buyout, a weighted median; the
  weights are ours). One day is enough for a value; `days` says how many it rests on, `confidence` how sure.
- `unstable`: with three or more days, the median distance of the lows from their median is more than half
  of it; with two, one is more than three times the other.
- `confidence`: `"high"` with 4+ days, not unstable, the last scan at most 3 hours old (`P.STALE`) and 3+
  listed; `"medium"` with 2+ days, not unstable, at most a day old; else `"low"`. A friend's data is never high.
- `perDay` (bought **or** taken back: a scan can't tell them apart): two full scans of the same house in one
  session, 15 minutes to 48 hours apart, are compared. A listing (`count`, `buyoutPrice`, `owner`) of the first
  whose time left (`GetReplicateItemTimeLeft`'s band) was at least the time between the scans (the band's
  shortest time, `GetTimeLeftBandInfo`) couldn't have expired; if it's missing from the second, it left early.
  What a named seller lists anew of the item counts against what they had leave (relisting, undercutting), so
  only the rest is gone. Per day the gone quantity and the seconds watched add up (`flow`); `perDay` = gone x
  86400 / seconds once at least 2 hours were watched. The listings of the last full scan are kept in memory
  only (100,000 at most), so it needs two full scans in one session. A buyer taking part of an anonymous
  listing counts it all as gone.
- `sells` (my own auctions, any price): the game's `AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION`
  (`AuctionSold` 4, `AuctionExpired` 5, the item's name, maybe the auction's ID): Blizzard_Game routes it on
  every client of the Mainline family (Forever's too) to the "A buyer has been found..." / "...has expired"
  chat line, so it comes anywhere, not only at the auction house. Matched by the ID to `posted` (my auctions as
  `GetOwnedAuctionInfo` listed them: item, quantity, house; asked for with `QueryOwnedAuctions` after
  `AUCTION_HOUSE_AUCTION_CREATED`, and read on every `OWNED_AUCTIONS_UPDATED`), else by the name to the oldest
  such auction, else by the name to the item (`C_Item.GetItemInfo(name)`, an item the client knows). An owned
  auction listed as `Sold` counts too; each auction once; `AUCTION_CANCELED` ones never. `sells` = sold / (sold
  + expired) over 14 days, from 3 outcomes on. Posted auctions are forgotten after 3 days. Mail subjects and
  chat lines aren't read (the notification is the typed source).

**Selling** (`P.AHSale`): the unit price is the lower of the last scan's lowest and the value (the value alone
when none is listed). With `sells` and the deposit known: `sells x n x unit x 0.95 - (1 - sells) x deposit`
(the deposit comes back when it sells); else `n x unit x 0.95`, and the third result (nil) says it assumed a
sale. `P.Best`: the vendor's `n x sell price` (`C_Item.GetItemInfo`'s 11th) against that: `vendor-more` (a tie
too: certain money), `ah-more`, `vendor-only`, `ah-only`, `ah-unstable` (vendor), `no-price`.

**The deposit** (`P.Deposit`): open, the game's: `CalculateItemDeposit(location, duration, n)` for an item in my
bags that isn't a commodity (`GetItemCommodityStatus`), else `CalculateCommodityDeposit(item, duration, n)`;
the duration is the one last picked in the auction house (its CVar `auctionHouseDurationDropdown`, as Blizzard's
sell frame reads it; 1 when unset), rounded up to silver when `SupportsCopperValues()` is false (as the sell
frame shows it). The game's answer for one and for n is kept per item and duration; closed, that one for the
same n, or scaled when the game's deposit for n was exactly n times the one for one. No rule of our own:
otherwise nil.

**Long history of watched items** (for the Stocks tab's chart): the items on the watch list
(`LefthyToolsWhyPoorDB.watch`, account-wide, Stocks.lua's `St.List()`) keep more than the 14 daily lows, per house:

- `scans[item] = "<t>,<low>,<qty>[,<who>];..."`: every scan's lowest for one and how many were listed, newest first, 31
  days (`P.SCAN_KEEP`) and 3000 points (`P.SCAN_MAX`) at most; a point within 5 minutes (`P.SCAN_MERGE`) of the
  newest replaces it (a search right after a full scan is the same look). About 15 bytes a point. `who` (base 36,
  an index into `who`): a friend's scan (Friends' scans of watched items, below); none: mine, so every text saved
  before it is read as mine, unchanged.
- `daily[item] = "<day>,<open>,<high>,<low>,<close>,<qty>,<at>[,<who>];..."`: a point a day, newest first, 3 years
  (`P.LONG_DAYS`, 1098 days): the day's first, highest, lowest and last scan's price for one (open, high and close
  left empty when they're the low: a quiet day is short), the last scan's count and its seconds into the day
  (`at`; empty: not known). About 15 to 30 bytes a day. `who`: the day's last scan was that friend's (none: mine).
- `friendSold[item] = "<day>,<gone>,<span>;..."`: friends' flow of a watched item, a day each (the whole day as the
  friend told it, newest first), kept LONG_DAYS like `sold`: per day the report watched longest.
- `who = { name, ... }`: the friends whose scans `scans` and `daily` hold (their character name as Beacon has it),
  200 at most (`P.WHO_MAX`; a new friend beyond that: their points aren't kept); never renumbered.
- `sold[item] = "<day>,<gone>,<span>;..."`: a watched item's flow days (the same format, newest first), kept
  LONG_DAYS like `daily`, seeded from `flow` when it's watched, recorded with the flow on each compare of two whole
  scans (`P.AddSold`: only the first entry read and rewritten), pruned and dropped with the rest of its history.
- `unwatched[item] = t`: when it left the watch list.

*Listing distribution* (a full scan only: a single search reads the cheapest rows, not all): `P.ReadAll` keeps each item's
listings (unit price, count; my own left out, like the lowest) and `P.Commit` turns them into `P.Dist`: min, q1, median, q3
(weighted by the count of each stack: the lowest price with that share of the items at or under it), the weighted mean, `wh`
(the highest price within q3 + 1.5 x IQR), max, the number of listings and up to 3 outliers (above that fence, highest first).
`P.DistText` writes it as base-36 differences along the way up, `min:q1-min:med-q1:q3-med:wh-q3:max-wh` (empty: 0) and, in
the full form, `:mean-min:n:max-o2:max-o3`. The short form (about 8-14 bytes) goes into the items entry's day, a fourth
field, `<day>,<low>,<qty>,<dist>` (every item scanned, unwatched too, 14 days like the lows); the full form (about 14-24
bytes) into a watched item's `daily`, a ninth field after `who` (`...,<at>,<who>,<dist>`, who empty when it's mine), a day's
newest scan's. The same day scanned again replaces it; a scan that lists none and single searches leave it. Days from before
the feature have none (the chart draws them as the price line). `P.DecodeDist`, `P.DistByDay(item)` (the daily's, else the
items entry's, by day) and `P.Series`' day points (`dist`) read it. `P.Usage()` / `/whypoor data` count the saved text of each
store per house (`items`, `daily`, `scans`, `sold`, `friendSold`, `flow`, `own`, `friends`, each text plus about 14 bytes of
the saved file's syntax) and the long history per watched item.

*How long things are kept:* `items` 14 days of lows and distributions per item, then the low only (and count) up to 90 days
(`P.LOW_DAYS`; `P.Merge` strips an older day's fourth field; an item not seen on a scan for 90 days is dropped; the value and
the ideas still read 14 days; the Alt chart shows older days as dots and a line; old saves read as before); `scans` 31 days and 3000 points; `daily`, `sold` and `friendSold` 3 years (`LONG_DAYS`), an item off the watch list
14 days; `flow`, `own` 14 days; `friends` 14 days.

*Recording* (`P.Record`): a full scan's commit and every single search (`P.Store`) record a watched item's price;
none listed records nothing. Stocks.lua changes the list without telling, so `P.WatchSet()` builds the set from
it anew (the list is short): once per commit, then a set lookup per item, so a full scan costs nothing more per
item; once per search. Only each text's first entry is read and rewritten, the same work however long the
history; a price older than my newest point is left out (they come in time order). A friend's point (Friends'
scans of watched items) is put in its place by time (`P.AddPoint`, walking only the points newer than it: theirs
are hours old at most): never over one of mine (at the same time or within 15 minutes, `P.FRIEND_GAP`, of any other
point it's left out: theirs fill the hours no one else watched; their own point told again replaces theirs), and
one of mine within 5 minutes of a friend's replaces it. The point's day merges both (`P.AddDay`): the high and low
over every scan, the close, count and `at` of the day's newest scan (a friend's only when newer than the day's
last, never at the same time as mine) and whose it was; the open stays the day's first known. A friend's point
that's left out leaves the day alone too, so the day and the scans agree.

*Watching* (seen by `P.WatchSet`, called by the commit, searches, `P.Series`, `P.SeriesSpan` and pruning): an item
that came onto the list loses its `unwatched` mark, and its `daily` starts from its items entry's daily lows
(open = high = low = close = that low, `at` known for the day of its last scan) in each house that has none yet.
One that left is marked; its long history stays 14 days (`P.UNWATCH_KEEP`, so adding it back loses nothing),
then pruning drops it. One that left while the engine was off is marked when pruning next starts.

*Reading* (`P.Series(item, from, to)`, my faction's house): `"scan"` when `from` lies at or after the
item's oldest kept scan point (the whole span is kept scan by scan): those points between `from` and `to`. Else
`"day"`: the long daily history, plus the items entry's daily lows for days it hasn't (an unwatched item has only
those: its 14 daily lows), each with `t` = the day's last scan when known, else the day's noon (UTC days, as
`P.Today`); price = the day's low; between `from` and `to` by `t`. `P.SeriesSpan`: the first and last of all
those points (scan and day) and whether the item is watched. Decoded texts are kept while they stay the same
(`P.long`). A friend's point (or a day whose last scan was theirs) has `from` = their name. The rest of the engine
(`P.Get`, `P.Value`, `P.History`, Share) reads only `items`, as before.

*Sold, with friends* (`P.SoldSeries`): a day takes my numbers (`sold`, then `flow`) or the friends' (`friendSold`),
whichever was watched longer, never both added up: two players' scans see the same listings go, so adding would
count the same sale twice. A friend tells their whole day each time (not what changed), so a later report of the
same day just replaces theirs when it watched longer (`P.AddFriendSold`).

**Pruning**: when the engine starts, a job over frames drops friends' prices not seen for 14 days and items not seen for 90,
days older than 14 in `flow` and `own`, posted auctions older than 3 days, broken entries, and houses with
nothing left. It goes over copies of the keys and never alongside a scan. Watched items' long history
(`P.PruneLong`) stays whether or not they were on the auction house lately (their `items` entry may go after 90
days unseen, the long history doesn't): scan points older than 31 days or beyond the newest 3000 go, days older
than 3 years go; an item off the watch list for more than 14 days loses it all.

**Open questions** (not verified in game): the cut at a neutral auction house (classic's 15%? `P.AH_CUT` is
5%, so neutral prices are kept apart); whether `GetReplicateItemInfo` gives `owner` on Forever (without it,
relisting isn't recognised); whether a replicate row's `buyoutPrice` is the stack's on Forever as on retail
(Margins assumed it); whether the notifications carry the auction's ID; whether `ReplicateItems`' 15 minutes
are per account or per realm; random-suffix gear ("of the Monkey") shares one item ID, so its lowest is the
lowest of any suffix.

### Friends' prices

`Share.lua` (`W.Share`): auction house prices between friends over Beacon's B family, WhyPoor?'s letter `w`
(docs/beacon.md has the words). Only to builds from `PRICES_SINCE` on (their `V2`; older builds ignore an
unknown B word anyway, so nothing breaks), only while WhyPoor? is on with `sharePrices` (both ways: off, nothing
goes out and nothing is taken) and Beacon is on. Beacon takes at most 300 a minute from one friend; its tick
hands them to `B.TickPrices`, at most 25 a tick, nothing in a fight.

- **Same auction house only.** An auction house is named by `LT.Hash32(P.HomeKey())` (`"-Horde"` on a
  normal server: the same hash builds since the realm went empty send; another ruleset's its own). My offer
  (`wo`) says only that hash and how old my last full scan is; a friend asks (`wq`) only for their own house's
  hash, and I answer only a request for mine. Battle.net's realm field isn't used (its level was wrong on
  Forever: forever-platform.md). Ages, not times, go over the wire: two computers' clocks differ.
- **When.** After my full scan of my faction's house, an offer to every friend who reads them, at most every 10
  minutes per friend, and once to a friend first seen. A friend is asked when their scan is more than 10
  minutes newer than my newest data (my scan or the last friend's), one friend at a time (the newest), each at
  most every 30 minutes; a request without a message for 2 minutes is given up. A request is answered at most
  every 30 minutes per friend, one friend at a time.
- **What.** Only my own prices (never a friend's passed on): per item value, the last scan's lowest, how many
  were listed, the days the value rests on and whether it's unstable, at most 2000 items (those listed at my
  last scan first), packed into messages of 250 bytes at most, each saying how old its oldest entry is. 4
  messages a second at most, at low priority, only while fewer than 8 wait in Beacon's queues.
- **Taking.** Only from the friend asked, only for my house; an entry is kept only when it's newer than my own
  data of the item and than what a friend gave before, marked with the friend's name and when it came. `P.Get`
  shows the newer of mine and a friend's (with `friend`, confidence never high); my own `sells` and `perDay`
  stay mine. Broken entries are dropped; they go after 14 days like mine.

#### Friends' scans of watched items

One player scans only while at the auction house; friends together cover much more of the day. So each player's
watched items (Stocks' watch list) get the scans of friends on the same auction house into their long history,
marked as theirs. The same switch (`sharePrices`, its tooltip says so), only to builds from `POINTS_SINCE` on (their
`V2`; older builds ignore the unknown words), the same house rule (`LT.Hash32(P.HomeKey())`). Words `ww` and
`wf` (docs/beacon.md).

- **Subscribing.** My watch list (the first 40 that fit in a message, `WATCH_MAX`) goes to every friend whose build
  reads it, once when first seen and again when the list changes, at most every minute per friend; `1` in it asks
  for theirs (I have none yet), answered unless mine went the last 30 seconds (the two crossed). Theirs is kept in
  memory only (their next login sends it again), taken at most every 20 seconds; another house's isn't kept. Off or
  forgotten (gone 65 s, Beacon off): their list goes, and when it's on again lists are sent and asked for anew.
- **Sending.** After each full scan of mine (its commit) every item they watch, after my searches of their items
  those (once no search is running, 20 seconds at most), and my latest at once when their list comes: from my
  `items` entry (the last scan that covered it, at most 6 hours old, `POINT_AGE`): the price for one (empty: none
  listed), how many, and my flow of that day (gone, span: from `flow`, which every item has; empty: none),
  newest first, one age a message plus each entry's seconds older. At most every minute per friend (`POINTS_GAP`),
  at low priority, never in a fight. 20 items with flow: 2 messages (248 and 206 bytes in the test). Only my own
  data, never a friend's passed on (`items` and `flow` are mine alone).
- **Taking.** Only for my house, only items I watch (others skipped), each message checked whole first (a broken
  entry, half a flow, an age over 6 hours or more than 20 entries drop it all), at most 20 messages in 10 minutes
  from one friend; then `P.RecordFriend` (Long history: never over mine, gaps filled, days merged, flow kept per day
  where they watched longer) under their name. Events only note; Beacon's tick handles them, at most 2 ms a tick.
- **Shown.** The chart's point tooltip says "from <name>" (a day: "last scan that day from <name>"), their dots are
  a bit bigger and blue, and the big chart's info line counts them ("friends' scans: 3").

### The money data

`LefthyTools_MoneyData` (GPL v3, made by `tools/update-money-data.js`; its README has every field's
source and rule) holds what the drop data doesn't: the creatures worth farming with their reactions and
spawns, gathering nodes per zone map, fishing per zone, pickpocketing, disenchanting and limited vendor
stock. About 0.7 MB; its tables stay strings.

- **Loading.** `Data.lua` loads it with `C_AddOns.LoadAddOn` the first time any accessor is asked (never
  at login; asked once: a missing or disabled add-on gives `Dt.Problem()`, the game's reason; one loaded
  meanwhile by someone else is taken). Each entry is read when first asked and kept (`Dt.cache`, per
  table); nothing walks the whole data but `Dt.LimitedItems()` (once, ~300 items) and `Dt.Fishing`'s
  subzones (once per map, ~80 rows). `Dt.Use(data)` is the tests' hook.
- **What rests on what.** Everything is classic-db's (`basis = "classic"`), except: zone maps and
  positions (Forever's client tables, the quest data's placement rules), gathering skills (Forever's
  `Lock` table), which items can be disenchanted and the skill (Forever's `ItemDisenchantLoot`, item
  quality, level and flags), prices with `basis = "forever"` (Forever's ItemSparse), and reactions with
  `seenA` / `seenH` (what players' games saw on Forever, EG Link). Respawn times, loot chances, pools
  and fishing rules are classic's: Forever may differ.
- **Reactions.** Worked out as the client does (faction templates, or by reputation from a new
  character's standing, every race and class of the side, the friendliest when they differ); where
  players saw a creature of a faction without reputation react one way, that wins (4 creatures in this
  build: the Mesa Buzzards are hostile to the Horde on Forever). EG Link agrees with the worked-out
  reaction for 674 creatures. A creature of a faction with reputation (`rep`) costs standing: such a creature is
  in the data only when it's hostile to one side, and the ideas must not suggest killing one that isn't
  hostile to the player's side (a city's guards are hostile to the other side, and dangerous).
- **Counts.** A cluster's `n` is spawn points, `up` how many are up at once (classic's pools: herbs and
  veins are pooled, Elwynn Forest has 81 Silverleaf spawn points, about 12 up). For an estimate of nodes
  or mobs per hour, `up` is the number to use.
- **Fishing.** CMaNGOS' rule: skill ≥ base catches with (skill − base + 5)%, sure from base + 95.
- **Disenchanting.** Forever's client asks no Enchanting skill beyond knowing it (SkillRequired 0 in
  every row); Forever made some classic white items green, which can be disenchanted there.
- **Left out** (each counted when the tool runs): critters, totems, triggers, unattackable and unused
  creatures, ones with nothing to loot, ones only at events or in battlegrounds, ones friendly to both
  sides; loot of quests and scripts, items the client doesn't know; Forever's own creatures and items
  that classic-db doesn't have.
- **Checks.** The tool checks samples before it writes (Peacebloom and Silverleaf Herbalism 1,
  Mageroyal 50, Briarthorn 70, Copper 1, Tin 65, Silver 75, Iron 125, Mithril 175; Stormwind and
  Ironforge guards friendly to the Alliance and hostile to the Horde, Orgrimmar Grunts and Undercity
  Guardians the other way round; Booty Bay's bruisers left out; Elwynn's and Stranglethorn's fishing;
  disenchanting results; a limited pattern at its vendor), and `tests/whypoor_data.lua` reads every entry
  of the real file into the contract's shapes and checks the same facts through `W.Data`, plus a small
  fixture through every accessor.

### Crafting

`Crafts.lua` (`W.Crafts`, `Cr`): the cheapest way to get an item, crafting it (and its reagents) yourself included,
and what a recipe brings. Chronicle's margins work their numbers out with it (`Margins.lua`'s `Compute` is
`Cr.Recipe`), so the margins window shows crafted reagents too. Pure arithmetic over prices and recipe data: it keeps
no saved state, runs on no event and no frame of its own.

**The ways to get n of an item** (`Cr.Cost`):

- **ah**: the lowest buyout for one at the last scan that covered it (`P.Get(item).low`), times n. Never seen, or
  none listed at that scan: no AH price. Fewer listed than for 5 times n: `few` (the price for more is higher).
- **vendor**: what a vendor asks for one (`P.VendorBuy`: seen at a merchant, else Data/Recipes.lua's list of
  trade-goods reagents: threads, vials, flux, dyes, spices), times n. On a tie with the AH the vendor wins (it's
  certain). Basis `yours` when a merchant was seen asking it, else `forever` (the client's ItemSparse price).
- **craft**: every recipe the crafter knows that makes the item (`R.RecipeOf` over its known spells, of all its
  professions, Chronicle's record: `R.People` by the character's id). n / what a craft makes crafts, a fraction when
  it doesn't divide (what's left over goes into the next craft: the steady state of crafting again and again, which
  is what profit per craft and gold per hour mean). Its reagents are worked out the same way, at most `depth` (4)
  crafts deep, and never through an item already being worked out above it (the data has circles: Alchemy's
  elemental transmutes, Earth to Water to Air to Fire to Earth; and Goblin Mortar from a Goblin Mortar). Its time:
  each craft's cast (`C_Spell.GetSpellInfo`'s `castTime`, else 3 s and `castKnown` false) plus 0.5 s, of it and of
  every craft below it. An item made by several recipes: the cheapest.
- **bags** (only with `bags = true`): what the bags hold (`C_Item.GetItemCount`), at what it would sell for
  (`P.Best`: what you give up by using it). Only when that sale value is known (an item never seen on the auction
  house that vendors pay nothing for, or whose AH price isn't known, isn't counted from the bags) and when it's
  cheaper than the other ways (a bolt that sells for 95c isn't used when crafting one costs 20c). Partly in the
  bags: the rest another way (`mixed`). Each item in the bags is used once in one answer (a bar wanted by the recipe
  and by its bolts counts once).

The cheapest among the ways with every price known wins; a way missing a price only when there's no other
(`complete` false: `total` is then only what's known, never a cost to show). No price and no recipe: nil.
`oldest` is the oldest AH price used, `basis` the weakest of what it rests on (`yours` > `forever` > `prices`), a
friend's AH price says so (`friend`).

**Yields.** Data/Recipes.lua's `count` is the "create item" effect's base points, the middle of the range when the
craft makes a varying number (Heavy Dynamite: 3 for 1 to 5), and the data doesn't say which ones vary (104 recipes
make more than one). So an answer with a craft making several has `mayVary`, and the margins window says "~".

**Smelting**: Mining's smelting recipes are the recipe data's `smelting` (not a Professions tab line;
`R.Smelting()`, and `R.RecipeOf` knows them as line 186). Chronicle records only the crafting lines, so the ones the
character I play knows are asked of the game (`Cr.MySmelting`: `C_SpellBook.IsSpellKnown`, else `IsPlayerSpell`) and
added to its set (`Cr.KnownOf`, one set per what's known); an alt's smelting isn't known, so its bars are bought.

**Not counted**, said here so nothing pretends otherwise: recipe cooldowns (transmutes like
Arcanite) aren't known, so gold per hour assumes a recipe can be cast again at once; time spent buying isn't counted.

**A recipe** (`Cr.Recipe`): every field Margins' window and tests use (Margins.lua's `Compute` lists them); each
reagent `Cr.Cost(reagent, n)` without the bags (numbers that hold for every craft; `covers` says how many crafts the
bags' reagents hold); revenue at a vendor (`P.Vendor` times what a craft makes) and on the AH (`P.AHSale`: after the
cut, and P's deposit rule); profit the better one minus the cost; time its cast plus 0.5 s plus the sub-crafts'
(`subSeconds`); gold per hour profit / time.

**Break even** (complete recipes with a revenue): `breakEven` = the better revenue (AH after the cut, or vendor):
what all reagents may cost together; each reagent's `maxUnit` = floor((breakEven - the other reagents' cost now) /
its count): the most one may cost for the craft not to lose money. The details show "Break even: reagents up to X
per craft" and under each reagent not from a vendor "buy up to X each" (green while its price now is within it,
red over it; "a loss even if it were free" at 0 or less), and a note. The AH's deposit isn't counted (said).

**The verdict:** `reagentsSale` is what the recipe's reagents would sell for instead (`P.Best` each; one without a
known price adds nothing, and `reagentsSaleComplete` is false: it's at least that much).

- "sell reagents" (`reagents`): they sell for more than what the craft makes sells for, the better of vendor and
  AH. Comparing the two is enough, as getting the reagents costs the same either way. Needs the product's AH price
  (else it might fetch more there); holds even with a reagent's price missing (that would only add).
- "craft" (`profit`): a profit, every price known.
- "no" (`loss`): no profit, with the product's AH price known.
- nil (`price`): a price is missing, or a loss at a vendor for a product never priced on the AH.

**This character's recipes** (`Cr.Mine`): the recipes the character I play knows that make an item, each
`Cr.Recipe`, best gold per hour first. Kept until `Cr.Revision()` moves (`P.Revision()` and
`R.Revision()`); worked out at most 2 ms a call (a recipe at a time), going on at the next call, so the ideas'
driver spreads it over frames. A list where an item's data hadn't come yet is worked out again 5 s later.

### The ideas

**Worth your time** (`X.Worth`, on every run before publishing): `I.Get()` lists only what beats playing
normally; everything else is in `I.All()` and counted in `I.Hidden()`. The bar (`X.Bar`, `I.Bar()` now): an hourly
idea brings at least your own bar (`G.SetBar(copper)` / `G.OwnBar()`, per character in `goal[guid].bar`; set at the end
of the goal's details, under your own goal's fields (also opened by clicking the line above the Ideas list or its
message), or `/whypoor bar <gold>`, `auto` back); else 1.5 times your own gold per hour played (Goal's `G.Rate`, Chronicle), at least level x 2s an hour
(`least`); else, while that isn't known or your gold went down (`spent`), level x 10s an hour. A one-off brings half
an hour of the bar. A changed bar works the ideas out again (`I.BarChanged`). And at least 80% of its money rests on solid prices:
coin and vendor prices are; an auction house price is when it's steady, not of low confidence and 3 days old or
more (`X.Solid`); of one that isn't yet (a one-day price), what a vendor pays for the item still counts as solid
(`it.vendor`, kept by `X.Items`), and an idea whose solid money alone reaches the bar is kept whatever the share (a
new auction house price never hides an idea its vendor prices made worth it). Quests (playing normally) and selling the bags (their tab) are never listed. A kept idea gets
its main solid auction house item (`idea.star`: the price graph in its details) and two lines first in its why
(the bar it beats, the item's steady price). Nothing kept: the window says so honestly and why (the bar; how many
ideas only miss because a price is too new). The revision moves when any idea changes (`X.Signature` of all).

`Context.lua` (`W.Context()`, its rules in `W.ContextParts`) and `Methods.lua` (`W.Ideas` = `I`, its parts
in `I.parts` for the tests). Every number below is a named constant at the top of Methods.lua.

**Who I am** (`W.Context()`, read from the game when asked, nothing kept): level, class and race files,
side, gold, the zone (`C_Map.GetBestMapForUnit`, a cave or city floor taken up to its zone), professions
(`C_SkillInfo.GetSkillLineInfoByID` for the money-making lines, Lockpicking too; without an answer the game's
`GetProfessions` list, a child line counted as its base), known recipes (Chronicle's record of this
character: `R.People`), the group (`GetNumGroupMembers`, else `IsInGroup`), how many primary professions
(two at most: Herbalism, Mining, Skinning and the six crafts) and so whether one is free; `canPick`:
Pick Pocket known (`C_SpellBook.IsSpellKnown(921)`), a rogue of level 4 or more when the game doesn't say.
A secret value is left out.

**The bases.** Each idea's `basis` is the weakest of what its number rests on, strongest first:
`yours`, `forever`, `prices`, `classic`, `estimate`. A vendor's sell price is the client's own fact
(`P.Vendor`): its number line says `forever`, but it doesn't weaken an idea (so your own kills valued at
vendor prices stay `yours`); an auction house price makes it `prices` (with its confidence and age). The
fixed rest between kills (below) doesn't weaken it either: it's said as its own number line (`estimate`)
and keeps every grinding idea at medium confidence or lower. Confidence starts high and only goes down:
classic data medium, an estimated pace low, a price's own confidence, a price older than `P.STALE` one
step (and a warning with the oldest price's age), a friend's price said, an item without any price one step
and a warning. A part worth less than 5% of an idea doesn't weigh on it. Numbers that rest on classic data
or estimates are written with "~" and two digits.

**No price, no number.** An item's worth is the better of a vendor (`P.Vendor`) and the auction house
(`P.AHSale(item, 1)`: after the cut and the deposit lost), the auction house only with a robust `value`
that isn't `unstable` or of low confidence, or one of a single day (`days` 1, which `P.Confidence` calls low)
that's fresh (seen within `P.STALE`, as high asks), not unstable and with `X.ONE_DAY_QTY` (5) or more listed
at that scan (`X.OneDay`; its value says `oneDay`): an idea resting on one gets low confidence and the line
"Auction house prices from one day only". It's never a solid price (`X.Solid` wants 3 days), so Worth your
time still leaves it out. An item with neither counts as nothing and is said; when such
items make up a quarter or more of an idea's chances (or a craft's reagents aren't all priced, `complete
== false`), the idea gets `missing` (those items) and no `perHour`/`once`: listed after the others, not
ranked.

**Grind** (`grind:<creature>`), from `Dt.MobsOn` of the zone maps in `X.ZONES` (outdoor zones, no
capitals; a zone is looked at only when its quest levels, from Lodestar's data, come within 8 levels of
the window):

- *Which mobs*: not in an instance; hostile to your side (`reactA`/`reactH`), or neutral and a beast (a
  neutral humanoid may be a town's); not a critter, totem, pet or gas cloud; rank `normal` (`elite` only in
  a group, and then only with your own pace on it: a group's speed isn't guessed; never rares or bosses);
  its levels (the classic database's `health` range, else the Bestiary's) within the **window**: from one
  above classic's grey level (Lodestar's rule: such mobs still give experience) to one above yours (from
  two above, classic mobs miss you less, hit harder and resist more, so an even fight's pace no longer
  holds). Level 5: 1-6, 25: 19-26, 45: 36-46, 60: 52-61. At least 8 spawns on the map (`Dt.Spots`); the
  map where most of it spawns is its place (its three biggest clusters).
- *Worth per kill*: with 30 kills of your own (the Bestiary), yours: coin over kills, each item's count over
  kills, quest items (the database's flag) and greens or better the database doesn't list for that mob
  (world drops) left out. Else the classic database's (`Bt.Known`): the middle of its coin range (the drop
  data's `g=min-max`), each drop's chance once (the data has no stack sizes: said), quest items left out;
  world drops aren't in it (said on every grinding idea). Skinning when you have the line the corpse needs
  (`Dt.Mob().skin`: leather Skinning, herb Herbalism, ore Mining) and your skill reaches its highest level
  (classic's rule: below 100 skill (level - 10) x 10, from 100 on level x 5; skill 150 skins level 30, 300
  level 60): yours with 10 skinnings, else the database's chances.
- *Kills per hour* = 3600 / (fight + 20 s between kills + 2 s when skinning). The fight: your own pace on
  that mob (`Bt.Pace`, 5 timed kills at least, at your level or up to 3 below: you've only got stronger;
  the Bestiary is account-wide, so another character's counts); else its health at its middle level
  over your damage per second (the health of the mobs you killed at those levels over the time they took,
  10 timed kills at least: an estimate, said); else 35 s (an estimate on the slow side, said). Capped by the
  spawns: spawns x 3600 / respawn (said when it caps).
- In a group: said (loot shared, kills faster: the numbers are for playing alone).

**Pickpocket** (`pickpocket:<creature>`, rogues who can): a grinding mob's `Dt.Pickpocket` loot (chance x
the middle of its count), as many pockets an hour as its kills. Coin from pockets isn't counted (no rule
in the data for it: said).

**Learn** (`learn:<line>`), only with a free primary slot: Skinning, from the grinding mob whose skins add
the most an hour (kills slowed by the skinning), `needs` the skill its level takes; Herbalism or Mining,
from the zone whose nodes are worth the most at any skill, `needs` the highest node skill counted. One
idea per line, the best one.

**Gather** (`gather:herb|ore:<map>`) and **fish** (`fish:<map>`), only in zones whose quests start at
most two levels above yours (safe enough) and with the money data loaded: a node's worth is its loot's
chance x the middle of its count x the item's worth (a vein mined more than once isn't counted), averaged
over the zone's nodes at your skill weighted by how many there are, 20 nodes at least. Nothing measures
nodes an hour, so per hour uses 15 nodes (an estimate, low confidence, said). Fishing only where your
skill is at least the zone's (`Dt.Fishing().skill`: no getaways), 120 catches an hour (an estimate, said).

**Quest** (`quest:<id>`, once): Lodestar's quests open to you (`Q.Status` available or active, `Q.InRange`),
from every zone's list, with `Q.Rewards`: the money, the reward choice worth the most, and every reward
item; the basis `forever` for Forever's own quests, else `classic` (the money may be EG Link's, the data
doesn't say which). The place is the giver's (the ender's for one in your log); a group quest is said; at
level 60 it's said that a quest's money for its experience isn't counted. Needs Lodestar switched on: its
data add-on is loaded (`Q.Load`) on the first run, as Lodestar's own windows do. Which quests are open is
kept while Lodestar's data, your progress and level stay.

**Craft** (`craft:<spell>`, once): `Cr.Mine()`'s entries with `verdict == "craft"` and a profit (read:
`spell`, `item` (else `recipe.item`), `profit` (a craft's), `complete`, `basis`, `oldest`; asked again each unit
while `Cr.Mine` says it isn't done): the profit of one craft, said so. How many the auction house takes isn't
known (`perDay` counts listings bought or taken back early, so it's shown, never multiplied in); without it, low
confidence. Crafting's real limit is how many sell, so it's not per hour.

**The market** (once, only listings from a scan younger than `P.STALE`, each said to maybe be gone):
**flip** (`flip:<item>`): an item that isn't unstable or low confidence, whose listings go early at least once
a day (`perDay`: bought or taken back, from scans) and, when it's known (my own auctions), sells 0.5 or more;
bought at the lowest listing, listed again at its `value` (what its lowest listing usually is) less the 5% cut,
and the deposit lost on what doesn't sell only when both `sells` and `P.Deposit` are known (else a warning
says it isn't counted); at least 1s and 15% more than it costs. **Every market idea counts one item**: a scan
keeps only the cheapest listing's price, not how many are listed at it (the rest may cost more), and the
reason says so. **Vendorflip** (`vendorflip:<item>`): the cheapest listing at least 20c below what a vendor
pays.
**Disenchant** (`disenchant:<item>`, enchanters): a listing below what disenchanting it gives at your skill
(`Dt.Disenchant`: each result's chance x the middle of its count x its auction house worth, every result
priced there), at least 1s and 15% more, one; and `disenchant:bags`: what in your bags
(`W.Bags.List()`, not kept) is worth more disenchanted than its sale (`value` / `count`).
**Limited** (`limited:<item>`): `Dt.Limited` vendors not hostile to your side (`Dt.Mob(npc)`), the vendor's
price (a merchant's seen price, `P.VendorBuy`'s 2nd answer, wins), at least 1s and 15% under its
auction house sale; how many: the stock, at most a day's sales; its place the vendor's.

**Sell** (`sell:bags`, once): `W.Bags.List()`'s total and its five most valuable entries (an entry's
`value` taken as the whole stack's).

**Ranking.** Ideas with `perHour` first, by perHour x 1 (high), 0.75 (medium) or 0.5 (low); then the
once-ideas the same way; then those that need a price. At most 6 grind, 3 gather, 2 fish, 3 pickpocket,
8 quest, 5 craft, 6 flip, 5 vendorflip, 5 limited, 4 disenchant, 4 learn, 1 sell. `idea.rank`, `score`
and `group` (1, 2, 3) say where it stands. An idea whose place is in your zone says so first in `why`.

**The driver.** Nothing runs before the first `I.Request()`; then its events (level, skills, zone, group,
spells learned; bags and item names apart) and the Bestiary's changes only count. A request shows a
driver frame; on the next frame it compares the key of what the list rests on (those counts, `P.Revision`,
Chronicle's recipes, Lodestar's data and progress) with the published list's: nothing changed, it hides
again. Else a run starts (one that only prices or bags moved waits until 5 s after the last start, with
one timer, hidden meanwhile; a level, a skill, the zone or the group start it at once). A run is phases of
units (a Bestiary record, a zone's mob, a zone, a quest, an auction house item), as many a frame as fit in
3 ms (`debugprofilestop`; 30 where there's none), through `LT.Guard`: an error is reported once and drops
the run. The grinding candidates (the zone scan) are kept while your level, side, group, the money data
and the number of kinds in the Bestiary stay. When the run's list differs from the last (keys, numbers,
confidence, basis, texts, warnings), `I.Revision()` goes up and `I.Watch` callbacks run on the next frame;
then the frame hides. The window calls `I.Request()` when it opens and whenever it redraws or refreshes
while it shows the ideas: it costs nothing when nothing changed.

Open questions (in game, and data not verifiable here): whether every kill drops coin uniformly between
the data's min and max (CMaNGOS's loot code does); classic's skinning rule on Forever; Forever's fishing
skill per zone; the estimates (20 s between kills, 35 s a fight, 15 nodes and 120 catches an hour) against
real play; quest money at level 60.

### Crafting margins (Margins.lua, the Crafting tab: Crafting.lua)

Chronicle's until build 0.7.0-193, now WhyPoor?'s (`W.Margins`, `Mg`): no setting of its own (it's on while WhyPoor?
is; Chronicle's old `margins` stays unused in its saved table), no window of its own: the window's **Crafting** tab
(`W.Crafting`, `Cf`, added with `Wn.AddTab`: its own entries, rows, details, the overview when nothing is picked and
its controls on the line above the list: the profession picker, "By gold/h" / "By profit"). Its list is worked out
a few recipes a frame only while the tab shows (`Cf.driver`). The overview has "Check all my recipes" (`Mg.ScanAll`;
"Go on (N left)" after a stop, "Stop" while it runs). The details: who makes it, each reagent the cheapest way
(`D.Item` with the whole way in its hover; a crafted one's "craft it: ..." line), the numbers, notes, "Check AH"
(`Mg.ScanRecipe`) and "Show in my profession window". The profession window's **Margins** button (setting
`craftButton`, on) opens the tab on its recipe (`Cf.OpenOn`) and checks it at an open auction house; the auction
house has only WhyPoor?'s button. `/chronicle margins` and `/whypoor crafting` open the tab. The window asks for
the ideas only on the Ideas and Market tabs (Crafting and Bags never make them work). What follows is the
section as it was in chronicle.md; the window it names is the tab now.

#### As it was

Setting `margins` (on): what my recipes cost to make and bring, and gold per hour, from auction house and
vendor prices. `Margins.lua` (`C.Margins`, `Mg`) picks what to scan and works the numbers out; the prices and
the scans are WhyPoor?'s price engine's (`Modules/WhyPoor/Prices.lua`, `W.Prices`; whypoor.md, Prices), which
runs while this setting or the WhyPoor? module is on. `MarginsWindow.lua` is the window and the buttons.
Margins itself sends nothing; WhyPoor?'s own setting shares prices with friends (whypoor.md, Friends' prices).

**The client.** WoW: Forever has retail's profession window (`Blizzard_Professions`, `ProfessionsFrame`,
with Camelot overrides; the recipe shown is `ProfessionsFrame.CraftingPage.SchematicForm:GetRecipeInfo()`)
and retail's auction house (`Blizzard_AuctionHouseUI`, `AuctionHouseFrame`, its TOC allows camelot through
a `[Game]` file): `C_AuctionHouse` with `SendSearchQuery` (100 a minute, its documentation says),
`ReplicateItems` (the whole auction house) and `IsThrottledMessageSystemReady`, not classic's
`QueryAuctionItems`. None of the query functions is marked `HasRestrictions` (only buying, bidding and
posting are), so they're called from our driver, not only from a click. Search results: a commodity's rows
have a price for one (`unitPrice`); an item's an auction's `buyoutAmount` for its whole `quantity` (what
`PlaceBid` is given), so one is the buyout divided by the quantity; replicate rows (0-based indexes) have a
stack's `buyoutPrice` and `count`. Merchants: `GetMerchantNumItems`, `GetMerchantItemID`,
`C_MerchantFrame.GetItemInfo(i)` (`price` for `stackCount`, `hasExtendedCost`).

**Prices** (the engine's, `LefthyToolsWhyPoorDB.prices`): `Mg.AHPrice(item)` is `{ p, q, t }` of my
faction's auction house (the last scan's lowest for one, nil when none is listed; how many; when), `Mg.VendorPrice`
what a merchant asked for one (every item a merchant showed, for gold only), else `Data/Recipes.lua`'s `vendor`
(a hand list of Classic's trade-goods reagents, priced from ItemSparse: Recipe data, below), `Mg.SellPrice` what
a vendor pays. The engine keeps every item it saw (14 days); Margins' own saved prices (`LefthyToolsDB.margins`)
went over to it once and are gone.

**My recipes** (`Mg.MyRecipes`, kept per `R.Revision`): what my characters know (`R.People`'s
`mine`, whatever realm the record names: Forever's realm doesn't matter) that makes an item; a recipe two of them know goes by the one I play, else the
best skill. `Mg.Items`: every reagent and product of them (kept) and those the auction house is asked for
(the products and the reagents no vendor sells: threads and the like aren't searched).

**The numbers** (`Mg.Recipe(spell)`, `Mg.Compute(entry)`), worked out by WhyPoor?'s crafting part
(`Modules/WhyPoor/Crafts.lua`, `Cr.Recipe`; docs/whypoor.md, Crafting, has the rules in full):

- a reagent's price: the cheapest way to get it: the AH's (lowest buyout for one, any age), a vendor's (wins a tie),
  or **crafting it** with a recipe the crafter knows (the character the recipe goes by, all its professions; none
  of mine knows the recipe: the character I play), its own reagents worked out the same way, up to 4 crafts deep,
  no circles. None: the recipe has no cost and no profit ("missing a price"). Reagents in my bags count at that
  price too (they could be sold instead); `covers` says how many crafts the bags hold. A reagent bought on the AH
  (also below a crafted one) with fewer listed than for 5 crafts is "few";
- cost: the reagents' prices times how many it needs (a crafted one: its reagents' share, n / what a craft makes);
- revenue: at a vendor `C_Item.GetItemInfo`'s sell price times how many a craft makes (the data's `count`,
  the middle of a range when it varies: "~" in the details); on the AH its price for one times as many, less the 5%
  cut (`P.AHSale` once W.Prices has it; the deposit isn't counted by Margins' own, and the details say so). Both,
  and their profits, are shown;
- profit: the better revenue minus the cost (`best`: vendor on a tie, it's certain);
- time per craft: the spell's `castTime` (`C_Spell.GetSpellInfo`) plus `OVERHEAD` (0.5 s), plus the same for each
  sub-craft of a crafted reagent (`subSeconds`); unknown: 3 s, and the details say so; gold per hour: profit × 3600
  / time;
- `oldest`: the oldest AH price used (the reagents bought there, also below crafted ones, the product when it's sold
  there);
- `verdict`: "craft", "sell reagents" (the reagents sell for more than the product), "no", or nil (not known).

The details show a crafted reagent's source as Craft, with a line under it ("craft it: 1 Bolt of Linen Cloth from 2
Linen Cloth, 1.5 s": the recipe's own numbers and a craft's time; lines that don't fit are left to the hover), the
time spent on sub-crafts beside the time, the whole way down in the reagent's hover, and notes for crafted
reagents, a sub-craft's unknown cast time, a varying yield and "its reagents would sell for more".

**Scanning** is the engine's (whypoor.md, Prices: only with the auction house open, never in a fight, its
pacing and reading); Margins says what:

- One recipe (`Mg.ScanRecipe`: the profession window's button, the details' Check AH): its product, then
  its reagents no vendor sells, item by item (`P.ScanItems`, before what a scan by items has left; during a full
  scan nothing, the full scan has them). Gear without an item level from the game is searched with its
  recipe's (`P.levelHint` = `Mg.LevelHint`).
- Everything (`Mg.ScanAll`, "Check all my recipes"): a full scan (`P.ScanFull`, every item of the auction house)
  once the last was 15 minutes ago; too soon, no answer in 90 s or nothing in it: by items, the wanted ones
  without a price younger than 30 minutes (`FRESH`), so a scan that stopped goes on where it was (the button
  says "Go on (N left)").
- The auction house closing ends a scan by items; Stop (`Mg.Cancel`) too. `Mg.Status` is the engine's
  (`P.Status`) with what's left of my recipes' items.

**The window** (`LefthyToolsMarginsFrame`, `C.OpenMargins(spell, nextTo)`, `C.ToggleMargins`; `/chronicle
margins`): its own (`LT.Window`), not a page of the journal: it belongs with the auction house and my own
profession window, and opens next to them (right of the window it was opened from, if there's room). On
top a profession to pick (`AddPicker`), the sort (gold per hour, profit per craft) and the scan button with
its state in the bottom bar. Left the list (`C.NewList`, Professions.lua's pool): every recipe of mine with
a profit, a skill-up dot (the character's skill), name, profit, gold per hour, where it sells best, the
prices' age; older than 3 hours (`STALE`) greyed; how many have no price yet. A click shows the details on
the right: the crafter, each reagent (source, its cost, a hover with vendor and AH prices, how many listed,
in the bags), cost, both revenues with their profits, profit, time, gold per hour, the bags, the age, notes
(few on the AH, open the auction house, the deposit, an unknown cast time), Check AH and Show in my
profession window (`C.OpenInMyProfessionWindow`, Professions.lua's). While shown it looks at the scan every
0.25 s and works the list out again a few recipes a frame (2 ms): at once when prices or recipes changed,
at most every 2 s during a scan or for items' data and the bags (`GET_ITEM_INFO_RECEIVED`,
`BAG_UPDATE_DELAYED`, listened to only while it's shown). Hidden: nothing.

**The buttons.** "Margins" on the profession window's recipe (a child of the `SchematicForm`, at its top
right corner; shown for a recipe that makes an item; the form's `Init` is post-hooked to update it, on the
next frame) opens the window on it and checks it at an open auction house. The recipe's ID is the data's
spell; Forever's copies under other IDs go by the name of one of mine. "Margins" on the auction house (a
child of `AuctionHouseFrame`, its top right, left of the close button) opens the window. Both are made after
`ADDON_LOADED` of Blizzard's add-on, on the next frame; children of Blizzard's frames so the controller's
navigation (it collects the panel's descendants) reaches them, at corners where they don't stand between
Blizzard's buttons. Not verified in game yet: whether the profession window and the auction house can be
open together (both are UI panels), and that the corners are free.

### Stocks (the Stocks tab: Stocks.lua)

The window's **Stocks** tab (`W.Stocks`, `St`, added with `Wn.AddTab` after Crafting; `/whypoor stocks`): a watch
list of items and their price on my faction's auction house over time. Informational only.
- *To the charts*: an item's details have "Big chart" (`W.Chart.Open`) and "Add to dashboard" (`Ch.dash.AddItem`;
  "On the dashboard", greyed, once it's there) with "Dashboard" (`Ch.OpenDashboard`); the overview has "Dashboard".
- *The watch list*: `LefthyToolsWhyPoorDB.watch`, account-wide, item IDs in the order added (`St.Watch`,
  `St.Unwatch`, `St.Watched`). A row: icon, name, the latest daily low (`P.History`'s last day; grey when it's
  older than yesterday) and the change since a week ago ("+12% vs. 7 days ago", green up, red down: against the
  latest day at least 7 days before the last, else the oldest day known; one day: "One day of prices so far"),
  then its days of supply when known ("· ~4 days of supply": Charts, days of supply).
  The line above the list: "N watched"; empty: "Search for an item above and add it to watch its price."
- *The search*: a box on the line above the list (`T.Controls`, its hint "Search an item: name, link or #id"),
  like a stock app's ticker search.
  - *Suggestions* (`St.Type`, `St.Suggest`): from the first letter, a dropdown under the box (`St.drop`), up to 8
    rows (`St.MAX`): the item's icon, its name in its quality colour with the typed part in gold (`St.Marked`),
    its lowest price now (`P.Get(item).low`, "-" without one; worked out again only when `P.Revision()` changed)
    and "watched" if it's on the watch list. The order: names starting with the text, then names with a later word
    starting with it ("lin": "Bolt of Linen Cloth"; words end at spaces and `-()/:,."`), then names that have it
    anywhere; within each (`St.Better`): watched first, then those with a price on your auction house (in
    `P.Items()`; a bag item without one after), then the shorter name, then A-Z. The first two kinds come at once
    from the name index (below); "anywhere" ones come from the full search once it's done (0.2 s after the last
    key), added at the end. An item link or `#1234`: that item. While the index isn't complete the dropdown
    suggests from what's there and says "still reading names..." in grey at its bottom.
  - *The "+" / "-" button* (`St.NewPlus`): a small "+" at the right of each suggestion row and at the bottom right of each
    search result row (`T.Fill`; the rows are shared with the other tabs, so `Wn.FillRow` hides it first). It has its
    own click (the row's pick isn't triggered); on a watched item it is a "-" (`St.SetPlus`) that removes it.
  - *Keyboard*: Up/Down move the mark (Down from none: the first, past the last: the first again; Up from the
    first: none), Enter or Tab picks the marked one; Tab with none marked picks the first; Enter with none marked
    closes the dropdown and runs the full search at once (the list: every match). Escape closes the dropdown, a
    second Escape empties the box (and leaves it). Down in the box with text opens the dropdown again, so does
    the focus coming back. The mouse: a row marks it on hover, a click picks it.
  - *A pick* (`St.Pick`): the box shows its name (the list: the full search for that name, at once), the item is
    selected (`Wn.Pick`): its details on the right with the graph and Add/Remove; the box loses the focus.
  - *Closing*: the focus leaving (`St.CLOSE_DELAY` = 0.2 s later, so a click on a row lands first; not while the
    mouse is on it), a click elsewhere (`GLOBAL_MOUSE_DOWN`, listened to only while it's open, as our popup
    lists), another tab, the window hiding. It sits in the `FULLSCREEN_DIALOG` strata (our popup lists') above
    the window's frames, anchored under the box: 300 px wide from the box's left and at most 8 rows plus a status
    line high, so it stays within the window.
  - *The full results*: typing and waiting 0.2 s (or Enter with nothing marked) makes the list every item whose
    name has the text, any case (`St.Lower`: Lua's `lower` plus the accented capitals Ä Ö Ü É...): names starting
    with it first, then those with a word starting with it, then the others, each by name, 50 at most ("50 of 230
    found"). It goes over the name index's items once the index has looked at its lists (else over `P.Items()`,
    asking for unknown names as before). An item link or `#1234` in it is that item at once. A result already
    watched says "watched".
- *The name index* (`St.index`, `St.Wake`, `St.IndexStep`): made when the tab first shows, from `P.Items()`, the
  bags' items and the watch list, each name lowercased (kept in `St.lower`). Its keys: `"\2" .. name .. "\1" ..
  item` for a name's start and `"\3" .. the name from a later word on .. "\1" .. item` for each later word, sorted
  once (Lua's own string `<`): a keystroke is two binary searches and at most 40 keys after each (`St.SCAN`), plus
  the names that came since the last sort (at most 200, `St.FRESH_MAX`, looked at one by one); the work per
  keystroke is bounded whatever the number of items (`St.work`). The sort goes a slice at a time: runs of 64
  (`St.RUN`) sorted by `table.sort`, then merged two by two (`St.SortStep`); it runs again once 200 names came
  since the last one. Looked at again when the prices changed (`P.Revision()`), at most every 10 s (`St.REFRESH`):
  only items not in it yet are added (one that leaves the prices stays suggestible). Names the client doesn't have
  (`C_Item.IsItemDataCachedByID` false, else `GetItemInfo` nil) are asked for 50 at a time every second
  (`C_Item.RequestLoadItemDataByID`, `St.ASK_BATCH`, `St.ASK_GAP`), and added when `GET_ITEM_INFO_RECEIVED` brings
  them (success false: the item doesn't exist, not awaited any more); the dropdown is worked out again then.
- *The details*: the name, the last scan's lowest and how many were listed (`P.Get`), the price graph
  (`D.Graph`: 14 days of daily lows) and "Add to watch list" / "Remove from watch list". A removed item's details
  stay (with Add) until another is picked. Nothing picked: what the tab is.
- *What it costs*: nothing until the tab first shows, nothing while it isn't shown. Rows work out their numbers
  only in sight. The index works on a frame of its own (`St.indexer`, hidden when it has nothing to do, when
  another tab shows or the window closes; it goes on when the tab shows again), at most 2 ms (`St.BUDGET_MS`, the
  clock looked at every slice of 50 items or 200 keys) and 4000 units (`St.INDEX_PER_FRAME`: an item 4, a key placed
  1) a frame: about 20 frames to read 20000 names and 120 to sort their 40000 keys. `GET_ITEM_INFO_RECEIVED` is
  listened to only while names are awaited and the tab shows. A keystroke: the bounded lookups above and 8 rows
  drawn. A search starts 0.2 s after the last key and goes over the items on a frame of its own (`St.driver`,
  hidden when done or when the window closes; a search left then goes on when the tab shows again), at most 2 ms
  and 2000 items (`St.PER_FRAME`) a frame; names are compared lowercased (`St.lower`), so it only compares
  strings. `P.Items()` is fetched again only when the prices changed (`P.Revision()`). Memory: the index keeps two
  arrays of keys (about three strings per name).
- Pruning: a watched item keeps its long history (`scans`, `daily`: see Prices) even when it isn't seen on the
  auction house for 14 days; only its 14-day entry goes. An item off the watch list keeps it 14 days more.

### Price alerts (Alerts.lua)

`W.Alerts` (`A`): after each of your own auction house scans, **one line in chat** for everything on the watch list
that crossed a line: `WhyPoor?: [Copper Bar] 14s 80c (under your 15s) · [Linen Cloth] 1s 20c (+42% today)`. No
pop-ups, nothing in tooltips or bags; informational only.
- *The rules*: an item's own (`LefthyToolsWhyPoorDB.alerts[item] = { below = copper, above = copper, move = percent }`,
  account-wide; `A.Set`, `A.Clear`, `A.Get`, `A.Has`) and the module's setting **Tell me about big moves of watched
  items** (`moveAlerts`, on, with `movePct` 30%: every watched item; an item's own move wins). The setting's move
  needs at least 10c of change (`A.MOVE_MIN`: not 1c to 2c); an item's own move doesn't. Only items on the watch list
  are looked at: an unwatched item's rules stay, paused (`/whypoor alerts` says so), and work again once it's back.
- *What's compared*: the house's own scan (`P.Entry(house, item)`: its last scan's lowest buyout for one; never a
  friend's price), only when its saved text changed since the last look (`A.seen`, per house: two scans in one second
  count, the same price again doesn't) and its scan is at most 15 minutes old (`A.FRESH`). Under: `low < below`; over: `low > above` (strictly: "under 15s" is never 15s). A move: against the
  latest earlier day's **close** within 7 days (`A.REF_DAYS`; the watched item's `daily` history, only its first
  entries read), else that day's lowest from the house's 14 days; at least `pct` either way, rounded to whole percent
  in the line ("+42% today", green up, red down).
- *Once per crossing*: under (over) is told once, then again only after the price went back over (under) the line by
  5% (`A.MARGIN`); a move once a day each way (up and down apart). What was told is kept per house and item
  (`LefthyToolsWhyPoorDB.alertsFired[house][item] = { b, a, up = day, down = day }`), so a /reload or the next session
  doesn't say it again; setting or clearing an item's rules forgets it (new lines are told when crossed).
- *The line*: one per scan with every item that crossed, each `link price (reasons)`, the reasons joined by ", " (an
  item under its line and down 40%: both in its part); the items as links (a click shows the item, shift-click puts
  it in chat); at most 10 (`A.MOST`), then "and N more". In a fight it waits for the fight's end
  (`PLAYER_REGEN_ENABLED`, listened to only while a line waits; `LT.InFight`, so a stuck combat flag doesn't hold it
  forever: the next scan's line takes it along). The setting **A sound with price alerts** (`alertSound`, off): a
  short coin sound (`SOUNDKIT.LOOT_WINDOW_COIN_SOUND`) with the line.
- *When*: Prices.lua's `P.Finish` (a full scan kept, or a search item by item done) calls `A.Scanned(scan)` (one
  guarded line); it only notes the house. Not at login: only after scans.
- *What it costs*: nothing idle. After a scan a frame of its own (`A.frame`) goes over the watch list, 25 items a
  frame (`A.PER_FRAME`; each: the engine's cached decode and the first entries of its daily text), then hides.
- *Setting them* (`A.Details`, from Stocks.lua's `T.Details`, one guarded line at its end): the details of a watched
  item end with **Price alerts**: what's set now ("Now: under 15s, over 2g, moves of 30% or more (all watched
  items)."), the fields **Below** [ ] **Above** [ ] **Moves over** [ ] %, **Set** (Enter in a field too) and **Clear**
  (only when it has rules of its own). Prices for one, typed as for the goal: "1.5" or "1,5" (gold), "150g", "15s",
  "80c" (German "80k"), "2g 50s" (`A.ParseMoney`); a percent "30", "30%", "12,5" (`A.ParsePct`). An empty field: no
  such rule; all empty: cleared. Wrong input says so in orange under the buttons and keeps nothing: "Type a price like
  15s, 2g 50s or 1.5 (gold).", "Type the move in percent, like 30.", "Below has to be under Above.", "Type a price or
  a percent first." What's typed stays through the window's redraws until Set or Clear (or another item). Set and
  Clear say so in chat. An unwatched item: "Add it to your watch list for price alerts in chat after your scans." The
  fields are hidden at every details' start (`D.Begin`, wrapped once by Alerts.lua: no Window.lua change).
- `/whypoor alerts`: the setting's move, then each item's alerts (as links, unwatched ones "not watched: paused");
  `/whypoor alerts on` / `off`: the setting.
- Not done: a mark on the Stocks rows of items with alerts (it needs Stocks.lua's `T.Fill`; `A.Has(item)` is there for
  it).

### Item tooltips (Tooltip.lua)

Setting **Price trend in item tooltips** (`priceTip`, on by default; `OnInitialize` switches it on once, `priceTipOn`, for builds that had saved the old off default). A post-call on item tooltips (GameTooltip only)
reads the saved prices (`P.Get`, `P.History`); an item never seen on the auction house gets nothing.
- `Tp.Lines(item, altDown)`: "AH 50s 0c  +12% (6d)  low" (the move since the oldest daily low within 7 days, "low"/"high"
  at 15% or more under/over the usual price), a red "Price data outdated (N days)" when the newest price (own or a
  friend's, `get.seen`) is over a day old (localized: `L[...]`, German "Preisdaten veraltet (N Tage)"), and without
  Alt a grey hint.
- Alt held: a panel (`LefthyToolsWhyPoorTipPanel`) on the tooltip's right (left near the screen's edge): by default one
  box per day of the last 30 days (`Tp.Days`: `Ch.Points` grouped by day, each with `P.DistByDay`'s distribution when
  that day has one: the box q1 to q3, a white tick at the median, a dark dot at the mean, a whisker min to `wh`, dots
  for outliers; a day without one is a point on the price line, joined to a neighbour without; no day with one, or
  fewer than two days: the line instead). Extreme high outliers are trimmed at draw time like in the chart window
  (`Ch.Fence` over the days' lows: such a day isn't drawn, a day's listings above the fence are drawn at it; `Tp.Series`
  uses `Ch.TrimHigh`), so already saved scans are covered. Setting `priceTipLine` (off): the price line (`Ch.Points`, cut
  to 30 buckets) with the usual price dotted. Both: the listed counts as bars (orange where
  fewer than in the bucket before, blue otherwise); no days of supply; time labels under the price (`Ch.Ticks`: days, hours for a short span), the bars and the dot inset so the background covers them. Built only while Alt is held, from pools made
  once, redrawn only when the item or `P.Revision()` changed.
- Cost: off, nothing; on, one `MODIFIER_STATE_CHANGED` registration only while an item tooltip with prices is up
  (the handler only looks for Alt, then `RefreshData` and `Tp.Update`). Test: tests/whypoor_tooltip.lua.

### Charts (Chart.lua)

`W.Chart` (`Ch`): an item's price on my faction's auction house drawn like a stock app's chart, in three
places: the details' small graph (`D.Graph`: the Ideas' main item, Bags, the Stocks tab), the big chart window and the
dashboard. Informational only.

**Data.** `P.Series(item, from, to)` and `P.SeriesSpan(item)` (Prices.lua; points `{ t, price, qty, open, high, low,
close }`, resolution `"scan"` or `"day"`; `from`: a friend's scan, their name); without them `P.History`'s daily lows as
day points (at the day's noon, the newest at its last scan; no open/high/low/close). Every point is checked (numbers,
not secret) and sorted.
`Ch.PrevClose(item, from)`: the last scan in the two days before (a short span is scan by scan), else the last day's close
in the two weeks before. `Ch.All(item)`: everything known (its high, low, days with a price, the latest point), kept
while `P.Revision()` and the minute stay.

**Ranges** 1D (24 hours), 5D, 1M (30 days), 6M (182 days), YTD (from 1 January, local time), 1Y (365 days), Max (from
the first price). A range is available when it shows more than the next shorter one: 1D and Max whenever anything is
known, the others when there are prices before the start of the range that starts next after theirs; the others are
greyed ("No prices that far back yet"). The range shown at opening: the one kept (`ui.chart.range`) when available,
else 1M, 5D or 1D, else Max.

**The widget** (`Ch.NewWidget(parent, opts)`, `w:SetSize`, `w:SetSeries(points, from, to, res, extra)`):

- *The line*: a Line object per segment; the points are thinned to the width first (`Ch.Downsample`: at most `MAX_SEG`
  200, a tile 60; each of n/2 slices of the span keeps its lowest and highest point, the first and last always, so peaks
  stay). A segment across a gap (longer than an eighth of the span and than 18 hours for scans, 2.5 days for days) is
  drawn faint and gets no fill: it isn't known what happened there. Green when the span went up (from the previous close
  on 1D, else the first point), red when down, grey when flat. A dot on each point while there are 30 or fewer (a
  friend's scan: a bigger blue one, `Ch.FRIEND`).
- *The area under it*: columns about 3 px wide (200 at most), each up to the line's height there, a vertical gradient.
  Or, with *High/low* on and daily points, each day's low-to-high band instead.
- *Levels*: the previous close (1D) as a dotted line labelled "Previous close 2s 10c"; the usual price (`P.Get().value`,
  toggle *Usual*) as a dotted gold line labelled "Usual"; a small chart draws the usual price as a thin gold line. A level
  far outside the prices (under half the lowest, over twice the highest) isn't drawn, so it doesn't flatten the line.
- *Listed* (toggle, on by default; also on the dashboard's tiles and the details' small graph): how many were listed
  at each point, as bars in a panel of their own under the price (`Wd:VolumeRoom`: about a quarter of the big chart's
  height, a thin strip on small ones; only with counts and room; the price area starts above it at `self.base`).
  A bar is orange where fewer were listed than at the point before (scarcer), blue otherwise; the big chart has the
  panel's title, its scale (0 and the most in sight) and a line above it. `Ch.ListedChange(points[, a, b])`: "listed
  120 -> 40 (-67%)", the first and last point with a count (or two points): in the big chart's info line (and a
  drag's), the Listed cell's tooltip, a tile's tooltip and under the small graph. A day's count is its last scan's.
- *Sold a day* (toggle, on by default; also on tiles and the small graph): estimated sales a day as a gold step line
  in the volume panel, on its scale (`Wd:SoldLine`; days grouped when more than the width holds, their sums over
  their watched time). From `P.SoldSeries`: listings gone before they could expire between two whole scans of a
  session, over the seconds they were watched (cancelled ones count too: an estimate, said in the toggle's
  tooltip). "sells ~25 a day (est.)" over the range in the info line, a tile's tooltip and under the small graph;
  a point's tooltip has its day's estimate.
- *Axes* (big chart): grid lines at round money steps (1, 2 or 5 times a power of ten, 2 to 6 lines by the height) with
  their labels on the right (the plot narrows to the widest label; a label closer than 13 px to the one below is left
  out) and the y axis' title "Lowest price for one"; time labels below with faint vertical lines (`Ch.Ticks`: hours for
  up to two days, weekdays up to 8 days, dates up to ~2.5 months, months beyond, January as the year; as many as fit 70 px
  apart, none overlapping) and the x axis' title (Time of day, Day, Month). A small chart: the range's highest and lowest
  price at its right, its first day and "now" below (when it's big enough).
- *Hover*: a crosshair and a dot on the nearest point (only when the nearest point changes: `Ch.Nearest`, a binary
  search, every point, not the thinned ones) and a GameTooltip inside the chart beside the crosshair: when (with the time
  for scans), the price for one (a day's lowest), how many were listed, "from <friend>" on a friend's scan ("last scan
  that day from <friend>" on such a day; the big chart's info line counts them: "friends' scans: 3", by day "days last
  scanned by friends: 3"), a day's open, high, low and close and its change from the day before; the hints (drag, right-click; a small chart's "Click: the big chart"). The big chart's header
  follows.
- *Drag* (big chart): from one point to another the span is shaded and the tooltip (and the header) shows its change
  (absolute and %, coloured), high and low; released after 4 px or more on two different points, the chart zooms to that
  span (a custom range: no range button lit, "Reset zoom" shown); right-click, Reset zoom or a range goes back.
- Messages: no points ("No prices yet: open the auction house." / "No prices in this range: pick a longer one."); one
  scan known at all ("One scan so far: 7s 77c on Tue 3 Nov, 14:05. Each visit to the auction house adds a point."); one
  point in the range.

**The big chart** (`Ch.Open(item)`, `/whypoor chart <link | #id | a name the game knows>`, a click on any small chart or
tile): `LefthyToolsWhyPoorChart`, 760 x 520 (at least 540 x 400), dressed like the window (`LT.Window.Dress`), DIALOG
strata, movable, resizable by the corner grip, Escape closes it, `LT.Window.Register`ed; its size and place in
`ui.chart` (`w`, `h`, `left`, `top`). The header: the item's icon and name (its tooltip), the price now big (the last
scan's lowest, `P.Get().low`; a zoomed span's last price), the change over the range in a red or green box with an arrow
(its tooltip: from what to what, over which range), the range in words, a line with "last scan 12 min ago" (or the
hovered point: when, price, listed, open/high/low/close), "+ Watch" / "Watching" (`W.Stocks.Watch`, `Unwatch`,
`Watched`; tooltips say what watching keeps). Under it the range buttons (tooltips "Last 24 hours", ...), Reset zoom,
the toggles Usual, Listed, High/low (`ui.chart.usual`, `volume`, `band`; High/low only for daily points); the chart;
a grid of numbers, each with a tooltip saying what it means and where it comes from: Open (the range's first price),
High, Low (the range's), Listed now (the last scan's count), Usual (`value`, from how many days), Steady? (`unstable`),
Known high / low (everything known), Days of data (since when), Days of supply (below); three rows of three.

**Days of supply** (`Ch.Supply(item)`: days, listed, sales a day; `Ch.SupplyText`, `Ch.SupplyLine`): how many days the
listings on the auction house would last at the estimated sales: the last scan's count (`P.Get().qty`; 0 when none was
listed) divided by `P.SoldSeries(item, now - 14 days, now)`'s perDay (`Ch.SUPPLY_DAYS`; the same estimate as "sold a
day", over a fixed two weeks so it doesn't move with the range shown). Only with a sales estimate (perDay not nil: two
whole scans in one session, 2 hours watched in all) and a scan's count; else "not known". Words: "~4 days", "~1 day",
"under a day", "none listed" (0), "none sold lately" (an estimate of 0 a day). Under 2 is scarce, over 14 flooded (its
tooltip). Shown in the big chart's numbers (its tooltip: "40 listed now, sells ~10 a day (est.)"), in its info line after
"sells ~25 a day (est.)" ("~4 days of supply"), in a Stocks row's sub line after the change and in the highlights' rows
(the last three only as a number of days: not for none listed or none sold).

**The dashboard** (`Ch.OpenDashboard(page)`, `/whypoor dashboard`; the Stocks tab gets a button for it):
`LefthyToolsWhyPoorDashboard`, the same kind of window (`ui.dashboard`: `items`, `range`, `page`, `hlSpan`, `hlSection`,
`hlMin`, `w`, `h`, `left`, `top`; at least 560 x 300). Two pages, flat tabs at the start of the title row (`Ds.Page`,
`Ds.SetPage`, kept in `page`; `Ch.OpenDashboard(page)` opens on "charts" or "highlights", nil: the one kept):
**My charts** (the tiles, below) and **Highlights** (below; the tiles' range buttons, Edit and the add controls hide).
One range for all tiles (its buttons on the title row after the tabs). Tiles of 132 px in 1 to 4 columns by the width (220 px each at
least), scrolling: the item's icon and name, the price now, the change over the range (coloured), a small chart with
its own hover tooltip; a click on a tile or its chart opens the big chart; the tile's tooltip says the change over the
range. Edit (Done) shows a box (a name, a shift-clicked link or `#ID`; Enter or Add), "Add all watched" (the Stocks
tab's watch list, `W.Stocks.List()`) and what happened ("Added: ...", "Already on the dashboard", not found), and on each
tile < > (move) and x (remove); every control has a tooltip. Empty: a message and the add controls. At most 40 tiles. A
name is looked up as the game knows it (`C_Item.GetItemInfo(name)`), else over the auction house's items
(`P.Items()`, names kept lowercased) a slice a frame (2 ms, 2000 items at most): the exact name, else the first
starting with it, else the first having it.

**The highlights** (Highlights.lua, `W.Highlights`, `Hl`; the dashboard's Highlights page, `/whypoor highlights`): items
of my faction's auction house worth a look now, in five sections (flat buttons under the title row, each
with how many fit; the picked one kept in `hlSection`), each a ranked list of `Hl.ROWS` (10) at most:
- *Skyrocketing* / *Falling*: the biggest price rise / drop (10% at least, `Hl.MOVE`) between two daily lows: the newest
  day's and that of the day picked back (the span: 1, 7 or 14 days, `hlSpan`, buttons on the title row; 7 at first):
  the newest day with a price 1-2 days before the newest (1 day), 6-9 (7 days), 10-13 (14 days: Prices keeps 14 daily
  lows, so the oldest there is). No such day: not in these lists.
- *Scarce now*: listed now at most half of what that day had (`Hl.SCARCE_DROP`; then 10 at least, `Hl.SCARCE_FROM`),
  the newest day's low at least 95% of that day's (`Hl.HELD`: held or rose). Ranked by how much fewer.
- *Flooded*: listed now at least twice its usual count (`Hl.FLOOD`; usual: the median count of its other days, 5 at
  least, `Hl.FLOOD_USUAL`). Not by span.
- *Below usual*: the last scan's lowest at most 75% of the usual price (`Hl.BELOW`, P.Get's `value`). Not by span.

*Noise left out* (all sections): a usual price under the min price (a button on the title row: 10c, 1s (the default),
10s, 1g, `Hl.MINS`, kept in `hlMin`; click higher, right-click lower), fewer than 5 listed now (`Hl.MIN_LISTED`; scarce:
the count then counts), under 3 days of prices in the 14 (`Hl.MIN_DAYS`), and what `P.Confidence` calls low: prices that
jump around (`P.Unstable`) or a last scan more than a day old. None listed at the last scan: left out. Ties (whole
percents) go to the bigger worth (usual price x listed now), then the lower ID.

*A row*: icon, name in its quality's colour, the change in the right column (rise/fall: absolute and % in green/red,
`Ch.Change`; scarce: "70% fewer listed" orange; flooded: "4.0x as many listed" blue; below: "33% under usual" green),
the price under it (the newest day's low; below usual and flooded: the last scan's lowest), a sub line (rise, fall,
scarce: "listed 100 -> 30 (-70%)" from that day to now; flooded: "listed 40 (usually 10)"; below: "12 listed"; then
"sells ~25/day" and "~4 days of supply" when known), and a sparkline of its 14 daily lows (a Line per day, 13 at most,
72 x 20, from a list 440 px wide on). The sparkline isn't the chart widget: its corner labels and its own hover would
crowd a 20 px line, and the big chart is a click away. Hover: the item's tooltip, then the lowest on both days and the
change, the lowest now and its age, the usual price, listed, sold a day, days of supply, "Click: the big chart" (and
"Right-click: more" with the item actions). Click: `W.Chart.Open`; right-click or shift-click: `W.ItemActions.Click`
when it's there. Above the list: what the section lists (with the span) and, at the right, "Working it out: 45%" while
it runs, else how many items had steady prices.

*Empty*: no items: "No prices yet: open the auction house."; none with 3 days: "Open the auction house a few days in a
row: highlights need 3 days of prices."; none a day old at most: "Your prices are more than a day old: open the auction
house for fresh highlights."; a section with none: its own line ("No price rose 10% or more in 7 days.") and the filters.

*Working it out* (`Hl.Start`, `Hl.Step`, `Hl.Look`): the house's item keys taken at once (`P.Keys` of its `items`: not
`P.Items()`, which also sorts and adds friends' items, which have no daily lows), then each item's `P.Entry` (Prices'
decoded entries, kept while their text stays; the ideas' market pass fills them anyway), `P.Value`, `P.Unstable` and
`P.Confidence` as `P.Get` does (cheap checks first: days, age, the highest low against the min price, counts), on the
dashboard's ticker while the page shows, at most 2 ms (`Hl.C.BUDGET_MS`, the clock looked at every 50 items) and 1000
items (`Hl.C.PER_FRAME`) a frame: 20000 items take 20 frames or more. One pass answers every span (picking one is only a
draw). The answer is kept with its key (`P.Revision()`, the min price, the hour); a new one starts when the page shows
without one, the min price changed, or the key changed and the last is 30 s old (`Hl.C.REFRESH`: a scan changes the
revision often); the old answer stays shown meanwhile. Only the rows drawn ask for their sales and days of supply
(`Ch.Supply`: `P.Get`, `P.SoldSeries`). Not shown (the other page, the window closed): nothing runs.

**What it costs.** A chart is drawn only when what it shows changed: the item, the range or zoom, a toggle, the size
(laid out on the next frame, at most every 0.1 s while being resized), `P.Revision()` or the minute (a window's ticker
looks every second; the dashboard every five minutes); hovering moves only the crosshair and the tooltip. Lines and
textures come from pools per widget; a widget holds at most ~200 segments, 200 columns, 200 bars, 120 dashes, 30 dots
and ~20 labels. The dashboard lays its tiles out at once and draws 8 tiles' charts a frame. A window's ticker is a child
frame's OnUpdate and an item's data event is registered only while it shows: closed, nothing runs. Switched off
(`W.Changed`), both windows close.

Not verified in game yet: how the lines and the gradient columns look at Forever's UI scales, the corner grip's
textures, a GameTooltip anchored inside the chart, `SetResizeBounds` on Forever's client (it's used only when there).

### The window, bags, tooltip and goal

**Item actions** (`W.ItemActions` = `Ia`, Window.lua): `Ia.Click(owner, item, button)` for every item in the
windows (list rows through `Wn.RowItem(e)`: a bag's or watched item, a recipe's product, a deal's item from its key
(a disenchant: the green to buy), else the idea's star or first item; the details' item rows; the big chart's item;
the dashboard's tiles). Right-click: `Ia.Menu` (MenuUtil's context menu; without it, the copy box): Copy name
(`Ia.Copy`: a box over everything with the name selected, Ctrl+C then it closes, Escape/Enter/focus lost close it,
typing doesn't change it), Search on the AH while `AuctionHouseFrame` shows (`Ia.SearchAH`: its `SetSearchText`, the
Buy page first when needed, then `SearchBar:StartSearch`), Add to / Remove from watch list, Big chart, Add to
dashboard. A modified click: `HandleModifiedItemClick` (chat link, the auction house's search box, dressing room).
`Ia.AcceptLinks(box, onItem)`: a box that takes shift-clicked items while it has the focus (a post-hook on
`ChatFrameUtil.InsertLink` and `ChatEdit_InsertLink`, the same link once): the Stocks search (`St.Pick`) and the
dashboard's add box (`Ds.AddItem`). A plain click on a details' item row opens its big chart (`W.Chart.Open`).

**An idea's items** (the details' Items): each row says how many an hour and how many each time
(`Wn.PerText(it.per, it.unit)`: "79% a kill" under one, "~1.4 a kill" above; a pocket, a catch, a node; `X.Items` keeps
`per` and `unit`), the price at its right as before. Hovering one (`D.IdeaItemEnter`): the game's tooltip, then "In this
idea": each time (and what it rests on), about how many an hour at how many kills, its price (each on the auction
house after the cut, when scanned, how many days, "jumps around") or a vendor's (or none: counted as nothing), what a
vendor pays when the AH price is used, what it brings an hour and its share of the idea. The small graph under them
is one item's: the idea's main steady AH item (`idea.star`), named in its heading.

**Names the client doesn't have yet**: an idea's texts carry `{item:<id>}` for them (Methods.lua's `X.ItemName`; the
ideas are worked out again when the name comes), which the window shows by name (`Wn.Names` in `D.Text`, the list rows
and their tooltips), `#<id>` until then; `Wn.ItemName` asks for the name (`Wn.Await`), and `Wn.namer` listens to
`GET_ITEM_INFO_RECEIVED` only while some are awaited: an awaited one coming draws the window again on the next frame.
Others that show names listen through `Wn.nameListeners`: the Stocks dropdown (`St.Marked` shows the index's
lower-case name in grey while one is asked for, `St.NameCame` lays it out again on the next frame).

**Will it sell?** (Window.lua): `Wn.SellItem(idea)`: what a deal sells on the auction house (a flip's, vendor flip's
or limited item's own; a disenchant's most worth result). `Wn.WillSell(item)` (kept per item until `P.Revision`
moves): `perDay` (P.SoldSeries over 14 days), `listed` (P.Get), `supply` = listed / perDay, `trend` (P.History:
the last daily low against the latest one at least 7 days before it, else the oldest; 2 days apart at least),
`unstable`; the verdict: unknown (no sales estimate), slow (under 1 a day or over 14 days of supply), plenty (over 5
days, or the price down 15% or more), else good. A deal's details show `D.WillSell` (the verdict, sales and supply,
the week's price, jumps around, its stock chart: `D.Graph`) after its warnings; its row's sub line starts with
`Wn.SellShort` (green, orange or red; nothing while unknown).

**The module** (WhyPoor.lua): the settings page (Window: Open, Minimap button; Crafting: `craftButton`; Auction
house: `autoScan`; Friends: `sharePrices`), `/whypoor` (open or close; `ideas`, `crafting`, `stocks`, `bags`, `market`,
`goal`: the window there; `minimap`, `settings`, `help`) and `/lefthy whypoor ...` (the same), the minimap
button `LefthyToolsWhyPoorMinimapButton` (a coin; `LT.Window.MinimapButton`, so it joins the combined
LefthyTools button; click: the window, right-click: Bags; its tooltip: the goal's line). `W.Money(copper)`
("1g 20s", "35s 2c", "8c"; whole gold from 100g on and without a zero part: "34g", "3s") and `W.Age(t)`
("5 min", "2 h", "3 d") are there for every part.

**The window** (Window.lua, `W.Window`: `Open(tab)`, `Toggle()`, `Shown()`, `GoalLine()`, `View()` for the
tests): `LefthyToolsWhyPoorFrame`, 780 x 480 (scaled down on a small screen), a frame of our own dressed
like Lodestar's companion (`LT.Window.Dress`): "WhyPoor?", the tabs Ideas | Bags | Market and the X in one
26 px row; the goal's strip under it (one line; a click shows the goal's details); a line about the list,
the list (300 px; rows of two lines: icon, title, money at the right; what it rests on and the idea's `sub`,
three dots for its confidence) and the details on the right (scrolling; never empty: nothing picked, the
goal). In UISpecialFrames (Escape) and `LT.Window.Register`ed, DIALOG strata, like Lodestar's big window;
its place and tab are kept (`db.window.left`, `top`, `tab`).
- *Ideas*: `I.Get()` as it comes (its order). Money: `~3g 20s/h` or `12g once`; "~" unless the confidence
  is high and the basis isn't `estimate` or `classic`; grey when `oldest` is older than `P.STALE`; "needs a
  price" without a number. Details: title, `sub`, money, "Confidence: ... · rests on: ..." (the basis in
  words), needs (red), warnings (orange), Why, How, The working (`label: value (basis)`; the value shown as
  Methods wrote it), Items (icon, name x n, `each`, where from, age: orange when old), the place on
  Lodestar's small map (`Q.NewMiniMap`; each point an area of radius `r`) and "Show on map" (`Q.ShowPlace`).
- *Market*: the ideas of kind flip, vendorflip, limited, disenchant; its line: the auction house open, else
  the last scan's age (orange when stale), else "No auction house prices yet: open the auction house".
- *Bags*: `W.Bags.List()`, best first; the line: what the bags would fetch. Details: both ways, the price's
  age, friend, how well it sells (percent), confidence, unstable, the vendor's (or "Vendors don't buy it"),
  the reason to keep.
- Empty and loading: a message in the list ("Working them out...", no ideas, no deals, nothing to sell).
- Costs: built at the first opening. While shown: `I.Request()` when it opens and every 10 s (a child
  frame's OnUpdate); `PLAYER_MONEY`, `BAG_UPDATE_DELAYED` and the auction house's show and close noted and
  drawn on the next frame; `I.Watch` (registered at the first request, once per `W.Ideas`) drawn on the
  next frame. The list lays only the rows in sight (Lodestar's pattern). Hidden: no events, no OnUpdate,
  `I.Watch` only notes. Tabs, rows, the strip, item rows, the map's markers and the buttons are plain
  Buttons (the controller's cursor).
- A "WhyPoor?" button (80 x 20) on the auction house's window, 110 px from its top right (left of
  Margins'), made the first time the auction house opens (`AUCTION_HOUSE_SHOW`, on the next frame): the
  window on Market.

**Lodestar's big map** (`Q.ShowPlace(map, points)`, Browser.lua): opens the big window on the zone page
of the first point (city floors and caves: their zone, `Map.PlaceOfSpot`), the map brought to the points
(one: zoomed in to it), pulsing for three seconds, no quest picked. False without points or the quest data.

**Bags** (Bags.lua): `List()` reads bags 0 to `NUM_TOTAL_EQUIPPED_BAG_SLOTS` (the reagent bag; never the
bank), one entry per item (bound and unbound copies apart), `count` added up. Unbound: `ah` =
`P.AHSale(item, count)`, `best, value` = `P.Best(item, count)`. Bound: no auction house, the vendor's.
Reasons to keep: a quest item whose quest is in your log; any other quest item unless Lodestar's
`Q.ItemMarked` says no quest needs it; soulbound gear you can use (`C_PlayerInfo.CanUseItem` where the
client has it) whose item level isn't below the weaker of what you wear in its slot(s) (an unknown level or
an empty slot: kept). The total adds up the items without a reason. Kept until the bags, your gear, quests,
item data or `P.Revision()` change (the events only bump a counter).

**Nothing outside the window** (no extra data on items): no tooltip line and no mark on the bags (both were there in
builds 0.7.0-191 to -193 and went; Misc Tweaks' sorted bags have no corner-mark API any more).

**Your own goal** first (`G.SetCustom(copper, name)`, `G.Custom()`; kept per character in `goal[guid].custom =
{ cost, name }`): set with the fields at the end of the goal's details (gold and a name, Set, Clear) or `/whypoor
goal <gold> [name]` (`1,5` or `1.5`; `clear`); its basis "yours", no level, spell or mounts.
**The goal** (Goal.lua) else: one goal at a time, by the spells known: no riding (Apprentice Riding 33388, the
old racial riding spells 824, 825, 826, 828, 10861, 10906, 10907, 18995, or Forever's Galestrider Riding
1285849, all in Forever's riding skill line 762) is "Mount" (level 40, spell 33388); else, without
Journeyman Riding (33391), "Epic mount" (level 60). Paladins and Warlocks get none (`G.Why()` "class"),
Journeyman known neither ("done").
- *The cost*, best first: what a riding trainer's window showed for that spell (`TRAINER_SHOW` and
  `TRAINER_UPDATE` noted, read on the next frame: `GetTrainerServiceInfo(i)`'s name equal to the spell's
  name from `C_Spell.GetSpellInfo`, `GetTrainerServiceCost(i)`), with its reputation discount already in,
  kept per character (`db.goal[GUID].costs[spell] = { cost, seen }`), basis `forever`; else about what
  guides say for WoW: Forever (100g for Apprentice Riding with the first mount, 1000g for Journeyman;
  method.gg, November 2026): `about`, basis `estimate`, and the details ask you to visit a trainer.
  Mount vendors' prices (`MERCHANT_SHOW`/`UPDATE`: item class 15, subclass 5, for gold) are kept too
  (`mounts[item] = { price, seen, quality }`) and listed in the details (rare ones for the mount, epic
  ones for the epic mount). Forever's item data (ItemSparse, build 1.60.1.70938) has 20g for the level-40
  mounts and 200g for the epic ones before discounts, which the details say.
- *The rate* (`G.Rate()`): Chronicle's days (`daily[day].played`, `.gold`: whole gold at the day's end,
  `.xp`): from today back, each day with the day before it, at most 7, while they have both; the net change
  is the gold now (`GetMoney()`) less the gold at the end of the day before the first (+0.5g: the middle
  of that whole gold), over their time played; it needs 3 hours of play. Else this session's
  (`C.Session()`: money and XP over time played, at least 20 minutes). Else none (and none with Chronicle
  off).
- *When* (`eta`): what's left over the rate, in hours played, only while the rate is above 0. *The level
  then* (`etaLevel`): the XP per hour of the same span through the classic XP table (CMaNGOS
  `player_xp_for_level`, levels 1-59), only while that table's number for your level is the game's
  `UnitXPMax`; rested XP isn't counted; at most the level cap (`GetMaxPlayerLevel`, else 60).
- The strip: "Mount: 34g of ~100g · ~7g 83s/h · at this rate at level 34" (or "at this rate in 8 h
  played" without a level; "you have enough"; "not growing lately"); the details: the cost and where it's
  from, what mounts cost, what you have and what the bags would fetch, what's still to go, the rate and
  how much play it rests on. `G.Current()` is kept a second (and forgotten on money, bag, spell, level,
  trainer and merchant changes).

Not verified in game yet: the riding trainer's service names on Forever (matched by the spell's name),
whether Paladins and Warlocks skip the riding costs, whether the first mount comes with Apprentice Riding,
`GetProcessingTooltipInfo` on Forever's bag tooltips (else the owner check does it), and whether the
auction house's result rows (the tooltips' owners) are inside `AuctionHouseFrame`.
