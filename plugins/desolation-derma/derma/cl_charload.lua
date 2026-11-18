-- character load, replicating clockwork's cwCharacterList / cwCharacterPanel:
-- a horizontal carousel of character cards (model preview, name, faction,
-- use/delete icon buttons), centered on the selected card with neighbors
-- fading out to the sides, navigated by PREVIOUS / CANCEL / NEXT.

local errorModel = "models/error.mdl"

-- one character card (cwCharacterPanel)
local PANEL = {}

function PANEL:Init()
	self:SetPaintBackground(false)
	self:SetMouseInputEnabled(true)
end

function PANEL:SetCharacter(character)
	self.character = character

	local faction = ix.faction.indices[character:GetFaction()]
	local factionName = faction and L(faction.name) or "UNKNOWN"
	local factionColor = faction and faction.color or color_white

	-- name (small font, centered)
	self.nameLabel = self:Add("DLabel")
	self.nameLabel:SetFont("ixCWMenuSmall")
	self.nameLabel:SetText(character:GetName():utf8upper())
	self.nameLabel:SetTextColor(color_white)
	self.nameLabel:SetExpensiveShadow(1, ix.cw.shadow)
	self.nameLabel:SizeToContents()

	-- faction (tiny font, faction color)
	self.factionLabel = self:Add("DLabel")
	self.factionLabel:SetFont("ixCWMenuTiny")
	self.factionLabel:SetText(factionName:utf8upper())
	self.factionLabel:SetTextColor(factionColor)
	self.factionLabel:SetExpensiveShadow(1, ix.cw.shadow)
	self.factionLabel:SizeToContents()

	-- model preview
	local modelSize = math.min(ScrW() * 0.4, ScrH() * 0.65)

	self.model = self:Add("ixModelPanel")
	self.model:SetModel(character:GetModel())

	if (IsValid(self.model.Entity)) then
		self.model.Entity:SetSkin(character:GetData("skin", 0))

		local bodygroups = character:GetData("groups")

		if (istable(bodygroups)) then
			for k, v in pairs(bodygroups) do
				self.model.Entity:SetBodygroup(k, v)
			end
		end
	end

	self.model:SetSize(modelSize, modelSize)
	self.model:SetFOV(70)
	self.model.PaintModel = self.model.Paint
	self.model.DoClick = function()
		if (self.OnModelClick) then
			self.OnModelClick(self)
		end
	end

	-- use / delete icon buttons (clockwork tick/cross)
	self.useButton = self:Add("DImageButton")
	self.useButton:SetImage("icon16/tick.png")
	self.useButton:SetSize(ix.cw.S(16), ix.cw.S(16))
	self.useButton:SetTooltip("Use this character.")
	self.useButton.DoClick = function()
		if (self.OnUse) then
			self.OnUse(self)
		end
	end

	self.deleteButton = self:Add("DImageButton")
	self.deleteButton:SetImage("icon16/cross.png")
	self.deleteButton:SetSize(ix.cw.S(16), ix.cw.S(16))
	self.deleteButton:SetTooltip("Delete this character.")
	self.deleteButton.DoClick = function()
		if (self.OnDelete) then
			self.OnDelete(self)
		end
	end

	self:LayoutCard()
end

function PANEL:LayoutCard()
	local maxWidth = math.max(self.nameLabel:GetWide(), self.factionLabel:GetWide(), ix.cw.S(200))
	local centerX = maxWidth * 0.5

	self:SetSize(maxWidth, ScrH())

	-- clockwork vertical order: name at y80, faction below, buttons below
	-- that, model hanging under the buttons
	self.nameLabel:SetPos(centerX - self.nameLabel:GetWide() * 0.5, ix.cw.S(80))
	self.factionLabel:SetPos(centerX - self.factionLabel:GetWide() * 0.5,
		self.nameLabel.y + self.nameLabel:GetTall() + ix.cw.S(4))

	local buttonY = self.factionLabel.y + self.factionLabel:GetTall() + ix.cw.S(4)

	self.useButton:SetPos(centerX - ix.cw.S(20), buttonY)
	self.deleteButton:SetPos(centerX + ix.cw.S(4), buttonY)

	self.model:SetPos(centerX - self.model:GetWide() * 0.5,
		buttonY - self.model:GetTall() * 0.1)
