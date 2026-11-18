ITEM.name = "Black Kevlar"
ITEM.description = "A black kevlar vest. Offers strong protection against chest wounds."
ITEM.category = "Clothing"
ITEM.model = "models/props_junk/cardboard_box002a.mdl"
ITEM.weight = 3
ITEM.width = 1
ITEM.height = 1
ITEM.base = "base_clothing"

ITEM.slot = "kevlar"

-- kevlar bodygroup value 4
ITEM.bodyGroups = {
	["kevlar"] = 4
}

-- absorbs 45% of incoming chest damage
ITEM.protection = {
	[HITGROUP_CHEST] = 0.45
}
