
local gradient = surface.GetTextureID("vgui/gradient-d")
local audioFadeInTime = 2
local animationTime = 0.5
local matrixZScale = Vector(1, 1, 0.0001)

--
-- fonts — the clockwork look, using the schema's bundled font files
-- (content/resource/fonts; sizes are ScreenScale like clockwork's FontScreenScale)
--
surface.CreateFont("cwMenuTextHuge", {
	font = "goldenageregular",
	size = ScreenScale(30),
	weight = 700,
	extended = true
})

surface.CreateFont("cwMenuTextBig", {
	font = "vacersansregularpersonal",
	size = ScreenScale(18),
	weight = 700,
	extended = true
})

surface.CreateFont("cwMenuTextSmall", {
	font = "vacersansregularpersonal",
	size = ScreenScale(10),
	weight = 700,
	extended = true
})

surface.CreateFont("cwMainText", {
	font = "vacersansregularpersonal",
	size = ScreenScale(7),
	weight = 700,
	extended = true
})

surface.CreateFont("cwMenuTextTiny", {
	font = "vacersansregularpersonal",
	size = ScreenScale(7),
	weight = 700,
	extended = true
})

surface.CreateFont("cwInfoTextFont", {
	font = "accid___",
	size = ScreenScale(6),
	weight = 700,
	extended = true
})

surface.CreateFont("cwTooltip", {
	font = "vacersansregularpersonal",
	size = ScreenScale(5),
	weight = 700,
	extended = true
})

surface.CreateFont("cwStampText", {
	font = "mailartrubberstamp",
	size = ScreenScale(5.5),
	weight = 700,
	extended = true
})

surface.CreateFont("cwMonoText", {
	font = "monofonto",
	size = ScreenScale(6),
	weight = 700,
	extended = true
})

-- clockwork look: small icon in front of a menu button's text
local function AddButtonIcon(panel, materialPath)
	local icon = vgui.Create("DImage", panel)
	icon:SetMaterial(Material(materialPath))
	icon:SetSize(16, 16)

	panel:PostPerformLayout(function(w, h)
		icon:SetPos(6, (h - 16) * 0.5)
	end)

	panel:SetTextInset(26, 0)
	panel:SizeToContents()
end

-- clockwork colors (framework/cl_theme.lua defaults)
local clockworkBackground = Color(0, 0, 0, 125)
local clockworkForeground = Color(50, 50, 50, 125)
local clockworkTargetID = Color(50, 75, 100, 255)
local clockworkWhite = Color(255, 255, 255, 255)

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

-- character menu main button list
-- horizontal when the main panel owns it (the top bar); vertical for everyone
-- else so the load panel's scrolling character list keeps the default layout
PANEL = {}

function PANEL:Init()
	self.bHorizontal = false

	local parent = self:GetParent()
	self:SetSize(parent:GetWide() * 0.25, parent:GetTall())

	self:GetVBar():SetWide(0)
	self:GetVBar():SetVisible(false)
end

function PANEL:Add(name)
	local panel = vgui.Create(name, self)
	panel:Dock(self.bHorizontal and LEFT or TOP)

	return panel
end

function PANEL:SizeToContents()
	if (!self.bHorizontal) then
		self:GetCanvas():InvalidateLayout(true)

		-- if the canvas has extra space, forcefully dock to the bottom so it doesn't anchor to the top
		if (self:GetTall() > self:GetCanvas():GetTall()) then
			self:GetCanvas():Dock(BOTTOM)
		else
			self:GetCanvas():Dock(NODOCK)
		end

		return
	end

	-- center the row on screen, clockwork style
	local canvas = self:GetCanvas()
	canvas:InvalidateLayout(true)
	canvas:SizeToChildren(true, true)

	local padding = self:GetParent():GetPadding()
	self:SetPos((self:GetWide() - canvas:GetWide()) * 0.5, 16)
	self:SetSize(canvas:GetWide(), canvas:GetTall())
end

vgui.Register("ixCharMenuButtonList", PANEL, "DScrollPanel")

-- main character menu panel
PANEL = {}

AccessorFunc(PANEL, "bUsingCharacter", "UsingCharacter", FORCE_BOOL)

function PANEL:Init()
	local parent = self:GetParent()
	local padding = self:GetPadding()
	local halfWidth = ScrW() * 0.5
	local halfPadding = padding * 0.5
	local bHasCharacter = #ix.characters > 0

	self.bUsingCharacter = LocalPlayer().GetCharacter and LocalPlayer():GetCharacter()
	self:DockPadding(padding, padding, padding, padding)

	local infoLabel = self:Add("DLabel")
	infoLabel:SetTextColor(Color(255, 255, 255, 25))
	infoLabel:SetFont("cwStampText")
	infoLabel:SetText(L("helix") .. " " .. GAMEMODE.Version)
	infoLabel:SizeToContents()
	infoLabel:SetPos(ScrW() - infoLabel:GetWide() - 4, ScrH() - infoLabel:GetTall() - 4)

	-- clockwork look: the navigation buttons form a bar across the very top of the screen
	self.mainButtonList = self:Add("ixCharMenuButtonList")
	self.mainButtonList.bHorizontal = true

	-- create character button
	local createButton = self.mainButtonList:Add("ixMenuButton")
	createButton:SetText("create")
	createButton:SetFont("cwMenuTextSmall")
	createButton:SizeToContents()
	createButton.DoClick = function()
		local maximum = hook.Run("GetMaxPlayerCharacter", LocalPlayer()) or ix.config.Get("maxCharacters", 5)
		-- don't allow creation if we've hit the character limit
		if (#ix.characters >= maximum) then
			self:GetParent():ShowNotice(3, L("maxCharacters"))
			return
		end

		self:Dim()
		parent.newCharacterPanel:SetActiveSubpanel("faction", 0)
		parent.newCharacterPanel:SlideUp()
	end

	-- load character button
	self.loadButton = self.mainButtonList:Add("ixMenuButton")
	self.loadButton:SetText("load")
	self.loadButton:SetFont("cwMenuTextSmall")
	self.loadButton:SizeToContents()
	self.loadButton.DoClick = function()
		self:Dim()
		parent.loadCharacterPanel:SlideUp()
	end

	if (!bHasCharacter) then
		self.loadButton:SetDisabled(true)
	end

	-- community button
	local extraURL = ix.config.Get("communityURL", "")
	local extraText = ix.config.Get("communityText", "@community")

	if (extraURL != "" and extraText != "") then
		if (extraText:sub(1, 1) == "@") then
			extraText = L(extraText:sub(2))
		end

		local extraButton = self.mainButtonList:Add("ixMenuButton")
		extraButton:SetText(extraText, true)
		extraButton:SetFont("cwMenuTextSmall")
		AddButtonIcon(extraButton, "desolation/tab/community.png")
		extraButton.DoClick = function()
			gui.OpenURL(extraURL)
		end
	end

	-- leave/return button
	self.returnButton = self.mainButtonList:Add("ixMenuButton")
	self.returnButton:SetFont("cwMenuTextSmall")
	self:UpdateReturnButton()
	self.returnButton.DoClick = function()
		if (self.bUsingCharacter) then
			parent:Close()
		else
			RunConsoleCommand("disconnect")
		end
	end

	self.mainButtonList:SizeToContents()

	-- title centered in the middle of the screen, clockwork style
	local logo = Schema.logo and ix.util.GetMaterial(Schema.logo)

	if (logo and !logo:IsError()) then
		local logoImage = self:Add("DImage")
		logoImage:SetMaterial(logo)
		logoImage:SetSize(halfWidth, halfWidth * logo:Height() / logo:Width())
		logoImage:SetPos(halfWidth - logoImage:GetWide() * 0.5, ScrH() * 0.4 - logoImage:GetTall() - 8)
	else
		local titleLabel = self:Add("DButton")
		titleLabel:SetText(string.upper(L2("schemaName") or Schema.name or L("unknown")))
		titleLabel:SetFont("cwMenuTextHuge")
		titleLabel:SetTextColor(clockworkWhite)
		titleLabel:SizeToContents()
		titleLabel:SetDisabled(true)
		titleLabel:SetMouseInputEnabled(false)
		titleLabel.DoClick = function() end
		titleLabel:SetPos(halfWidth - titleLabel:GetWide() * 0.5, ScrH() * 0.4)

		local subtitle = L2("schemaDesc") or Schema.description

		if (subtitle) then
			local subtitleLabel = self:Add("DButton")
			subtitleLabel:SetText(string.upper(subtitle))
			subtitleLabel:SetFont("cwMenuTextBig")
			subtitleLabel:SetTextColor(clockworkWhite)
			subtitleLabel:SizeToContents()
			subtitleLabel:SetDisabled(true)
			subtitleLabel:SetMouseInputEnabled(false)
			subtitleLabel.DoClick = function() end
			subtitleLabel:SetPos(halfWidth - subtitleLabel:GetWide() * 0.5, titleLabel.y + titleLabel:GetTall() + 8)

			local author = Schema.author or GAMEMODE.Author

			if (author) then
				local authorLabel = self:Add("DButton")
				authorLabel:SetText(L("DevelopedBy") .. " " .. string.upper(author))
				authorLabel:SetFont("cwInfoTextFont")
				authorLabel:SetTextColor(clockworkWhite)
				authorLabel:SizeToContents()
				authorLabel:SetDisabled(true)
				authorLabel:SetMouseInputEnabled(false)
				authorLabel.DoClick = function() end
				authorLabel:SetPos(halfWidth - authorLabel:GetWide() * 0.5, subtitleLabel.y + subtitleLabel:GetTall() + 4)
			end
		end
	end
end

function PANEL:UpdateReturnButton(bValue)
	if (bValue != nil) then
		self.bUsingCharacter = bValue
	end

	self.returnButton:SetText(self.bUsingCharacter and "return" or "leave")
	self.returnButton:SizeToContents()
end

function PANEL:OnDim()
	-- disable input on this panel since it will still be in the background while invisible - prone to stray clicks if the
	-- panels overtop slide out of the way
	self:SetMouseInputEnabled(false)
	self:SetKeyboardInputEnabled(false)
end

function PANEL:OnUndim()
	self:SetMouseInputEnabled(true)
	self:SetKeyboardInputEnabled(true)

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
	self.mainButtonList:SizeToContents()
end

function PANEL:Paint(width, height)
	BaseClass.Paint(self, width, height)

	-- clockwork top bar: dark band with a hairline underneath, buttons sit on it
	local bar = self.mainButtonList

	if (IsValid(bar) and bar.bHorizontal and bar:GetTall() > 0) then
		surface.SetTexture(gradient)
		surface.SetDrawColor(clockworkBackground)
		surface.DrawTexturedRect(0, 0, width, bar.y + bar:GetTall() + 8)

		surface.SetDrawColor(clockworkForeground)
		surface.DrawRect(0, bar.y + bar:GetTall() + 8, width, 1)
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
