local PLUGIN = PLUGIN

-- ---------------------------------------------------------------------------
-- bleeding: limb wounds that drain health over time until they clot on
-- their own or are stopped with a bandage.
--   bullets        -> always bleed
--   slash / stab   -> always bleed
--   club / blunt   -> chance to bleed, higher when your health is lower
--   fall damage    -> never bleeds
-- damage per second ramps up the longer a wound bleeds. stored per limb in
-- character data (persists + replicates to the owning client, same channel
-- as limbDamage).
-- ---------------------------------------------------------------------------
ix.config.Add("bleedingSystem", true, "Whether or not wounds can cause bleeding.", nil, {
	category = "desolation"
})

ix.limb = ix.limb or {}

-- intensity: base drain scale. duration: seconds until the wound clots.
ix.limb.bleedTypes = {
	bullet = {intensity = 2, duration = 90},
	slash = {intensity = 1.5, duration = 75},
	club = {intensity = 1, duration = 45}
}

-- bleed drain weight per limb: extremities bleed less dangerously than the
-- core. head is the worst, chest/stomach middling, arms and legs least.
ix.limb.bleedWeights = {
	[HITGROUP_HEAD] = 1.5,
	[HITGROUP_CHEST] = 1.0,
	[HITGROUP_STOMACH] = 0.9,
	[HITGROUP_LEFTARM] = 0.5,
	[HITGROUP_RIGHTARM] = 0.5,
	[HITGROUP_LEFTLEG] = 0.55,
	[HITGROUP_RIGHTLEG] = 0.55
}

if (SERVER) then
	-- start (or worsen) bleeding on a limb. re-hits refresh the clock and
	-- keep the strongest intensity.
	function ix.limb.StartBleeding(client, hitGroup, bleedType)
		if (!ix.config.Get("bleedingSystem", true)) then
			return
		end

		local character = client:GetCharacter()
		local info = ix.limb.bleedTypes[bleedType]

		if (!character or !info or !ix.limb.names[hitGroup]) then
			return
		end

		local stored = character:GetData("limbBleeding", {})
		local existing = stored[hitGroup]

		stored[hitGroup] = {
			start = os.time(),
			intensity = math.max(info.intensity, existing and existing.intensity or 0),
			duration = info.duration
		}

		character:SetData("limbBleeding", stored)

		hook.Run("PlayerLimbStartBleeding", client, hitGroup, bleedType)
	end

	-- bandages are the only way to stop bleeding early
	function ix.limb.StopBleeding(client)
		local character = client:GetCharacter()

		if (character and next(character:GetData("limbBleeding", {}))) then
			character:SetData("limbBleeding", {})

			hook.Run("PlayerLimbStopBleeding", client)
		end
	end

	function ix.limb.IsBleeding(client, hitGroup)
		local character = client:GetCharacter()
		local stored = character and character:GetData("limbBleeding", {}) or {}

		if (hitGroup) then
			return stored[hitGroup] and true or false
		end

		return next(stored) and true or false
	end

	-- damage classification -> bleeding. runs alongside the limb damage
	-- hook; fall damage is excluded outright.
	hook.Add("EntityTakeDamage", "ixLimbBleeding", function(entity, damageInfo)
		if (!IsValid(entity) or !entity:IsPlayer() or !ix.config.Get("bleedingSystem", true)) then
			return
		end

		if (!entity:GetCharacter() or !entity:Alive() or damageInfo:GetDamage() <= 0) then
			return
		end

		if (damageInfo:IsFallDamage()) then
			return
		end

		local bleedType

		if (damageInfo:IsBulletDamage()) then
			bleedType = "bullet"
		elseif (damageInfo:IsDamageType(DMG_SLASH)) then
			bleedType = "slash"
		elseif (damageInfo:IsDamageType(DMG_CLUB)) then
			-- blunt trauma sometimes opens a wound; the weaker you are,
			-- the more likely it bleeds (15% at full health -> 75% at near-death)
			local healthFraction = math.Clamp(entity:Health() / entity:GetMaxHealth(), 0, 1)
			local chance = 0.15 + 0.6 * (1 - healthFraction)

			if (math.random() < chance) then
				bleedType = "club"
			end
		end

		if (!bleedType) then
			return
		end

		local hitGroup = entity:LastHitGroup()

		if (!hitGroup or hitGroup == HITGROUP_GENERIC or !ix.limb.names[hitGroup]) then
			hitGroup = HITGROUP_CHEST
		end

		ix.limb.StartBleeding(entity, hitGroup, bleedType)
	end)

	-- bleed tick: drain health each second, ramping up over the wound's
	-- lifetime; wounds clot on their own when their duration expires.
	timer.Create("ixLimbBleedTick", 1, 0, function()
		if (!ix.config.Get("bleedingSystem", true)) then
			return
		end

		local now = os.time()

		for _, client in ipairs(player.GetAll()) do
			local character = client:GetCharacter()

			if (!character or !client:Alive()) then
				continue
			end

			local stored = character:GetData("limbBleeding", {})

			if (!next(stored)) then
				continue
			end

			local totalDamage = 0
			local bChanged = false

			for hitGroup, wound in pairs(stored) do
				local elapsed = math.max(now - (wound.start or now), 0)

				if (elapsed >= wound.duration) then
					stored[hitGroup] = nil
					bChanged = true
				else
					-- drain ramps from 50% to 150% of intensity over the
					-- wound's lifetime, scaled by how dangerous this limb is
					-- to bleed from (head worst, extremities least)
					local progress = elapsed / wound.duration
					local weight = ix.limb.bleedWeights[hitGroup] or 1.0
					totalDamage = totalDamage + wound.intensity * (0.5 + progress) * weight
				end
			end

			if (bChanged) then
				character:SetData("limbBleeding", stored)
			end

			if (totalDamage > 0) then
				local damageInfo = DamageInfo()
				damageInfo:SetDamage(totalDamage)
				damageInfo:SetDamageType(DMG_GENERIC)
				damageInfo:SetAttacker(client)
				damageInfo:SetInflictor(client)

				client:TakeDamageInfo(damageInfo)
			end
		end
	end)

	-- death clears all bleeding (fresh body on respawn)
	hook.Add("PlayerDeath", "ixLimbBleedingClear", function(client)
		local character = client:GetCharacter()

		if (character) then
			character:SetData("limbBleeding", {})
		end
	end)
else
	-- client-side read from the replicated character data
	function ix.limb.IsBleeding(hitGroup)
		local character = LocalPlayer():GetCharacter()
		local stored = character and character:GetData("limbBleeding", {}) or {}

		if (hitGroup) then
			return stored[hitGroup] and true or false
		end

		return next(stored) and true or false
	end

	-- bleeding alert icon: shows (with the appear-wiggle) whenever any limb
	-- is bleeding and stays up until the bleeding stops. registered into
	-- the survival alert registry so the bar manager picks it up.
	ix.survival = ix.survival or {}
	ix.survival.alerts = ix.survival.alerts or {}

	local def = {
		material = Material("vectorerror/icons/bleeding.png", "smooth"),
		thresholds = {0.5},
		order = 4,
		persistent = true,
		GetValue = function()
			if (!ix.config.Get("bleedingSystem", true)) then
				return false
			end

			return ix.limb.IsBleeding() and 0 or false
		end
	}

	ix.survival.alerts["bleeding"] = def

	if (IsValid(ix.gui.bars) and ix.gui.bars.AddAlert) then
		ix.gui.bars:AddAlert("bleeding", def.material, def.thresholds, def.GetValue, def.order, def.persistent)
	end
end
