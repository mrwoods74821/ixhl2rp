-- faction selection helpers. the selection UI itself lives in
-- cl_charcreate.lua as the first creation stage, styled and laid out exactly
-- like the other stages; only the shared data helpers live here.

ix.factionSelect = ix.factionSelect or {}

-- factions the local player may create in, ascending faction index order
function ix.factionSelect.GetSelectableFactions()
	local list = {}

	for _, v in SortedPairs(ix.faction.indices) do
		if (ix.faction.HasWhitelist(v.index)) then
			list[#list + 1] = v
		end
	end

	return list
end

-- everything the faction stage shows, ascending faction index order: the
-- arts of every faction that has an art file, whitelisted or not. factions
-- without art never appear on the stage, even when whitelisted
function ix.factionSelect.GetDisplayFactions()
	local list = {}

	for _, v in SortedPairs(ix.faction.indices) do
		if (ix.factionSelect.FindFactionImage(v.uniqueID)) then
			list[#list + 1] = v
		end
	end

	return list
end

-- faction uniqueIDs look like "1_citizen" / "7_creature"; the image is the
-- stem after the numeric prefix, matched exactly against the png filenames
-- so "citizens" never matches citizen.png and citizen2.png never steals it
function ix.factionSelect.FindFactionImage(uniqueID)
	if (!isstring(uniqueID)) then
		return nil
	end

	local stem = uniqueID:lower():match("^%d+_(.+)$") or uniqueID:lower()

	for _, fileName in ipairs(file.Find("materials/vectorerror/factions/*.png", "GAME")) do
		if (fileName:sub(1, -5):lower() == stem) then
			-- .png extension is mandatory for Material() to load an image
			return "vectorerror/factions/" .. stem .. ".png"
		end
	end

	return nil
end
