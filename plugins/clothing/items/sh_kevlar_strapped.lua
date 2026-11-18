ITEM.name = "Strapped Kevlar"
ITEM.description = "A strapped kevlar vest. Offers solid protection against chest wounds."
ITEM.category = "Clothing"
ITEM.model = "models/props_junk/cardboard_box002a.mdl"
ITEM.weight = 3.5
ITEM.width = 1
ITEM.height = 1
ITEM.base = "base_clothing"

ITEM.slot = "kevlar"

-- kevlar bodygroup value 3
ITEM.bodyGroups = {
	["kevlar"] = 3
}

-- absorbs 35% of incoming chest damage
ITEM.protection = {
	[HITGROUP_CHEST] = 0.35
}
