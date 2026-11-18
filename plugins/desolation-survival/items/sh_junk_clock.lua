ITEM.name = "Clock"
ITEM.model = Model("models/props_c17/clock01.mdl")
ITEM.description = "A clock, hands frozen."
ITEM.base = "base_junk"
ITEM.price = 0
ITEM.weight = 1

-- each instance randomly appears as one of these models (persisted)
ITEM.modelVariants = {
	Model("models/props_c17/clock01.mdl"),
	Model("models/props_combine/breenclock.mdl")
}
