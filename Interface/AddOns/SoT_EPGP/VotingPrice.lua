-- A "GP" button in RCLootCouncil's voting frame, left of Disenchant: shows
-- what the item on screen costs (its own price or the formula), and lets an
-- officer set or remove its price right there.
--
-- RCVotingFrame:Update / GetCurrentSession / GetLootTable and the frame's
-- disenchant button: RCLootCouncil 3.26.1 source (Modules/VotingFrame).

local _, ns = ...
local L = _G.SoT.L

local VotingPrice = {}
ns.VotingPrice = VotingPrice

local function rc()
	return LibStub("AceAddon-3.0"):GetAddon("RCLootCouncil", true)
end

local function voting()
	local addon = rc()
	return addon and addon:GetModule("RCVotingFrame", true)
end

-- The item of the session on screen.
function VotingPrice:CurrentItem()
	local module = voting()
	if not module then
		return nil
	end
	local session = module:GetCurrentSession()
	local lootTable = module:GetLootTable()
	local entry = session and lootTable and lootTable[session]
	return entry and entry.link or nil
end

local function priceText(link)
	local gp, source = ns.Pricing:ItemGP(link)
	if not gp then
		return "GP: ?", L("No price: the item has no slot. Set one, or charge GP by hand.")
	end
	if source == "price" then
		return "GP: " .. gp .. "*", L("Own price (* - set by an officer). Formula: ") .. tostring(ns.Pricing:FormulaGP(link) or "-")
	end
	return "GP: " .. gp, L("Formula price. Click to give the item its own price.")
end

-- The editor: a small panel under the button, inside the voting frame.
function VotingPrice:Editor(parent)
	if self.editor then
		return self.editor
	end
	local f = CreateFrame("Frame", nil, parent, "BackdropTemplate")
	f:SetSize(260, 92)
	f:SetFrameStrata("DIALOG")
	f:SetBackdrop({
		bgFile = "Interface\\ChatFrame\\ChatFrameBackground",
		edgeFile = "Interface\\Tooltips\\UI-Tooltip-Border",
		edgeSize = 12,
		insets = { left = 3, right = 3, top = 3, bottom = 3 },
	})
	f:SetBackdropColor(0, 0, 0, 0.95)
	f:EnableMouse(true)
	f:Hide()

	f.title = f:CreateFontString(nil, "OVERLAY", "GameFontNormal")
	f.title:SetPoint("TOPLEFT", 10, -10)
	f.title:SetPoint("TOPRIGHT", -10, -10)
	f.title:SetJustifyH("LEFT")
	f.title:SetWordWrap(false)

	local edit = CreateFrame("EditBox", nil, f, "InputBoxTemplate")
	edit:SetSize(70, 20)
	edit:SetPoint("TOPLEFT", 16, -32)
	edit:SetAutoFocus(true)
	edit:SetNumeric(true)
	edit:SetMaxLetters(5)
	edit:SetScript("OnEscapePressed", function()
		f:Hide()
	end)
	f.edit = edit

	f.formula = f:CreateFontString(nil, "OVERLAY", "GameFontDisableSmall")
	f.formula:SetPoint("LEFT", edit, "RIGHT", 10, 0)

	-- Plain game buttons: RCLootCouncil's CreateButton needs a named parent.
	local function button(text, width)
		local b = CreateFrame("Button", nil, f, "UIPanelButtonTemplate")
		b:SetSize(width, 22)
		b:SetText(text)
		return b
	end
	local save = button(SAVE or "Save", 70)
	save:SetPoint("BOTTOMLEFT", 10, 10)
	local clear = button(L("Formula"), 80)
	clear:SetPoint("LEFT", save, "RIGHT", 6, 0)
	local cancel = button(CANCEL or "Cancel", 70)
	cancel:SetPoint("LEFT", clear, "RIGHT", 6, 0)

	local function apply()
		local gp = tonumber(edit:GetText())
		if f.itemID and gp then
			ns.Pricing:SetItemGP(f.itemID, gp)
			ns.Print(L("%s costs %d GP."), f.link or f.itemID, gp)
		end
		f:Hide()
	end
	save:SetScript("OnClick", apply)
	edit:SetScript("OnEnterPressed", apply)
	clear:SetScript("OnClick", function()
		if f.itemID then
			ns.Pricing:ClearItemGP(f.itemID)
			ns.Print(L("%s uses the formula again."), f.link or f.itemID)
		end
		f:Hide()
	end)
	cancel:SetScript("OnClick", function()
		f:Hide()
	end)

	self.editor = f
	return f
end

function VotingPrice:OpenEditor(button)
	local link = self:CurrentItem()
	local itemID = ns.ItemIdFromLink(link)
	if not itemID then
		return
	end
	local f = self:Editor(button:GetParent())
	f.itemID, f.link = itemID, link
	f:ClearAllPoints()
	f:SetPoint("TOPRIGHT", button, "BOTTOMRIGHT", 0, -4)
	f.title:SetText(link)
	local gp, source = ns.Pricing:ItemGP(link)
	f.edit:SetText(gp and tostring(gp) or "")
	f.edit:HighlightText()
	local formula = ns.Pricing:FormulaGP(link)
	f.formula:SetText((formula and (L("formula ") .. formula) or L("no formula")) .. (source == "price" and L(", own price set") or ""))
	_G.SoT.Fonts(f)
	f:Show()
	f.edit:SetFocus()
end

function VotingPrice:Button(frame)
	if self.button then
		return self.button
	end
	local addon = rc()
	local b = addon:CreateButton("GP", frame.content)
	b:SetPoint("RIGHT", frame.disenchant, "LEFT", -10, 0)
	b:SetScript("OnClick", function(button)
		if ns.IsOfficer() then
			VotingPrice:OpenEditor(button)
		end
	end)
	b:SetScript("OnEnter", function()
		local _, tip = priceText(VotingPrice:CurrentItem())
		addon:CreateTooltip(tip, ns.IsOfficer() and "" or L("Officers can change it."))
		_G.SoT.TipFonts(GameTooltip)
	end)
	b:SetScript("OnLeave", function()
		addon:HideTooltip()
	end)
	self.button = b
	return b
end

function VotingPrice:Refresh()
	local module = voting()
	local frame = module and module.frame
	if not frame or not frame.disenchant then
		return
	end
	local b = self:Button(frame)
	local link = self:CurrentItem()
	if not link then
		b:Hide()
		ns.Wants:Refresh()
		return
	end
	b:SetText((priceText(link)))
	b:Show()
	if self.editor and self.editor:IsShown() and self.editor.link ~= link then
		self.editor:Hide()
	end
	ns.Wants:Refresh()
end

function VotingPrice:Init()
	local module = voting()
	if not module then
		return
	end
	hooksecurefunc(module, "Update", function()
		VotingPrice:Refresh()
	end)
	LibStub("AceEvent-3.0"):Embed(self)
	self:RegisterMessage("RCSessionChangedPost", function()
		VotingPrice:Refresh()
	end)
	ns.OnChange(function()
		VotingPrice:Refresh()
	end)
end
