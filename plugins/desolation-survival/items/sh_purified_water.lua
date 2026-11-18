ITEM.name = "Purified Water"
ITEM.model = Model("models/props_junk/garbage_plasticbottle003a.mdl")
ITEM.description = "A plastic bottle of purified drinking water."
ITEM.category = "Consumables"
ITEM.base = "base_consumable"

-- clean/sealed product: never causes consume sickness
ITEM.safe = true
ITEM.junk = "junk_water_bottle"
ITEM.portions = 3
ITEM.price = 10
ITEM.weight = 0.5

ITEM.hunger = 0
ITEM.thirst = 50
ITEM.fatigue = 0
ITEM.health = 3
ITEM.stamina = 0
ITEM.consumeSound = "npc/barnacle/barnacle_gulp2.wav"
