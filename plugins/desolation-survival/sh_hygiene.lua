local PLUGIN = PLUGIN

-- hygiene: cleanliness, dirty clothing, washers and dryers.
-- part of the Desolation Survival plugin.

ix.config.Add("hygieneSystem", true, "Whether or not the hygiene system is active.", nil, {
	category = "survival"
})

ix.config.Add("hygieneDirtRate", 2, "Dirt points gained per minute by clothing lying on the ground.", nil, {
	data = {min = 0, max = 60, decimals = 2},
	category = "survival"
})

ix.config.Add("hygieneDirtyPoint", 50, "Dirt level at which a clothing item counts as dirty.", nil, {
	data = {min = 0, max = 100, decimals = 0},
	category = "survival"
})

ix.config.Add("hygieneWearDirtyDrain", 1, "Hygiene lost per minute for each dirty clothing item worn.", nil, {
	data = {min = 0, max = 20, decimals = 2},
	category = "survival"
})

ix.config.Add("hygieneCleanRecover", 0.5, "Hygiene regained per minute while wearing only clean clothing.", nil, {
	data = {min = 0, max = 20, decimals = 2},
	category = "survival"
})

ix.config.Add("hygieneWetPenalty", 25, "Warmth lost while wearing a soaking wet clothing item (scales down as it dries).", nil, {
	data = {min = 0, max = 100, decimals = 0},
	category = "survival"
})

ix.config.Add("hygieneAirDryTime", 900, "Seconds for a soaking wet item to fully air-dry on its own.", nil, {
	data = {min = 0, max = 7200, decimals = 0},
	category = "survival"
})

ix.config.Add("hygieneAirDryDirt", 15, "Dirt left behind when an item air-dries instead of being machine-dried.", nil, {
	data = {min = 0, max = 100, decimals = 0},
	category = "survival"
})

ix.config.Add("hygieneFreshBonus", 10, "Extra warmth from dryer-fresh clothing while it lasts.", nil, {
	data = {min = 0, max = 100, decimals = 0},
	category = "survival"
})

ix.config.Add("hygieneFreshDuration", 300, "Seconds dryer-fresh clothing keeps its warmth bonus.", nil, {
	data = {min = 0, max = 3600, decimals = 0},
	category = "survival"
})

ix.config.Add("hygieneWashTime", 240, "Base seconds a wash cycle takes, scaled by garment type.", nil, {
	data = {min = 1, max = 3600, decimals = 0},
	category = "survival"
})

ix.config.Add("hygieneDryTime", 180, "Base seconds a dry cycle takes, scaled by garment type.", nil, {
	data = {min = 1, max = 3600, decimals = 0},
	category = "survival"
})

ix.config.Add("hygieneMachineCapacity", 3, "How many clothing items a machine can hold at once.", nil, {
	data = {min = 1, max = 10, decimals = 0},
	category = "survival"
})

ix.config.Add("hygieneDoneDisplay", 10, "Seconds a finished machine shows its red done light before returning to green.", nil, {
	data = {min = 1, max = 120, decimals = 0},
	category = "survival"
})

ix.config.Add("hygieneTouchDistance", 12, "How close (units) a clothing item must be to a machine to load by touch.", nil, {
	data = {min = 1, max = 100, decimals = 0},
	category = "survival"
})

ix.config.Add("hygieneMentalityBoost", 2, "Mentality restored when you start a wash or dry cycle.", nil, {
	data = {min = 0, max = 50, decimals = 1},
	category = "survival"
})

ix.char.RegisterVar("hygiene", {
	field = "hygiene",
	fieldType = ix.type.number,
	default = 100,
	isLocal = true,
	bNoDisplay = true
})

ix.hygiene = ix.hygiene or {}

-- ---------------------------------------------------------------------------
-- item condition model (shared). three independent axes, all 0-100:
--   dirt    0 spotless .. 100 filthy (gained on the ground, washed out)
--   wetness 0 dry .. 100 soaking (set by the washer, decays over time)
--   fresh   warmth bonus timer from the dryer (os.time stamp)
-- wetness decays linearly from its last-set value over hygieneAirDryTime
-- seconds; when it reaches zero on its own the item keeps a little dirt
-- (air-drying is no substitute for a proper wash-and-dry).
-- ---------------------------------------------------------------------------
function ix.hygiene.IsClothing(item)
	return item and item.base == "base_clothing"
