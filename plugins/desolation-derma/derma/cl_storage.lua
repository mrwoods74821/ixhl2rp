-- desolation storage view: suitcase-style slot grid for every storage
-- (containers, player searches), paired with the weight-based personal
-- inventory list. items occupy width x height cells in the storage grid;
-- click an item to take it, click one of yours to stow it, or drag between
-- the two panels. all transfers go through helix's ixInventoryMove, so the
-- server validates fit, access and carry weight exactly as before.

local RECEIVER_NAME = "ixStorageItem"

-- ---------------------------------------------------------------------------
-- storage grid item icon: desolation tile, amber hover, click to transfer
-- ---------------------------------------------------------------------------
local PANEL = {}

AccessorFunc(PANEL, "itemTable", "ItemTable")
AccessorFunc(PANEL, "inventoryID", "InventoryID")

function PANEL:Init()
	self:Droppable(RECEIVER_NAME)
end

function PANEL:OnMousePressed(code)
	if (code == MOUSE_LEFT) then
		if (self:IsDraggable()) then
			self:MouseCapture(true)
			self:DragMousePress(code)
			self.clickX, self.clickY = input.GetCursorPos()
		end
	elseif (code == MOUSE_RIGHT and self.DoRightClick) then
		self:DoRightClick()
	end
end

function PANEL:OnMouseReleased(code)
	local bDragging = dragndrop.IsDragging()

	if (!dragndrop.m_ReceiverSlot or dragndrop.m_ReceiverSlot.Name != RECEIVER_NAME) then
		self:OnDrop(bDragging)
	end

	self:DragMouseRelease(code)
	self:SetZPos(99)
	self:MouseCapture(false)

	-- a press/release without a drag is a click: transfer the item
	if (code == MOUSE_LEFT and !bDragging and self.DoClick) then
		self:DoClick()
	end
end

function PANEL:DoRightClick()
	local itemTable = self.itemTable
	local inventory = self.inventoryID

	if (!itemTable or !inventory) then
		return
	end

	itemTable.player = LocalPlayer()

	local menu = DermaMenu()
	local override = hook.Run("CreateItemInteractionMenu", self, menu, itemTable)

	if (override == true) then
		if (menu.Remove) then
			menu:Remove()
		end

		itemTable.player = nil
		return
	end

	for k, v in SortedPairs(itemTable.functions) do
		if (k == "drop" or k == "combine" or (v.OnCanRun and v.OnCanRun(itemTable) == false)) then
			continue
		end

		if (!v.isMulti) then
			menu:AddOption(L(v.name or k), function()
				itemTable.player = LocalPlayer()
					local send = true

					if (v.OnClick) then
						send = v.OnClick(itemTable)
					end

					if (v.sound) then
						surface.PlaySound(v.sound)
					end

					if (send != false) then
						net.Start("ixInventoryAction")
							net.WriteString(k)
							net.WriteUInt(itemTable.id, 32)
							net.WriteUInt(inventory, 32)
							net.WriteTable({})
						net.SendToServer()
					end
				itemTable.player = nil
			end):SetImage(v.icon or "icon16/brick.png")
		end
	end

	menu:Open()
	itemTable.player = nil
end

function PANEL:OnDrop(bDragging, inventoryPanel, inventory, gridX, gridY)
	local item = self.itemTable

	if (!item or !bDragging) then
		return
	end

	if (IsValid(inventoryPanel) and inventoryPanel.ReceiveStorageDrop) then
		inventoryPanel:ReceiveStorageDrop(self, gridX, gridY)
	end
end

function PANEL:Paint(width, height)
	ix.cw.bgSmallDark:Draw(0, 0, width, height, color_white)
end

function PANEL:PaintOver(width, height)
	local itemTable = self.itemTable

	-- green outline around any equipped item
	if (itemTable and itemTable.GetData and itemTable:GetData("equip")) then
		surface.SetDrawColor(110, 255, 110, 220)
		surface.DrawOutlinedRect(1, 1, width - 2, height - 2, 2)
	end

	if (itemTable and itemTable.PaintOver) then
		itemTable.PaintOver(self, itemTable, width, height)
	end

	-- amber hover border, same as the personal inventory tiles
	if (self:IsHovered()) then
		surface.SetDrawColor(ix.cw.information)

		for i = 0, 1 do
			surface.DrawOutlinedRect(i, i, width - i * 2, height - i * 2)
		end
	end
