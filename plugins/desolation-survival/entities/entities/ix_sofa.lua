AddCSLuaFile()

ENT.Type = "anim"
ENT.PrintName = "Sofa"
ENT.Category = "Desolation"
ENT.Spawnable = true
ENT.AdminOnly = true
ENT.PhysgunDisable = true
ENT.bNoPersist = true

-- selectable sofa models (context menu -> Sofa Model). indices are stable:
-- the chosen index is networked, so keep the order fixed.
ENT.Models = {
	"models/props_c17/FurnitureCouch001a.mdl",
	"models/props_interiors/Furniture_Couch01a.mdl",
	"models/props_c17/FurnitureCouch001c.mdl",
	"models/props_c17/FurnitureCouch001b.mdl",
	"models/props_c17/furniturecouch003c.mdl",
	"models/props_c17/furniturecouch003a.mdl",
	"models/props_vehicles/car001a_hatchback_couch.mdl"
}

-- variant labels are generated from the model count (1, 2, 3, ...)
function ENT:GetModelName(index)
	return tostring(index)
end

function ENT:GetSofaModel()
	return self:GetNetVar("sofaModel", 1)
end

if (SERVER) then
	function ENT:Initialize()
		self:SetModel(self.Models[self:GetSofaModel()] or self.Models[1])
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
		local sofa = ents.Create("ix_sofa")

		sofa:SetPos(trace.HitPos + Vector(0, 0, 8))
		sofa:SetAngles(Angle(0, (sofa:GetPos() - client:GetPos()):Angle().y - 180, 0))
		sofa:Spawn()
		sofa:Activate()

		return sofa
	end

	function ENT:Use(client)
		if (ix.furniture and ix.furniture.Enter) then
			ix.furniture.Enter(client, self)
		end
	end

	-- switch the sofa's model; re-freezes physics after the model swap
	function ENT:SetSofaModel(index)
		index = math.Clamp(tonumber(index) or 1, 1, #self.Models)

		self:SetNetVar("sofaModel", index)
		self:SetModel(self.Models[index])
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
		self.ixLastSofaModel = self.Models[self:GetSofaModel()] or self.Models[1]
		self:SetModel(self.ixLastSofaModel)
	end

	-- keep the clientside model in sync with the networked choice
	function ENT:Think()
		local model = self.Models[self:GetSofaModel()]

		if (model and model != self.ixLastSofaModel) then
			self.ixLastSofaModel = model
			self:SetModel(model)
		end
	end
end

-- ---------------------------------------------------------------------------
-- context menu: right-click a sofa -> Sofa Model -> pick a variant.
-- uses the sandbox properties channel (MsgStart/MsgEnd -> Receive), the
-- same mechanism helix's vendor/container properties use.
-- ---------------------------------------------------------------------------
properties.Add("sofa_model", {
	MenuLabel = "Sofa Model",
	Order = 901,
	MenuIcon = "icon16/image_edit.png",

	Filter = function(self, entity, client)
		if (!IsValid(entity)) then return false end
		if (entity:GetClass() != "ix_sofa") then return false end
		if (!gamemode.Call("CanProperty", client, "sofa_model", entity)) then return false end

		return true
	end,

	MenuOpen = function(self, option, entity, trace)
		local submenu = option:AddSubMenu()

		for index in ipairs(entity.Models) do
			local item = submenu:AddOption(entity:GetModelName(index), function()
				self:Action(entity, index)
			end)

			if (entity:GetSofaModel() == index) then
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

		if (!IsValid(entity) or entity:GetClass() != "ix_sofa") then return end
		if (!self:Filter(entity, client)) then return end
		if (entity:GetPos():DistToSqr(client:GetPos()) > 262144) then return end

		entity:SetSofaModel(index)
	end
})
