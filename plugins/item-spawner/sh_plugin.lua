local PLUGIN = PLUGIN

PLUGIN.name = "Item Spawner"
PLUGIN.author = "Mr. Woods"
PLUGIN.description = "Admin item spawner in the Directory: browse every item by category, spawn in front of you or give yourself stacks."

-- ---------------------------------------------------------------------------
-- server commands (superadmin only; the client menu is gated the same way)
-- ---------------------------------------------------------------------------
if (SERVER) then
	util.AddNetworkString("ixItemSpawner")

	-- resolve an item uniqueID, tolerating display-name matches like the
	-- framework's CharGiveItem command does
	local function ResolveItem(uniqueID)
		uniqueID = tostring(uniqueID):lower()

		if (ix.item.list[uniqueID]) then
			return uniqueID
		end

		for k, v in SortedPairs(ix.item.list) do
			if (ix.util.StringMatches(v.name, uniqueID)) then
				return k
			end
		end
	end

	net.Receive("ixItemSpawner", function(length, client)
		if (!client:IsSuperAdmin()) then
			return
		end

		local action = net.ReadString()
		local uniqueID = ResolveItem(net.ReadString())

		if (!uniqueID) then
			client:NotifyLocalized("itemNoExist")

			return
		end

		local character = client:GetCharacter()

		if (!character) then
			return
		end

		if (action == "spawn") then
			-- spawn one item entity at the framework's drop position in
			-- front of the player (hull-traced, collision-aware)
			ix.item.Spawn(uniqueID, client:GetItemDropPos(), function(item, entity)
				if (IsValid(entity)) then
					entity:SetPos(client:GetItemDropPos(entity))
				end
			end)

			client:NotifyLocalized("itemCreated")
		elseif (action == "give") then
			local amount = math.Clamp(net.ReadUInt(8), 1, 10)
			local bSuccess, error = character:GetInventory():Add(uniqueID, amount)

			if (bSuccess) then
				client:NotifyLocalized("itemCreated")
			else
				client:NotifyLocalized(tostring(error))
			end
		end
	end)
end
