-- /sot raid invite: invites everyone signed up on the website for the raid
-- on now or next. The signups come in SoT_WebData (WebData.lua), which SoT
-- Companion writes from the website (GET /addon-data); the game reads it at
-- login and /reload.
--
-- Who: signed and late. Tentative only with "/sot raid invite all"; bench
-- and absence never. Not already in the group, online in the guild roster.
--
-- APIs (.wow-api-cache/forever, build 71346): C_PartyInfo.InviteUnit (doc;
-- used the same way by Guilded's AutoInvite and GuildOS's CompanionImport),
-- C_PartyInfo.ConvertToRaid (doc, "HasRestrictions" - pcall, else the
-- player converts by hand), UnitIsGroupLeader / UnitIsGroupAssistant /
-- GetNumGroupMembers / IsInRaid / IsInGroup (exist). The name handed to
-- InviteUnit is the guild roster's own (GetGuildRosterInfo), not rebuilt
-- by us - which form Forever wants there isn't measured yet.

local _, SoT = ...
local L = SoT.L
local ns = SoT.raid

local Invite = {}
ns.Invite = Invite

local SPACING = 0.6 -- seconds between invites (Guilded's spacing)
local INVITE = { signed = true, late = true }

function Invite:Raid()
	local data = SoT_WebData
	local raid = type(data) == "table" and data.raid
	if type(raid) ~= "table" or type(raid.signups) ~= "table" then
		return nil
	end
	return raid
end

-- Everyone in our group now (and us), by canonical name.
function Invite:InGroup()
	local present = {}
	local me = ns.UnitFullName("player")
	if me then
		present[ns.CanonicalName(me)] = true
	end
	local raid = IsInRaid()
	for i = 1, GetNumGroupMembers() or 0 do
		local unit = raid and ("raid" .. i) or ("party" .. i)
		local name = ns.UnitFullName(unit)
		if name then
			present[ns.CanonicalName(name)] = true
		end
	end
	return present
end

-- canonical name -> { name = the roster's own spelling, online }
function Invite:Roster()
	local out = {}
	for i = 1, GetNumGuildMembers() or 0 do
		local name, _, _, _, _, _, _, _, online = GetGuildRosterInfo(i)
		if name and not ns.IsSecret(name, online) then
			out[ns.CanonicalName(name)] = { name = name, online = online and true or false }
		end
	end
	return out
end

-- What an invite would do: { invite = {names}, offline, skipped, present }.
function Invite:Plan(all)
	local raid = self:Raid()
	if not raid then
		return nil
	end
	local present, roster = self:InGroup(), self:Roster()
	local plan = { invite = {}, offline = {}, skipped = {}, present = 0, raid = raid }
	local seen = {}
	for _, signup in ipairs(raid.signups) do
		local name = type(signup.name) == "string" and ns.CanonicalName(signup.name)
		if name and not seen[name] then
			seen[name] = true
			local answer = signup.answer or "signed"
			if not (INVITE[answer] or (all and answer == "tentative")) then
				plan.skipped[#plan.skipped + 1] = name .. " (" .. answer .. ")"
			elseif present[name] then
				plan.present = plan.present + 1
			elseif roster[name] and not roster[name].online then
				plan.offline[#plan.offline + 1] = name
			else
				-- Not in the guild roster: the website's spelling.
				plan.invite[#plan.invite + 1] = roster[name] and roster[name].name or name
			end
		end
	end
	return plan
end

local function convertToRaid()
	if IsInGroup() and not IsInRaid() and UnitIsGroupLeader("player") then
		local ok = C_PartyInfo and C_PartyInfo.ConvertToRaid and pcall(C_PartyInfo.ConvertToRaid)
		if not ok then
			ns.Print(L("convert the group to a raid by hand (right-click your portrait) - more invites are coming."))
		end
	end
end

local converter = CreateFrame("Frame")
converter:SetScript("OnEvent", function(self)
	-- The first one joined: a party, so more than 4 invites need a raid.
	if IsInGroup() then
		self:UnregisterEvent("GROUP_ROSTER_UPDATE")
		convertToRaid()
	end
end)

local function invite(name)
	if C_PartyInfo and C_PartyInfo.InviteUnit then
		return pcall(C_PartyInfo.InviteUnit, name)
	elseif InviteUnit then
		return pcall(InviteUnit, name)
	end
	return false
end

local function when(t)
	return t and SoT.Date("%a %H:%M", t) or "?"
end

-- /sot raid invite [all|list]
function Invite:Run(arg)
	local all, listOnly = arg == "all", arg == "list"
	local plan = self:Plan(all)
	if not plan then
		ns.Print(L("no raid signups yet. SoT Companion brings them from the website (a raid within a day); then /reload."))
		return
	end
	local raid = plan.raid
	ns.Print(L("%s %s: %d to invite, %d already here."), tostring(raid.title or raid.instance or "Raid"),
		when(raid.startsAt), #plan.invite, plan.present)
	if #plan.offline > 0 then
		print(L("  offline: ") .. table.concat(plan.offline, ", "))
	end
	if #plan.skipped > 0 then
		print(L("  not invited: ") .. table.concat(plan.skipped, ", ") .. (all and "" or L(" (/sot raid invite all adds tentative)")))
	end
	if type(raid.unknown) == "table" and #raid.unknown > 0 then
		print(L("  signed up without a character on the website: ") .. table.concat(raid.unknown, ", "))
	end
	if listOnly or #plan.invite == 0 then
		if not listOnly then
			ns.Print(L("nobody left to invite."))
		end
		return
	end
	if InCombatLockdown() then
		ns.Print(L("not in combat."))
		return
	end
	if IsInGroup() and not (UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")) then
		ns.Print(L("only the leader or an assistant can invite."))
		return
	end
	print(L("  inviting: ") .. table.concat(plan.invite, ", "))
	if IsInGroup() then
		if #plan.invite + GetNumGroupMembers() > 5 then
			convertToRaid()
		end
	elseif #plan.invite > 4 then
		converter:RegisterEvent("GROUP_ROSTER_UPDATE")
	end
	local failed = {}
	for i, name in ipairs(plan.invite) do
		C_Timer.After((i - 1) * SPACING, function()
			if not invite(name) then
				failed[#failed + 1] = name
			end
			if i == #plan.invite and #failed > 0 then
				ns.Print(L("the game didn't invite: %s - invite them by hand."), table.concat(failed, ", "))
			end
		end)
	end
end
