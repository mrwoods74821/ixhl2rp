ITEM.name = "Padded Black Cargo Pants"
ITEM.description = "A pair of padded black cargo pants."
ITEM.category = "Clothing"
ITEM.model = "models/props_junk/cardboard_box002a.mdl"
ITEM.weight = 1
ITEM.width = 1
ITEM.height = 1
ITEM.base = "base_clothing"

ITEM.slot = "legs"

-- legs bodygroup value 15
ITEM.bodyGroups = {
	["legs"] = 15
}

-- padding absorbs 15% of incoming leg damage (both legs)
ITEM.protection = {
	[HITGROUP_LEFTLEG] = 0.15,
	[HITGROUP_RIGHTLEG] = 0.15
}

-- insulation: warmth points toward the temperature equilibrium
ITEM.warmth = 8
