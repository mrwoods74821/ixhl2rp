AddCSLuaFile()

ENT.Type = "anim"
ENT.PrintName = "Bed"
ENT.Category = "Desolation"
ENT.Spawnable = true
ENT.AdminOnly = true
ENT.PhysgunDisable = true
ENT.bNoPersist = true

-- selectable bed models (context menu -> Bed Model). indices are stable:
-- the chosen index is networked, so keep the order fixed.
ENT.Models = {
	"models/props/gg_vietnam/dirty_mattress03.mdl",
	"models/props/hr_massive/survival_mattress/survival_mattress_01.mdl",
	"models/props_equipment/sleeping_bag2.mdl",
	"models/props_interiors/bed.mdl",
	"models/props_c17/furnituremattress001a.mdl",
	"models/props_c17/furnituremattress001b.mdl"
}

-- variant labels are generated from the model count (1, 2, 3, ...)
function ENT:GetModelName(index)
	return tostring(index)
end

-- some models are authored facing sideways; rotate them 90 degrees on
-- spawn/swap so they line up with the rest. keyed by model index.
ENT.ModelYawOffset = {
	[2] = 90, -- Survival Mattress
	[4] = 90  -- Bed
}

function ENT:GetBedModel()
	return self:GetNetVar("bedModel", 1)
end

function ENT:GetModelYawOffset(index)
	return self.ModelYawOffset[index or self:GetBedModel()] or 0
end

if (SERVER) then
	function ENT:Initialize()
		self:SetModel(self.Models[self:GetBedModel()] or self.Models[1])
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetSolid(SOLID_VPHYSICS)
		self:SetUseType(SIMPLE_USE)

		local physics = self:GetPhysicsObject()

		if (IsValid(physics)) then
			physics:EnableMotion(false)
			physics:Sleep()
		end
	end

	function ENT:SpawnFunction(client, trace)
		local bed = ents.Create("ix_bed")

		bed:SetPos(trace.HitPos + Vector(0, 0, -2))
		bed:SetAngles(Angle(0, (bed:GetPos() - client:GetPos()):Angle().y - 180 + bed:GetModelYawOffset(), 0))
		bed:Spawn()
		bed:Activate()

		return bed
	end

	function ENT:Use(client)
		if (ix.furniture and ix.furniture.Enter) then
			ix.furniture.Enter(client, self)
		end
	end

	-- switch the bed's model; re-freezes physics after the model swap.
	-- preserves the bed's placed facing and adds the model's yaw offset.
	function ENT:SetBedModel(index)
		index = math.Clamp(tonumber(index) or 1, 1, #self.Models)

		local oldIndex = self:GetBedModel()
		local angles = self:GetAngles()
		angles.y = angles.y - self:GetModelYawOffset(oldIndex) + self:GetModelYawOffset(index)

		self:SetNetVar("bedModel", index)
		self:SetModel(self.Models[index])
		self:SetAngles(angles)
		self:PhysicsInit(SOLID_VPHYSICS)
		self:SetSolid(SOLID_VPHYSICS)

		local physics = self:GetPhysicsObject()

		if (IsValid(physics)) then
			physics:EnableMotion(false)
			physics:Sleep()
		end
	end
else
	function ENT:Initialize()
		self.ixLastBedModel = self.Models[self:GetBedModel()] or self.Models[1]
		self:SetModel(self.ixLastBedModel)
	end

	-- keep the clientside model in sync with the networked choice
	function ENT:Think()
		local model = self.Models[self:GetBedModel()]

		if (model and model != self.ixLastBedModel) then
			self.ixLastBedModel = model
			self:SetModel(model)
		end
	end
end

-- ---------------------------------------------------------------------------
-- context menu: right-click a bed -> Bed Model -> pick a variant.
-- uses the sandbox properties channel (MsgStart/MsgEnd -> Receive), the
-- same mechanism helix's vendor/container properties use.
-- ---------------------------------------------------------------------------
properties.Add("bed_model", {
	MenuLabel = "Bed Model",
	Order = 900,
	MenuIcon = "icon16/image_edit.png",

	Filter = function(self, entity, client)
		if (!IsValid(entity)) then return false end
		if (entity:GetClass() != "ix_bed") then return false end
		if (!gamemode.Call("CanProperty", client, "bed_model", entity)) then return false end

		return true
	end,

	MenuOpen = function(self, option, entity, trace)
		local submenu = option:AddSubMenu()

		for index in ipairs(entity.Models) do
			local item = submenu:AddOption(entity:GetModelName(index), function()
				self:Action(entity, index)
			end)

			if (entity:GetBedModel() == index) then
				item:SetChecked(true)
			end
		end
	end,

	Action = function(self, entity, index)
		self:MsgStart()
			net.WriteEntity(entity)
			net.WriteUInt(index, 4)
		self:MsgEnd()
	end,

	Receive = function(self, length, client)
		local entity = net.ReadEntity()
		local index = net.ReadUInt(4)

		if (!IsValid(entity) or entity:GetClass() != "ix_bed") then return end
		if (!self:Filter(entity, client)) then return end
		if (entity:GetPos():DistToSqr(client:GetPos()) > 262144) then return end

		entity:SetBedModel(index)
	end
})