end

vgui.Register("ixStorageGridItem", PANEL, "SpawnIcon")

-- ---------------------------------------------------------------------------
-- personal inventory tile for the storage view: same look, click to stow
-- ---------------------------------------------------------------------------
PANEL = {}
DEFINE_BASECLASS("ixStorageGridItem")

vgui.Register("ixStorageLocalItem", PANEL, "ixStorageGridItem")

-- ---------------------------------------------------------------------------
-- storage grid panel: fixed cells sized to the inventory's width x height
-- ---------------------------------------------------------------------------
PANEL = {}

AccessorFunc(PANEL, "invID", "InvID", FORCE_NUMBER)

function PANEL:Init()
	self:SetPaintBackground(false)
	self:Receiver(RECEIVER_NAME, self.ReceiveDrop)

	self.slots = {}
	self.panels = {}
	self.iconSize = ix.cw.S(56)
end

function PANEL:SetInventory(inventory)
	self.invID = inventory:GetID()
	self.inventory = inventory

	local w, h = inventory:GetSize()
	self.gridW, self.gridH = w, h

	self:Rebuild()
end

function PANEL:GetPadding()
	return ix.cw.S(6)
end

function PANEL:Rebuild()
	local inventory = self.inventory

	if (!inventory) then
		return
	end

	for _, icon in pairs(self.panels) do
		if (IsValid(icon)) then
			icon:Remove()
		end
	end

	self.panels = {}

	for _, column in ipairs(self.slots) do
		for _, slot in ipairs(column) do
			if (IsValid(slot)) then
				slot:Remove()
			end
		end
	end

	self.slots = {}

	local iconSize = self.iconSize
	local padding = self:GetPadding()

	self:SetSize(self.gridW * iconSize + padding * 2, self.gridH * iconSize + padding * 2)

	for x = 1, self.gridW do
		self.slots[x] = {}

		for y = 1, self.gridH do
			local slot = self:Add("DPanel")
			slot:SetPos(padding + (x - 1) * iconSize, padding + (y - 1) * iconSize)
			slot:SetSize(iconSize, iconSize)
			slot:SetZPos(-999)
			slot.gridX, slot.gridY = x, y
			slot.Paint = function(_, w, h)
				ix.cw.bgSmallDark:Draw(0, 0, w, h, Color(120, 120, 120, 160))
			end

			self.slots[x][y] = slot
		end
	end

	-- one icon per item, anchored at its grid position. items arriving via
	-- ixInventorySet carry no gridX/gridY, so fall back to the slot key.
	local seen = {}

	for x, column in pairs(inventory.slots or {}) do
		for y, item in pairs(column) do
			if (istable(item) and item.id and !seen[item.id]) then
				local anchorX, anchorY = item.gridX or x, item.gridY or y

				if (anchorX == x and anchorY == y) then
					seen[item.id] = true
					self:AddIconItem(item, x, y)
				end
			end
		end
	end

	self:InvalidateLayout(true)
end

function PANEL:AddIconItem(item, x, y)
	local iconSize = self.iconSize
	local padding = self:GetPadding()
	local w, h = item.width or 1, item.height or 1

	if (!self.slots[x] or !self.slots[x][y]) then
		return
	end

	-- replace any existing icon for this item
	if (IsValid(self.panels[item.id])) then
		self.panels[item.id]:Remove()
	end

	local icon = self:Add("ixStorageGridItem")
	icon:SetSize(w * iconSize, h * iconSize)
	icon:SetPos(padding + (x - 1) * iconSize, padding + (y - 1) * iconSize)
	icon:SetZPos(99)
	icon:SetModel(item:GetModel() or "models/props_junk/popcan01a.mdl", item:GetSkin())
	icon:SetItemTable(item)
	icon:SetInventoryID(self.invID)
	icon.gridX, icon.gridY = x, y
	icon.gridW, icon.gridH = w, h
	icon:SetHelixTooltip(function(tooltip)
		ix.hud.PopulateItemTooltip(tooltip, item)
	end)

	icon.DoClick = function(this)
		local view = ix.gui.openedStorage

		if (IsValid(view) and view.TransferFromStorage) then
			view:TransferFromStorage(item)
		end
	end

	self.panels[item.id] = icon

	return icon
