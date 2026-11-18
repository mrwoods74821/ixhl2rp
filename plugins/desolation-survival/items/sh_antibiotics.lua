ITEM.name = "Antibiotics"
ITEM.model = Model("models/synapse/misc_props/synapse_medicine_bottles_1.mdl")
ITEM.description = "A small bottle of antibiotic capsules. Treats sickness and helps the body fight infection."
ITEM.category = "Medical"
ITEM.base = "base_medical"
ITEM.portions = 4
ITEM.price = 40
ITEM.weight = 0.1

ITEM.mentality = 0
ITEM.health = 0
ITEM.isPill = true
ITEM.useSound = "willardnetworks/inventory/inv_pills.wav"

-- antibiotics treat sickness: each dose removes sickness and clears infected
-- limbs. handled in UseDoses override below.
ITEM.sicknessCure = 30