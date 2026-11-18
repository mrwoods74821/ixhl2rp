ITEM.name = "Padded Green Pants"
ITEM.description = "A pair of padded green pants."
ITEM.category = "Clothing"
ITEM.model = "models/props_junk/cardboard_box002a.mdl"
ITEM.weight = 0.9
ITEM.width = 1
ITEM.height = 1
ITEM.base = "base_clothing"

ITEM.slot = "legs"

-- legs bodygroup value 12
ITEM.bodyGroups = {
	["legs"] = 12
}

-- padding absorbs 15% of incoming leg damage (both legs)
ITEM.protection = {
	[HITGROUP_LEFTLEG] = 0.15,
	[HITGROUP_RIGHTLEG] = 0.15
}

-- insulation: warmth points toward the temperature equilibrium
ITEM.warmth = 8