end

function PANEL:IsEmpty(x, y, ignoreItem)
	local slot = self.slots[x] and self.slots[x][y]

	if (!slot) then
		return false
	end

	local inventory = self.inventory

	if (!inventory) then
		return false
	end

	local item = (inventory.slots[x] or {})[y]

	return !istable(item) or (ignoreItem and item.id == ignoreItem.id)
end

function PANEL:IsAllEmpty(x, y, w, h, ignoreItem)
	for x2 = 0, w - 1 do
		for y2 = 0, h - 1 do
			if (!self:IsEmpty(x + x2, y + y2, ignoreItem)) then
				return false
			end
		end
	end

	return true
end

-- framework net-handler contract: ixInventoryMove calls icon:Move on the
-- icon's parent panel; ixInventorySet calls panel:AddIcon(model, x, y, w, h,
-- skin). both are satisfied here so server-driven updates render live.
function PANEL:Move(x, y, givenInventory, bNoSend)
	self:Rebuild()
end

function PANEL:AddIcon(model, x, y, w, h, skin)
	local inventory = self.invID and ix.item.inventories[self.invID]

	if (!inventory) then
		return
	end

	local item = inventory:GetItemAt(x, y)

	if (!item) then
		return
	end

	return self:AddIconItem(item, x, y)
end

-- drop from the personal list (or another grid): move into this storage
function PANEL:ReceiveStorageDrop(icon, gridX, gridY)
	local item = icon:GetItemTable()

	if (!item) then
		return
	end

	local oldInvID = icon:GetInventoryID()

	if (oldInvID == self.invID) then
		-- same grid: reposition only if the target cells are free
		if (gridX == icon.gridX and gridY == icon.gridY) then
			return
		end

		if (!self:IsAllEmpty(gridX, gridY, item.width, item.height, item)) then
			return
		end

		net.Start("ixInventoryMove")
			net.WriteUInt(icon.gridX, 6)
			net.WriteUInt(icon.gridY, 6)
			net.WriteUInt(gridX, 6)
			net.WriteUInt(gridY, 6)
			net.WriteUInt(oldInvID, 32)
			net.WriteUInt(self.invID, 32)
		net.SendToServer()

		return
	end

	if (!self:IsAllEmpty(gridX, gridY, item.width, item.height, item)) then
		return
	end

	net.Start("ixInventoryMove")
		net.WriteUInt(icon.gridX or 1, 6)
		net.WriteUInt(icon.gridY or 1, 6)
		net.WriteUInt(gridX, 6)
		net.WriteUInt(gridY, 6)
		net.WriteUInt(oldInvID, 32)
		net.WriteUInt(self.invID, 32)
	net.SendToServer()
end

function PANEL:ReceiveDrop(panels, bDropped, menuIndex, x, y)
	local icon = panels[1]

	if (!IsValid(icon)) then
		self.previewItem = nil
		return
	end

	local padding = self:GetPadding()
	local item = icon:GetItemTable()
	local w, h = (item and item.width or 1), (item and item.height or 1)
	local gridX = math.ceil((x - padding - (w - 1) * self.iconSize * 0.5) / self.iconSize)
	local gridY = math.ceil((y - padding - (h - 1) * self.iconSize * 0.5) / self.iconSize)

	gridX = math.Clamp(gridX, 1, math.max(1, self.gridW - w + 1))
	gridY = math.Clamp(gridY, 1, math.max(1, self.gridH - h + 1))

	if (bDropped) then
		self.previewItem = nil
		self:ReceiveStorageDrop(icon, gridX, gridY)
	else
		self.previewItem = {x = gridX, y = gridY, w = w, h = h, item = item}
	end
