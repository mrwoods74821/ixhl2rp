--[[
	Clockwork character menu replicated inside the schema's helix derma file.
	Design: Clockwork cl_character.lua/cwLabelButton/cl_theme look (CloudSixteen).
	Mechanics: helix data (ix.characters, ix.char.loaded, ix.faction, ix.config,
	ix.option), helix net messages, helix subpanel/slide/dim system.
	Fonts: schema content/resource/fonts. Images: content/materials/desolation.
]]

--
-- fonts (clockwork cl_theme sizes, schema's bundled font files)
--
surface.CreateFont("cwMenuTextHuge", {font = "goldenageregular", size = ScreenScale(30), weight = 700})
surface.CreateFont("cwMenuTextBig", {font = "vacersansregularpersonal", size = ScreenScale(18), weight = 700})
surface.CreateFont("cwMenuTextSmall", {font = "vacersansregularpersonal", size = ScreenScale(10), weight = 700})
surface.CreateFont("cwMenuTextTiny", {font = "vacersansregularpersonal", size = ScreenScale(7), weight = 700})
surface.CreateFont("cwMainText", {font = "vacersansregularpersonal", size = ScreenScale(7), weight = 700})
surface.CreateFont("cwInfoTextFont", {font = "accid___", size = ScreenScale(6), weight = 700})
surface.CreateFont("cwTooltip", {font = "vacersansregularpersonal", size = ScreenScale(5), weight = 700})
surface.CreateFont("cwMonoText", {font = "monofonto", size = ScreenScale(6), weight = 700})
surface.CreateFont("cwStampText", {font = "mailartrubberstamp", size = ScreenScale(5.5), weight = 700})

--
-- clockwork theme colors (framework cl_theme/sh_option defaults, verbatim)
--
local COLOR_BACKGROUND = Color(0, 0, 0, 125)
local COLOR_FOREGROUND = Color(50, 50, 50, 125)
local COLOR_TARGETID = Color(50, 75, 100, 255)
local COLOR_WHITE = Color(255, 255, 255, 255)

local GRADIENT_TEXTURE = surface.GetTextureID("gui/gradient_up")

-- clockwork option sounds are GMod stock ui sounds (cl_theme, verbatim paths)
local SOUND_ROLLOVER = "ui/buttonrollover.wav"
local SOUND_CLICK_RELEASE = "ui/buttonclickrelease.wav"

-- schema faction icons (content/materials/desolation/factions)
local FACTION_ICONS = {
	citizen = "desolation/factions/citizen.png",
	metropolice = "desolation/factions/mpf.png",
	ota = "desolation/factions/ota.png",
	administrator = "desolation/factions/admin.png",
	scanner = "desolation/factions/scanner.png",
	vortigaunt = "desolation/factions/vortigaunt.png"
}

local animationTime = 0.5
local audioFadeInTime = 2

--
-- cwLabelButton replica ÃÂÃÂ¢ÃÂÃÂÃÂÃÂ text button, darkens on hover, ui sounds (clockwork look)
--
local LABELBTN = {}

function LABELBTN:Init()
	self.bDisabled = false
	self.bHovered = false
	self.bDepressed = false

	self:SetTextColor(COLOR_WHITE)
	self:SetPaintBackground(false)
	self:SetMouseInputEnabled(true)
	self:SetContentAlignment(5)
end

function LABELBTN:SetTextInset(...)
	if (LABELBTN.__base and LABELBTN.__base.SetTextInset) then
		LABELBTN.__base.SetTextInset(self, ...)
	end
end

function LABELBTN:SetDisabled(bValue)
	self.bDisabled = bValue
	self:SetMouseInputEnabled(!bValue)
	self:InvalidateLayout(true)
end

function LABELBTN:GetDisabled()
	return self.bDisabled
end

function LABELBTN:OnCursorEntered()
	if (!self.bDisabled) then
		self.bHovered = true
		self:SetTextColor(COLOR_TARGETID)
		surface.PlaySound(SOUND_ROLLOVER)
	end
end

function LABELBTN:OnCursorExited()
	self.bHovered = false
	self:SetTextColor(self.bDisabled and COLOR_FOREGROUND or COLOR_WHITE)
	self:SetTextColor(self.bDisabled and Color(205, 205, 205, 255) or COLOR_WHITE)
end

function LABELBTN:OnMousePressed(code)
	if (code == MOUSE_LEFT and !self.bDisabled) then
		self.bDepressed = true
		self:MouseCapture(true)
	end
end

function LABELBTN:OnMouseReleased(code)
	self:MouseCapture(false)

	if (!self.bDepressed) then return end
	self.bDepressed = false

	if (!self.bHovered or code != MOUSE_LEFT or self.bDisabled) then return end

	self:SetTextColor(COLOR_WHITE)

	if (self.DoClick) then
		self.DoClick(self)
	end

	surface.PlaySound(SOUND_CLICK_RELEASE)
end

vgui.Register("cwLabelButton", LABELBTN, "DButton")

--
-- helix subpanel base (slide/dim machinery ÃÂÃÂ¢ÃÂÃÂÃÂÃÂ framework contract)
--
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
		target = {currentDimAmount = self.targetDimAmount, currentScale = self.targetScale},
		easing = "outCubic",
		OnComplete = callback
	})

	self:OnDim()
