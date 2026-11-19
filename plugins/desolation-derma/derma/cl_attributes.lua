-- desolation attributes menu: Clockwork-style category forms of attribute
-- rows, replicating cwAttributes / cwAttributesItem from clockwork's
-- framework derma (cl_attributes.lua) with the hl2rp theme. built natively
-- on Helix's attribute registry (ix.attributes.list), character attribute
-- values (character:GetAttribute / GetAttributes) and boosts
-- (character:GetBoosts) rather than copied from Clockwork.
--
-- each row shows the attribute name, an animated value bar with a green
-- (boosted) or red (hindered) segment, the value/max readout, a boost/hinder
-- label, and the attribute description as a hover tooltip. attributes are
-- grouped by their `category` field (Clockwork's cwBasicForm grouping);
-- uncategorized ones fall under a general "Attributes" form.

local gradient = ix.util.GetMaterial("vgui/gradient-u")

-- white effect line under the tooltip description: a touch smaller than
-- ixCWMenuTiny (ScreenScale(12))
surface.CreateFont("ixCWAttrEffect", {
	font = ix.cw.font, size = ScreenScale(10), weight = 600, antialias = true, extended = true
})

-- one attribute row: icon left (Clockwork's spawnIcon), name + value bar +
-- readout stacked on the right. label heights are measured from the actual
-- fonts so nothing clips (ixCWMenuTiny renders ~36px at 1080p).
local PANEL = {}

-- measured font height helper (cached per font)
local fontHeights = {}

local function FontHeight(font)
	if (!fontHeights[font]) then
		surface.SetFont(font)
		local _, h = surface.GetTextSize("W")
		fontHeights[font] = h
	end

	return fontHeights[font]
end

function PANEL:Init()
	-- icon: the attribute's own image (vectorerror/attributes/<key>.png,
	-- from hl2rp2/attributes). Clockwork uses a 48px spawnIcon at the left.
	-- a LEFT-docked child stretches to the row height, which would squash
	-- the square source art; instead the icon keeps a fixed 64x64 size and
	-- is centered vertically by PerformLayout.
	self.icon = self:Add("DImage")
	self.icon:SetSize(ix.cw.S(64), ix.cw.S(64))
	self.icon:SetVisible(false)

	self.nameLabel = self:Add("DLabel")
	self.nameLabel:SetFont("ixCWFormLabel")
	self.nameLabel:SetTextColor(color_white)
	self.nameLabel:SetExpensiveShadow(1, ix.cw.shadow)
	self.nameLabel:Dock(TOP)
	self.nameLabel:DockMargin(ix.cw.S(76), ix.cw.S(2), ix.cw.S(4), ix.cw.S(2))
	self.nameLabel:SetTall(FontHeight("ixCWFormLabel") + ix.cw.S(2))

	-- value bar: dark trough, amber fill for the base value, green/red
	-- segment appended for the net boost (Clockwork's baseBar)
	self.bar = self:Add("DPanel")
	self.bar:Dock(TOP)
	self.bar:DockMargin(ix.cw.S(76), 0, ix.cw.S(4), ix.cw.S(2))
	self.bar:SetTall(ix.cw.S(10))
	self.bar.Paint = function(this, w, h)
		self:PaintBar(w, h)
	end

	-- readout row: value/max plus a boost/hinder note when nonzero
	self.readout = self:Add("DLabel")
	self.readout:SetFont("ixCWMenuTiny")
	self.readout:SetTextColor(ix.cw.information)
	self.readout:SetExpensiveShadow(1, ix.cw.shadow)
	self.readout:Dock(TOP)
	self.readout:DockMargin(ix.cw.S(76), 0, ix.cw.S(4), ix.cw.S(2))
	self.readout:SetTall(FontHeight("ixCWMenuTiny") + ix.cw.S(2))

	-- animated display values (approach the real values each frame)
	self.displayValue = 0
	self.displayBoost = 0

	-- row height from the stacked children's measured heights + margins, so
	-- nothing clips regardless of when layout runs. icon column is at least
	-- 48px + margins tall.
	local tall = ix.cw.S(4)
	tall = tall + self.nameLabel:GetTall() + ix.cw.S(4)
	tall = tall + self.bar:GetTall() + ix.cw.S(2)
	tall = tall + self.readout:GetTall() + ix.cw.S(2)
	tall = math.max(tall, ix.cw.S(64) + ix.cw.S(8))
	self:SetTall(tall)
end

-- keep the icon a fixed square (source art is 64x64), centered vertically
-- in the left column; docking would stretch it to the row height.
function PANEL:PerformLayout(w, h)
	if (IsValid(self.icon)) then
		local size = ix.cw.S(64)
		self.icon:SetSize(size, size)
		self.icon:SetPos(ix.cw.S(4), math.floor((h - size) * 0.5))
	end
end

function PANEL:SetAttribute(key, attribute)
	self.attributeKey = key
	self.attribute = attribute
	self.maximum = attribute.maxValue or ix.config.Get("maxAttributes", 100)

	self.nameLabel:SetText(L(attribute.name))

	-- store the description for the mouse-following hover tooltip (same
	-- behavior as ixCWAttributeRow in character creation). the effect line is
	-- separate white text beneath the amber description.
	self.description = L(attribute.description)
	self.effect = attribute.effect and L(attribute.effect) or nil

	-- attribute icon: explicit image field wins, else the per-key material.
	-- helix's stamina plugin registers end/stm/str; the hl2rp icon set names
	-- them endurance/stamina/strength, so alias those keys.
	local iconAliases = {["end"] = "endurance", stm = "stamina", str = "strength"}
	local image = attribute.image
	local iconKey = iconAliases[key] or key

	if (!image and file.Exists("materials/vectorerror/attributes/" .. iconKey .. ".png", "GAME")) then
		image = "vectorerror/attributes/" .. iconKey
	end

	if (image) then
		self.icon:SetMaterial(ix.util.GetMaterial(image .. ".png"))
		self.icon:SetVisible(true)
	end

	-- seed the animated values from the character so the first paint is sane
	local character = LocalPlayer():GetCharacter()

	if (character) then
		self.displayValue = character:GetAttributes()[key] or 0
		self.displayBoost = self:GetNetBoost(character)
	end
end

-- net boost for this attribute (sum of all active boosts)
function PANEL:GetNetBoost(character)
	local boost = 0
	local boosts = character:GetBoosts()[self.attributeKey]

	if (boosts) then
		for _, amount in pairs(boosts) do
			boost = boost + amount
		end
	end

	return boost
end

-- yellow tooltip that follows the mouse while hovering the row, matching
-- ixCWAttributeRow in character creation. hover is detected by bounds in
-- Think (not OnCursorEntered) because the bar/label children swallow cursor
-- events, leaving only the row edges.
function PANEL:ShowTooltip()
	if (!self.description or self.description == "") then
		return
	end

	if (!IsValid(self.tooltip)) then
		-- draw on top of everything (helix's ixTooltip uses the same flag).
		-- the tab panel is MakePopup'd, so a plain child of ix.gui.menu
		-- paints beneath it; SetDrawOnTop forces the tooltip above all panels.
		self.tooltip = vgui.Create("DLabel")
		self.tooltip:SetDrawOnTop(true)
		self.tooltip:SetFont("ixCWMenuTiny")
		self.tooltip:SetTextColor(ix.cw.information)
		self.tooltip:SetExpensiveShadow(1, ix.cw.shadow)
		self.tooltip:SetText(self.description)
		self.tooltip:SizeToContents()
		self.tooltip:SetMouseInputEnabled(false)
		self.tooltip:SetKeyboardInputEnabled(false)
	end

	-- effect line: separate white label beneath the amber description,
	-- stating what the attribute does (e.g. INCREASES DAMAGE RESISTANCE)
	if (self.effect and self.effect != "") then
		if (!IsValid(self.effectLabel)) then
			self.effectLabel = vgui.Create("DLabel")
			self.effectLabel:SetDrawOnTop(true)
			self.effectLabel:SetFont("ixCWAttrEffect")
			self.effectLabel:SetTextColor(color_white)
			self.effectLabel:SetExpensiveShadow(1, ix.cw.shadow)
			self.effectLabel:SetText(self.effect)
			self.effectLabel:SizeToContents()
			self.effectLabel:SetMouseInputEnabled(false)
			self.effectLabel:SetKeyboardInputEnabled(false)
		end

		self.effectLabel:SetVisible(true)
		self.effectLabel:MoveToFront()
	elseif (IsValid(self.effectLabel)) then
		self.effectLabel:SetVisible(false)
	end

	self.tooltip:SetVisible(true)
	self.tooltip:MoveToFront()
end

function PANEL:HideTooltip()
	if (IsValid(self.tooltip)) then
		self.tooltip:SetVisible(false)
	end

	if (IsValid(self.effectLabel)) then
		self.effectLabel:SetVisible(false)
	end
end

function PANEL:OnRemove()
	if (IsValid(self.tooltip)) then
		self.tooltip:Remove()
	end

	if (IsValid(self.effectLabel)) then
		self.effectLabel:Remove()
	end
end

function PANEL:Think()
	-- hover test against the whole row's screen bounds so the icon, name,
	-- bar and readout all trigger the tooltip
	local hovering = false

	if (self.description and self.description != "" and self:IsVisible()) then
		local rx, ry = self:LocalToScreen(0, 0)
		local rw, rh = self:GetSize()
		local mx, my = gui.MousePos()

		hovering = mx >= rx and mx <= rx + rw and my >= ry and my <= ry + rh
	end

	if (hovering) then
		self:ShowTooltip()
	else
		self:HideTooltip()
	end

	if (IsValid(self.tooltip) and self.tooltip:IsVisible()) then
		local mx, my = gui.MousePos()
		local w, h = self.tooltip:GetSize()

		-- total block height includes the effect label when present
		local effectH = 0

		if (IsValid(self.effectLabel) and self.effectLabel:IsVisible()) then
			effectH = self.effectLabel:GetTall() + ix.cw.S(2)
		end

		local totalH = h + effectH
		local x, y = mx + ix.cw.S(14), my + ix.cw.S(14)

		-- keep the tooltip on screen
		if (x + w > ScrW()) then
			x = mx - w - ix.cw.S(14)
		end

		if (y + totalH > ScrH()) then
			y = my - totalH - ix.cw.S(14)
		end

		self.tooltip:SetPos(x, y)
		self.tooltip:MoveToFront()

		if (IsValid(self.effectLabel) and self.effectLabel:IsVisible()) then
			self.effectLabel:SetPos(x, y + h + ix.cw.S(2))
			self.effectLabel:MoveToFront()
		end
	end

	local character = LocalPlayer():GetCharacter()

	if (!character or !self.attributeKey) then
		return
	end

	local baseValue = character:GetAttributes()[self.attributeKey] or 0
	local netBoost = self:GetNetBoost(character)

	-- Clockwork animates the bar toward the live value (frameTime * 10)
	local speed = FrameTime() * 10
	self.displayValue = math.Approach(self.displayValue, baseValue, speed)
	self.displayBoost = math.Approach(self.displayBoost, netBoost, speed)

	-- readout: total/max plus a boost/hinder note when nonzero
	local total = self.displayValue + self.displayBoost
	local text = string.format("%.0f/%.0f", total, self.maximum)

	if (netBoost > 0) then
		text = text .. string.format("  (+%.0f boost)", netBoost)
		self.readout:SetTextColor(Color(120, 220, 120))
	elseif (netBoost < 0) then
		text = text .. string.format("  (%.0f hinder)", netBoost)
		self.readout:SetTextColor(Color(220, 120, 120))
	else
		self.readout:SetTextColor(ix.cw.information)
	end

	self.readout:SetText(text)
end

function PANEL:PaintBar(w, h)
	-- trough
	surface.SetDrawColor(35, 35, 35, 250)
	surface.DrawRect(0, 0, w, h)

	local innerW, innerH = w - 4, h - 4
	local max = self.maximum

	if (max <= 0) then
		return
	end

	local baseFrac = math.Clamp(self.displayValue / max, 0, 1)
	local baseWidth = innerW * baseFrac

	-- base value fill (amber desolation highlight)
	if (baseWidth > 0) then
		local color = ix.config.Get("color")
		surface.SetDrawColor(color.r, color.g, color.b, 230)
		surface.DrawRect(2, 2, baseWidth, innerH)

		surface.SetDrawColor(255, 255, 255, 35)
		surface.SetMaterial(gradient)
		surface.DrawTexturedRect(2, 2, baseWidth, innerH)
	end

	-- boost segment: green appended after the base, red subtracted from it
	local boost = self.displayBoost

	if (boost != 0 and self.displayValue > 0) then
		local boostFrac = math.Clamp(math.abs(boost) / max, 0, 1)
		local boostWidth = innerW * boostFrac

		if (boost > 0) then
			surface.SetDrawColor(40, 200, 40, 230)
			surface.DrawRect(2 + baseWidth, 2, boostWidth, innerH)

			surface.SetDrawColor(255, 255, 255, 35)
			surface.SetMaterial(gradient)
			surface.DrawTexturedRect(2 + baseWidth, 2, boostWidth, innerH)
		else
			-- hinder: red eats back into the filled portion
			local hinderWidth = math.min(boostWidth, baseWidth)
			surface.SetDrawColor(200, 40, 40, 230)
			surface.DrawRect(2 + baseWidth - hinderWidth, 2, hinderWidth, innerH)

			surface.SetDrawColor(255, 255, 255, 35)
			surface.SetMaterial(gradient)
			surface.DrawTexturedRect(2 + baseWidth - hinderWidth, 2, hinderWidth, innerH)
		end
	end

	-- subtle top sheen over the whole bar
	surface.SetDrawColor(255, 255, 255, 5)
	surface.SetMaterial(gradient)
	surface.DrawTexturedRect(2, 2, innerW, innerH)
end

function PANEL:Paint(w, h)
	return true
end

vgui.Register("ixCWAttributeItem", PANEL, "DPanel")

-- main attributes panel: scrolling category forms of attribute rows
PANEL = {}

function PANEL:Init()
	ix.gui.attributes = self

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

	local character = LocalPlayer():GetCharacter()

	if (!character) then
		return
	end

	-- group attributes by category (Clockwork's cwBasicForm grouping).
	-- Helix attributes carry an optional `category`; uncategorized ones go
	-- under a general form. sort by display name within each group.
	local categories = {}

	for key, attribute in pairs(ix.attributes.list) do
		local category = attribute.category or "attributes"
		categories[category] = categories[category] or {}
		categories[category][#categories[category] + 1] = {key = key, attribute = attribute}
	end

	local names = {}

	for name in pairs(categories) do
		names[#names + 1] = name
	end

	table.sort(names)

	if (#names == 0) then
		local label = self.panelList:Add("DLabel")
		label:SetFont("ixCWFormLabel")
		label:SetTextColor(ix.cw.information)
		label:SetText("No attributes are available.")
		label:SetExpensiveShadow(1, ix.cw.shadow)
		label:SizeToContents()
		label:SetTall(label:GetTall() + ix.cw.S(16))

		self.panelList:InvalidateLayout(true)
		return
	end

	for _, name in ipairs(names) do
		local rows = categories[name]

		table.sort(rows, function(a, b)
			return L(a.attribute.name) < L(b.attribute.name)
		end)

		local form = vgui.Create("ixCWBasicForm", self)
		form:SetText(L(name))

		for _, row in ipairs(rows) do
			local item = vgui.Create("ixCWAttributeItem", form)
			item:SetAttribute(row.key, row.attribute)
			form:AddItem(item)
		end

		self.panelList:AddItem(form)
	end

	self.panelList:InvalidateLayout(true)
end

-- refresh when the tab is (re)selected so values/boosts are current
function PANEL:OnSelected()
	self:Rebuild()
end

vgui.Register("ixCWAttributes", PANEL, "EditablePanel")

-- register the Attributes tab above Inventory in the menu's fixed order
hook.Add("CreateMenuButtons", "ixCWAttributes", function(tabs)
	tabs["attributes"] = {
		Create = function(info, container)
			local panel = container:Add("ixCWAttributes")
			panel:Dock(FILL)

			-- keep a handle so OnSelected can refresh the live values/boosts
			container.ixAttributesPanel = panel
		end,
		OnSelected = function(info, container)
			local panel = container.ixAttributesPanel

			if (IsValid(panel)) then
				panel:Rebuild()
			end
		end
	}
end)