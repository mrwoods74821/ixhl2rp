ITEM.name = "Bandage"
ITEM.model = Model("models/stuff/bandages.mdl")
ITEM.description = "A clean roll of bandage. Apply it to a bleeding limb to stop the bleeding and help it heal."
ITEM.category = "Medical"
ITEM.width = 1
ITEM.height = 1
ITEM.price = 15
ITEM.weight = 0.1

-- right-click -> Apply: one sub-option per currently bleeding limb. the
-- chosen limb's hitgroup is passed to OnRun as data.hitGroup.
ITEM.functions.Apply = {
	name = "Apply",
	tip = "Apply to a bleeding limb.",
	icon = "icon16/heart.png",
	isMulti = true,
	multiOptions = function(item, client)
		local options = {}
		local character = client:GetCharacter()

		if (!character) then
			return options
		end

		local bleeding = character:GetData("limbBleeding", {})

		-- readable order: head, torso, then limbs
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

		client:Notify("You bandage your " .. (ix.limb.names[data.hitGroup] or "limb") .. ".")
		client:EmitSound("willardnetworks/inventory/inv_bandage.wav", 75, 100, 0.5)

		-- the bandage is used up; it comes back dirty when removed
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