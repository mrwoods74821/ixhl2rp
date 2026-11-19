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

local SCREEN_DAMAGE = Material("vectorerror/hud/screendamage.png", "smooth")
local VIGNETTE = Material("vectorerror/hud/vignette.png", "smooth")
local VIGNETTE_MAX_ALPHA = 255 -- permanent overlay; crossfades with screendamage

-- bleeding overlay: visible only while bleeding; starts faint and grows
-- more visible as health drops, using the same health ramp as screendamage
local BLEED_OVERLAY = Material("effects/bleed_overlay", "smooth")
local BLEED_MIN_ALPHA = 40 -- faint tint the moment bleeding starts
local BLEED_MAX_ALPHA = 200 -- near-death intensity

local ICONS = {
	health = Material("vectorerror/hud/health.png", "smooth"),
	stm = Material("vectorerror/hud/stamina.png", "smooth"),
	armor = Material("vectorerror/hud/armor.png", "smooth")
}

-- survival need alerts: small icons that pop in with a brief side-to-side
-- wiggle each time the need crosses a warning threshold (downward). they
-- carry no progress bar; the icon itself is the warning.
local ALERT_ICON_SIZE = 40
local ALERT_WIGGLE_TIME = 0.7 -- seconds the appear-wiggle lasts
local ALERT_WIGGLE_ANGLE = 16 -- peak rotation in degrees
local ALERT_WIGGLE_CYCLES = 3 -- side-to-side swings during the wiggle
local ALERT_DISPLAY_TIME = 5 -- seconds the icon stays visible after a wiggle
local ALERT_GAP = 6 -- spacing between stacked alert icons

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
	self.bleedFraction = 0

	-- survival need alerts (threshold-triggered icons, no progress bar)
	self.alerts = {}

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

	-- bleeding overlay layer: draws on top of the damage overlay, behind
	-- the icons. eased in/out by bleedFraction (set in Think).
	self.bleed = self:Add("DPanel")
	self.bleed:SetSize(ScrW(), ScrH())
	self.bleed:SetPos(0, 0)
	self.bleed.Paint = function(this, width, height)
		local fraction = self.bleedFraction

		if (fraction <= 0) then
			return
		end

		-- faint while healthy, stronger as health drops (same 50->10 HP
		-- ramp as the damage overlay); fraction eases the start/stop
		local client = LocalPlayer()
		local health = client:Health()
		local healthRamp = math.Clamp(
			(DAMAGE_START_HEALTH - health) / (DAMAGE_START_HEALTH - DAMAGE_FULL_HEALTH), 0, 1)
		local alpha = (BLEED_MIN_ALPHA + (BLEED_MAX_ALPHA - BLEED_MIN_ALPHA) * healthRamp) * fraction

		surface.SetDrawColor(255, 255, 255, alpha)
		surface.SetMaterial(BLEED_OVERLAY)
		surface.DrawTexturedRect(0, 0, width, height)
	end

	-- add bars that were registered before manager creation
	for _, v in ipairs(ix.bar.list) do
		v.panel = self:AddBar(v.index, v.color, v.priority)
	end

	-- add survival alerts registered before manager creation (or before a
	-- resolution-change recreation). the global registry persists; panels
	-- are rebuilt fresh on each manager instance.
	if (ix.survival and ix.survival.alerts) then
		for identifier, def in pairs(ix.survival.alerts) do
			self:AddAlert(identifier, def.material, def.thresholds, def.GetValue, def.order, def.persistent)
		end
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

-- register a survival need alert. getValue returns the need fraction
-- (0-1) or false when unavailable. thresholds are descending fractions
-- at which the icon pops in (e.g. {0.6, 0.3, 0.1}). each downward crossing
-- re-triggers the appear-wiggle; the icon stays visible once shown until
-- the need recovers above its highest threshold.
function PANEL:AddAlert(identifier, material, thresholds, getValue, order, persistent)
	self.alerts[identifier] = {
		material = material,
		thresholds = thresholds,
		GetValue = getValue,
		order = order or 0,
		persistent = persistent or false, -- stay visible while triggered (e.g. bleeding)
		lastFraction = nil,
		stage = 0, -- how many thresholds have been crossed (0 = hidden)
		wiggleStart = 0,
		hideAfter = 0, -- CurTime deadline after which the icon hides again
		panel = nil
	}
end

function PANEL:RemoveAlert(identifier)
	local alert = self.alerts[identifier]

	if (alert and IsValid(alert.panel)) then
		alert.panel:Remove()
	end

	self.alerts[identifier] = nil
end

