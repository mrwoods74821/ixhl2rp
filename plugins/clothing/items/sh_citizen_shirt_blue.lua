ITEM.name = "Blue Citizen Shirt"
ITEM.description = "The standard-issue blue denim shirt the Combine hands out to citizens. Part of the civies every citizen is expected to wear."
ITEM.category = "Clothing"
ITEM.model = "models/props_junk/cardboard_box002a.mdl"
ITEM.weight = 0.3
ITEM.width = 1
ITEM.height = 1
ITEM.base = "base_clothing"

ITEM.slot = "torso"

-- insulation: basic clothing keeps a little body heat in
ITEM.warmth = 5

-- torso bodygroup (index 0): 0 = sleeves down (blue shirt), 1 = sleeves rolled up
ITEM.bodyGroups = {
	[0] = 0
}

-- the worn torso bodygroup reflects whether the sleeves are rolled up.
-- persisted on the item so it survives relog and re-applies on spawn.
function ITEM:GetBodyGroups(client)
	return {
		[0] = self:GetData("sleevesRolled", false) and 1 or 0
	}
end

ITEM.functions.RollUpSleeves = {
	name = "Roll Up Sleeves",
	icon = "icon16/arrow_up.png",
	OnRun = function(item)
		item:SetData("sleevesRolled", true)
		ix.clothing.Reapply(item.player)

		if (IsValid(item.player)) then
			item.player:EmitSound("foley/inventory/inv_move4.mp3", 75, 100, 0.5)
		end

		return false
	end,
	OnCanRun = function(item)
		local client = item.player

		-- only while this exact shirt is worn: an unequipped shirt in the
		-- bag can't have its sleeves rolled
		if (IsValid(item.entity) or !IsValid(client) or item:GetData("equip") != true) then
			return false
		end

		if (item:GetData("sleevesRolled", false) == true) then
			return false
		end

		-- confirm this instance is the one actually equipped in the torso
		-- slot (another shirt may have taken its place)
		local character = client:GetCharacter()
		local inventory = character and character:GetInventory()

		if (!inventory) then
			return false
		end

		for other in inventory:Iter() do
			if (other.id == item.id and other:GetData("equip") == true) then
				return true
			end
		end

		return false
	end
}

ITEM.functions.RollDownSleeves = {
	name = "Roll Down Sleeves",
	icon = "icon16/arrow_down.png",
	OnRun = function(item)
		item:SetData("sleevesRolled", false)
		ix.clothing.Reapply(item.player)

		if (IsValid(item.player)) then
			item.player:EmitSound("foley/inventory/inv_move4.mp3", 75, 100, 0.5)
		end

		return false
	end,
	OnCanRun = function(item)
		local client = item.player

		if (IsValid(item.entity) or !IsValid(client) or item:GetData("equip") != true) then
			return false
		end

		if (item:GetData("sleevesRolled", false) != true) then
			return false
		end

		local character = client:GetCharacter()
		local inventory = character and character:GetInventory()

		if (!inventory) then
			return false
		end

		for other in inventory:Iter() do
			if (other.id == item.id and other:GetData("equip") == true) then
				return true
			end
		end

		return false
	end
}
