local PLUGIN = PLUGIN

-- ---------------------------------------------------------------------------
-- furniture resting: beds and sofas position the character on them and force
-- a lying animation. reuses the act system's sequence + camera machinery
-- (actEnterAngle / ForceSequence / ixActEnter) so movement lock, third-person
-- camera and jump-to-exit all behave exactly like a normal act.
--
-- sleeping restores fatigue while resting. the surface quality sets the
-- regen rate (bed > sofa > ground) via the ixSleeping net var, which the
-- survival drain loop reads. ground sleep is an emergency option from the
-- F1 menu: it uses the bed animations and has no get-up animation.
-- ---------------------------------------------------------------------------
ix.furniture = ix.furniture or {}

-- animation sequences + sleep surface per furniture class. bed picks one
-- of its sequences at random. heightOffset lowers the player relative to
-- the furniture's top so the lying pose sinks into the surface (sofas have
-- tall backs/arms that inflate the AABB, so they need a much bigger drop).
ix.furniture.surfaces = {
	ix_bed = {sequences = {"d1_town05_wounded_idle_1", "d1_town05_wounded_idle_2"}, surface = "bed", heightOffset = -4},
	ix_sofa = {sequences = {"laycouch1"}, surface = "sofa", heightOffset = -34}
}

if (SERVER) then
	util.AddNetworkString("ixFurnitureExit")
	util.AddNetworkString("ixFurnitureGroundSleep")

	-- common guard: can this player start resting right now?
	local function CanRest(client)
		if (!IsValid(client) or !client:Alive()) then
			return false
		end

		if (client:GetNetVar("actEnterAngle")) then
			client:NotifyLocalized("notNow")

			return false
		end

		return true
	end

	-- start an untimed lying sequence and lock the player into the act camera
	local function StartRest(client, sequence, surface)
		client.ixUntimedSequence = true
		client:ForceSequence(sequence, nil, 0)
		client:SetNetVar("ixSleeping", surface)

		-- record when sleep began so waking can report the duration
		client.ixSleepStart = CurTime()

		if (ix.thoughts and ix.thoughts.OnSleepStart) then
			ix.thoughts.OnSleepStart(client)
		end

		net.Start("ixActEnter")
			net.WriteBool(true) -- idle -> third-person camera
		net.Send(client)

		client.ixNextAct = CurTime() + 4
	end

	-- place the character on a bed/sofa and start its lying animation.
	function ix.furniture.Enter(client, entity)
		if (!IsValid(client) or !IsValid(entity)) then
			return false
		end

		-- pressing use on the furniture you're already resting on exits it
		-- (same animated get-up as spacebar)
		if (client.ixFurnitureEntity == entity) then
			ix.furniture.Exit(client)

			return true
		end

		if (!CanRest(client)) then
			return false
		end

		-- one occupant per piece of furniture
		if (IsValid(entity.ixFurnitureUser)) then
			client:Notify("This is already occupied.")

			return false
		end

		local info = ix.furniture.surfaces[entity:GetClass()]

		if (!info) then
			return false
		end

		local sequence = info.sequences[math.random(#info.sequences)]

		-- verify the model actually has the sequence before committing
		if (client:LookupSequence(sequence) <= 0) then
			client:NotifyLocalized("modelNoSeq")

			return false
		end

		-- position the character on top of the furniture, facing its forward
		local mins, maxs = entity:WorldSpaceAABB()
		local center = (mins + maxs) * 0.5
		local angles = entity:GetAngles()

		client.ixOldPosition = client:GetPos()
		client:SetPos(Vector(center.x, center.y, maxs.z + 2 + (info.heightOffset or 0)))
		client:SetAngles(Angle(0, angles.y, 0))
		client:SetNetVar("actEnterAngle", client:GetAngles())

		entity.ixFurnitureUser = client
		client.ixFurnitureEntity = entity
		client.ixFurnitureSurface = info.surface
		client.ixFurnitureGround = nil

		StartRest(client, sequence, info.surface)

		-- bed foley on getting in (beds only; sofas stay silent)
		if (entity:GetClass() == "ix_bed") then
			entity:EmitSound("foley/bed/bed_enter.wav")
		end

		return true
	end

	-- is the ground under the player flat enough to lie down on? samples a
	-- small grid of downward traces and requires every hit normal to point
	-- nearly straight up and the heights to be consistent.
	function ix.furniture.IsFlatGround(client)
		local origin = client:GetPos()
		local baseZ
		local up = Vector(0, 0, 1)

		for _, offset in ipairs({
			Vector(0, 0, 0), Vector(14, 0, 0), Vector(-14, 0, 0),
			Vector(0, 14, 0), Vector(0, -14, 0)
		}) do
			local start = origin + offset + Vector(0, 0, 16)
			local trace = util.TraceLine({
				start = start,
				endpos = start - Vector(0, 0, 48),
				filter = client
			})

			if (!trace.Hit or trace.HitSky) then
				return false
			end

			-- surface must be near-horizontal (normal within ~25 degrees of up)
			if (trace.HitNormal:Dot(up) < 0.9) then
				return false
			end

			if (!baseZ) then
				baseZ = trace.HitPos.z
			elseif (math.abs(trace.HitPos.z - baseZ) > 6) then
				return false
			end
		end

		return true
	end

	-- emergency sleep on flat ground: bed animations, no furniture entity,
	-- no get-up animation. restores the least fatigue.
	function ix.furniture.GroundSleep(client)
		if (!CanRest(client)) then
			return false
		end

		if (!client:OnGround()) then
			client:Notify("You need to be on the ground to sleep.")

			return false
		end

		if (!ix.furniture.IsFlatGround(client)) then
			client:Notify("The ground here is too uneven to sleep on.")

			return false
		end

		local info = ix.furniture.surfaces.ix_bed
		local sequence = info.sequences[math.random(#info.sequences)]

		if (client:LookupSequence(sequence) <= 0) then
			client:NotifyLocalized("modelNoSeq")

			return false
		end

		client.ixOldPosition = client:GetPos()
		client:SetNetVar("actEnterAngle", client:GetAngles())

		client.ixFurnitureEntity = nil
		client.ixFurnitureSurface = "ground"
		client.ixFurnitureGround = true

		StartRest(client, sequence, "ground")

		return true
	end

	-- stop resting: play the get-up animation first (furniture only), then
	-- restore control and move the character off once it finishes. ground
	-- sleep skips the exit animation entirely.
	function ix.furniture.Exit(client)
		if (!IsValid(client)) then
			return
		end

		-- already getting up
		if (client.ixFurnitureExiting) then
			return
		end

		local entity = client.ixFurnitureEntity

		-- bed foley on getting out (beds only; ground sleep stays silent)
		if (IsValid(entity) and entity:GetClass() == "ix_bed") then
			entity:EmitSound("foley/bed/bed_exit.wav")
		end

		if (IsValid(entity) and entity.ixFurnitureUser == client) then
			entity.ixFurnitureUser = nil
		end

		client.ixFurnitureEntity = nil
		client.ixUntimedSequence = nil
		client:SetNetVar("ixSleeping")

		local bGround = client.ixFurnitureGround
		client.ixFurnitureGround = nil
		client.ixFurnitureSurface = nil

		local exitSequence = "laycouch1_exit"

		-- furniture: play the get-up animation if the model has it; control
		-- stays locked until it finishes. ground: leave immediately.
		if (!bGround and client:LookupSequence(exitSequence) > 0) then
			client.ixFurnitureExiting = true

			client:ForceSequence(exitSequence, function()
				ix.furniture.FinishExit(client)
			end)
		else
			client:LeaveSequence()
			ix.furniture.FinishExit(client)
		end
	end

	-- restore control and step the character off the furniture. runs after
	-- the exit animation completes (or immediately for ground sleep).
	function ix.furniture.FinishExit(client)
		if (!IsValid(client)) then
			return
		end

		client.ixFurnitureExiting = nil
		client:SetNetVar("actEnterAngle")

		-- waking thought, keyed by how long the player slept
		if (client.ixSleepStart and ix.thoughts and ix.thoughts.OnWake) then
			ix.thoughts.OnWake(client, CurTime() - client.ixSleepStart)
		end

		client.ixSleepStart = nil

		net.Start("ixActLeave")
		net.Send(client)

		if (client.ixOldPosition) then
			client:SetPos(client.ixOldPosition)
			client.ixOldPosition = nil
		end
	end

	net.Receive("ixFurnitureExit", function(length, client)
		if (client.ixFurnitureEntity or client.ixFurnitureGround) then
			ix.furniture.Exit(client)
		end
	end)

	net.Receive("ixFurnitureGroundSleep", function(length, client)
		ix.furniture.GroundSleep(client)
	end)

	-- spacebar/jump runs the act plugin's ExitAct command, whose OnRun calls
	-- LeaveSequence directly (instant stand-up, no get-up animation). the
	-- command is looked up dynamically in ix.command.list, so override its
	-- OnRun to route furniture users through our animated Exit instead.
	-- normal acts fall through to the original handler untouched.
	--
	-- IMPORTANT: ExitAct is registered in PostSetupActs, which runs from the
	-- act plugin's InitializedPlugins hook -- AFTER all schema plugins load.
	-- wrapping at include time finds no command; defer to our own
	-- InitializedPlugins hook (schema plugins register after helix plugins,
	-- so this fires after the act plugin's).
	hook.Add("InitializedPlugins", "ixFurnitureExitActWrap", function()
		local exitAct = ix.command.list["exitact"]

		if (!exitAct) then
			return
		end

		local originalOnRun = exitAct.OnRun

		exitAct.OnRun = function(command, client, ...)
			if (client.ixFurnitureEntity or client.ixFurnitureGround) then
				ix.furniture.Exit(client)

				return
			end

			return originalOnRun(command, client, ...)
		end
	end)

	-- free the furniture / stop sleeping if the occupant dies or disconnects
	hook.Add("PlayerDeath", "ixFurnitureClearDeath", function(client)
		if (client.ixFurnitureEntity or client.ixFurnitureGround) then
			ix.furniture.Exit(client)
		end
	end)

	hook.Add("PlayerDisconnected", "ixFurnitureClearDisconnect", function(client)
		local entity = client.ixFurnitureEntity

		if (IsValid(entity) and entity.ixFurnitureUser == client) then
			entity.ixFurnitureUser = nil
		end
	end)
end
