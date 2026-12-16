-- WhyPoor?: the price engine (Prices.lua) and friends' prices (Share.lua): when it runs, Margins' old prices
-- taken over, the codec, the daily lows and their time-weighted median, unstable prices, confidence; searches
-- item by item, the full scan (read over frames, every item, the 15-minute rule, no answer); listings gone before
-- they could expire (relisted ones not), my own auctions sold and expired (by ID, by name, once each), the
-- deposit (the game's, what it said before, its rounding), AHSale and Best, merchants, a neutral auction house,
-- pruning; sharing over Beacon (the offer, answering, asking, taking only newer data, other realms, the limits,
-- older builds, the setting); nothing running idle.
-- Needs: margins.lua (it leaves the engine with my auction house's prices, and runs Margins on the same engine)
local suite = ...
local check, section, ns, LT = suite.check, suite.section, suite.ns, suite.LT
local sentTo, anna, peers = suite.sentTo, suite.anna, suite.peers
local W = ns.WhyPoor
local P, S = W.Prices, W.Share
local WP = LT:GetModule("whypoor")
local CH = LT:GetModule("chronicle")
local REALM = "-Alliance"
local spent = 0
local function Wait(seconds)
	Advance(seconds)
	spent = spent + seconds
end
local function DB() return W.DB().prices end
local function Items() return DB().houses[REALM].items end
local DAY = 86400
local function Put(item, seen, low, qty, days) -- days: { { age in days, low, qty }, ... }
	local e = { seen = seen, low = low, qty = qty or 0, days = {} }
	local today = P.Today()
	for _, d in ipairs(days or {}) do e.days[#e.days + 1] = { today - d[1], d[2], d[3] or 1 } end
	table.sort(e.days, function(a, b) return a[1] > b[1] end)
	Items()[item] = P.Encode(e)
end

local CLOTH, ORE, GEM, FRIENDS_ITEM = 4306, 2771, 1210, 6000
ITEMS[CLOTH] = { name = "Silk Cloth", quality = 1, price = 50 }
ITEMS[ORE] = { name = "Tin Ore", quality = 1, price = 0 }
ITEMS[GEM] = { name = "Shadowgem", quality = 2, price = 100 }

section("WhyPoor? prices: the engine runs while it's wanted")
check(P.running and WP.enabled, "WhyPoor? on: running")
LT:SetModuleEnabled("whypoor", false)
Wait(1)
check(not P.running and not P.driver:IsShown(), "WhyPoor? off (the crafting margins are its own now): stopped")
Fire("MERCHANT_SHOW")
Wait(1)
check(not P.Busy(), "stopped: events aren't heard")
LT:SetModuleEnabled("whypoor", true)
Wait(1)
check(P.running and WP.enabled, "on again: running")

section("WhyPoor? prices: Margins' old prices taken over once")
DB().imported = nil
local old = time() - 3600
LefthyToolsDB.margins = { ah = { [REALM] = { [5000] = { p = 50, q = 4, t = old }, [5002] = { q = 0, t = old } },
	["Other-Horde"] = { [5000] = { p = 70, q = 1, t = old } } }, vendor = { [5001] = { p = 7, t = old } },
	replicated = { [REALM] = DB().replicated or 0 } }
P.Import()
local imported = P.AHPrice(5000)
check(imported and imported.p == 50 and imported.q == 4 and imported.t == old, "a price, its count and its time")
check(P.AHPrice(5002) and P.AHPrice(5002).p == nil, "none listed stays none listed")
check(P.Get(5000).value == 50 and P.Get(5000).days == 1, "a day of history from it")
check(DB().houses["Other-Horde"].items[5000] ~= nil, "every house of them")
check(select(1, P.VendorBuy(5001)) == 7 and select(2, P.VendorBuy(5001)) == true, "a merchant's price")
check(LefthyToolsDB.margins == nil and DB().imported, "Margins keeps nothing of its own any more")
LefthyToolsDB.margins = { ah = { [REALM] = { [5003] = { p = 1, q = 1, t = old } } } }
P.Import()
check(P.AHPrice(5003) == nil, "only once")
LefthyToolsDB.margins = nil
DB().houses["Other-Horde"] = nil

section("WhyPoor? prices: the codec")
check(P.B36(0) == "0" and P.B36(35) == "z" and P.B36(36) == "10" and P.N36("10") == 36, "base 36")
check(P.B36(123456789) == "21i3v9" and P.N36(P.B36(1.8e9)) == 1.8e9, "big numbers both ways")
local e = P.Decode(P.Encode({ seen = 1700000000, low = nil, qty = 0, days = { { 19700, 120, 3 }, { 19699, 0, 1 } } }))
check(e.seen == 1700000000 and e.low == nil and e.qty == 0, "the last scan: none listed")
check(#e.days == 2 and e.days[1][2] == 120 and e.days[2][2] == 0 and e.days[2][3] == 1, "the days (a price of 0 is a price)")
check(P.Decode("broken") == nil and P.Decode(nil) == nil, "broken text: nothing")

section("WhyPoor? prices: daily lows, value, unstable, confidence")
local now = time()
Put(7001, now, 100, 10, { { 0, 100 }, { 1, 100 }, { 2, 100 }, { 3, 100 }, { 4, 100 } })
local g = P.Get(7001)
check(g.value == 100 and g.days == 5 and not g.unstable and g.confidence == "high", "five steady days, fresh: high")
Put(7002, now, 10, 10, { { 0, 10 }, { 1, 10 }, { 11, 100 }, { 12, 100 }, { 13, 100 } })
check(P.Get(7002).value == 10, "time-weighted: two recent days outweigh three old ones (the plain median would be 100)")
Put(7003, now, 200, 10, { { 0, 200 }, { 1, 100 }, { 2, 100 } })
check(P.Get(7003).value == 100, "today's spike doesn't move the value")
check(P.Get(7003).low == 200, "the last scan's lowest is still said")
Put(7004, now, 100, 10, { { 0, 100 }, { 1, 300 }, { 2, 30 }, { 3, 250 }, { 4, 60 } })
check(P.Get(7004).unstable and P.Get(7004).confidence == "low", "prices that jump: unstable, low confidence")
Put(7005, now, 100, 10, { { 0, 100 }, { 1, 400 } })
Put(7006, now, 100, 10, { { 0, 100 }, { 1, 250 } })
check(P.Get(7005).unstable and not P.Get(7006).unstable, "two days: more than three times apart is unstable")
Put(7007, now - 4 * 3600, 100, 10, { { 0, 100 }, { 1, 100 }, { 2, 100 }, { 3, 100 } })
check(P.Get(7007).confidence == "medium", "four steady days but 4 hours old: medium")
Put(7008, now, 100, 10, { { 0, 100 } })
check(P.Get(7008).confidence == "low" and P.Get(7008).value == 100, "one day: low")
Put(7009, now, 100, 1, { { 0, 100 }, { 1, 100 }, { 2, 100 }, { 3, 100 } })
check(P.Get(7009).confidence == "medium", "one listed: not high")
Put(7010, now, nil, 0, { { 20, 100 } })
check(P.Get(7010).value == nil and P.Get(7010).days == 0, "a day older than 14 days doesn't count")
check(P.Get(7011) == nil, "never seen: nil")
check(P.Get(7001).sells == nil and P.Get(7001).perDay == nil, "how well it sells: not known yet")

section("WhyPoor? prices: searching item by item")
Fire("AUCTION_HOUSE_SHOW")
AH_COMMODITY[CLOTH] = true
AH_LISTINGS[CLOTH] = { { 30, 2, own = true }, { 40, 10 }, { 45, 5 } }
check(P.ScanItems({ CLOTH }), "asked")
Wait(2)
g = P.Get(CLOTH)
check(g and g.low == 40 and g.qty == 17 and g.days == 1 and g.value == 40, "the lowest not of mine, all listed")
AH_LISTINGS[CLOTH] = { { 60, 10 } }
P.ScanItems({ CLOTH })
Wait(2)
g = P.Get(CLOTH)
check(g.low == 60 and g.qty == 10 and g.days == 1 and g.value == 40, "again the same day: the last scan says 60, the day's lowest stays 40")
AH_LISTINGS[CLOTH] = { { 40, 10 }, { 45, 5 } }

section("WhyPoor? prices: the whole auction house")
DB().replicated = time() - 1000
Put(7020, now - 60, 500, 3, { { 0, 500 } })
AH_LISTINGS[ORE] = { { 7, 20 }, { 9, 40 } }
AH_REPLICATE_FILLER = 300
local fakeMs = 0
debugprofilestop = function() fakeMs = fakeMs + 1; return fakeMs end
local before = AH_REPLICATES
check(P.ScanFull(), "a full scan")
check(AH_REPLICATES == before + 1 and P.Status().kind == "replicate", "one request")
local frames, reading = 0, 0
while P.Status().running and frames < 400 do
	Advance(1 / 60)
	frames = frames + 1
	local st = P.Status()
	if st.running and st.total > 0 then reading = reading + 1 end
end
spent = spent + frames / 60
debugprofilestop = nil
check(not P.Status().running and reading >= 3, "read over several frames, got " .. reading)
check(P.Get(ORE).low == 7 and P.Get(ORE).qty == 60, "an item no one asked for: kept")
check(P.Get(999999).low == 101 and P.Get(999999).qty == 300, "every item, the cheapest for one")
local items, inItems = P.Items(), {}
for i, item in ipairs(items) do inItems[item] = true; assert(i == 1 or items[i - 1] < item) end
check(inItems[ORE] and inItems[999999] and inItems[7020] and not inItems[7011], "P.Items: every item this auction house has data of, sorted")
check(P.Get(7020).low == nil and P.Get(7020).qty == 0 and P.Get(7020).value == 500, "known but not in it: none listed, its history stays")
check(time() - P.LastScan() <= 3, "the last full scan")
local can, at = P.CanReplicate()
check(not can and at == DB().replicated + 900, "the next only 15 minutes later")
before = AH_REPLICATES
check(not P.ScanFull() and AH_REPLICATES == before, "too soon: not asked")
DB().replicated = time() - 1000
AH_REPLICATE_NONE = true
local fellBack = false
check(P.ScanFull(function() fellBack = true; return { CLOTH } end), "asked again")
Wait(31)
check(not fellBack and P.Status().running, "30 s without an answer: still waiting (a full scan waits 90 s)")
Wait(61)
check(fellBack, "no answer in 90 s: the fallback's items")
Wait(2)
check(not P.Status().running, "and those searched")
AH_REPLICATE_NONE = false

section("WhyPoor? prices: listings gone before they could expire")
local A = C_AuctionHouse
local saved = { ReplicateItems = A.ReplicateItems, GetNumReplicateItems = A.GetNumReplicateItems,
	GetReplicateItemInfo = A.GetReplicateItemInfo, GetReplicateItemTimeLeft = A.GetReplicateItemTimeLeft,
	GetTimeLeftBandInfo = A.GetTimeLeftBandInfo }
local rows = {}
A.ReplicateItems = function()
	AH_REPLICATES = AH_REPLICATES + 1
	C_Timer.After(1, function() Fire("REPLICATE_ITEM_LIST_UPDATE") end)
end
A.GetNumReplicateItems = function() return #rows end
A.GetReplicateItemInfo = function(i) -- { item, count, buyout for the stack, owner, band }
	local r = rows[i + 1]
	if r then return "Item", 1, r[2], 1, true, 1, "", 0, 0, r[3], 0, nil, nil, r[4], r[4], 0, r[1], true end
end
A.GetReplicateItemTimeLeft = function(i) return rows[i + 1][5] end
local BANDS = { [0] = 0, 1800, 7200, 43200 }
A.GetTimeLeftBandInfo = function(band) return BANDS[band], BANDS[band + 1] or 172800 end
local function FullScan(list)
	rows = list
	DB().replicated = time() - 1000
	P.ScanFull()
	Wait(2)
end
FullScan({ { GEM, 5, 500, "Ann", 3 }, { GEM, 10, 1200, "Bob", 3 }, { GEM, 2, 300, "", 0 }, { GEM, 3, 390, "Cid", 3 } })
check(P.Get(GEM).low == 100 and P.Get(GEM).qty == 20, "the first scan")
P.last.t = P.last.t - 3600 -- (as if an hour had passed)
FullScan({ { GEM, 10, 1200, "Bob", 3 }, { GEM, 3, 375, "Cid", 3 } })
local flow = P.DecodeDays(DB().houses[REALM].flow[GEM], P.Today())
check(flow[1] and flow[1][2] == 5 and flow[1][3] >= 3600 and flow[1][3] <= 3605,
	"gone: Ann's 5 (bought or taken back); the short one could have expired; Cid relisted, got " .. tostring(flow[1] and flow[1][2]))
check(P.Get(GEM).perDay == nil, "an hour watched: too little for a number")
P.last.t = P.last.t - 3600
FullScan({ { GEM, 10, 1200, "Bob", 3 }, { GEM, 3, 375, "Cid", 3 } })
check(math.abs((P.Get(GEM).perDay or 0) - 60) < 0.2, "two hours watched, 5 gone: about 60 a day, got " .. tostring(P.Get(GEM).perDay))
P.last.t = P.last.t - 3 * DAY
FullScan({ { GEM, 10, 1200, "Bob", 3 } })
check(P.DecodeDays(DB().houses[REALM].flow[GEM], P.Today())[1][3] < 7300, "scans more than two days apart aren't compared")
for k, f in pairs(saved) do A[k] = f end

section("WhyPoor? prices: my own auctions")
local owned = {}
local queried = 0
A.QueryOwnedAuctions = function() queried = queried + 1; C_Timer.After(0.3, function() Fire("OWNED_AUCTIONS_UPDATED") end) end
A.GetNumOwnedAuctions = function() return #owned end
A.GetOwnedAuctionInfo = function(i) return owned[i] end
owned = { { auctionID = 77, itemKey = { itemID = GEM }, status = 0, quantity = 2 },
	{ auctionID = 78, itemKey = { itemID = GEM }, status = 0, quantity = 1 },
	{ auctionID = 79, itemKey = { itemID = GEM }, status = 0, quantity = 1 },
	{ auctionID = 80, itemKey = { itemID = GEM }, status = 0, quantity = 1 } }
Fire("AUCTION_HOUSE_AUCTION_CREATED", 80)
Wait(2)
check(queried == 1 and P.Posted(77) and P.Posted(77).item == GEM and P.Posted(77).q == 2, "after posting: my auctions asked for and remembered")
Fire("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", 4, "Shadowgem", 77)
Fire("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", 4, "Shadowgem", 77)
Wait(1)
local own = P.DecodeDays(DB().houses[REALM].own[GEM], P.Today())
check(own[1] and own[1][2] == 1 and own[1][3] == 0, "sold, by its ID, counted once")
Fire("AUCTION_CANCELED", 79)
Fire("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", 5, "Shadowgem")
Wait(1)
own = P.DecodeDays(DB().houses[REALM].own[GEM], P.Today())
check(own[1][3] == 1 and P.Posted(78).done and not P.Posted(80).done, "expired, by its name: my oldest such auction (a cancelled one isn't)")
check(P.Get(GEM).sells == nil, "two outcomes: too few to say")
owned[4].status = 1
Fire("OWNED_AUCTIONS_UPDATED")
Wait(1)
Fire("OWNED_AUCTIONS_UPDATED")
Wait(1)
check(math.abs(P.Get(GEM).sells - 2 / 3) < 1e-9, "sold as the game lists it, counted once: 2 of 3")
Fire("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", 5, "Silk Cloth")
Wait(1)
check(P.DecodeDays(DB().houses[REALM].own[CLOTH], P.Today())[1][3] == 1, "an auction I didn't see posted: by the item's name")
Fire("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", 1, "Shadowgem")
Fire("AUCTION_HOUSE_SHOW_FORMATTED_NOTIFICATION", 4, "No Such Thing")
Wait(1)
check(math.abs(P.Get(GEM).sells - 2 / 3) < 1e-9, "other notifications, unknown names: nothing")
A.QueryOwnedAuctions, A.GetNumOwnedAuctions, A.GetOwnedAuctionInfo = nil, nil, nil

section("WhyPoor? prices: the deposit, AHSale, Best")
check(P.Deposit(GEM, 4) == nil, "the game never said: unknown")
A.CalculateCommodityDeposit = function(item, duration, n) return item == GEM and 15 * n * duration or nil end
A.SupportsCopperValues = function() return true end
CVARS.auctionHouseDurationDropdown = "1"
local d, how = P.Deposit(GEM, 4)
check(d == 60 and how == "game", "open: the game's, for the duration last picked")
Fire("AUCTION_HOUSE_CLOSED")
Wait(1)
d, how = P.Deposit(GEM, 4)
check(d == 60 and how == "seen", "closed: what it said for as many")
check(P.Deposit(GEM, 10) == 150 and P.Deposit(GEM, 1) == 15, "scaled: it was seen to be n times the one for one")
A.SupportsCopperValues = function() return false end
check(P.Deposit(GEM, 4) == 100, "rounded up to silver where the game doesn't take copper")
A.SupportsCopperValues = function() return true end
CVARS.auctionHouseDurationDropdown = "2"
check(P.Deposit(GEM, 4) == nil, "another duration: unknown again")
CVARS.auctionHouseDurationDropdown = "1"
Put(GEM, time(), 90, 20, { { 0, 90 }, { 1, 100 }, { 2, 100 } })
local copper, unit, chance, deposit = P.AHSale(GEM, 4)
check(unit == 90 and math.abs(chance - 2 / 3) < 1e-9 and deposit == 60, "the lower of the lowest and the value; the chance; the deposit")
check(math.abs(copper - (2 / 3 * 4 * 90 * 0.95 - 1 / 3 * 60)) < 1e-6, "sells x n x unit x 0.95 - (1 - sells) x deposit, got " .. tostring(copper))
copper, unit, chance = P.AHSale(7001, 3)
check(math.abs(copper - 285) < 1e-6 and unit == 100 and chance == nil, "no sell chance: what it brings if it sells, after the cut")
Put(7030, time(), nil, 0, { { 1, 80 } })
check(select(2, P.AHSale(7030, 1)) == 80, "none listed now: the value")
check(P.AHSale(7011, 1) == nil, "no price: nil")
local way, money, why = P.Best(GEM, 4)
check(way == "vendor" and money == 400 and why == "vendor-more", "a vendor pays more: vendor")
ITEMS[GEM].price = 10
way, money, why = P.Best(GEM, 4)
check(way == "ah" and math.abs(money - copper) > 0 and why == "ah-more", "the auction house brings more")
Put(GEM, time(), 90, 20, { { 0, 100 }, { 1, 400 } })
local _
way, _, why = P.Best(GEM, 4)
check(way == "vendor" and why == "ah-unstable", "unstable prices: the vendor's certain money")
way, money, why = P.Best(ORE, 2)
check(way == "ah" and money == 2 * 7 * 0.95 and why == "ah-only", "vendors don't buy it: the auction house")
way, money, why = P.Best(7011, 1)
check(way == nil and money == nil and why == "no-price", "nothing known")
A.CalculateCommodityDeposit, A.SupportsCopperValues, CVARS.auctionHouseDurationDropdown = nil, nil, nil
ITEMS[GEM].price = 100

section("WhyPoor? prices: merchants")
MERCHANT = { { CLOTH, 40, 5 }, { 7999, 500, 1, extended = true } }
Fire("MERCHANT_SHOW")
Wait(1)
local p, seen = P.VendorBuy(CLOTH)
check(p == 8 and seen, "what a merchant asks for one")
check(P.VendorBuy(7999) == nil, "bought with something else than gold: not taken")
check(P.Vendor(CLOTH) == 50 and P.Vendor(ORE) == 0, "what vendors pay (0: they don't buy it)")
MERCHANT = {}

section("WhyPoor? prices: a neutral auction house")
local bestMap = C_Map.GetBestMapForUnit
C_Map.GetBestMapForUnit = function() return 1446 end
Put(CLOTH, time(), 40, 15, { { 0, 40 } })
Fire("AUCTION_HOUSE_SHOW")
AH_LISTINGS[CLOTH] = { { 1, 1 } }
P.ScanItems({ CLOTH })
Wait(2)
check(DB().houses["-Neutral"] and P.Decode(DB().houses["-Neutral"].items[CLOTH]).low == 1, "kept as the neutral house's")
check(P.Get(CLOTH).low == 40, "not mixed into my faction's")
Fire("AUCTION_HOUSE_CLOSED")
Wait(1)
C_Map.GetBestMapForUnit = bestMap
AH_LISTINGS[CLOTH] = { { 40, 10 }, { 45, 5 } }

section("WhyPoor? prices: friends")
local house = LT.Hash32(REALM)
local h = DB().houses[REALM]
anna("H2")
anna("V2;" .. "0.7.0-500-gabcdef0")
Fire("BN_CHAT_MSG_ADDON", "LTBeacon", "H2", "WHISPER", 16) -- (Finn: an older build)
Fire("BN_CHAT_MSG_ADDON", "LTBeacon", "V2;0.7.0-100-gabcdef0", "WHISPER", 16)
Wait(2)
check(peers()[11] and S.Reads(peers()[11]) and peers()[16] and not S.Reads(peers()[16]), "Anna reads prices, Finn's build doesn't")
local mark = #GAMEDATA + 1
S.Scanned(REALM)
Wait(2)
local offers = sentTo(11, mark, "B2;wo;")
check(#offers == 1 and offers[1]:match("^B2;wo;(%x+);%d+$") == house, "after my scan: an offer naming my auction house, got " .. #offers)
check(#sentTo(16, mark, "B2;w") == 0, "an older build gets nothing")
S.Scanned(REALM)
Wait(2)
check(#sentTo(11, mark, "B2;wo;") == 1, "again within 10 minutes: no second offer")

mark = #GAMEDATA + 1
anna("B2;wq;" .. house)
Wait(20)
local parts, ends = sentTo(11, mark, "B2;wp;"), sentTo(11, mark, "B2;we;")
local count, long, gemEntry, unlistedSeen, order = 0, 0, nil, false, true
for _, m in ipairs(parts) do
	long = math.max(long, #m)
	for entry in m:match("^B2;wp;%x+;%d+;(.*)$"):gmatch("[^,]+") do
		count = count + 1
		if entry:match("^(%w+):") == P.B36(CLOTH) then gemEntry = entry end
		local listed = entry:match("^%w+:%w*:(%w*):") ~= ""
		if listed and unlistedSeen then order = false end
		unlistedSeen = unlistedSeen or not listed
	end
end
check(order and unlistedSeen, "the items listed at my scan first, then the rest")
check(#parts >= 2 and #ends == 1 and ends[1] == "B2;we;" .. house .. ";" .. count, "asked: my prices, then that's all (" .. count .. " in " .. #parts .. ")")
check(long <= 255, "each message within 255 bytes, got " .. long)
check(gemEntry == P.B36(CLOTH) .. ":" .. P.B36(40) .. ":" .. P.B36(40) .. ":" .. P.B36(15) .. ":1:", "an item: value, lowest, listed, days, got " .. tostring(gemEntry))
mark = #GAMEDATA + 1
anna("B2;wq;" .. house)
Wait(3)
check(#sentTo(11, mark, "B2;wp;") == 0, "asked again at once: not answered (30 minutes)")
anna("B2;wq;0badf00d")
Wait(2)
check(#sentTo(11, mark, "B2;w") == 0, "another realm or faction: nothing")

mark = #GAMEDATA + 1
anna("B2;wo;" .. house .. ";0")
Wait(2)
check(#sentTo(11, mark, "B2;wq;") == 0, "their scan isn't newer than mine: not asked")
S.friends[11].theirs = nil
h.scan = h.scan - 7200
anna("B2;wo;0badf00d;0")
Wait(2)
check(#sentTo(11, mark, "B2;wq;") == 0, "another auction house's offer: not asked")
anna("B2;wo;" .. house .. ";60")
Wait(2)
check(#sentTo(11, mark, "B2;wq;") == 1, "theirs is newer: asked")
local B36 = P.B36
Fire("BN_CHAT_MSG_ADDON", "LTBeacon", "B2;wp;" .. house .. ";60;" .. B36(FRIENDS_ITEM) .. ":" .. B36(77) .. "::0:3:", "WHISPER", 12)
anna("B2;wp;" .. house .. ";60;" .. B36(FRIENDS_ITEM) .. ":" .. B36(70) .. ":" .. B36(65) .. ":" .. B36(9) .. ":5:," .. B36(CLOTH) .. ":1:1:1:1:,"
	.. "zzzzzzzzzz:1:1:1:1:," .. B36(7040) .. "::::1:")
Wait(1)
g = P.Get(FRIENDS_ITEM)
check(g and g.friend == "Anna Brook" and g.value == 70 and g.low == 65 and g.qty == 9 and g.days == 5, "a friend's price, marked as theirs")
check(g.confidence == "medium" and math.abs(g.seen - (time() - 61)) <= 2, "never high; as old as they said")
check(P.Get(CLOTH).friend == nil and P.Get(CLOTH).low == 40, "my own fresher price isn't replaced")
check(h.friends[7040] == nil, "broken entries: not taken")
anna("B2;we;" .. house .. ";4")
Wait(1)
check(S.pending == nil and h.friendScan and h.friendScan >= time() - 70, "that's all: their scan counts as my newest data")
mark = #GAMEDATA + 1
anna("B2;wo;" .. house .. ";0")
Wait(2)
check(#sentTo(11, mark, "B2;wq;") == 0, "a friend asked at most every 30 minutes")
Put(FRIENDS_ITEM, time(), 50, 2, { { 0, 50 } })
check(P.Get(FRIENDS_ITEM).friend == nil and P.Get(FRIENDS_ITEM).low == 50, "my own newer scan wins over the friend's")

WP.db.sharePrices = false
mark = #GAMEDATA + 1
S.friends[11].answeredAt = nil
anna("B2;wq;" .. house)
anna("B2;wo;" .. house .. ";0")
Wait(3)
check(#sentTo(11, mark, "B2;w") == 0, "sharing off: nothing answered, offered or asked")
WP.db.sharePrices = true
check(#sentTo(16, 1, "B2;w") == 0, "the older build got nothing all along")
Wait(1)

section("WhyPoor? prices: a full scan when the auction house opens, once the game allows one")
local WPdb = LT:GetModule("whypoor").db
check(WPdb.autoScan == true, "on by default")
local noteLines, oldPrint = {}, print
print = function(...) noteLines[#noteLines + 1] = table.concat({ ... }, " ") end
local function Notes() return table.concat(noteLines, " | ") end
local function Play(seconds) -- (frame by frame)
	for _ = 1, math.floor(seconds * 30 + 0.5) do Wait(1 / 30) end
end
local function Run(max)
	for _ = 1, max or 1200 do
		Wait(1 / 60)
		if not P.Status().running then break end
	end
end
AH_REPLICATE_NONE, AH_REPLICATE_SILENT = false, false
DB().replicated = time() - 1000
local asked, queries = AH_REPLICATES, AH_BROWSE_QUERIES
Fire("AUCTION_HOUSE_SHOW")
Wait(0.1)
check(AH_REPLICATES == asked + 1 and P.Status().kind == "replicate", "opened: one full scan asked")
check(AH_BROWSE_QUERIES == queries, "no browse query (WhyPoor? never asks one)")
Run()
check(P.lastEnd.kind == "done" and time() - DB().replicated <= 5, "read and kept, the game's 15 minutes start")
Fire("AUCTION_HOUSE_CLOSED")
Wait(0.1)
Fire("AUCTION_HOUSE_SHOW")
Wait(0.5)
check(AH_REPLICATES == asked + 1 and not P.Status().running, "opened again within the 15 minutes: nothing asked")
Fire("AUCTION_HOUSE_CLOSED")
Wait(0.1)
WPdb.autoScan = false
DB().replicated = time() - 1000
Fire("AUCTION_HOUSE_SHOW")
Wait(0.5)
check(AH_REPLICATES == asked + 1 and AH_BROWSE_QUERIES == queries and not P.Status().running, "the setting off: opening scans nothing")
Fire("AUCTION_HOUSE_CLOSED")
Wait(0.1)
WPdb.autoScan = true
-- closed while it was read: the next opening reads the list the game still holds, without asking again
do
	local filler = AH_REPLICATE_FILLER
	AH_REPLICATE_FILLER = 20000
	local fakeMs = 0
	debugprofilestop = function() fakeMs = fakeMs + 1; return fakeMs end
	DB().replicated = time() - 1000
	asked = AH_REPLICATES
	noteLines = {}
	Fire("AUCTION_HOUSE_SHOW")
	Wait(1.3)
	check(P.Status().running and not P.Status().waiting, "reading a big list")
	Fire("AUCTION_HOUSE_CLOSED")
	Wait(0.1)
	check(type(DB().unread) == "table" and DB().unread.n == P.HeldCount(), "closed while reading: the list is remembered")
	debugprofilestop = nil
	Fire("AUCTION_HOUSE_SHOW")
	Wait(0.1)
	check(AH_REPLICATES == asked + 1 and P.Status().kind == "replicate", "opened again: not asked again, the game's list read")
	check(Notes():find("still holds", 1, true), "the note says so: " .. Notes())
	Run(6000)
	check(P.lastEnd.kind == "done" and not DB().unread, "read to the end and kept")
	Fire("AUCTION_HOUSE_CLOSED")
	Wait(0.1)
	-- the list changed size meanwhile (someone else's scan): not taken for ours
	DB().unread = { at = time(), n = P.HeldCount() + 1 }
	DB().replicated = time()
	Fire("AUCTION_HOUSE_SHOW")
	Wait(0.5)
	check(not P.Status().running and not DB().unread, "another list now: nothing read, the memo dropped")
	Fire("AUCTION_HOUSE_CLOSED")
	Wait(0.1)
	AH_REPLICATE_FILLER = filler
end

section("WhyPoor? prices: browse lists someone else asked for are read (Auctionator's default scan, the Buy tab)")
do
	check(P.ScanSummary == nil, "no price check of our own any more")
	noteLines = {}
	AH_BROWSE = {}
	for i = 1, 1200 do AH_BROWSE[i] = { 80000 + i, 100 + i, 2 } end
	AH_BROWSE[#AH_BROWSE + 1] = { 80001, 90, 3 } -- (a second item key of the same item: its lowest, both counted)
	DB().replicated = time() -- (no full scan on opening)
	Put(81900, time() - 600, 4321, 2) -- (known from before, not in the list)
	local h = DB().houses[REALM]
	local houseScan, lastFull = h.scan, P.last
	local scanned, searched = 0, {}
	local realScanned, realSearched = S.Scanned, S.Searched
	S.Scanned = function() scanned = scanned + 1 end
	S.Searched = function(key, item) searched[item] = (searched[item] or 0) + 1 end
	local db = W.DB()
	local watchBefore = db.watch
	db.watch = { 80001 }
	Fire("AUCTION_HOUSE_SHOW")
	Play(0.5)
	local queries, more = AH_BROWSE_QUERIES, AH_BROWSE_MORE
	-- another addon's empty browse search, paged to the end as fast as the game answers
	C_AuctionHouse.SendBrowseQuery({ searchString = "", sorts = {}, filters = {}, itemClassFilters = {} })
	Wait(AH_ANSWER_DELAY + 0.01)
	check(P.browse ~= nil and P.Get(81200) == nil, "the answer is taken in, not kept at once")
	C_AuctionHouse.RequestMoreBrowseResults()
	Wait(AH_ANSWER_DELAY + 0.01)
	C_AuctionHouse.RequestMoreBrowseResults()
	Wait(AH_ANSWER_DELAY + 0.01)
	check(P.Get(80001) == nil or P.Get(80001).low ~= 90, "nothing kept while the pages still come")
	Play(P.BROWSE_SETTLE + 1)
	check(AH_BROWSE_QUERIES == queries + 1 and AH_BROWSE_MORE == more + 2, "WhyPoor? asked nothing itself")
	local g = P.Get(80001)
	check(g and g.low == 90 and g.qty == 5, "an item's lowest over its keys, quantities added")
	check(P.Get(81200).low == 1300 and P.Get(81200).qty == 2, "the last row too")
	check(P.Decode(Items()[81900]).low == nil, "the whole house read: an item not in it is none listed")
	check(DB().summarized and time() - DB().summarized <= 5, "when the whole list was read")
	check(h.scan == houseScan and P.last == lastFull, "not a full scan: the house's scan time and the last full scan stay")
	check(scanned == 0, "nothing offered to friends as a scan of the house")
	check(searched[80001] == 1 and searched[80002] == nil, "a watched item: fresh for the friends who watch it, no other item")
	check(P.Decode(h.scans[80001]) ~= nil or h.scans[80001] ~= nil, "a watched item's point")
	check(Notes():find("whole browse list was read (1200 items)", 1, true), "a note: " .. Notes())
	check(not P.Busy() or not P.BrowseBusy(), "nothing left to do")

	-- the player's own search on the Buy tab: those items only, nothing else is "none listed"
	AH_BROWSE = { { 80002, 150, 3 } }
	Put(81901, time() - 600, 777, 1)
	noteLines = {}
	C_AuctionHouse.SendBrowseQuery({ searchString = "silk", sorts = {}, filters = {}, itemClassFilters = {} })
	Play(P.BROWSE_SETTLE + 1)
	check(P.Get(80002).low == 150 and P.Get(80002).qty == 3, "a search's rows are prices")
	check(P.Decode(Items()[81901]).low == 777, "a search isn't the whole house: the others stay")
	check(Notes() == "", "a search is read quietly")

	-- Blizzard's empty search has every quality as its filters: whole; a filter of another kind: not
	local enumBefore = Enum.AuctionHouseFilter
	Enum.AuctionHouseFilter = { None = 0, UncollectedOnly = 1, UsableOnly = 2, UpgradesOnly = 3, ExactMatch = 4, PoorQuality = 5,
		CommonQuality = 6, UncommonQuality = 7, RareQuality = 8, EpicQuality = 9, LegendaryQuality = 10, ArtifactQuality = 11 }
	check(P.WholeQuery({ searchString = "", sorts = {}, filters = { 5, 6, 7, 8, 9, 10, 11 } }), "every quality: whole")
	check(not P.WholeQuery({ searchString = "", sorts = {}, filters = { 2, 5, 6, 7, 8, 9, 10, 11 } }), "usable only: not whole")
	check(not P.WholeQuery({ searchString = "", sorts = {}, filters = { 8, 9 } }), "some qualities: not whole")
	check(not P.WholeQuery({ searchString = "", sorts = {}, filters = {}, itemClassFilters = { { classID = 2 } } }), "a class: not whole")
	check(not P.WholeQuery({ searchString = "", sorts = {}, minLevel = 10 }), "a level range: not whole")
	Enum.AuctionHouseFilter = enumBefore

	-- closed while the pages come: what was read is kept, but it isn't the whole house
	AH_BROWSE = {}
	for i = 1, 1200 do AH_BROWSE[i] = { 80000 + i, 300 + i, 1 } end
	Put(81902, time() - 600, 555, 1)
	C_AuctionHouse.SendBrowseQuery({ searchString = "", sorts = {}, filters = {}, itemClassFilters = {} })
	Wait(AH_ANSWER_DELAY + 0.01)
	Fire("AUCTION_HOUSE_CLOSED")
	Play(1)
	check(P.Get(80003).low == 303, "closed: the rows read are kept")
	check(P.Decode(Items()[81902]).low == 555, "not read to the end: nothing else is none listed")
	check(P.browse == nil and not P.Busy(), "the session goes, nothing left running")

	S.Scanned, S.Searched = realScanned, realSearched
	db.watch = watchBefore
	P.WatchSet()
	local house = P.House(P.HomeKey()) -- (the test's items go again: other files count this house's items)
	for i = 1, 2000 do house.items[80000 + i] = nil; house.scans[80000 + i] = nil; house.daily[80000 + i] = nil end
	house.unwatched[80001] = nil
	P.decoded = {}
	P.Changed()
	AH_BROWSE = {}
end

section("WhyPoor? prices: an older answer never replaces a newer one")
do
	local t = time()
	local e = P.Decode(P.Merge(nil, t, 100, 4))
	e = P.Decode(P.Merge(e, t - 60, 50, 9))
	check(e.seen == t and e.low == 100 and e.qty == 4, "the last scan stays the newer one")
	check(e.days[1][2] == 50 and e.days[1][3] == 4, "the older one still counts for its day's lowest, not its count")
	e = P.Decode(P.Merge(e, t - 30, nil, 0))
	check(e.seen == t and e.low == 100, "an older 'none listed' changes nothing")
	e = P.Decode(P.Merge(e, t + 60, nil, 0))
	check(e.seen == t + 60 and e.low == nil and e.days[1][2] == 50, "a newer one does")
end

section("WhyPoor? prices: the player's own searches and other addons' full scans count")
do
	local COM, GEAR, SLOW = 7070, 7071, 7072
	AH_COMMODITY[COM] = true
	AH_LISTINGS[COM] = { { 130, 4 }, { 150, 10 } }
	AH_LISTINGS[GEAR] = { { 900, 1 }, { 700, 1 } } -- (the player's sort: not by price)
	AH_LISTINGS[SLOW] = { { 500, 1 } }
	DB().replicated = time()
	Fire("AUCTION_HOUSE_SHOW")
	Play(0.3)
	C_AuctionHouse.SendSearchQuery(C_AuctionHouse.MakeItemKey(COM), {}, false) -- (the player)
	Play(1)
	g = P.Get(COM)
	check(g and g.low == 130 and g.qty == 14, "a commodity the player looked up: its price kept")
	C_AuctionHouse.SendSearchQuery(C_AuctionHouse.MakeItemKey(GEAR), {}, false)
	Play(1)
	check(P.Get(GEAR) and P.Get(GEAR).low == 700, "an item the player looked up: every row read, the lowest kept")
	AH_ITEM_PARTIAL = true
	C_AuctionHouse.SendSearchQuery(C_AuctionHouse.MakeItemKey(SLOW), {}, false)
	Play(1)
	check(not (P.Get(SLOW) and P.Get(SLOW).low), "an item answer with rows still to come: not taken")
	AH_ITEM_PARTIAL = false
	-- another addon's full scan
	noteLines = {}
	local old = time() - 100
	DB().replicated = old
	C_AuctionHouse.ReplicateItems() -- (Auctionator, say)
	Play(0.3)
	check(P.Status().running and P.Status().foreign, "another addon's full scan: listened to")
	Run(1200)
	check(P.lastEnd.kind == "done" and Notes():find("another addon's full scan read", 1, true), "read and kept: " .. Notes())
	check(DB().replicated > old, "the game's 15 minutes count from it")
	-- item by item (Margins' recipe checks) is polite too: it waits after the player's own request
	local searches = #AH_SEARCHES
	C_AuctionHouse.SendSearchQuery(C_AuctionHouse.MakeItemKey(GEAR), {}, false) -- (the player)
	check(P.ScanItems({ ORE }), "a search asked for")
	Play(3)
	check(#AH_SEARCHES == searches + 1 and P.scan and P.scan.paused, "the player just searched: ours waits")
	Play(3)
	check(#AH_SEARCHES == searches + 2, "a few quiet seconds later: asked")
	Run(300)
	-- our own requests aren't the player's
	P.acted = nil
	P.ScanItems({ ORE })
	Run(300)
	check(P.acted == nil, "our own searches don't count as the player's")
	Fire("AUCTION_HOUSE_CLOSED")
	Wait(0.1)
	AH_COMMODITY[COM], AH_LISTINGS[COM], AH_LISTINGS[GEAR], AH_LISTINGS[SLOW] = nil, nil, nil, nil
	local house = P.House(P.HomeKey())
	house.items[COM], house.items[GEAR], house.items[SLOW] = nil, nil, nil
	P.decoded = {}
	P.Changed()
	print = oldPrint
end
WPdb.autoScan = false -- (the sections below open the auction house with their own scans; back on at the end)

section("WhyPoor? prices: the full scan by hand, and an aborted one")
do
	local lines, oldp = {}, print
	print = function(...) lines[#lines + 1] = table.concat({ ... }, " ") end
	DB().summarized = time() -- (no price check by itself)
	local old = time() - 100
	DB().replicated = old
	asked = AH_REPLICATES
	Fire("AUCTION_HOUSE_SHOW")
	Wait(0.1)
	check(not P.CanReplicate(), "the 15 minutes aren't over")
	check(not P.ScanFull() and AH_REPLICATES == asked, "automatically: not asked")
	check(P.ScanFull(nil, true) and AH_REPLICATES == asked + 1, "by hand: asked all the same")
	check(DB().replicated == old, "kept only when the game answers, not when it's asked")
	Wait(1.2)
	check(DB().replicated > old, "the game answered: its time is kept")
	for _ = 1, 600 do
		Wait(1 / 60)
		if not P.Status().running then break end
	end
	check(P.lastEnd.kind == "done", "read and kept")
	-- closed before the game answers
	lines = {}
	DB().replicated = old
	AH_REPLICATE_NONE = true
	check(P.ScanFull(nil, true), "asked again by hand")
	Wait(7)
	Fire("AUCTION_HOUSE_CLOSED")
	Wait(0.1)
	local text = table.concat(lines, " | ")
	check(text:find("closed 7 s after the scan was asked, before the game answered: aborted", 1, true), "aborted: the seconds and 'before the game answered': " .. text)
	check(P.lastEnd.kind == "aborted" and P.lastEnd.secs == 7 and P.lastEnd.came == false, "lastEnd says so")
	check(DB().replicated == old, "no answer: our time isn't moved")
	AH_REPLICATE_NONE = false
	-- closed while reading
	lines = {}
	Fire("AUCTION_HOUSE_SHOW")
	local filler = AH_REPLICATE_FILLER
	AH_REPLICATE_FILLER = 20000
	local fakeMs = 0
	debugprofilestop = function() fakeMs = fakeMs + 1; return fakeMs end
	check(P.ScanFull(nil, true), "again")
	Wait(1.3)
	check(P.Status().running and not P.Status().waiting and not P.Status().committing, "reading")
	Fire("AUCTION_HOUSE_CLOSED")
	Wait(0.1)
	check(table.concat(lines, " | "):find("while reading: aborted", 1, true) and P.lastEnd.kind == "aborted" and P.lastEnd.came == true, "aborted while reading")
	debugprofilestop = nil
	AH_REPLICATE_FILLER = filler
	print = oldp
end

section("WhyPoor? prices: scan progress window, and a scan that keeps nothing says so")
do
	local SW = ns.WhyPoor.ScanWindow
	local lines, oldp = {}, print
	print = function(...) lines[#lines + 1] = table.concat({ ... }, " ") end
	local function Frame() return SW.frame end
	DB().replicated = time() - 1000
	DB().summarized = time()
	AH_REPLICATE_NONE = false
	Fire("AUCTION_HOUSE_SHOW")
	P.ScanFull(nil, true)
	Wait(0.1)
	check(Frame() and Frame():IsShown(), "window: shown while the scan runs")
	local sawWait, sawRead = false, false
	for _ = 1, 600 do
		Wait(1 / 60)
		local line = Frame() and Frame().line.text or ""
		if line:find("Waiting for the game", 1, true) then sawWait = true end
		if line:find("Reading listings", 1, true) then sawRead = true end
		if not P.Status().running then break end
	end
	check(sawWait and sawRead, "window: waiting, then reading")
	check(Frame():IsShown() and (Frame().line.text or ""):find("Done: ", 1, true) and P.lastEnd.kind == "done", "window: done, you can close")
	Wait(9)
	check(not Frame():IsShown(), "window: gone a few seconds after")
	WPdb.scanWindow = false
	Fire("AUCTION_HOUSE_CLOSED")
	Wait(0.1)
	-- no answer in 30 s
	lines = {}
	AH_REPLICATE_NONE = true
	AH_REPLICATE_CLEAR() -- (the game holds no list at all)
	DB().replicated = time() - 1000
	Fire("AUCTION_HOUSE_SHOW")
	P.ScanFull(nil, true)
	Wait(31)
	check(P.Status().running, "no answer after 30 s: still waiting")
	Wait(61)
	check(table.concat(lines, " | "):find("gave no answer in 9", 1, true) and P.lastEnd.kind == "noanswer" and not P.Status().held,
		"no answer in 90 s: the note says nothing was kept")
	check(not Frame():IsShown(), "window off (setting): stays hidden")
	WPdb.scanWindow = true
	Fire("AUCTION_HOUSE_CLOSED")
	Wait(0.1)
	-- an empty answer
	lines = {}
	AH_REPLICATE_NONE, AH_LISTINGS_SAVED = false, AH_LISTINGS
	AH_LISTINGS = {}
	local filler = AH_REPLICATE_FILLER
	AH_REPLICATE_FILLER = 0
	DB().replicated = time() - 1000
	Fire("AUCTION_HOUSE_SHOW")
	P.ScanFull(nil, true)
	Wait(3)
	check(table.concat(lines, " | "):find("answer was empty", 1, true) and P.lastEnd.kind == "empty",
		"empty answer: the note says nothing was kept")
	AH_LISTINGS, AH_REPLICATE_FILLER, AH_LISTINGS_SAVED = AH_LISTINGS_SAVED, filler, nil
	Fire("AUCTION_HOUSE_CLOSED")
	Wait(0.1)
	print = oldp
end

section("WhyPoor? prices: a full scan the game answers late, silently, or not for another addon's scan")
do
	local lines, oldp = {}, print
	print = function(...) lines[#lines + 1] = table.concat({ ... }, " ") end
	WPdb.scanWindow = true
	DB().summarized = time()
	local function Run(max)
		for _ = 1, max do
			Wait(1 / 60)
			if not P.Status().running then break end
		end
	end
	-- the event never fires, the list arrives: polled
	AH_REPLICATE_NONE, AH_REPLICATE_SILENT = false, true
	AH_REPLICATE_CLEAR()
	local old = time() - 1000
	DB().replicated = old
	Fire("AUCTION_HOUSE_SHOW")
	check(P.ScanFull(nil, true), "asked")
	Wait(0.5)
	check(P.scan and not P.scan.came, "not answered yet")
	Run(1200)
	check(P.lastEnd.kind == "done" and P.lastEnd.came, "no event, but the list came: noticed by looking, read and kept")
	check(DB().replicated > old, "and counted as the game's answer")
	Fire("AUCTION_HOUSE_CLOSED")
	Wait(0.1)
	-- another addon's list is held, ours is never answered
	AH_REPLICATE_NONE, AH_REPLICATE_SILENT = true, false
	AH_REPLICATE_HOLD(50)
	lines = {}
	DB().replicated = old
	Fire("AUCTION_HOUSE_SHOW")
	check(P.ScanFull(nil, true), "asked again")
	Wait(50)
	check(P.Status().running and not P.scan.came, "a list of the same size as before isn't an answer")
	Wait(45)
	check(not P.Status().running and P.lastEnd.kind == "held" and P.lastEnd.n == 50, "no answer: ended, the game holds a list")
	check(P.Status().held == 50, "the status offers it")
	local text = table.concat(lines, " | ")
	check(text:find("probably a full scan ran in the last 15 minutes, possibly from another addon", 1, true), "the note says why: " .. text)
	check(DB().replicated == old, "our stamp isn't moved")
	check(ns.WhyPoor.ScanWindow.frame:IsShown() and (ns.WhyPoor.ScanWindow.frame.line.text or ""):find("holds a list of 50", 1, true), "window says so")
	check(P.ReadHeld(), "the click reads it")
	check(not P.Status().held, "the offer is gone while it reads")
	Run(600)
	check(P.lastEnd.kind == "done" and P.lastEnd.n >= 1, "kept")
	check(table.concat(lines, " | "):find("from the game's current list", 1, true), "the chat note says where it came from")
	check(DB().replicated == old, "still not in the 15 minutes' stamp")
	Fire("AUCTION_HOUSE_CLOSED")
	Wait(0.1)
	check(not P.Status().held, "closing the house drops the offer")
	-- a list that keeps growing: waited for, but not past the cap
	AH_REPLICATE_NONE = true
	local gA = C_AuctionHouse.GetNumReplicateItems
	C_AuctionHouse.GetNumReplicateItems = function() return math.floor(GetTime() * 10) end
	lines = {}
	Fire("AUCTION_HOUSE_SHOW")
	check(P.ScanFull(nil, true), "asked, the list grows all the time")
	Wait(120)
	check(P.Status().running, "growing: waited past 90 s")
	Wait(65)
	check(not P.Status().running, "but not past 180 s")
	C_AuctionHouse.GetNumReplicateItems = gA
	Fire("AUCTION_HOUSE_CLOSED")
	Wait(0.1)
	AH_REPLICATE_NONE, AH_REPLICATE_SILENT = false, false
	print = oldp
end

WPdb.autoScan = true

section("WhyPoor? prices: no realm in a house's key, the ruleset")
check(GetRealmName() == "Realmy" and P.HomeKey() == "-Alliance", "the game names a realm: still not in the key")
check(S.MyHouse() == LT.Hash32("-Alliance"), "on the wire: the hash builds since the realm went empty send")
do
	local rules, enum = C_GameRules, Enum.GameRule
	local active = {}
	C_GameRules = { IsGameRuleActive = function(rule) return active[rule] == true end }
	Enum.GameRule = { PvPRuleset = 71, RPRuleset = 72, HardcoreRuleset = 73 }
	local function Key(on)
		active, P.ruleset = on, nil
		return P.HomeKey()
	end
	check(Key({}) == "-Alliance", "a normal server: no ruleset (the key of now)")
	check(Key({ [71] = true }) == "PvP-Alliance", "PvP")
	check(Key({ [72] = true }) == "RP-Alliance", "RP")
	check(Key({ [71] = true, [72] = true }) == "RPPvP-Alliance", "RP-PvP")
	check(Key({ [73] = true }) == "Hardcore-Alliance", "hardcore")
	active = { [71] = true }
	check(P.HomeKey() == "Hardcore-Alliance", "asked once a session")
	C_GameRules.IsGameRuleActive = function() error("no such rule") end
	P.ruleset = nil
	check(P.HomeKey() == "-Alliance", "an error: normal")
	C_GameRules.IsGameRuleActive = function() return true end
	Enum.GameRule = {}
	P.ruleset = nil
	check(P.HomeKey() == "-Alliance", "a rule the game doesn't name: normal")
	C_GameRules, Enum.GameRule, P.ruleset = rules, enum, nil
	check(P.HomeKey() == "-Alliance", "no C_GameRules: normal")
end
check(P.NewKey("CAMWOW EU1 Realm 2 PvE-Horde") == "-Horde" and P.NewKey("CAMWOW EU1 Realm 2 PvE-Neutral") == "-Neutral",
	"an old PvE realm's houses: the normal server's")
check(P.NewKey("CAMWOW EU4 Realm 4 PvP-Alliance") == "PvP-Alliance" and P.NewKey("Some Realm RP-PvP-Horde") == "RPPvP-Horde"
	and P.NewKey("Some Realm RP-Horde") == "RP-Horde" and P.NewKey("Odd Name-Horde") == "-Horde", "PvP, RP-PvP, RP, unknown")
check(P.NewKey("-Horde") == "-Horde" and P.NewKey("PvP-Neutral") == "PvP-Neutral" and P.NewKey("whatever") == "whatever",
	"keys of now and anything else: themselves")

section("WhyPoor? prices: houses saved under a realm, merged once")
do
	local A, B = 7100, 7101
	local now, today = time(), P.Today()
	local h = DB().houses[REALM]
	local function D(day) return P.B36(day) end
	h.items[A] = P.Encode({ seen = now - 60, low = 90, qty = 6, days = { { today, 90, 6 }, { today - 3, 120, 2 } } })
	h.who = { "Cid" }
	h.scans[A] = P.ScanText(now - 600, 90, 6)
	h.daily[A] = P.DayText({ today, 90, 90, 90, 90, 6, 3600 }) .. ";" .. P.DayText({ today - 3, 130, 130, 120, 120, 2, 7200 })
	h.flow[A] = D(today - 1) .. ",1," .. P.B36(1800)
	h.friendSold[A] = D(today - 1) .. ",1," .. P.B36(100)
	h.friends[A] = P.B36(now - 500) .. ",50,50,1,1,,1;Ann"
	h.unwatched[A] = now - 100
	h.scan = now - 1000
	DB().houses["Realmy-Alliance"] = {
		scan = now - 50,
		items = { [A] = P.Encode({ seen = now - 3 * DAY, low = 100, qty = 5, days = { { today - 3, 100, 5 }, { today - 4, 110, 4 } } }),
			[B] = P.Encode({ seen = now - DAY, low = 70, qty = 3, days = { { today - 1, 70, 3 } } }) },
		who = { "Bob", "Cid" },
		scans = { [A] = P.ScanText(now - 7200, 95, 4, 1) .. ";" .. P.ScanText(now - 3 * DAY, 100, 5, 2) .. ";"
			.. P.ScanText(now - 4 * DAY, 110, 4) },
		daily = { [A] = P.DayText({ today - 3, 100, 105, 100, 105, 5, 3600, 2 }) .. ";" .. P.DayText({ today - 4, 110, 110, 110, 110, 4, 600 }) },
		flow = { [A] = D(today - 1) .. ",2," .. P.B36(3600) .. ";" .. D(today - 2) .. ",1," .. P.B36(600) },
		own = { [B] = D(today - 1) .. ",1,0" },
		friendSold = { [A] = D(today - 1) .. ",5," .. P.B36(900) },
		friends = { [A] = P.B36(now - 100) .. ",60,60,2,1,,1;Dan" },
		unwatched = { [A] = now - 50 },
		later = { kept = true },
	}
	DB().posted[999001] = ("%d,5,%d,Realmy-Alliance"):format(B, now - 100)
	local fired = W.DB().alertsFired or {}
	W.DB().alertsFired = fired
	fired["Realmy-Alliance"] = { [B] = { b = true } }
	LT:SetModuleEnabled("whypoor", false)
	Wait(1)
	LT:SetModuleEnabled("whypoor", true)
	Wait(2)
	check(DB().houses["Realmy-Alliance"] == nil, "the old house is gone")
	local e = P.Decode(h.items[A])
	check(e and e.seen == now - 60 and e.low == 90 and e.qty == 6, "the last scan: the newer one's")
	check(e and #e.days == 3 and e.days[1][1] == today and e.days[2][1] == today - 3 and e.days[2][2] == 100 and e.days[2][3] == 2
		and e.days[3][1] == today - 4 and e.days[3][2] == 110, "every day of both, a day both have: its lowest, the newer's count")
	check(P.Decode(h.items[B]) and P.Decode(h.items[B]).low == 70, "an item only the old house had: there")
	check(h.who[1] == "Cid" and h.who[2] == "Bob" and #h.who == 2, "the friends' names: the known kept, the new added")
	local scans = P.DecodeScans(h.scans[A])
	check(#scans == 4 and scans[1][4] == nil and scans[2][1] == now - 7200 and P.WhoName(h, scans[2][4]) == "Bob"
		and P.WhoName(h, scans[3][4]) == "Cid" and scans[4][4] == nil, "scan points of both, newest first, whose each still right")
	local days = P.DecodeDaily(h.daily[A])
	local d3 = days[2]
	check(#days == 3 and d3[1] == today - 3 and d3[2] == 100 and d3[3] == 130 and d3[4] == 100 and d3[5] == 120 and d3[6] == 2
		and d3[7] == 7200 and d3[8] == nil, "a day both have: the earlier's open, high and low of both, the later's close")
	check(days[3][1] == today - 4 and days[3][4] == 110, "a day only the old house had: there")
	check(h.flow[A] == D(today - 1) .. ",3," .. P.B36(5400) .. ";" .. D(today - 2) .. ",1," .. P.B36(600), "flow: a day of both added up, newest first")
	check(h.own[B] == D(today - 1) .. ",1,0", "my auctions' days")
	check(h.friendSold[A] == D(today - 1) .. ",5," .. P.B36(900), "a friend's day: the one watched longer")
	check(P.FriendEntry(h, A).name == "Dan", "a friend's price: the newer")
	check(h.unwatched[A] == now - 50 and h.scan == now - 50, "the later mark, the later scan")
	check(type(h.later) == "table" and h.later.kept, "something else in the old house: kept")
	check(P.Posted(999001).house == REALM, "my auction posted there: now this house's")
	check(fired["Realmy-Alliance"] == nil and fired[REALM] and fired[REALM][B].b, "the price alerts' marks moved too")
	local before = { h.items[A], h.scans[A], h.daily[A], h.flow[A], #h.who }
	LT:SetModuleEnabled("whypoor", false)
	Wait(1)
	LT:SetModuleEnabled("whypoor", true)
	Wait(2)
	check(h.items[A] == before[1] and h.scans[A] == before[2] and h.daily[A] == before[3] and h.flow[A] == before[4]
		and #h.who == before[5], "started again: nothing merged twice")
	-- A big old house: merged over frames, within the engine's budget.
	local many = {}
	for i = 1, 1000 do many[8000 + i] = P.Encode({ seen = now - DAY, low = i, qty = 1, days = { { today - 1, i, 1 } } }) end
	DB().houses["Realmy-Alliance"] = { items = many }
	LT:SetModuleEnabled("whypoor", false)
	Wait(1)
	local fakeMs = 0
	debugprofilestop = function() fakeMs = fakeMs + 1; return fakeMs end
	LT:SetModuleEnabled("whypoor", true)
	local frames, partly = 0, 0
	while P.job and frames < 400 do
		Advance(1 / 60)
		frames = frames + 1
		if DB().houses["Realmy-Alliance"] then partly = partly + 1 end
	end
	spent = spent + frames / 60
	debugprofilestop = nil
	check(partly >= 3 and DB().houses["Realmy-Alliance"] == nil and P.Decode(h.items[9000]).low == 1000,
		"a thousand items: merged over " .. partly .. " frames, then gone")
	for i = 1, 1000 do h.items[8000 + i] = nil end
	for _, list in ipairs({ h.items, h.scans, h.daily, h.flow, h.own, h.friendSold, h.friends, h.unwatched }) do
		list[A], list[B] = nil, nil
	end
	h.who, h.later, DB().posted[999001], fired[REALM] = {}, nil, nil, nil
end

section("WhyPoor? prices: pruning, idle")
Put(7050, time() - 95 * DAY, 10, 1, {})
Items()[7051] = "broken"
DB().houses["PvP-Horde"] = { items = { [5000] = P.Encode({ seen = time() - 95 * DAY, qty = 0, days = {} }) } }
LT:SetModuleEnabled("whypoor", false)
Wait(1)
LT:SetModuleEnabled("whypoor", true)
Wait(2)
check(Items()[7050] == nil and Items()[7051] == nil, "older than 90 days, or broken: gone when it starts")
check(DB().houses["PvP-Horde"] == nil, "an auction house with nothing left: gone")
check(Items()[7001] ~= nil, "the rest stays")
Wait(1)
check(not P.Busy() and not P.driver:IsShown(), "nothing to do: the driver hides")
check(not S.serving and not S.pending and not S.serves[1], "nothing to send or wait for")

-- (put back what this file changed)
ITEMS[CLOTH], ITEMS[ORE], ITEMS[GEM] = nil, nil, nil
AH_LISTINGS, AH_COMMODITY, AH_REPLICATE_FILLER = {}, {}, 0
Advance(math.ceil(spent - 1e-6) - spent) -- (a whole number of seconds in all)
