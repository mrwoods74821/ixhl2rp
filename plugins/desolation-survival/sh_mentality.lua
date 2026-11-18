local PLUGIN = PLUGIN

-- ---------------------------------------------------------------------------
-- mentality: a 0-100 mental state that erodes under stress and isolation.
-- drains from: prolonged loneliness, rough sleeping (ground), neglected
-- needs, hurting other players, taking damage (scaled by limb, head worst),
-- and witnessing other players get hurt or die. stored as a character
-- variable (persisted + networked to the owning client, like the needs).
-- the F1 inner-thoughts panel logs mental-band changes as event thoughts.
-- ---------------------------------------------------------------------------
ix.config.Add("mentalityEnabled", true, "Whether or not the mentality system is active.", nil, {
	category = "survival"
})

-- loneliness: no other player within the radius for longer than the grace
-- period starts draining mentality, once per second.
ix.config.Add("mentalityAloneRadius", 600, "Distance within which another player counts as company.", nil, {
	data = {min = 100, max = 5000},
	category = "survival"
})
ix.config.Add("mentalityAloneGrace", 120, "Seconds alone before mentality starts draining.", nil, {
	data = {min = 0, max = 3600},
	category = "survival"
})
ix.config.Add("mentalityAloneRate", 0.5, "Mentality lost per minute while lonely (after the grace period).", nil, {
	data = {min = 0, max = 20, decimals = 2},
	category = "survival"
})

