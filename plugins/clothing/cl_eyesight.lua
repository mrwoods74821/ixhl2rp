-- ---------------------------------------------------------------------------
-- poor eyesight (client): characters created with the "requires glasses"
-- tick box (glasses bodygroup > 0 in the stored creation groups) need their
-- glasses. while no eyes-slot item is equipped, the screen is genuinely out
-- of focus (pp/blurscreen defocus passes, works even standing still). putting
-- glasses (or goggles/sunglasses) back on clears it. characters who do NOT
-- require glasses get the same blur while wearing eyewear instead.
-- ---------------------------------------------------------------------------
ix.config.Add("clothingEyesightBlur", true, "Whether characters who need glasses get a blurry screen without eyewear.", nil, {
	category = "clothing"
})
ix.config.Add("clothingEyesightBlurStrength", 6, "Defocus blur strength while a glasses-wearer has no eyewear equipped.", nil, {
	data = {min = 0, max = 20, decimals = 1},
	category = "clothing"
})

if (!CLIENT) then
	return
end

local blurMat = Material("pp/blurscreen")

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

local eyesightBlur = 0 -- eased current blur strength

hook.Add("RenderScreenspaceEffects", "ixClothingEyesightBlur", function()
	if (!ix.config.Get("clothingEyesightBlur", true) or !ix.config.Get("clothingSystem", true)) then
		eyesightBlur = 0

		return
	end

	local client = LocalPlayer()
	local character = IsValid(client) and client:GetCharacter()
	local target = 0

	if (character and client:Alive()) then
		local needs = RequiresGlasses(character)
		local wearing = HasEyewear(character)

		-- glasses-wearers blur WITHOUT eyewear; everyone else blurs WITH it
		if (needs != wearing) then
			target = ix.config.Get("clothingEyesightBlurStrength", 6)
		end
	end

	eyesightBlur = math.Approach(eyesightBlur, target, FrameTime() * 8)

	if (eyesightBlur > 0.05) then
		-- real defocus: capture the scene and draw it back through the
		-- blurscreen shader in several passes of increasing radius
		render.UpdateScreenEffectTexture()

		surface.SetMaterial(blurMat)
		surface.SetDrawColor(255, 255, 255, 255)

		for i = 1, 3 do
			blurMat:SetFloat("$blur", (i / 3) * eyesightBlur)
			blurMat:Recompute()
			surface.DrawTexturedRect(0, 0, ScrW(), ScrH())
		end
	end
end)