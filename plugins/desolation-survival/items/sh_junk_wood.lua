ITEM.name = "Piece of Wood"
ITEM.model = Model("models/Gibs/wood_gib01a.mdl")
ITEM.description = "A splintered chunk of wood."
ITEM.base = "base_junk"
ITEM.price = 0
ITEM.weight = 0.5

-- each instance randomly appears as one of these models (persisted)
ITEM.modelVariants = {
	Model("models/Gibs/wood_gib01a.mdl"),
	Model("models/Gibs/wood_gib01b.mdl"),
	Model("models/Gibs/wood_gib01c.mdl"),
	Model("models/Gibs/wood_gib01d.mdl"),
	Model("models/Gibs/wood_gib01e.mdl")
}
