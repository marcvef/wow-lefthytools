local _, ns = ...
local LT = ns.LT
local C = ns.Chronicle
local M = C.module

-- Mail recipient completion (setting mailNames): typing in the mail's "To" box completes the name of
-- a character Chronicle knows, mine (not the one I play) and my friends', the rest of the name
-- selected so the next key replaces it and Tab or Enter keeps it. The mail needs the full name
-- without a realm (docs/forever-platform.md); C.Characters' names are that.
--
-- Cost: nothing runs idle. The box's OnTextChanged (typed by the player only, never our own
-- SetText nor Beacon's winner fill) looks the typed letters up in a list made when the box gets
-- focus; backspacing never completes.

local box, hooked
local names, lastLen = {}, 0 -- the candidates (mine first, then friends'), the text's length before

local function Collect()
	wipe(names)
	local seen = {}
	for _, ch in ipairs(C.Characters()) do
		local name = ch.name
		if name and name ~= "" and not ch.partial and not ch.current and not seen[name:lower()] then
			seen[name:lower()] = true
			names[#names + 1] = name
		end
	end
end

local function Complete(self, userInput)
	local text = self:GetText() or ""
	local len = #text
	local grew = len > lastLen
	lastLen = len
	if not (userInput and grew and M.enabled and M.db.mailNames) or len == 0 then
		return
	end
	local low = text:lower()
	for _, name in ipairs(names) do
		if #name > len and name:sub(1, len):lower() == low then
			self:SetText(name) -- (the name's own capitals; the typed letters stay unselected)
			lastLen = len -- (the next typed letter replaces the selection: it must count as growing)
			self:SetCursorPosition(len)
			self:HighlightText(len, -1)
			return
		end
	end
end

local function Hook()
	local edit = _G.SendMailNameEditBox
	if hooked or not (edit and edit.HookScript) then
		return
	end
	hooked, box = true, edit
	edit:HookScript("OnTextChanged", function(self, userInput)
		LT.Guard("C.MailNames", Complete, self, userInput)
	end)
	edit:HookScript("OnEditFocusGained", function(self)
		lastLen = #(self:GetText() or "")
		if M.enabled and M.db.mailNames then
			LT.Guard("C.MailNames", Collect)
		end
	end)
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("MAIL_SHOW")
frame:SetScript("OnEvent", function()
	Hook()
end)
Hook()

C.MailNames = { Collect = Collect } -- (for the test)
