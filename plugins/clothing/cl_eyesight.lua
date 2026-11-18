-- ---------------------------------------------------------------------------
-- poor eyesight (client): characters created with the EYESIGHT checkbox
-- (glasses bodygroup > 0 in the stored creation groups) need their glasses.
-- while no eyes-slot item is equipped, the screen blurs. putting glasses
-- (or goggles/sunglasses) back on clears it.
-- ---------------------------------------------------------------------------
ix.config.Add("clothingEyesightBlur", true, "Whether characters who need glasses get a blurry screen without eyewear.", nil, {
	category = "clothing"
})
ix.config.Add("clothingEyesightBlurStrength", 0.55, "Motion blur strength while a glasses-wearer has no eyewear equipped.", nil, {
	data = {min = 0, max = 1, decimals = 2},
	category = "clothing"
})

if (!CLIENT) then
	return
end

-- does this character require glasses? read the creation bodygroups: the
-- glasses group (matched by name on the character model) with submodel > 0.
local function RequiresGlasses(character)
	local groups = character:GetData("groups")

	if (!istable(groups)) then
		return false
	end

	local client = LocalPlayer()

	for index, sub in pairs(groups) do
		index = tonumber(index)
		sub = tonumber(sub)

		if (index and sub and sub > 0) then
			local name = client:GetBodygroupName(index)

			if (name and name:lower():find("glasses")) then
				return true
			end
		end
	end

	return false
end

-- is any eyes-slot clothing currently equipped?
local function HasEyewear(character)
	local inventory = character:GetInventory()

	if (!inventory) then
		return false
	end

	for item in inventory:Iter() do
		if (item.isClothing and item.slot == "eyes" and item:GetData("equip") == true) then
			return true
		end
	end

	return false
end

local eyesightBlur = 0 -- eased current DrawAlpha

hook.Add("RenderScreenspaceEffects", "ixClothingEyesightBlur", function()
	if (!ix.config.Get("clothingEyesightBlur", true) or !ix.config.Get("clothingSystem", true)) then
		eyesightBlur = 0

		return
	end

	local client = LocalPlayer()
	local character = IsValid(client) and client:GetCharacter()
	local target = 0

	if (character and client:Alive() and RequiresGlasses(character) and !HasEyewear(character)) then
		target = ix.config.Get("clothingEyesightBlurStrength", 0.55)
	end

	eyesightBlur = math.Approach(eyesightBlur, target, FrameTime() * 1.5)

	if (eyesightBlur > 0.005) then
		DrawMotionBlur(0.2, eyesightBlur, 0.01)
	end
end)