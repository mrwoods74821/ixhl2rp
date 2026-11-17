ITEM.name = "Melon"
ITEM.model = Model("models/props_junk/watermelon01.mdl")
ITEM.width = 1
ITEM.height = 1
ITEM.description = "A green fruit, it has a hard outer shell."
ITEM.category = "Consumables"
ITEM.permit = "consumables"

-- self-contained portion logic: schema items load before plugin item
-- bases, so the melon can't inherit base_consumable. mirrors that base's
-- portion behavior (data-persisted count, per-portion replenishment,
-- model stages) without the inheritance.
-- 8 portions so all four model stages are reachable: full (8-5 left),
-- half (4-3), quarter (2), slice (1). per-portion values keep the whole
-- melon at +30 hunger / +8 thirst / +10 health.
ITEM.portions = 8
ITEM.hunger = 30
ITEM.thirst = 8
ITEM.health = 10
ITEM.consumeSound = "npc/barnacle/barnacle_gulp2.wav"

-- model shrinks as it's eaten: full -> half -> quarter -> slice
ITEM.modelStages = {
	{1, Model("models/props_junk/watermelon01.mdl")},
	{0.5, Model("models/props_junk/watermelon01_chunk01a.mdl")},
	{0.25, Model("models/props_junk/watermelon01_chunk01c.mdl")},
	{0.125, Model("models/props_junk/watermelon01_chunk01b.mdl")}
}

function ITEM:GetPortions()
	return math.Clamp(self:GetData("portions", self.portions), 0, self.portions)
end

function ITEM:GetModel()
	local total = self.portions
	local fraction = total > 0 and self:GetPortions() / total or 0

	for i = #self.modelStages, 1, -1 do
		if (fraction <= self.modelStages[i][1]) then
			return self.modelStages[i][2]
		end
	end

	return self.modelStages[1][2]
end

function ITEM:GetDescription()
	local remaining = self:GetPortions()
	local perHunger = string.format("%.4g", self.hunger / self.portions)
	local perThirst = string.format("%.4g", self.thirst / self.portions)

	return self.description .. " Restores +" .. perHunger .. " hunger, +" .. perThirst
		.. " thirst per portion. " .. remaining .. "/" .. self.portions .. " portions left."
end

if (CLIENT) then
	function ITEM:PaintOver(item, w, h)
		draw.SimpleText(
			item:GetPortions() .. "/" .. item.portions, "ixSmallFont",
			w - 3, h - 3, color_white, TEXT_ALIGN_RIGHT, TEXT_ALIGN_BOTTOM,
			1, color_black
		)
	end
end

ITEM.functions.Eat = {
	name = "Eat",
	icon = "icon16/accept.png",
	isMulti = true,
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

		local remaining = item:GetPortions()
		local amount = math.Clamp(math.floor(istable(data) and tonumber(data.portions) or 1), 1, remaining)

		if (amount <= 0 or remaining <= 0) then
			return false
		end

		local fraction = amount / item.portions

		client:SetHealth(math.Clamp(client:Health() + item.health * fraction, 0, client:GetMaxHealth()))

		if (ix.survival) then
			ix.survival.Replenish(client, "hunger", item.hunger * fraction)
			ix.survival.Replenish(client, "thirst", item.thirst * fraction)
		end

		client:EmitSound(item.consumeSound, 75, 100, 0.4)

		remaining = remaining - amount

		if (remaining > 0) then
			item:SetData("portions", remaining)

			return false
		end

		return true
	end,
	OnCanRun = function(item)
		return IsValid(item.player) and item:GetPortions() > 0
	end
}
