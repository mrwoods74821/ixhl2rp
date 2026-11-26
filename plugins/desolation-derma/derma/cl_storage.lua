-- desolation storage view, Clockwork layout: one centered frame, storage
-- contents on the left, your inventory on the right, both as category
-- lists of item tiles. click a tile to move it across, or drag it onto the
-- other side; right-click for the item's functions. transfers go through
-- helix's ixInventoryMove, so fit, access and carry-weight checks stay
-- server-side.

local RECEIVER_NAME = "ixStorageItem"

-- item-move foley: 1-3 are .wav, 4-6 are .mp3 in the mounted content
local MOVE_SOUNDS = {
	"foley/inventory/inv_move1.wav",
	"foley/inventory/inv_move2.wav",
	"foley/inventory/inv_move3.wav",
	"foley/inventory/inv_move4.mp3",
	"foley/inventory/inv_move5.mp3",
	"foley/inventory/inv_move6.mp3"
}

local function PlayMoveSound()
	surface.PlaySound(MOVE_SOUNDS[math.random(#MOVE_SOUNDS)])
end

-- ---------------------------------------------------------------------------
-- item tile: grunge square, amber hover, click transfers, drag to other side,
-- right-click menu
-- ---------------------------------------------------------------------------
local PANEL = {}

AccessorFunc(PANEL, "itemTable", "ItemTable")
AccessorFunc(PANEL, "inventoryID", "InventoryID")

function PANEL:Init()
	self:SetSize(ix.cw.S(56), ix.cw.S(56))

	self.icon = self:Add("ixCWSpawnIcon")
	self.icon:Dock(FILL)

	-- drag source: the tile itself is droppable onto a storage side
	self:Droppable(RECEIVER_NAME)
end

function PANEL:OnMousePressed(code)
	if (code == MOUSE_LEFT and self:IsDraggable()) then
		self:MouseCapture(true)
		self:DragMousePress(code)
		self.clickX, self.clickY = input.GetCursorPos()
	elseif (code == MOUSE_RIGHT) then
		self:OpenItemMenu()
	end
end

function PANEL:OnMouseReleased(code)
	local bDragging = dragndrop.IsDragging()

	-- dropped outside a receiver: nothing to do (click handled below)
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

function PANEL:OnDrop(bDragging)
	-- dropping on empty space does nothing; the item stays where it was
end

function PANEL:SetItem(item, invID, bFromStorage)
	self.itemTable = item
	self.inventoryID = invID
	self.bFromStorage = bFromStorage

	self.icon:SetModel(item:GetModel() or "models/props_junk/popcan01a.mdl", item:GetSkin())
	self.icon:SetHelixTooltip(function(tooltip)
		ix.hud.PopulateItemTooltip(tooltip, item)
	end)

	-- the spawn icon fills the tile; route its clicks through the tile so
	-- drag and click share one code path
	self.icon.OnMousePressed = function(_, code)
		self:OnMousePressed(code)
	end
	self.icon.OnMouseReleased = function(_, code)
		self:OnMouseReleased(code)
	end

	self.DoClick = function()
		local view = ix.gui.openedStorage

		if (!IsValid(view)) then
			return
		end

		if (bFromStorage) then
			view:TransferFromStorage(item)
		else
			view:TransferToStorage(item)
		end
	end
end

function PANEL:OpenItemMenu()
	local item = self.itemTable
	local invID = self.inventoryID

	if (!item or !invID) then
		return
	end

	item.player = LocalPlayer()

	local menu = DermaMenu()
	local override = hook.Run("CreateItemInteractionMenu", self, menu, item)

	if (override == true) then
		if (menu.Remove) then
			menu:Remove()
		end

		item.player = nil
		return
	end

	for k, v in SortedPairs(item.functions) do
		if (k == "drop" or k == "combine" or (v.OnCanRun and v.OnCanRun(item) == false)) then
			continue
		end

		if (!v.isMulti) then
			menu:AddOption(L(v.name or k), function()
				item.player = LocalPlayer()
					local send = true

					if (v.OnClick) then
						send = v.OnClick(item)
					end

					if (v.sound) then
						surface.PlaySound(v.sound)
					end

					if (send != false) then
						net.Start("ixInventoryAction")
							net.WriteString(k)
							net.WriteUInt(item.id, 32)
							net.WriteUInt(invID, 32)
							net.WriteTable({})
						net.SendToServer()
					end
				item.player = nil
			end):SetImage(v.icon or "icon16/brick.png")
		end
	end

	menu:Open()
	item.player = nil
end

function PANEL:Paint(width, height)
	ix.cw.bgSmallDark:Draw(0, 0, width, height, color_white)
end

-- framework net-handler contract: ixInventoryMove calls icon:Move(x, y,
-- panel, true) on the tile. the category list has no grid positions, so
-- just trigger a rebuild of the owning side to reflect the new state.
function PANEL:Move(x, y, inventoryPanel, bNoSend)
	local view = ix.gui.openedStorage

	if (IsValid(view)) then
		if (self.bFromStorage and IsValid(view.storageSide)) then
			view.storageSide.ixLastSignature = nil
		elseif (IsValid(view.localSide)) then
			view.localSide.ixLastSignature = nil
		end
	end
end

function PANEL:PaintOver(width, height)
	local item = self.itemTable

	-- green outline around any equipped item
	if (item and item.GetData and item:GetData("equip")) then
		surface.SetDrawColor(110, 255, 110, 220)
		surface.DrawOutlinedRect(1, 1, width - 2, height - 2, 2)
	end
end

vgui.Register("ixStorageItem", PANEL, "DPanel")

-- ---------------------------------------------------------------------------
-- one side of the storage frame: category forms of item tiles
-- ---------------------------------------------------------------------------
PANEL = {}

function PANEL:Init()
	self:SetPaintBackground(false)

	-- marker so the menu's ixCWInventoryRebuild hook skips this panel
	-- (it polls its own signature below)
	self.ixStorageSide = true

	self.list = self:Add("ixCWPanelList")
	self.list:Dock(FILL)
	self.list:SetPadding(ix.cw.S(8))
	self.list:SetSpacing(ix.cw.S(4))

	-- drop target: tiles dragged from the other side land here
	self:Receiver(RECEIVER_NAME, self.ReceiveDrop)
end

-- a tile from the opposite side was dropped on this side: transfer it.
-- dropping on the same side it came from is a no-op.
function PANEL:ReceiveDrop(panels, bDropped, menuIndex, x, y)
	local tile = panels[1]

	if (!IsValid(tile)) then
		return
	end

	if (!bDropped) then
		return
	end

	local item = tile:GetItemTable()

	if (!item) then
		return
	end

	-- only accept tiles from the OTHER side
	if (tile.bFromStorage == self.bFromStorage) then
		return
	end

	local view = ix.gui.openedStorage

	if (!IsValid(view)) then
		return
	end

	if (self.bFromStorage) then
		view:TransferToStorage(item)
	else
		view:TransferFromStorage(item)
	end
end

-- bFromStorage: tiles take from the storage; otherwise they stow from
-- your inventory. GetInventory resolves the side's inventory each rebuild.
function PANEL:Setup(getInventory, bFromStorage)
	self.getInventory = getInventory
	self.bFromStorage = bFromStorage

	-- the side is created at DFrame's default size and only gets its real
	-- dimensions in the view's PerformLayout. building the category list
	-- before then leaves every form at the 64x24 default (clipped icons and
	-- text). defer the first rebuild until the panel has a real width.
	self.ixNeedsRebuild = true
end

function PANEL:Think()
	if (self.ixNeedsRebuild and self:GetWide() > 100) then
		self.ixNeedsRebuild = nil
		self.ixLastSignature = nil
		self:Rebuild()
	end

	local inventory = self.getInventory and self.getInventory()

	if (!inventory) then
		return
	end

	local count, idSum = 0, 0

	for _, item in pairs(inventory:GetItems(true)) do
		count = count + 1
		idSum = idSum + (item.id or 0)
	end

	local signature = count .. ":" .. idSum

	if (self.ixLastSignature != signature) then
		self.ixLastSignature = signature
		self:Rebuild()
	end
end

function PANEL:Rebuild()
	-- Clear() marks children for deletion at end of frame; adding new forms
	-- in the same frame leaves them unlaid (64x24). defer the build one frame
	-- so the canvas relayouts cleanly between clear and add. a generation
	-- counter drops stale timers when rebuilds queue up (items syncing in).
	self.list:Clear()
	self.panels = {}

	local inventory = self.getInventory and self.getInventory()

	if (!inventory) then
		return
	end

	self.invID = inventory:GetID()
	self.ixBuildGen = (self.ixBuildGen or 0) + 1
	local gen = self.ixBuildGen

	timer.Simple(0, function()
		if (!IsValid(self) or !IsValid(self.list) or self.ixBuildGen != gen) then
			return
		end

		self:BuildForms(inventory)
	end)
end

function PANEL:BuildForms(inventory)
	local categories = {}

	for _, item in pairs(inventory:GetItems(true)) do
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
			local tile = vgui.Create("ixStorageItem", flow)
			tile:SetItem(item, inventory:GetID(), self.bFromStorage)
			flow:AddItem(tile)

			self.panels[item.id] = tile
		end

		form:AddItem(flow)
		self.list:AddItem(form)
	end

	self.list:InvalidateLayout(true)
end

-- framework net-handler contract: ixInventorySet/Move/Remove address
-- ix.gui.inv1 / ix.gui["inv" .. id] and call these; the poll rebuilds.
function PANEL:AddIcon(model, x, y, w, h, skin)
	self:Rebuild()
end

function PANEL:Move(x, y, givenInventory, bNoSend)
	self:Rebuild()
end

vgui.Register("ixStorageSide", PANEL, "DPanel")

-- ---------------------------------------------------------------------------
-- money transfer strip (containers and player searches can hold cash)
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
-- the storage frame: Clockwork's half-screen two-column DFrame
-- ---------------------------------------------------------------------------
PANEL = {}

AccessorFunc(PANEL, "storageID", "StorageID", FORCE_NUMBER)

function PANEL:Init()
	if (IsValid(ix.gui.openedStorage)) then
		ix.gui.openedStorage:Remove()
	end

	ix.gui.openedStorage = self

	-- timestamp so the TAB-close poll ignores the opening keypress
	self.ixOpenTime = CurTime()

	-- remember the menu's personal panel so closing storage restores it
	self.previousInv1 = IsValid(ix.gui.inv1) and ix.gui.inv1 or nil

	self:SetSize(ScrW() * 0.5, ScrH() * 0.75)
	self:Center()
	self:SetTitle("Storage")
	self:SetDeleteOnClose(false)
	self:ShowCloseButton(false)
	self:SetSizable(false)
	self:SetDraggable(true)

	-- style the frame title like the desolation form headers: Mailart face,
	-- amber formColor (the default DFrame title is plain DermaDefault white)
	if (IsValid(self.lblTitle)) then
		self.lblTitle:SetFont("ixCWFormTitle")
		self.lblTitle:SetTextColor(ix.cw.formColor)
		self.lblTitle:SetExpensiveShadow(1, ix.cw.shadow)
	end

	-- translucent grunge background over the frame body
	self.Paint = function(this, w, h)
		ix.cw.bgTransparent:Draw(0, 0, w, h, color_white)
	end

	-- left: storage contents (weight bar on top, same as the personal side)
	self.storageSide = self:Add("ixStorageSide")
	self.storageSide:SetPos(ix.cw.S(4), ix.cw.S(28))

	self.storageWeightBar = self.storageSide:Add("ixCWInventoryWeight")
	self.storageWeightBar:Dock(TOP)
	self.storageWeightBar:DockMargin(ix.cw.S(8), 0, ix.cw.S(8), 0)

	self.storageMoney = self.storageSide:Add("ixStorageMoneyBar")
	self.storageMoney:SetVisible(false)
	self.storageMoney.OnTransfer = function(_, amount)
		net.Start("ixStorageMoneyTake")
			net.WriteUInt(self.storageID, 32)
			net.WriteUInt(amount, 32)
		net.SendToServer()
	end

	-- right: your inventory (weight bar on top)
	self.localSide = self:Add("ixStorageSide")
	self.localSide:SetPos(self:GetWide() / 2 + ix.cw.S(2), ix.cw.S(28))

	self.weightBar = self.localSide:Add("ixCWInventoryWeight")
	self.weightBar:Dock(TOP)
	self.weightBar:DockMargin(ix.cw.S(8), 0, ix.cw.S(8), 0)

	self.localMoney = self.localSide:Add("ixStorageMoneyBar")
	self.localMoney:SetVisible(false)
	self.localMoney.OnTransfer = function(_, amount)
		net.Start("ixStorageMoneyGive")
			net.WriteUInt(self.storageID, 32)
			net.WriteUInt(amount, 32)
		net.SendToServer()
	end

	-- the framework's net handlers address the personal panel as ix.gui.inv1
	ix.gui.inv1 = self.localSide

	self:MakePopup()
end

function PANEL:PerformLayout(width, height)
	DFrame.PerformLayout(self, width, height)

	local top = ix.cw.S(28)
	local bottom = ix.cw.S(4)
	local half = width / 2

	if (IsValid(self.storageSide)) then
		self.storageSide:SetPos(ix.cw.S(4), top)
		self.storageSide:SetSize(half - ix.cw.S(6), height - top - bottom)
	end

	if (IsValid(self.localSide)) then
		self.localSide:SetPos(half + ix.cw.S(2), top)
		self.localSide:SetSize(half - ix.cw.S(6), height - top - bottom)
	end
end

function PANEL:SetStorageTitle(title)
	self:SetTitle(title)

	-- SetTitle can resize/reset the label; re-apply the desolation styling
	if (IsValid(self.lblTitle)) then
		self.lblTitle:SetFont("ixCWFormTitle")
		self.lblTitle:SetTextColor(ix.cw.formColor)
		self.lblTitle:SetExpensiveShadow(1, ix.cw.shadow)
	end
end

function PANEL:SetStorageInventory(inventory)
	self.storageID = inventory:GetID()

	self.storageSide:Setup(function()
		return ix.item.inventories[self.storageID]
	end, true)

	-- point the storage weight bar at this inventory with its max weight
	local maxWeight = ix.cw.GetStorageMaxWeight(inventory)

	if (maxWeight) then
		self.storageWeightBar:SetInventory(inventory, maxWeight)
		self.storageWeightBar:SetVisible(true)
	else
		self.storageWeightBar:SetVisible(false)
	end

	-- framework net handlers address the storage panel as ix.gui["inv" .. id]
	ix.gui["inv" .. inventory:GetID()] = self.storageSide

	self.localSide:Setup(function()
		local character = LocalPlayer():GetCharacter()
		return character and character:GetInventory()
	end, false)

	self:InvalidateLayout(true)
end

function PANEL:SetLocalInventory(inventory)
	-- the local side reads the character inventory itself; kept for the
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

-- click-to-take: storage -> your inventory. the server's Transfer finds
-- the first free slot when the target cells are occupied.
function PANEL:TransferFromStorage(item)
	local character = LocalPlayer():GetCharacter()
	local localInv = character and character:GetInventory()

	if (!localInv or !self.storageID) then
		return
	end

	-- resolve the item's true grid position from the inventory slots; the
	-- client item instance may carry stale gridX/gridY after a sync
	local storageInv = ix.item.inventories[self.storageID]
	local oldX, oldY = item.gridX or 1, item.gridY or 1

	if (storageInv) then
		for x, column in pairs(storageInv.slots or {}) do
			for y, slotItem in pairs(column) do
				if (istable(slotItem) and slotItem.id == item.id) then
					oldX, oldY = x, y
					break
				end
			end
		end
	end

	net.Start("ixInventoryMove")
		net.WriteUInt(oldX, 6)
		net.WriteUInt(oldY, 6)
		-- 0,0 = "first free slot": the desolation server handler resolves
		-- it authoritatively (sv_storagemove.lua). a fixed cell here would
		-- overwrite whatever already sits there; client-side slot picking
		-- races when several items move before the server echoes back.
		net.WriteUInt(0, 6)
		net.WriteUInt(0, 6)
		net.WriteUInt(self.storageID, 32)
		net.WriteUInt(localInv:GetID(), 32)
	net.SendToServer()

	PlayMoveSound()
end

-- click-to-stow: your inventory -> storage, first free slot
function PANEL:TransferToStorage(item)
	local character = LocalPlayer():GetCharacter()
	local localInv = character and character:GetInventory()

	if (!localInv or !self.storageID) then
		return
	end

	-- resolve the item's true grid position from the inventory slots
	local oldX, oldY = item.gridX or 1, item.gridY or 1

	for x, column in pairs(localInv.slots or {}) do
		for y, slotItem in pairs(column) do
			if (istable(slotItem) and slotItem.id == item.id) then
				oldX, oldY = x, y
				break
			end
		end
	end

	net.Start("ixInventoryMove")
		net.WriteUInt(oldX, 6)
		net.WriteUInt(oldY, 6)
		-- 0,0 = first free slot, resolved server-side (see TransferFromStorage)
		net.WriteUInt(0, 6)
		net.WriteUInt(0, 6)
		net.WriteUInt(localInv:GetID(), 32)
		net.WriteUInt(self.storageID, 32)
	net.SendToServer()

	PlayMoveSound()
end

function PANEL:Close()
	net.Start("ixStorageClose")
	net.SendToServer()

	self:Remove()
end

-- TAB closes the storage view (the X button is hidden). handled entirely in
-- Think below: a focused money DTextEntry would swallow OnKeyCodePressed
-- before the frame sees it, so polling input.IsKeyDown is the reliable path
-- regardless of which child holds focus.
--
-- edge-detect so holding TAB doesn't fire repeatedly; the ixOpenTime guard
-- ignores the keypress that opened the view. bTabHandled latches the press
-- so a single TAB tap closes the view once and can't also open the main
-- menu on a later frame while the key is still held.
function PANEL:Think()
	local bDown = input.IsKeyDown(KEY_TAB)

	if (bDown and !self.ixTabWasDown and !self.bTabHandled
		and CurTime() > (self.ixOpenTime or 0) + 0.2) then
		self.bTabHandled = true
		self:Close()
	end

	self.ixTabWasDown = bDown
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
	elseif (ix.gui.inv1 == self.localSide) then
		ix.gui.inv1 = nil
	end
end

vgui.Register("ixStorageView", PANEL, "DFrame")