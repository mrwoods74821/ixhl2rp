ITEM.name = "Sparkling Water"
ITEM.model = Model("models/props_junk/PopCan01a.mdl")
ITEM.skin = 1
ITEM.description = "A red aluminium can of carbonated water."
ITEM.category = "Consumables"
ITEM.base = "base_consumable"

-- clean/sealed product: never causes consume sickness
ITEM.safe = true
ITEM.junk = "junk_water_can_sparkling"
ITEM.portions = 2
ITEM.price = 10
ITEM.weight = 0.35

ITEM.hunger = 0
ITEM.thirst = 45
ITEM.fatigue = 0
ITEM.health = 4
ITEM.stamina = 20
-- Combine-issued ration water: sustains the body but dulls the mind
ITEM.mentality = -7
ITEM.consumeSound = "npc/barnacle/barnacle_gulp2.wav"
