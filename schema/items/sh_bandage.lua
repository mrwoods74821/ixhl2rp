
ITEM.name = "Bandage"
ITEM.model = Model("models/props_wasteland/prison_toiletchunk01f.mdl")
ITEM.description = "A small roll of hand-made gauze."
ITEM.category = "Medical"
ITEM.price = 18

ITEM.functions.Apply = {
	sound = "items/medshot4.wav",
	OnRun = function(itemTable)
		local client = itemTable.player

		client:SetHealth(math.min(client:Health() + 20, 100))

		-- Clockwork bandage: heals all limbs alongside health
		if (SERVER and ix.limb) then
			ix.limb.HealBody(client, 20)

			-- bandages are the only way to stop bleeding early
			if (ix.limb.StopBleeding) then
				ix.limb.StopBleeding(client)
			end
		end
	end
}
