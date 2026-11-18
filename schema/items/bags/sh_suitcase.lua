ITEM.name = "Suitcase"
ITEM.description = "A small suitcase."
ITEM.model = Model("models/weapons/w_suitcase_passenger.mdl")
ITEM.weight = 2.5

-- View opens the suitcase through the desolation storage view (slot grid
-- left, weight-based personal inventory right) instead of the framework's
-- bare grid window. transfers still go through ixInventoryMove, so fit,
-- access and carry-weight checks are unchanged.
if (CLIENT) then
	ITEM.functions.View = {
		icon = "icon16/briefcase.png",
		OnClick = function(item)
			local index = item:GetData("id", "")

			if (!index) then
				return false
			end

			local inventory = ix.item.inventories[index]

			if (!inventory or !inventory.slots) then
				ErrorNoHalt("[Helix] Attempt to view an uninitialized inventory '" .. index .. "'\n")
				return false
			end

			-- close the menu so the storage view owns the screen (the
			-- framework's ixStorageOpen handler does the same)
			if (IsValid(ix.gui.menu)) then
				ix.gui.menu:Remove()
			end

			local panel = vgui.Create("ixStorageView")
			panel:SetStorageID(index)
			panel:SetStorageTitle(item.GetName and item:GetName() or L(item.name))
			panel:SetStorageInventory(inventory)

			return false
		end,
		OnCanRun = function(item)
			return !IsValid(item.entity) and item:GetData("id") != nil
		end
	}
end