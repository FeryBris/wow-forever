-- SoT_EPGPDB.json: what SoT Companion uploads (POST /api/launcher/epgp/sync).
-- Written at logout / reload (SavedVariables are only written then anyway).
-- The website stores rows by id (guild_epgp_entries.external_id), so the
-- whole ledger can be sent every time.
--
-- {
--   format = 1, guild, exportedAt, exportedBy,
--   settings = { baseGp, minEp, decayPercent, bossEp, benchPercent },
--   entries = [ { id, at, character, ep, gp, kind, reason, boss, encounterId, difficulty, itemId, by } ],
--   bossValues = [ { boss, value, by, at } ],
--   itemValues = [ { itemId, value, by, at } ],
-- }

local _, ns = ...

local Export = {}
ns.Export = Export

function Export:Build()
	local settings = ns.Settings()
	local entries = {}
	for _, row in pairs(ns.db.entries) do
		entries[#entries + 1] = {
			id = row.id,
			at = row.t,
			character = row.name,
			ep = row.ep,
			gp = row.gp,
			kind = row.kind,
			reason = row.reason,
			boss = row.boss,
			encounterId = row.encounterID,
			difficulty = row.difficulty,
			itemId = row.itemID,
			by = row.by,
		}
	end
	table.sort(entries, function(a, b)
		return a.id < b.id
	end)
	local bossValues = {}
	for boss, entry in pairs(ns.db.bossValues) do
		bossValues[#bossValues + 1] = { boss = boss, value = entry.value, by = entry.by, at = entry.t }
	end
	local itemValues = {}
	for itemID, entry in pairs(ns.db.itemValues) do
		if not entry.removed then
			itemValues[#itemValues + 1] = { itemId = tonumber(itemID), value = entry.value, by = entry.by, at = entry.t }
		end
	end
	return ns.EncodeJSON({
		format = 1,
		guild = GetGuildInfo("player"),
		exportedAt = GetServerTime(),
		exportedBy = ns.PlayerName(),
		settings = {
			baseGp = settings.baseGP,
			minEp = settings.minEP,
			decayPercent = settings.decayPct,
			bossEp = settings.bossEP,
			benchPercent = settings.benchPct,
		},
		entries = entries,
		bossValues = bossValues,
		itemValues = itemValues,
	})
end

function Export:Save()
	if not ns.db or not IsInGuild() then
		return
	end
	ns.db.json = self:Build()
	ns.db.exportedAt = GetServerTime()
end
