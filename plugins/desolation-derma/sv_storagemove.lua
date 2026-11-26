-- Storage auto-slot moves. The desolation storage view (cl_storage.lua)
-- sends ixInventoryMove with destination 0,0 meaning "first free slot".
-- The framework handler places items at exactly the cell it receives and
-- never auto-finds (Transfer only calls FindEmptySlot for nil x/y, and the
-- net protocol cannot carry nil), so a fixed cell overwrote whatever was
-- already there and destroyed the previous item. Client-side slot picking
-- races when several items move before the server echoes the slots back.
--
-- Fix: replace the framework's ixInventoryMove receiver with a version
-- that resolves destination 0,0 server-side (authoritative, race-free).
-- All other messages follow the exact framework logic, reproduced here
-- because a net stream cannot be unread and handed back to the original.

if (!SERVER) then
	return
end

local function NetworkInventoryMove(receiver, invID, itemID, oldX, oldY, x, y)
	net.Start("ixInventoryMove")
		net.WriteUInt(invID, 32)
		net.WriteUInt(itemID, 32)
		net.WriteUInt(oldX, 6)
		net.WriteUInt(oldY, 6)
		net.WriteUInt(x, 6)
		net.WriteUInt(y, 6)
	net.Send(receiver)
end

net.Receive("ixInventoryMove", function(length, client)
	local oldX, oldY, x, y = net.ReadUInt(6), net.ReadUInt(6), net.ReadUInt(6), net.ReadUInt(6)
	local invID, newInvID = net.ReadUInt(32), net.ReadUInt(32)

	local character = client:GetCharacter()

	if (!character) then
		return
	end

	local inventory = ix.item.inventories[invID]

	if (!inventory) then
		return
	end

	if (!((inventory.owner and inventory.owner == character:GetID()) or inventory:OnCheckAccess(client))) then
		return
	end

	local item = inventory:GetItemAt(oldX, oldY)

	if (!item) then
		return
	end

	if (newInvID and invID != newInvID) then
		local inventory2 = ix.item.inventories[newInvID]

		if (inventory2) then
			-- desolation auto-slot: destination 0,0 = first free cell.
			-- resolve it here so rapid successive moves cannot collide.
			local tx, ty = x, y

			if (x == 0 and y == 0) then
				tx, ty = inventory2:FindEmptySlot(item.width, item.height, true)

				if (!tx or !ty) then
					client:NotifyLocalized("noFit")

					return
				end
			end

			local bStatus, error = item:Transfer(newInvID, tx, ty, client)

			if (!bStatus) then
				NetworkInventoryMove(
					client, item.invID, item:GetID(), item.gridX, item.gridY, item.gridX, item.gridY
				)

				client:NotifyLocalized(error or "unknownError")
			end
		end

		return
	end

	-- same-inventory move: framework logic, unchanged
	if (inventory:CanItemFit(x, y, item.width, item.height, item)) then
		item.gridX = x
		item.gridY = y

		for x2 = 0, item.width - 1 do
			for y2 = 0, item.height - 1 do
				local previousX = inventory.slots[oldX + x2]

				if (previousX) then
					previousX[oldY + y2] = nil
				end
			end
		end

		for x2 = 0, item.width - 1 do
			for y2 = 0, item.height - 1 do
				inventory.slots[x + x2] = inventory.slots[x + x2] or {}
				inventory.slots[x + x2][y + y2] = item
			end
		end

		local receivers = inventory:GetReceivers()

		if (istable(receivers)) then
			local filtered = {}

			for _, v in ipairs(receivers) do
				if (v != client) then
					filtered[#filtered + 1] = v
				end
			end

			if (#filtered > 0) then
				NetworkInventoryMove(
					filtered, invID, item:GetID(), oldX, oldY, x, y
				)
			end
		end

		if (!inventory.noSave) then
			local query = mysql:Update("ix_items")
				query:Update("x", x)
				query:Update("y", y)
				query:Where("item_id", item.id)
			query:Execute()
		end
	else
		NetworkInventoryMove(
			client, item.invID, item:GetID(), item.gridX, item.gridY, item.gridX, item.gridY
		)
	end
end)
