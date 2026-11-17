local PLUGIN = PLUGIN

PLUGIN.name = "Desolation Derma"
PLUGIN.author = "Mr. Woods"
PLUGIN.description = "Derma UI override set for desolation."

-- The loader auto-includes derma/ (and libs/, languages/, commands, entities/)
-- before this manifest runs; no includes needed here.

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
