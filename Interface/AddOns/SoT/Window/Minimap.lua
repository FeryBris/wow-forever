-- The minimap icon: left-click the members' window, right-click the
-- council's (with SoT_EPGP) or the settings. Dragged around the minimap.
--
-- LibDBIcon-1.0 and LibDataBroker-1.1 (embedded in Libs\, DBM's copies).
-- SoTDB.minimap = { hide, minimapPos } is LibDBIcon's own table. Hidden in
-- the window's Settings tab or with /sot minimap.

local _, SoT = ...
local L = SoT.L

local Icon = {}
SoT.minimap = Icon

local NAME = "SoT"

local function lib()
	return LibStub and LibStub("LibDBIcon-1.0", true)
end

function Icon:Shown()
	return not (SoTDB.minimap and SoTDB.minimap.hide)
end

function Icon:SetShown(on)
	SoTDB.minimap = SoTDB.minimap or {}
	SoTDB.minimap.hide = not on
	local dbicon = lib()
	if dbicon and dbicon:IsRegistered(NAME) then
		if on then
			dbicon:Show(NAME)
		else
			dbicon:Hide(NAME)
		end
	end
end

local function onClick(_, button)
	if button ~= "RightButton" then
		SoT.window:Toggle()
	elseif SoT.OpenWindow then
		SoT.OpenWindow()
	else
		SoT.window:Toggle("settings")
	end
end

local function onTooltip(tooltip)
	tooltip:AddLine("Stalkers of Time")
	tooltip:AddLine("Click: your character, BiS lists, raids", 1, 1, 1)
	tooltip:AddLine("Right-click: " .. (SoT.OpenWindow and "EPGP and raids (council)" or "settings"), 1, 1, 1)
end

function Icon:Create()
	local broker, dbicon = LibStub and LibStub("LibDataBroker-1.1", true), lib()
	if not broker or not dbicon or dbicon:IsRegistered(NAME) then
		return
	end
	local object = broker:NewDataObject(NAME, {
		type = "launcher",
		text = NAME,
		icon = "Interface\\AddOns\\SoT\\Media\\Logo",
		OnClick = onClick,
		OnTooltipShow = onTooltip,
	})
	if object then
		SoTDB.minimap = SoTDB.minimap or {}
		dbicon:Register(NAME, object, SoTDB.minimap)
	end
end

local frame = CreateFrame("Frame")
frame:RegisterEvent("PLAYER_LOGIN") -- SoTDB is loaded by then
frame:SetScript("OnEvent", function()
	frame:UnregisterEvent("PLAYER_LOGIN")
	Icon:Create()
end)

SoT.commands.minimap = function()
	Icon:SetShown(not Icon:Shown())
	SoT.Print(L("minimap icon: ") .. (Icon:Shown() and L("shown") or L("hidden, /sot minimap brings it back")))
end
