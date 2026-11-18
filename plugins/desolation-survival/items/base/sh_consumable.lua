-- consumable item base (desolation-survival). define food/drink items with
-- a few fields and the base handles consumption, need replenishment, sound
-- and the use function. example:
--
--   ITEM.name = "Melon"
--   ITEM.model = Model("models/props_junk/watermelon01.mdl")
--   ITEM.base = "base_consumable"
--   ITEM.hunger = 30      -- hunger points restored (whole item)
--   ITEM.thirst = 10      -- thirst points restored (whole item)
--   ITEM.fatigue = 0      -- fatigue points restored (optional)
--   ITEM.health = 5       -- health restored (optional)
--   ITEM.stamina = 0      -- stamina restored (optional)
--   ITEM.mentality = 0    -- bonus mentality restored (optional; eating/drinking
--                         -- also restores mentality proportional to hunger/thirst)
--   ITEM.portions = 4     -- optional: split into N portions (default 1)
--   ITEM.consumeSound = "npc/barnacle/barnacle_gulp2.wav"  -- optional
--
-- any field left at 0 contributes nothing. replenishment values describe
-- the WHOLE item; consuming one portion restores value/portions. the item
-- is consumed when its last portion is eaten/drunk, unless keepOnUse = true.
--
-- portions persist in item data ("portions") and sync to clients through
-- the framework's ixInventoryData net message (ITEM:SetData).

ITEM.name = "Consumable"
ITEM.description = "A consumable item."
ITEM.category = "Consumables"
ITEM.model = Model("models/props_junk/garbage_takeoutcarton001a.mdl")
ITEM.width = 1
ITEM.height = 1

-- replenishment amounts for the whole item (points, 0-100 needs)
ITEM.hunger = 0
ITEM.thirst = 0
ITEM.fatigue = 0
ITEM.health = 0
ITEM.stamina = 0

-- total portions the item splits into (1 = consumed in one go)
ITEM.portions = 1

-- safe items (clean water, soda, supplements) never cause consume sickness
ITEM.safe = false

-- eating/drinking sickness chance (clean water/soda/supplements are exempt)
ix.config.Add("sicknessConsumeChance", 0.03, "Per-portion chance of sickness from eating/drinking unsafe items.", nil, {
	data = {min = 0, max = 1, decimals = 3},
	category = "desolation"
})
ix.config.Add("sicknessConsumeAmount", 15, "Sickness added when unsafe food/drink makes you sick.", nil, {
	data = {min = 0, max = 100, decimals = 0},
	category = "desolation"
})

-- optional model stages: list of {fraction, model} in descending order.
-- the item displays the first stage whose fraction >= remaining/total.
-- example (4 portions): {{1, full}, {0.5, half}, {0.25, quarter}}
ITEM.modelStages = nil

ITEM.consumeSound = "npc/barnacle/barnacle_gulp2.wav"
ITEM.keepOnUse = false

-- portions remaining on this item instance (falls back to the full count)
function ITEM:GetPortions()
	return math.Clamp(self:GetData("portions", self.portions or 1), 0, self.portions or 1)
end

-- model reflecting how much is left. with modelStages defined, each stage
-- {fraction, model} is a remaining-share threshold; the item uses the
-- model of the SMALLEST threshold that still covers the remaining share
-- (first match scanning from the smallest stage upward). example
-- (4 portions): {{1, full}, {0.5, half}, {0.25, quarter}} -> 4/4 and 3/4
-- show full, 2/4 shows half, 1/4 shows quarter.
function ITEM:GetModel()
	local stages = self.modelStages

	if (stages) then
		local total = self.portions or 1
		local fraction = total > 0 and self:GetPortions() / total or 0

		for i = #stages, 1, -1 do
			if (fraction <= stages[i][1]) then
				return stages[i][2]
			end
		end

		return stages[1][2]
	end

	return self.model
end

-- description with a qualitative estimate of how much is left. no exact
-- portion counts and no stat numbers -- the player judges by eye.
function ITEM:GetDescription()
	local base = self.description or "A consumable item."
	local portions = self.portions or 1

	if (portions <= 1) then
		return base
	end

	local fraction = self:GetPortions() / portions

	if (fraction >= 1) then
		return base
	elseif (fraction >= 0.75) then
		return base .. " There's still plenty left."
	elseif (fraction >= 0.5) then
		return base .. " There's still a fair amount left."
	elseif (fraction >= 0.25) then
		return base .. " There's still some left."
	else
		return base .. " There's only a little left."
	end
end

