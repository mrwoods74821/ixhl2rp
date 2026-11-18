ITEM.name = "Supplements"
ITEM.model = Model("models/props_junk/garbage_bag001a.mdl")
ITEM.description = "A sealed bag of nutrient supplements."
ITEM.category = "Consumables"
ITEM.base = "base_consumable"

-- clean/sealed product: never causes consume sickness
ITEM.safe = true
ITEM.junk = "junk_paper_bag"
ITEM.portions = 4
ITEM.price = 25
ITEM.weight = 0.2

ITEM.hunger = 35
ITEM.thirst = -12
ITEM.fatigue = 0
ITEM.health = 15
ITEM.stamina = 30
-- Combine nutrient paste: keeps you alive, slightly numbing to the mind
ITEM.mentality = -4
ITEM.consumeSound = "npc/barnacle/barnacle_crunch2.wav"
