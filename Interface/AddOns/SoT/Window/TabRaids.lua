-- Raids: the coming raids with the player's answer (SoT_WebData.raids), and
-- who signed up for the one on now or within a day (SoT_WebData.raid), by
-- role, with the invite button (/sotraid invite, Raid\Invite.lua).

local _, SoT = ...
local Window, Bis = SoT.window, SoT.bis

local Raids = { title = "Raids" }
Window.tabs.raids = Raids

local COMING = 5
local COLUMN = 263
local NAMES = 16 -- names a column shows
local COLUMNS = { { "Tank", "Tanks" }, { "Healer", "Healers" }, { "Damage", "Damage" }, { "other", "Not coming / maybe" } }
local ANSWER = {
	signed = "|cff1eff00signed up|r",
	late = "|cffffd100late|r",
	tentative = "|cffffd100tentative|r",
	bench = "|cff888888bench|r",
	absence = "|cffff4040not coming|r",
}

function Raids:Create(panel)
	local title = Window.Text(panel, "GameFontNormal")
	title:SetPoint("TOPLEFT", 0, 0)
	title:SetText("Coming raids")
	self.coming = {}
	for i = 1, COMING do
		local line = {}
		for j, c in ipairs({ { 0, 130 }, { 134, 340 }, { 480, 110 }, { 596, 450 } }) do
			line[j] = Window.Text(panel, "GameFontHighlight", c[2])
			line[j]:SetPoint("TOPLEFT", c[1], -20 - (i - 1) * 20)
		end
		self.coming[i] = line
	end

	self.raidTitle = Window.Text(panel, "GameFontNormal")
	self.raidTitle:SetPoint("TOPLEFT", 0, -136)
	self.invite = Window.Button(panel, 150, "Invite signups", function()
		SoT.raid.Invite:Run("")
	end)
	self.invite:SetPoint("TOPRIGHT", 0, -130)

	self.columns = {}
	for i, c in ipairs(COLUMNS) do
		local column = { key = c[1], label = c[2], names = {} }
		column.title = Window.Text(panel, "GameFontNormalSmall", COLUMN - 8)
		column.title:SetPoint("TOPLEFT", (i - 1) * COLUMN, -162)
		for j = 1, NAMES + 1 do
			local fs = Window.Text(panel, "GameFontHighlight", COLUMN - 8)
			fs:SetPoint("TOPLEFT", (i - 1) * COLUMN, -164 - j * 18)
			column.names[j] = fs
		end
		self.columns[i] = column
	end
end

function Raids:Open()
	-- Who is online; GUILD_ROSTER_UPDATE refreshes the window.
	if C_GuildInfo and C_GuildInfo.GuildRoster then
		pcall(C_GuildInfo.GuildRoster)
	end
end

local function when(t)
	return type(t) == "number" and date("%a %d.%m. %H:%M", t) or "?"
end

function Raids:RefreshComing()
	local raids = Window.Web("raids")
	local empty = raids and "No raid planned." or "Not from the website yet."
	raids = raids or {}
	for i, line in ipairs(self.coming) do
		local raid = raids[i]
		if raid then
			line[1]:SetText(when(raid.startsAt))
			line[2]:SetText((raid.title or raid.instance or "Raid")
				.. (raid.instance and raid.instance ~= raid.title and ("  |cff888888" .. raid.instance .. "|r") or ""))
			line[3]:SetText((raid.coming or 0) .. " coming")
			line[4]:SetText("You: " .. (raid.answer and (ANSWER[raid.answer] or raid.answer) or "|cffff9919no answer yet|r")
				.. (raid.answer and raid.character and ("  |cff888888" .. raid.character .. "|r") or ""))
		else
			for j, fs in ipairs(line) do
				fs:SetText(i == 1 and j == 2 and empty or "")
			end
		end
	end
end

function Raids:RefreshSignups()
	local raid = SoT.raid.Invite:Raid()
	self.raidTitle:SetText(raid and string.format("Signed up: %s, %s", raid.title or raid.instance or "Raid", when(raid.startsAt))
		or "Signups show here from a day before the raid.")
	local leads = not IsInGroup() or UnitIsGroupLeader("player") or UnitIsGroupAssistant("player")
	self.invite:SetShown(raid ~= nil and leads and true or false)

	local present = raid and SoT.raid.Invite:InGroup() or {}
	local roster = raid and SoT.raid.Invite:Roster() or {}
	local byColumn = { Tank = {}, Healer = {}, Damage = {}, other = {} }
	for _, signup in ipairs(raid and raid.signups or {}) do
		if type(signup.name) == "string" then
			local key = not signup.coming and "other" or (signup.role == "Tank" or signup.role == "Healer") and signup.role or "Damage"
			local name = SoT.raid.CanonicalName(signup.name) or signup.name
			local here = roster[name]
			local state = present[name] and "  |cff1eff00here|r" or here and not here.online and "  |cff888888offline|r" or ""
			if key == "other" then
				state = "  |cff888888" .. (signup.answer or "") .. "|r"
			elseif signup.answer == "late" then
				state = "  |cffffd100late|r" .. state
			end
			table.insert(byColumn[key], Bis.ClassColor(signup.class) .. name .. "|r" .. state)
		end
	end
	for _, column in ipairs(self.columns) do
		local names = byColumn[column.key]
		column.title:SetText(raid and string.format("%s (%d)", column.label, #names) or "")
		for j, fs in ipairs(column.names) do
			fs:SetText(j <= NAMES and names[j] or j > NAMES and #names > NAMES and ("+" .. (#names - NAMES) .. " more") or "")
		end
	end
end

function Raids:Refresh()
	self:RefreshComing()
	self:RefreshSignups()
end