-- consume a number of portions (default 1). applies the proportional share
-- of each replenishment, plays the sound, and decrements the stored count.
-- returns true when the item should be removed (last portion eaten and not
-- refillable), false when it stays in the inventory.
function ITEM:ConsumePortions(client, amount)
	local portions = self.portions or 1
	local remaining = self:GetPortions()

	amount = math.Clamp(math.floor(amount or 1), 1, remaining)

	if (amount <= 0 or remaining <= 0) then
		return false
	end

	local fraction = amount / portions

	if (self.hunger and self.hunger != 0) then
		ix.survival.Replenish(client, "hunger", self.hunger * fraction)
	end

	if (self.thirst and self.thirst != 0) then
		ix.survival.Replenish(client, "thirst", self.thirst * fraction)
	end

	if (self.fatigue and self.fatigue != 0) then
		ix.survival.Replenish(client, "fatigue", self.fatigue * fraction)
	end

	if (self.health and self.health != 0) then
		client:SetHealth(math.Clamp(client:Health() + self.health * fraction, 0, client:GetMaxHealth()))
	end

	if (self.stamina and self.stamina != 0) then
		client:RestoreStamina(self.stamina * fraction)
	end

	-- eating/drinking carries a small chance of sickness from questionable
	-- food/water. clean water, soda and supplements are safe (ITEM.safe = true).
	if (!self.safe and ix.sickness and ix.sickness.Add
		and ix.config.Get("sicknessSystem", true)
		and ((self.hunger and self.hunger > 0) or (self.thirst and self.thirst > 0))) then
		if (math.Rand(0, 1) < ix.config.Get("sicknessConsumeChance", 0.03)) then
			ix.sickness.Add(client, ix.config.Get("sicknessConsumeAmount", 15))
			client:Notify("That didn't sit right. You feel a little sick.")
		end
	end

	-- eating/drinking lifts your spirits: mentality restored proportional
	-- to the hunger/thirst this portion replenishes (mentality system).
	if (ix.mentality and ix.mentality.Adjust and ix.config.Get("mentalityEnabled", true)) then
		local nourishment = ((self.hunger or 0) + (self.thirst or 0)) * fraction
		local explicit = self.mentality or 0

		if (nourishment > 0 or explicit != 0) then
			local scale = ix.config.Get("mentalityConsumeScale", 0.1)
			ix.mentality.Adjust(client, nourishment * scale + explicit * fraction)
		end
	end

	-- consumption sound: eating (food) or drinking, picked at random from
	-- the survival sound pools. food = restores hunger; drink = restores
	-- thirst. falls back to the item's consumeSound if no pool applies.
	local consumePool

	if (self.hunger and self.hunger > 0 and ix.survival.sounds and ix.survival.sounds.eat) then
		consumePool = ix.survival.sounds.eat
	elseif (self.thirst and self.thirst > 0 and ix.survival.sounds and ix.survival.sounds.drink) then
		consumePool = ix.survival.sounds.drink
	end

	if (consumePool and #consumePool > 0) then
		client:EmitSound(consumePool[math.random(#consumePool)], 75, 100, 0.5)
	elseif (self.consumeSound) then
		client:EmitSound(self.consumeSound, 75, 100, 0.4)
	end

	-- inner thought about what you just consumed. alcohol (negative mentality
	-- items) gets its own pool; otherwise food vs drink by what it restores.
	if (ix.thoughts and ix.thoughts.SendEvent and client:GetCharacter()) then
		local event

		if ((self.mentality or 0) < 0) then
			event = "consumeAlcohol"
		elseif (self.hunger and self.hunger > 0) then
			event = "consumeFood"
		elseif (self.thirst and self.thirst > 0) then
			event = "consumeDrink"
		end

		if (event) then
			ix.thoughts.SendEvent(client, event, client:GetCharacter():GetMentality(), {name = self.name or "it"})
		end
	end

	remaining = remaining - amount

	-- optional conversion: when the item shrinks to a threshold, swap it
	-- for a different item (e.g. banana bunch -> single banana at 1 left).
	-- convertAt = {at = N, item = "uniqueID"} fires at N portions left.
	-- the replacement only happens if it fits; otherwise the item stays.
	local convert = self.convertAt

	if (convert and remaining > 0 and remaining <= convert.at) then
		local character = client:GetCharacter()
		local inventory = character and character:GetInventory()

		if (inventory and inventory:Add(convert.item, 1)) then
			return true -- remove the remainder; the new item replaces it
		end
	end

	if (remaining > 0) then
		-- persists to the DB and syncs to clients (framework SetData)
		self:SetData("portions", remaining)

		return false
	end

	-- last portion: refillable items stay; items with a junk leftover swap
	-- for it (empty can/bottle/etc), everything else is simply consumed.
	if (self.keepOnUse) then
		return false
	end

	if (self.junk) then
		local character = client:GetCharacter()
		local inventory = character and character:GetInventory()

		-- junk items carry their own ITEM.skin (e.g. the three water cans),
		-- so no per-instance skin data is needed here
		if (inventory and inventory:Add(self.junk, 1)) then
			return true -- consumed; the junk item replaces it
		end

		-- no room for the junk: drop it at the player's feet instead of
		-- deleting it, then consume the container
		ix.item.Spawn(self.junk, client:GetItemDropPos())

		return true
	end

	return true
end

ITEM.functions.Consume = {
	name = "Consume",
	tip = "useTip",
	icon = "icon16/accept.png",
	isMulti = true,
	-- one sub-option per portion count, up to what's left. the framework
	-- inventory menu renders these as a submenu and passes sub.data to
	-- OnRun, so the server knows exactly how many portions were requested.
	multiOptions = function(item, client)
		local remaining = item:GetPortions()
		local options = {}

		for amount = 1, remaining do
			options[#options + 1] = {
				name = amount == 1 and "1 portion" or (amount .. " portions"),
				data = {portions = amount}
			}
		end

		return options
	end,
	OnRun = function(item, data)
		local client = item.player

		if (!IsValid(client)) then
			return false
		end

		local amount = istable(data) and tonumber(data.portions) or 1

		return item:ConsumePortions(client, amount)
	end,
	OnCanRun = function(item)
		return IsValid(item.player) and item:GetPortions() > 0
	end
}
