ITEM.name = "Banana Bunch"
ITEM.model = Model("models/props/cs_italy/bananna_bunch.mdl")
ITEM.description = "A hand of five ripe bananas, still joined at the stem."
ITEM.category = "Consumables"
ITEM.base = "base_consumable"
ITEM.portions = 5
ITEM.price = 14
ITEM.weight = 0.6

-- values for the whole bunch (one banana = 1/5 of these, matching the
-- single Banana item)
ITEM.hunger = 75
ITEM.thirst = 15
ITEM.fatigue = 0
ITEM.health = 15
ITEM.stamina = 0
ITEM.consumeSound = "npc/barnacle/barnacle_crunch2.wav"

-- when only one banana is left, the bunch becomes a single Banana item
ITEM.convertAt = {at = 1, item = "banana"}

-- pull a single banana off the bunch without eating it
ITEM.functions.PullBanana = {
	name = "Pull a banana",
	icon = "icon16/arrow_divide.png",
	OnRun = function(item)
		local client = item.player
		local character = client:GetCharacter()
		local inventory = character and character:GetInventory()

		if (!inventory) then
			return false
		end

		local bAdded, error = inventory:Add("banana", 1)

		if (!bAdded) then
			client:NotifyLocalized(tostring(error or "noFit"))

			return false
		end

		local remaining = item:GetPortions() - 1

		if (remaining <= 0) then
			return true
		end

		-- last banana left: the bunch reduces to a single Banana instead
		-- of staying a one-banana bunch
		if (remaining <= 1) then
			if (inventory:Add("banana", 1)) then
				return true
			end
		end

		item:SetData("portions", remaining)

		return false
	end,
	OnCanRun = function(item)
		return IsValid(item.player) and item:GetPortions() > 1
	end
}
