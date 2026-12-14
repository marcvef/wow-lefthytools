local _, ns = ...
local LT = ns.LT
local L = ns.L
local W = ns.WhyPoor or {}
ns.WhyPoor = W

-- A small window at the auction house while a whole scan runs (Prices.lua's P.scan, kind "replicate"): waiting
-- for the game, how many listings are read, then "keeping it"; after it, how it ended (done and safe to close,
-- or nothing kept) for a few seconds. Setting scanWindow.
-- Cost: nothing idle. Prices.lua calls S.Refresh when a scan starts, ends or its driver ticks; the frame is only
-- built then, only shown during a scan and a few seconds after, and its own OnUpdate (a few times a second)
-- runs only while it's shown.

local S = {}
W.ScanWindow = S

local P = W.Prices
local WIDTH, HEIGHT, BAR_W = 260, 66, 238
local LINGER, TICK = 8, 0.25 -- s: how long a result stays; s between the window's own looks

local function Enabled()
	local m = W.module
	return m and m.enabled and type(m.db) == "table" and m.db.scanWindow ~= false
end

local function Build()
	local f = CreateFrame("Frame", "LefthyToolsWhyPoorScanWindow", UIParent)
	f:SetSize(WIDTH, HEIGHT)
	f:SetFrameStrata("HIGH")
	f:SetClampedToScreen(true)
	if LT.Window and LT.Window.Dress then
		LT.Window.Dress(f)
	end
	f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	f.title:SetPoint("TOPLEFT", 11, -8)
	f.title:SetText(L["Auction house scan"])
	f.line = f:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
	f.line:SetPoint("TOPLEFT", 11, -26)
	f.line:SetJustifyH("LEFT")
	f.track = f:CreateTexture(nil, "BACKGROUND")
	f.track:SetPoint("BOTTOMLEFT", 11, 10)
	f.track:SetSize(BAR_W, 8)
	f.track:SetColorTexture(1, 1, 1, 0.1)
	f.fill = f:CreateTexture(nil, "ARTWORK")
	f.fill:SetPoint("BOTTOMLEFT", 11, 10)
	f.fill:SetSize(1, 8)
	f.fill:SetColorTexture(0.35, 0.7, 1, 0.9)
	f.since = 0
	f:SetScript("OnUpdate", function(self, elapsed)
		self.since = self.since + (elapsed or 0)
		if self.since >= TICK then
			self.since = 0
			LT.Guard("W.ScanWindow", S.Refresh)
		end
	end)
	f:Hide()
	return f
end

local function Anchor(f)
	f:ClearAllPoints()
	local ah = _G.AuctionHouseFrame
	if type(ah) == "table" and ah.IsShown and ah:IsShown() then
		f:SetPoint("BOTTOM", ah, "TOP", 0, 4)
	else
		f:SetPoint("TOP", UIParent, "TOP", 0, -120)
	end
end

local function SetBar(f, frac, r, g, b)
	f.fill:SetWidth(math.max(1, math.floor(BAR_W * math.min(1, math.max(0, frac)))))
	f.fill:SetColorTexture(r, g, b, 0.9)
end

-- What the window says now: nil (hidden) or title colour, line, bar fraction and colour.
function S.State(now)
	local st = P.Status()
	if st.running and st.kind == "summary" then
		if st.committing then
			return L["Saving the prices, keep the auction house open."], 1, 0.35, 0.7, 1
		elseif st.paused then
			return L["Paused while you use the auction house: %d items so far."]:format(st.done or 0), 0.3, 0.6, 0.6, 0.6
		elseif st.waiting then
			local wait = math.floor(now - ((P.scan and P.scan.sent) or now))
			return L["Waiting for the game (%d s), keep the auction house open."]:format(math.max(0, wait)), 0, 0.35, 0.7, 1
		end
		local total = st.total or 0
		if total > 0 then
			local frac = math.min(st.done or 0, total) / total
			return L["Reading prices: %d of %d (%d%%). Keep the auction house open."]:format(math.min(st.done or 0, total),
				total, math.floor(frac * 100)), frac, 0.35, 0.7, 1
		end
		return L["Loading prices: %d items so far. Keep the auction house open."]:format(st.done or 0), 0.3, 0.35, 0.7, 1
	elseif st.running and st.kind == "replicate" then
		local scan = P.scan
		if st.committing then
			return L["Saving the scan, keep the auction house open."], 1, 0.35, 0.7, 1
		elseif st.waiting then
			local wait = math.floor(now - ((scan and scan.sent) or now))
			return L["Waiting for the game (%d s), keep the auction house open."]:format(math.max(0, wait)), 0, 0.35, 0.7, 1
		end
		local total = st.total or 0
		local done = math.min(st.done or 0, total)
		local frac = total > 0 and done / total or 0
		return L["Reading listings: %d of %d (%d%%). Keep the auction house open."]:format(done, total,
			math.floor(frac * 100)), frac, 0.35, 0.7, 1
	end
	local e = P.lastEnd
	if e and e.kind == "aborted" and now - e.at <= LINGER then -- (the auction house is closed by then)
		return L["Aborted: the auction house was closed after %d s, nothing was kept."]:format(e.secs or 0), 1, 0.9, 0.5, 0.25
	elseif e and now - e.at <= LINGER and P.ahOpen then
		if e.kind == "done" then
			return L["Done: %d items kept. You can close the auction house."]:format(e.n or 0), 1, 0.3, 0.8, 0.4
		elseif e.kind == "held" then
			return L["No answer from the game, but it holds a list of %d listings: use the Use game's list button."]:format(e.n or 0), 1, 0.9, 0.5, 0.25
		elseif e.kind == "noanswer" then
			return L["No answer from the game, nothing was kept."], 1, 0.9, 0.5, 0.25
		elseif e.kind == "interrupted" then
			return L["Price check stopped because you searched something else, nothing was kept."], 1, 0.9, 0.5, 0.25
		elseif e.kind == "empty" then
			return L["The game's answer was empty, nothing was kept."], 1, 0.9, 0.5, 0.25
		end
	end
	return nil
end

function S.Refresh()
	if not (Enabled() and P and P.running) then
		if S.frame then
			S.frame:Hide()
		end
		return
	end
	local line, frac, r, g, b = S.State(GetTime())
	if not line then
		if S.frame then
			S.frame:Hide()
		end
		return
	end
	local f = S.frame
	if not f then
		f = Build()
		S.frame = f
	end
	if not f:IsShown() then
		Anchor(f)
		f:Show()
	end
	f.line:SetText(line)
	SetBar(f, frac, r, g, b)
end
