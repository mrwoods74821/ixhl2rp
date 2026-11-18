ITEM.name = "Blue Citizen Shirt"
ITEM.description = "The standard-issue blue denim shirt the Combine hands out to citizens. Part of the civies every citizen is expected to wear."
ITEM.category = "Clothing"
ITEM.model = "models/props_junk/cardboard_box002a.mdl"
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

		return false
	end,
	OnCanRun = function(item)
		local client = item.player

		return !IsValid(item.entity) and IsValid(client) and item:GetData("equip") == true
			and item:GetData("sleevesRolled", false) != true
	end
}

ITEM.functions.RollDownSleeves = {
	name = "Roll Down Sleeves",
	icon = "icon16/arrow_down.png",
	OnRun = function(item)
		item:SetData("sleevesRolled", false)
		ix.clothing.Reapply(item.player)

		return false
	end,
	OnCanRun = function(item)
		local client = item.player

		return !IsValid(item.entity) and IsValid(client) and item:GetData("equip") == true
			and item:GetData("sleevesRolled", false) == true
	end
}
