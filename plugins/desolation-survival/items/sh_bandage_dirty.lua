ITEM.name = "Dirty Bandage"
ITEM.model = Model("models/stuff/bandages_dirty.mdl")
ITEM.description = "A used, bloodied bandage. Wash it in water to make it usable again."
ITEM.category = "Medical"
ITEM.width = 1
ITEM.height = 1
ITEM.price = 2

-- right-click -> Wash: consumes one water item from the inventory and turns
-- this dirty bandage back into a clean bandage. any drinkable water works.
ITEM.functions.Wash = {
	name = "Wash",
	tip = "Wash in water to clean it.",
	icon = "icon16/water.png",
	OnRun = function(item, data)
		local client = item.player

		if (!IsValid(client)) then
			return false
		end

		local character = client:GetCharacter()
		local inventory = character and character:GetInventory()

		if (!inventory) then
			return false
		end

		-- find a water item: any consumable that restores thirst. consume
		-- one portion of it (a sip) to wash the bandage.
		local waterItem

		for other in inventory:Iter() do
			if (other.id != item.id and other.base == "base_consumable"
				and other.thirst and other.thirst > 0 and other:GetPortions() > 0) then
				waterItem = other

				break
			end
		end

		if (!waterItem) then
			client:Notify("You need water to wash the bandage.")

			return false
		end

		-- use one portion of the water (it may be consumed entirely)
		local consumed = waterItem:ConsumePortions(client, 1)

		if (consumed) then
			waterItem:Remove()
		end

		-- give back a clean bandage
		if (!inventory:Add("bandage", 1)) then
			ix.item.Spawn("bandage", client:GetItemDropPos())
		end

		client:Notify("You wash the bandage clean.")
		client:EmitSound("ambient/water/water_spray1.wav", 75, 100, 0.5)

		-- remove the dirty bandage
		return true
	end,
	OnCanRun = function(item)
		local client = item.player

		if (!IsValid(client)) then
			return false
		end

		local character = client:GetCharacter()
		local inventory = character and character:GetInventory()

		if (!inventory) then
			return false
		end

		-- only show Wash when there's water available
		for other in inventory:Iter() do
			if (other.id != item.id and other.base == "base_consumable"
				and other.thirst and other.thirst > 0 and other:GetPortions() > 0) then
				return true
			end
		end

		return false
	end
}