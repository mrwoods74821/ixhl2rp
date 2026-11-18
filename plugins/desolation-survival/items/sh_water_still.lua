ITEM.name = "Still Water"
ITEM.model = Model("models/props_junk/PopCan01a.mdl")
ITEM.skin = 0
ITEM.description = "A blue aluminium can of plain water."
ITEM.category = "Consumables"
ITEM.base = "base_consumable"

-- clean/sealed product: never causes consume sickness
ITEM.safe = true
ITEM.junk = "junk_water_can_still"
ITEM.portions = 2
ITEM.price = 8
ITEM.weight = 0.35

ITEM.hunger = 0
ITEM.thirst = 40
ITEM.fatigue = 0
ITEM.health = 3
ITEM.stamina = 10
-- Combine-issued ration water: sustains the body but dulls the mind
ITEM.mentality = -6
ITEM.consumeSound = "npc/barnacle/barnacle_gulp2.wav"
