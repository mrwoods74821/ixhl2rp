-- desolation weight-based inventory (Clockwork-style). replaces the helix
-- grid UI with a flat, weight-capped list grouped by category, plus a weight
-- bar. item storage/networking stays helix; only the presentation changes.
-- item actions reuse helix's ixInventoryAction net message.

local function InventoryAction(action, itemID, invID, data)
	net.Start("ixInventoryAction")
		net.WriteString(action)
		net.WriteUInt(itemID, 32)
		net.WriteUInt(invID, 32)
		net.WriteTable(data or {})
	net.SendToServer()
end

-- right-click interaction menu, mirroring helix's item function menu
local function OpenItemMenu(icon, item, invID)
	item.player = LocalPlayer()

	local menu = DermaMenu()
	local override = hook.Run("CreateItemInteractionMenu", icon, menu, item)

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

		if (v.isMulti) then
			local subMenu, subMenuOption = menu:AddSubMenu(L(v.name or k), function()
				item.player = LocalPlayer()
				local send = true

				if (v.OnClick) then
					send = v.OnClick(item)
				end

				if (v.sound) then
					surface.PlaySound(v.sound)
				end

				if (send != false) then
					InventoryAction(k, item.id, invID)
				end

				item.player = nil
			end)
			subMenuOption:SetImage(v.icon or "icon16/brick.png")

			if (v.multiOptions) then
				local options = isfunction(v.multiOptions) and v.multiOptions(item, LocalPlayer()) or v.multiOptions

				for _, sub in pairs(options) do
					subMenu:AddOption(L(sub.name or "subOption"), function()
						item.player = LocalPlayer()
						local send = true

						if (sub.OnClick) then
							send = sub.OnClick(item)
						end

						if (sub.sound) then
							surface.PlaySound(sub.sound)
						end

						if (send != false) then
							InventoryAction(k, item.id, invID, sub.data)
						end

						item.player = nil
					end)
				end
			end
		else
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
					InventoryAction(k, item.id, invID)
				end

				item.player = nil
			end):SetImage(v.icon or "icon16/brick.png")
		end
	end

	-- drop is always the last option
	local info = item.functions.drop

	if (info and info.OnCanRun and info.OnCanRun(item) != false) then
		menu:AddOption(L(info.name or "drop"), function()
			item.player = LocalPlayer()
			local send = true

			if (info.OnClick) then
				send = info.OnClick(item)
			end

			if (info.sound) then
				surface.PlaySound(info.sound)
			end

			if (send != false) then
				InventoryAction("drop", item.id, invID)
			end

			item.player = nil
		end):SetImage(info.icon or "icon16/brick.png")
	end

	menu:Open()
	item.player = nil
end

-- weight bar: bar.png stretched over a dark track, tinted green;
-- "current/max kg" centered in Times New Roman. defaults to the local
-- character's carry weight; call SetInventory(inv, max) to show a storage's
-- weight instead (the storage view uses this for the container side).
local barMaterial = Material("vectorerror/gui/bar.png", "noclamp smooth")

local PANEL = {}

function PANEL:Init()
	self:SetTall(ix.cw.S(28))

	self.track = self:Add("DPanel")
	self.track:SetPos(1, 1)
	self.track.Paint = function(track, w, h)
		local weight, maxWeight = self:GetWeightInfo()
		local fraction = maxWeight > 0 and math.Clamp(weight / maxWeight, 0, 1) or 0

		-- dark track
		surface.SetDrawColor(40, 40, 40, 255)
		surface.DrawRect(0, 0, w, h)

		-- green fill: bar.png stretched to the filled width, tinted green
		local fillW = math.floor(w * fraction)

		if (fillW > 0) then
			surface.SetDrawColor(90, 200, 90, 255)
			surface.SetMaterial(barMaterial)
			surface.DrawTexturedRect(0, 0, fillW, h)
		end
	end

	self.label = self:Add("DLabel")
	self.label:SetFont("ixCWWeight")
	self.label:SetTextColor(color_white)
	self.label:SetExpensiveShadow(1, ix.cw.shadow)
	self.label:SetContentAlignment(5)
	self.label:Dock(FILL)
end

