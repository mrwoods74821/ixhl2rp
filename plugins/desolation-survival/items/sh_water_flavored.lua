ITEM.name = "Flavored Water"
ITEM.model = Model("models/props_junk/PopCan01a.mdl")
ITEM.skin = 2
ITEM.description = "A yellow aluminium can of flavored water."
ITEM.category = "Consumables"
ITEM.base = "base_consumable"

-- clean/sealed product: never causes consume sickness
ITEM.safe = true
ITEM.junk = "junk_water_can_flavored"
ITEM.portions = 2
ITEM.price = 12
ITEM.weight = 0.35

ITEM.hunger = 2
ITEM.thirst = 45
ITEM.fatigue = 0
ITEM.health = 4
ITEM.stamina = 15
-- Combine-issued ration water: sustains the body but dulls the mind
ITEM.mentality = -7
ITEM.consumeSound = "npc/barnacle/barnacle_gulp2.wav"
