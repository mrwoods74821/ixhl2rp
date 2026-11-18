ITEM.name = "Pumpkin"
ITEM.model = Model("models/props_outland/pumpkin01.mdl")
ITEM.description = "A large orange pumpkin, tough on the outside but filling."
ITEM.category = "Consumables"
ITEM.base = "base_consumable"
ITEM.portions = 6
ITEM.price = 15
ITEM.weight = 4

ITEM.hunger = 35
ITEM.thirst = 5
ITEM.fatigue = 0
ITEM.health = 5
ITEM.stamina = 0
ITEM.consumeSound = "npc/barnacle/barnacle_crunch2.wav"

-- model shrinks as it's eaten: full -> half -> quarter
ITEM.modelStages = {
	{1, Model("models/props_outland/pumpkin01.mdl")},
	{0.5, Model("models/props_outland/pumpkin01_chunk01a.mdl")},
	{0.25, Model("models/props_outland/pumpkin01_chunk01b.mdl")}
}