end

-- selected card's name turns amber (cwCharacterPanel:SetActive)
function PANEL:SetActive(bActive)
	self.nameLabel:SetTextColor(bActive and ix.cw.information or color_white)
end

vgui.Register("ixCWCharacterCard", PANEL, "DPanel")

-- the carousel (cwCharacterList)
PANEL = {}

function PANEL:Init()
	self.cards = {}
	self.selectedIdx = 1
	self.easingValue = 0
end

function PANEL:AddCard(card)
	self.cards[#self.cards + 1] = card
end

function PANEL:GetCards()
	return self.cards
end

function PANEL:GetSelectedCard()
	return self.cards[self.selectedIdx]
end

function PANEL:SetSelectedIdx(index)
	self.selectedIdx = math.Clamp(index, 1, math.max(#self.cards, 1))
	self.easingValue = 0
end

function PANEL:Clear()
	for _, v in pairs(self.cards) do
		if (IsValid(v)) then
			v:Remove()
		end
	end

	self.cards = {}
	self.selectedIdx = 1
end

-- clockwork ManageTargets: ease position and alpha toward the target
function PANEL:ManageTargets(card, position, alpha)
	card.targetPosition = card.targetPosition or position
	card.targetAlpha = card.targetAlpha or alpha

	local interval = 64 * math.EaseInOut(self.easingValue, 0.2, 0.2)

	card.targetPosition = math.Approach(card.targetPosition, position, interval)
	card.targetAlpha = math.Approach(card.targetAlpha, alpha, interval)
	card:SetAlpha(card.targetAlpha)
	card:SetPos(card.targetPosition, 0)
end

function PANEL:Think()
	self.easingValue = math.Approach(self.easingValue or 0, 1, FrameTime())

	if (#self.cards == 0) then
		return
	end

	self.selectedIdx = math.Clamp(self.selectedIdx, 1, #self.cards)

	local centerCard = self.cards[self.selectedIdx]
	centerCard:SetActive(true)
	self:ManageTargets(centerCard, self:GetWide() * 0.5 - centerCard:GetWide() * 0.5, 255)

	-- cards to the left: stack leftward, fading with distance
	local leftX = centerCard.x - 32

	for i = self.selectedIdx - 1, 1, -1 do
		local card = self.cards[i]
		card:SetActive(false)
		self:ManageTargets(card, leftX - card:GetWide(), (255 / self.selectedIdx) * i)
		leftX = card.x - 32
	end

	-- cards to the right: stack rightward, fading with distance
	local rightX = centerCard.x + centerCard:GetWide() + 32
	local count = #self.cards

	for i = self.selectedIdx + 1, count do
		local card = self.cards[i]
		card:SetActive(false)
		self:ManageTargets(card, rightX, (255 / ((count + 1) - self.selectedIdx)) * ((count + 1) - i))
		rightX = card.x + card:GetWide() + 32
	end
end

function PANEL:PerformLayout(width, height)
	-- clockwork: list spans the screen between the top and bottom bars
	self:SetPos(0, ix.cw.S(96))
	self:SetSize(ScrW(), ScrH() - ix.cw.S(192))
end

vgui.Register("ixCWCharacterCarousel", PANEL, "EditablePanel")

-- load panel: clean EditablePanel (no Helix subpanel manual-paint / dim-scale),
-- self-contained nav buttons as direct children, matching Clockwork's container
DEFINE_BASECLASS("EditablePanel")
PANEL = {}

AccessorFunc(PANEL, "animationTime", "AnimationTime", FORCE_NUMBER)

function PANEL:Init()
	-- full-screen like the old base did (EditablePanel defaults to a tiny size)
	self:SetSize(self:GetParent():GetSize())
	self:SetPos(0, 0)

	self.animationTime = 0.5
	self.character = nil
	self:SetMouseInputEnabled(true)
	self:SetKeyboardInputEnabled(true)

	self.carousel = vgui.Create("ixCWCharacterCarousel", self)

	-- navigation buttons as DIRECT children (never disabled, always on top)
	self.previousButton = self:AddNavButton("PREVIOUS", function() self:Previous() end)
	self.cancelButton = self:AddNavButton("CANCEL", function() self:Cancel() end)
	self.nextButton = self:AddNavButton("NEXT", function() self:Next() end)

	-- deletion confirmation (clockwork AddMenuFromData Yes/No)
	self.confirmPanel = vgui.Create("DPanel", self)
	self.confirmPanel:SetPaintBackground(false)
	self.confirmPanel:SetVisible(false)
	self.confirmPanel:SetSize(ix.cw.S(400), ix.cw.S(220))

	self.confirmTitle = self.confirmPanel:Add("DLabel")
	self.confirmTitle:SetFont("ixCWMenuSmall")
	self.confirmTitle:SetText(L("areYouSure"):utf8upper())
	self.confirmTitle:SetTextColor(ix.cw.information)
	self.confirmTitle:SetExpensiveShadow(1, ix.cw.shadow)
	self.confirmTitle:SizeToContents()
	self.confirmTitle:Dock(TOP)

	self.confirmText = self.confirmPanel:Add("DLabel")
	self.confirmText:SetFont("ixCWMenuTiny")
	self.confirmText:SetText(L("deleteConfirm"))
	self.confirmText:SetTextColor(color_white)
	self.confirmText:SetExpensiveShadow(1, ix.cw.shadow)
	self.confirmText:SetContentAlignment(7)
	self.confirmText:SetWrap(true)
	self.confirmText:SetAutoStretchVertical(true)
	self.confirmText:Dock(TOP)
	self.confirmText:DockMargin(0, 8, 0, 16)

	local buttonRow = self.confirmPanel:Add("DPanel")
	buttonRow:SetPaintBackground(false)
	buttonRow:Dock(TOP)
	buttonRow:SetTall(ix.cw.S(32))

	self.confirmYes = buttonRow:Add("ixCWLabelButton")
	self.confirmYes:SetText("YES")
	self.confirmYes:SizeToContents()
	self.confirmYes:Dock(LEFT)
	self.confirmYes.DoClick = function()
		self:ConfirmDelete()
	end

	self.confirmNo = buttonRow:Add("ixCWLabelButton")
	self.confirmNo:SetText("NO")
	self.confirmNo:SizeToContents()
	self.confirmNo:Dock(RIGHT)
	self.confirmNo.DoClick = function()
		self.confirmPanel:SetVisible(false)
		self:SetNavigationVisible(true)
	end
end

function PANEL:AddNavButton(text, callback)
	local button = vgui.Create("ixCWLabelButton", self)
	button:SetFont("ixCWMenuTiny")
	button:SetText(text)
	button:SizeToContents()
	button:SetVisible(false)
	button.DoClick = callback
	return button
end

-- slide up/down without the Helix subpanel machinery
function PANEL:SlideUp(length, callback)
	self:SetVisible(true)
	self:SetMouseInputEnabled(true)
	self:SetKeyboardInputEnabled(true)
	self:OnSlideUp()

	local _, height = self:GetParent():GetSize()
	self:SetPos(0, height)
	self:MoveTo(0, 0, length or self.animationTime, 0, -1, function()
		if (callback) then callback() end
	end)
end

function PANEL:SlideDown(length, callback, bIgnoreConfig)
	self:SetMouseInputEnabled(false)
	self:SetKeyboardInputEnabled(false)
	self:OnSlideDown()

	local _, height = self:GetParent():GetSize()
	self:MoveTo(0, height, length or self.animationTime, 0, -1, function()
		self:SetVisible(false)
		if (callback) then callback() end
	end)
end

function PANEL:SetNavigationVisible(bVisible)
	self.previousButton:SetVisible(bVisible)
	self.cancelButton:SetVisible(bVisible)
	self.nextButton:SetVisible(bVisible)

	if (bVisible) then
		-- hide the buttons when there is nothing to navigate to
		self.previousButton:SetVisible(self.carousel.selectedIdx > 1)
		self.nextButton:SetVisible(self.carousel.selectedIdx < #self.carousel.cards)
	end
end

function PANEL:Previous()
	self.carousel:SetSelectedIdx(self.carousel.selectedIdx - 1)
	self:OnCardSelected()
end

function PANEL:Next()
	self.carousel:SetSelectedIdx(self.carousel.selectedIdx + 1)
	self:OnCardSelected()
end

function PANEL:Cancel()
	self.confirmPanel:SetVisible(false)
	self:SlideDown()
	self:GetParent().mainPanel:Undim()
end

function PANEL:OnCardSelected()
	local card = self.carousel:GetSelectedCard()
	self.character = card and card.character or nil
	self:SetNavigationVisible(true)
end

function PANEL:UseCharacter(card)
	local character = card.character

	self:SlideDown(self.animationTime, function()
		net.Start("ixCharacterChoose")
			net.WriteUInt(character:GetID(), 32)
		net.SendToServer()
	end, true)
end

function PANEL:AskDelete(card)
	self.deletingCharacter = card.character
	self.confirmPanel:SetVisible(true)

	-- measure the actual content height (title + wrapped text + button row
	-- with dock margins) so the Yes/No buttons are never clipped, regardless
	-- of resolution or how many lines the confirmation text wraps to
	self.confirmPanel:InvalidateLayout(true)

	local contentTall = 0

	for _, child in ipairs(self.confirmPanel:GetChildren()) do
		local _, top, _, bottom = child:GetDockMargin()
		contentTall = contentTall + child:GetTall() + top + bottom
	end

	self.confirmPanel:SetTall(math.max(contentTall + ix.cw.S(8), ix.cw.S(220)))
	self.confirmPanel:Center()
	self:SetNavigationVisible(false)
end

function PANEL:ConfirmDelete()
	local character = self.deletingCharacter

	if (!character) then
		return
	end

	local id = character:GetID()

	self.confirmPanel:SetVisible(false)
	self:GetParent():ShowNotice(1, L("deleteComplete", character:GetName()))
	self:Populate(id)
	self:SetNavigationVisible(true)

	net.Start("ixCharacterDelete")
		net.WriteUInt(id, 32)
	net.SendToServer()
end

function PANEL:Populate(ignoreID)
	self.carousel:Clear()

	local selectedIndex

	for i = 1, #ix.characters do
		local id = ix.characters[i]
		local character = ix.char.loaded[id]

		if (!character or character:GetID() == ignoreID) then
			continue
		end

		local card = self.carousel:Add("ixCWCharacterCard")
		card:SetCharacter(character)
		self.carousel:AddCard(card)

		card.OnUse = function(this)
			self:UseCharacter(this)
		end

		card.OnDelete = function(this)
			self:AskDelete(this)
		end

		-- clicking a neighbor selects it; clicking the selected card uses it
		card.OnModelClick = function(this)
			local cards = self.carousel:GetCards()

			for k, v in pairs(cards) do
				if (v == this) then
					if (k == self.carousel.selectedIdx) then
						self:UseCharacter(this)
					else
						self.carousel:SetSelectedIdx(k)
						self:OnCardSelected()
					end

					break
				end
			end
		end

		-- select the currently loaded character if present
		local localCharacter = LocalPlayer().GetCharacter and LocalPlayer():GetCharacter()

		if (localCharacter and character:GetID() == localCharacter:GetID()) then
			selectedIndex = #self.carousel.cards
		end
	end

	self.carousel:SetSelectedIdx(selectedIndex or 1)
	self:OnCardSelected()
end

function PANEL:OnSlideUp()
	self.bActive = true
	self:Populate()
	self:SetNavigationVisible(true)
end

function PANEL:OnSlideDown()
	self.bActive = false
	self.confirmPanel:SetVisible(false)
	self:SetNavigationVisible(false)
end

function PANEL:OnCharacterDeleted(character)
	if (self.bActive and #ix.characters == 0) then
		self:SlideDown()
	end
end

function PANEL:PerformLayout(width, height)
	local scrW, scrH = ScrW(), ScrH()

	-- nav buttons: clockwork anchors 20% / 50% / 80% width at 90% height
	self.previousButton:SetPos(scrW * 0.2 - self.previousButton:GetWide() * 0.5, scrH * 0.9)
	self.cancelButton:SetPos(scrW * 0.5 - self.cancelButton:GetWide() * 0.5, scrH * 0.9)
	self.nextButton:SetPos(scrW * 0.8 - self.nextButton:GetWide() * 0.5, scrH * 0.9)

	if (IsValid(self.confirmPanel)) then
		self.confirmPanel:Center()
	end
end

function PANEL:Paint(width, height)
	-- clockwork's load screen shows the world behind the carousel; no band
end

vgui.Register("ixCharMenuLoad", PANEL, "EditablePanel")
