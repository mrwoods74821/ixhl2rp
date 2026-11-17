
local gradient = surface.GetTextureID("vgui/gradient-d")
-- hl2rp theme gradient (black, alpha fades toward the bottom; verified identical
-- to clockwork hl2rp's hl2rp2/gradient.png)
local themeGradient = Material("desolation/gui/gradient.png", "smooth")
local audioFadeInTime = 2
local animationTime = 0.5
local matrixZScale = Vector(1, 1, 0.0001)

-- character menu panel
DEFINE_BASECLASS("ixSubpanelParent")
local PANEL = {}

function PANEL:Init()
	self:SetSize(self:GetParent():GetSize())
	self:SetPos(0, 0)

	self.childPanels = {}
	self.subpanels = {}
	self.activeSubpanel = ""

	self.currentDimAmount = 0
	self.currentY = 0
	self.currentScale = 1
	self.currentAlpha = 255
	self.targetDimAmount = 255
	self.targetScale = 0.9
end

function PANEL:Dim(length, callback)
	length = length or animationTime
	self.currentDimAmount = 0

	self:CreateAnimation(length, {
		target = {
			currentDimAmount = self.targetDimAmount,
			currentScale = self.targetScale
		},
		easing = "outCubic",
		OnComplete = callback
	})

	self:OnDim()
end

function PANEL:Undim(length, callback)
	length = length or animationTime
	self.currentDimAmount = self.targetDimAmount

	self:CreateAnimation(length, {
		target = {
			currentDimAmount = 0,
			currentScale = 1
		},
		easing = "outCubic",
		OnComplete = callback
	})

	self:OnUndim()
end

function PANEL:OnDim()
end

function PANEL:OnUndim()
end

function PANEL:Paint(width, height)
	local amount = self.currentDimAmount
	local bShouldScale = self.currentScale != 1
	local matrix

	-- draw child panels with scaling if needed
	if (bShouldScale) then
		matrix = Matrix()
		matrix:Scale(matrixZScale * self.currentScale)
		matrix:Translate(Vector(
			ScrW() * 0.5 - (ScrW() * self.currentScale * 0.5),
			ScrH() * 0.5 - (ScrH() * self.currentScale * 0.5),
			1
		))

		cam.PushModelMatrix(matrix)
		self.currentMatrix = matrix
	end

	BaseClass.Paint(self, width, height)

	if (bShouldScale) then
		cam.PopModelMatrix()
		self.currentMatrix = nil
	end

	if (amount > 0) then
		local color = Color(0, 0, 0, amount)

		surface.SetDrawColor(color)
		surface.DrawRect(0, 0, width, height)
	end
end

vgui.Register("ixCharMenuPanel", PANEL, "ixSubpanelParent")

-- character menu main button list (vertical; used by faction/character lists)
PANEL = {}

function PANEL:Init()
	local parent = self:GetParent()
	self:SetSize(parent:GetWide() * 0.25, parent:GetTall())

	self:GetVBar():SetWide(0)
	self:GetVBar():SetVisible(false)
end

function PANEL:Add(name)
	local panel = vgui.Create(name, self)
	panel:Dock(TOP)

	return panel
end

function PANEL:SizeToContents()
	self:GetCanvas():InvalidateLayout(true)

	-- if the canvas has extra space, forcefully dock to the bottom so it doesn't anchor to the top
	if (self:GetTall() > self:GetCanvas():GetTall()) then
		self:GetCanvas():Dock(BOTTOM)
	else
		self:GetCanvas():Dock(NODOCK)
	end
end

vgui.Register("ixCharMenuButtonList", PANEL, "DScrollPanel")

-- main character menu panel
-- Clockwork-style main menu: full-width gradient bar across the top with
-- NEW at 25% width, LEAVE/RETURN centered, LOAD at 75% width; schema
-- title/description/author centered at 40% height with no background band.
PANEL = {}

AccessorFunc(PANEL, "bUsingCharacter", "UsingCharacter", FORCE_BOOL)

-- clockwork hl2rp theme (schema/cl_theme.lua), integrated directly:
-- "Mailart Rubberstamp" weight 600 everywhere, ScreenScale sizes;
-- information/target_id ambers and white foreground from that theme.
local CW_FONT = "Mailart Rubberstamp"
local CW_FOREGROUND = Color(255, 255, 255)
local CW_INFORMATION = Color(255, 228, 54)
local CW_TARGETID = Color(241, 208, 94)
local CW_DISABLED = Color(205, 205, 205)
local CW_SHADOW = Color(0, 0, 0, 150)

-- theme fonts: huge=56 (title), small=20 (buttons/subtitle), tiny=10
surface.CreateFont("ixDesolationMenuHuge", {
	font = CW_FONT, size = ScreenScale(56), weight = 600, antialias = true, extended = true
})
surface.CreateFont("ixDesolationMenuSmall", {
	font = CW_FONT, size = ScreenScale(20), weight = 600, antialias = true, extended = true
})
surface.CreateFont("ixDesolationMenuSub", {
	font = CW_FONT, size = ScreenScale(13), weight = 600, antialias = true, extended = true
})
surface.CreateFont("ixDesolationMenuTiny", {
	font = CW_FONT, size = ScreenScale(10), weight = 600, antialias = true, extended = true
})

-- recreate on resolution change (clockwork re-runs CreateFonts the same way)
hook.Add("ScreenResolutionChanged", "ixDesolationMenuFonts", function()
	surface.CreateFont("ixDesolationMenuHuge", {
		font = CW_FONT, size = ScreenScale(56), weight = 600, antialias = true, extended = true
	})
	surface.CreateFont("ixDesolationMenuSmall", {
		font = CW_FONT, size = ScreenScale(20), weight = 600, antialias = true, extended = true
	})
	surface.CreateFont("ixDesolationMenuSub", {
		font = CW_FONT, size = ScreenScale(13), weight = 600, antialias = true, extended = true
	})
	surface.CreateFont("ixDesolationMenuTiny", {
		font = CW_FONT, size = ScreenScale(10), weight = 600, antialias = true, extended = true
	})

	if (IsValid(ix.gui.characterMenu) and IsValid(ix.gui.characterMenu.mainPanel)) then
		ix.gui.characterMenu.mainPanel:InvalidateLayout(true)
	end
end)

-- clockwork-style label button: plain text, amber on hover, grey disabled
local function StyleLabelButton(button, font)
	button:SetFont(font)
	button:SetTextColor(color_white)
	button:SetExpensiveShadow(1, CW_SHADOW)
	button:SetMouseInputEnabled(true)

	button.OnCursorEntered = function(this)
		if (not this:GetDisabled()) then
			this:SetTextColor(CW_INFORMATION)
			LocalPlayer():EmitSound("Helix.Rollover")
		end
	end

	button.OnCursorExited = function(this)
		this:SetTextColor(this:GetDisabled() and CW_DISABLED or color_white)
	end

	button.OnMousePressed = function(this, code)
		if (this:GetDisabled()) then
			return
		end

		this:SetTextColor(CW_INFORMATION)
		LocalPlayer():EmitSound("Helix.Press")

		if (code == MOUSE_LEFT and this.DoClick) then
			this:DoClick(this)
		end
	end

	button.OnMouseReleased = function(this)
		this:SetTextColor(this:GetDisabled() and CW_DISABLED or color_white)
	end

	local baseSetDisabled = button.SetDisabled
	button.SetDisabled = function(this, bValue)
		baseSetDisabled(this, bValue)
		this:SetTextColor(bValue and CW_DISABLED or color_white)
	end
end

function PANEL:Init()
	local parent = self:GetParent()
	local scrW, scrH = ScrW(), ScrH()
	local bHasCharacter = #ix.characters > 0

	self.bUsingCharacter = LocalPlayer().GetCharacter and LocalPlayer():GetCharacter()

	local infoLabel = self:Add("DLabel")
	infoLabel:SetTextColor(Color(255, 255, 255, 25))
	infoLabel:SetFont("ixMenuMiniFont")
	infoLabel:SetText(L("helix") .. " " .. GAMEMODE.Version)
	infoLabel:SizeToContents()
	infoLabel:SetPos(scrW - infoLabel:GetWide() - 4, scrH - infoLabel:GetTall() - 4)

	-- coverart: right-anchored image that slides in from the right and fades,
	-- drawn behind the title (added first so it paints beneath the labels)
	self.coverArt = self:Add("DImage")
	local coverMat = Material("desolation/gui/coverart.png", "smooth")
	self.coverArt:SetMaterial(coverMat)

	local coverW = math.floor(scrW * 0.65)
	local coverH = math.floor(coverW * coverMat:Height() / coverMat:Width())
	self.coverArt:SetSize(coverW, coverH)
	self.coverArt.coverW = coverW
	self.coverArt.coverH = coverH
	self.coverArt:SetPos(scrW, scrH * 0.5 - coverH * 0.5)
	self.coverArt:SetAlpha(0)

	-- title block: white "Desolation." title, yellow subtitle, author credit
	self.titleLabel = self:Add("DLabel")
	self.titleLabel:SetFont("ixDesolationMenuHuge")
	self.titleLabel:SetTextColor(color_white)
	self.titleLabel:SetExpensiveShadow(1, CW_SHADOW)
	self.titleLabel:SetText("Desolation.")
	self.titleLabel:SizeToContents()

	self.subLabel = self:Add("DLabel")
	self.subLabel:SetFont("ixDesolationMenuSub")
	self.subLabel:SetTextColor(CW_INFORMATION)
	self.subLabel:SetExpensiveShadow(1, CW_SHADOW)
	self.subLabel:SetText("Dark Half-Life 2 Roleplay")
	self.subLabel:SizeToContents()

	-- intro fraction: drives ONLY the title card + cover art slide/fade.
	-- starts at 0 (hidden); the container animates it to 1 after load. the
	-- rest of the menu UI is independent and appears immediately.
	self.introFraction = 0

	-- top bar buttons (clockwork: NEW left-quarter, LEAVE center, LOAD right-quarter)
	self.createButton = self:Add("DButton")
	self.createButton:SetPaintBackground(false)
	self.createButton:SetText("")
	StyleLabelButton(self.createButton, "ixDesolationMenuSmall")
	self.createButton:SetText("NEW")
	self.createButton:SizeToContents()
	self.createButton.DoClick = function()
		local maximum = hook.Run("GetMaxPlayerCharacter", LocalPlayer()) or ix.config.Get("maxCharacters", 5)
		-- don't allow creation if we've hit the character limit
		if (#ix.characters >= maximum) then
			self:GetParent():ShowNotice(3, L("maxCharacters"))
			return
		end

		self:Dim()
		parent.newCharacterPanel:SlideUp()
	end

	self.loadButton = self:Add("DButton")
	self.loadButton:SetPaintBackground(false)
	StyleLabelButton(self.loadButton, "ixDesolationMenuSmall")
	self.loadButton:SetText("LOAD")
	self.loadButton:SizeToContents()
	self.loadButton.DoClick = function()
		self:Dim()
		parent.loadCharacterPanel:SlideUp()
	end

	if (!bHasCharacter) then
		self.loadButton:SetDisabled(true)
	end

	self.returnButton = self:Add("DButton")
	self.returnButton:SetPaintBackground(false)
	StyleLabelButton(self.returnButton, "ixDesolationMenuSmall")
	self:UpdateReturnButton()
	self.returnButton.DoClick = function()
		if (self.bUsingCharacter) then
			parent:Close()
		else
			RunConsoleCommand("disconnect")
		end
	end

	-- navigation (PREVIOUS / CANCEL / NEXT) now lives on the creation/load
	-- panels themselves as direct children, matching Clockwork's container.

	self:ResetTextAndPositions()
end

-- clockwork ResetTextAndPositions: fixed fractional anchors
function PANEL:ResetTextAndPositions()
	local scrW, scrH = ScrW(), ScrH()
	local centerX = scrW * 0.5

	if (self.logoMaterial) then
		self.logoImage:SetPos(centerX - self.logoImage:GetWide() * 0.5, scrH * 0.4 - self.logoImage:GetTall() * 0.5)
		self.subLabel:SetPos(centerX - self.subLabel:GetWide() * 0.5,
			self.logoImage.y + self.logoImage:GetTall() + 8)
	else
		self.titleLabel:SetPos(centerX - self.titleLabel:GetWide() * 0.5, scrH * 0.4)

		-- subtitle right-aligned to the title's right edge, tucked close
		local titleRight = self.titleLabel.x + self.titleLabel:GetWide()
		self.subLabel:SetPos(titleRight - self.subLabel:GetWide(),
			self.titleLabel.y + self.titleLabel:GetTall() - ix.cw.S(10))
	end

	-- NEW anchored at quarter width, LOAD at three-quarter width (left edges,
	-- as clockwork does), LEAVE/RETURN centered between them
	self.createButton:SetPos(scrW * 0.25, ix.cw.S(16))
	self.loadButton:SetPos(scrW * 0.75, ix.cw.S(16))
	self.returnButton:SetPos(centerX - self.returnButton:GetWide() * 0.5, ix.cw.S(16))

	-- bar height derives from the buttons: y * 2 + button height
	self.barHeight = ix.cw.S(16) * 2 + self.createButton:GetTall()
end

function PANEL:UpdateReturnButton(bValue)
	if (bValue != nil) then
		self.bUsingCharacter = bValue
	end

	-- clockwork labels: CANCEL when returning to a character, LEAVE otherwise
	self.returnButton:SetText(self.bUsingCharacter and "CANCEL" or "LEAVE")
	self.returnButton:SizeToContents()

	if (self.barHeight) then
		self.returnButton:SetPos(ScrW() * 0.5 - self.returnButton:GetWide() * 0.5, ix.cw.S(16))
	end
end

-- clockwork top bar: black gradient box + grey underline, full screen width.
-- drawn in Paint (before children) so the buttons stay visible on top;
-- fades with the undim animation so it appears in sync with the buttons.
function PANEL:Paint(width, height)
	BaseClass.Paint(self, width, height)

	local amount = self.currentDimAmount or 0

	if (amount >= 255) then
		return
	end

	local fade = 1 - amount / 255
	local barHeight = self.barHeight or ix.cw.S(64)

	-- DrawSimpleGradientBox with the hl2rp theme gradient: flat black at
	-- 75% alpha, then hl2rp2/gradient.png stretched over the bar
	surface.SetDrawColor(0, 0, 0, 75 * fade)
	surface.DrawRect(0, 0, width, barHeight)

	surface.SetDrawColor(255, 255, 255, 100 * fade)
	surface.SetMaterial(themeGradient)
	surface.DrawTexturedRect(0, 0, width, barHeight)

	-- hl2rp theme foreground is white (alpha 125); underline drawn at 200
	surface.SetDrawColor(CW_FOREGROUND.r, CW_FOREGROUND.g, CW_FOREGROUND.b, 200 * fade)
	surface.DrawRect(0, barHeight, width, 1)
end

function PANEL:OnDim()
	-- disable input on this panel since it will still be in the background while invisible - prone to stray clicks if the
	-- panels overtop slide out of the way
	self:SetMouseInputEnabled(false)
	self:SetKeyboardInputEnabled(false)

	-- clockwork hides the main menu entirely while a creation/load panel is
	-- open: no top bar buttons, no title card, no stray clicks
	self.createButton:SetVisible(false)
	self.loadButton:SetVisible(false)
	self.returnButton:SetVisible(false)

	if (IsValid(self.logoImage)) then self.logoImage:SetVisible(false) end
	if (IsValid(self.titleLabel)) then self.titleLabel:SetVisible(false) end
	self.subLabel:SetVisible(false)
end

function PANEL:OnUndim()
	self:SetMouseInputEnabled(true)
	self:SetKeyboardInputEnabled(true)

	self.createButton:SetVisible(true)
	self.loadButton:SetVisible(true)
	self.returnButton:SetVisible(true)

	if (IsValid(self.logoImage)) then self.logoImage:SetVisible(true) end
	if (IsValid(self.titleLabel)) then self.titleLabel:SetVisible(true) end
	self.subLabel:SetVisible(true)

	-- we may have just deleted a character so update the status of the return button
	self.bUsingCharacter = LocalPlayer().GetCharacter and LocalPlayer():GetCharacter()
	self:UpdateReturnButton()
end

function PANEL:OnClose()
	for _, v in pairs(self:GetChildren()) do
		if (IsValid(v)) then
			v:SetVisible(false)
		end
	end
end

function PANEL:PerformLayout(width, height)
	-- clockwork anchors everything from screen fractions; reapply on resize
	self:ResetTextAndPositions()
end

-- buttons/top bar follow the dim curve (visible immediately on open, fade
-- out when a creation/load panel dims the menu). the title card + cover art
-- additionally follow introFraction so they slide/fade in after load.
function PANEL:Think()
	local alpha = 255 - (self.currentDimAmount or 0)

	self.createButton:SetAlpha(alpha)
	self.loadButton:SetAlpha(alpha)
	self.returnButton:SetAlpha(alpha)

	-- title card + cover art: intro fraction gates their entrance, dim
	-- still hides them while a subpanel is open
	local intro = self.introFraction or 0
	local cardAlpha = alpha * intro

	if (IsValid(self.logoImage)) then self.logoImage:SetAlpha(cardAlpha) end
	if (IsValid(self.titleLabel)) then self.titleLabel:SetAlpha(cardAlpha) end
	self.subLabel:SetAlpha(cardAlpha)

	-- coverart slides in from the right and fades on the intro curve:
	-- fraction 1 = centered on screen, 0 = fully offscreen right
	if (IsValid(self.coverArt)) then
		local scrW, scrH = ScrW(), ScrH()
		local coverW = self.coverArt.coverW or self.coverArt:GetWide()
		local coverH = self.coverArt.coverH or self.coverArt:GetTall()
		local restX = scrW * 0.5 - coverW * 0.5
		local y = scrH * 0.5 - coverH * 0.5

		self.coverArt:SetPos(restX + (scrW - restX) * (1 - intro), y)
		self.coverArt:SetAlpha(cardAlpha)
	end
end

vgui.Register("ixCharMenuMain", PANEL, "ixCharMenuPanel")

-- container panel
PANEL = {}

function PANEL:Init()
	if (IsValid(ix.gui.loading)) then
		ix.gui.loading:Remove()
	end

	if (IsValid(ix.gui.characterMenu)) then
		if (IsValid(ix.gui.characterMenu.channel)) then
			ix.gui.characterMenu.channel:Stop()
		end

		ix.gui.characterMenu:Remove()
	end

	self:SetSize(ScrW(), ScrH())
	self:SetPos(0, 0)

	-- main menu panel
	self.mainPanel = self:Add("ixCharMenuMain")

	-- intro: the menu UI (buttons, top bar) appears immediately. only the
	-- title card + cover art wait a beat after loading in, then slide/fade
	-- in via introFraction on the main panel.
	self.mainPanel.introFraction = 0

	timer.Create("ixDesolationMenuIntro", 1.5, 1, function()
		if (IsValid(self) and IsValid(self.mainPanel)) then
			self.mainPanel:CreateAnimation(animationTime, {
				target = {introFraction = 1},
				easing = "outCubic"
			})
		end
	end)

	-- new character panel
	self.newCharacterPanel = self:Add("ixCharMenuNew")
	self.newCharacterPanel:SlideDown(0)

	-- load character panel
	self.loadCharacterPanel = self:Add("ixCharMenuLoad")
	self.loadCharacterPanel:SlideDown(0)

	-- notice bar
	self.notice = self:Add("ixNoticeBar")

	-- finalization
	self:MakePopup()
	self.currentAlpha = 255
	self.volume = 0

	ix.gui.characterMenu = self

	if (!IsValid(ix.gui.intro)) then
		self:PlayMusic()
	end

	hook.Run("OnCharacterMenuCreated", self)
end

function PANEL:PlayMusic()
	local path = "sound/" .. ix.config.Get("music")
	local url = path:match("http[s]?://.+")
	local play = url and sound.PlayURL or sound.PlayFile
	path = url and url or path

	play(path, "noplay noblock", function(channel, error, message)
		if (!IsValid(self) or !IsValid(channel)) then
			return
		end

		channel:SetVolume(self.volume or 0)
		channel:EnableLooping(true)
		channel:Play()

		self.channel = channel

		self:CreateAnimation(audioFadeInTime, {
			index = 10,
			target = {volume = 1},

			Think = function(animation, panel)
				if (IsValid(panel.channel)) then
					panel.channel:SetVolume(self.volume * 0.5)
				end
			end
		})
	end)
end

function PANEL:ShowNotice(type, text)
	self.notice:SetType(type)
	self.notice:SetText(text)
	self.notice:Show()
end

function PANEL:HideNotice()
	if (IsValid(self.notice) and !self.notice:GetHidden()) then
		self.notice:Slide("up", 0.5, true)
	end
end

function PANEL:OnCharacterDeleted(character)
	if (#ix.characters == 0) then
		self.mainPanel.loadButton:SetDisabled(true)
		self.mainPanel:Undim() -- undim since the load panel will slide down
	else
		self.mainPanel.loadButton:SetDisabled(false)
	end

	self.loadCharacterPanel:OnCharacterDeleted(character)
end

function PANEL:OnCharacterLoadFailed(error)
	self.loadCharacterPanel:SetMouseInputEnabled(true)
	self.loadCharacterPanel:SlideUp()
	self:ShowNotice(3, error)
end

function PANEL:IsClosing()
	return self.bClosing
end

function PANEL:Close(bFromMenu)
	self.bClosing = true
	self.bFromMenu = bFromMenu

	local fadeOutTime = animationTime * 8

	self:CreateAnimation(fadeOutTime, {
		index = 1,
		target = {currentAlpha = 0},

		Think = function(animation, panel)
			panel:SetAlpha(panel.currentAlpha)
		end,

		OnComplete = function(animation, panel)
			panel:Remove()
		end
	})

	self:CreateAnimation(fadeOutTime - 0.1, {
		index = 10,
		target = {volume = 0},

		Think = function(animation, panel)
			if (IsValid(panel.channel)) then
				panel.channel:SetVolume(self.volume * 0.5)
			end
		end,

		OnComplete = function(animation, panel)
			if (IsValid(panel.channel)) then
				panel.channel:Stop()
				panel.channel = nil
			end
		end
	})

	-- hide children if we're already dimmed
	if (bFromMenu) then
		for _, v in pairs(self:GetChildren()) do
			if (IsValid(v)) then
				v:SetVisible(false)
			end
		end
	else
		-- fade out the main panel quicker because it significantly blocks the screen
		self.mainPanel.currentAlpha = 255

		self.mainPanel:CreateAnimation(animationTime * 2, {
			target = {currentAlpha = 0},
			easing = "outQuint",

			Think = function(animation, panel)
				panel:SetAlpha(panel.currentAlpha)
			end,

			OnComplete = function(animation, panel)
				panel:SetVisible(false)
			end
		})
	end

	-- relinquish mouse control
	self:SetMouseInputEnabled(false)
	self:SetKeyboardInputEnabled(false)
	gui.EnableScreenClicker(false)
end

function PANEL:Paint(width, height)
	surface.SetTexture(gradient)
	surface.SetDrawColor(0, 0, 0, 255)
	surface.DrawTexturedRect(0, 0, width, height)

	if (!ix.option.Get("cheapBlur", false)) then
		surface.SetDrawColor(0, 0, 0, 150)
		surface.DrawTexturedRect(0, 0, width, height)
		ix.util.DrawBlur(self, Lerp(((self.currentAlpha or 255) - 200) / 255, 0, 10))
	end
end

function PANEL:PaintOver(width, height)
	if (self.bClosing and self.bFromMenu) then
		surface.SetDrawColor(color_black)
		surface.DrawRect(0, 0, width, height)
	end
end

function PANEL:OnRemove()
	if (IsValid(self.channel)) then
		self.channel:Stop()
		self.channel = nil
	end
end

-- live resolution change: re-fit the full-screen panels and re-run layout so
-- the fraction anchors and scaled sizes update without reopening the menu.
-- registered after the font hooks above, so the recreated fonts are ready.
hook.Add("ScreenResolutionChanged", "ixDesolationMenuResize", function()
	local menu = ix.gui.characterMenu

	if (!IsValid(menu)) then
		return
	end

	menu:SetSize(ScrW(), ScrH())
	menu:SetPos(0, 0)

	for _, name in ipairs({"mainPanel", "newCharacterPanel", "loadCharacterPanel"}) do
		local panel = menu[name]

		if (IsValid(panel)) then
			panel:SetSize(ScrW(), ScrH())
			panel:SetPos(0, 0)
			panel:InvalidateLayout(true)
		end
	end

	menu:InvalidateLayout(true)
end)

vgui.Register("ixCharMenu", PANEL, "EditablePanel")

if (IsValid(ix.gui.characterMenu)) then
	ix.gui.characterMenu:Remove()

	--TODO: REMOVE ME
	ix.gui.characterMenu = vgui.Create("ixCharMenu")
end
