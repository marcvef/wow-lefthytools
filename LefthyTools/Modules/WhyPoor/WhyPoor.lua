local _, ns = ...
local LT = ns.LT
local L = ns.L

-- WhyPoor?: ideas for making money, for this character, now: what's worth doing at its level, class,
-- professions and place, and how much it brings, from your own kills and sales, the auction house's
-- prices and the classic world database. Informational only: it never buys, sells or posts.
-- docs/whypoor.md has the parts and how they fit together.
--
-- Its own saved table (LefthyToolsWhyPoorDB, account-wide; Core/Core.lua stamps its world):
--   prices = { ... }   Prices.lua: auction house prices, per ruleset and faction (no realm), with their history
--   goal = { ... }     Goal.lua: the money goal (the mount), per character
--   ui = { ... }       Chart.lua: the big chart's and the dashboard's place, size and choices (chart,
--                      dashboard = { items, range, ... })
--   watch = { ... }    Stocks.lua: the watch list, item IDs in the order added
--   alerts = { ... }   Alerts.lua: price alerts, per item ({ below, above, move }); alertsFired: what was told
--
-- This file: the module, its settings page, /whypoor and /lefthy whypoor, the minimap button (it joins
-- the combined LefthyTools button by itself, Core/Window.lua's Dock), and the few text helpers the
-- window, the bags and the goal share (W.Money, W.Age).

local M = LT:NewModule("whypoor", {
	title = "WhyPoor?",
	description = L["Ideas for making money with this character: what is worth doing at your level, class, professions and place, and roughly how much it brings, from your own kills, the auction house's prices and the classic world database. Informational only."],
	defaults = {
		minimapButton = true,
		minimapAngle = 120,   -- degrees, 0 = right, counter-clockwise
		sharePrices = true,   -- share auction house prices with friends (Beacon) and use theirs
		autoScan = true,      -- a full scan when the auction house opens, once the game allows one (Prices.lua)
		scanNotes = true,     -- chat lines when an auction house scan starts, finishes or can't start yet (Prices.lua)
		scanWindow = true,    -- a small window with the progress of a whole auction house scan (ScanWindow.lua)
		craftButton = true,   -- a "Margins" button on the profession window (Crafting.lua)
		moveAlerts = true,    -- price alerts: a line in chat when a watched item moved movePct or more in a day (Alerts.lua)
		movePct = 30,
		alertSound = false,   -- a short sound with the alerts' line
		priceTip = true,      -- item tooltips: a trend line, a warning for old prices, Alt: a price chart panel (Tooltip.lua)
		priceTipLine = false, -- the Alt chart as a price line instead of a box per day (Tooltip.lua)
		window = {},          -- shown, left, top, tab (Window.lua)
	},
})

local W = ns.WhyPoor or {}
ns.WhyPoor = W
W.module = M

-- The saved table (nil before the saved variables are loaded).
function W.DB()
	return W.db
end

LT.onLoad[#LT.onLoad + 1] = function()
	LefthyToolsWhyPoorDB = type(LefthyToolsWhyPoorDB) == "table" and LefthyToolsWhyPoorDB or {}
	W.db = LefthyToolsWhyPoorDB
	for _, key in ipairs({ "prices", "goal", "ui", "watch" }) do
		W.db[key] = type(W.db[key]) == "table" and W.db[key] or {}
	end
end

---------------------------------------------------------------------------
-- Shared text: money and ages, short
---------------------------------------------------------------------------

-- Copper in short: "1g 20s", "35s 2c", "8c" (German: k for copper), as Margins writes it; whole gold
-- from 100g on ("120g"), and without a zero part ("34g", "3s"). nil: nil.
function W.Money(copper)
	copper = tonumber(copper)
	if not copper then
		return nil
	end
	local c = math.floor(math.abs(copper) + 0.5)
	local text
	if c >= 1000000 or (c >= 10000 and math.floor(c / 100) % 100 == 0) then
		text = L["%dg"]:format(math.floor(c / 10000))
	elseif c >= 10000 then
		text = L["%dg %ds"]:format(math.floor(c / 10000), math.floor(c / 100) % 100)
	elseif c >= 100 and c % 100 == 0 then
		text = L["%ds"]:format(math.floor(c / 100))
	elseif c >= 100 then
		text = L["%ds %dc"]:format(math.floor(c / 100), c % 100)
	else
		text = L["%dc"]:format(c)
	end
	return copper <= -0.5 and ("-" .. text) or text
end

-- How long ago t was, short: "5 min", "2 h", "3 d" (under a minute: "1 min"). nil: nil.
function W.Age(t)
	t = tonumber(t)
	if not t then
		return nil
	end
	local s = math.max(0, time() - t)
	if s < 5400 then
		return L["%d min"]:format(math.max(1, math.floor(s / 60 + 0.5)))
	elseif s < 172800 then
		return L["%d h"]:format(math.floor(s / 3600 + 0.5))
	end
	return L["%d d"]:format(math.floor(s / 86400 + 0.5))
end

---------------------------------------------------------------------------
-- The minimap button
---------------------------------------------------------------------------

local MINIMAP_ICON = "Interface\\Icons\\INV_Misc_Coin_02"

function W.MinimapEnter(self)
	GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	GameTooltip:SetText("WhyPoor?", 1, 0.82, 0)
	local line = W.Window and W.Window.GoalLine and W.Window.GoalLine()
	if line then
		GameTooltip:AddLine(line, 1, 1, 1, true)
	end
	GameTooltip:AddLine(L["Click: ideas for making money"], 0.8, 0.8, 0.8)
	GameTooltip:AddLine(L["Right-click: your bags"], 0.8, 0.8, 0.8)
	GameTooltip:AddLine(L["Drag: move it along the minimap"], 0.8, 0.8, 0.8)
	GameTooltip:Show()
end

function W.MinimapClick(_, mouseButton)
	if not W.Window then
		return
	end
	if mouseButton == "RightButton" then
		W.Window.Open("bags")
	else
		W.Window.Toggle()
	end
end

-- After switching the module on or off and the setting (on the next frame).
function W.UpdateMinimapButton()
	local show = M.enabled and M.db and M.db.minimapButton and Minimap ~= nil
	if show and not W.minimapButton then
		W.minimapButton = LT.Window.MinimapButton("LefthyToolsWhyPoorMinimapButton", { icon = MINIMAP_ICON, db = M.db,
			angleKey = "minimapAngle", angle = 120, label = "WhyPoor?", onClick = W.MinimapClick, onEnter = W.MinimapEnter })
	end
	if W.minimapButton then
		W.minimapButton:SetShown(show and true or false)
		if show then
			W.minimapButton:Place()
		end
	end
end

---------------------------------------------------------------------------
-- The module's calls
---------------------------------------------------------------------------

-- The parts that care (Window.lua: closed when off; Crafting.lua: the profession window's button).
function W.Changed()
	if W.Window and W.Window.SettingsChanged then
		LT.Guard("WhyPoor.window", W.Window.SettingsChanged)
	end
	if W.Crafting and W.Crafting.SettingsChanged then
		LT.Guard("WhyPoor.crafting", W.Crafting.SettingsChanged)
	end
	if W.Chart and W.Chart.SettingsChanged then
		LT.Guard("WhyPoor.chart", W.Chart.SettingsChanged)
	end
	if W.Tip and W.Tip.SettingsChanged then
		LT.Guard("WhyPoor.tip", W.Tip.SettingsChanged)
	end
	W.UpdateMinimapButton()
end

-- The tooltip was first shipped off by default and saved that false for everyone: once, switch it on for
-- those who never chose (nobody could have yet); after that the player's choice stands.
function M:OnInitialize()
	if self.db and not self.db.priceTipOn then
		self.db.priceTipOn = true
		self.db.priceTip = true
	end
end

function M:OnEnable()
	C_Timer.After(0, W.Changed)
end

function M:OnDisable()
	C_Timer.After(0, W.Changed)
end

function M:OnSettingChanged()
	C_Timer.After(0, W.Changed)
end

function M:BuildOptions(o)
	o:Header(L["Window"])
	o:Button(L["Open WhyPoor?"], L["Open"], function() W.Window.Open() end,
		L["Ideas for making money with this character, your bags' best sales and the auction house's deals, in one window. Also /whypoor."])
	o:Checkbox("minimapButton", L["Minimap button"],
		L["A button on the edge of the minimap: click opens the window, right-click your bags. Drag it to move it."])
	o:Header(L["Crafting"])
	o:Checkbox("craftButton", L["Margins button on the profession window"],
		L["A Margins button on your profession window: what the recipe shown costs and brings in the Crafting tab, and with the auction house open its prices are checked there."])
	o:Header(L["Auction house"])
	o:Checkbox("autoScan", L["Full scan when the auction house opens"],
		L["Opening the auction house reads every listing (a full scan) once the game allows one again: one request, then read a little each frame, so you can search, buy and sell right away. Within the game's 15 minutes nothing is asked; a scan the auction house closed on is read on the next opening. The prices give the Market tab's deals and the ideas' auction house prices. Off: only the buttons on the auction house window and Margins' scan button scan. Your own searches and other addons' full scans count either way."])
	o:Checkbox("scanNotes", L["Tell me about auction house scans"],
		L["A short chat line when an auction house scan starts and when it is done, and when you close the auction house during one (after how many seconds)."])
	o:Checkbox("scanWindow", L["Show the progress of auction house scans"],
		L["A small window at the auction house while a whole scan runs: waiting for the game, how many listings are read, and when it is safe to close the auction house. It also says when a scan ended without keeping anything."])
	o:Header(L["Item tooltips"])
	o:Checkbox("priceTip", L["Price trend in item tooltips"],
		L["Item tooltips get a short auction house trend line and a red warning when the newest price is more than a day old. Holding Alt shows a panel at the side with the price chart of the last 30 days and the listed counts under it. Works for every item with prices, watched or not."])
	o:Checkbox("priceTipLine", L["Price line instead of boxes in the Alt chart"],
		L["The Alt chart in item tooltips shows one box per day (the middle half of the listed items, a tick at the median, whiskers to the lowest and highest price, dots for outliers). Days without that data are a point on the price line. Switch this on for a plain price line instead. The listed counts stay under it either way."])
	o:Header(L["Friends"])
	o:Checkbox("sharePrices", L["Share auction house prices with friends"],
		L["Your auction house prices go to your Beacon friends with LefthyTools, and theirs come to you, marked as theirs. Friends on your auction house also send you their scans of the items on your watch list (and you yours of theirs), so your charts fill in the hours you weren't there. Needs Beacon."])
	o:Header(L["Price alerts"])
	o:CheckboxSlider("moveAlerts", L["Tell me about big moves of watched items"],
		L["After your auction house scans, one line in chat when a watched item's lowest price moved this much or more since the day before (once a day each way). Your own alerts (under or over a price) are set in the Stocks tab's details. Also /whypoor alerts on or off."],
		"movePct", L["Move of at least"], L["How much a watched item's price has to move in a day to be told."], 10, 100, 5,
		function(value) return ("%d%%"):format(value) end)
	o:Checkbox("alertSound", L["A sound with price alerts"],
		L["A short coin sound when the price alerts' line comes."])
end

local function Help()
	M:Print("/whypoor - open or close the window: ideas for making money")
	M:Print("/whypoor ideas | crafting | stocks | bags | market | goal - the window on that page")
	M:Print("/whypoor chart <item link or #id> - the item's price chart")
	M:Print("/whypoor dashboard - your price dashboard: charts of the items you pick")
	M:Print("/whypoor data - how much price data WhyPoor? keeps, per store and per watched item")
	M:Print("/whypoor highlights - the dashboard's highlights: prices skyrocketing or falling, scarce, flooded, cheap")
	M:Print("/whypoor alerts [on | off] - your price alerts (on or off: big moves of watched items)")
	M:Print("/whypoor goal <gold> [name] - your own money goal (/whypoor goal clear: the mount again)")
	M:Print("/whypoor bar <gold> - list only ideas bringing this an hour (/whypoor bar auto: automatic again)")
	M:Print("/whypoor minimap - show or hide the minimap button")
	M:Print("/whypoor settings - WhyPoor?'s settings")
end

local TABS = { ideas = "ideas", bags = "bags", market = "market", goal = "goal", crafting = "crafting", margins = "crafting",
	stocks = "stocks" }

function M:OnSlashCommand(msg)
	local cmd = strtrim(msg or ""):lower()
	if cmd == "settings" or cmd == "options" then
		LT:OpenSettings(self)
	elseif cmd == "help" or cmd == "?" then
		Help()
	elseif cmd == "minimap" then
		LT:SetModuleSetting(self, "minimapButton", not self.db.minimapButton)
		self:Print("minimap button " .. (self.db.minimapButton and "on." or "off."))
	elseif not self.enabled then
		LT.Print("WhyPoor? is switched off (/lefthy enable whypoor).")
	elseif cmd:match("^goal%s+") then
		local rest = strtrim(msg or ""):sub(5):gsub("^%s+", "")
		local gold, name = rest:match("^([%d%.,]+)%s*[gG]?%s*(.*)$")
		gold = gold and tonumber((gold:gsub(",", ".")))
		if rest:lower() == "clear" then
			W.Goal.SetCustom(nil)
			self:Print("your own goal cleared.")
		elseif gold and gold > 0 then
			W.Goal.SetCustom(gold * 10000, name)
			self:Print(("goal: %s, %s."):format(name ~= "" and name or "your goal", W.Money(gold * 10000)))
		else
			Help()
			return
		end
		W.Window.Open("goal")
	elseif cmd == "bar" or cmd:match("^bar%s+") then
		local rest = strtrim(cmd:sub(4))
		local gold = tonumber((rest:gsub(",", "."):gsub("[^%d%.]", "")))
		if rest == "auto" or rest == "clear" then
			W.Goal.SetBar(nil)
			self:Print("the bar is automatic again.")
		elseif gold and gold > 0 then
			W.Goal.SetBar(gold * 10000)
			self:Print(("bar set: %s an hour."):format(W.Money(gold * 10000)))
		elseif rest ~= "" then
			Help()
			return
		end
		if rest ~= "" and W.Ideas and W.Ideas.BarChanged then
			W.Ideas.BarChanged()
		end
		W.Window.Open("bar")
	elseif cmd == "chart" or cmd:match("^chart%s+") then
		local rest = strtrim(strtrim(msg or ""):sub(6))
		local Ch = W.Chart
		local item = Ch and Ch.ParseItem(rest)
		if not item and rest ~= "" then
			local ok, _, link = pcall(C_Item.GetItemInfo, rest)
			item = ok and Ch and Ch.ParseItem(link) or nil
		end
		if item then
			Ch.Open(item)
		else
			self:Print("/whypoor chart <item link or #id> (shift-click an item into the chat box), or a name your game knows.")
		end
	elseif cmd == "data" then
		local u = W.Prices.Usage()
		local function Size(b)
			return b >= 1048576 and ("%.1f MB"):format(b / 1048576) or ("%.0f KB"):format(b / 1024)
		end
		self:Print(("data kept: %s in all (%d auction house%s)"):format(Size(u.total), u.houses, u.houses == 1 and "" or "s"))
		for _, st in ipairs(u.stores) do
			if st.entries > 0 then
				self:Print(("  %s: %d items, %s"):format(st.name, st.entries, Size(st.bytes)))
				if st.name == "items" and (u.itemDays.full + u.itemDays.low) > 0 then
					self:Print(("    last 14 days with box data: %d days, %s; older days (low only, up to 90 days): %d days, %s"):format(
						u.itemDays.full, Size(u.itemDays.fullBytes), u.itemDays.low, Size(u.itemDays.lowBytes)))
				end
			end
		end
		for i, w in ipairs(u.watched) do
			if i > 10 then
				self:Print(("  and %d more with long history"):format(#u.watched - 10))
				break
			end
			self:Print(("  %s: %s"):format(W.Prices.NameOf(w.item) or ("#" .. w.item), Size(w.bytes)))
		end
	elseif cmd == "dashboard" then
		W.Chart.OpenDashboard("charts")
	elseif cmd == "highlights" then
		W.Chart.OpenDashboard("highlights")
	elseif (cmd == "alerts" or cmd:match("^alerts%s")) and W.Alerts then
		W.Alerts.Slash(cmd:sub(7))
	elseif cmd == "" then
		W.Window.Toggle()
	elseif TABS[cmd] then
		W.Window.Open(TABS[cmd])
	else
		Help()
	end
end

SLASH_LEFTHYTOOLS_WHYPOOR1 = "/whypoor"
SlashCmdList.LEFTHYTOOLS_WHYPOOR = function(msg)
	M:OnSlashCommand(msg)
end