end

function PANEL:PaintOver(width, height)
	local preview = self.previewItem

	if (!preview) then
		return
	end

	local bEmpty = self:IsAllEmpty(preview.x, preview.y, preview.w, preview.h, preview.item)
	local padding = self:GetPadding()
	local color = bEmpty and Color(110, 255, 110, 40) or Color(255, 80, 80, 40)

	surface.SetDrawColor(color)
	surface.DrawRect(
		padding + (preview.x - 1) * self.iconSize,
		padding + (preview.y - 1) * self.iconSize,
		preview.w * self.iconSize,
		preview.h * self.iconSize
	)
end

-- signature polling: rebuild when the storage contents change (same
-- pattern the personal weight list uses)
function PANEL:Think()
	local inventory = self.invID and ix.item.inventories[self.invID]

	if (!inventory) then
		return
	end

	if (inventory != self.inventory) then
		self.inventory = inventory
	end

	local count, idSum = 0, 0

	for _, item in pairs(inventory:GetItems()) do
		count = count + 1
		idSum = idSum + (item.id or 0)
	end

	local signature = count .. ":" .. idSum

	if (self.ixLastSignature != signature) then
		self.ixLastSignature = signature
		self:Rebuild()
	end
end

vgui.Register("ixStorageGrid", PANEL, "DPanel")

-- ---------------------------------------------------------------------------
-- personal inventory side: weight bar + category list of clickable tiles
-- ---------------------------------------------------------------------------
PANEL = {}

function PANEL:Init()
	self:SetPaintBackground(false)

	self.weightBar = self:Add("ixCWInventoryWeight")
	self.weightBar:Dock(TOP)
	self.weightBar:DockMargin(0, 0, 0, ix.cw.S(4))

	self.list = self:Add("ixCWPanelList")
	self.list:Dock(FILL)
	self.list:SetPadding(ix.cw.S(8))
	self.list:SetSpacing(ix.cw.S(4))

	self:Rebuild()
end

