-- clockwork-style derma controls, rebuilt natively for helix.
-- replicates cwLabelButton / cwPanelList / cwBasicForm / cwSpawnIcon /
-- the 9-sliced grunge backgrounds from clockwork's framework derma,
-- using the desolation content assets (verified identical to hl2rp2's).

-- theme constants (clockwork hl2rp schema/cl_theme.lua)
ix.cw = ix.cw or {}
ix.cw.font = "Mailart Rubberstamp"
ix.cw.information = Color(255, 228, 54)
ix.cw.targetID = Color(241, 208, 94)
ix.cw.formColor = Color(245, 224, 91)
ix.cw.formHelp = Color(255, 255, 255)
ix.cw.disabled = Color(205, 205, 205)
ix.cw.shadow = Color(0, 0, 0, 150)

-- resolution scale factor: 1.0 at the 1080p reference height, clamped so
-- tiny windows stay legible and ultrawide/4K screens don't blow up. all
-- fixed-pixel derma sizes and the form/input fonts multiply by this.
function ix.cw.Scale()
	return math.Clamp(ScrH() / 1080, 0.7, 1.6)
end

-- scaled pixel helper (rounded to keep surface sizes integral)
function ix.cw.S(px)
	return math.max(1, math.floor(px * ix.cw.Scale() + 0.5))
end

surface.CreateFont("ixCWMenuSmall", {
	font = ix.cw.font, size = ScreenScale(14), weight = 600, antialias = true, extended = true
})
surface.CreateFont("ixCWMenuTiny", {
	font = ix.cw.font, size = ScreenScale(12), weight = 600, antialias = true, extended = true
})
surface.CreateFont("ixCWFormLabel", {
	font = ix.cw.font, size = ix.cw.S(21), weight = 600, antialias = true, extended = true
})
surface.CreateFont("ixCWFormTitle", {
	font = ix.cw.font, size = ix.cw.S(24), weight = 600, antialias = true, extended = true
})

-- readable input fonts: typed text uses a plain font (not the decorative
-- Mailart face) so players can read names/descriptions easily. the
-- description uses a smaller size than the single-line name field.
surface.CreateFont("ixCWInput", {
	font = "Roboto", size = ix.cw.S(18), weight = 500, antialias = true, extended = true
})
surface.CreateFont("ixCWInputSmall", {
	font = "Roboto", size = ix.cw.S(16), weight = 500, antialias = true, extended = true
})

-- button font for the settings/config/directory panels: plain Times New
-- Roman so the interactive controls read clearly (titles stay Mailart).
surface.CreateFont("ixCWButton", {
	font = "Times New Roman", size = ScreenScale(14), weight = 600, antialias = true, extended = true
})

-- weight bar readout: Times New Roman, a touch smaller than the button font
surface.CreateFont("ixCWWeight", {
	font = "Times New Roman", size = ScreenScale(9), weight = 600, antialias = true, extended = true
})

-- tooltip title: Mailart, amber (desolation tooltips are text-only)
surface.CreateFont("ixCWTooltipTitle", {
	font = ix.cw.font, size = ix.cw.S(23), weight = 600, antialias = true, extended = true
})

-- tooltip description: plain readable body text, a touch larger than stock
surface.CreateFont("ixCWTooltipText", {
	font = "Times New Roman", size = ix.cw.S(19), weight = 500, antialias = true, extended = true
})

hook.Add("ScreenResolutionChanged", "ixCWFonts", function()
	surface.CreateFont("ixCWMenuSmall", {
		font = ix.cw.font, size = ScreenScale(14), weight = 600, antialias = true, extended = true
	})
	surface.CreateFont("ixCWMenuTiny", {
		font = ix.cw.font, size = ScreenScale(12), weight = 600, antialias = true, extended = true
	})
	surface.CreateFont("ixCWFormLabel", {
		font = ix.cw.font, size = ix.cw.S(21), weight = 600, antialias = true, extended = true
	})
	surface.CreateFont("ixCWFormTitle", {
		font = ix.cw.font, size = ix.cw.S(24), weight = 600, antialias = true, extended = true
	})
	surface.CreateFont("ixCWInput", {
		font = "Roboto", size = ix.cw.S(18), weight = 500, antialias = true, extended = true
	})
	surface.CreateFont("ixCWInputSmall", {
		font = "Roboto", size = ix.cw.S(16), weight = 500, antialias = true, extended = true
	})
	surface.CreateFont("ixCWButton", {
		font = "Times New Roman", size = ScreenScale(14), weight = 600, antialias = true, extended = true
	})
	surface.CreateFont("ixCWWeight", {
		font = "Times New Roman", size = ScreenScale(9), weight = 600, antialias = true, extended = true
	})
	surface.CreateFont("ixCWTooltipTitle", {
		font = ix.cw.font, size = ix.cw.S(23), weight = 600, antialias = true, extended = true
	})
	surface.CreateFont("ixCWTooltipText", {
		font = "Times New Roman", size = ix.cw.S(19), weight = 500, antialias = true, extended = true
	})
end)

-- 9-slice drawing (clockwork render:AddSlice9 / SLICE_OBJECT:Draw).
-- corners stay fixed-size, edges and center stretch.
local slices = {}

function ix.cw.Slice(path, corner)
	local key = path .. ":" .. corner

	if (slices[key]) then
		return slices[key]
	end

	local material = Material(path, "noclamp")
	local w, h = material:Width(), material:Height()
	local slice = {
		material = material,
		corner = corner,
		left = corner / w,
		right = (w - corner) / w,
		top = corner / h,
		bottom = (h - corner) / h
	}

	function slice:Draw(x, y, w, h, color, overrideCorner)
		local c = overrideCorner or self.corner
		local l, r, t, b = self.left, self.right, self.top, self.bottom

		surface.SetMaterial(self.material)
		surface.SetDrawColor(color or color_white)

		-- corners
		surface.DrawTexturedRectUV(x, y, c, c, 0, 0, l, t)
		surface.DrawTexturedRectUV(x + w - c, y, c, c, r, 0, 1, t)
		surface.DrawTexturedRectUV(x, y + h - c, c, c, 0, b, l, 1)
		surface.DrawTexturedRectUV(x + w - c, y + h - c, c, c, r, b, 1, 1)

		-- edges
		surface.DrawTexturedRectUV(x + c, y, w - c * 2, c, l, 0, r, t)
		surface.DrawTexturedRectUV(x + c, y + h - c, w - c * 2, c, l, b, r, 1)
		surface.DrawTexturedRectUV(x, y + c, c, h - c * 2, 0, t, l, b)
		surface.DrawTexturedRectUV(x + w - c, y + c, c, h - c * 2, r, t, 1, b)

		-- center
		surface.DrawTexturedRectUV(x + c, y + c, w - c * 2, h - c * 2, l, t, r, b)
	end

	slices[key] = slice
	return slice
end

-- grunge backgrounds used across the menus
ix.cw.bgTransparent = ix.cw.Slice("vectorerror/gui/transparent.png", 20)
ix.cw.bgSmall = ix.cw.Slice("vectorerror/gui/small.png", 6)
ix.cw.bgSmallDark = ix.cw.Slice("vectorerror/gui/small_dark.png", 6)
ix.cw.bgLarge = ix.cw.Slice("vectorerror/gui/large.png", 28)

-- cwLabelButton: plain text button, amber hover, grey disabled
DEFINE_BASECLASS("DButton")
local PANEL = {}

function PANEL:Init()
	self:SetFont("ixCWMenuSmall")
	self:SetTextColor(color_white)
	self:SetExpensiveShadow(1, ix.cw.shadow)
	self:SetContentAlignment(5)
	self:SetTextInset(0, 0)
	self:SetPaintBackground(false)
	self:SetMouseInputEnabled(true)
end

function PANEL:SetText(text)
	BaseClass.SetText(self, text:utf8upper())
end

function PANEL:SetDisabled(bValue)
	BaseClass.SetDisabled(self, bValue)
	self:SetTextColor(bValue and ix.cw.disabled or color_white)
end

function PANEL:OnCursorEntered()
	if (not self:GetDisabled()) then
		self:SetTextColor(ix.cw.information)
		LocalPlayer():EmitSound("Helix.Rollover")
	end
end

function PANEL:OnCursorExited()
	self:SetTextColor(self:GetDisabled() and ix.cw.disabled or color_white)
end

function PANEL:OnMousePressed(code)
	if (self:GetDisabled()) then
		return
	end

	self:SetTextColor(ix.cw.information)
	LocalPlayer():EmitSound("Helix.Press")

	if (code == MOUSE_LEFT and self.DoClick) then
		self:DoClick(self)
	end
end

function PANEL:OnMouseReleased()
	self:SetTextColor(self:GetDisabled() and ix.cw.disabled or color_white)
end

vgui.Register("ixCWLabelButton", PANEL, "DButton")

-- cwPanelList: Clockwork's is a DCategoryList; AddItem docks items to the
-- canvas with padding/spacing, grunge sliced background behind everything
DEFINE_BASECLASS("DCategoryList")
PANEL = {}

function PANEL:Init()
	self.backgroundColor = Color(255, 255, 255, 100)
	self.defaultSpacing = 8
	self:GetVBar():SetWide(0)
	self:GetVBar():SetVisible(false)
end

function PANEL:SetBackgroundColor(color)
	self.backgroundColor = color
end

function PANEL:SetSpacing(spacing)
	self.defaultSpacing = spacing
end

function PANEL:AddItem(item, bottomMargin)
	bottomMargin = bottomMargin or self.defaultSpacing or 8

	local padding = self:GetPadding()

	item:Dock(TOP)
	item:DockMargin(padding, padding, padding, bottomMargin)

	BaseClass.AddItem(self, item)

	self:InvalidateLayout(true)
	return item
end

-- DScrollPanel's canvas is a plain Panel with no Clear method, so the
-- inherited DScrollPanel:Clear() (which calls canvas:Clear()) errors. remove
-- the canvas children directly instead.
function PANEL:Clear()
	local canvas = self:GetCanvas()

	if (IsValid(canvas)) then
		for _, child in ipairs(canvas:GetChildren()) do
			if (IsValid(child)) then
				child:Remove()
			end
		end
	end

	self:InvalidateLayout(true)
end

function PANEL:Paint(width, height)
	ix.cw.bgTransparent:Draw(0, 0, width, height, self.backgroundColor)
	return true
end

vgui.Register("ixCWPanelList", PANEL, "DCategoryList")

-- cwBasicForm: Clockwork's form is a DPanelList with SetAutoSize(true).
-- Items are laid out by DPanelList:Rebuild (absolute positions, auto height).
DEFINE_BASECLASS("DPanelList")
PANEL = {}

function PANEL:Init()
	self:SetAutoSize(true)
	self:SetSpacing(ix.cw.S(8))
	self:SetPadding(ix.cw.S(8))
	self:SetPaintBackground(false)
	self.Label = nil
end

function PANEL:SetText(text)
	local label = self.Label
	local wasCreated = false

	if (not IsValid(label)) then
		label = vgui.Create("DLabel", self)
		wasCreated = true
		self.Label = label
	end

	label:SetFont("ixCWFormTitle")
	label:SetTextColor(ix.cw.formColor)
	label:SetText(text:utf8upper())
	label:SizeToContents()
	label:SetTall(label:GetTall() + ix.cw.S(8))

	if (wasCreated) then
		self:AddItem(label)
	end
end

-- cwBasicForm:AddLeftRight: a DSizeToContents row, label docked left,
-- control placed at x=110 filling the rest
function PANEL:AddLeftRight(left, right)
	if (IsValid(right)) then
		local row = vgui.Create("DSizeToContents", self)
		row:SetSizeX(false)
		row:InvalidateLayout()

		left:SetParent(row)
		left:Dock(LEFT)
		left:InvalidateLayout(true)

		right:SetParent(row)
		right:SetPos(ix.cw.S(110), 0)
		right:InvalidateLayout(true)

		-- size the control to the row once the row has its width
		row.PerformLayout = function(this, w, h)
			if (IsValid(right)) then
				right:SetSize(math.max(w - ix.cw.S(110), ix.cw.S(32)), right:GetTall())
			end
		end

		self:AddItem(row)
	elseif (IsValid(left)) then
		self:AddItem(left)
	end
end

function PANEL:TextEntry(labelText)
	local left
	if (labelText) then
		left = vgui.Create("DLabel", self)
		left:SetText(labelText:utf8upper())
		left:SetFont("ixCWFormLabel")
		left:SetTextColor(ix.cw.formColor)
		left:SizeToContents()
		left:SetWide(left:GetWide() + ix.cw.S(12))
	end

	-- ixTextEntry (helix's DTextEntry subclass): the name var's OnPostSetup
	-- calls SetBackgroundColor, which only exists on this class
	local entry = vgui.Create("ixTextEntry", self)
	entry:SetFont("ixCWInput")
	entry:SetTall(ix.cw.S(24))

	if (left) then
		entry:Dock(TOP)
		self:AddLeftRight(left, entry)
	else
		self:AddLeftRight(entry)
	end

	return entry, left
end

function PANEL:ComboBox(labelText)
	local left = vgui.Create("DLabel", self)
	left:SetText(labelText:utf8upper())
	left:SetFont("ixCWFormLabel")
	left:SetTextColor(ix.cw.formColor)
	left:SizeToContents()
	left:SetWide(left:GetWide() + ix.cw.S(12))

	local combo = vgui.Create("DComboBox", self)
	combo:SetFont("ixCWInputSmall")
	combo:SetSortItems(false)
	combo:SetTall(ix.cw.S(24))
	combo:Dock(FILL)
	combo:SetTextInset(ix.cw.S(8), 0)
	combo:SetTextColor(color_white)
	combo:SetExpensiveShadow(1, ix.cw.shadow)

	-- placeholder so the field is obviously clickable before a choice is made
	combo:SetValue("Select a city...")

	-- helix's skin paints no combo background and draws its down-arrow as an
	-- icon-font glyph ("r") that can render as a stray letter; paint our own
	-- grunge box + arrow so the control is visible and self-contained
	combo.Paint = function(this, w, h)
		ix.cw.bgSmall:Draw(0, 0, w, h, Color(150, 150, 150, 255), 4)

		if (this.Hovered or this:IsMenuOpen()) then
			ix.cw.bgSmall:Draw(0, 0, w, h, ColorAlpha(ix.cw.targetID, 40), 4)
		end
	end

	combo.DropButton.Paint = function(_, w, h)
		local cx, cy = w * 0.5, h * 0.5
		surface.SetDrawColor(255, 255, 255, 200)
		surface.DrawLine(cx - 4, cy - 2, cx, cy + 2)
		surface.DrawLine(cx, cy + 2, cx + 4, cy - 2)
	end

	self:AddLeftRight(left, combo)
	return combo, left
end

function PANEL:Help(text)
	local label = vgui.Create("DLabel", self)
	label:SetWrap(true)
	label:SetTextInset(0, 0)
	label:SetText(text)
	label:SetContentAlignment(7)
	label:SetAutoStretchVertical(true)
	label:DockMargin(8, 0, 8, 8)
	label:SetFont("ixCWFormLabel")
	label:SetTextColor(ix.cw.formHelp)

	self:AddLeftRight(label, nil)
	label:InvalidateLayout(true)
	return label
end

vgui.Register("ixCWBasicForm", PANEL, "DPanelList")

-- cwSpawnIcon: spawn icon with amber hover/selection border
PANEL = {}

function PANEL:Init()
	self.borderColor = nil
end

function PANEL:SetSelectedColor(color)
	self.borderColor = color
end

function PANEL:PaintOver(width, height)
	local color = self.borderColor

	if (not color and self:IsHovered()) then
		color = ix.cw.information
	end

	if (color) then
		surface.SetDrawColor(color.r, color.g, color.b, color.a or 255)

		for i = 0, 2 do
			surface.DrawOutlinedRect(i, i, width - i * 2, height - i * 2)
		end
	end
end

vgui.Register("ixCWSpawnIcon", PANEL, "SpawnIcon")

-- cwCharacterAttribute: minus / progress bar / plus row
PANEL = {}

AccessorFunc(PANEL, "value", "Value", FORCE_NUMBER)
AccessorFunc(PANEL, "max", "Max", FORCE_NUMBER)

function PANEL:Init()
	self.value = 0
	self.max = 10
	self:SetTall(ix.cw.S(32))

	-- no row-wide background/border: only the bar itself is outlined
	self:SetPaintBackground(false)

	-- attribute icon (vectorerror/attributes/<name>.png), left of the row
	self.icon = self:Add("DImage")
	self.icon:SetSize(ix.cw.S(32), ix.cw.S(32))
	self.icon:Dock(LEFT)
	self.icon:DockMargin(0, 0, ix.cw.S(8), 0)
	self.icon:SetVisible(false)

	self.sub = self:Add("DImageButton")
	self.sub:SetImage("icon16/delete.png")
	self.sub:SetSize(ix.cw.S(32), ix.cw.S(32))
	self.sub:Dock(LEFT)
	self.sub.DoClick = function()
		self:Change(-1)
	end

	self.add = self:Add("DImageButton")
	self.add:SetImage("icon16/add.png")
	self.add:SetSize(ix.cw.S(32), ix.cw.S(32))
	self.add:Dock(RIGHT)
	self.add.DoClick = function()
		self:Change(1)
	end

	self.bar = self:Add("DPanel")
	self.bar:Dock(FILL)
	self.bar:DockMargin(ix.cw.S(8), 0, ix.cw.S(8), 0)
	self.bar.Paint = function(this, w, h)
		ix.cw.bgSmall:Draw(0, 0, w, h, Color(150, 150, 150, 255), 4)

		local fraction = math.Clamp(self.value / self.max, 0, 1)

		if (fraction > 0) then
			ix.cw.bgSmall:Draw(0, 0, w * fraction, h, ix.cw.targetID, 4)
		end
	end

	self.label = self.bar:Add("DLabel")
	self.label:Dock(FILL)
	self.label:SetFont("ixCWMenuTiny")
	self.label:SetTextColor(color_white)
	self.label:SetContentAlignment(5)
	self.label:SetExpensiveShadow(1, ix.cw.shadow)
end

function PANEL:SetText(text)
	self.label:SetText(text:utf8upper())
end

-- icon files are named by attribute; helix plugin keys map to their names
local attributeIcons = {
	acrobatics = "acrobatics",
	agility = "agility",
	dexterity = "dexterity",
	["end"] = "endurance",
	medical = "medical",
	stm = "stamina",
	str = "strength"
}

function PANEL:SetAttribute(key)
	local name = attributeIcons[key] or key
	local path = "vectorerror/attributes/" .. name .. ".png"

	if (file.Exists("materials/" .. path, "GAME")) then
		self.icon:SetMaterial(Material(path, "smooth"))
		self.icon:SetVisible(true)
	else
		self.icon:SetVisible(false)
	end

	-- store the attribute description for the hover tooltip
	local info = ix.attributes.list[key]
	self.description = info and info.description or nil
end

-- yellow tooltip that follows the mouse while hovering the attribute bar.
-- hover is detected by bounds in Think (not OnCursorEntered) because the
-- bar/label children swallow cursor events, leaving only the row edges.
function PANEL:ShowTooltip()
	if (!self.description or self.description == "") then
		return
	end

	if (!IsValid(self.tooltip)) then
		-- parent to the character menu so it draws above the menu panels;
		-- a parentless panel renders beneath them
		local parent = IsValid(ix.gui.characterMenu) and ix.gui.characterMenu or nil
		self.tooltip = vgui.Create("DLabel", parent)
		self.tooltip:SetFont("ixCWMenuTiny")
		self.tooltip:SetTextColor(ix.cw.information)
		self.tooltip:SetExpensiveShadow(1, ix.cw.shadow)
		self.tooltip:SetText(self.description)
		self.tooltip:SizeToContents()
		self.tooltip:SetMouseInputEnabled(false)
		self.tooltip:SetKeyboardInputEnabled(false)
	end

	self.tooltip:SetVisible(true)
	self.tooltip:MoveToFront()
end

function PANEL:HideTooltip()
	if (IsValid(self.tooltip)) then
		self.tooltip:SetVisible(false)
	end
end

function PANEL:Think()
	-- hover test against the bar's screen bounds so the whole bar triggers
	-- the tooltip, including over the label child
	local hovering = false

	if (IsValid(self.bar) and self.description and self.description != "") then
		local bx, by = self.bar:LocalToScreen(0, 0)
		local bw, bh = self.bar:GetSize()
		local mx, my = gui.MousePos()

		hovering = mx >= bx and mx <= bx + bw and my >= by and my <= by + bh
	end

	if (hovering) then
		self:ShowTooltip()
	else
		self:HideTooltip()
	end

	if (IsValid(self.tooltip) and self.tooltip:IsVisible()) then
		local mx, my = gui.MousePos()
		local w, h = self.tooltip:GetSize()
		local x, y = mx + ix.cw.S(14), my + ix.cw.S(14)

		-- keep the tooltip on screen
		if (x + w > ScrW()) then
			x = mx - w - ix.cw.S(14)
		end

		if (y + h > ScrH()) then
			y = my - h - ix.cw.S(14)
		end

		self.tooltip:SetPos(x, y)
		self.tooltip:MoveToFront()
	end
end

function PANEL:OnRemove()
	if (IsValid(self.tooltip)) then
		self.tooltip:Remove()
	end
end

function PANEL:SetReadOnly(bValue)
	self.sub:SetVisible(!bValue)
	self.add:SetVisible(!bValue)
end

function PANEL:Change(difference)
	local newValue = math.Clamp(self.value + difference, 0, self.max)

	if (newValue == self.value) then
		return
	end

	if (self:OnChanged(newValue - self.value) != false) then
		self.value = newValue
	end
end

function PANEL:OnChanged(difference)
end

vgui.Register("ixCWAttributeRow", PANEL, "DPanel")

-- cwOptionPreview: a clickable live 3D preview of one skin/bodygroup option.
-- renders the real model with that option applied, framed to the body part
-- it affects (head for faces, torso/legs/hands for clothing). amber border
-- marks the selected option, matching cwSpawnIcon.
DEFINE_BASECLASS("DModelPanel")
PANEL = {}

-- bone focus candidates per bodygroup name keyword; first match wins
local focusBones = {
	head = {"ValveBiped.Bip01_Head1", "ValveBiped.Bip01_Neck1"},
	face = {"ValveBiped.Bip01_Head1", "ValveBiped.Bip01_Neck1"},
	torso = {"ValveBiped.Bip01_Spine2", "ValveBiped.Bip01_Spine1", "ValveBiped.Bip01_Spine"},
	body = {"ValveBiped.Bip01_Spine2", "ValveBiped.Bip01_Spine1", "ValveBiped.Bip01_Spine"},
	chest = {"ValveBiped.Bip01_Spine2", "ValveBiped.Bip01_Spine1"},
	legs = {"ValveBiped.Bip01_Pelvis", "ValveBiped.Bip01_Spine"},
	pants = {"ValveBiped.Bip01_Pelvis", "ValveBiped.Bip01_Spine"},
	hands = {"ValveBiped.Bip01_R_Hand", "ValveBiped.Bip01_L_Hand"},
	gloves = {"ValveBiped.Bip01_R_Hand", "ValveBiped.Bip01_L_Hand"},
	feet = {"ValveBiped.Bip01_R_Foot", "ValveBiped.Bip01_L_Foot"},
	shoes = {"ValveBiped.Bip01_R_Foot", "ValveBiped.Bip01_L_Foot"}
}

local function resolveFocus(entity, focusName)
	local lower = (focusName or ""):lower()

	for keyword, bones in pairs(focusBones) do
		if (lower:find(keyword, 1, true)) then
			for _, boneName in ipairs(bones) do
				local bone = entity:LookupBone(boneName)

				if (bone) then
					return bone
				end
			end
		end
	end

	return nil
end

function PANEL:Init()
	self:SetSize(ix.cw.S(72), ix.cw.S(96))
	self:SetFOV(28)
	self:SetAnimated(false)
	self:SetCursor("hand")
	self.borderColor = nil
	self.focusName = nil
	self.baseGroups = {}
	self:SetAmbientLight(Color(120, 120, 120))
	self:SetDirectionalLight(BOX_TOP, Color(255, 255, 255))
	self:SetDirectionalLight(BOX_FRONT, Color(200, 200, 200))
end

function PANEL:SetSelectedColor(color)
	self.borderColor = color
end

-- model: path; skin: skin index; groups: full bodygroup table to render;
-- focusName: bodygroup name (or "head") used to frame the camera
function PANEL:SetupOption(model, skin, groups, focusName)
	self:SetModel(model)

	local entity = self.Entity

	if (!IsValid(entity)) then
		return
	end

	entity:SetSkin(skin or 0)

	for i = 0, entity:GetNumBodyGroups() - 1 do
		entity:SetBodygroup(i, (groups and groups[i]) or 0)
	end

	-- idle pose so the preview is stable
	local sequence = entity:LookupSequence("idle_unarmed")

	if (sequence <= 0) then
		sequence = entity:SelectWeightedSequence(ACT_IDLE)
	end

	if (sequence > 0) then
		entity:ResetSequence(sequence)
		entity:SetSequence(sequence)
	end

	entity:SetPlaybackRate(0)
	entity:SetAngles(Angle(0, 0, 0))
	entity:SetPos(vector_origin)
	entity:SetupBones()

	self.focusName = focusName
	self:FrameCamera()
end

function PANEL:FrameCamera()
	local entity = self.Entity

	if (!IsValid(entity)) then
		return
	end

	local focus = resolveFocus(entity, self.focusName)
	local target

	if (focus) then
		target = entity:GetBonePosition(focus)

		-- GetBonePosition can return the entity origin when the bone cache
		-- is not ready; fall back to the bone matrix translation
		if (!target or target == entity:GetPos()) then
			local matrix = entity:GetBoneMatrix(focus)

			if (matrix) then
				target = matrix:GetTranslation()
			end
		end
	end

	if (!target) then
		target = entity:LocalToWorld(entity:OBBCenter())
	end

	-- distance by part: head close, torso medium-close, legs farther, full
	-- body far. legs also drop the aim point below the pelvis so the camera
	-- frames the legs rather than the waist.
	local lower = (self.focusName or ""):lower()
	local distance = 70
	local drop = 0

	if (lower:find("head", 1, true) or lower:find("face", 1, true)) then
		distance = 20
	elseif (lower:find("hand", 1, true) or lower:find("glove", 1, true)
		or lower:find("feet", 1, true) or lower:find("shoe", 1, true)) then
		distance = 26
	elseif (lower:find("leg", 1, true) or lower:find("pant", 1, true)) then
		distance = 48
		drop = 18
	elseif (lower:find("torso", 1, true) or lower:find("body", 1, true)
		or lower:find("chest", 1, true)) then
		distance = 40
	end

	target = target - Vector(0, 0, drop)

	self:SetLookAt(target)
	self:SetCamPos(target + Vector(distance, 0, 0))
end

function PANEL:LayoutEntity(entity)
	if (!IsValid(entity)) then
		return
	end

	entity:SetAngles(Angle(0, 0, 0))
	entity:SetIK(false)
end

function PANEL:PaintOver(width, height)
	local color = self.borderColor

	if (not color and self:IsHovered()) then
		color = ix.cw.information
	end

	if (color) then
		surface.SetDrawColor(color.r, color.g, color.b, color.a or 255)

		for i = 0, 2 do
			surface.DrawOutlinedRect(i, i, width - i * 2, height - i * 2)
		end
	end
end

vgui.Register("ixCWOptionPreview", PANEL, "DModelPanel")
