-- EP / GP / PR on a player's tooltip (mouseover, target, raid frames):
-- guild members, and anyone else with ledger rows.
--
-- TooltipDataProcessor.AddTooltipPostCall(Enum.TooltipDataType.Unit), else
-- GameTooltip's OnTooltipSetUnit - the way GuildArmory hooks tooltips on
-- Forever (UI/Tooltips.lua). tooltip:GetUnit() -> name, unit.

local _, ns = ...

local function addLines(tooltip)
	if not ns.db or tooltip ~= GameTooltip or not tooltip.GetUnit then
		return
	end
	local _, unit = tooltip:GetUnit()
	if not unit or ns.IsSecret(unit) then
		return
	end
	local isPlayer = UnitIsPlayer(unit)
	if ns.IsSecret(isPlayer) or not isPlayer then
		return
	end
	local name = ns.UnitFullName(unit)
	if not name then
		return
	end
	name = ns.CanonicalName(name)
	local s = ns.Ledger:Standings()[name]
	if not s and not ns.IsGuildMember(name) then
		return
	end
	s = s or { ep = 0, gp = 0, pr = ns.Ledger:PR(0, 0) }
	tooltip:AddDoubleLine("EPGP", string.format("EP %d   GP %d   PR %.2f", s.ep, s.gp, s.pr),
		0.41, 0.8, 0.94, 1, 1, 1)
	tooltip:Show()
end

local hooked = false
if TooltipDataProcessor and TooltipDataProcessor.AddTooltipPostCall and Enum and Enum.TooltipDataType then
	hooked = pcall(TooltipDataProcessor.AddTooltipPostCall, Enum.TooltipDataType.Unit, function(tooltip)
		pcall(addLines, tooltip)
	end)
end
if not hooked then
	pcall(GameTooltip.HookScript, GameTooltip, "OnTooltipSetUnit", function(tooltip)
		pcall(addLines, tooltip)
	end)
end
