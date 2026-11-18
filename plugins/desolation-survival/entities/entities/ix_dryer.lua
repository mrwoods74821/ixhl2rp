AddCSLuaFile()

ENT.Type = "anim"
ENT.PrintName = "Dryer"
ENT.Category = "Desolation"
ENT.Spawnable = true
ENT.AdminOnly = true
ENT.PhysgunDisable = true
ENT.bNoPersist = true

ENT.Model = "models/props_wasteland/laundry_dryer001.mdl"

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
		local dryer = ents.Create("ix_dryer")
		dryer:SetPos(trace.HitPos + Vector(0, 0, 2))
		dryer:SetAngles(Angle(0, (dryer:GetPos() - client:GetPos()):Angle().y - 180, 0))
		dryer:Spawn()
		dryer:Activate()

		return dryer
	end

	function ENT:Use(client)
		local status = self:GetNetVar("status", "open")

		if (status == "running") then
			client:Notify("The dryer is running.")
		elseif (status == "done") then
			client:Notify("The cycle just finished. Give it a moment.")
		elseif (self.ixHeldItems and #self.ixHeldItems > 0) then
			-- loaded: pressing use starts the cycle
			if (ix.hygiene.StartCycle(self, client)) then
				client:Notify("Dryer started (" .. #self.ixHeldItems .. " item(s)).")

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
	function ENT:Draw()
		self:DrawModel()
	end
end
