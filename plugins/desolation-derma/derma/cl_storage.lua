-- desolation storage view, Clockwork layout: one centered frame, storage
-- contents on the left, your inventory on the right, both as category
-- lists of item tiles. click a tile to move it across; right-click for
-- the item's functions. transfers go through helix's ixInventoryMove, so
-- fit, access and carry-weight checks stay server-side.

-- ---------------------------------------------------------------------------
-- item tile: grunge square, amber hover, click transfers, right-click menu
-- ---------------------------------------------------------------------------
local PANEL = {}

AccessorFunc(PANEL, "itemTable", "ItemTable")
AccessorFunc(PANEL, "inventoryID", "InventoryID")

function PANEL:Init()
	self:SetSize(ix.cw.S(56), ix.cw.S(56))

	self.icon = self:Add("ixCWSpawnIcon")
	self.icon:Dock(FILL)
end

function PANEL:SetItem(item, invID, bFromStorage)
	self.itemTable = item
	self.inventoryID = invID
	self.bFromStorage = bFromStorage

	self.icon:SetModel(item:GetModel() or "models/props_junk/popcan01a.mdl", item:GetSkin())
	self.icon:SetHelixTooltip(function(tooltip)
		ix.hud.PopulateItemTooltip(tooltip, item)
	end)

	self.icon.DoClick = function()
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

	self.icon.DoRightClick = function()
		self:OpenItemMenu()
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

	-- remember the menu's personal panel so closing storage restores it
	self.previousInv1 = IsValid(ix.gui.inv1) and ix.gui.inv1 or nil

	self:SetSize(ScrW() * 0.5, ScrH() * 0.75)
	self:Center()
	self:SetTitle("Storage")
	self:SetDeleteOnClose(false)
	self:ShowCloseButton(true)
	self:SetSizable(false)
	self:SetDraggable(true)

	-- translucent grunge background over the frame body
	self.Paint = function(this, w, h)
		ix.cw.bgTransparent:Draw(0, 0, w, h, color_white)
	end

	self.btnClose.DoClick = function()
		self:Close()
	end

	-- left: storage contents
	self.storageSide = self:Add("ixStorageSide")
	self.storageSide:SetPos(ix.cw.S(4), ix.cw.S(28))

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
end

function PANEL:SetStorageInventory(inventory)
	self.storageID = inventory:GetID()

	self.storageSide:Setup(function()
		return ix.item.inventories[self.storageID]
	end, true)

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

-- click-to-stow: your inventory -> storage, first free slot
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