end

-- how heavy/bulky a garment is, 0..1. drives cycle length: a winter coat
-- takes far longer to wash and dry than a bandana. derived from the item's
-- warmth (bulk) and slot, with an explicit item.weight override taking
-- precedence so individual items can be tuned.
function ix.hygiene.GetGarmentWeight(item)
	if (isnumber(item.weight)) then
		return math.Clamp(item.weight, 0.05, 1)
	end

	local warmth = isnumber(item.warmth) and item.warmth or 0
	local slot = item.slot or "clothing"

	-- small accessories barely add to the load
	if (slot == "eyes" or slot == "face" or slot == "armband" or slot == "belt") then
		return 0.1
	elseif (slot == "hands" or slot == "head") then
		return 0.2 + warmth / 60
	elseif (slot == "kevlar") then
		return 0.5
	end

	-- torso / legs: scale with insulation (bulk). a shirt ~0.3, jacket ~0.5,
	-- winter coat ~0.9. clamp so nothing exceeds a full load unit.
	return math.Clamp(0.25 + warmth / 50, 0.25, 1)
end

-- cycle seconds for one garment in a given machine class.
function ix.hygiene.GetCycleTime(item, class)
	local base = (class == "ix_washer")
		and ix.config.Get("hygieneWashTime", 240)
		or ix.config.Get("hygieneDryTime", 180)

	-- heavier garments take proportionally longer; a full-weight coat runs
	-- the full base time, a light bandana a fraction of it.
	return base * (0.4 + 0.6 * ix.hygiene.GetGarmentWeight(item))
end

function ix.hygiene.GetDirt(item)
	return math.Clamp(item:GetData("dirt", 0) or 0, 0, 100)
end

-- current wetness, derived from the stored level + timestamp so it decays
-- smoothly without needing a per-item timer.
function ix.hygiene.GetWetness(item)
	local level = item:GetData("wetness", 0) or 0

	if (level <= 0) then
		return 0
	end

	local setAt = item:GetData("wetAt", 0) or 0
	local duration = ix.config.Get("hygieneAirDryTime", 900)
	local elapsed = math.max(os.time() - setAt, 0)

	return math.Clamp(level * (1 - elapsed / duration), 0, 100)
end

function ix.hygiene.IsDirty(item)
	return ix.hygiene.GetDirt(item) >= ix.config.Get("hygieneDirtyPoint", 50)
end

function ix.hygiene.IsWet(item)
	return ix.hygiene.GetWetness(item) > 0
end

function ix.hygiene.IsFresh(item)
	local until_ = item:GetData("freshUntil", 0) or 0

	return until_ > os.time()
end

-- condition labels + colors for the tooltip. each axis reports its level.
function ix.hygiene.GetDirtLabel(dirt)
	if (dirt >= 80) then
		return "Filthy", Color(150, 75, 40)
	elseif (dirt >= 50) then
		return "Dirty", Color(190, 130, 70)
	elseif (dirt >= 25) then
		return "Grimy", Color(210, 180, 110)
	elseif (dirt >= 10) then
		return "Worn", Color(200, 200, 160)
	elseif (dirt > 0) then
		return "Slightly dusty", Color(180, 220, 180)
	end

	return "Spotless", Color(120, 230, 120)
end

function ix.hygiene.GetWetLabel(wetness)
	if (wetness >= 75) then
		return "Soaking wet", Color(80, 140, 255)
	elseif (wetness >= 40) then
		return "Wet", Color(110, 170, 255)
	elseif (wetness >= 10) then
		return "Damp", Color(150, 200, 255)
	elseif (wetness > 0) then
		return "Nearly dry", Color(190, 220, 255)
	end

	return "Dry", Color(220, 220, 220)
end

