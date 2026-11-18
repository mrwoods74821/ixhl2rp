-- medical item base (desolation-survival). define medical items with a few
-- fields and the base handles use, restoration, sound and the use function.
-- example:
--
--   ITEM.name = "Antidepressants"
--   ITEM.model = Model("models/synapse/misc_props/synapse_medicine_bottles_2.mdl")
--   ITEM.base = "base_medical"
--   ITEM.mentality = 25    -- mentality restored (whole item)
--   ITEM.health = 0        -- health restored (optional)
--   ITEM.portions = 4      -- optional: split into N doses (default 1)
--   ITEM.useSound = "..."  -- optional
--
-- any field left at 0 contributes nothing. restoration values describe the
-- WHOLE item; using one dose restores value/portions. the item is consumed
-- when its last dose is used, unless keepOnUse = true.
--
-- portions persist in item data ("portions") and sync to clients through
-- the framework's ixInventoryData net message (ITEM:SetData).

ITEM.name = "Medical"
ITEM.description = "A medical item."
ITEM.category = "Medical"
ITEM.model = Model("models/props_junk/garbage_takeoutcarton001a.mdl")
ITEM.width = 1
ITEM.height = 1

-- restoration amounts for the whole item
ITEM.mentality = 0
ITEM.health = 0

-- total doses the item splits into (1 = used in one go)
ITEM.portions = 1

ITEM.useSound = "willardnetworks/inventory/inv_pills.wav"
ITEM.keepOnUse = false
-- pills (isPill = true) count toward a sickness overdose when taken too fast
ITEM.isPill = false

-- doses remaining on this item instance (falls back to the full count)
function ITEM:GetPortions()
	return math.Clamp(self:GetData("portions", self.portions or 1), 0, self.portions or 1)
end

-- description with a qualitative estimate of how much is left.
function ITEM:GetDescription()
	local base = self.description or "A medical item."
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

-- use a number of doses (default 1). applies the proportional share of each
-- restoration, plays the sound, and decrements the stored count. returns
-- true when the item should be removed (last dose used and not refillable).
function ITEM:UseDoses(client, amount)
	local portions = self.portions or 1
	local remaining = self:GetPortions()

	amount = math.Clamp(math.floor(amount or 1), 1, remaining)

	if (amount <= 0 or remaining <= 0) then
		return false
	end

	local fraction = amount / portions

	if (self.health and self.health != 0) then
		client:SetHealth(math.Clamp(client:Health() + self.health * fraction, 0, client:GetMaxHealth()))
	end

	if (self.mentality and self.mentality != 0 and ix.mentality and ix.mentality.Adjust
		and ix.config.Get("mentalityEnabled", true)) then
		ix.mentality.Adjust(client, self.mentality * fraction)
	end

	-- sickness treatment (e.g. antibiotics): remove sickness proportional to
	-- the doses taken, and clear any infected limbs.
	if (self.sicknessCure and self.sicknessCure != 0 and ix.sickness) then
		local character = client:GetCharacter()

		if (character) then
			local cure = self.sicknessCure * fraction
			character:SetSick(math.Clamp((character:GetSick() or 0) - cure, 0, 100))
		end

		if (ix.limb and ix.limb.GetInfectedLimbs and ix.limb.RemoveCondition) then
			for _, hitGroup in ipairs(ix.limb.GetInfectedLimbs(client)) do
				ix.limb.RemoveCondition(client, hitGroup, "infected")
			end
		end
	end

	-- pills count toward an overdose: too many doses in a short window
	-- makes you sick and hits your mentality hard. sickness-curing pills
	-- (antibiotics) are exempt so treating illness doesn't poison you.
	if (self.isPill and !self.sicknessCure and ix.sickness and ix.sickness.RecordPillDose) then
		ix.sickness.RecordPillDose(client, amount)
	end

	if (self.useSound) then
		client:EmitSound(self.useSound, 75, 100, 0.5)
	end

	remaining = remaining - amount

	if (remaining > 0) then
		self:SetData("portions", remaining)

		return false
	end

	if (self.keepOnUse) then
		return false
	end

	return true
end

ITEM.functions.Use = {
	name = "Use",
	tip = "useTip",
	icon = "icon16/pill.png",
	isMulti = true,
	multiOptions = function(item, client)
		local remaining = item:GetPortions()
		local options = {}

		for amount = 1, remaining do
			options[#options + 1] = {
				name = amount == 1 and "1 dose" or (amount .. " doses"),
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

		return item:UseDoses(client, amount)
	end,
	OnCanRun = function(item)
		return IsValid(item.player) and item:GetPortions() > 0
	end
}