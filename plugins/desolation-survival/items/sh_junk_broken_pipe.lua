ITEM.name = "Broken Pipe"
ITEM.model = Model("models/props_wasteland/prison_pipefaucet001a.mdl")
ITEM.description = "A length of pipe with a seized faucet."
ITEM.base = "base_junk"
ITEM.price = 0
ITEM.weight = 0.8

-- each instance randomly appears as one of these models (persisted)
ITEM.modelVariants = {
	Model("models/props_wasteland/prison_pipefaucet001a.mdl"),
	Model("models/props_canal/mattpipe.mdl")
}