-- effective warmth of a worn item: base insulation, wet items chill you
-- proportionally to how wet they are, dryer-fresh items warm you extra.
function ix.hygiene.GetItemWarmth(item)
	local warmth = item.warmth or 0

	if (!isnumber(warmth)) then
		warmth = 0
	end

	local wetness = ix.hygiene.GetWetness(item)

	if (wetness > 0) then
		warmth = warmth - ix.config.Get("hygieneWetPenalty", 25) * (wetness / 100)
	end

	if (ix.hygiene.IsFresh(item)) then
		warmth = warmth + ix.config.Get("hygieneFreshBonus", 10)
	end

	return warmth
end

if (SERVER) then
	-- set an item's wetness level, stamping the decay start time.
	function ix.hygiene.SetWetness(item, level)
		item:SetData("wetness", math.Clamp(level, 0, 100))
		item:SetData("wetAt", os.time())
	end

	-- machine status for the indicator sprite:
	--   open (green)  idle, ready to load
	--   loading       items inside, waiting for the player to start it
	--   running (blue) cycle in progress
	--   done (red)    cycle finished, items out; reverts to open shortly
	function ix.hygiene.SetStatus(machine, status)
		machine:SetNetVar("status", status)
	end

	-- a machine accepts items while open or loading, up to capacity.
	-- running and done machines are locked.
	function ix.hygiene.CanLoad(machine)
		if (!IsValid(machine)) then
			return false
		end

		local status = machine:GetNetVar("status", "open")

		if (status != "open" and status != "loading") then
			return false
		end

		return #(machine.ixHeldItems or {}) < ix.config.Get("hygieneMachineCapacity", 3)
	end

	-- load a clothing item entity into a machine. the entity is removed
	-- safely (the item instance + database row survive). loading never
	-- starts the cycle: the player starts the machine manually with use.
	function ix.hygiene.LoadItem(machine, entity)
		local item = ix.item.instances[entity.ixItemID]

		if (!item or !ix.hygiene.IsClothing(item) or !ix.hygiene.CanLoad(machine)) then
			return false
		end

		machine.ixHeldItems = machine.ixHeldItems or {}
		table.insert(machine.ixHeldItems, item:GetID())

		entity.ixIsSafe = true
		entity:Remove()

		machine:SetNetVar("loadCount", #machine.ixHeldItems)
		ix.hygiene.SetStatus(machine, "loading")
		machine:EmitSound("buttons/button1.wav", 60, 120, 0.5)

		return true
	end

	-- manually start the cycle for everything currently loaded. duration
	-- is set by the heaviest garment in the load (a coat dictates the
	-- cycle), with a small bump per extra item so a full load runs longer.
	function ix.hygiene.StartCycle(machine, operator)
		local held = machine.ixHeldItems or {}

		if (#held == 0 or machine:GetNetVar("status", "open") == "running") then
			return false
		end

		-- remember who started it so the finished-cycle thought goes to them
		machine.ixOperator = operator

		local class = machine:GetClass()
		local duration = 0

		for _, itemID in ipairs(held) do
			local item = ix.item.instances[itemID]

			if (item) then
				duration = math.max(duration, ix.hygiene.GetCycleTime(item, class))
			end
		end

		duration = duration * (1 + 0.1 * (#held - 1))

		machine:SetNetVar("cycleEnd", CurTime() + duration)
		ix.hygiene.SetStatus(machine, "running")

		-- start click, then the machine's loop for the whole cycle.
		-- CSoundPatch loops the wav natively and Stop() reliably ends it;
		-- repeated EmitSound calls stack instances that StopSound can't
		-- fully kill.
		machine:EmitSound("buttons/lightswitch2.wav", 75, 100, 1)

		local sound, level, volume

		if (class == "ix_washer") then
			sound, level, volume = "ambient/machines/laundry_machine1_amb.wav", 70, 0.8
		else
			-- dryer hum, quieter than the washer
			sound, level, volume = "ambient/machines/machine6.wav", 65, 0.4
		end

		if (machine.ixLoopSound) then
			machine.ixLoopSound:Stop()
		end

		machine.ixLoopSound = CreateSound(machine, sound)

		if (machine.ixLoopSound) then
			machine.ixLoopSound:SetSoundLevel(level)
			machine.ixLoopSound:PlayEx(volume, 100)
		end

		return true
	end

	-- finish a cycle: apply the state change to every loaded item, beep,
	-- pop them all back out, show the red done light for a while.
	function ix.hygiene.FinishCycle(machine)
		local held = machine.ixHeldItems or {}

		machine:SetNetVar("cycleEnd", 0)
		machine:SetNetVar("loadCount", 0)
		machine.ixHeldItems = nil
		machine.ixDoneAt = CurTime() + ix.config.Get("hygieneDoneDisplay", 10)
		ix.hygiene.SetStatus(machine, "done")

		if (machine.ixLoopSound) then
			machine.ixLoopSound:Stop()
			machine.ixLoopSound = nil
		end

		machine:EmitSound("buttons/button1.wav", 75, 100, 1)

		local bWasher = machine:GetClass() == "ix_washer"

		-- finished-cycle thought for whoever started the load
		local operator = machine.ixOperator
		machine.ixOperator = nil

		if (IsValid(operator) and operator:GetCharacter() and ix.thoughts and ix.thoughts.SendEvent) then
			local event = bWasher and "washDone" or "dryDone"
			ix.thoughts.SendEvent(operator, event, operator:GetCharacter():GetMentality())
		end

		local now = os.time()
		local forward = machine:GetAngles():Forward()
		local right = machine:GetAngles():Right()

		for index, itemID in ipairs(held) do
			local item = ix.item.instances[itemID]

			if (item) then
				if (bWasher) then
					-- washed spotless, but soaking wet
					item:SetData("dirt", 0)
					ix.hygiene.SetWetness(item, 100)
					item:SetData("freshUntil", 0)
					item:SetData("airDryDone", false)
				else
					-- machine-dried: fully dry, warm and fresh for a while
					ix.hygiene.SetWetness(item, 0)
					item:SetData("freshUntil", now + ix.config.Get("hygieneFreshDuration", 300))
				end

				-- pop out in front of the machine, spread side to side
				local offset = (index - (#held + 1) / 2) * 18
				local position = machine:GetPos() + forward * 40 + right * offset + Vector(0, 0, 20)
				local entity = item:Spawn(position, Angle(0, machine:GetAngles().y, 0))

				if (IsValid(entity)) then
					-- exempt from auto-load so popped items don't cycle forever
					entity.ixNoAutoLoad = true

					local physics = entity:GetPhysicsObject()

					if (IsValid(physics)) then
						physics:SetVelocity(forward * 120 + right * offset * 2 + Vector(0, 0, 60))
					end
				end
			end
		end
	end

	-- cycle completion + done-light expiry. the loop itself is a
	-- CSoundPatch that repeats the wav natively, so no re-emission upkeep.
	timer.Create("ixHygieneCycles", 0.5, 0, function()
		if (!ix.config.Get("hygieneSystem", true)) then
			return
		end

		for _, class in ipairs({"ix_washer", "ix_dryer"}) do
			for _, machine in ipairs(ents.FindByClass(class)) do
				local status = machine:GetNetVar("status", "open")

				if (status == "running") then
					if (CurTime() >= machine:GetNetVar("cycleEnd", 0)) then
						ix.hygiene.FinishCycle(machine)
					end
				elseif (status == "done" and machine.ixDoneAt and CurTime() >= machine.ixDoneAt) then
					-- done light timed out: machine is available again
					machine.ixDoneAt = nil
					ix.hygiene.SetStatus(machine, "open")
				end
			end
		end
	end)

	-- touching a clothing item against a machine loads it. the item
	-- entity's physics contacts the machine hull; a proximity sweep on a
	-- short timer catches items resting against it too, so a gentle touch
	-- or a dropped item that settles nearby both load.
	timer.Create("ixHygieneTouchLoad", 0.25, 0, function()
		if (!ix.config.Get("hygieneSystem", true)) then
			return
		end

		local machines = {}

		for _, class in ipairs({"ix_washer", "ix_dryer"}) do
			for _, machine in ipairs(ents.FindByClass(class)) do
				if (ix.hygiene.CanLoad(machine)) then
					machines[#machines + 1] = machine
				end
			end
		end

		if (#machines == 0) then
			return
		end

		for _, entity in ipairs(ents.FindByClass("ix_item")) do
			if (entity.ixNoAutoLoad) then
				continue
			end

			local item = ix.item.instances[entity.ixItemID]

			if (!item or !ix.hygiene.IsClothing(item)) then
				continue
			end

			for _, machine in ipairs(machines) do
				-- surface-to-surface gap, not center distance. NearestPoint
				-- measures from the item's origin to the machine hull; the
				-- item model has real extent (a clothing box is ~28 units
				-- radius), so subtract its bounding radius to get the gap
				-- between the two surfaces. negative = overlapping/touching.
				local closest = machine:NearestPoint(entity:GetPos())
				local gap = closest:Distance(entity:GetPos()) - entity:BoundingRadius()
				local touchDist = ix.config.Get("hygieneTouchDistance", 12)

				if (gap <= touchDist) then
					if (ix.hygiene.LoadItem(machine, entity)) then
						break
					end
				end
			end
		end
	end)

	-- air-drying: wetness decays on its own (GetWetness derives it from the
	-- timestamp). when an item finishes air-drying, it keeps a little dirt
	-- instead of being fully clean. checked on a slow sweep over all items.
	timer.Create("ixHygieneAirDry", 15, 0, function()
		if (!ix.config.Get("hygieneSystem", true)) then
			return
		end

		local airDryDirt = ix.config.Get("hygieneAirDryDirt", 15)

		for _, item in pairs(ix.item.instances) do
			if (ix.hygiene.IsClothing(item) and (item:GetData("wetness", 0) or 0) > 0
				and !item:GetData("airDryDone", false)) then
				if (ix.hygiene.GetWetness(item) <= 0) then
					-- fully air-dried: settle at zero wetness, leave residue
					item:SetData("wetness", 0)
					item:SetData("airDryDone", true)
					item:SetData("dirt", math.max(ix.hygiene.GetDirt(item), airDryDirt))
				end
			end
		end
	end)

	-- dropped clothing lying on the ground gradually gets dirty
	timer.Create("ixHygieneDirt", 10, 0, function()
		if (!ix.config.Get("hygieneSystem", true)) then
			return
		end

		local gain = ix.config.Get("hygieneDirtRate", 2) / 6  -- per 10s tick

		for _, entity in ipairs(ents.FindByClass("ix_item")) do
			local item = ix.item.instances[entity.ixItemID]

			if (item and ix.hygiene.IsClothing(item)) then
				local dirt = math.Clamp(ix.hygiene.GetDirt(item) + gain, 0, 100)
				item:SetData("dirt", dirt, nil, true)
				entity:SetNetVar("data", item.data)
			end
		end
	end)

	-- hygiene: wearing dirty clothes drags you down (and you stink); clean
	-- clothes let you recover slowly. stink thoughts fire while filthy.
	local nextStink = {}
	-- previous hygiene value per player, for threshold-crossing thoughts
	local lastHygiene = {}

	timer.Create("ixHygieneDrift", 5, 0, function()
		if (!ix.config.Get("hygieneSystem", true)) then
			return
		end

		local dirtyDrain = ix.config.Get("hygieneWearDirtyDrain", 1) / 12  -- per 5s
		local cleanRecover = ix.config.Get("hygieneCleanRecover", 0.5) / 12

		for _, client in ipairs(player.GetAll()) do
			local character = client:GetCharacter()

			if (!character or !client:Alive()) then
				continue
			end

			local dirtyCount = 0
			local wornCount = 0

			if (ix.clothing and ix.clothing.GetEquipped) then
				for _, item in ipairs(ix.clothing.GetEquipped(client)) do
					wornCount = wornCount + 1

					if (ix.hygiene.IsDirty(item)) then
						dirtyCount = dirtyCount + 1
					end
				end
			end

			local hygiene = character:GetHygiene() or 100

			if (dirtyCount > 0) then
				hygiene = math.Clamp(hygiene - dirtyDrain * dirtyCount, 0, 100)
			elseif (wornCount > 0) then
				hygiene = math.Clamp(hygiene + cleanRecover, 0, 100)
			end

			character:SetHygiene(hygiene)

			-- threshold-crossing thoughts: fire once when cleanliness drops
			-- down through 70%, 40%, then 10%. tracked per player so each
			-- band triggers a single thought, not a repeat every tick.
			local previous = lastHygiene[client]
			lastHygiene[client] = hygiene

			if (previous and ix.thoughts and ix.thoughts.SendEvent) then
				local event

				if (previous > 70 and hygiene <= 70) then
					event = "hygieneDirty"
				elseif (previous > 40 and hygiene <= 40) then
					event = "hygieneFilthy"
				elseif (previous > 10 and hygiene <= 10) then
					event = "hygieneVile"
				end

				if (event) then
					ix.thoughts.SendEvent(client, event, hygiene)
				end
			end

			-- stink thoughts while dirty clothes are on you or you're filthy
			if ((dirtyCount > 0 or hygiene < 40) and ix.thoughts and ix.thoughts.Send) then
				local now = CurTime()

				if (!nextStink[client] or now >= nextStink[client]) then
					nextStink[client] = now + math.Rand(60, 120)

					local pool = {
						"I stink. I can smell myself.",
						"These clothes are filthy. I need to wash them.",
						"I need a wash. I feel grimy.",
						"The smell's coming off me. I know it is.",
						"Dirty clothes, dirty skin. I need to sort this out.",
						"I'd keep my distance from me too."
					}

					ix.thoughts.Send(client, hygiene, pool[math.random(#pool)])
				end
			end
		end
	end)

	hook.Add("PlayerDisconnected", "ixHygieneCleanup", function(client)
		nextStink[client] = nil
		lastHygiene[client] = nil
	end)

	hook.Add("PlayerLoadedCharacter", "ixHygieneInit", function(client, character)
		if (character:GetHygiene() == nil) then
			character:SetHygiene(100)
		end
	end)
else
	-- colored condition rows in the item tooltip: cleanliness level,
	-- wetness level, and the dryer-fresh bonus while it lasts.
	hook.Add("PopulateItemTooltip", "ixHygieneCondition", function(tooltip, item)
		if (!ix.hygiene.IsClothing(item) or !ix.config.Get("hygieneSystem", true)) then
			return
		end

		local dirt = ix.hygiene.GetDirt(item)
		local dirtLabel, dirtColor = ix.hygiene.GetDirtLabel(dirt)
		local row = tooltip:AddRow("ixHygieneDirt")
		row:SetText("Condition: " .. dirtLabel)
		row:SetTextColor(dirtColor)
		row:SizeToContents()

		local wetness = ix.hygiene.GetWetness(item)
		local wetLabel, wetColor = ix.hygiene.GetWetLabel(wetness)
		local wetRow = tooltip:AddRow("ixHygieneWet")
		wetRow:SetText(wetLabel)
		wetRow:SetTextColor(wetColor)
		wetRow:SizeToContents()

		if (ix.hygiene.IsFresh(item)) then
			local freshRow = tooltip:AddRow("ixHygieneFresh")
			freshRow:SetText("Fresh from the dryer (+" .. ix.config.Get("hygieneFreshBonus", 10) .. " warmth)")
			freshRow:SetTextColor(Color(255, 190, 90))
			freshRow:SizeToContents()
		end
	end)

	-- hygiene alert: pings the hygiene icon each time cleanliness crosses
	-- down through 70%, 40%, then 10%. non-persistent, like the needs.
	ix.survival = ix.survival or {}
	ix.survival.alerts = ix.survival.alerts or {}

	local hygieneDef = {
		material = Material("vectorerror/icons/hygiene.png", "smooth"),
		thresholds = {0.7, 0.4, 0.1},
		order = 3.7,
		GetValue = function()
			local character = LocalPlayer():GetCharacter()

			if (!character or !ix.config.Get("hygieneSystem", true)) then
				return false
			end

			return ix.survival.Clamp(character:GetHygiene() or 100) / 100
		end
	}

	ix.survival.alerts["hygiene"] = hygieneDef

	if (IsValid(ix.gui.bars) and ix.gui.bars.AddAlert) then
		ix.gui.bars:AddAlert("hygiene", hygieneDef.material, hygieneDef.thresholds, hygieneDef.GetValue, hygieneDef.order)
	end
end
