local PLUGIN = PLUGIN

PLUGIN.name = "Clothing"
PLUGIN.author = "Mr. Woods"
PLUGIN.description = "Wearable clothing items that apply bodygroups and/or full model swaps, with slots, layering and persistence."

ix.config.Add("clothingSystem", true, "Whether or not the clothing system is active.", nil, {
	category = "clothing"
})

ix.clothing = ix.clothing or {}

-- poor eyesight: glasses-wearers get a blurry screen without eyewear (client)
ix.util.Include("cl_eyesight.lua")

-- resolve a clothing bodyGroups key to a bodygroup index on the client's
-- current model. numeric keys are indices; string keys are group names.
-- the pandafishizens models name the head group "headgear" while items
-- were authored with "head", so a small alias table bridges the gap.
ix.clothing.bodygroupAliases = {
	head = "headgear"
}

function ix.clothing.ResolveBodygroup(client, key)
	if (isnumber(key)) then
		-- torso items were authored with numeric key 0 (the torso group on
		-- the original citizen models). on models where group 0 is something
		-- else (e.g. pandafishizens' "male_05" variant group), remap 0 to the
		-- real torso group so shirts actually apply.
		if (key == 0) then
			local name = client:GetBodygroupName(0)

			if (name and name:lower() != "torso") then
				local torso = client:FindBodygroupByName("torso")

				if (torso > -1) then
					return torso
				end
			end
		end

		return key
	end

	if (!isstring(key)) then
		return -1
	end

	local index = client:FindBodygroupByName(key)

	if (index == -1) then
		local alias = ix.clothing.bodygroupAliases[key:lower()]

		if (alias) then
			index = client:FindBodygroupByName(alias)
		end
	end

	return index
end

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

		-- baseline creation groups, EXCEPT groups managed by clothing: those
		-- start at 0 so unequipping an item actually removes its look (e.g.
		-- taking glasses off clears the glasses bodygroup). equipped items
		-- re-apply their own values in the layering pass below.
		local managed = {}

		local function markManaged(map)
			if (!istable(map)) then
				return
			end

			for key, _ in pairs(map) do
				managed[ix.clothing.ResolveBodygroup(client, key)] = true
			end
		end

		-- every clothing item in the inventory manages its groups, equipped
		-- or not: an unequipped beanie must not leave the creation baseline
		-- fighting the equipped hat over the same group
		local inventory = character:GetInventory()

		if (inventory) then
			for item in inventory:Iter() do
				if (item.isClothing) then
					markManaged(item.bodyGroups)

					if (isfunction(item.GetBodyGroups)) then
						markManaged(item:GetBodyGroups(client))
					end
				end
			end
		end

		local groups = character:GetData("groups", {})

		for index, value in pairs(groups) do
			local idx = tonumber(index)

			if (idx) then
				local name = client:GetBodygroupName(idx)

				-- the eyes group is always clothing-managed for characters
				-- who need glasses, even with no eyewear in the inventory
				if (name and name:lower():find("glasses")) then
					managed[idx] = true
				end

				if (!managed[idx]) then
					client:SetBodygroup(idx, tonumber(value) or 0)
				end
			end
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
					local index = ix.clothing.ResolveBodygroup(client, name)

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
						local index = ix.clothing.ResolveBodygroup(client, name)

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

	-- character creation: grant and equip the clothing items matching the
	-- bodygroups chosen in the creation form (torso, legs, and glasses from
	-- the EYESIGHT checkbox). the stored "groups" data maps bodygroup index
	-- -> submodel; items are matched by their static/dynamic bodyGroups.
	hook.Add("OnCharacterCreated", "ixClothingCreationOutfit", function(client, character)
		if (!ix.config.Get("clothingSystem", true)) then
			return
		end

		local groups = character:GetData("groups")
		local inventory = character:GetInventory()

		if (!istable(groups) or !inventory) then
			return
		end

		-- resolve a bodygroup index to the model's group name. temporarily
		-- apply the character's model to read its studio data, then restore
		-- whatever the player currently wears.
		local oldModel = IsValid(client) and client:GetModel() or nil
		local charModel = character:GetModel()

		if (IsValid(client)) then
			client:SetModel(istable(charModel) and charModel[1] or charModel)
		end

		local function groupName(index)
			if (!IsValid(client)) then
				return nil
			end

			return client:GetBodygroupName(index)
		end

		-- does this item set the given group (by name or index) to sub?
		local function itemSets(item, index, name, sub)
			if (istable(item.bodyGroups)) then
				for key, value in pairs(item.bodyGroups) do
					if ((key == index or (isstring(key) and name and key:lower() == name:lower()))
						and value == sub) then
						return true
					end
				end
			end

			if (isfunction(item.GetBodyGroups)) then
				local ok, dynamic = pcall(item.GetBodyGroups, item, client)

				if (ok and istable(dynamic)) then
					for key, value in pairs(dynamic) do
						if ((key == index or (isstring(key) and name and key:lower() == name:lower()))
							and value == sub) then
							return true
						end
					end
				end
			end

			return false
		end

		-- outfit one creation group: find the matching clothing item, add it
		-- to the inventory and equip it. inventory:Add returns grid x, y (or
		-- false), NOT the item — the instance is created asynchronously, so
		-- the equip flag is passed as initial item data instead.
		local function outfit(index, sub)
			local name = groupName(index)
			local lower = name and name:lower() or ""

			-- only outfit the creation-form groups: torso, legs, glasses
			if (!lower:find("torso") and !lower:find("legs") and !lower:find("glasses")) then
				return
			end

			for uniqueID, itemClass in pairs(ix.item.list) do
				if (itemClass.isClothing and itemSets(itemClass, index, name, sub)) then
					inventory:Add(uniqueID, 1, {equip = true})

					break
				end
			end
		end

		-- deterministic order (legs, torso, glasses) so a failure in one
		-- group can never abort the rest
		local ordered = {}

		for index, sub in pairs(groups) do
			index = tonumber(index)
			sub = tonumber(sub)

			if (index and sub) then
				ordered[#ordered + 1] = {index = index, sub = sub}
			end
		end

		table.sort(ordered, function(a, b) return a.index < b.index end)

		for _, entry in ipairs(ordered) do
			local ok, err = pcall(outfit, entry.index, entry.sub)

			if (!ok) then
				ErrorNoHalt("[Clothing] creation outfit failed for bodygroup "
					.. entry.index .. ": " .. tostring(err) .. "\n")
			end
		end

		-- restore the player's previous model; spawn/loadout re-applies the
		-- character appearance and equipped clothing afterwards
		if (IsValid(client) and oldModel) then
			client:SetModel(oldModel)
		end
	end)
end
