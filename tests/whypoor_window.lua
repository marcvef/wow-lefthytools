-- WhyPoor?: the module, its settings, the window, the bags, the tooltip line, the goal (WhyPoor.lua, Window.lua, Bags.lua, Goal.lua).
-- Needs: no other file.
-- The prices (W.Prices) and the ideas (W.Ideas) are stand-ins here (their own files have their own tests),
-- as are Chronicle's record (the gold rate) and a riding trainer; everything is put back at the end.
local suite = ...
local check, section, ns, LT, lefthy, tooltipHas = suite.check, suite.section, suite.ns, suite.LT, suite.lefthy, suite.tooltipHas

local W = ns.WhyPoor
local M = LT:GetModule("whypoor")
local function Step(s) Advance(s or 1 / 60) end
local function Plain(text) return (tostring(text or ""):gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")) end

-- Stand-ins: the prices and the ideas (as their contracts in docs/whypoor.md say).
local saved = { Prices = W.Prices, Ideas = W.Ideas, BAGS = BAGS, MONEY = MONEY, CLASS = PLAYER_CLASS, LEVEL = PLAYER_LEVEL,
	XP = { XP.current, XP.max }, AH = AuctionHouseFrame }
local prices = { data = {}, vendor = {}, rev = 1, open = false }
W.Prices = {
	STALE = 3 * 3600, AH_CUT = 0.05,
	Vendor = function(item) return prices.vendor[item] end,
	Get = function(item) return prices.data[item] end,
	AHSale = function(item, n)
		local d = prices.data[item]
		local unit = d and (d.value or d.low)
		if not unit then return nil end
		return math.floor(unit * n * 0.95), unit
	end,
	Revision = function() return prices.rev end,
	IsOpen = function() return prices.open end,
	LastScan = function() return prices.last end,
}
W.Prices.Best = function(item, n)
	local ah, v = W.Prices.AHSale(item, n), prices.vendor[item]
	v = v and v * n
	if ah and (not v or ah > v) then return "ah", ah, "ah" end
	if v and v > 0 then return "vendor", v, "vendor" end
end
local ideas = { list = {}, ready = false, watchers = {}, requests = 0 }
W.Ideas = {
	Get = function() return ideas.list, ideas.ready end,
	Request = function() ideas.requests = ideas.requests + 1 end,
	Watch = function(fn) ideas.watchers[#ideas.watchers + 1] = fn end,
	Revision = function() return 1 end,
}
local function Changed(list, ready)
	ideas.list, ideas.ready = list, ready
	for _, fn in ipairs(ideas.watchers) do fn() end
end

ITEMS[9301] = { name = "Bolt of Linen", quality = 1, classID = 7 }
ITEMS[9302] = { name = "Bound Helm", quality = 2, classID = 4, equipLoc = "INVTYPE_HEAD", level = 30 }
ITEMS[9303] = { name = "Kobold Note", quality = 1, classID = 12 }
ITEMS[9304] = { name = "Rusty Dagger", quality = 1, classID = 2, equipLoc = "INVTYPE_WEAPON", level = 5 }
ITEMS[9305] = { name = "Gray Ram", quality = 3, classID = 15, subClassID = 5 }
ITEMS[9306] = { name = "Swift White Ram", quality = 4, classID = 15, subClassID = 5 }
local now = time()
prices.data[9301] = { low = 1300, qty = 12, seen = now - 7200, value = 1200, days = 5, sells = 0.8, confidence = "high" }
prices.data[9304] = { low = 90, qty = 1, seen = now - 7200, value = 90, days = 2, sells = 0.1, confidence = "low" }
prices.vendor[9301], prices.vendor[9302], prices.vendor[9303], prices.vendor[9304] = 300, 2500, 0, 150
BAGS = { [0] = { [1] = 9301, [2] = 9302, [3] = 9303, [4] = 9304, [5] = 9301 } }
BAG_STACKS["0:1"], BAG_STACKS["0:5"] = 5, 2
BOUND[2] = true
QUEST_BAG_ITEMS[9303] = 7001

---------------------------------------------------------------------------
section("WhyPoor?: the module, its settings, its commands, the minimap button")
do
	local function T(key) return REGISTERED_SETTINGS["LefthyTools_whypoor_" .. key] end
	check(M and M.enabled and M.db.minimapButton == true and M.db.craftButton == true and M.db.autoScan == true, "on, with its defaults")
	check(T("minimapButton") and T("craftButton") and T("autoScan") and T("sharePrices"), "a checkbox for each setting")
	check(SETTINGS_BUTTONS["Open WhyPoor?"] ~= nil, "an Open button on its page")
	check(W.Money(1234567) == "123g" and W.Money(12345) == "1g 23s" and W.Money(345) == "3s 45c" and W.Money(7) == "7c"
		and W.Money(-12345) == "-1g 23s" and W.Money(nil) == nil, "money in short")
	check(W.Age(time() - 30) == "1 min" and W.Age(time() - 7200) == "2 h" and W.Age(time() - 3 * 86400) == "3 d", "ages in short")

	Step()
	W.Window.state.tab = "ideas" -- (as a first opening has it)
	local button = _G.LefthyToolsWhyPoorMinimapButton
	check(button and button:IsShown(), "the minimap button")
	button:GetScript("OnEnter")(button)
	check(TOOLTIP.title == "WhyPoor?" and tooltipHas("Click: ideas for making money") and tooltipHas("Right-click: your bags"),
		"its tooltip: what a click does")
	button:Click("LeftButton")
	local frame, state = W.Window.View()
	check(frame and frame:IsShown() and state.tab == "ideas", "a click: the window, on Ideas")
	button:Click("LeftButton")
	check(not frame:IsShown(), "again: closed")
	button:Click("RightButton")
	check(frame:IsShown() and state.tab == "bags", "a right-click: the window on Bags")
	frame:Hide()
	LT:SetModuleSetting(M, "minimapButton", false)
	Step()
	check(not button:IsShown(), "the setting off: the button gone")
	SlashCmdList.LEFTHYTOOLS_WHYPOOR("minimap")
	Step()
	check(M.db.minimapButton == true and button:IsShown(), "/whypoor minimap: back")

	SlashCmdList.LEFTHYTOOLS_WHYPOOR("")
	check(frame:IsShown(), "/whypoor: open")
	SlashCmdList.LEFTHYTOOLS_WHYPOOR("")
	check(not frame:IsShown(), "/whypoor again: closed")
	lefthy("whypoor market")
	check(frame:IsShown() and state.tab == "market", "/lefthy whypoor market: on Market")
	lefthy("whypoor ideas")
	check(state.tab == "ideas", "/lefthy whypoor ideas")
	frame:Hide()
	local mark = #PRINTED
	SlashCmdList.LEFTHYTOOLS_WHYPOOR("help")
	check(#PRINTED > mark, "/whypoor help: the commands")
end

---------------------------------------------------------------------------
section("WhyPoor?: the window")
do
	local frame, state, view, D = W.Window.View()
	check(UISpecialFrames[#UISpecialFrames] == "LefthyToolsWhyPoorFrame" or (function()
		for _, n in ipairs(UISpecialFrames) do if n == "LefthyToolsWhyPoorFrame" then return true end end
	end)(), "Escape closes it")
	check(view.tabs.ideas and view.tabs.bags and view.tabs.market and view.tabs.ideas:GetScript("OnClick") ~= nil,
		"three tabs, buttons the controller reaches")

	-- Loading: nothing worked out yet.
	ideas.list, ideas.ready = {}, false
	local requests = ideas.requests
	W.Window.Open("ideas")
	check(ideas.requests == requests + 1, "opened: the ideas asked for (I.Request)")
	check(view.Message:IsShown() and view.Message:GetText() == "Working them out..." and view.Head:GetText() == "Working them out...",
		"not worked out yet: says so")

	-- I.Watch: drawn on the next frame.
	local list = {
		{ key = "grind:1", kind = "grind", title = "Kobolds in Fargodeep Mine", sub = "Elwynn Forest", perHour = 32000,
			confidence = "medium", basis = "yours", why = { "You killed 120 of them" }, how = { "Kill them and loot them" },
			numbers = { { label = "Kills per hour", value = "85", basis = "yours" } },
			items = { { item = 9301, n = 3, each = 1200, source = "ah", age = now - 7200 } },
			place = { map = 1429, name = "Fargodeep Mine", points = { { x = 0.4, y = 0.8, r = 0.03 } } },
			warnings = { "Prices 2 h old" }, needs = { "Skinning 1" }, oldest = now - 7200 },
		{ key = "flip:9301", kind = "flip", title = "Flip Bolt of Linen", once = 5000, confidence = "low", basis = "prices",
			oldest = now - 20000 },
		{ key = "sell:bags", kind = "sell", title = "Sell what's in your bags", confidence = "high", basis = "prices" },
	}
	local draws = state.draws
	Changed(list, true)
	check(state.draws == draws, "I.Watch: not drawn at once")
	Step()
	check(state.draws == draws + 1 and not view.Message:IsShown() and view.Head:GetText() == "3 worth your time",
		"drawn on the next frame: the list")
	local rows = view.list.rows
	check(rows[1]:IsShown() and rows[1].Title:GetText() == "Kobolds in Fargodeep Mine" and rows[1].Money:GetText() == "~3g 20s/h",
		"a row: its title and gold per hour (~: not sure)")
	check(rows[1].Sub:GetText() == "yours · Elwynn Forest" and rows[1].Dots[2]:IsShown(), "what it rests on, its place, the dots")
	check(Plain(rows[2].Money:GetText()) == "~50s once" and rows[2].Money:GetText():find("|cff888888", 1, true) == 1,
		"once, greyed: its prices are old")
	check(Plain(rows[3].Money:GetText()) == "needs a price", "no number: needs a price")
	check(rows[1]:GetScript("OnClick") ~= nil and view.Strip:GetScript("OnClick") ~= nil, "rows and the strip are buttons (the controller)")

	-- Nothing picked: the goal's details; a row picked: its details.
	check(D.texts[1]:GetText() == "Your money goal", "nothing picked: the goal on the right")
	local Q = ns.Lodestar
	local shown
	local showPlace = Q.ShowPlace
	Q.ShowPlace = function(map, points) shown = { map, points } return true end
	rows[1]:Click()
	local texts = {}
	for i, fs in ipairs(D.texts) do if fs:IsShown() then texts[#texts + 1] = Plain(fs:GetText()) end end
	local all = table.concat(texts, "\n")
	check(texts[1] == "Kobolds in Fargodeep Mine" and all:find("Confidence: medium · rests on: your own kills, loot and sales", 1, true)
		and all:find("Needs: Skinning 1", 1, true) and all:find("Prices 2 h old", 1, true), "its details: title, confidence, needs, warnings")
	check(all:find("\nWhy\n- You killed 120 of them", 1, true) and all:find("\nHow\n- Kill them and loot them", 1, true)
		and all:find("Kills per hour: 85 (yours)", 1, true), "why, how, the working with what each rests on")
	check(D.items[1]:IsShown() and Plain(D.items[1].Text:GetText()) == "Bolt of Linen ~3 an hour"
		and Plain(D.items[1].Right:GetText()) == "12s AH 2 h", "its items: price, where, age")
	check(rows[1].Sel:IsShown() and not view.Strip.Sel:IsShown(), "the row picked is lit")
	check(D.map ~= nil, "Lodestar's small map is there")
	if D.map then
		check(D.map.frame:IsShown() and D.MapButton:IsShown(), "its place: the small map and Show on map")
		D.MapButton:Click()
		check(shown and shown[1] == 1429 and shown[2][1].x == 0.4, "Show on map: Lodestar's big map on the place (Q.ShowPlace)")
	end
	Q.ShowPlace = showPlace
	check(Q.ShowPlace(1429, {}) == false and Q.ShowPlace(nil, nil) == false, "Q.ShowPlace without points: nothing")
	-- The goal strip: its details.
	view.Strip:Click()
	check(D.texts[1]:GetText() == "Your money goal" and view.Strip.Sel:IsShown() and not rows[1].Sel:IsShown(), "the strip: the goal's details")

	-- Market: only the deals, and how old the prices are.
	view.tabs.market:Click()
	check(state.tab == "market" and rows[1].Title:GetText() == "Flip Bolt of Linen" and not rows[2]:IsShown(), "Market: the deals only")
	check(Plain(view.Head:GetText()) == "No auction house prices yet: open the auction house", "no scan yet: says to open the auction house")
	prices.last = now - 5 * 3600
	W.Window.Draw()
	check(Plain(view.Head:GetText()) == "Auction house prices from 5 h ago" and view.Head:GetText():find("|cffff9933", 1, true),
		"a scan: its age (orange when old)")
	prices.open = true
	W.Window.Draw()
	check(view.Head:GetText() == "The auction house is open", "the auction house open: says so")
	-- What's being worked on, above the list (and drawn again twice a second meanwhile).
	local status = { running = true, kind = "replicate", waiting = true, done = 0, total = 0 }
	W.Prices.Status = function() return status end
	W.Window.Draw()
	check(view.Head:GetText() == "Asking the auction house for all its listings...", "a whole scan asked for: says so")
	status.waiting, status.done, status.total = false, 50, 200
	Advance(0.6)
	check(view.Head:GetText() == "Reading the auction house: 25%", "reading it: how far, drawn again by itself, got " .. tostring(view.Head:GetText()))
	status.committing = true
	Advance(0.6)
	check(view.Head:GetText() == "Keeping the auction house's prices...", "keeping the prices")
	status.running = false
	status.nextFull = time() + 14 * 60 + 5
	W.Ideas.Progress = function() return { step = 7, steps = 11 }, false end
	Advance(0.6)
	check(view.Head:GetText() == "Working them out: step 7 of 11", "then the ideas: their step, got " .. tostring(view.Head:GetText()))
	W.Ideas.Progress = function() return nil, true end
	Advance(0.6)
	check(Plain(view.Head:GetText()) == "Working them out failed: /lefthy errors shows why", "a run that failed: says so, and where to look")
	W.Ideas.Progress = function() return nil, false end
	Advance(0.6)
	check(view.Head:GetText() == "The auction house is open · next whole scan in 15 min", "nothing worked on: when the next whole scan can be, got " .. tostring(view.Head:GetText()))
	W.Prices.Status, W.Ideas.Progress = nil, nil
	prices.open = false
	Changed({}, true)
	Step()
	check(view.Message:IsShown() and view.Message:GetText() == "No deals in the auction house's prices right now.", "no deals: says so")
	view.tabs.ideas:Click()
	check(view.Message:GetText():find("Nothing worth extra time right now: playing normally pays as well.", 1, true) ~= nil,
		"nothing worth it: says so, honestly")
	Changed(list, true)
	Step()

	-- Bags.
	view.tabs.bags:Click()
	check(state.tab == "bags" and M.db.window.tab == "bags", "Bags (the tab kept)")
	local function Row(name)
		for _, r in ipairs(rows) do if r:IsShown() and Plain(r.Title:GetText()):find(name, 1, true) then return r end end
	end
	local linen = Row("Bolt of Linen")
	check(linen and Plain(linen.Title:GetText()) == "Bolt of Linen x7" and Plain(linen.Money:GetText()) == "79s 80c AH",
		"stacks added up: the auction house's 7 x 12s after the cut")
	local helm = Row("Bound Helm")
	check(helm and Plain(helm.Sub:GetText()) == "keep: soulbound: you might wear it" and Plain(helm.Money:GetText()) == "25s vendor",
		"soulbound gear you might wear: kept, a vendor's price only")
	local note = Row("Kobold Note")
	check(note and Plain(note.Sub:GetText()) == "keep: a quest item", "a quest item: kept")
	check(Plain(view.Head:GetText()) == "Your bags would fetch 81s 30c", "what they'd fetch: the rest (the dagger: 1s 50c at a vendor)")
	linen:Click()
	texts = {}
	for _, fs in ipairs(D.texts) do if fs:IsShown() then texts[#texts + 1] = Plain(fs:GetText()) end end
	all = table.concat(texts, "\n")
	check(all:find("Best at the auction house: 79s 80c", 1, true) and all:find("79s 80c for all, after the cut and lost deposits (12s each)", 1, true)
		and all:find("price 2 h old · sells: 80% · confidence: high", 1, true) and all:find("21s for all", 1, true),
		"its details: both ways, the price's age, how well it sells: " .. all)

	-- Hidden: nothing runs.
	frame:Hide()
	requests, draws = ideas.requests, state.draws
	Changed(list, true)
	Advance(25)
	check(ideas.requests == requests and state.draws == draws and state.old, "closed: no requests, no drawing (only noted)")
	W.Window.Open("ideas")
	check(state.draws == draws + 1 and ideas.requests == requests + 1, "opened again on the ideas: drawn and asked")
	Advance(10.5)
	check(ideas.requests == requests + 2, "while open: asked again every 10 s")
	W.Window.SetTab("bags")
	requests = ideas.requests
	Advance(10.5)
	check(ideas.requests == requests, "on the Bags tab: the ideas aren't asked for (only Ideas and Market show them)")
	W.Window.SetTab("ideas")
	check(ideas.requests == requests + 1, "back on the ideas: asked at once")
	frame:Hide()

	-- The auction house's button.
	if W.Window.ahButton then -- (made on an earlier file's auction house: as on a fresh start)
		W.Window.ahButton:Hide()
		W.Window.ahButton = nil
		W.Window.loader:RegisterEvent("AUCTION_HOUSE_SHOW")
	end
	local ah = CreateFrame("Frame", "AuctionHouseFrame", UIParent)
	Fire("AUCTION_HOUSE_SHOW")
	check(W.Window.ahButton == nil, "not made in the event")
	Step()
	local b = W.Window.ahButton
	check(b and b:GetParent() == ah and b:IsShown() and b:GetText() == "WhyPoor?", "a WhyPoor? button on the auction house")
	b:Click()
	check(frame:IsShown() and state.tab == "market", "it opens the window on Market")
	frame:Hide()
	local sb = W.Window.scanButton
	check(sb and sb:GetParent() == ah and sb:IsShown() and tostring(sb:GetText()):find("Full scan", 1, true), "a Full scan button beside it")
	_G.AuctionHouseFrame = saved.AH
end

---------------------------------------------------------------------------
section("WhyPoor?: item counts, rounded")
do
	local Ct = W.Window.CountText
	check(Ct(7) == "x7" and Ct(1) == nil and Ct(64.143558118497) == "x~64" and Ct(2.46) == "x~2.5",
		"whole counts as they are, worked-out ones rounded, one not said")
	check(Ct(64.143558118497, true) == "~64 an hour" and Ct(0.31, true) == "~0.3 an hour" and Ct(3, true) == "~3 an hour"
		and Ct(0, true) == nil, "an idea's counts an hour: rounded, said an hour, even under one")
end

section("WhyPoor?: nothing in item tooltips, nothing on the bags")
do
	check(W.Bags.Line == nil and W.Bags.Coin == nil and M.db.tooltip == nil and M.db.bagCoins == nil,
		"no tooltip line and no coin in the sorted bags (no settings for them either)")
end

section("WhyPoor?: an item's right-click menu, copying, the auction house's search, shift-click")
do
	local Ia = W.ItemActions
	local menu
	local realMenu = MenuUtil
	MenuUtil = { CreateContextMenu = function(owner, gen)
		menu = { owner = owner, title = nil, buttons = {} }
		local root = {
			CreateTitle = function(_, t) menu.title = t end,
			CreateButton = function(_, t, fn) menu.buttons[#menu.buttons + 1] = { text = t, fn = fn } end,
		}
		gen(owner, root)
	end }
	local function Pick(text)
		for _, b in ipairs(menu and menu.buttons or {}) do if b.text == text then return b.fn end end
	end
	local function Names()
		local t = {}
		for _, b in ipairs(menu.buttons) do t[#t + 1] = b.text end
		return table.concat(t, ", ")
	end
	W.Window.Open("bags")
	local _, state, view, D = W.Window.View()
	local row
	for _, r in ipairs(view.list.rows) do if r:IsShown() and r.entry and r.entry.item == 9301 then row = r end end
	local selWas = state.sel.bags
	row._scripts.OnClick(row, "RightButton")
	check(menu and menu.title == "Bolt of Linen" and Names() == "Copy name, Add to watch list, Big chart, Add to dashboard"
		and state.sel.bags == selWas, "right-click on a row: its item's menu (no AH open: no search), the row not picked: " .. (menu and Names() or "none"))
	Pick("Copy name")()
	local f = Ia.copy
	check(f and f:IsShown() and f.Box:GetText() == "Bolt of Linen" and f.Box:HasFocus() and f.Box._highlighted,
		"Copy name: a box with the name selected, ready for Ctrl+C")
	f.Box:SetText("Bolt of Linenx")
	f.Box._scripts.OnTextChanged(f.Box, true)
	check(f.Box:GetText() == "Bolt of Linen", "typing doesn't change it")
	f.Box._scripts.OnEscapePressed(f.Box)
	check(not f:IsShown(), "Escape closes it")
	-- With the auction house open: Search on the AH.
	local searched, started
	AuctionHouseFrame = CreateFrame("Frame")
	AuctionHouseFrame:Show()
	AuctionHouseFrame.SetSearchText = function(_, t) searched = t return true end
	AuctionHouseFrame.SearchBar = { StartSearch = function() started = true end }
	row._scripts.OnClick(row, "RightButton")
	check(Names():find("Search on the AH", 1, true) ~= nil, "the auction house open: Search on the AH")
	Pick("Search on the AH")()
	check(searched == "Bolt of Linen" and started, "its search box gets the name and searches")
	Pick("Add to watch list")()
	check(W.Stocks.Watched(9301) ~= nil and PRINTED[#PRINTED]:find("is on your watch list", 1, true), "Add to watch list: on it, said")
	row._scripts.OnClick(row, "RightButton")
	check(Names():find("Remove from watch list", 1, true) ~= nil, "watched: Remove from watch list")
	Pick("Remove from watch list")()
	check(W.Stocks.Watched(9301) == nil, "removed")
	-- The details' item rows take right-clicks too.
	row._scripts.OnClick(row, "LeftButton")
	local item
	for _, b in ipairs(D.items) do if b:IsShown() and b.item == 9301 then item = b end end
	menu = nil
	if item then item._scripts.OnClick(item, "RightButton") end
	check(menu and menu.title == "Bolt of Linen", "a details' item row: the same menu")
	-- Shift-click: Blizzard's (a link into the chat, the auction house's search box).
	local handled
	local realHandle = HandleModifiedItemClick
	HandleModifiedItemClick = function(link) handled = link return true end
	STATE.shift = true
	row._scripts.OnClick(row, "LeftButton")
	STATE.shift = false
	HandleModifiedItemClick = realHandle
	check(handled == "item:9301" or (type(handled) == "string" and handled:find("item:9301", 1, true)), "shift-click: Blizzard's link handling")
	-- A shift-clicked item into a WhyPoor? box with the focus.
	local got
	local box = CreateFrame("EditBox")
	Ia.AcceptLinks(box, function(id) got = id end)
	Ia.hooked = false
	local realUtil = ChatFrameUtil
	ChatFrameUtil = { InsertLink = function() return false end }
	Ia.Hook()
	box:Show()
	box:SetFocus()
	ChatFrameUtil.InsertLink("|cffffffff|Hitem:9302::::::::|h[Bound Helm]|h|r")
	check(got == 9302, "a link shift-clicked while a WhyPoor? box has the focus: that box takes the item")
	got = nil
	box:ClearFocus()
	Advance(1)
	ChatFrameUtil.InsertLink("|cffffffff|Hitem:9302::::::::|h[Bound Helm]|h|r")
	check(got == nil, "without the focus: nothing")
	ChatFrameUtil = realUtil
	table.remove(Ia.boxes)
	AuctionHouseFrame:Hide()
	AuctionHouseFrame = nil
	MenuUtil = realMenu
	W.Window.View():Hide()
end

section("WhyPoor?: will it sell (the Market tab's deals)")
do
	local Wn = W.Window
	local today = math.floor(time() / 86400)
	local sold, hist = {}, {}
	W.Prices.SoldSeries = function(item) return {}, sold[item] end
	W.Prices.History = function(item) return hist[item] or {}, nil, false end
	local function Days(item, lows)
		local t = {}
		for i, low in ipairs(lows) do t[i] = { day = today - #lows + i, low = low, qty = 10 } end
		hist[item] = t
	end
	local ITEM = 9305
	prices.data[ITEM] = { low = 1000, qty = 40, value = 1000, seen = time(), days = 8 }
	local function Fresh() prices.rev = prices.rev + 1 return Wn.WillSell(ITEM) end
	check(Fresh().verdict == "unknown" and Wn.SellShort(Fresh()) == nil, "no sales estimate: not known, no words on the row")
	sold[ITEM] = 20
	Days(ITEM, { 1000, 1000, 1010, 990, 1000, 1000, 1000, 1000 })
	local r = Fresh()
	check(r.verdict == "good" and r.supply == 2 and math.abs(r.trend) < 0.05 and Plain(Wn.SellShort(r)) == "sells ~20/day",
		"20 a day, 40 listed: 2 days of supply, steady: sells well")
	sold[ITEM] = 5
	check(Fresh().verdict == "plenty" and Plain(Wn.SellShort(Fresh())) == "plenty listed", "5 a day, 40 listed: 8 days: plenty")
	sold[ITEM] = 0.4
	r = Fresh()
	check(r.verdict == "slow" and Plain(Wn.SellShort(r)) == "slow ~0.4/day", "under one a day: slow")
	sold[ITEM] = 20
	Days(ITEM, { 1400, 1300, 1250, 1200, 1100, 1050, 1000, 1000 })
	r = Fresh()
	check(r.verdict == "plenty" and r.trend < -0.15 and r.days == 7 and Plain(Wn.SellShort(r)) == "falling", "selling, but the price fell 29% in 7 days: falling")
	-- A deal's details: "Will it sell?" with its stock chart; its row says it in a few words.
	local idea = { key = "flip:" .. ITEM, kind = "flip", title = "Buy and resell Gray Ram", sub = "", basis = "prices", confidence = "medium",
		why = {}, how = {}, numbers = {}, warnings = {}, items = { { item = ITEM, n = 1, each = 1000, source = "ah" } }, once = 500 }
	check(Wn.SellItem(idea) == ITEM and Wn.RowItem(idea) == ITEM, "the item it sells, the item a right-click means")
	local de = { key = "disenchant:9302", kind = "disenchant", items = { { item = 9301, n = 2 } } }
	check(Wn.RowItem(de) == 9302 and Wn.SellItem(de) == 9301, "a disenchant: the green to buy (right-click), what it gives (will it sell)")
	W.Window.Open("market")
	local _, _, _, D = W.Window.View()
	D.Begin()
	D.Idea(idea)
	D.End()
	local texts = {}
	for _, fs in ipairs(D.texts) do if fs:IsShown() then texts[#texts + 1] = Plain(fs:GetText()) end end
	local all = table.concat(texts, "\n")
	check(all:find("Will it sell?", 1, true) and all:find("Its price is falling", 1, true) and all:find("Sells ~20 a day (est.), 40 listed: ~2 days of supply", 1, true)
		and all:find("Price down 29% in 7 days", 1, true) and all:find("Price on your auction house", 1, true),
		"its details: the verdict, sales and supply, the week's price, the chart: " .. all)
	W.Prices.SoldSeries, W.Prices.History = nil, nil
	prices.data[ITEM] = nil
	prices.rev = prices.rev + 1
	W.Window.View():Hide()
end

section("WhyPoor?: an idea's items (names coming late, how many a kill, the numbers, the chart)")
do
	local Wn = W.Window
	local LATE = 90601
	ITEMS[LATE] = { name = "Late Shard", quality = 2 }
	MOCK_ITEM_UNCACHED = { [LATE] = true }
	local idea = { key = "grind:1", kind = "grind", title = "Kill Things", sub = "sells {item:" .. LATE .. "} too", basis = "classic",
		confidence = "medium", perHour = 600000, killsPerHour = 96, why = { "{item:" .. LATE .. "} sells steadily" }, how = {}, numbers = {},
		warnings = {}, items = {
			{ item = LATE, n = 76, each = 7211, source = "ah", per = 0.79, unit = "drop" },
			{ item = 2589, n = 144, each = 10, source = "vendor", per = 1.5, unit = "drop" },
		} }
	Wn.Open("ideas")
	local _, _, _, D = Wn.View()
	local function Shown()
		local texts = {}
		for _, fs in ipairs(D.texts) do if fs:IsShown() then texts[#texts + 1] = Plain(fs:GetText()) end end
		for _, b in ipairs(D.items) do if b:IsShown() then texts[#texts + 1] = Plain(b.Text:GetText()) end end
		return table.concat(texts, "\n")
	end
	D.Begin()
	D.Idea(idea)
	D.End()
	local all = Shown()
	check(all:find("#" .. LATE .. " sells steadily", 1, true) and not all:find("{item:", 1, true), "a name the client doesn't have yet: #id for now, got " .. all)
	check(all:find("~76 an hour · 79% a kill", 1, true) and all:find("Linen Cloth ~144 an hour · ~1.5 a kill", 1, true),
		"each item: how many an hour, and a kill (a chance under one)")
	-- The name comes: the window is drawn again with it.
	MOCK_ITEM_UNCACHED = nil
	Wn.state.due = false
	Fire("GET_ITEM_INFO_RECEIVED", LATE, true)
	check(Wn.state.due == true and not Wn.awaited[LATE], "its name came: drawn again on the next frame, no longer awaited")
	D.Begin()
	D.Idea(idea)
	D.End()
	all = Shown()
	check(all:find("Late Shard sells steadily", 1, true) and all:find("Late Shard ~76 an hour", 1, true), "now by name, got " .. all)
	Wn.state.due = false
	Fire("GET_ITEM_INFO_RECEIVED", 2589, true)
	check(Wn.state.due == false, "another item's name coming: nothing drawn")
	-- Hover: the game's tooltip, then this idea's numbers.
	local row
	for _, b in ipairs(D.items) do if b:IsShown() and b.item == LATE then row = b end end
	row._scripts.OnEnter(row)
	local lines = table.concat(TOOLTIP.lines, "\n")
	check(lines:find("In this idea", 1, true) and lines:find("79% a kill", 1, true) and lines:find("About 76 an hour, at 96 kills an hour", 1, true)
		and lines:find("72s 11c each on your auction house, after the cut", 1, true) and lines:find("Brings about 54g 80s an hour", 1, true)
		and lines:find("91% of this idea", 1, true) and lines:find("Click: its price chart", 1, true), "hover: where its share comes from, got " .. lines)
	row._scripts.OnLeave(row)
	-- Click: its price chart.
	local opened
	local realOpen = W.Chart.Open
	W.Chart.Open = function(item) opened = item end
	row._scripts.OnClick(row, "LeftButton")
	W.Chart.Open = realOpen
	check(opened == LATE, "click: the big price chart")
	Wn.View():Hide()
	ITEMS[LATE] = nil
end

section("WhyPoor?: the goal")
do
	local G = W.Goal
	local C = ns.Chronicle
	local char = { daily = {} }
	local session
	local realChar, realSession = C.Char, C.Session
	C.Char = function() return char end
	C.Session = function() return session end
	PLAYER_CLASS, PLAYER_LEVEL, MONEY = "ROGUE", 30, 340000
	XP.current, XP.max = 20000, 47400 -- (level 30's 47,400 to 31, as the classic table)
	G.Forget()
	-- No trainer seen, nothing recorded.
	local g = G.Current()
	check(g and g.key == "riding40" and g.name == "Mount" and g.cost == 1000000 and g.about and g.basis == "estimate"
		and g.have == 340000 and g.rate == nil and g.eta == nil, "the mount: about 100g (guides), no rate yet")
	check(W.Window.GoalLine() == "Mount: 34g of ~100g", "the strip: " .. tostring(W.Window.GoalLine()))
	check(g.bags == W.Bags.Total() and g.bags == 8130, "what the bags would fetch")
	-- A session of 30 minutes: its rate.
	session = { played = 1800, money = 15000, xp = 30000 }
	G.Forget()
	g = G.Current()
	check(g.how == "session" and g.rate == 30000 and g.xp == 60000, "half an hour: the session's 3g per hour")
	-- Days: the last ones with the day before them.
	char.daily = {
		["2026-11-10"] = { played = 7200, gold = 10, xp = 0 },
		["2026-11-11"] = { played = 7200, gold = 20, xp = 60000 },
		["2026-11-12"] = { played = 3600, gold = 30, xp = 30000 },
	}
	G.Forget()
	g = G.Current()
	-- 10.5g at the end of the 10th (the middle of that gold piece), 34g now: 23.5g in 3 h.
	check(g.how == "days" and g.played == 10800 and math.abs(g.rate - 235000 / 3) < 1 and g.xp == 30000,
		"three hours over two days: their net gold per hour and XP per hour")
	-- 66g to go at ~7.8g/h: 8.4 h; 8.4 h x 30,000 XP: 252,766 XP from level 30 (27,400 to go, then 50,800, 54,500, 58,600, 62,800).
	check(math.abs(g.eta - 660000 / (235000 / 3)) < 1e-6 and g.etaLevel == 34, "when, and the level then: " .. tostring(g.etaLevel))
	check(W.Window.GoalLine() == "Mount: 34g of ~100g · ~7g 83s/h · at this rate at level 34", "the strip: " .. tostring(W.Window.GoalLine()))
	-- The table not matching the game: no level.
	XP.max = 47000
	G.Forget()
	g = G.Current()
	check(g.eta and g.etaLevel == nil and W.Window.GoalLine():find("at this rate in 8 h played", 1, true),
		"the XP table doesn't match the game: no level, the time instead")
	XP.max = 47400

	-- A riding trainer: its price, kept.
	SPELL_NAMES[33388], SPELL_NAMES[33391] = "Apprentice Riding", "Journeyman Riding"
	local services = { { "Apprentice Riding", 900000 }, { "Journeyman Riding", 9000000 }, { "Swimming", 10 } }
	GetNumTrainerServices = function() return #services end
	GetTrainerServiceInfo = function(i) return services[i][1], "available" end
	GetTrainerServiceCost = function(i) return services[i][2], false end
	Fire("TRAINER_SHOW")
	check(not (G.Mine().costs[33388]), "the trainer's window: read on the next frame, not in the event")
	Step()
	G.Forget()
	g = G.Current()
	check(g.cost == 900000 and not g.about and g.basis == "forever" and g.seen and W.Window.GoalLine():find("of 90g", 1, true),
		"the trainer's price (its discount in): 90g, the game's")
	-- A mount vendor's.
	MERCHANT = { { 9305, 180000, 1 }, { 9306, 1800000, 1 }, { 2589, 10, 1 } }
	Fire("MERCHANT_SHOW")
	Step()
	G.Forget()
	g = G.Current()
	check(#g.mounts == 1 and g.mounts[1].item == 9305 and g.mounts[1].price == 180000, "the mounts seen at a vendor (the goal's kind)")
	MERCHANT = {}
	-- Enough: says so.
	MONEY = 950000
	G.Forget()
	check(W.Window.GoalLine() == "Mount: 95g of 90g · you have enough", "enough: " .. tostring(W.Window.GoalLine()))
	-- Riding known: the epic mount at 60.
	KNOWN_SPELLS[33388] = true
	G.Forget()
	g = G.Current()
	check(g.key == "riding60" and g.name == "Epic mount" and g.cost == 9000000 and not g.about, "Apprentice Riding known: the epic mount")
	KNOWN_SPELLS[33391] = true
	G.Forget()
	check(G.Current() == nil and G.Why() == "done" and W.Window.GoalLine() == "No money goal: you have your riding", "Journeyman known: none")
	KNOWN_SPELLS[33388], KNOWN_SPELLS[33391] = nil, nil
	PLAYER_CLASS = "PALADIN"
	G.Forget()
	check(G.Current() == nil and G.Why() == "class", "a Paladin: no riding goal (the class quest)")
	PLAYER_CLASS = "ROGUE"
	-- The details.
	G.Forget()
	W.Window.Open("goal")
	local _, _, _, D = W.Window.View()
	local texts = {}
	for _, fs in ipairs(D.texts) do if fs:IsShown() then texts[#texts + 1] = Plain(fs:GetText()) end end
	local all = table.concat(texts, "\n")
	check(all:find("Costs 90g: the riding trainer's price, seen 1 min ago.", 1, true) and all:find("You have 95g", 1, true)
		and all:find("You have enough: off to the riding trainer!", 1, true) and all:find("From Chronicle", 1, true),
		"its details: the cost and where it's from, what you have: " .. all)
	-- Your own goal: the fields under the details, Set and Clear.
	check(D.inputs and D.inputs.Amount:IsShown() and D.inputs.Name:IsShown(), "the details end with the fields for your own goal")
	local function Type(box, text) -- (as a player types: the box's text, then its OnTextChanged as typed input)
		box:SetText(text)
		box._scripts.OnTextChanged(box, true)
	end
	local function SetButton()
		for _, b in ipairs(D.buttons) do if b:IsShown() and Plain(b:GetText()) == "Set" then return b end end
	end
	Type(D.inputs.Amount, "abc")
	SetButton():Click()
	texts = {}
	for _, fs in ipairs(D.texts) do if fs:IsShown() then texts[#texts + 1] = Plain(fs:GetText()) end end
	check(G.Custom() == nil and table.concat(texts, "\n"):find("Type the gold as a number, like 150.", 1, true), "not a number: nothing kept, and it says so")
	Type(D.inputs.Amount, "150g")
	Type(D.inputs.Name, "Swift ram")
	W.Window.Draw() -- (the window redraws while you type: every 10 s, or when money or bags change)
	check(D.inputs.Amount:GetText() == "150g" and D.inputs.Name:GetText() == "Swift ram", "a redraw keeps what's typed")
	local printed = #PRINTED
	SetButton():Click()
	check(#PRINTED > printed and PRINTED[#PRINTED]:find("goal set: Swift ram, 150g", 1, true), "Set: said in chat")
	G.Forget()
	g = G.Current()
	check(g and g.custom and g.name == "Swift ram" and g.cost == 1500000 and g.costBasis == "yours", "Set: your goal, 150g, its name")
	check(W.Window.GoalLine():find("^Swift ram: 95g of 150g") ~= nil, "the strip shows it: " .. tostring(W.Window.GoalLine()))
	texts = {}
	for _, fs in ipairs(D.texts) do if fs:IsShown() then texts[#texts + 1] = Plain(fs:GetText()) end end
	all = table.concat(texts, "\n")
	check(all:find("Your own goal: 150g", 1, true) and all:find("Change your goal", 1, true) and not all:find("riding trainer", 1, true),
		"its details: your own goal, nothing about riding: " .. all)
	local clear
	for _, b in ipairs(D.buttons) do if b:IsShown() and Plain(b:GetText()) == "Clear" then clear = b end end
	check(clear ~= nil, "Clear, now there's one")
	clear:Click()
	G.Forget()
	check(G.Custom() == nil and G.Current().key == "riding40", "cleared: the mount again")
	SlashCmdList.LEFTHYTOOLS_WHYPOOR("goal 2,5 New bags")
	G.Forget()
	check(G.Custom() and G.Custom().cost == 25000 and G.Current().name == "New bags", "/whypoor goal 2,5 New bags: 2g 50s")
	SlashCmdList.LEFTHYTOOLS_WHYPOOR("goal clear")
	G.Forget()
	check(G.Custom() == nil, "/whypoor goal clear")
	-- The bar: in the goal's details under your goal's fields (the line above the Ideas list opens them too).
	local barChanged = 0
	W.Ideas.Bar, W.Ideas.BarChanged = saved.Ideas.Bar, function() barChanged = barChanged + 1 end
	local _, wstate, view = W.Window.View()
	W.Window.Open("ideas")
	check(Plain(view.Head:GetText()):find(" · bar ", 1, true) and view.HeadButton:IsShown(),
		"the line above the Ideas list: the bar, clickable: " .. Plain(view.Head:GetText()))
	view.HeadButton:Click()
	local function Shown()
		local t = {}
		for _, fs in ipairs(D.texts) do if fs:IsShown() then t[#t + 1] = Plain(fs:GetText()) end end
		return table.concat(t, "\n")
	end
	all = Shown()
	check(wstate.goal and all:find("The bar for ideas", 1, true) and all:find("The bar: ", 1, true) and all:find("half an hour's worth", 1, true)
		and D.barInputs.Amount:IsShown() and D.inputs.Amount:IsShown(), "the goal's details, the bar with its field under your goal's: " .. all)
	local function SetBar()
		for _, b in ipairs(D.buttons) do if b:IsShown() and b.onClick == D.SetBar then return b end end
	end
	Type(D.barInputs.Amount, "lots")
	SetBar():Click()
	check(G.OwnBar() == nil and Shown():find("Type the gold as a number, like 1.5.", 1, true), "not a number: nothing kept, said so")
	Type(D.barInputs.Amount, "1,5")
	W.Window.Draw()
	check(D.barInputs.Amount:GetText() == "1,5", "a redraw keeps what's typed")
	printed = #PRINTED
	SetBar():Click()
	all = Shown()
	check(G.OwnBar() == 15000 and barChanged == 1 and PRINTED[#PRINTED]:find("bar set: 1g 50s an hour", 1, true)
		and all:find("The bar: 1g 50s an hour, your own.", 1, true) and D.barInputs.Amount:GetText() == "1.5",
		"Set: your own bar, the ideas worked out again, said: " .. all)
	local auto
	for _, b in ipairs(D.buttons) do if b:IsShown() and Plain(b:GetText()) == "Automatic" then auto = b end end
	check(auto ~= nil, "Automatic, now there's your own")
	auto:Click()
	check(G.OwnBar() == nil and barChanged == 2, "Automatic: back to the automatic bar")
	SlashCmdList.LEFTHYTOOLS_WHYPOOR("bar 2g")
	check(G.OwnBar() == 20000 and barChanged == 3 and wstate.goal, "/whypoor bar 2g: 2g an hour, the goal's details shown")
	SlashCmdList.LEFTHYTOOLS_WHYPOOR("bar auto")
	check(G.OwnBar() == nil, "/whypoor bar auto")
	view.tabs.bags:Click()
	check(not view.HeadButton:IsShown(), "another tab: the line above its list isn't the bar's")
	W.Ideas.Bar, W.Ideas.BarChanged = nil, nil
	-- The price graph: a small line chart (W.Chart's widget) of P.History's days (P.Series stood aside: the fallback).
	local realHistory, realSeries, realSpan = W.Prices.History, W.Prices.Series, W.Prices.SeriesSpan
	W.Prices.Series, W.Prices.SeriesSpan = nil, nil
	local today = math.floor(time() / 86400)
	W.Prices.History = function()
		return { { day = today - 3, low = 1000 }, { day = today - 2, low = 1200 }, { day = today, low = 1100 } }, 1100, false
	end
	D.Begin()
	D.Graph(9301)
	D.End()
	local chart = D.chart
	texts = {}
	for _, fs in ipairs(D.texts) do if fs:IsShown() then texts[#texts + 1] = Plain(fs:GetText()) end end
	all = table.concat(texts, "\n")
	check(D.graph:IsShown() and chart.mini and #chart.points == 3 and chart:Count("line") == 2 and chart:Count("dot") == 3
		and chart:Count("fill") > 0 and all:find("3 days: lowest 10s, highest 12s, usually 11s · steady", 1, true),
		"the graph: a line through each day's price, a dot each, the area under it; what it says: " .. all)
	check(chart:Count("corner") == 2 and Plain(chart.pools.corner.list[1]:GetText()) == "12s" and chart:Count("level") == 1,
		"its lowest and highest price, the usual price as a line")
	chart.plot:Click("LeftButton")
	check(W.Chart.Shown() and W.Chart.View() and select(2, W.Chart.View()).item == 9301, "a click: the big chart")
	W.Chart.View():Hide()
	W.Prices.History = function() return { { day = today, low = 1100 } }, 1100, false end
	D.Begin()
	D.Graph(9301)
	D.End()
	check(not D.graph:IsShown(), "one day: no graph yet, says so")
	W.Prices.Series, W.Prices.SeriesSpan = realSeries, realSpan
	W.Prices.History = realHistory
	W.Window.View():Hide()
	C.Char, C.Session = realChar, realSession
	GetNumTrainerServices, GetTrainerServiceInfo, GetTrainerServiceCost = nil, nil, nil
end

---------------------------------------------------------------------------
section("WhyPoor?: switched off")
do
	local frame = W.Window.View()
	W.Window.Open()
	LT:SetModuleEnabled("whypoor", false)
	Step()
	check(not frame:IsShown() and not _G.LefthyToolsWhyPoorMinimapButton:IsShown(), "off: the window closed, the button gone")
	local mark = #PRINTED
	SlashCmdList.LEFTHYTOOLS_WHYPOOR("")
	check(not frame:IsShown() and #PRINTED > mark, "/whypoor: says it's off")
	LT:SetModuleEnabled("whypoor", true)
	Step()
	check(_G.LefthyToolsWhyPoorMinimapButton:IsShown(), "on again: the button back")
end

---------------------------------------------------------------------------
section("WhyPoor?: German")
do
	-- The German texts of these files: each has its placeholders in the same order (a %d where the code
	-- gives a number), and the module's name isn't translated.
	local de, src = { LOCALE = "deDE", L = {} }, {}
	for _, file in ipairs(SOURCES) do
		if file.name == "Locales/deDE.lua" then
			assert(load(file.src, "@deDE.lua"))("LefthyTools", de)
		elseif file.name:find("^Modules/WhyPoor/") and (file.name:find("WhyPoor.lua", 1, true) or file.name:find("Window.lua", 1, true)
				or file.name:find("Bags.lua", 1, true) or file.name:find("Goal.lua", 1, true)) then
			src[#src + 1] = (("\n" .. file.src):gsub("\n%s*%-%-[^\n]*", "\n")) -- (comments aren't lookups)
		end
	end
	local function Holes(text) local out = {} for h in text:gmatch("%%[%%sd]") do out[#out + 1] = h end return table.concat(out) end
	local keys, bad = 0, {}
	for _, text in ipairs(src) do
		for key in text:gmatch('L%["(.-)"%]') do
			keys = keys + 1
			local german = de.L[key]
			if type(german) ~= "string" or Holes(german) ~= Holes(key) then bad[#bad + 1] = key end
		end
	end
	check(keys > 100 and #bad == 0, "every text has its German with the same placeholders: " .. table.concat(bad, " | "))
	check(de.L["Open WhyPoor?"]:find("WhyPoor?", 1, true) and de.L["Ideas"] == "Ideen" and de.L["Market"] == "Markt",
		"German tabs, the name kept")
end

-- Put back.
W.Prices, W.Ideas = saved.Prices, saved.Ideas
BAGS, MONEY, PLAYER_CLASS, PLAYER_LEVEL = saved.BAGS, saved.MONEY, saved.CLASS, saved.LEVEL
XP.current, XP.max = saved.XP[1], saved.XP[2]
BAG_STACKS["0:1"], BAG_STACKS["0:5"], BOUND[2], QUEST_BAG_ITEMS[9303] = nil, nil, nil, nil
SPELL_NAMES[33388], SPELL_NAMES[33391] = nil, nil
W.Goal.Forget()
