-- item spawner: Directory category listing every item by category.
-- right-click an item icon for spawn/give actions (superadmin only).
-- styled after the business menu: grunge icon tiles, amber hover, forms
-- per category.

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

	-- item-specific icon overlay; keep ixCWSpawnIcon's amber hover border
	local basePaintOver = vgui.GetControlTable("ixCWSpawnIcon").PaintOver

	self.icon.PaintOver = function(this, w, h)
		if (itemTable.PaintOver) then
			itemTable.PaintOver(this, itemTable, w, h)
		end

		basePaintOver(this, w, h)
	end

	-- right-click: spawn in front / give stacks
	self.icon.OnMousePressed = function(this, code)
		if (code == MOUSE_RIGHT) then
			self:OpenMenu()
		end
	end
end

function PANEL:Send(action, amount)
	net.Start("ixItemSpawner")
		net.WriteString(action)
		net.WriteString(self.itemTable.uniqueID)

		if (amount) then
			net.WriteUInt(amount, 8)
		end
	net.SendToServer()

	surface.PlaySound("buttons/button14.wav")
end

function PANEL:OpenMenu()
	local menu = DermaMenu()

	menu:AddOption("Spawn in front of you", function()
		self:Send("spawn")
	end):SetIcon("icon16/brick_add.png")

	menu:AddSpacer()

	menu:AddOption("Give yourself 1", function()
		self:Send("give", 1)
	end):SetIcon("icon16/add.png")

	menu:AddOption("Give yourself 5", function()
		self:Send("give", 5)
	end):SetIcon("icon16/application_add.png")

	menu:AddOption("Give yourself 10", function()
		self:Send("give", 10)
	end):SetIcon("icon16/application_double.png")

	menu:Open()
end

function PANEL:Paint(width, height)
	ix.cw.bgSmallDark:Draw(0, 0, width, height, color_white)
	return true
end

vgui.Register("ixItemSpawnerItem", PANEL, "DPanel")

-- ---------------------------------------------------------------------------
-- Directory category: all items grouped by category
-- ---------------------------------------------------------------------------
hook.Add("PopulateHelpMenu", "ixItemSpawner", function(tabs)
	-- spawning/giving items is a superadmin power; hide the category from
	-- everyone else (the server validates every request regardless)
	if (!LocalPlayer():IsSuperAdmin()) then
		return
	end

	tabs["items"] = function(container)
		-- the container is a DScrollPanel; hand scrolling to our own
		-- category list (same pattern the framework's help categories use)
		container:DisableScrolling()

		-- search bar: filters items by name or uniqueID as you type
		local searchEntry = vgui.Create("ixIconTextEntry", container)
		searchEntry:Dock(TOP)
		searchEntry:DockMargin(0, 0, 0, ix.cw.S(4))
		searchEntry:SetEnterAllowed(false)
		searchEntry:SetPlaceholderText("Search items...")

		local panelList = vgui.Create("ixCWPanelList", container)
		panelList:Dock(FILL)
		panelList:SetPadding(ix.cw.S(8))
		panelList:SetSpacing(ix.cw.S(4))
		panelList:SetBackgroundColor(Color(255, 255, 255, 100))

		-- group every registered item by its category
		local categories = {}

		for uniqueID, itemTable in pairs(ix.item.list) do
			local category = itemTable.category or "misc"
			categories[category] = categories[category] or {}
			categories[category][#categories[category] + 1] = itemTable
		end

		local names = {}

		for name in pairs(categories) do
			names[#names + 1] = name
		end

		table.sort(names)

		-- build all category forms once; search toggles icon visibility
		local forms = {}

		for _, name in ipairs(names) do
			local items = categories[name]

			table.sort(items, function(a, b)
				return a:GetName() < b:GetName()
			end)

			local form = vgui.Create("ixCWBasicForm", container)
			form:SetText(L(name))

			local flow = vgui.Create("DPanelList", form)
			flow:EnableHorizontal(true)
			flow:SetAutoSize(true)
			flow:SetPadding(ix.cw.S(4))
			flow:SetSpacing(ix.cw.S(4))
			flow:SetPaintBackground(false)

			local rows = {}

			for _, itemTable in ipairs(items) do
				local row = vgui.Create("ixItemSpawnerItem", flow)
				row:SetItem(itemTable)
				flow:AddItem(row)

				rows[#rows + 1] = {panel = row, itemTable = itemTable}
			end

			form:AddItem(flow)
			panelList:AddItem(form)

			forms[#forms + 1] = {form = form, flow = flow, rows = rows, categoryName = name}
		end

		searchEntry.OnChange = function(entry)
			local query = entry:GetValue():lower():Trim()

			for _, entry2 in ipairs(forms) do
				local visibleCount = 0

				for _, row in ipairs(entry2.rows) do
					local itemTable = row.itemTable
					local bMatch = query == ""
						or itemTable:GetName():lower():find(query, 1, true)
						or itemTable.uniqueID:lower():find(query, 1, true)

					row.panel:SetVisible(bMatch)

					if (bMatch) then
						visibleCount = visibleCount + 1
					end
				end

				entry2.form:SetVisible(visibleCount > 0)
				entry2.flow:InvalidateLayout(true)
			end

			panelList:InvalidateLayout(true)
		end

		panelList:InvalidateLayout(true)
	end
end)
