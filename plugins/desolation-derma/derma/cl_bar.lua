-- bar manager (desolation icon HUD)
-- replaces the stacked top-left bars with glowing icons stacked
-- vertically in the top-left corner: health, stamina, armor (when worn).
-- health/stamina icons pulse slowly when their value is low.
local ICON_SIZE_MIN = 24
local ICON_SIZE_MAX = 56
local LOW_FRACTION = 0.25
local PULSE_PERIOD = 2.4 -- seconds per full pulse cycle
local PULSE_MIN_ALPHA = 60

-- low-health screen damage overlay: fades in as health drops from
-- DAMAGE_START_HEALTH toward DAMAGE_FULL_HEALTH, with a slow subtle pulse
local DAMAGE_START_HEALTH = 50
local DAMAGE_FULL_HEALTH = 10
local DAMAGE_MAX_ALPHA = 210
local DAMAGE_PULSE_PERIOD = 3 -- seconds per full pulse cycle
local DAMAGE_PULSE_DEPTH = 0.55 -- pulse swings alpha down by up to 55%

local SCREEN_DAMAGE = Material("desolation/hud/screendamage.png", "smooth")
local VIGNETTE = Material("desolation/hud/vignette.png", "smooth")
local VIGNETTE_MAX_ALPHA = 255 -- permanent overlay; crossfades with screendamage

local ICONS = {
	health = Material("desolation/hud/health.png", "smooth"),
	stm = Material("desolation/hud/stamina.png", "smooth"),
	armor = Material("desolation/hud/armor.png", "smooth")
}

local PANEL = {}

AccessorFunc(PANEL, "padding", "Padding", FORCE_NUMBER)

function PANEL:Init()
	-- full-screen overlay so icon children stay inside parent bounds;
	-- positions are computed from ScrW/ScrH in Organize every think.
	self:SetSize(ScrW(), ScrH())
	self:SetPos(0, 0)
	self:ParentToHUD()

	self.bars = {}
	self.padding = 8
	self.damageFraction = 0

	-- full-screen overlay layer, created first so it draws behind the icons:
	-- permanent vignette that crossfades out as the damage overlay fades in
	self.damage = self:Add("DPanel")
	self.damage:SetSize(ScrW(), ScrH())
	self.damage:SetPos(0, 0)
	self.damage.Paint = function(this, width, height)
		local fraction = self.damageFraction

		-- vignette is always present at healthy HP, fades out with damage;
		-- black tint: draw color multiplies the texture RGB, alpha preserved
		if (fraction < 1) then
			surface.SetDrawColor(0, 0, 0, VIGNETTE_MAX_ALPHA * (1 - fraction))
			surface.SetMaterial(VIGNETTE)
			surface.DrawTexturedRect(0, 0, width, height)
		end

		if (fraction <= 0) then
			return
		end

		-- very slow, subtle breathing on top of the health-based fade
		local wave = 0.5 + 0.5 * math.sin(RealTime() * (2 * math.pi / DAMAGE_PULSE_PERIOD))
		local alpha = DAMAGE_MAX_ALPHA * fraction * (1 - DAMAGE_PULSE_DEPTH * wave)

		surface.SetDrawColor(255, 255, 255, alpha)
		surface.SetMaterial(SCREEN_DAMAGE)
		surface.DrawTexturedRect(0, 0, width, height)
	end

	-- add bars that were registered before manager creation
	for _, v in ipairs(ix.bar.list) do
		v.panel = self:AddBar(v.index, v.color, v.priority)
	end
end

-- the combine display anchors itself to 4 + ix.gui.bars:GetTall();
-- report the icon stack's height so that panel sits below the icons.
function PANEL:GetTall()
	return self.stackHeight or 0
end

function PANEL:GetAll()
	return self.bars
end

function PANEL:Clear()
	for k, v in ipairs(self.bars) do
		v:Remove()

		table.remove(self.bars, k)
	end
end

