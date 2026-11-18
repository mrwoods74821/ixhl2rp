ITEM.name = "Clear Beer"
ITEM.model = Model("models/props_junk/GlassBottle01a.mdl")
ITEM.description = "A clear glass bottle of beer."
ITEM.category = "Consumables"
ITEM.base = "base_consumable"
ITEM.junk = "junk_clear_bottle"
ITEM.portions = 2
ITEM.price = 15
ITEM.weight = 0.5

ITEM.hunger = 3
ITEM.thirst = 25
ITEM.fatigue = -10
ITEM.health = 0
ITEM.stamina = 0
-- alcohol dulls the mood: net mentality loss per serving despite the thirst it quenches
ITEM.mentality = -4
ITEM.consumeSound = "npc/barnacle/barnacle_gulp2.wav"
