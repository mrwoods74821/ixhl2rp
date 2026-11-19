local PLUGIN = PLUGIN

-- ---------------------------------------------------------------------------
-- sickness: a lingering illness caught from several sources. while sick you
-- slowly lose health and mentality, and the sickness.png icon pings.
--   toxic/radiation damage -> always sick (100% per hit)
--   infected limb          -> sick (from a bandage left on too long, etc.)
--   prolonged cold         -> sick after staying freezing too long
--   filth                  -> sick from low hygiene / dirty clothing
--   pill overdose          -> sick + a drastic mentality hit
-- stored as a character var "sick" (0 healthy .. 100 severe). it builds while
-- a source is active and recovers slowly once you're clear of all sources.
-- ---------------------------------------------------------------------------
ix.char.RegisterVar("sick", {
	field = "sick",
	fieldType = ix.type.number,
	default = 0,
	isLocal = true,
	bNoDisplay = true
})

ix.sickness = ix.sickness or {}

ix.config.Add("sicknessSystem", true, "Whether or not the sickness system is active.", nil, {
	category = "desolation"
})
ix.config.Add("sicknessThreshold", 25, "Sickness level at or above which you are considered sick (icon shows).", nil, {
	data = {min = 1, max = 100, decimals = 0},
	category = "desolation"
})
ix.config.Add("sicknessRecoverRate", 0.5, "Sickness recovered per second while clear of all sources.", nil, {
	data = {min = 0, max = 10, decimals = 2},
	category = "desolation"
})
ix.config.Add("sicknessDamageInterval", 15, "Seconds between sickness damage hits while sick.", nil, {
	data = {min = 1, max = 120, decimals = 0},
	category = "desolation"
})
ix.config.Add("sicknessDamageBase", 1, "Damage of the first sickness hit.", nil, {
	data = {min = 0, max = 50, decimals = 1},
	category = "desolation"
})
ix.config.Add("sicknessDamageRamp", 0.5, "Extra damage added to each successive sickness hit.", nil, {
	data = {min = 0, max = 50, decimals = 1},
	category = "desolation"
})
ix.config.Add("sicknessDamageMax", 15, "Maximum damage a single sickness hit can reach.", nil, {
	data = {min = 0, max = 100, decimals = 1},
	category = "desolation"
})
ix.config.Add("sicknessMentalityDrain", 0.05, "Mentality lost per second while sick (slow passive drain).", nil, {
	data = {min = 0, max = 10, decimals = 3},
	category = "desolation"
})
ix.config.Add("sicknessSoundIntervalMin", 8, "Minimum seconds between sickness groans/coughs.", nil, {
	data = {min = 1, max = 120, decimals = 0},
	category = "desolation"
})
ix.config.Add("sicknessSoundIntervalMax", 25, "Maximum seconds between sickness groans/coughs.", nil, {
	data = {min = 1, max = 180, decimals = 0},
	category = "desolation"
})

-- toxic/radiation: guaranteed sickness per hit
ix.config.Add("sicknessToxicAmount", 30, "Sickness added per toxic/radiation damage hit.", nil, {
	data = {min = 0, max = 100, decimals = 0},
	category = "desolation"
})

-- prolonged cold
ix.config.Add("sicknessColdTime", 180, "Seconds of continuous freezing before cold starts making you sick.", nil, {
	data = {min = 1, max = 600, decimals = 0},
	category = "desolation"
})
ix.config.Add("sicknessColdRate", 0.5, "Sickness gained per second once cold exposure passes its safe time.", nil, {
	data = {min = 0, max = 10, decimals = 2},
	category = "desolation"
})

-- filth (low hygiene / dirty clothing)
ix.config.Add("sicknessFilthHygiene", 25, "Hygiene at or below which filth starts making you sick.", nil, {
	data = {min = 0, max = 100, decimals = 0},
	category = "desolation"
})
ix.config.Add("sicknessFilthRate", 0.6, "Sickness gained per second while filthy.", nil, {
	data = {min = 0, max = 10, decimals = 2},
	category = "desolation"
})

-- infected limb
ix.config.Add("sicknessInfectionRate", 0.8, "Sickness gained per second while a limb is infected.", nil, {
	data = {min = 0, max = 10, decimals = 2},
	category = "desolation"
})

-- pill overdose
ix.config.Add("sicknessPillWindow", 120, "Seconds window in which pill doses count toward an overdose.", nil, {
	data = {min = 1, max = 600, decimals = 0},
	category = "desolation"
})
ix.config.Add("sicknessPillLimit", 4, "Pill doses within the window before an overdose makes you sick.", nil, {
	data = {min = 1, max = 20, decimals = 0},
	category = "desolation"
})
ix.config.Add("sicknessPillMentalityHit", 40, "Mentality lost immediately on a pill overdose.", nil, {
	data = {min = 0, max = 100, decimals = 0},
	category = "desolation"
})
ix.config.Add("sicknessPillAmount", 40, "Sickness added on a pill overdose.", nil, {
	data = {min = 0, max = 100, decimals = 0},
	category = "desolation"
})