-- point the bar at a specific inventory with a fixed max (storage side).
-- pass nil to fall back to the local character's carry weight.
function PANEL:SetInventory(inventory, maxWeight)
	self.ixTargetInventory = inventory
	self.ixTargetMax = maxWeight
end

function PANEL:GetWeightInfo()
	if (self.ixTargetInventory) then
		return ix.cw.GetInventoryWeight(self.ixTargetInventory), self.ixTargetMax or 0
	end

	local character = LocalPlayer():GetCharacter()
	local inventory = character and character:GetInventory()

	return ix.cw.GetInventoryWeight(inventory), ix.cw.GetMaxWeight(LocalPlayer())
end

function PANEL:Think()
	local weight, maxWeight = self:GetWeightInfo()
	self.label:SetText(weight .. "/" .. maxWeight .. " kg")
end

function PANEL:PerformLayout(width, height)
	self.track:SetSize(width - 2, height - 2)
end

vgui.Register("ixCWInventoryWeight", PANEL, "DPanel")

-- a single item icon in the list
local PANEL = {}

function PANEL:Init()
	local size = ix.cw.S(56)
	self:SetSize(size, size)

	self.icon = self:Add("ixCWSpawnIcon")
	self.icon:Dock(FILL)
end

-- same dark grunge square as the business menu (small_dark slice)
function PANEL:Paint(width, height)
	ix.cw.bgSmallDark:Draw(0, 0, width, height, color_white)
	return true
end

-- green outline around any equipped item (clothing or otherwise)
function PANEL:PaintOver(width, height)
	local item = self.item

	if (item and item.GetData and item:GetData("equip")) then
		surface.SetDrawColor(110, 255, 110, 220)
		surface.DrawOutlinedRect(1, 1, width - 2, height - 2, 2)
	end
end

function PANEL:SetItem(item, invID)
	self.item = item
	self.invID = invID

	self.icon:SetModel(item:GetModel() or "models/props_junk/popcan01a.mdl", item:GetSkin())
	self.ixLastModel = item:GetModel()
	self.icon:SetHelixTooltip(function(tooltip)
		ix.hud.PopulateItemTooltip(tooltip, item)
	end)

	self.icon.DoClick = function()
		OpenItemMenu(self.icon, item, invID)
	end

	self.icon.DoRightClick = function()
		OpenItemMenu(self.icon, item, invID)
	end
end

