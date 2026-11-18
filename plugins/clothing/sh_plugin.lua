local PLUGIN = PLUGIN

PLUGIN.name = "Clothing"
PLUGIN.author = "Mr. Woods"
PLUGIN.description = "Wearable clothing items that apply bodygroups and/or full model swaps, with slots, layering and persistence."

ix.config.Add("clothingSystem", true, "Whether or not the clothing system is active.", nil, {
	category = "clothing"
})

ix.clothing = ix.clothing or {}

if (SERVER) then
	-- gather every equipped clothing item in the character's inventory,
	-- sorted deterministically (slot then uniqueID) so layering is stable.
	function ix.clothing.GetEquipped(client)
		local character = client:GetCharacter()
		local equipped = {}

		if (!character or !character:GetInventory()) then
			return equipped
		end

		for item, _ in character:GetInventory():Iter() do
			if (item.isClothing and item:GetData("equip") == true) then
				equipped[#equipped + 1] = item
			end
		end

		table.sort(equipped, function(a, b)
			local slotA, slotB = a.slot or "clothing", b.slot or "clothing"

			if (slotA == slotB) then
				return (a.uniqueID or "") < (b.uniqueID or "")
			end

			return slotA < slotB
		end)

		return equipped
	end

	-- recompute the player's appearance from scratch: reset to the character's
	-- natural model/skin/bodygroups, then layer every equipped clothing item on
	-- top. idempotent, so it is safe to call on equip, unequip and spawn.
	-- clothing changes are visual-only (client:SetModel, not character:SetModel)
	-- so the persisted character model stays the natural one and restoration is
	-- always correct.
	function ix.clothing.Reapply(client)
		if (!ix.config.Get("clothingSystem", true)) then
			return
		end

		if (!IsValid(client) or !client:GetCharacter()) then
			return
		end

		local character = client:GetCharacter()

		-- reset to the natural appearance stored on the character
		local naturalModel = character:GetModel()
		client:SetModel(istable(naturalModel) and naturalModel[1] or naturalModel)
		client:SetSkin(character:GetData("skin", 0))
		client:ResetBodygroups()

		for index, value in pairs(character:GetData("groups", {})) do
			client:SetBodygroup(index, value)
		end

		-- clear any clothing submaterials before re-layering
		for index, _ in ipairs(client:GetMaterials()) do
			if (client:GetSubMaterial(index - 1) != "") then
				client:SetSubMaterial(index - 1)
			end
		end

		-- layer each equipped clothing item
		for _, item in ipairs(ix.clothing.GetEquipped(client)) do
			if (item.replacement) then
				client:SetModel(item.replacement)
			end

			if (item.skin) then
				client:SetSkin(item.skin)
			end

			if (istable(item.bodyGroups)) then
				for name, value in pairs(item.bodyGroups) do
					local index = isnumber(name) and name or client:FindBodygroupByName(name)

					if (index and index > -1) then
						client:SetBodygroup(index, value)
					end
				end
			end

			-- dynamic bodygroups: an item can override GetBodyGroups(client) to
			-- return a map based on its own state (e.g. rolled-up sleeves).
			-- applied after the static bodyGroups so it takes precedence.
			if (isfunction(item.GetBodyGroups)) then
				local dynamic = item:GetBodyGroups(client)

				if (istable(dynamic)) then
					for name, value in pairs(dynamic) do
						local index = isnumber(name) and name or client:FindBodygroupByName(name)

						if (index and index > -1) then
							client:SetBodygroup(index, value)
						end
					end
				end
			end

			if (istable(item.subMaterials)) then
				for index, path in pairs(item.subMaterials) do
					if (isnumber(index) and isstring(path)) then
						client:SetSubMaterial(index - 1, path)
					end
				end
			end
		end
	end

	-- re-apply clothing after the character's natural appearance is set up on
	-- spawn/load. PostPlayerLoadout runs once the inventory is loaded, so the
	-- equipped item instances are available to read.
	function PLUGIN:PostPlayerLoadout(client)
		ix.clothing.Reapply(client)
	end

	-- dev command: force a re-apply (useful after editing item definitions)
	ix.command.Add("ClothingReapply", {
		description = "Re-apply your equipped clothing.",
		OnRun = function(self, client)
			ix.clothing.Reapply(client)
			ix.util.Notify("Clothing re-applied.", client)
		end
	})

	-- per-limb protection from equipped clothing. each item may declare a
	-- protection map: { [HITGROUP_*] = fraction absorbed (0-1) }. kevlar
	-- protects the chest, padded pants the legs, helmets the head, armbands
	-- the left arm. for a given hitgroup the strongest equipped piece applies;
	-- they do not stack. reduces both health and limb damage by scaling the
	-- damage event before the limbs plugin reads it.
	function ix.clothing.GetProtection(client, hitGroup)
		local best = 0

		for _, item in ipairs(ix.clothing.GetEquipped(client)) do
			local map = item.protection

			if (istable(map)) then
				local protection = map[hitGroup]

				if (isnumber(protection) and protection > best) then
					best = protection
				end
			end
		end

		return math.Clamp(best, 0, 1)
	end

	hook.Add("EntityTakeDamage", "ixClothingProtection", function(entity, damageInfo)
		if (!ix.config.Get("clothingSystem", true)) then
			return
		end

		if (!IsValid(entity) or !entity:IsPlayer() or !entity:Alive() or !entity:GetCharacter()) then
			return
		end

		local hitGroup = entity:LastHitGroup()

		if (!hitGroup) then
			return
		end

		local protection = ix.clothing.GetProtection(entity, hitGroup)

		if (protection <= 0) then
			return
		end

		damageInfo:ScaleDamage(1 - protection)
	end)
end
