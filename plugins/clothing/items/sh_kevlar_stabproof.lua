ITEM.name = "Stabproof Kevlar"
ITEM.description = "A stabproof kevlar vest. Offers modest protection against chest wounds."
ITEM.category = "Clothing"
ITEM.model = "models/props_junk/cardboard_box002a.mdl"
ITEM.weight = 3.5
ITEM.width = 1
ITEM.height = 1
ITEM.base = "base_clothing"

ITEM.slot = "kevlar"

-- kevlar bodygroup value 1
ITEM.bodyGroups = {
	["kevlar"] = 1
}

-- absorbs 20% of incoming chest damage
ITEM.protection = {
	[HITGROUP_CHEST] = 0.2
}
