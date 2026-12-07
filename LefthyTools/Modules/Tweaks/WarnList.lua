local _, ns = ...
local LT = ns.LT
local L = ns.L
local M = LT:GetModule("tweaks")

-- Misc Tweaks: a warn list of players (setting warnList). The rules: a chat warning
-- only when a listed player joins the group (once per person per group), a note in their tooltip,
-- the list viewable and deletable in a window, never shared with friends, kept per account.
--
-- The list lives in LefthyToolsDB.warnList (account-wide), not in the module's settings: resetting
-- Misc Tweaks' settings wipes those tables, and a list of names isn't a setting. Nothing here is
-- sent anywhere (no Beacon, Chronicle or Echoes data reads it).
-- An entry: { name = "Anna Smith", guid = "Player-1-..." or nil, note = "..." or nil, at = time() }.
-- Matched by GUID or by name (a name typed by hand has no GUID; the first time that player is seen
-- the GUID is kept, so a renamed or transferred character still matches).
--
-- Cost: GROUP_ROSTER_UPDATE is listened to only while the tweak is on; it sets a flag and one timer
-- scans the group (at most 40 hash lookups) a moment later. Hovering a player is two lookups.
-- Nothing runs idle.

local SCAN_DELAY = 1       -- seconds after a roster change (names arrive a bit later than the event)
local RED = "|cffff5050"
local issecret = LT.IsSecret

local index, indexRev, rev = nil, nil, 0 -- guid / lowercased name -> entry, built when the list changed
local warned = {}                       -- entry -> true: already told about in this group
local pending = false
local events = CreateFrame("Frame")
local window

local function List()
	if type(LT.db.warnList) ~= "table" then
		LT.db.warnList = {}
	end
	return LT.db.warnList
end

local function Changed()
	rev = rev + 1
	if ns.WarnList and ns.WarnList.Refresh then
		ns.WarnList.Refresh()
	end
end

local function Index()
	if indexRev == rev and index then
		return index
	end
	index, indexRev = { guid = {}, name = {} }, rev
	for _, entry in ipairs(List()) do
		if entry.guid then
			index.guid[entry.guid] = entry
		end
		if entry.name then
			index.name[entry.name:lower()] = entry
		end
	end
	return index
end

-- The entry for a player seen with this guid and names (any may be nil); learns the guid or the name
-- the entry didn't have. Secret values (names can be secret in restricted moments) never match.
local function Find(guid, full, first)
	local idx = Index()
	if guid and issecret(guid) then
		guid = nil
	end
	local entry = guid and idx.guid[guid]
	if not entry then
		for _, name in ipairs({ full or false, first or false }) do
			if name and not issecret(name) and name ~= "" then
				entry = idx.name[name:lower()]
				if entry then
					break
				end
			end
		end
		if entry and guid and not entry.guid and type(guid) == "string" and guid:find("^Player%-") then
			entry.guid, rev = guid, rev + 1 -- (learned: from now on it matches by guid)
		end
	end
	return entry
end

local function UnitNames(unit)
	return LT.Value(UnitGUID, unit), LT.Value(GetUnitName, unit) or LT.Value(UnitName, unit), LT.Value(UnitName, unit)
end

local function Text(entry)
	return entry.note and entry.note ~= "" and (" (" .. entry.note .. ")") or ""
end

---------------------------------------------------------------------------
-- The warning: a listed player joined the group
---------------------------------------------------------------------------

local function Scan()
	pending = false
	if not M:IsTweakActive("warnList") then
		return
	end
	if not IsInGroup() then
		wipe(warned) -- left the group: the next one starts over
		return
	end
	local raid = IsInRaid()
	for i = 1, raid and 40 or 4 do
		local unit = (raid and "raid" or "party") .. i
		if LT.Value(UnitExists, unit) and not LT.Value(UnitIsUnit, unit, "player") then
			local guid, full, first = UnitNames(unit)
			local entry = Find(guid, full, first)
			if entry and not warned[entry] then
				warned[entry] = true
				M:Print(("%sWarning: %s is on your warn list%s|r"):format(RED, entry.name or full or "?", Text(entry)))
			end
		end
	end
end

local function Request()
	if not pending then
		pending = true
		C_Timer.After(SCAN_DELAY, function() LT.Guard("WarnList", Scan) end)
	end
end

events:SetScript("OnEvent", Request)

function ns.ApplyWarnList(on)
	if on then
		events:RegisterEvent("GROUP_ROSTER_UPDATE")
		Request() -- (already in a group when the tweak comes on or the game loads)
	else
		events:UnregisterAllEvents()
		wipe(warned)
	end
end

---------------------------------------------------------------------------
-- The tooltip note
---------------------------------------------------------------------------

