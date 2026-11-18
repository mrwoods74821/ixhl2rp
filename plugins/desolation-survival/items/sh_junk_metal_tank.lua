ITEM.name = "Metal Tank"
ITEM.model = Model("models/props_junk/propane_tank001a.mdl")
ITEM.description = "An empty propane tank."
ITEM.base = "base_junk"
ITEM.price = 0
ITEM.weight = 5

-- each instance randomly appears as one of these models (persisted)
ITEM.modelVariants = {
	Model("models/props_junk/propane_tank001a.mdl"),
	Model("models/props_junk/propanecanister001a.mdl")
}