function PANEL:Rebuild()
	self.list:Clear()

	local character = LocalPlayer():GetCharacter()
	local inventory = character and character:GetInventory()

	if (!inventory) then
		return
	end

	self.invID = inventory:GetID()

	local categories = {}

	for _, item in pairs(inventory:GetItems()) do
		local category = item.category or "misc"
		categories[category] = categories[category] or {}
		categories[category][#categories[category] + 1] = item
	end

	local names = {}

	for name in pairs(categories) do
		names[#names + 1] = name
	end

	table.sort(names)

	for _, name in ipairs(names) do
		local items = categories[name]

		table.sort(items, function(a, b)
			return (a.id or 0) < (b.id or 0)
		end)

		local form = vgui.Create("ixCWBasicForm", self)
		form:SetText(L(name))

		local flow = vgui.Create("DPanelList", form)
		flow:EnableHorizontal(true)
		flow:SetAutoSize(true)
		flow:SetPadding(ix.cw.S(4))
		flow:SetSpacing(ix.cw.S(4))
		flow:SetPaintBackground(false)

		for _, item in ipairs(items) do
			local icon = vgui.Create("ixStorageLocalItem", flow)
			icon:SetSize(ix.cw.S(56), ix.cw.S(56))
			icon:SetModel(item:GetModel() or "models/props_junk/popcan01a.mdl", item:GetSkin())
			icon:SetItemTable(item)
			icon:SetInventoryID(inventory:GetID())
			icon.gridX, icon.gridY = item.gridX or 1, item.gridY or 1
			icon.gridW, icon.gridH = item.width or 1, item.height or 1
			icon:SetHelixTooltip(function(tooltip)
				ix.hud.PopulateItemTooltip(tooltip, item)
			end)

			icon.DoClick = function()
				local view = ix.gui.openedStorage

				if (IsValid(view) and view.TransferToStorage) then
					view:TransferToStorage(item)
				end
			end

			flow:AddItem(icon)
		end

		form:AddItem(flow)
		self.list:AddItem(form)
	end

	self.list:InvalidateLayout(true)
end

function PANEL:Think()
	local character = LocalPlayer():GetCharacter()
	local inventory = character and character:GetInventory()

	if (!inventory) then
		return
	end

	local count, weight, idSum = 0, 0, 0

	for _, item in pairs(inventory:GetItems()) do
		count = count + 1
		weight = weight + ix.cw.GetItemWeight(item)
		idSum = idSum + (item.id or 0)
	end

	local signature = count .. ":" .. weight .. ":" .. idSum

	if (self.ixLastSignature != signature) then
		self.ixLastSignature = signature
		self:Rebuild()
	end
end

-- framework net-handler contract: ixInventorySet/Move/Remove call these
-- on ix.gui.inv1. the signature poll above does the actual refresh; these
-- keep the calls safe and immediate.
function PANEL:AddIcon(model, x, y, w, h, skin)
	self:Rebuild()
end

function PANEL:Move(x, y, givenInventory, bNoSend)
	self:Rebuild()
end

vgui.Register("ixStorageLocalList", PANEL, "DPanel")

-- ---------------------------------------------------------------------------
-- money transfer strip (containers can hold cash; player searches too)
-- ---------------------------------------------------------------------------
PANEL = {}

AccessorFunc(PANEL, "money", "Money", FORCE_NUMBER)

function PANEL:Init()
	self:SetTall(ix.cw.S(30))
	self:Dock(BOTTOM)
	self:DockMargin(0, ix.cw.S(4), 0, 0)

	self.label = self:Add("DLabel")
	self.label:Dock(LEFT)
	self.label:SetFont("ixCWWeight")
	self.label:SetTextColor(ix.cw.formColor)
	self.label:SetTextInset(ix.cw.S(4), 0)
	self.label:SizeToContents()

	self.amountEntry = self:Add("ixTextEntry")
	self.amountEntry:Dock(FILL)
	self.amountEntry:DockMargin(ix.cw.S(4), 0, ix.cw.S(4), 0)
	self.amountEntry:SetFont("ixCWInputSmall")
	self.amountEntry:SetNumeric(true)
	self.amountEntry:SetValue("0")

	self.button = self:Add("DButton")
	self.button:Dock(RIGHT)
	self.button:SetWide(ix.cw.S(90))
	self.button:SetFont("ixCWButton")
	self.button:SetText("Transfer")
	self.button.DoClick = function()
		local amount = math.max(0, math.Round(tonumber(self.amountEntry:GetValue()) or 0))
		self.amountEntry:SetValue("0")

		if (amount != 0 and self.OnTransfer) then
			self:OnTransfer(amount)
		end
	end
end

function PANEL:SetMoney(money)
	self.money = math.max(math.Round(tonumber(money) or 0), 0)

	local name = string.gsub(ix.util.ExpandCamelCase(ix.currency.plural), "%s", "")
	self.label:SetText(string.format("%s: %d", name, self.money))
	self.label:SizeToContents()
end

function PANEL:Paint(width, height)
	ix.cw.bgSmallDark:Draw(0, 0, width, height, color_white)
end

vgui.Register("ixStorageMoneyBar", PANEL, "DPanel")

-- ---------------------------------------------------------------------------
-- the storage view itself: storage grid left, personal list right
-- ---------------------------------------------------------------------------
PANEL = {}

AccessorFunc(PANEL, "storageID", "StorageID", FORCE_NUMBER)
AccessorFunc(PANEL, "fadeTime", "FadeTime", FORCE_NUMBER)

function PANEL:Init()
	if (IsValid(ix.gui.openedStorage)) then
		ix.gui.openedStorage:Remove()
	end

	ix.gui.openedStorage = self

	-- remember the menu's personal panel so closing storage restores it
	self.previousInv1 = IsValid(ix.gui.inv1) and ix.gui.inv1 or nil

	self:SetSize(ScrW(), ScrH())
	self:SetPos(0, 0)
	self:SetFadeTime(0.25)
	self:SetAlpha(0)
	self:AlphaTo(255, self:GetFadeTime())

	-- center container
	local margin = ix.cw.S(16)
	local panelW = math.min(ScrW() - margin * 2, ix.cw.S(980))
	local panelH = math.min(ScrH() - margin * 2, ix.cw.S(640))

	self.main = self:Add("DPanel")
	self.main:SetSize(panelW, panelH)
	self.main:SetPos((ScrW() - panelW) / 2, (ScrH() - panelH) / 2)
	self.main.Paint = function(_, w, h)
		ix.cw.bgLarge:Draw(0, 0, w, h, color_white)
	end

	-- title bar
	self.title = self.main:Add("DLabel")
	self.title:Dock(TOP)
	self.title:DockMargin(ix.cw.S(12), ix.cw.S(8), ix.cw.S(40), ix.cw.S(4))
	self.title:SetFont("ixCWFormTitle")
	self.title:SetTextColor(ix.cw.formColor)
	self.title:SetText("Storage")
	self.title:SizeToContents()
	self.title:SetTall(self.title:GetTall() + ix.cw.S(4))

	self.closeButton = self.main:Add("DButton")
	self.closeButton:SetSize(ix.cw.S(28), ix.cw.S(28))
	self.closeButton:SetPos(panelW - ix.cw.S(36), ix.cw.S(8))
	self.closeButton:SetText("")
	self.closeButton.Paint = function(button, w, h)
		surface.SetDrawColor(button:IsHovered() and ix.cw.information or Color(200, 200, 200, 180))
		surface.DrawLine(w * 0.25, h * 0.25, w * 0.75, h * 0.75)
		surface.DrawLine(w * 0.75, h * 0.25, w * 0.25, h * 0.75)
	end
	self.closeButton.DoClick = function()
		self:Close()
	end

	-- body: two columns
	self.body = self.main:Add("DPanel")
	self.body:Dock(FILL)
	self.body:DockMargin(ix.cw.S(12), 0, ix.cw.S(12), ix.cw.S(12))
	self.body:SetPaintBackground(false)

	-- left column: storage grid
	self.left = self.body:Add("DPanel")
	self.left:Dock(LEFT)
	self.left:SetPaintBackground(false)

	self.storageLabel = self.left:Add("DLabel")
	self.storageLabel:Dock(TOP)
	self.storageLabel:SetFont("ixCWMenuSmall")
	self.storageLabel:SetTextColor(ix.cw.formColor)
	self.storageLabel:SetText("CONTENTS")
	self.storageLabel:SizeToContents()
	self.storageLabel:SetTall(self.storageLabel:GetTall() + ix.cw.S(4))

	self.storageScroll = self.left:Add("DScrollPanel")
	self.storageScroll:Dock(FILL)

	self.grid = self.storageScroll:Add("ixStorageGrid")
	self.grid:Dock(TOP)

	self.storageMoney = self.left:Add("ixStorageMoneyBar")
	self.storageMoney:SetVisible(false)
	self.storageMoney.OnTransfer = function(_, amount)
		net.Start("ixStorageMoneyTake")
			net.WriteUInt(self.storageID, 32)
			net.WriteUInt(amount, 32)
		net.SendToServer()
	end

	-- right column: personal inventory
	self.right = self.body:Add("DPanel")
	self.right:Dock(FILL)
	self.right:DockMargin(ix.cw.S(12), 0, 0, 0)
	self.right:SetPaintBackground(false)

	self.localLabel = self.right:Add("DLabel")
	self.localLabel:Dock(TOP)
	self.localLabel:SetFont("ixCWMenuSmall")
	self.localLabel:SetTextColor(ix.cw.formColor)
	self.localLabel:SetText("YOUR INVENTORY")
	self.localLabel:SizeToContents()
	self.localLabel:SetTall(self.localLabel:GetTall() + ix.cw.S(4))

	self.localList = self.right:Add("ixStorageLocalList")
	self.localList:Dock(FILL)

	self.localMoney = self.right:Add("ixStorageMoneyBar")
	self.localMoney:SetVisible(false)
	self.localMoney.OnTransfer = function(_, amount)
		net.Start("ixStorageMoneyGive")
			net.WriteUInt(self.storageID, 32)
			net.WriteUInt(amount, 32)
		net.SendToServer()
	end

	-- the framework's net handlers address the personal panel as ix.gui.inv1
	ix.gui.inv1 = self.localList

	self.main:MakePopup()
end

function PANEL:PerformLayout(width, height)
	if (IsValid(self.left) and IsValid(self.grid)) then
		local gridW = self.grid:GetWide()
		local minW = ix.cw.S(280)
		self.left:SetWide(math.max(gridW, minW))
	end
end

function PANEL:SetStorageTitle(title)
	self.title:SetText(title)
	self.title:SizeToContents()
	self.title:SetTall(self.title:GetTall() + ix.cw.S(4))
end

function PANEL:SetStorageInventory(inventory)
	self.storageID = inventory:GetID()
	self.grid:SetInventory(inventory)

	-- framework net handlers (ixInventorySet/Move/Remove) address the
	-- storage panel as ix.gui["inv" .. id]; keep that contract
	ix.gui["inv" .. inventory:GetID()] = self.grid

	self:InvalidateLayout(true)
end

function PANEL:SetLocalInventory(inventory)
	-- the local list reads the character inventory itself; kept for the
	-- framework's ixStorageOpen call sequence
end

function PANEL:SetStorageMoney(money)
	self.storageMoney:SetVisible(true)
	self.storageMoney:SetMoney(money)
end

function PANEL:SetLocalMoney(money)
	self.localMoney:SetVisible(true)
	self.localMoney:SetMoney(money)
end

-- click-to-take: storage -> personal inventory. the server's Transfer
-- finds the first free slot when the target cells are occupied, so we
-- aim at 1,1 and let it resolve placement.
function PANEL:TransferFromStorage(item)
	local character = LocalPlayer():GetCharacter()
	local localInv = character and character:GetInventory()

	if (!localInv or !self.storageID) then
		return
	end

	net.Start("ixInventoryMove")
		net.WriteUInt(item.gridX or 1, 6)
		net.WriteUInt(item.gridY or 1, 6)
		net.WriteUInt(1, 6)
		net.WriteUInt(1, 6)
		net.WriteUInt(self.storageID, 32)
		net.WriteUInt(localInv:GetID(), 32)
	net.SendToServer()

	surface.PlaySound("buttons/button14.wav")
end

-- click-to-stow: personal inventory -> storage, first free slot
function PANEL:TransferToStorage(item)
	local character = LocalPlayer():GetCharacter()
	local localInv = character and character:GetInventory()

	if (!localInv or !self.storageID) then
		return
	end

	net.Start("ixInventoryMove")
		net.WriteUInt(item.gridX or 1, 6)
		net.WriteUInt(item.gridY or 1, 6)
		net.WriteUInt(1, 6)
		net.WriteUInt(1, 6)
		net.WriteUInt(localInv:GetID(), 32)
		net.WriteUInt(self.storageID, 32)
	net.SendToServer()

	surface.PlaySound("buttons/button14.wav")
end

function PANEL:Close()
	net.Start("ixStorageClose")
	net.SendToServer()

	self:Remove()
end

function PANEL:Paint(width, height)
	ix.util.DrawBlurAt(0, 0, width, height)
end

function PANEL:Remove()
	self:SetAlpha(255)
	self:AlphaTo(0, self:GetFadeTime(), 0, function()
		BaseClass.Remove(self)
	end)
end

function PANEL:OnRemove()
	if (ix.gui.openedStorage == self) then
		ix.gui.openedStorage = nil
	end

	if (self.storageID) then
		ix.gui["inv" .. self.storageID] = nil
	end

	-- restore the previous personal inventory reference (menu panel or nil)
	if (IsValid(self.previousInv1)) then
		ix.gui.inv1 = self.previousInv1
	elseif (ix.gui.inv1 == self.localList) then
		ix.gui.inv1 = nil
	end
end

vgui.Register("ixStorageView", PANEL, "Panel")