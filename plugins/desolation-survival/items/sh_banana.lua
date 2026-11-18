ITEM.name = "Banana"
ITEM.model = Model("models/props/cs_italy/bananna.mdl")
ITEM.description = "A single ripe banana."
ITEM.category = "Consumables"
ITEM.base = "base_consumable"
ITEM.portions = 4
ITEM.price = 6
ITEM.weight = 0.12

ITEM.hunger = 15
ITEM.thirst = 3
ITEM.fatigue = 0
ITEM.health = 3
ITEM.stamina = 0
ITEM.consumeSound = "npc/barnacle/barnacle_crunch2.wav"

-- model shrinks as it's eaten: full -> half -> quarter (gib)
ITEM.modelStages = {
	{1, Model("models/props/cs_italy/bananna.mdl")},
	{0.5, Model("models/props/cs_italy/banannagib1.mdl")},
	{0.25, Model("models/props/cs_italy/banannagib2.mdl")}
}
