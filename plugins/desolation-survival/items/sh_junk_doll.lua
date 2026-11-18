ITEM.name = "Doll"
ITEM.model = Model("models/props_c17/doll01.mdl")
ITEM.description = "A worn doll with an unsettling stare."
ITEM.base = "base_junk"
ITEM.price = 0
ITEM.weight = 0.3

-- each instance randomly appears as one of these models (persisted)
ITEM.modelVariants = {
	Model("models/props_c17/doll01.mdl"),
	Model("models/props_lab/huladoll.mdl")
}
