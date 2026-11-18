ITEM.name = "Dirty Bandage"
ITEM.model = Model("models/stuff/bandages_dirty.mdl")
ITEM.description = "A used, bloodied bandage. Wash it in water to make it usable again, or risk applying it as-is."
ITEM.category = "Medical"
ITEM.width = 1
ITEM.height = 1
ITEM.price = 2
ITEM.weight = 0.1

-- applying a dirty bandage stops the bleeding but risks infecting the wound
ix.config.Add("bandageDirtyInfectChance", 0.5, "Chance a dirty bandage infects the limb it is applied to.", nil, {
	data = {min = 0, max = 1, decimals = 2},
	category = "desolation"
})

-- right-click -> Apply: bind a bleeding limb with the dirty bandage. it stops
-- the bleeding like a clean one, but the filth can infect the wound.
ITEM.functions.Apply = {
	name = "Apply (risk infection)",
	tip = "Bind a bleeding limb. The dirt may infect it.",
	icon = "icon16/heart.png",
	isMulti = true,
	multiOptions = function(item, client)
		local options = {}
		local character = client:GetCharacter()

		if (!character) then
			return options
		end

		local bleeding = character:GetData("limbBleeding", {})
		local order = {HITGROUP_HEAD, HITGROUP_CHEST, HITGROUP_STOMACH,
			HITGROUP_LEFTARM, HITGROUP_RIGHTARM, HITGROUP_LEFTLEG, HITGROUP_RIGHTLEG}

		for _, hitGroup in ipairs(order) do
			if (bleeding[hitGroup] and ix.limb.names[hitGroup]) then
				options[#options + 1] = {
					name = ix.limb.names[hitGroup],
					data = {hitGroup = hitGroup}
				}
			end
		end

		return options
	end,
	OnRun = function(item, data)
		local client = item.player

		if (!IsValid(client) or !istable(data) or !data.hitGroup) then
			return false
		end

		if (!ix.limb.ApplyBandage(client, data.hitGroup)) then
			client:Notify("That limb isn't bleeding.")

			return false
		end

		client:Notify("You bind your " .. (ix.limb.names[data.hitGroup] or "limb") .. " with the dirty bandage.")
		client:EmitSound("willardnetworks/inventory/inv_bandage.wav", 75, 100, 0.5)

		-- the filth on the bandage can infect the wound
		if (ix.limb.ApplyCondition and math.Rand(0, 1) < ix.config.Get("bandageDirtyInfectChance", 0.5)) then
			ix.limb.ApplyCondition(client, data.hitGroup, "infected")
			client:Notify("The dirty bandage has infected the wound.")
		end

		return true
	end,
	OnCanRun = function(item)
		local client = item.player

		if (!IsValid(client)) then
			return false
		end

		local character = client:GetCharacter()

		return character and next(character:GetData("limbBleeding", {})) and true or false
	end
}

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