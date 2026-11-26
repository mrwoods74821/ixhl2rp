local PLUGIN = PLUGIN

PLUGIN.name = "Desolation Derma"
PLUGIN.author = "Mr. Woods"
PLUGIN.description = "Derma UI override set for desolation."

-- The loader auto-includes derma/ (and libs/, languages/, commands, entities/)
-- before this manifest runs; loose root files are NOT auto-included.
-- sv_storagemove.lua replaces the framework's ixInventoryMove receiver to
-- resolve "first free slot" (destination 0,0) server-side; it must load
-- after the framework registered its receiver, which the manifest satisfies.
ix.util.Include("sv_storagemove.lua")

-- ---------------------------------------------------------------------------
-- Weight-based inventory (Clockwork-style). Helix stores items in a grid; we
-- keep that storage/networking but present a flat, weight-capped list. Each
-- item gets a weight, the character has a max carry weight, and transfers
-- that would exceed it are vetoed.
-- ---------------------------------------------------------------------------
ix.cw = ix.cw or {}

-- max carry weight in kg (Clockwork's GetMaxWeight equivalent). registered
-- via Add (not SetDefault) so it has a type and is networked/configurable;
-- ix.config.Get ignores dummy entries that lack a type.
ix.config.Add("cwMaxWeight", 30, "The maximum weight (kg) a character can carry.", nil, {
	data = {min = 1, max = 200},
	category = "desolation"
})

-- default weight per item (kg) when an item defines no ITEM.weight
ix.cw.defaultItemWeight = 1

-- weight overrides by uniqueID; items can also set ITEM.weight directly.
ix.cw.itemWeights = ix.cw.itemWeights or {}

-- resolve an item's weight: explicit field > override table > default
function ix.cw.GetItemWeight(item)
	if (!item) then
		return 0
	end

	if (isnumber(item.weight)) then
		return item.weight
	end

	local override = ix.cw.itemWeights[item.uniqueID]

	if (isnumber(override)) then
		return override
	end

	return ix.cw.defaultItemWeight
end

-- total weight of everything in an inventory (including bags)
function ix.cw.GetInventoryWeight(inventory)
	if (!inventory or !inventory.GetItems) then
		return 0
	end

	local weight = 0

	for _, item in pairs(inventory:GetItems()) do
		weight = weight + ix.cw.GetItemWeight(item)
	end

	return weight
end

-- the local/owned character's max carry weight
function ix.cw.GetMaxWeight(client)
	return ix.config.Get("cwMaxWeight", 30)
end

-- ---------------------------------------------------------------------------
-- Storage weight limits. Containers and bags get a max weight; a transfer
-- that would exceed it is vetoed server-side, and the storage UI shows a
-- weight bar for the container side.
-- ---------------------------------------------------------------------------
ix.cw.storageWeightPerCell = ix.cw.storageWeightPerCell or 5

-- explicit max weight (kg) per bag item, keyed by uniqueID. realistic
-- capacity for what the bag actually is. bags not listed fall back to
-- grid area * storageWeightPerCell.
ix.cw.bagMaxWeights = ix.cw.bagMaxWeights or {
	suitcase = 15
}

-- max weight for a storage inventory. priority:
--   1. explicit vars.cwMaxWeight on the inventory
--   2. bagMaxWeights[uniqueID] for bags
--   3. grid area * kg-per-cell for containers and other bags
-- returns nil for non-storage inventories (character inventories use
-- GetMaxWeight instead).
function ix.cw.GetStorageMaxWeight(inventory)
	if (!inventory) then
		return nil
	end

	local vars = inventory.vars

	if (vars and isnumber(vars.cwMaxWeight)) then
		return vars.cwMaxWeight
	end

	-- only storages: ix.inventory.New sets vars.isBag to the inventory type for
	-- every typed inventory (bags use their uniqueID, containers "container:<model>").
	-- character inventories are created with no type, so vars.isBag is absent.
	local invType = vars and vars.isBag
	local isStorage = isstring(invType) and (invType:sub(1, 10) == "container:" or ix.item.list[invType] != nil)

	if (!isStorage) then
		return nil
	end

	-- explicit per-bag capacity
	if (isstring(invType) and isnumber(ix.cw.bagMaxWeights[invType])) then
		return ix.cw.bagMaxWeights[invType]
	end

	local w, h = inventory:GetSize()

	if (!w or !h or w < 1 or h < 1) then
		return nil
	end

	return w * h * ix.cw.storageWeightPerCell
end

if (SERVER) then
	-- veto any transfer that would push the destination inventory over its
	-- owner's max carry weight. fires for pickups, gives, and bag moves.
	hook.Add("CanTransferItem", "ixCWWeightLimit", function(item, curInv, targetInv)
		if (!targetInv or !targetInv.GetOwner) then
			return
		end

		-- moving within the same inventory doesn't change total weight
		if (curInv and curInv:GetID() == targetInv:GetID()) then
			return
		end

		local adding = ix.cw.GetItemWeight(item)
		local current = ix.cw.GetInventoryWeight(targetInv)

		-- storage weight limit (containers, bags): applies regardless of owner
		local storageMax = ix.cw.GetStorageMaxWeight(targetInv)

		if (storageMax and current + adding > storageMax) then
			return false
		end

		-- character carry weight limit
		local owner = targetInv:GetOwner()

		if (!IsValid(owner) or !owner:GetCharacter()) then
			return
		end

		local maxWeight = ix.cw.GetMaxWeight(owner)

		if (current + adding > maxWeight) then
			return false
		end
	end)
end

-- The preferred-role creation stage sends a "class" payload key. Helix's
-- class var has no OnValidate, so the server would strip it; give it one
-- (shared: the server validates payloads, the client mirrors the check).
local classVar = ix.char.vars.class

if (classVar and !classVar.OnValidate) then
	classVar.OnValidate = function(_, value, payload)
		if (value == nil) then
			return true
		end

		local info = istable(ix.class.list) and ix.class.list[value]
		local faction = payload and ix.faction.indices[payload.faction]

		if (info and faction and info.faction == faction.index) then
			-- persist as character data too: the framework resets the class
			-- var to the faction default on every load, and sv_hooks restores
			-- the preferred role from this key
			if (SERVER and payload) then
				payload.data = payload.data or {}
				payload.data.preferredClass = value
			end

			return true
		end

		return false, "unknownError"
	end
end

-- relocation cities offered at character creation (City 17 excluded).
-- shared so the creation UI and the server-side validation use one list.
ix.cw = ix.cw or {}
ix.cw.relocationCities = {
	{city = 8,  location = "Tokyo, Japan"},
	{city = 11, location = "Rio de Janeiro, Brazil"},
	{city = 12, location = "Bangor, Maine, USA"},
	{city = 13, location = "Lilongwe, Malawi"},
	{city = 14, location = "Cabo San Lucas, Mexico"},
	{city = 15, location = "Ashgabat, Turkmenistan"},
	{city = 16, location = "Kampala, Uganda"},
	{city = 24, location = "Kabul, Afghanistan"},
	{city = 27, location = "Casper, Wyoming, USA"},
	{city = 40, location = "Tirana, Albania"},
	{city = 49, location = "Lagos, Nigeria"}
}

-- the creation form sends a "relocation" payload key (the city number).
-- only the data column persists arbitrary keys, so store it there, same
-- pattern as preferredClass above.
ix.char.RegisterVar("relocation", {
	bNoDisplay = true,
	index = 3,
	OnValidate = function(_, value, payload)
		if (value == nil) then
			return true
		end

		for _, v in ipairs(ix.cw.relocationCities) do
			if (v.city == value) then
				if (SERVER and payload) then
					payload.data = payload.data or {}
					payload.data.relocation = value
				end

				return true
			end
		end

		return false, "unknownError"
	end
})

-- the creation form sends a "skin" payload key (the model skin index, which
-- swaps the face texture). store it in the data column; sv_hooks applies it.
ix.char.RegisterVar("skin", {
	bNoDisplay = true,
	index = 3,
	OnValidate = function(_, value, payload)
		if (value == nil) then
			return true
		end

		local skin = tonumber(value)

		if (!skin or skin < 0) then
			return false, "unknownError"
		end

		if (SERVER and payload) then
			payload.data = payload.data or {}
			payload.data.skin = math.floor(skin)
		end

		return true
	end
})

-- the creation form sends a "bodygroups" payload key (a table mapping
-- bodygroup id -> submodel index) for clothing selection. store it in the
-- data column like preferredClass/relocation; sv_hooks applies it on spawn.
ix.char.RegisterVar("bodygroups", {
	bNoDisplay = true,
	index = 3,
	OnValidate = function(_, value, payload)
		if (value == nil) then
			return true
		end

		if (!istable(value)) then
			return false, "unknownError"
		end

		local clean = {}

		for k, v in pairs(value) do
			local id = tonumber(k)
			local sub = tonumber(v)

			if (id and sub and id >= 0 and sub >= 0) then
				clean[id] = math.floor(sub)
			end
		end

		if (SERVER and payload) then
			payload.data = payload.data or {}
			payload.data.groups = clean
		end

		return true
	end
})


-- ---------------------------------------------------------------------------
-- Story paths at character creation. A short narrative choice recorded on
-- the character: the id is the durable value (kept in the data column for
-- other systems to read), the name/description are what the creation UI
-- shows. Only factions listed here get the STORY form; the ids are written
-- so saved characters stay valid if the option text is ever revised.
-- ---------------------------------------------------------------------------
ix.cw.storyOptions = {
	[FACTION_CITIZEN] = {
		{
			id = "relocated",
			name = "Relocated Citizen",
			description = "Newly transferred into City 17 by the Combine relocation program. Your identification is valid, your papers are on file, and you answer to the city's routines like everyone else."
		},
		{
			id = "noncitizen",
			name = "Non-Citizen",
			description = "You hold no citizen ID and no sanctioned place in the city. You slipped past the cordon and scratch out a living in the outskirts and wasteland, far from the reach of Civil Protection."
		}
	},
	[FACTION_VORTIGAUNT] = {
		{
			id = "enslaved",
			name = "Enslaved Vortigaunt",
			description = "Broken and leashed to the Combine, you work the city at your handlers' command. To them your kind is equipment, and you are treated as such.",

			-- the restraints are part of the story: bodygroup indices on the
			-- vortigaunt model are 0 = vortigaunt (single option), 1 = Collar,
			-- 2 = Shackles, 3 = Coat
			bodygroups = {[0] = 0, [1] = 1, [2] = 1, [3] = 0}
		},
		{
			id = "freed",
			name = "Freed Vortigaunt",
			description = "Out where the Combine cannot reach, you live free among the outskirts and the wasteland. Nothing leashes you, and the Vortessence flows through you openly.",

			-- free: nothing strapped on, every group off
			bodygroups = {[0] = 0, [1] = 0, [2] = 0, [3] = 0}
		}
	}
}

-- story options for a faction index, or nil when the faction has no story choice
function ix.cw.GetStoryOptions(factionIndex)
	local options = istable(ix.cw.storyOptions) and ix.cw.storyOptions[factionIndex]

	return istable(options) and options or nil
end

-- the creation form sends a "story" payload key (an option id). it must be
-- one of the chosen faction's options; stored in the data column like the
-- relocation/skin/bodygroup keys above.
ix.char.RegisterVar("story", {
	bNoDisplay = true,
	index = 3,
	OnValidate = function(_, value, payload)
		if (value == nil) then
			return true
		end

		local faction = payload and ix.faction.indices[payload.faction]
		local options = ix.cw.GetStoryOptions(faction and faction.index or nil)

		if (options) then
			for _, option in ipairs(options) do
				if (option.id == value) then
					if (SERVER and payload) then
						payload.data = payload.data or {}
						payload.data.story = value

						-- an option may prescribe the character's bodygroups
						-- (enslaved vortigaunts get collar + shackles); stored
						-- as data.groups, the same key the glasses checkbox and
						-- the clothing reapply use
						if (istable(option.bodygroups)) then
							payload.data.groups = table.Copy(option.bodygroups)
						end
					end

					return true
				end
			end
		end

		return false, "unknownError"
	end
})
