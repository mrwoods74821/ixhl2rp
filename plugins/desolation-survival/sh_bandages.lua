local PLUGIN = PLUGIN

-- ---------------------------------------------------------------------------
-- bandages: applied to a specific bleeding limb to stop the bleeding and
-- speed the wound's healing. a bandaged limb shows BANDAGED in the F1 menu.
-- once the limb is fully healed the bandage can be removed, yielding a dirty
-- bandage that must be washed in water before reuse.
--   stored per limb in character data ("limbBandaged"), same channel as
--   limbDamage / limbBleeding (persists + replicates to the owning client).
-- ---------------------------------------------------------------------------
ix.config.Add("bandageHealRate", 3, "Limb damage healed per second while a limb is bandaged.", nil, {
	data = {min = 0, max = 50, decimals = 1},
	category = "desolation"
})

-- removing a bandage before the limb is fully healed can reopen the wound
ix.config.Add("bandageEarlyRemoveBleedChance", 0.5, "Chance a limb re-bleeds when its bandage is removed before fully healed.", nil, {
	data = {min = 0, max = 1, decimals = 2},
	category = "desolation"
})

-- leaving a bandage on too long breeds infection
ix.config.Add("bandageInfectTime", 600, "Seconds a bandage can stay on before it risks infecting the limb.", nil, {
	data = {min = 1, max = 7200, decimals = 0},
	category = "desolation"
})
ix.config.Add("bandageInfectChance", 0.02, "Per-second chance of infection once a bandage has been on past its safe time.", nil, {
	data = {min = 0, max = 1, decimals = 3},
	category = "desolation"
})

ix.limb = ix.limb or {}

if (SERVER) then
	-- apply a bandage to a bleeding limb: stops the bleeding and marks the
	-- limb bandaged so it heals faster. returns true on success.
	function ix.limb.ApplyBandage(client, hitGroup)
		local character = client:GetCharacter()

		if (!character or !ix.limb.names[hitGroup]) then
			return false
		end

		-- only bleeding limbs can be bandaged
		if (!ix.limb.IsBleeding(client, hitGroup)) then
			return false
		end

		-- already bandaged: nothing to do
		local bandaged = character:GetData("limbBandaged", {})

		if (bandaged[hitGroup]) then
			return false
		end

		-- stop the bleeding on this limb only
		local bleeding = character:GetData("limbBleeding", {})
		bleeding[hitGroup] = nil
		character:SetData("limbBleeding", bleeding)

		bandaged[hitGroup] = {start = os.time()}
		character:SetData("limbBandaged", bandaged)

		hook.Run("PlayerLimbBandaged", client, hitGroup)

		return true
	end

	-- remove a bandage. allowed at any time, but removing it before the limb
	-- is fully healed risks reopening the wound. returns two values:
	--   removed (bool)  - whether a bandage was actually taken off
	--   bled (bool)     - whether the limb started bleeding again
	-- the caller is responsible for giving the player a dirty bandage.
	function ix.limb.RemoveBandage(client, hitGroup)
		local character = client:GetCharacter()

		if (!character or !ix.limb.names[hitGroup]) then
			return false, false
		end

		local bandaged = character:GetData("limbBandaged", {})

		if (!bandaged[hitGroup]) then
			return false, false
		end

		local damage = ix.limb.GetDamage and ix.limb.GetDamage(client, hitGroup) or 0
		local bled = false

		-- pulled off early: the wound can reopen and start bleeding again
		if (damage > 0 and math.Rand(0, 1) < ix.config.Get("bandageEarlyRemoveBleedChance", 0.5)) then
			ix.limb.StartBleeding(client, hitGroup, "slash")
			bled = true
		end

		bandaged[hitGroup] = nil
		character:SetData("limbBandaged", bandaged)

		hook.Run("PlayerLimbBandageRemoved", client, hitGroup, bled)

		return true, bled
	end

	-- server-side limb damage read (the client has its own in sh_limbs.lua)
	function ix.limb.GetDamage(client, hitGroup)
		local character = client:GetCharacter()
		local stored = character and character:GetData("limbDamage", {}) or {}

		return stored[hitGroup] or 0
	end

	function ix.limb.IsBandaged(client, hitGroup)
		local character = client:GetCharacter()
		local stored = character and character:GetData("limbBandaged", {}) or {}

		if (hitGroup) then
			return stored[hitGroup] and true or false
		end

		return next(stored) and true or false
	end

	-- bandaged limbs heal over time until fully recovered. a bandage left
	-- on past its safe time also risks infecting the limb.
	timer.Create("ixLimbBandageHeal", 1, 0, function()
		local rate = ix.config.Get("bandageHealRate", 3)
		local infectTime = ix.config.Get("bandageInfectTime", 600)
		local infectChance = ix.config.Get("bandageInfectChance", 0.02)
		local now = os.time()

		for _, client in ipairs(player.GetAll()) do
			local character = client:GetCharacter()

			if (!character or !client:Alive()) then
				continue
			end

			local bandaged = character:GetData("limbBandaged", {})

			if (!next(bandaged)) then
				continue
			end

			for hitGroup, info in pairs(bandaged) do
				if (rate > 0) then
					ix.limb.HealDamage(client, hitGroup, rate)
				end

				-- left on too long: the wound can turn infected
				local elapsed = now - (info.start or now)

				if (elapsed >= infectTime and ix.limb.ApplyCondition
					and not ix.limb.HasCondition(client, hitGroup, "infected")
					and math.Rand(0, 1) < infectChance) then
					ix.limb.ApplyCondition(client, hitGroup, "infected")

					client:Notify("Your " .. (ix.limb.names[hitGroup] or "limb") .. " has become infected under the bandage.")
				end
			end
		end
	end)

	-- death clears bandages (fresh body on respawn)
	hook.Add("PlayerDeath", "ixLimbBandageClear", function(client)
		local character = client:GetCharacter()

		if (character) then
			character:SetData("limbBandaged", {})
		end
	end)
else
	-- client-side reads from the replicated character data
	function ix.limb.IsBandaged(hitGroup)
		local character = LocalPlayer():GetCharacter()
		local stored = character and character:GetData("limbBandaged", {}) or {}

		if (hitGroup) then
			return stored[hitGroup] and true or false
		end

		return next(stored) and true or false
	end

	-- request removing a bandage from a healed limb (server validates and
	-- gives back a dirty bandage)
	function ix.limb.RequestRemoveBandage(hitGroup)
		net.Start("ixLimbRemoveBandage")
			net.WriteUInt(hitGroup, 8)
		net.SendToServer()
	end
end

if (SERVER) then
	util.AddNetworkString("ixLimbRemoveBandage")

	net.Receive("ixLimbRemoveBandage", function(length, client)
		if (!IsValid(client) or !client:Alive() or !client:GetCharacter()) then
			return
		end

		local hitGroup = net.ReadUInt(8)
		local removed, bled = ix.limb.RemoveBandage(client, hitGroup)

		if (removed) then
			local character = client:GetCharacter()
			local inventory = character:GetInventory()

			-- the used bandage comes back dirty; wash it in water to reuse
			if (inventory and !inventory:Add("bandage_dirty", 1)) then
				ix.item.Spawn("bandage_dirty", client:GetItemDropPos())
			end

			if (bled) then
				client:Notify("You rip the bandage off too early — the wound opens and starts bleeding again!")
			else
				client:Notify("You remove the bandage. It's dirty now.")
			end
		end
	end)
end