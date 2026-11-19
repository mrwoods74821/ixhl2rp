local PLUGIN = PLUGIN

-- ---------------------------------------------------------------------------
-- temperature: body warmth (0 = freezing, 100 = overheating).
-- drifts toward an equilibrium set by clothing insulation, shelter and
-- nearby fires. basic shirt + pants sits mid-road (~50): not warm, not
-- cold, but exposed to the cold. outside pulls you down gradually; warm
-- clothing and shelter pull you back up. a winter coat indoors (or a fire
-- nearby) pushes you into the too-warm range. both extremes damage health,
-- erode mentality and slow fatigue loss (you can't sleep when uncomfortable).
-- ---------------------------------------------------------------------------
ix.config.Add("temperatureEnabled", true, "Whether or not the temperature system is active.", nil, {
	category = "survival"
})

ix.config.Add("temperatureDriftRate", 1.5, "Warmth points gained/lost per minute at full difference from equilibrium.", nil, {
	data = {min = 0, max = 20, decimals = 2},
	category = "survival"
})

ix.config.Add("temperatureIndoorBonus", 0, "Equilibrium warmth bonus while sheltered indoors (shelter blocks the outdoor penalty; it adds no heat of its own).", nil, {
	data = {min = 0, max = 50, decimals = 0},
	category = "survival"
})

ix.config.Add("temperatureOutdoorOffset", 38, "Equilibrium warmth penalty while standing outside.", nil, {
	data = {min = 0, max = 100, decimals = 0},
	category = "survival"
})

ix.config.Add("temperatureFireBonus", 35, "Equilibrium warmth bonus near a fire while indoors.", nil, {
	data = {min = 0, max = 100, decimals = 0},
	category = "survival"
})

ix.config.Add("temperatureFireRadius", 250, "How close (units) you must be to a fire to feel its warmth.", nil, {
	data = {min = 0, max = 2000, decimals = 0},
	category = "survival"
})

ix.config.Add("temperatureFreezePoint", 10, "Warmth at or below which freezing damages health.", nil, {
	data = {min = 0, max = 100, decimals = 0},
	category = "survival"
})

ix.config.Add("temperatureFreezeDamage", 1, "Health lost per second while freezing.", nil, {
	data = {min = 0, max = 20, decimals = 2},
	category = "survival"
})

ix.config.Add("temperatureOverheatPoint", 85, "Warmth at or above which you are overheating (no health damage, but it wears on you).", nil, {
	data = {min = 0, max = 100, decimals = 0},
	category = "survival"
})

ix.config.Add("temperatureMentalityDrain", 0.5, "Mentality points lost per minute while too cold or too warm.", nil, {
	data = {min = 0, max = 20, decimals = 2},
	category = "survival"
})

ix.config.Add("temperatureFatigueSlow", 0.5, "Fatigue drain multiplier while too cold or too warm (lower = slower, can't sleep).", nil, {
	data = {min = 0, max = 1, decimals = 2},
	category = "survival"
})

ix.config.Add("temperatureWalkRelief", 5, "Equilibrium warmth gained while walking (moving keeps the cold off a little).", nil, {
	data = {min = 0, max = 50, decimals = 0},
	category = "survival"
})

ix.config.Add("temperatureRunRelief", 10, "Equilibrium warmth gained while running (harder effort, more body heat).", nil, {
	data = {min = 0, max = 50, decimals = 0},
	category = "survival"
})

ix.config.Add("temperatureJumpRelief", 2, "Brief equilibrium warmth bonus after a jump.", nil, {
	data = {min = 0, max = 50, decimals = 0},
	category = "survival"
})

ix.config.Add("temperatureJumpReliefTime", 3, "Seconds the jump warmth bonus lasts.", nil, {
	data = {min = 0, max = 30, decimals = 0},
	category = "survival"
})

ix.char.RegisterVar("temperature", {
	field = "temperature",
	fieldType = ix.type.number,
	default = 50,
	isLocal = true,
	bNoDisplay = true
})

ix.temperature = ix.temperature or {}

-- discomfort bands: at or below 25 you are too cold, at or above 75 too
-- warm. used by the fatigue drain, mentality erosion and the alert icons.
function ix.temperature.IsUncomfortable(value)
	return value <= 25 or value >= 75
end

if (SERVER) then
	util.AddNetworkString("ixTemperatureOutside")

	-- per-player outdoor state, reported by the owning client (sky visibility
	-- is client-only). defaults to indoors until the client reports in.
	local bOutside = {}

	net.Receive("ixTemperatureOutside", function(length, client)
		bOutside[client] = net.ReadBool()
	end)

	hook.Add("PlayerDisconnected", "ixTemperatureCleanup", function(client)
		bOutside[client] = nil
	end)

	function ix.temperature.IsOutside(client)
		return bOutside[client] == true
	end

	-- fire sources: actual fires in the map (env_fire) plus fire-looking
	-- particle systems. rescanned periodically so spawned fires count too.
	local fires = {}
	local nextFireScan = 0

	local function ScanFires()
		fires = {}

		for _, ent in ipairs(ents.FindByClass("env_fire")) do
			-- spawnflag 1 = starts inactive; only count lit fires
			local kv = ent:GetKeyValues()
			local flags = tonumber(kv.spawnflags) or 0

			if (bit.band(flags, 1) == 0) then
				fires[#fires + 1] = ent
			end
		end

		for _, ent in ipairs(ents.FindByClass("info_particle_system")) do
			local kv = ent:GetKeyValues()
			local effect = tostring(kv.effect_name or ""):lower()

			if (effect:find("fire", 1, true) or effect:find("flame", 1, true)) then
				fires[#fires + 1] = ent
			end
		end
	end

	function ix.temperature.NearFire(client)
		local now = CurTime()

		if (now >= nextFireScan) then
			nextFireScan = now + 10
			ScanFires()
		end

		local radius = ix.config.Get("temperatureFireRadius", 250)
		local radiusSqr = radius * radius
		local pos = client:GetPos()

		for _, ent in ipairs(fires) do
			if (IsValid(ent) and ent:GetPos():DistToSqr(pos) <= radiusSqr) then
				return true
			end
		end

		return false
	end

	-- movement generates body heat: walking helps a little, running more,
	-- a jump gives a brief burst. crouching is the same as standing still.
	local jumpUntil = {}

	hook.Add("OnPlayerJump", "ixTemperatureJump", function(client)
		jumpUntil[client] = CurTime() + ix.config.Get("temperatureJumpReliefTime", 3)
	end)

	hook.Add("PlayerDisconnected", "ixTemperatureJumpCleanup", function(client)
		jumpUntil[client] = nil
	end)

	function ix.temperature.GetActivityBonus(client)
		local bonus = 0

		-- helix's own movement predicates: IsRunning = faster than walk
		-- speed + 10; anything moving slower than that counts as walking.
		-- crouching while still reads as standing still (no bonus).
		if (client:IsRunning()) then
			bonus = ix.config.Get("temperatureRunRelief", 10)
		elseif (client:GetVelocity():Length2D() > 10) then
			bonus = ix.config.Get("temperatureWalkRelief", 5)
		end

		if (jumpUntil[client] and CurTime() < jumpUntil[client]) then
			bonus = bonus + ix.config.Get("temperatureJumpRelief", 2)
		end

		return bonus
	end

	-- hygiene-aware warmth: soaking wet items chill you, dryer-fresh items
	-- warm you extra for a while. resolved live so re-equipping isn't needed
	-- when an item's state changes.
	if (ix.hygiene and ix.hygiene.GetItemWarmth) then
		function ix.temperature.GetItemWarmth(item)
			return ix.hygiene.GetItemWarmth(item)
		end
	end

	-- equilibrium warmth: 50 baseline + clothing insulation - outdoor penalty
	-- + indoor fire bonus. basic shirt + pants = 50 (middle of the road).
	function ix.temperature.GetEquilibrium(client)
		local insulation = 0

		if (ix.clothing and ix.clothing.GetEquipped) then
			for _, item in ipairs(ix.clothing.GetEquipped(client)) do
				-- hygiene-aware warmth: soaking wet items chill you, dryer-
				-- fresh items warm you extra for a while
				local warmth = (ix.hygiene and ix.hygiene.GetItemWarmth)
					and ix.hygiene.GetItemWarmth(item)
					or item.warmth

				if (isnumber(warmth)) then
					insulation = insulation + warmth
				end
			end
		end

		local bOutdoors = ix.temperature.IsOutside(client)
		local equilibrium = 50 + insulation + ix.temperature.GetActivityBonus(client)

		if (bOutdoors) then
			equilibrium = equilibrium - ix.config.Get("temperatureOutdoorOffset", 38)
		else
			-- shelter blocks the outdoor penalty; it adds no heat of its
			-- own. a fire adds warmth on top.
			equilibrium = equilibrium + ix.config.Get("temperatureIndoorBonus", 0)

			if (ix.temperature.NearFire(client)) then
				equilibrium = equilibrium + ix.config.Get("temperatureFireBonus", 35)
			end
		end

		return math.Clamp(equilibrium, 0, 100)
	end

	-- drift loop: warmth moves toward equilibrium gradually; extremes hurt,
	-- wear on the mind, and make it harder to tire (you can't sleep like this).
	timer.Create("ixTemperatureDrift", 1, 0, function()
		if (!ix.config.Get("temperatureEnabled", true)) then
			return
		end

		local rate = ix.config.Get("temperatureDriftRate", 1.5) / 60
		local freezePoint = ix.config.Get("temperatureFreezePoint", 10)
		local freezeDamage = ix.config.Get("temperatureFreezeDamage", 1)
		local mentalityDrain = ix.config.Get("temperatureMentalityDrain", 0.5) / 60

		for _, client in ipairs(player.GetAll()) do
			local character = client:GetCharacter()

			if (!character or !client:Alive()) then
				continue
			end

			local current = character:GetTemperature() or 50
			local equilibrium = ix.temperature.GetEquilibrium(client)
			local difference = equilibrium - current

			if (math.abs(difference) > 0.01) then
				-- exponential-ish approach: move a fraction of the gap per
				-- second, floor at the flat rate so the last points still move
				local step = math.max(math.abs(difference) * 0.01, rate)
				step = math.min(step, math.abs(difference))

				character:SetTemperature(ix.survival.Clamp(current + (difference > 0 and step or -step)))
				current = character:GetTemperature()
			end

			if (!client:IsCombine()) then
				-- freezing hurts. overheating does NOT damage health; it
				-- only wears on the mind and keeps you from sleeping.
				if (current <= freezePoint) then
					client:TakeDamage(freezeDamage, client, client)

					-- freezing can frostbite a limb (extremities first)
					if (ix.limb and ix.limb.ApplyCondition
						and math.Rand(0, 1) < ix.config.Get("limbFrostbiteChance", 0.15)) then
						local extremities = {HITGROUP_LEFTLEG, HITGROUP_RIGHTLEG,
							HITGROUP_LEFTARM, HITGROUP_RIGHTARM, HITGROUP_HEAD}
						local hitGroup = extremities[math.random(#extremities)]

						ix.limb.ApplyCondition(client, hitGroup, "frostbite")
					end
				end

				-- discomfort gnaws at the mind
				if (ix.temperature.IsUncomfortable(current) and ix.mentality and ix.mentality.Adjust) then
					ix.mentality.Adjust(client, -mentalityDrain)
				end
			end
		end
	end)

	-- death resets warmth to the mid-road baseline
	hook.Add("PlayerDeath", "ixTemperatureDeathReset", function(client)
		local character = client:GetCharacter()

		if (character and character.SetTemperature) then
			character:SetTemperature(50)
		end
	end)

	hook.Add("PlayerLoadedCharacter", "ixTemperatureInit", function(client, character)
		if (character:GetTemperature() == nil) then
			character:SetTemperature(50)
		end
	end)
else
	-- report indoor/outdoor state to the server on transitions only.
	-- indoor = a solid non-sky brush overhead (a real roof). the old
	-- util.IsSkyboxVisibleFromPoint probe leaked through windows/skybox
	-- brushes on some maps, reporting indoors as outdoors. a world-only
	-- upward trace ignores props and entities, so only actual ceilings
	-- count as shelter.
	local lastState = nil
	local nextState = 0

	timer.Create("ixTemperatureSky", 2, 0, function()
		local client = LocalPlayer()

		if (!IsValid(client) or !client:Alive() or !client:GetCharacter()) then
			lastState = nil

			return
		end

		if (CurTime() < nextState) then
			return
		end

		nextState = CurTime() + 2

		local trace = util.TraceLine({
			start = client:GetShootPos(),
			endpos = client:GetShootPos() + Vector(0, 0, 1024),
			mask = MASK_SOLID_BRUSHONLY
		})

		-- roof overhead (solid, non-sky) = indoors; open sky = outdoors
		local bNowOutside = !(trace.Hit and !trace.HitSky)

		if (bNowOutside == lastState) then
			return
		end

		lastState = bNowOutside

		net.Start("ixTemperatureOutside")
			net.WriteBool(bNowOutside)
		net.SendToServer()
	end)

	-- cold alert: warmth crossing down through 40/25/10%. warm alert: the
	-- same thresholds mirrored upward (60/75/90%) via an inverted fraction.
	-- both use the survival alert registry; they sit below fatigue and are
	-- mutually exclusive in practice (you can't be both cold and hot).
	ix.survival = ix.survival or {}
	ix.survival.alerts = ix.survival.alerts or {}

	local function GetWarmth()
		local character = LocalPlayer():GetCharacter()

		if (!character or !ix.config.Get("temperatureEnabled", true)) then
			return nil
		end

		return ix.survival.Clamp(character:GetTemperature() or 50)
	end

	local coldDef = {
		material = Material("vectorerror/icons/cold.png", "smooth"),
		thresholds = {0.4, 0.25, 0.1},
		order = 3.5,
		-- stays up the whole time you're too cold (warmth <= 25), hides
		-- once you're back in the comfortable band
		persistent = true,
		GetValue = function()
			local warmth = GetWarmth()

			if (warmth == nil) then
				return false
			end

			-- above the discomfort band: report safe so the icon clears
			if (warmth > 25) then
				return false
			end

			return warmth / 100
		end
	}

	local warmDef = {
		material = Material("vectorerror/icons/warm.png", "smooth"),
		thresholds = {0.4, 0.25, 0.1},
		order = 3.6,
		-- stays up the whole time you're too warm (warmth >= 75)
		persistent = true,
		GetValue = function()
			local warmth = GetWarmth()

			if (warmth == nil) then
				return false
			end

			-- below the discomfort band: report safe so the icon clears
			if (warmth < 75) then
				return false
			end

			-- inverted: 90% warmth reads as 0.1, crossing the same thresholds
			return (100 - warmth) / 100
		end
	}

	ix.survival.alerts["temperature"] = coldDef
	ix.survival.alerts["warmth"] = warmDef

	if (IsValid(ix.gui.bars) and ix.gui.bars.AddAlert) then
		ix.gui.bars:AddAlert("temperature", coldDef.material, coldDef.thresholds, coldDef.GetValue, coldDef.order, coldDef.persistent)
		ix.gui.bars:AddAlert("warmth", warmDef.material, warmDef.thresholds, warmDef.GetValue, warmDef.order, warmDef.persistent)
	end
end