function PANEL:AddBar(index, color, priority)
	local panel = self:Add("ixInfoBar")
	panel:SetSize(ICON_SIZE_MIN, ICON_SIZE_MIN)
	panel:SetVisible(false)
	panel:SetID(index)
	panel:SetColor(color)
	panel:SetPriority(priority)

	local info = ix.bar.list[index]
	local identifier = info and info.identifier

	if (identifier and ICONS[identifier]) then
		panel:SetIcon(ICONS[identifier])
		panel.pulse = (identifier == "health" or identifier == "stm")
	end

	self.bars[#self.bars + 1] = panel
	self:Sort()

	return panel
end

function PANEL:RemoveBar(panel)
	local toRemove

	for k, v in ipairs(self.bars) do
		if (v == panel) then
			toRemove = k
			break
		end
	end

	if (toRemove) then
		table.remove(self.bars, toRemove)

		-- Decrease index value for the next bars
		for i = toRemove, #self.bars do
			ix.bar.list[i].index = i
			self.bars[i]:SetID(i)
		end
	end

	panel:Remove()
	self:Sort()
end

-- sort bars by priority
function PANEL:Sort()
	table.sort(self.bars, function(a, b)
		return a:GetPriority() < b:GetPriority()
	end)
end

-- stack visible icons vertically down from the top-left corner
function PANEL:Organize()
	local size = math.Clamp(math.Round(ScreenScale(18)), ICON_SIZE_MIN, ICON_SIZE_MAX)
	local margin = math.Round(ScreenScale(8))
	local y = margin

	for _, v in ipairs(self.bars) do
		if (v:IsVisible()) then
			if (v:GetIcon()) then
				v:SetSize(size, size)
				v:SetPos(margin, y)

				y = y + size + self.padding
			else
				-- third-party bars without an icon: compact fill bar
				v:SetSize(size, BAR_HEIGHT)
				v:SetPos(margin, y)

				y = y + BAR_HEIGHT + self.padding
			end
		end
	end

	self.stackHeight = y - self.padding
end

function PANEL:Think()
	local menu = (IsValid(ix.gui.characterMenu) and not ix.gui.characterMenu:IsClosing()) and ix.gui.characterMenu
		or IsValid(ix.gui.menu) and ix.gui.menu
	local fraction = menu and 1 - menu.currentAlpha / 255 or 1

	self:SetAlpha(255 * fraction)

	-- don't update bars when not visible
	if (fraction == 0) then
		return
	end

	local curTime = CurTime()
	local bShouldHide = hook.Run("ShouldHideBars")
	local bAlwaysShow = ix.option.Get("alwaysShowBars", false)
	local targetDamage = 0

	for _, v in ipairs(self.bars) do
		local info = ix.bar.list[v:GetID()]
		local realValue, barText = info.GetValue()

		-- damage overlay tracks raw health even while bars are hidden
		if (info.identifier == "health" and isnumber(realValue) and LocalPlayer():Alive()) then
			local health = realValue * LocalPlayer():GetMaxHealth()
			targetDamage = math.Clamp(
				(DAMAGE_START_HEALTH - health) / (DAMAGE_START_HEALTH - DAMAGE_FULL_HEALTH), 0, 1)
		end

		if (bShouldHide or realValue == false) then
			v:SetVisible(false)
		elseif (v:GetIcon()) then
			-- health and stamina are always shown; armor only when worn
			local bShow = (info.identifier != "armor") or realValue > 0

			v:SetVisible(bShow)

			if (bShow) then
				v:SetValue(realValue)
			end
		else
			-- legacy lifetime behavior for bars without an icon
			if (v:GetDelta() != realValue) then
				v:SetLifetime(curTime + 5)
			end

			if (v:GetLifetime() < curTime and not info.visible and not bAlwaysShow and not hook.Run("ShouldBarDraw", info)) then
				v:SetVisible(false)
			else
				v:SetVisible(true)
				v:SetValue(realValue)
				v:SetText(isstring(barText) and barText or "")
			end
		end
	end

	self:Organize()

	-- ease the overlay in/out so damage and healing fade smoothly
	self.damageFraction = math.Approach(self.damageFraction, targetDamage, FrameTime() * 0.5)
	self.damage:SetSize(ScrW(), ScrH())
end

function PANEL:OnRemove()
	self:Clear()
end

vgui.Register("ixInfoBarManager", PANEL, "Panel")

PANEL = {}

AccessorFunc(PANEL, "index", "ID", FORCE_NUMBER)
AccessorFunc(PANEL, "color", "Color")
AccessorFunc(PANEL, "priority", "Priority", FORCE_NUMBER)
AccessorFunc(PANEL, "value", "Value", FORCE_NUMBER)
AccessorFunc(PANEL, "delta", "Delta", FORCE_NUMBER)
AccessorFunc(PANEL, "lifetime", "Lifetime", FORCE_NUMBER)
AccessorFunc(PANEL, "icon", "Icon")

function PANEL:Init()
	self.value = 0
	self.delta = 0
	self.lifetime = 0
	self.text = ""
	self.pulse = false
end

function PANEL:SetText(text)
	self.text = text
end

function PANEL:Think()
	self.delta = math.Approach(self.delta, self.value, FrameTime())
end

function PANEL:Paint(width, height)
	local material = self.icon

	if (not material) then
		-- fallback for third-party bars: dark backing + colored fill
		surface.SetDrawColor(0, 0, 0, 120)
		surface.DrawRect(0, 0, width, height)

		local color = self.color or color_white
		surface.SetDrawColor(color.r, color.g, color.b, 200)
		surface.DrawRect(0, 0, width * math.Clamp(self.delta, 0, 1), height)

		return
	end

	local alpha = 255

	if (self.pulse and self.delta <= LOW_FRACTION) then
		-- slow breathing pulse between PULSE_MIN_ALPHA and 255
		local wave = 0.5 + 0.5 * math.sin(RealTime() * (2 * math.pi / PULSE_PERIOD))
		alpha = PULSE_MIN_ALPHA + (255 - PULSE_MIN_ALPHA) * wave
	end

	surface.SetDrawColor(255, 255, 255, alpha)
	surface.SetMaterial(material)
	surface.DrawTexturedRect(0, 0, width, height)
end

vgui.Register("ixInfoBar", PANEL, "Panel")

if (IsValid(ix.gui.bars)) then
	ix.gui.bars:Remove()
	ix.gui.bars = vgui.Create("ixInfoBarManager")
end