-- shared helpers -----------------------------------------------------------
function ix.sickness.Get(client)
	local character = client:GetCharacter()

	return character and character:GetSick() or 0
end

function ix.sickness.IsSick(client)
	return ix.sickness.Get(client) >= ix.config.Get("sicknessThreshold", 25)
end

if (SERVER) then
	-- add sickness (clamped 0-100). fires a hook the first time you cross
	-- into being sick so other systems can react.
	function ix.sickness.Add(client, amount)
		if (!ix.config.Get("sicknessSystem", true)) then
			return
		end

		local character = client:GetCharacter()

		if (!character) then
			return
		end

		local before = character:GetSick() or 0
		local value = math.Clamp(before + amount, 0, 100)

		character:SetSick(value)

		local threshold = ix.config.Get("sicknessThreshold", 25)

		if (before < threshold and value >= threshold) then
			hook.Run("PlayerBecomeSick", client)
		end
	end

	-- toxic / radiation damage always makes you sick
	hook.Add("EntityTakeDamage", "ixSicknessToxic", function(entity, damageInfo)
		if (!IsValid(entity) or !entity:IsPlayer() or !entity:GetCharacter() or !entity:Alive()) then
			return
		end

		if (damageInfo:GetDamage() <= 0) then
			return
		end

		if (damageInfo:IsDamageType(DMG_RADIATION) or damageInfo:IsDamageType(DMG_POISON)
			or damageInfo:IsDamageType(DMG_ACID) or damageInfo:IsDamageType(DMG_NERVEGAS)
			or damageInfo:IsDamageType(DMG_PARALYZE)) then
			ix.sickness.Add(entity, ix.config.Get("sicknessToxicAmount", 30))
		end
	end)

	-- per-player cold exposure timer and pill dose history
	local coldSince = {}
	local pillDoses = {}

	-- record a pill dose; returns true if this dose triggers an overdose
	function ix.sickness.RecordPillDose(client, amount)
		if (!ix.config.Get("sicknessSystem", true)) then
			return false
		end

		local now = CurTime()
		local window = ix.config.Get("sicknessPillWindow", 120)
		local limit = ix.config.Get("sicknessPillLimit", 4)

		local history = pillDoses[client] or {}
		local kept = {}
		local total = 0

		for _, entry in ipairs(history) do
			if (now - entry.time <= window) then
				kept[#kept + 1] = entry
				total = total + entry.amount
			end
		end

		kept[#kept + 1] = {time = now, amount = amount}
		total = total + amount
		pillDoses[client] = kept

		if (total >= limit) then
			-- overdose: drastic mentality hit + sickness, then reset the count
			pillDoses[client] = {}

			if (ix.mentality and ix.mentality.Adjust) then
				ix.mentality.Adjust(client, -ix.config.Get("sicknessPillMentalityHit", 40))
			end

			ix.sickness.Add(client, ix.config.Get("sicknessPillAmount", 40))
			client:Notify("You've taken too many pills. Your head spins and your stomach turns.")

			hook.Run("PlayerPillOverdose", client)

			return true
		end

		return false
	end

	-- sickness damage sounds: pained groans and coughs. females get a raised
	-- pitch, same convention as the thirst coughs.
	local sicknessSounds = {
		"ambient/voices/citizen_beaten1.wav",
		"ambient/voices/citizen_beaten2.wav",
		"ambient/voices/citizen_beaten5.wav",
		"ambient/voices/cough1.wav",
		"ambient/voices/cough2.wav",
		"ambient/voices/cough3.wav",
		"ambient/voices/cough4.wav"
	}

	-- per-player sickness damage state: next hit time and how many hits have
	-- landed (the damage ramps up with each successive hit).
	local nextSickHit = {}
	local sickHitCount = {}

	-- per-player next time a sickness groan/cough may play (independent of
	-- the damage hits, on its own random interval).
	local nextSickSound = {}

	-- main sickness tick: build from active sources, recover when clear,
	-- and drain health/mentality while sick.
	timer.Create("ixSicknessTick", 1, 0, function()
		if (!ix.config.Get("sicknessSystem", true)) then
			return
		end

		local threshold = ix.config.Get("sicknessThreshold", 25)
		local recover = ix.config.Get("sicknessRecoverRate", 0.5)
		local damageInterval = ix.config.Get("sicknessDamageInterval", 15)
		local damageBase = ix.config.Get("sicknessDamageBase", 1)
		local damageRamp = ix.config.Get("sicknessDamageRamp", 0.5)
		local damageMax = ix.config.Get("sicknessDamageMax", 15)
		local mentalityDrain = ix.config.Get("sicknessMentalityDrain", 0.05)
		local soundIntervalMin = ix.config.Get("sicknessSoundIntervalMin", 8)
		local soundIntervalMax = ix.config.Get("sicknessSoundIntervalMax", 25)
		local coldTime = ix.config.Get("sicknessColdTime", 60)
		local coldRate = ix.config.Get("sicknessColdRate", 1)
		local filthHygiene = ix.config.Get("sicknessFilthHygiene", 25)
		local filthRate = ix.config.Get("sicknessFilthRate", 0.6)
		local infectionRate = ix.config.Get("sicknessInfectionRate", 0.8)
		local now = CurTime()

		for _, client in ipairs(player.GetAll()) do
			local character = client:GetCharacter()

			if (!character or !client:Alive()) then
				continue
			end

			local gain = 0

			-- infected limb(s)
			if (ix.limb and ix.limb.GetInfectedLimbs and #ix.limb.GetInfectedLimbs(client) > 0) then
				gain = gain + infectionRate
			end

			-- prolonged cold: track continuous freezing time
			local warmth = character.GetTemperature and character:GetTemperature() or 50
			local freezing = ix.temperature and ix.temperature.IsUncomfortable
				and warmth <= 25

			if (freezing) then
				coldSince[client] = coldSince[client] or now

				if (now - coldSince[client] >= coldTime) then
					gain = gain + coldRate
				end
			else
				coldSince[client] = nil
			end

			-- filth: low hygiene or wearing dirty clothes
			local filthy = false

			if (character.GetHygiene and (character:GetHygiene() or 100) <= filthHygiene) then
				filthy = true
			end

			if (!filthy and ix.clothing and ix.clothing.GetEquipped and ix.hygiene and ix.hygiene.IsDirty) then
				for _, item in ipairs(ix.clothing.GetEquipped(client)) do
					if (ix.hygiene.IsDirty(item)) then
						filthy = true

						break
					end
				end
			end

			if (filthy) then
				gain = gain + filthRate
			end

			-- apply gain or recover
			if (gain > 0) then
				ix.sickness.Add(client, gain)
			else
				local current = character:GetSick() or 0

				if (current > 0) then
					character:SetSick(math.Clamp(current - recover, 0, 100))
				end
			end

			-- being sick wears on the body and mind. health damage comes in
			-- occasional hits that slowly ramp up the longer you stay sick;
			-- mentality drains slowly and passively the whole time.
			local sickLevel = character:GetSick() or 0

			if (sickLevel >= threshold and !client:IsCombine()) then
				-- occasional escalating damage hit
				if (!nextSickHit[client] or now >= nextSickHit[client]) then
					nextSickHit[client] = now + damageInterval

					local hits = sickHitCount[client] or 0
					local damage = math.min(damageBase + hits * damageRamp, damageMax)

					sickHitCount[client] = hits + 1

					if (damage > 0) then
						local damageInfo = DamageInfo()
						damageInfo:SetDamage(damage)
						damageInfo:SetDamageType(DMG_GENERIC)
						damageInfo:SetAttacker(client)
						damageInfo:SetInflictor(client)

						client:TakeDamageInfo(damageInfo)
					end
				end

				-- pained groans / coughs play at their own random intervals,
				-- independent of the damage hits. raised pitch for females.
				if (!nextSickSound[client] or now >= nextSickSound[client]) then
					nextSickSound[client] = now + math.Rand(soundIntervalMin, soundIntervalMax)

					local soundPath = sicknessSounds[math.random(#sicknessSounds)]
					local pitch = 100

					if (ix.survival and ix.survival.IsFemale and ix.survival.IsFemale(client)) then
						pitch = math.random(120, 135)
					end

					client:EmitSound(soundPath, ix.survival.sounds.levelNeed or 60, pitch, 0.8)
				end

				-- slow passive mentality drain
				if (mentalityDrain > 0 and ix.mentality and ix.mentality.Adjust) then
					ix.mentality.Adjust(client, -mentalityDrain)
				end
			else
				-- no longer sick: reset the damage ramp and sound clock so a
				-- future illness starts gentle again
				nextSickHit[client] = nil
				sickHitCount[client] = nil
				nextSickSound[client] = nil
			end
		end
	end)

	-- death clears sickness and exposure history
	hook.Add("PlayerDeath", "ixSicknessDeathReset", function(client)
		local character = client:GetCharacter()

		if (character) then
			character:SetSick(0)
		end

		coldSince[client] = nil
		pillDoses[client] = nil
		nextSickHit[client] = nil
		sickHitCount[client] = nil
		nextSickSound[client] = nil
	end)

	hook.Add("PlayerDisconnected", "ixSicknessCleanup", function(client)
		coldSince[client] = nil
		pillDoses[client] = nil
		nextSickHit[client] = nil
		sickHitCount[client] = nil
		nextSickSound[client] = nil
	end)

	hook.Add("PlayerLoadedCharacter", "ixSicknessInit", function(client, character)
		if (character:GetSick() == nil) then
			character:SetSick(0)
		end
	end)
else
	-- sickness alert icon: pings (with the appear-wiggle) when you become
	-- sick and stays up while you remain sick. registered into the survival
	-- alert registry so the bar manager picks it up.
	ix.survival = ix.survival or {}
	ix.survival.alerts = ix.survival.alerts or {}

	local def = {
		material = Material("vectorerror/icons/sickness.png", "smooth"),
		thresholds = {0.5},
		order = 4.8,
		persistent = true,
		GetValue = function()
			if (!ix.config.Get("sicknessSystem", true)) then
				return false
			end

			local character = LocalPlayer():GetCharacter()

			if (!character) then
				return false
			end

			local threshold = ix.config.Get("sicknessThreshold", 25)

			if ((character:GetSick() or 0) < threshold) then
				return false
			end

			return 0
		end
	}

	ix.survival.alerts["sickness"] = def

	if (IsValid(ix.gui.bars) and ix.gui.bars.AddAlert) then
		ix.gui.bars:AddAlert("sickness", def.material, def.thresholds, def.GetValue, def.order, def.persistent)
	end

	-- sickness blur waves: while sick, occasional waves of motion blur swell
	-- in and fade out. never constant or permanent — long clear gaps between
	-- waves, and nothing at all once you're no longer sick.
	ix.config.Add("sicknessBlur", true, "Whether sickness causes occasional waves of motion blur.", nil, {
		category = "desolation"
	})
	ix.config.Add("sicknessBlurGapMin", 20, "Minimum seconds between sickness blur waves.", nil, {
		data = {min = 1, max = 300, decimals = 0},
		category = "desolation"
	})
	ix.config.Add("sicknessBlurGapMax", 60, "Maximum seconds between sickness blur waves.", nil, {
		data = {min = 1, max = 600, decimals = 0},
		category = "desolation"
	})

	local nextWave = 0     -- RealTime() when the next wave may start
	local waveStart = 0    -- 0 = no wave running, else wave start time
	local waveLength = 0
	local wavePeak = 0
	local sickBlur = 0     -- eased current DrawAlpha

	hook.Add("RenderScreenspaceEffects", "ixSicknessBlurWaves", function()
		if (!ix.config.Get("sicknessBlur", true) or !ix.config.Get("sicknessSystem", true)) then
			sickBlur = 0

			return
		end

		local client = LocalPlayer()
		local character = IsValid(client) and client:GetCharacter()

		if (!character or !client:Alive()) then
			sickBlur = 0
			waveStart = 0

			return
		end

		local sick = character:GetSick() or 0
		local threshold = ix.config.Get("sicknessThreshold", 25)
		local now = RealTime()
		local target = 0

		if (sick >= threshold) then
			-- severity 0..1 from just-sick to fully sick: worse illness means
			-- stronger waves that come a bit more often
			local severity = math.Clamp((sick - threshold) / (100 - threshold), 0, 1)

			if (waveStart <= 0 and now >= nextWave) then
				-- start a new wave: 4-7 seconds swell/hold/fade
				waveStart = now
				waveLength = math.Rand(4, 7)
				wavePeak = 0.25 + 0.35 * severity

				local gapMin = ix.config.Get("sicknessBlurGapMin", 20)
				local gapMax = ix.config.Get("sicknessBlurGapMax", 60)

				nextWave = now + math.Rand(gapMin, gapMax) * (1 - 0.4 * severity)
			end

			if (waveStart > 0) then
				local progress = (now - waveStart) / waveLength

				if (progress >= 1) then
					waveStart = 0
				else
					-- smooth swell and fade: sin curve 0 -> 1 -> 0
					target = wavePeak * math.sin(progress * math.pi)
				end
			end
		else
			-- healthy: cancel any running wave and clear the schedule
			waveStart = 0
			nextWave = 0
		end

		sickBlur = math.Approach(sickBlur, target, FrameTime() * 0.8)

		if (sickBlur > 0.005) then
			DrawMotionBlur(0.2, sickBlur, 0.01)
		end
	end)
	end