end

function PANEL:Undim(length, callback)
	length = length or animationTime
	self.currentDimAmount = self.targetDimAmount

	self:CreateAnimation(length, {
		target = {currentDimAmount = 0, currentScale = 1},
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
	BaseClass.Paint(self, width, height)

	if (self.currentDimAmount > 0) then
		surface.SetDrawColor(0, 0, 0, self.currentDimAmount)
		surface.DrawRect(0, 0, width, height)
	end
end

vgui.Register("ixCharMenuPanel", PANEL, "ixSubpanelParent")

--
-- main menu ÃÂÃÂ¢ÃÂÃÂÃÂÃÂ clockwork layout: top bar buttons, centered title, bottom nav
--
PANEL = {}

function PANEL:Init()
	BaseClass.Init(self)

	local scrW, scrH = ScrW(), ScrH()

	self:SetSize(scrW, scrH)
	self:SetPos(0, 0)

	-- top bar buttons (clockwork positions)
	self.createButton = self:Add("cwLabelButton")
	self.createButton:SetFont("cwMenuTextSmall")
	self.createButton:SetText(string.upper(L("create")))
	self.createButton:SizeToContents()
	self.createButton:SetPos(scrW * 0.25, 16)
	self.createButton.DoClick = function()
		local maximum = hook.Run("GetMaxPlayerCharacter", LocalPlayer()) or ix.config.Get("maxCharacters", 5)

		if (#ix.characters >= maximum) then
			self:GetParent():ShowNotice(3, L("maxCharacters"))
			return
		end

		self:Dim()
		self:GetParent().newCharacterPanel:StartWizard()
	end

	self.loadButton = self:Add("cwLabelButton")
	self.loadButton:SetFont("cwMenuTextSmall")
	self.loadButton:SetText(string.upper(L("load")))
	self.loadButton:SizeToContents()
	self.loadButton:SetPos(scrW * 0.75 - self.loadButton:GetWide(), 16)
	self.loadButton.DoClick = function()
		self:Dim()
		self:GetParent().loadCharacterPanel:OpenList()
	end
	self.loadButton:SetDisabled(#ix.characters <= 0)

	self.leaveButton = self:Add("cwLabelButton")
	self.leaveButton:SetFont("cwMenuTextSmall")
	self.leaveButton:SetText(string.upper(L("leave")))
	self.leaveButton:SizeToContents()
	self.leaveButton:SetPos((scrW * 0.5) - (self.leaveButton:GetWide() * 0.5), 16)
	self.leaveButton.DoClick = function()
		if (LocalPlayer():GetCharacter()) then
			self:GetParent():Close()
		else
			RunConsoleCommand("disconnect")
		end
	end

	-- community button (helix config-driven; schema tab icon from
	-- content/materials/desolation/tab)
	self.communityButton = self:Add("cwLabelButton")
	self.communityButton:SetFont("cwMenuTextSmall")

	local communityIcon = self.communityButton:Add("DImage")
	communityIcon:SetMaterial(Material("desolation/tab/community.png"))
	communityIcon:SetSize(16, 16)

	self.communityButton:SetText("community")
	self.communityButton:SizeToContents()
	self.communityButton:SetSize(self.communityButton:GetWide() + 52, self.communityButton:GetTall() + 8)
	self.communityButton:SetPos(scrW * 0.625 - self.communityButton:GetWide() * 0.5, 16)

	communityIcon:SetPos(6, (self.communityButton:GetTall() - 16) * 0.5)

	self.communityButton.DoClick = function()
		local url = ix.config.Get("communityURL", "")

		if (url != "") then
			surface.PlaySound("ui/buttonclickrelease.wav")
			gui.OpenURL(url)
		end
	end

	if (ix.config.Get("communityURL", "") == "") then
		self.communityButton:SetDisabled(true)
	end

	-- title centered mid-screen, clockwork style
	self.titleLabel = self:Add("cwLabelButton")
	self.titleLabel:SetFont("cwMenuTextHuge")
	self.titleLabel:SetDisabled(true)
	self.titleLabel:SetText(string.upper(Schema.name or L("unknown")))
	self.titleLabel:SizeToContents()

	self.subLabel = self:Add("cwLabelButton")
	self.subLabel:SetFont("cwMenuTextBig")
	self.subLabel:SetDisabled(true)
	self.subLabel:SetText(string.upper(Schema.description or ""))
	self.subLabel:SizeToContents()

	self.authorLabel = self:Add("cwLabelButton")
	self.authorLabel:SetFont("cwInfoTextFont")
	self.authorLabel:SetDisabled(true)
	self.authorLabel:SetText(string.upper(L("DevelopedBy") or "Developed by") .. " " .. string.upper(Schema.author or GAMEMODE.Author))
	self.authorLabel:SizeToContents()

	self.titleLabel:SetPos((scrW * 0.5) - (self.titleLabel:GetWide() * 0.5), scrH * 0.4)
	self.subLabel:SetPos((scrW * 0.5) - (self.subLabel:GetWide() * 0.5), self.titleLabel.y + self.titleLabel:GetTall() + 8)
	self.authorLabel:SetPos(self.subLabel.x + (self.subLabel:GetWide() - self.authorLabel:GetWide()), self.subLabel.y + self.subLabel:GetTall() + 4)

	-- version stamp (mailartrubberstamp font)
	self.versionLabel = self:Add("DLabel")
	self.versionLabel:SetFont("cwStampText")
	self.versionLabel:SetText(L("helix") .. " " .. GAMEMODE.Version)
	self.versionLabel:SetColor(Color(255, 255, 255, 25))
	self.versionLabel:SizeToContents()
	self.versionLabel:SetPos(scrW - self.versionLabel:GetWide() - 4, scrH - self.versionLabel:GetTall() - 4)

	self.bTopBarActive = false

	-- bottom navigation (clockwork positions; active during the wizard)
	self.previousButton = self:Add("cwLabelButton")
	self.previousButton:SetFont("cwMenuTextTiny")
	self.previousButton:SetText(string.upper(L("previous") or "previous"))
	self.previousButton:SizeToContents()
	self.previousButton:SetPos((scrW * 0.2) - (self.previousButton:GetWide() * 0.5), scrH * 0.9)
	self.previousButton:SetDisabled(true)
	self.previousButton.DoClick = function()
		if (self.ActivePanel and self.ActivePanel.OnPrevious) then
			self.ActivePanel:OnPrevious()
		end
	end

	self.cancelButton = self:Add("cwLabelButton")
	self.cancelButton:SetFont("cwMenuTextTiny")
	self.cancelButton:SetText(string.upper(L("cancel") or "cancel"))
	self.cancelButton:SizeToContents()
	self.cancelButton:SetPos((scrW * 0.5) - (self.cancelButton:GetWide() * 0.5), scrH * 0.9)
	self.cancelButton:SetDisabled(true)
	self.cancelButton.DoClick = function()
		if (self.ActivePanel and self.ActivePanel.CancelToMain) then
			self.ActivePanel:CancelToMain()
		end
	end

	self.nextButton = self:Add("cwLabelButton")
	self.nextButton:SetFont("cwMenuTextTiny")
	self.nextButton:SetText(string.upper(L("next") or "next"))
	self.nextButton:SizeToContents()
	self.nextButton:SetPos((scrW * 0.8) - (self.nextButton:GetWide() * 0.5), scrH * 0.9)
	self.nextButton:SetDisabled(true)
	self.nextButton.DoClick = function()
		if (self.ActivePanel and self.ActivePanel.OnNext) then
			self.ActivePanel:OnNext()
		end
	end

	-- model panel (clockwork: model panel on the right during the wizard)
	self.characterModel = self:Add("DModelPanel")
	self.characterModel:SetSize(math.min(scrW * 0.5, scrH * 0.75), math.min(scrW * 0.5, scrH * 0.75))
	self.characterModel:SetModel("models/error.mdl")
	self.characterModel:SetVisible(false)

	self.modelAlpha = 0
	self.modelTarget = 0
end

-- A function to fade the model panel in when a wizard or list is active.
function PANEL:FadeModelPanel(model)
	if (model) then
		self.characterModel:SetModel(model)
	end

	self.characterModel:SetVisible(true)
	self.modelTarget = 255
end

function PANEL:FadeOutModelPanel()
	self.modelTarget = 0
end

function PANEL:SetupNavigation(panel)
	self.ActivePanel = panel
	self.bTopBarActive = panel ~= nil

	self.previousButton:SetDisabled(not (panel and panel.OnPrevious))
	self.nextButton:SetDisabled(not (panel and panel.OnNext))
	self.cancelButton:SetDisabled(not (panel and panel.CancelToMain))

	if (!panel) then
		self:FadeOutModelPanel()
	end
end

function PANEL:Think()
	if (self.modelAlpha != self.modelTarget) then
		self.modelAlpha = math.Approach(self.modelAlpha, self.modelTarget, FrameTime() * 500)
		self.characterModel:SetAlpha(self.modelAlpha)

		if (self.modelAlpha == 0 and self.modelTarget == 0) then
			self.characterModel:SetVisible(false)
		end
	end
end

function PANEL:DrawProgressBar(width)
	local wizard = self:GetParent().newCharacterPanel

	if (!wizard or !wizard.GetProgressStages) then return end

	local stages = wizard:GetProgressStages()

	if (#stages < 1) then return end

	local barWidth = width * 0.3
	local x = (width * 0.5) - (barWidth * 0.5)
	local y = 12
	local barHeight = ScreenScale(14)
	local font = "cwMenuTextTiny"
	local segmentWidth = barWidth / #stages

	surface.SetDrawColor(COLOR_FOREGROUND)
	surface.DrawRect(x, y + barHeight - 8, barWidth, 8)

	for i = 1, #stages do
		if (stages[i].completed) then
			surface.SetDrawColor(COLOR_TARGETID)
			surface.DrawRect(x + ((i - 1) * segmentWidth), y + barHeight - 8, segmentWidth, 8)
		end

		draw.SimpleText(string.upper(stages[i].name), font, x + ((i - 0.5) * segmentWidth), y + (barHeight * 0.5),
			stages[i].completed and COLOR_WHITE or COLOR_FOREGROUND, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
	end
end

function PANEL:UpdateReturnButton(bValue) end

function PANEL:OnDim()
	self:SetMouseInputEnabled(false)
	self:SetKeyboardInputEnabled(false)
end

function PANEL:OnUndim()
	self:SetMouseInputEnabled(true)
	self:SetKeyboardInputEnabled(true)
end

function PANEL:OnClose()
	for _, v in pairs(self:GetChildren()) do
		if (IsValid(v)) then
			v:SetVisible(false)
		end
	end
end

function PANEL:Paint(width, height)
	BaseClass.Paint(self, width, height)

	-- clockwork top bar: dark band with hairline under it
	surface.SetTexture(GRADIENT_TEXTURE)
	surface.SetDrawColor(COLOR_BACKGROUND)
	surface.DrawTexturedRect(0, 0, width, 48)

	if (self.bTopBarActive) then
		surface.SetDrawColor(COLOR_BACKGROUND)
		surface.DrawTexturedRect(0, 0, width, 48)
	end

	surface.SetDrawColor(COLOR_FOREGROUND)
	surface.DrawRect(0, 48, width, 1)

	if (self.bTopBarActive and self.DrawProgressBar) then
		self:DrawProgressBar(width)
	end
end

vgui.Register("ixCharMenuMain", PANEL, "ixCharMenuPanel")

--
-- container panel ÃÂÃÂ¢ÃÂÃÂÃÂÃÂ helix contract (class names, subpanels, net, notice, music)
--
PANEL = {}

function PANEL:Init()
	BaseClass.Init(self)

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

	self.mainPanel = self:Add("ixCharMenuMain")

	self.newCharacterPanel = self:Add("ixCharMenuNew")
	self.newCharacterPanel:SlideDown(0)

	self.loadCharacterPanel = self:Add("ixCharMenuLoad")
	self.loadCharacterPanel:SlideDown(0)

	self.notice = self:Add("ixNoticeBar")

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

	play(path, "noplay", function(channel, error, message)
		if (!IsValid(self) or !IsValid(channel)) then
			return
		end

		channel:SetVolume(self.volume or 0)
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
		self.mainPanel:Undim()
	else
		self.mainPanel.loadButton:SetDisabled(false)
	end

	self.loadCharacterPanel:OnCharacterDeleted(character)
end

function PANEL:OnCharacterLoadFailed(error)
	self.loadCharacterPanel:SetMouseInputEnabled(true)
	self.loadCharacterPanel:OpenList()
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

	if (bFromMenu) then
		for _, v in pairs(self:GetChildren()) do
			if (IsValid(v)) then
				v:SetVisible(false)
			end
		end
	else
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

	self:SetMouseInputEnabled(false)
	self:SetKeyboardInputEnabled(false)
	gui.EnableScreenClicker(false)
end

function PANEL:Paint(width, height)
	surface.SetTexture(surface.GetTextureID("gui/gradient-d"))
	surface.SetDrawColor(0, 0, 0, 255)
	surface.DrawTexturedRect(0, 0, width, height)

	if (!ix.option.Get("cheapBlur", false)) then
		surface.SetDrawColor(0, 0, 0, 150)
		surface.DrawTexturedRect(0, 0, width, height)
		ix.util.DrawBlur(self, Lerp((self.currentAlpha - 200) / 255, 0, 10))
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

vgui.Register("ixCharMenu", PANEL, "EditablePanel")

if (IsValid(ix.gui.characterMenu)) then
	ix.gui.characterMenu:Remove()

	--TODO: REMOVE ME
	ix.gui.characterMenu = vgui.Create("ixCharMenu")
end