local function OnUnitTooltip(tooltip, info)
	if tooltip ~= GameTooltip or not M:IsTweakActive("warnList") or not List()[1] then
		return
	end
	-- The guid from the data, the names from the unit: a player added by a typed name has no guid yet
	-- and is found by his name (the tooltip does give a guid, so the names must be read anyway).
	local guid, full, first = info and info.guid, nil, nil
	if tooltip.GetUnit then
		local _, unit = tooltip:GetUnit()
		if unit and not issecret(unit) then
			local g
			g, full, first = UnitNames(unit)
			if not guid or issecret(guid) then
				guid = g
			end
		end
	end
	local entry = Find(guid, full, first)
	if entry then
		tooltip:AddLine(RED .. L["On your warn list"] .. "|r" .. Text(entry), 1, 1, 1, true)
	end
end

if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
	TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit, function(tooltip, info)
		LT.Guard("WarnList tooltip", OnUnitTooltip, tooltip, info)
	end)
end

---------------------------------------------------------------------------
-- The list: adding, removing
---------------------------------------------------------------------------

local WarnList = {}
ns.WarnList = WarnList

-- Puts a player on the list (or changes the note of one that's there). Returns the entry, or nil
-- and why not.
function WarnList.Add(name, guid, note)
	name = name and strtrim(name) or ""
	if name == "" then
		return nil, "no name"
	end
	if guid and (issecret(guid) or not guid:find("^Player%-")) then
		guid = nil
	end
	note = note and strtrim(note) or nil
	if note == "" then
		note = nil
	end
	local entry = Find(guid, name, nil)
	if entry then
		entry.name = name
		entry.note = note or entry.note
	else
		entry = { name = name, guid = guid, note = note, at = time() }
		table.insert(List(), entry)
	end
	Changed()
	return entry
end

function WarnList.Remove(entry)
	for i, e in ipairs(List()) do
		if e == entry then
			table.remove(List(), i)
			warned[entry] = nil
			Changed()
			return true
		end
	end
end

function WarnList.RemoveByName(name)
	local entry = Index().name[(name or ""):lower()]
	if entry and WarnList.Remove(entry) then
		return entry
	end
end

-- The target, if it's another player.
function WarnList.AddTarget(note)
	if not LT.Value(UnitExists, "target") or not LT.Value(UnitIsPlayer, "target") or LT.Value(UnitIsUnit, "target", "player") then
		return nil, "target"
	end
	local guid, full = UnitNames("target")
	return WarnList.Add(full, guid, note)
end

-- Everyone in the group but me: { { name, guid }, ... }.
function WarnList.GroupMembers()
	local found = {}
	local raid = IsInRaid()
	for i = 1, raid and 40 or 4 do
		local unit = (raid and "raid" or "party") .. i
		if LT.Value(UnitExists, unit) and not LT.Value(UnitIsUnit, unit, "player") then
			local guid, full = UnitNames(unit)
			if full then
				found[#found + 1] = { name = full, guid = guid }
			end
		end
	end
	return found
end

function WarnList.Entries()
	return List()
end

---------------------------------------------------------------------------
-- The window: everyone on the list, a button to take each one off
---------------------------------------------------------------------------

local ROW, WIDTH, HEIGHT = 24, 520, 430
local rows = {}

local function RowFor(i)
	local row = rows[i]
	if not row then
		row = CreateFrame("Frame", nil, window.Content)
		row:SetSize(window.Content:GetWidth(), ROW)
		row:SetPoint("TOPLEFT", window.Content, "TOPLEFT", 0, -(i - 1) * ROW)
		row.Name = row:CreateFontString(nil, "OVERLAY", "GameFontHighlight")
		row.Name:SetPoint("LEFT", 4, 0)
		row.Name:SetWidth(150)
		row.Name:SetJustifyH("LEFT")
		row.Name:SetWordWrap(false)
		row.Note = row:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
		row.Note:SetPoint("LEFT", 160, 0)
		row.Note:SetWidth(220)
		row.Note:SetJustifyH("LEFT")
		row.Note:SetWordWrap(false)
		row.Remove = CreateFrame("Button", nil, row, "UIPanelButtonTemplate")
		row.Remove:SetSize(80, 20)
		row.Remove:SetPoint("RIGHT", -2, 0)
		row.Remove:SetText(L["Remove"])
		row.Remove:SetScript("OnClick", function(self) WarnList.Remove(self:GetParent().entry) end)
		rows[i] = row
	end
	return row
end

local function Refresh()
	if not (window and window:IsShown()) then
		return
	end
	local list = List()
	for i, entry in ipairs(list) do
		local row = RowFor(i)
		row.entry = entry
		row.Name:SetText(entry.name or "?")
		row.Note:SetText(entry.note or "")
		row:Show()
	end
	for i = #list + 1, #rows do
		rows[i].entry = nil
		rows[i]:Hide()
	end
	window.Content:SetHeight(math.max(#list * ROW, 10))
	window.Empty:SetShown(#list == 0)
	window.shown = list -- (tests)
end
WarnList.Refresh = function() LT.Guard("WarnList window", Refresh) end

local function Build()
	window = LT.Window.Create("LefthyToolsWarnListFrame", L["Warn list"], WIDTH, HEIGHT)
	window.Scroll, window.Content = LT.Window.AddScroll(window)
	window.Empty = window:CreateFontString(nil, "OVERLAY", "GameFontDisable")
	window.Empty:SetPoint("CENTER", window.Inset, "CENTER", 0, 0)
	window.Empty:SetText(L["Nobody is on the list yet."])
	-- A name (and a note) typed in: the row at the top.
	local function AddTyped()
		local entry = WarnList.Add(window.NameBox:GetText(), nil, window.NoteBox:GetText())
		if entry then
			window.NameBox:SetText("")
			window.NoteBox:SetText("")
			window.NameBox:ClearFocus()
			window.NoteBox:ClearFocus()
		end
	end
	local function TypeBox(width, label, point, maxLetters)
		local box = CreateFrame("EditBox", nil, window, "InputBoxTemplate")
		box:SetSize(width, 22)
		box:SetPoint(unpack(point))
		box:SetAutoFocus(false)
		box:SetMaxLetters(maxLetters)
		box:SetScript("OnEnterPressed", AddTyped)
		box:SetScript("OnEscapePressed", box.ClearFocus)
		box.Label = box:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
		box.Label:SetPoint("BOTTOMLEFT", box, "TOPLEFT", -2, 0)
		box.Label:SetText(label)
		return box
	end
	window.NameBox = TypeBox(140, L["Name"], { "TOPLEFT", window.Inset, "TOPLEFT", 14, -22 }, 48)
	window.NoteBox = TypeBox(230, L["Note (optional)"], { "LEFT", window.NameBox, "RIGHT", 10, 0 }, 100)
	window.AddName = CreateFrame("Button", nil, window, "UIPanelButtonTemplate")
	window.AddName:SetSize(80, 22)
	window.AddName:SetPoint("LEFT", window.NoteBox, "RIGHT", 6, 0)
	window.AddName:SetText(L["Add"])
	window.AddName:SetScript("OnClick", AddTyped)
	window.Scroll:ClearAllPoints()
	window.Scroll:SetPoint("TOPLEFT", window.Inset, "TOPLEFT", 8, -34)
	window.Scroll:SetPoint("BOTTOMRIGHT", window.Inset, "BOTTOMRIGHT", -28, 6)
	window.AddTarget = LT.Window.AddButton(window, L["Add target"], function()
		local entry, why = WarnList.AddTarget()
		if not entry then
			M:Print(why == "target" and "Target another player first." or "Couldn't add them.")
		end
	end, { "BOTTOMLEFT", window, "BOTTOMLEFT", 8, 3 })
	window.Group = LT.Window.AddPicker(window, 180, function()
		local entries = {}
		for _, member in ipairs(WarnList.GroupMembers()) do
			entries[#entries + 1] = { member.name, member }
		end
		if #entries == 0 then
			entries[1] = { note = L["Nobody else in your group."] }
		end
		return entries
	end, function(member)
		WarnList.Add(member.name, member.guid)
	end)
	window.Group:SetPoint("BOTTOMLEFT", window, "BOTTOMLEFT", 136, 3)
	window.Group:SetLabel(L["Add from your group"])
	window:HookScript("OnShow", function() LT.Guard("WarnList window", Refresh) end)
end

function WarnList.Show()
	if not window then
		Build()
	end
	window:Show()
end

function WarnList.Toggle()
	if window and window:IsShown() then
		window:Hide()
	else
		WarnList.Show()
	end
end

---------------------------------------------------------------------------
-- The minimap button (setting warnListButton, off by default): a click opens the window
---------------------------------------------------------------------------

local button
local function OnButtonEnter(self)
	GameTooltip:SetOwner(self, "ANCHOR_LEFT")
	GameTooltip:AddLine(L["Warn list"], 1, 1, 1)
	GameTooltip:AddLine(L["Click: open the warn list"], 0.8, 0.8, 0.8)
	GameTooltip:AddLine(L["Right-click: settings"], 0.8, 0.8, 0.8)
	GameTooltip:AddLine(L["Drag: move it along the minimap"], 0.8, 0.8, 0.8)
	GameTooltip:Show()
end

function ns.ApplyWarnListButton()
	local show = M.enabled and M.db.warnListButton and Minimap ~= nil
	if show and not button then
		button = LT.Window.MinimapButton("LefthyToolsWarnListMinimapButton", { icon = "Interface\\Icons\\Ability_Rogue_Sprint",
			db = M.db, angleKey = "warnListButtonAngle", angle = 260, label = L["Warn list"],
			onClick = function(_, mouseButton)
				if mouseButton == "RightButton" then
					LT:OpenSettings(M)
				else
					WarnList.Toggle()
				end
			end, onEnter = OnButtonEnter })
	end
	if button then
		button:SetShown(show)
		if show then
			button:Place()
		end
	end
end

function WarnList.Button()
	return button
end
