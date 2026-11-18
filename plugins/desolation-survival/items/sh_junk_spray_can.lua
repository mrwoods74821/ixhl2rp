ITEM.name = "Spray Can"
ITEM.model = Model("models/props_junk/spraycan01a.mdl")
ITEM.description = "A can of spray paint. Enough for a mark or two."
ITEM.base = "base_junk"
ITEM.price = 0
ITEM.weight = 0.1

-- once used on an armband the can is empty and can't be used again
function ITEM:GetDescription()
	if (self:GetData("empty", false)) then
		return "An empty spray can. It rattles."
	end

	return self.description
end
