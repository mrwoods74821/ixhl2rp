-- desolation attribute level-up notifications.
-- a bar slides in from the bottom-right showing the attribute icon, its name
-- in white, and "LEVEL UP" in yellow. multiple level-ups stack vertically:
-- each new bar appears at the bottom and existing bars slide up to make room.
-- bars auto-dismiss after a few seconds and the stack collapses back down.

local PANEL = {}

local BAR_WIDTH = 340
local BAR_HEIGHT = 64
local BAR_SPACING = 6
local BAR_LIFETIME = 4
local SLIDE_TIME = 0.35

-- LEVEL UP uses the desolation Mailart Rubberstamp face, same size as the
-- white attribute name (ixCWMenuSmall is ScreenScale(14))
-- desolation-attributes loads alphabetically BEFORE desolation-derma (which
-- defines ix.cw), so ix.cw may not exist yet at file scope. guard the lookup;
-- the runtime theme fields below are read after all plugins have loaded.
surface.CreateFont("ixAttrLevelUpText", {
	font = (ix.cw and ix.cw.font) or "Mailart Rubberstamp",
	size = ScreenScale(14),
	weight = 600,
	antialias = true,
	extended = true
})

AccessorFunc(PANEL, "attributeKey", "AttributeKey")

function PANEL:Init()
	self:SetSize(BAR_WIDTH, BAR_HEIGHT)
	self:SetAlpha(0)
	self.currentAlpha = 0

	self.icon = self:Add("DImage")
	self.icon:SetSize(44, 44)
	self.icon:SetPos(10, 10)

	self.nameLabel = self:Add("DLabel")
	self.nameLabel:SetFont("ixCWMenuSmall")
	self.nameLabel:SetTextColor(color_white)
	self.nameLabel:SetExpensiveShadow(1, ix.cw.shadow)
	self.nameLabel:SizeToContents()

	self.levelLabel = self:Add("DLabel")
	self.levelLabel:SetFont("ixAttrLevelUpText")
	self.levelLabel:SetTextColor(ix.cw.information)
	self.levelLabel:SetExpensiveShadow(1, ix.cw.shadow)
	self.levelLabel:SetText("LEVEL UP")
	self.levelLabel:SizeToContents()

	self.spawnTime = CurTime()
	self.bDismissing = false
end

function PANEL:SetAttribute(key, level)
	self.attributeKey = key
	self.level = level

	local info = ix.attrLevel.list[key]
	local iconName = info and info.icon or key
	local path = "vectorerror/attributes/" .. iconName .. ".png"

	if (file.Exists("materials/" .. path, "GAME")) then
		self.icon:SetMaterial(ix.util.GetMaterial(path))
	end

	local attr = ix.attributes.list[key]
	self.nameLabel:SetText(attr and L(attr.name) or key)
	self.nameLabel:SizeToContents()

	-- side by side: icon, white name, then yellow LEVEL UP, all vertically
	-- centered in the bar. positions come from the measured label sizes.
	local textX = 64
	local centerY = math.floor(BAR_HEIGHT * 0.5)

	self.nameLabel:SetPos(textX, centerY - math.floor(self.nameLabel:GetTall() * 0.5))
	self.levelLabel:SetPos(textX + self.nameLabel:GetWide() + 12, centerY - math.floor(self.levelLabel:GetTall() * 0.5))

	-- widen the bar if the name + LEVEL UP run past it
	local needed = textX + self.nameLabel:GetWide() + 12 + self.levelLabel:GetWide() + 12
	self:SetWide(math.max(BAR_WIDTH, needed))
end

function PANEL:Paint(w, h)
	ix.cw.bgSmallDark:Draw(0, 0, w, h, color_white)

	-- amber left accent strip
	surface.SetDrawColor(ix.cw.information)
	surface.DrawRect(0, 0, 3, h)

	return true
end

function PANEL:Think()
	local elapsed = CurTime() - self.spawnTime

	if (!self.bDismissing and elapsed > BAR_LIFETIME) then
		self:Dismiss()
	end
end

function PANEL:Dismiss()
	if (self.bDismissing) then
		return
	end

	self.bDismissing = true
	self.currentAlpha = self:GetAlpha()

	self:CreateAnimation(SLIDE_TIME, {
		target = {currentAlpha = 0},
		easing = "inQuint",
		Think = function(animation, panel)
			panel:SetAlpha(panel.currentAlpha)
		end,
		OnComplete = function(animation, panel)
			if (IsValid(panel)) then
				panel:Remove()
			end
		end
	})
end

vgui.Register("ixAttrLevelUpBar", PANEL, "EditablePanel")

-- ---------------------------------------------------------------------------
-- stack manager: owns the active bars, positions them bottom-right, and slides
-- them up/down as bars are added/removed.
-- ---------------------------------------------------------------------------
local manager = {}
manager.bars = {}

local function GetBaseY()
	return ScrH() - BAR_HEIGHT - 24
end

-- right-align a bar using its actual (possibly widened) width
local function GetBarX(bar)
	return ScrW() - bar:GetWide() - 24
end

-- reposition every bar: index 1 sits at the bottom, higher indices stack up
function manager.Restack(bInstant)
	for i, bar in ipairs(manager.bars) do
		if (IsValid(bar)) then
			local targetY = GetBaseY() - (i - 1) * (BAR_HEIGHT + BAR_SPACING)

			if (bInstant) then
				bar:SetPos(GetBarX(bar), targetY)
			else
				bar:MoveTo(GetBarX(bar), targetY, SLIDE_TIME, 0, 4)
			end
		end
	end
end

function manager.Add(key, level)
	-- drop invalid entries
	for i = #manager.bars, 1, -1 do
		if (!IsValid(manager.bars[i])) then
			table.remove(manager.bars, i)
		end
	end

	local bar = vgui.Create("ixAttrLevelUpBar")
	bar:SetAttribute(key, level)
	bar:SetPos(ScrW() + 40, GetBaseY())
	bar:SetAlpha(255)
	bar.currentAlpha = 255

	-- new bar goes to the bottom of the stack (index 1); shift others up
	table.insert(manager.bars, 1, bar)
	manager.Restack(false)

	-- slide the new bar in from off-screen right
	bar:MoveTo(GetBarX(bar), GetBaseY(), SLIDE_TIME, 0, 4)

	-- when it removes itself, collapse the stack
	local oldRemove = bar.Remove
	bar.Remove = function(self)
		for i, v in ipairs(manager.bars) do
			if (v == self) then
				table.remove(manager.bars, i)
				break
			end
		end

		oldRemove(self)
		manager.Restack(false)
	end
end

-- clean up bars whose panel was removed externally
timer.Create("ixAttrLevelUpCleanup", 1, 0, function()
	local changed = false

	for i = #manager.bars, 1, -1 do
		if (!IsValid(manager.bars[i])) then
			table.remove(manager.bars, i)
			changed = true
		end
	end

	if (changed) then
		manager.Restack(false)
	end
end)

net.Receive("ixAttrLevelUp", function()
	local key = net.ReadString()
	local level = net.ReadUInt(8)

	-- random level-up chime (ambient/levelup/ambient_chimes_1..19.mp3)
	surface.PlaySound("ambient/levelup/ambient_chimes_" .. math.random(1, 19) .. ".mp3")

	manager.Add(key, level)
end)

-- exposed for debugging/testing the notification stack
-- (sh_leveling.lua loads after derma/, so ensure the table exists here)
ix.attrLevel = ix.attrLevel or {}
ix.attrLevel.notifications = manager