-- rough sleeping: sleeping on the ground wears on you (beds/sofas don't).
ix.config.Add("mentalityGroundSleepRate", 0.8, "Mentality lost per minute while sleeping on the ground.", nil, {
	data = {min = 0, max = 20, decimals = 2},
	category = "survival"
})

-- neglected needs: each need below the threshold drains mentality.
ix.config.Add("mentalityNeedThreshold", 25, "Need level below which neglect starts draining mentality.", nil, {
	data = {min = 0, max = 100},
	category = "survival"
})
ix.config.Add("mentalityNeedRate", 0.4, "Mentality lost per minute per neglected need.", nil, {
	data = {min = 0, max = 20, decimals = 2},
	category = "survival"
})

-- hurting another player: flat hit per damaging blow you land on a player.
ix.config.Add("mentalityHurtOtherPenalty", 3, "Mentality lost each time you damage another player.", nil, {
	data = {min = 0, max = 50, decimals = 2},
	category = "survival"
})

-- taking damage: mentality loss per point of damage, scaled by the limb
-- struck. head hits weigh the most.
ix.config.Add("mentalityDamageScale", 0.15, "Mentality lost per point of damage taken (before limb weighting).", nil, {
	data = {min = 0, max = 5, decimals = 3},
	category = "survival"
})

-- witnessing violence: seeing another player hurt or die nearby.
ix.config.Add("mentalityWitnessRadius", 800, "Distance within which you witness another player's suffering.", nil, {
	data = {min = 100, max = 5000},
	category = "survival"
})
ix.config.Add("mentalityWitnessHurtPenalty", 1.5, "Mentality lost when you see another player get hurt.", nil, {
	data = {min = 0, max = 50, decimals = 2},
	category = "survival"
})
ix.config.Add("mentalityWitnessDeathPenalty", 8, "Mentality lost when you see another player die.", nil, {
	data = {min = 0, max = 50, decimals = 2},
	category = "survival"
})

-- recovery: company, proper sleep, and eating/drinking restore mentality.
ix.config.Add("mentalityCompanyRate", 0.6, "Mentality restored per minute while another player is nearby.", nil, {
	data = {min = 0, max = 20, decimals = 2},
	category = "survival"
})
ix.config.Add("mentalitySleepBedRate", 1.5, "Mentality restored per minute sleeping on a bed.", nil, {
	data = {min = 0, max = 20, decimals = 2},
	category = "survival"
})
ix.config.Add("mentalitySleepSofaRate", 0.8, "Mentality restored per minute sleeping on a sofa.", nil, {
	data = {min = 0, max = 20, decimals = 2},
	category = "survival"
})
-- eating/drinking: mentality gained per point of hunger/thirst restored.
ix.config.Add("mentalityConsumeScale", 0.1, "Mentality restored per point of hunger or thirst replenished by consuming.", nil, {
	data = {min = 0, max = 5, decimals = 3},
	category = "survival"
})

-- below this level the mind is too broken to recover: mentality can no
-- longer be replenished (it can still drain toward zero).
ix.config.Add("mentalityCritical", 15, "Mentality level below which it can no longer be replenished.", nil, {
	data = {min = 0, max = 100},
	category = "survival"
})

-- limb weighting for damage taken: head trauma is the most destabilizing.
ix.mentality = ix.mentality or {}

ix.mentality.limbWeights = {
	[HITGROUP_HEAD] = 2.0,
	[HITGROUP_CHEST] = 1.0,
	[HITGROUP_STOMACH] = 0.9,
	[HITGROUP_LEFTARM] = 0.6,
	[HITGROUP_RIGHTARM] = 0.6,
	[HITGROUP_LEFTLEG] = 0.6,
	[HITGROUP_RIGHTLEG] = 0.6
}

-- character variable: persisted to the DB, networked to the owning client
ix.char.RegisterVar("mentality", {
	field = "mentality",
	fieldType = ix.type.number,
	default = 100,
	isLocal = true,
	bNoDisplay = true
})

if (SERVER) then
	-- adjust mentality by amount (negative drains). returns the new value.
	-- once critically low, the mind can no longer recover: positive amounts
	-- are refused (drains still apply, pushing it toward zero).
	function ix.mentality.Adjust(client, amount)
		if (!ix.config.Get("mentalityEnabled", true)) then
			return 0
		end

		local character = client:GetCharacter()

		if (!character) then
			return 0
		end

		local current = character:GetMentality()
		local critical = ix.config.Get("mentalityCritical", 15)

		if (amount > 0 and current <= critical) then
			return current
		end

		local value = ix.survival.Clamp(current + amount)
		character:SetMentality(value)

		-- inner thought when mentality is restored enough to feel relief:
		-- a meaningful positive amount that lifts it out of the low range.
		-- the per-type cooldown in SendEvent keeps it from repeating.
		if (amount > 0 and (value - current) >= 3 and current < 50 and value >= 50
			and ix.thoughts and ix.thoughts.SendEvent) then
			ix.thoughts.SendEvent(client, "replenishMentality", value)
		end

		return value
	end

	-- crying loop: emitted from the player entity on the server at a
	-- proximity soundlevel so nearby players hear it (not globally). keyed
	-- per player; re-triggered on its duration to loop while critically low.
	local cryingLoop = "ambient/voices/crying_loop1.wav"
	local cryingDuration = SoundDuration(cryingLoop)

	if (cryingDuration <= 0) then
		cryingDuration = 8.77
	end

	local cryingSounds = {}
	local cryingNextLoop = {}

	local function StopCrying(client)
		local sound = cryingSounds[client]

		if (sound) then
			sound:Stop()
			cryingSounds[client] = nil
		end

		cryingNextLoop[client] = nil
	end

	local function UpdateCrying(client, mentality, critical)
		if (mentality > critical or !client:Alive()) then
			StopCrying(client)

			return
		end

		local sound = cryingSounds[client]
		local now = CurTime()

		if (!sound or !sound:IsPlaying()) then
			if (!sound) then
				sound = CreateSound(client, cryingLoop)
				sound:SetSoundLevel(ix.survival.sounds.levelCrying or 75)
				cryingSounds[client] = sound
			end

			local bFemale = ix.survival.IsFemale and ix.survival.IsFemale(client)
			sound:PlayEx(0.5, bFemale and 130 or 100)
			cryingNextLoop[client] = now + cryingDuration
		elseif (now >= (cryingNextLoop[client] or 0)) then
			local bFemale = ix.survival.IsFemale and ix.survival.IsFemale(client)
			sound:PlayEx(0.5, bFemale and 130 or 100)
			cryingNextLoop[client] = now + cryingDuration
		end
	end

	hook.Add("PlayerDisconnected", "ixMentalityCryingCleanup", function(client)
		StopCrying(client)
	end)

	-- is another living player within radius (excluding the player themself)?
	local function HasCompany(client, radius)
		local radiusSqr = radius * radius
		local position = client:GetPos()

		for _, other in ipairs(player.GetAll()) do
			if (other != client and other:Alive() and other:GetCharacter()
				and other:GetPos():DistToSqr(position) <= radiusSqr) then
				return true
			end
		end

		return false
	end

	-- can this player see the given position? (witnessing requires line of sight)
	local function CanWitness(client, position)
		local trace = util.TraceLine({
			start = client:GetShootPos(),
			endpos = position,
			filter = client,
			mask = MASK_VISIBLE
		})

		return !trace.Hit or trace.Fraction >= 0.95
	end

	-- per-second tick: loneliness, rough sleeping, neglected needs
	timer.Create("ixMentalityTick", 1, 0, function()
		if (!ix.config.Get("mentalityEnabled", true)) then
			return
		end

		local aloneRadius = ix.config.Get("mentalityAloneRadius", 600)
		local aloneGrace = ix.config.Get("mentalityAloneGrace", 120)
		local aloneRate = ix.config.Get("mentalityAloneRate", 0.5) / 60
		local groundRate = ix.config.Get("mentalityGroundSleepRate", 0.8) / 60
		local needThreshold = ix.config.Get("mentalityNeedThreshold", 25)
		local needRate = ix.config.Get("mentalityNeedRate", 0.4) / 60
		local companyRate = ix.config.Get("mentalityCompanyRate", 0.6) / 60
		local sleepBedRate = ix.config.Get("mentalitySleepBedRate", 1.5) / 60
		local sleepSofaRate = ix.config.Get("mentalitySleepSofaRate", 0.8) / 60
		local now = CurTime()

		for _, client in ipairs(player.GetAll()) do
			local character = client:GetCharacter()

			if (!character or !client:Alive()) then
				continue
			end

			local delta = 0

			-- company restores mentality; loneliness drains it after a grace
			if (HasCompany(client, aloneRadius)) then
				client.ixAloneSince = nil
				client.ixLonelyThoughtAt = nil
				delta = delta + companyRate
			else
				client.ixAloneSince = client.ixAloneSince or now

				if (now - client.ixAloneSince >= aloneGrace) then
					delta = delta - aloneRate

					-- a lonely thought now and then while isolated (not every tick)
					if (!client.ixLonelyThoughtAt or now >= client.ixLonelyThoughtAt) then
						ix.thoughts.SendEvent(client, "lonely", character:GetMentality())
						client.ixLonelyThoughtAt = now + math.Rand(45, 90)
					end
				end
			end

			-- sleep: beds/sofas restore mentality, the ground wears on you
			local sleepSurface = client:GetNetVar("ixSleeping")

			if (sleepSurface == "bed") then
				delta = delta + sleepBedRate
			elseif (sleepSurface == "sofa") then
				delta = delta + sleepSofaRate
			elseif (sleepSurface == "ground") then
				delta = delta - groundRate
			end

			-- neglected needs: each need below the threshold drains
			for _, need in ipairs({"hunger", "thirst", "fatigue"}) do
				local getter = "Get" .. need:sub(1, 1):upper() .. need:sub(2)

				if (character[getter] and character[getter](character) < needThreshold) then
					delta = delta - needRate
				end
			end

			if (delta != 0) then
				ix.mentality.Adjust(client, delta)
			end

			-- proximity crying loop while critically low (heard by nearby players)
			UpdateCrying(client, character:GetMentality(), ix.config.Get("mentalityCritical", 15))
		end
	end)

	-- hurting another player + taking damage (limb-weighted) + witnessing hurt
	hook.Add("EntityTakeDamage", "ixMentalityDamage", function(entity, damageInfo)
		if (!ix.config.Get("mentalityEnabled", true)) then
			return
		end

		if (!IsValid(entity) or !entity:IsPlayer() or !entity:GetCharacter() or !entity:Alive()) then
			return
		end

		local damage = damageInfo:GetDamage()

		if (damage <= 0) then
			return
		end

		local attacker = damageInfo:GetAttacker()
		local bPlayerAttacker = IsValid(attacker) and attacker:IsPlayer() and attacker != entity

		-- you hurt another player: violence weighs on you
		if (bPlayerAttacker and attacker:GetCharacter()) then
			ix.mentality.Adjust(attacker, -ix.config.Get("mentalityHurtOtherPenalty", 3))
			ix.thoughts.SendEvent(attacker, "hurtOther", attacker:GetCharacter():GetMentality())
		end

		-- you take damage: limb-weighted mental toll (head worst). ignore
		-- self-inflicted damage (bleed ticks, starvation) so it doesn't
		-- double-count with the need neglect drain.
		if (attacker != entity) then
			local hitGroup = entity:LastHitGroup()
			local weight = ix.mentality.limbWeights[hitGroup] or 1.0
			local scale = ix.config.Get("mentalityDamageScale", 0.15)

			ix.mentality.Adjust(entity, -damage * scale * weight)
			ix.thoughts.SendEvent(entity, "hurt", entity:Health())
		end

		-- nearby players witness the suffering
		local witnessRadius = ix.config.Get("mentalityWitnessRadius", 800)
		local witnessPenalty = ix.config.Get("mentalityWitnessHurtPenalty", 1.5)
		local position = entity:GetPos() + Vector(0, 0, 40)

		for _, other in ipairs(player.GetAll()) do
			if (other != entity and other:Alive() and other:GetCharacter()
				and other:GetPos():DistToSqr(entity:GetPos()) <= witnessRadius * witnessRadius
				and CanWitness(other, position)) then
				ix.mentality.Adjust(other, -witnessPenalty)
				ix.thoughts.SendEvent(other, "witnessHurt", other:GetCharacter():GetMentality())
			end
		end
	end)

	-- witnessing a death nearby
	hook.Add("PlayerDeath", "ixMentalityWitnessDeath", function(client)
		if (!ix.config.Get("mentalityEnabled", true)) then
			return
		end

		local witnessRadius = ix.config.Get("mentalityWitnessRadius", 800)
		local deathPenalty = ix.config.Get("mentalityWitnessDeathPenalty", 8)
		local position = client:GetPos() + Vector(0, 0, 40)

		for _, other in ipairs(player.GetAll()) do
			if (other != client and other:Alive() and other:GetCharacter()
				and other:GetPos():DistToSqr(client:GetPos()) <= witnessRadius * witnessRadius
				and CanWitness(other, position)) then
				ix.mentality.Adjust(other, -deathPenalty)
				ix.thoughts.SendEvent(other, "witnessDeath", other:GetCharacter():GetMentality())
			end
		end
	end)
else
	-- mentality alert icon: pings (wiggles) each time mental state drops to
	-- 80/60/40/20/10%. registered into the survival alert registry so the
	-- bar manager picks it up; sits below the bleeding icon (order 5).
	ix.survival = ix.survival or {}
	ix.survival.alerts = ix.survival.alerts or {}

	local def = {
		material = Material("desolation/icons/mentality.png", "smooth"),
		thresholds = {0.8, 0.6, 0.4, 0.2, 0.1},
		order = 5,
		GetValue = function()
			local character = LocalPlayer():GetCharacter()

			if (!character or !character.GetMentality or !ix.config.Get("mentalityEnabled", true)) then
				return false
			end

			return ix.survival.Clamp(character:GetMentality()) / 100
		end
	}

	ix.survival.alerts["mentality"] = def

	if (IsValid(ix.gui.bars) and ix.gui.bars.AddAlert) then
		ix.gui.bars:AddAlert("mentality", def.material, def.thresholds, def.GetValue, def.order)
	end
end