-- refresh the icon's model when the item's data changes (e.g. a
-- consumable's portion count dropping to a new model stage). the
-- framework's ixInventoryData handler updates item.data and the tooltip
-- but not the model; poll the resolved model each think and re-set it
-- only when it actually changes.
function PANEL:Think()
	local item = self.item

	if (!item or !item.GetModel or !IsValid(self.icon)) then
		return
	end

	local model = item:GetModel()

	if (model and model != self.ixLastModel) then
		self.ixLastModel = model
		self.icon:SetModel(model, item:GetSkin())
	end
end

-- helix's ixInventoryMove handler calls icon:Move(x, y, panel, true) on the
-- grid icon. the weight list has no grid positions; the data move already
-- happened server-side, so just refresh the list to reflect the new state.
function PANEL:Move(x, y, panel, bNoSend)
	if (IsValid(panel) and panel.Rebuild) then
		panel:Rebuild()
	end
end

vgui.Register("ixCWInventoryItem", PANEL, "DPanel")

-- the main inventory panel: weight form + category forms of item icons
local PANEL = {}

function PANEL:Init()
	-- helix's inventory net handlers (ixInventorySet/Move/Remove) index
	-- panel.panels[id] and call panel:AddIcon / icon:Move on ix.gui.inv1.
	-- keep that contract: a map of item id -> icon wrapper, refreshed on
	-- every rebuild.
	self.panels = {}

	self.list = self:Add("ixCWPanelList")
	self.list:Dock(FILL)
	self.list:SetPadding(ix.cw.S(8))
	self.list:SetSpacing(ix.cw.S(8))

	self:Rebuild()
end

function PANEL:Rebuild()
	self.list:Clear()
	self.panels = {}

	local character = LocalPlayer():GetCharacter()

	if (!character) then
		return
	end

	local inventory = character:GetInventory()

	if (!inventory) then
		return
	end

	self.invID = inventory:GetID()

	-- weight form at the top
	local weightForm = vgui.Create("ixCWBasicForm", self)
	weightForm:SetText("Weight")
	weightForm:AddItem(vgui.Create("ixCWInventoryWeight", self))
	self.list:AddItem(weightForm)

	-- group items by category. onlyMain: show items physically in this
	-- inventory, not the contents of bags inside it (those belong to the
	-- bag's own window; listing them here lets a stow action resolve the
	-- wrong source slot and desync the bag item out of the list).
	local categories = {}

	for _, item in pairs(inventory:GetItems(true)) do
		local category = item.category or "misc"
		categories[category] = categories[category] or {}
		categories[category][#categories[category] + 1] = item
	end

	-- sort category names alphabetically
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
		form:SetText(name)

		-- horizontal flow of item icons inside the category
		local flow = vgui.Create("DPanelList", form)
		flow:EnableHorizontal(true)
		flow:SetAutoSize(true)
		flow:SetPadding(ix.cw.S(4))
		flow:SetSpacing(ix.cw.S(4))
		flow:SetPaintBackground(false)

		for _, item in ipairs(items) do
			local icon = vgui.Create("ixCWInventoryItem", self)
			icon:SetItem(item, self.invID)
			flow:AddItem(icon)

			-- expose the wrapper to helix's net handlers (panel.panels[id])
			if (item.id) then
				self.panels[item.id] = icon
			end
		end

		form:AddItem(flow)
		self.list:AddItem(form)
	end

	self.list:InvalidateLayout(true)
end

function PANEL:Paint(width, height)
	return true
end

-- helix's ixInventorySet handler calls panel:AddIcon(model, x, y, w, h, skin)
-- then sets icon.itemID and panel.panels[item.id]. the weight list has no
-- grid, so rebuild from the (already-updated) inventory data and return the
-- matching wrapper. returning a valid panel keeps the handler's IsValid
-- branch happy; the signature poll would catch it next frame regardless.
function PANEL:AddIcon(model, x, y, w, h, skin)
	self:Rebuild()

	-- find the wrapper whose item matches the requested model/skin
	for _, icon in pairs(self.panels) do
		if (IsValid(icon) and icon.item) then
			local itemModel = icon.item:GetModel() or "models/props_junk/popcan01a.mdl"

			if (itemModel == model) then
				return icon
			end
		end
	end

	return nil
end

vgui.Register("ixCWInventory", PANEL, "EditablePanel")

-- register the inventory tab with the new weight-based panel
hook.Add("CreateMenuButtons", "ixInventory", function(tabs)
	if (hook.Run("CanPlayerViewInventory") == false) then
		return
	end

	tabs["inv"] = {
		bDefault = true,
		Create = function(info, container)
			local panel = container:Add("ixCWInventory")
			panel:Dock(FILL)

			ix.gui.inv1 = panel
			ix.gui.menuInventoryContainer = container
		end
	}
end)

-- rebuild the list whenever the inventory contents change. a cheap signature
-- (count + weight + id sum) polled each frame catches every add/remove/sync
-- path without touching framework net handlers.
hook.Add("Think", "ixCWInventoryRebuild", function()
	local panel = ix.gui.inv1

	if (!IsValid(panel) or !panel.Rebuild) then
		return
	end

	-- the storage view's personal side polls its own signature; skip it so
	-- the two rebuild loops don't fight over ixLastSignature
	if (panel.ixStorageSide) then
		return
	end

	local character = LocalPlayer():GetCharacter()

	if (!character) then
		return
	end

	local inventory = character:GetInventory()

	if (!inventory) then
		return
	end

	local count, weight, idSum = 0, 0, 0

	for _, item in pairs(inventory:GetItems(true)) do
		count = count + 1
		weight = weight + ix.cw.GetItemWeight(item)
		idSum = idSum + (item.id or 0)
	end

	local signature = count .. ":" .. weight .. ":" .. idSum

	if (panel.ixLastSignature != signature) then
		panel.ixLastSignature = signature
		panel:Rebuild()
	end
end)

hook.Add("PostRenderVGUI", "ixInvHelper", function()
	local pnl = ix.gui.inv1

	hook.Run("PostDrawInventory", pnl)
end)
