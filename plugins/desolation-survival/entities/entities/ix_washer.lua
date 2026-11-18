AddCSLuaFile()

ENT.Type = "anim"
ENT.PrintName = "Washing Machine"
ENT.Category = "Desolation"
ENT.Spawnable = true
ENT.AdminOnly = true
ENT.PhysgunDisable = true
ENT.bNoPersist = true

ENT.Model = "models/props_wasteland/laundry_dryer002.mdl"

if (SERVER) then
	function ENT:Initialize()
		self:SetModel(self.Model)
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetSolid(SOLID_VPHYSICS)
		self:SetUseType(SIMPLE_USE)
		self:SetNetVar("status", "open")

		local physics = self:GetPhysicsObject()

		if (IsValid(physics)) then
			physics:EnableMotion(false)
			physics:Sleep()
		end
	end

	function ENT:SpawnFunction(client, trace)
		local washer = ents.Create("ix_washer")
		washer:SetPos(trace.HitPos + Vector(0, 0, 2))
		washer:SetAngles(Angle(0, (washer:GetPos() - client:GetPos()):Angle().y - 180, 0))
		washer:Spawn()
		washer:Activate()

		return washer
	end

	function ENT:Use(client)
		local status = self:GetNetVar("status", "open")

		if (status == "running") then
			client:Notify("The washer is running.")
		elseif (status == "done") then
			client:Notify("The cycle just finished. Give it a moment.")
		elseif (self.ixHeldItems and #self.ixHeldItems > 0) then
			-- loaded: pressing use starts the cycle
			if (ix.hygiene.StartCycle(self, client)) then
				client:Notify("Washer started (" .. #self.ixHeldItems .. " item(s)).")

				local character = client:GetCharacter()

				if (character and ix.mentality) then
					ix.mentality.Adjust(client, ix.config.Get("hygieneMentalityBoost", 2))
				end
			end
		else
			client:Notify("Place up to three items inside, then use to start.")
		end
	end

	-- if the machine is removed mid-cycle, drop the held items back out
	function ENT:OnRemove()
		if (self.ixLoopSound) then
			self.ixLoopSound:Stop()
			self.ixLoopSound = nil
		end

		if (!ix.shuttingDown and self.ixHeldItems) then
			for _, itemID in ipairs(self.ixHeldItems) do
				local item = ix.item.instances[itemID]

				if (item) then
					item:Spawn(self:GetPos() + Vector(0, 0, 20))
				end
			end
		end
	end
else
	-- the laundry visual: fabric-wrapped bags tumbling inside the drum.
	-- one bag per loaded item (up to 3); a fuller load means smaller bags
	-- spaced around the drum, all rolling about the drum axis together.
	-- a single garment reads as one modest bundle, not a stuffed sack.
	function ENT:Think()
		local count = self:GetNetVar("loadCount", 0)

		self.ixLaundry = self.ixLaundry or {}

		-- spawn bags as items are loaded
		while (count > 0 and #self.ixLaundry < count) do
			local laundry = ClientsideModel("models/props_junk/garbage_bag001a.mdl")

			if (IsValid(laundry)) then
				laundry:SetMaterial("models/props_c17/FurnitureFabric003a")
				laundry:SetNoDraw(true)
				table.insert(self.ixLaundry, laundry)
			else
				break
			end
		end

		-- remove bags when the load empties (cycle finished)
		while (#self.ixLaundry > count) do
			local laundry = table.remove(self.ixLaundry)

			if (IsValid(laundry)) then
				laundry:Remove()
			end
		end

		if (#self.ixLaundry > 0) then
			local mins, maxs = self:OBBMins(), self:OBBMaxs()
			local drumCenter = Vector(
				(mins.x + maxs.x) * 0.5,
				(mins.y + maxs.y) * 0.5,
				mins.z + (maxs.z - mins.z) * 0.6
			)

			-- one garment: a single modest bundle. more items: smaller
			-- bundles so the whole load still fits the drum.
			local scale = (#self.ixLaundry == 1) and 0.9 or 0.65
			local axis = self:GetAngles():Forward()
			local up = self:GetAngles():Up()
			local right = self:GetAngles():Right()
			-- the wheel only turns while the cycle runs. loaded-but-idle
			-- bags sit still at their current angle; the angle accumulates
			-- per frame so starting/stopping never jumps the wheel.
			if (self:GetNetVar("status", "open") == "running") then
				self.ixWheelAngle = (self.ixWheelAngle or 0) + FrameTime() * 360
			end

			local spin = self.ixWheelAngle or 0
			-- every load rides the wheel: a real orbit radius so the bags
			-- travel a visible circle, single item included.
			local drumRadius = 10

			for index, laundry in ipairs(self.ixLaundry) do
				if (IsValid(laundry)) then
					laundry:SetModelScale(scale)

					-- the load is a rigid wheel. its face points forward/backward
					-- (through the machine's door), so the circle lies in the
					-- forward/up plane and the wheel turns about the right axis.
					-- each bag sits at its own phase and its orientation rotates
					-- by the SAME angle, so the whole wheel turns together: bags
					-- are carried around the circle and roll with it.
					local phase = (index - 1) / #self.ixLaundry * 360
					local wheelAngle = spin + phase
					local orbit = math.rad(wheelAngle)
					local bagPos = drumCenter
						+ up * (math.cos(orbit) * drumRadius)
						+ axis * (math.sin(orbit) * drumRadius)

					local angles = Angle(self:GetAngles())
					angles:RotateAroundAxis(right, wheelAngle)

					laundry:SetPos(self:LocalToWorld(bagPos))
					laundry:SetAngles(angles)
				end
			end
		end

		self:NextThink(CurTime())

		return true
	end

	function ENT:Draw()
		self:DrawModel()

		-- normal depth testing: the bags are occluded by the machine
		-- shell and the world like any other prop
		for _, laundry in ipairs(self.ixLaundry or {}) do
			if (IsValid(laundry)) then
				laundry:DrawModel()
			end
		end
	end

	function ENT:OnRemove()
		for _, laundry in ipairs(self.ixLaundry or {}) do
			if (IsValid(laundry)) then
				laundry:Remove()
			end
		end
	end
end
