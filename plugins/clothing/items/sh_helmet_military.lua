ITEM.name = "Military Helmet"
ITEM.description = "A military-issue helmet."
ITEM.category = "Clothing"
ITEM.model = "models/props_junk/cardboard_box003a.mdl"
ITEM.weight = 1.5
ITEM.width = 1
ITEM.height = 1
ITEM.base = "base_clothing"

ITEM.slot = "head"

-- head bodygroup value 12
ITEM.bodyGroups = {
	["head"] = 12
}

-- absorbs 35% of incoming head damage
ITEM.protection = {
	[HITGROUP_HEAD] = 0.35
}

-- insulation: warmth points toward the temperature equilibrium
ITEM.warmth = 0
