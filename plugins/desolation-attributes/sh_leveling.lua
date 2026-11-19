-- desolation attribute leveling: shared core.
-- attributes level from 0..maxAttributes (schema cap, default 60) through
-- use. each level costs progressively more XP, so higher levels take longer.
-- XP is stored per-character (persisted via character data); levels are the
-- helix attribute value itself, so every existing attribute consumer keeps
-- working. level-ups are networked to the owning client for the notification.

ix.attrLevel = ix.attrLevel or {}

-- attributes that can level through use, and their icon material name
ix.attrLevel.list = {
	stm = {name = "Stamina", icon = "stamina"},
	str = {name = "Strength", icon = "strength"},
	["end"] = {name = "Endurance", icon = "endurance"}
}

-- XP required to advance FROM the given level to the next. grows with level
-- so each successive level takes longer than the last.
function ix.attrLevel.RequiredXP(level)
	local base = ix.config.Get("attrLevelBaseXP", 100)
	local growth = ix.config.Get("attrLevelGrowth", 1.15)

	return math.floor(base * (growth ^ level))
end

function ix.attrLevel.MaxLevel()
	return ix.config.Get("maxAttributes", 60)
end

-- current XP toward the next level for a character's attribute
function ix.attrLevel.GetXP(character, key)
	local xp = character:GetData("attrXP", {})

	return xp[key] or 0
end

if (SERVER) then
	util.AddNetworkString("ixAttrLevelUp")

	-- grant XP to an attribute; handles multi-level-ups and notifies the client
	function ix.attrLevel.AddXP(character, key, amount)
		if (!ix.attrLevel.list[key] or amount <= 0) then
			return
		end

		local maxLevel = ix.attrLevel.MaxLevel()
		local level = character:GetAttribute(key, 0)

		if (level >= maxLevel) then
			return
		end

		local xpTable = character:GetData("attrXP", {})
		local xp = (xpTable[key] or 0) + amount
		local levelsGained = 0

		while (level < maxLevel) do
			local required = ix.attrLevel.RequiredXP(level)

			if (xp < required) then
				break
			end

			xp = xp - required
			level = level + 1
			levelsGained = levelsGained + 1
		end

		-- cap XP at the current level's requirement once maxed
		if (level >= maxLevel) then
			xp = 0
		end

		xpTable[key] = xp
		character:SetData("attrXP", xpTable)

		if (levelsGained > 0) then
			character:SetAttrib(key, level)

			local client = character:GetPlayer()

			if (IsValid(client)) then
				net.Start("ixAttrLevelUp")
					net.WriteString(key)
					net.WriteUInt(level, 8)
				net.Send(client)
			end

			hook.Run("CharacterAttributeLevelUp", client, character, key, level)
		end
	end
end