-- dev: force all alert icons visible and replay their appear-wiggle.
-- toggling off returns them to normal threshold-driven behavior.
function PANEL:ForceAlerts(bEnable)
	self.bForceAlerts = bEnable

	if (bEnable) then
		local curTime = CurTime()

		for _, alert in pairs(self.alerts) do
			alert.stage = 0
			alert.wiggleStart = curTime
		end
	end
end

-- process alert thresholds and drive the appear-wiggle. called each think.
function PANEL:UpdateAlerts(bShouldHide)
	local size = ALERT_ICON_SIZE
	local margin = math.Round(ScreenScale(8))
	-- alerts stack below the regular icon column
	local y = margin + self.stackHeight + (self.stackHeight > 0 and ALERT_GAP or 0)
	local curTime = CurTime()

	-- stable order so stacking doesn't jump around (explicit display order)
	local identifiers = {}

	for identifier in pairs(self.alerts) do
		identifiers[#identifiers + 1] = identifier
	end

	table.sort(identifiers, function(a, b)
		return (self.alerts[a].order or 0) < (self.alerts[b].order or 0)
	end)

	for _, identifier in ipairs(identifiers) do
		local alert = self.alerts[identifier]
		local fraction = alert.GetValue()

		-- dev force-show overrides availability/hide so all icons can be
		-- previewed regardless of the actual need values
		local bForce = self.bForceAlerts

		if ((fraction == false or bShouldHide) and !bForce) then
			if (IsValid(alert.panel)) then
				alert.panel:SetVisible(false)
			end

			alert.lastFraction = nil
			alert.stage = 0

			continue
		end

		-- count how many thresholds the current fraction has dropped to/below
		local stage = 0

		if (bForce) then
			-- force: treat as fully depleted so every icon shows
			stage = #alert.thresholds
		else
			for _, threshold in ipairs(alert.thresholds) do
				if (fraction <= threshold) then
					stage = stage + 1
				end
			end
		end

		-- a new downward crossing triggers the wiggle and a fresh display window
		if (stage > alert.stage) then
			alert.wiggleStart = curTime
			alert.hideAfter = curTime + ALERT_WIGGLE_TIME + ALERT_DISPLAY_TIME

			-- play the need's warning sound for yourself (hunger/thirst/fatigue)
			if (!bForce and ix.survival and ix.survival.PlayWarning) then
				ix.survival.PlayWarning(identifier)
			end

			-- log an inner thought for this threshold crossing
			if (!bForce and ix.thoughts and ix.thoughts.OnWarning) then
				ix.thoughts.OnWarning(identifier, stage)
			end
		end

		alert.stage = stage
		alert.lastFraction = fraction

		-- visible only during the wiggle + display window after a crossing;
		-- persistent alerts (bleeding) stay up while triggered; force-show
		-- (dev preview) keeps them up indefinitely
		local bShow = stage > 0 and (bForce or alert.persistent or curTime < alert.hideAfter)

		if (!IsValid(alert.panel)) then
			alert.panel = self:Add("DPanel")
			alert.panel:SetSize(size, size)
			alert.panel:SetPaintBackground(false)
			alert.panel.Paint = function(this, w, h)
				local a = self.alerts[identifier]

				if (!a or !a.material) then
					return
				end

				-- appear-wiggle: damped side-to-side rotation that settles
				local angle = 0
				local elapsed = CurTime() - a.wiggleStart

				if (elapsed >= 0 and elapsed < ALERT_WIGGLE_TIME) then
					local progress = elapsed / ALERT_WIGGLE_TIME
					local decay = 1 - progress
					angle = math.sin(progress * math.pi * 2 * ALERT_WIGGLE_CYCLES)
						* ALERT_WIGGLE_ANGLE * decay
				end

				surface.SetDrawColor(255, 255, 255, 255)
				surface.SetMaterial(a.material)
				-- rotated rect takes the center point and an angle in degrees
				surface.DrawTexturedRectRotated(w / 2, h / 2, w, h, angle)
			end
		end

		alert.panel:SetVisible(bShow)

		if (bShow) then
			alert.panel:SetPos(margin, y)
			y = y + size + ALERT_GAP
		end
	end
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
	self:UpdateAlerts(bShouldHide)

	-- ease the overlay in/out so damage and healing fade smoothly
	self.damageFraction = math.Approach(self.damageFraction, targetDamage, FrameTime() * 0.5)
	self.damage:SetSize(ScrW(), ScrH())

	-- bleeding overlay: ease in while bleeding, ease out when it stops
	local bBleeding = ix.limb and ix.limb.IsBleeding and ix.limb.IsBleeding() and LocalPlayer():Alive()
	self.bleedFraction = math.Approach(self.bleedFraction, bBleeding and 1 or 0, FrameTime() * 0.5)
	self.bleed:SetSize(ScrW(), ScrH())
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
