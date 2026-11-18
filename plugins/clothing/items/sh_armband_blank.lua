ITEM.name = "Blank Armband"
ITEM.description = "A plain armband. With some spray paint, it could bear a mark."
ITEM.category = "Clothing"
ITEM.model = "models/props_junk/cardboard_box004a.mdl"
ITEM.weight = 0.05
ITEM.width = 1
ITEM.height = 1
ITEM.base = "base_clothing"

ITEM.slot = "armband"

-- armband bodygroup: 2 = blank, 1 = resistance (spray-painted)
ITEM.bodyGroups = {
	["armband"] = 2
}

-- the armband guards the left arm
ITEM.protection = {
	[HITGROUP_LEFTARM] = 0.15
}

-- the worn armband reflects whether it has been painted
function ITEM:GetBodyGroups(client)
	return {
		["armband"] = self:GetData("painted", false) and 1 or 2
	}
end

-- rename once painted, then apply the base clothing's graded hygiene suffix
function ITEM:GetName()
	local base = ix.item.Get("base_clothing")

	if (self:GetData("painted", false)) then
		if (base and base.GetName) then
			local saved = self.name
			self.name = "Resistance Armband"
			local result = base.GetName(self)
			self.name = saved

			return result
		end

		return "Resistance Armband"
	end

	if (base and base.GetName) then
		return base.GetName(self)
	end

	return self.name
end

function ITEM:GetDescription()
	if (self:GetData("painted", false)) then
		return "An armband bearing the mark of the resistance."
	end

	return self.description
end

-- use a spray paint item on this armband (drag the spray onto it) to paint
-- the resistance mark: bodygroup 2 -> 1 and rename to Resistance Armband.
ITEM.functions.combine = {
	OnRun = function(item, data)
		local spray = ix.item.instances[data[1]]

		if (!spray) then
			return false
		end

		item:SetData("painted", true)

		-- refresh the look if it's being worn
		local client = item.player

		if (IsValid(client) and item:GetData("equip") == true) then
			ix.clothing.Reapply(client)
		end

		ix.util.Notify("You spray the resistance mark onto the armband.", client)

		-- the can is now empty and can't be used again
		spray:SetData("empty", true)

		return false
	end,
	OnCanRun = function(item, data)
		-- already painted: nothing more to do
		if (item:GetData("painted", false)) then
			return false
		end

		local spray = ix.item.instances[data[1]]

		if (!spray) then
			return false
		end

		-- an empty can has no paint left
		if (spray:GetData("empty", false)) then
			return false
		end

		-- accept the junk Spray Can (or any spray paint item)
		local id = spray.uniqueID or ""

		return id:find("spray", 1, true) != nil
	end
}
