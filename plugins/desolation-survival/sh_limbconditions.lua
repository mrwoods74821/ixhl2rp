local PLUGIN = PLUGIN

-- ---------------------------------------------------------------------------
-- limb conditions: status effects applied to specific limbs.
--   frostbite -> while taking freezing damage (cold)
--   burnt     -> from fire damage
--   infected  -> from toxicity damage (ties into the sickness system)
-- stored per limb in character data ("limbConditions"), same channel as
-- limbDamage / limbBleeding / limbBandaged (persists + replicates to owner).
-- each condition is stored as {start = os.time(), severity = N}. the sickness
-- system can read infected limbs via ix.limb.GetInfectedLimbs().
-- ---------------------------------------------------------------------------
ix.limb = ix.limb or {}

-- condition display metadata (shared so the F1 menu can label/color them)
ix.limb.conditions = {
	frostbite = {label = "Frostbite", color = Color(120, 190, 255)},
	burnt = {label = "Burnt", color = Color(255, 140, 60)},
	infected = {label = "Infected", color = Color(150, 220, 90)}
}

-- chance per damage tick that a condition is applied to the hit limb
ix.config.Add("limbFrostbiteChance", 0.15, "Per-tick chance a freezing limb gets frostbite.", nil, {
	data = {min = 0, max = 1, decimals = 2},
	category = "desolation"
})
ix.config.Add("limbBurnChance", 0.35, "Per-hit chance a fire-damaged limb gets burnt.", nil, {
	data = {min = 0, max = 1, decimals = 2},
	category = "desolation"
})
ix.config.Add("limbInfectChance", 0.25, "Per-hit chance a toxicity-damaged limb gets infected.", nil, {
	data = {min = 0, max = 1, decimals = 2},
	category = "desolation"
})

if (SERVER) then
	-- apply a condition to a limb. refreshes the clock if already present.
	function ix.limb.ApplyCondition(client, hitGroup, condition)
		local character = client:GetCharacter()

		if (!character or !ix.limb.names[hitGroup] or !ix.limb.conditions[condition]) then
			return false
		end

		local stored = character:GetData("limbConditions", {})
		local limbs = stored[hitGroup] or {}

		limbs[condition] = {start = os.time()}
		stored[hitGroup] = limbs
		character:SetData("limbConditions", stored)

		hook.Run("PlayerLimbCondition", client, hitGroup, condition)

		return true
	end

	function ix.limb.RemoveCondition(client, hitGroup, condition)
		local character = client:GetCharacter()

		if (!character) then
			return false
		end

		local stored = character:GetData("limbConditions", {})
		local limbs = stored[hitGroup]

		if (!limbs or !limbs[condition]) then
			return false
		end

		limbs[condition] = nil

		if (!next(limbs)) then
			stored[hitGroup] = nil
		end

		character:SetData("limbConditions", stored)

		return true
	end

	function ix.limb.HasCondition(client, hitGroup, condition)
		local character = client:GetCharacter()
		local stored = character and character:GetData("limbConditions", {}) or {}
		local limbs = stored[hitGroup]

		return limbs and limbs[condition] and true or false
	end

	-- all limbs currently infected (for the sickness system)
	function ix.limb.GetInfectedLimbs(client)
		local character = client:GetCharacter()
		local stored = character and character:GetData("limbConditions", {}) or {}
		local infected = {}

		for hitGroup, limbs in pairs(stored) do
			if (limbs.infected) then
				infected[#infected + 1] = hitGroup
			end
		end

		return infected
	end

	-- fire / toxicity damage -> burnt / infected on the hit limb
	hook.Add("EntityTakeDamage", "ixLimbConditions", function(entity, damageInfo)
		if (!IsValid(entity) or !entity:IsPlayer() or !entity:GetCharacter() or !entity:Alive()) then
			return
		end

		if (damageInfo:GetDamage() <= 0 or damageInfo:IsFallDamage()) then
			return
		end

		local hitGroup = entity:LastHitGroup()

		if (!hitGroup or hitGroup == HITGROUP_GENERIC or !ix.limb.names[hitGroup]) then
			hitGroup = HITGROUP_CHEST
		end

		if (damageInfo:IsDamageType(DMG_BURN) or damageInfo:IsDamageType(DMG_SLOWBURN)
			or damageInfo:IsDamageType(DMG_PLASMA)) then
			if (math.Rand(0, 1) < ix.config.Get("limbBurnChance", 0.35)) then
				ix.limb.ApplyCondition(entity, hitGroup, "burnt")
			end
		end

		if (damageInfo:IsDamageType(DMG_RADIATION) or damageInfo:IsDamageType(DMG_POISON)
			or damageInfo:IsDamageType(DMG_ACID) or damageInfo:IsDamageType(DMG_NERVEGAS)
			or damageInfo:IsDamageType(DMG_PARALYZE)) then
			if (math.Rand(0, 1) < ix.config.Get("limbInfectChance", 0.25)) then
				ix.limb.ApplyCondition(entity, hitGroup, "infected")
			end
		end
	end)

	-- death clears all limb conditions (fresh body on respawn)
	hook.Add("PlayerDeath", "ixLimbConditionsClear", function(client)
		local character = client:GetCharacter()

		if (character) then
			character:SetData("limbConditions", {})
		end
	end)
else
	-- client-side read from the replicated character data
	function ix.limb.HasCondition(hitGroup, condition)
		local character = LocalPlayer():GetCharacter()
		local stored = character and character:GetData("limbConditions", {}) or {}
		local limbs = stored[hitGroup]

		return limbs and limbs[condition] and true or false
	end

	-- conditions present on a limb, in display order
	function ix.limb.GetConditions(hitGroup)
		local character = LocalPlayer():GetCharacter()
		local stored = character and character:GetData("limbConditions", {}) or {}
		local limbs = stored[hitGroup] or {}
		local present = {}

		for _, condition in ipairs({"frostbite", "burnt", "infected"}) do
			if (limbs[condition]) then
				present[#present + 1] = condition
			end
		end

		return present
	end
end