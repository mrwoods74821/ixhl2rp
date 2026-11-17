-- desolation business menu: Clockwork-style category forms of orderable
-- items, styled after clockwork_hl2rp's cl_theme.lua (Mailart titles, amber
-- highlights, grunge sliced backgrounds). built natively on Helix's item
-- registry and ixBusinessBuy net flow rather than copied from Clockwork.
--
-- layout mirrors cwBusiness: a scrolling panel list of category forms, each
-- form holding a horizontal flow of item icons. clicking an icon orders one
-- of that item immediately (Clockwork's OrderShipment), with a short cooldown
-- to respect the server's business rate limit. name/price live in the hover
-- tooltip only; the icons themselves carry no text.

local ORDER_COOLDOWN = 1.2 -- seconds between orders (server rate-limits too)

-- item icon: model only, no text (details are in the helix tooltip),
-- dark grunge background (small_dark slice) and yellow hover border
-- from ixCWSpawnIcon.
local PANEL = {}

function PANEL:Init()
	local size = ix.cw.S(56)
	self:SetSize(size, size)

	self.icon = self:Add("ixCWSpawnIcon")
	self.icon:Dock(FILL)
end

function PANEL:SetItem(itemTable)
	self.itemTable = itemTable

	self.icon:SetModel(itemTable:GetModel(), itemTable:GetSkin())
	self.icon:SetHelixTooltip(function(tooltip)
		ix.hud.PopulateItemTooltip(tooltip, itemTable)
	end)

	self.icon.DoClick = function()
		self:Order()
	end

	-- item-specific icon overlay (helix items can paint over their icon).
	-- call the class PaintOver too, otherwise this instance override wipes
	-- out ixCWSpawnIcon's yellow hover border.
	local basePaintOver = vgui.GetControlTable("ixCWSpawnIcon").PaintOver

	self.icon.PaintOver = function(this, w, h)
		if (itemTable.PaintOver) then
			itemTable.PaintOver(this, itemTable, w, h)
		end

		basePaintOver(this, w, h)
	end
end

function PANEL:Order()
	if ((self.nextOrder or 0) > CurTime()) then
		return
	end

	self.nextOrder = CurTime() + ORDER_COOLDOWN

	-- order a single unit through Helix's business net flow
	net.Start("ixBusinessBuy")
	net.WriteUInt(1, 8)
	net.WriteString(self.itemTable.uniqueID)
	net.WriteUInt(1, 8)
	net.SendToServer()

	surface.PlaySound("buttons/button14.wav")
end

function PANEL:Paint(width, height)
	ix.cw.bgSmallDark:Draw(0, 0, width, height, color_white)
	return true
end

vgui.Register("ixCWBusinessItem", PANEL, "DPanel")

-- main business panel: scrolling category forms of item rows
PANEL = {}

function PANEL:Init()
	ix.gui.business = self

	self:SetSize(self:GetParent():GetSize())

	self.panelList = self:Add("ixCWPanelList")
	self.panelList:Dock(FILL)
	self.panelList:SetPadding(ix.cw.S(8))
	self.panelList:SetSpacing(ix.cw.S(4))
	self.panelList:SetBackgroundColor(Color(255, 255, 255, 100))

	self:Rebuild()
end

function PANEL:Rebuild()
	self.panelList:Clear()

	-- group orderable items by category, gated by Helix's business access
	-- hook. admins see the full catalogue (the tab is admin-only); the
	-- server still validates each purchase through CanPlayerUseBusiness.
	local bIsAdmin = LocalPlayer():IsAdmin()
	local categories = {}

	for uniqueID, itemTable in pairs(ix.item.list) do
		if (bIsAdmin or hook.Run("CanPlayerUseBusiness", LocalPlayer(), uniqueID) != false) then
			local category = itemTable.category or "misc"
			categories[category] = categories[category] or {}
			categories[category][#categories[category] + 1] = itemTable
		end
	end

	-- sort category names alphabetically
	local names = {}

	for name in pairs(categories) do
		names[#names + 1] = name
	end

	table.sort(names)

	if (#names == 0) then
		local label = self.panelList:Add("DLabel")
		label:SetFont("ixCWFormLabel")
		label:SetTextColor(ix.cw.information)
		label:SetText("You do not have access to any business items.")
		label:SetExpensiveShadow(1, ix.cw.shadow)
		label:SizeToContents()
		label:SetTall(label:GetTall() + ix.cw.S(16))

		self.panelList:InvalidateLayout(true)
		return
	end

	for _, name in ipairs(names) do
		local items = categories[name]

		-- Clockwork sorts by cost descending, then name ascending
		table.sort(items, function(a, b)
			local costA, costB = a.price or 0, b.price or 0

			if (costA == costB) then
				return a:GetName() < b:GetName()
			end

			return costA > costB
		end)

		local form = vgui.Create("ixCWBasicForm", self)
		form:SetText(L(name))

		local flow = vgui.Create("DPanelList", form)
		flow:EnableHorizontal(true)
		flow:SetAutoSize(true)
		flow:SetPadding(ix.cw.S(4))
		flow:SetSpacing(ix.cw.S(4))
		flow:SetPaintBackground(false)

		for _, itemTable in ipairs(items) do
			local row = vgui.Create("ixCWBusinessItem", flow)
			row:SetItem(itemTable)
			flow:AddItem(row)
		end

		form:AddItem(flow)
		self.panelList:AddItem(form)
	end

	self.panelList:InvalidateLayout(true)
end

function PANEL:PerformLayout(width, height)
	self.panelList:Dock(FILL)
end

function PANEL:Paint(width, height)
	ix.cw.bgTransparent:Draw(0, 0, width, height, Color(255, 255, 255, 100))
	return true
end

vgui.Register("ixBusiness", PANEL, "EditablePanel")

-- register the business tab (overrides the framework's registration; this
-- plugin derma file loads after the framework). gated by BuildBusinessMenu.
-- table form with OnSelected so the list rebuilds each time the tab opens.
hook.Add("CreateMenuButtons", "ixBusiness", function(tabs)
	if (hook.Run("BuildBusinessMenu") != false) then
		tabs["business"] = {
			Create = function(info, container)
				container:Add("ixBusiness")
			end,

			OnSelected = function(info, container)
				for _, child in ipairs(container:GetChildren()) do
					if (IsValid(child) and child.Rebuild) then
						child:Rebuild()
					end
				end
			end
		}
	end
end)
