ITEM.name = "Soda"
ITEM.model = Model("models/props_junk/popcan02a.mdl")
ITEM.description = "A can of sweet soda."
ITEM.category = "Consumables"
ITEM.base = "base_consumable"

-- clean/sealed product: never causes consume sickness
ITEM.safe = true
ITEM.junk = "junk_soda_can"
ITEM.portions = 2
ITEM.price = 9
ITEM.weight = 0.35

ITEM.hunger = 3
ITEM.thirst = 40
ITEM.fatigue = 5
ITEM.health = 0
ITEM.stamina = 15
ITEM.consumeSound = "npc/barnacle/barnacle_gulp2.wav"
