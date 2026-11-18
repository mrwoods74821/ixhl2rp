ITEM.name = "Tactical Kevlar"
ITEM.description = "A tactical kevlar vest. Offers the best protection against chest wounds."
ITEM.category = "Clothing"
ITEM.model = "models/props_junk/cardboard_box002a.mdl"
ITEM.weight = 4
ITEM.width = 1
ITEM.height = 1
ITEM.base = "base_clothing"

ITEM.slot = "kevlar"

-- kevlar bodygroup value 5
ITEM.bodyGroups = {
	["kevlar"] = 5
}

-- absorbs 60% of incoming chest damage
ITEM.protection = {
	[HITGROUP_CHEST] = 0.6
}
