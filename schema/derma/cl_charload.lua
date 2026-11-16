--[[
	Clockwork character list replicated inside the schema's helix derma file.
	Design: Clockwork cl_character.lua cwCharacterList/cwCharacterPanel
	(CloudSixteen). Mechanics: helix data (ix.characters, ix.char.loaded,
	ix.faction), helix net messages, helix subpanel/slide system.
	Fonts/images are created and mapped by cl_character.lua (loads first).
]]

local COLOR_BACKGROUND = Color(0, 0, 0, 125)
local COLOR_FOREGROUND = Color(50, 50, 50, 125)
local COLOR_TARGETID = Color(50, 75, 100, 255)
local COLOR_WHITE = Color(255, 255, 255, 255)

-- clockwork information color (option data default Ã¢ÂÂ notification yellow)
local COLOR_INFO = Color(255, 200, 88, 255)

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
local errorModel = "models/error.mdl"

--
-- character card (clockwork cwCharacterPanel replication: name, faction, model,
-- tick = use, cross = delete; active card highlights; native sound cues)
--
local CARD = {}

function CARD:Init()
	self.character = nil
	self.bActive = false

	self:SetTall(96)

	self.nameLabel = vgui.Create("cwLabelButton", self)
	self.nameLabel:SetFont("cwMainText")
	self.nameLabel:SetContentAlignment(6)
	self.nameLabel:SetTextInset(8, 0)
	self.nameLabel:SetWide(220)
	self.nameLabel:SetHeight(24)
	self.nameLabel:SetPos(8, 8)
	self.nameLabel.DoClick = function()
		if (self:GetParent().OnCardClicked) then
			self:GetParent():OnCardClicked(self)
		end
	end

	self.factionLabel = self:Add("DLabel")
	self.factionLabel:SetFont("cwMenuTextTiny")
	self.factionLabel:SetContentAlignment(6)
	self.factionLabel:SetTextInset(8, 0)
	self.factionLabel:SetWide(220)
	self.factionLabel:SetPos(8, 34)

	self.useButton = vgui.Create("DImageButton", self)
	self.useButton:SetMaterial(Material("icon16/tick.png"))
	self.useButton:SetSize(16, 16)
	self.useButton:SetTooltip(L("choose"))
	self.useButton.DoClick = function()
		if (!self.character) then return end

		surface.PlaySound(SOUND_CLICK_RELEASE)

		net.Start("ixCharacterChoose")
			net.WriteUInt(self.character:GetID(), 32)
		net.SendToServer()
	end

	self.deleteButton = vgui.Create("DImageButton", self)
	self.deleteButton:SetMaterial(Material("icon16/cross.png"))
	self.deleteButton:SetSize(16, 16)
	self.deleteButton:SetTooltip(L("delete"))
	self.deleteButton.DoClick = function()
		if (!self.character) then return end

		surface.PlaySound(SOUND_CLICK_RELEASE)

		net.Start("ixCharacterDelete")
			net.WriteUInt(self.character:GetID(), 32)
		net.SendToServer()
	end

	self.model = vgui.Create("DModelPanel", self)
	self.model:SetSize(96, 96)
	self.model:SetModel(errorModel)
	self.model:SetFOV(80)
	self.model.Paint = function() end

	self:SetMouseInputEnabled(true)
end

function CARD:Think()
	self.useButton:MoveTo(self:GetWide() - 140, (self:GetTall() - 16) * 0.5)
	self.deleteButton:MoveTo(self:GetWide() - 100, (self:GetTall() - 16) * 0.5)
	self.model:MoveTo(self:GetWide() - 96, 0)
end

function CARD:SetCharacter(character)
	self.character = character

	if (!character) then return end

	self.nameLabel:SetText(string.upper(character:GetName() or ""))
	self.model:SetModel(character:GetModel())

	local faction = ix.faction.indices[character:GetFaction()]

	if (faction) then
		self.factionLabel:SetText(string.upper(faction.name or ""))
		self.factionLabel:SetTextColor(faction.color or COLOR_WHITE)
		self.factionColor = faction.color or COLOR_WHITE
	end
end

function CARD:SetActive(bActive)
	self.bActive = bActive
	self.nameLabel:SetTextColor(bActive and COLOR_INFO or COLOR_WHITE)
end

function CARD:OnCursorEntered()
	self:SetAlpha(220)
end

function CARD:OnCursorExited()
	self:SetAlpha(255)
end

function CARD:Paint(width, height)
	surface.SetDrawColor(COLOR_FOREGROUND)
	surface.DrawRect(0, 0, width, height)

	surface.SetDrawColor(COLOR_BACKGROUND)
	surface.DrawRect(0, height - 1, width, 1)
end

vgui.Register("cwReplicaCharacterCard", CARD, "Panel")

--
-- character list (clockwork cwCharacterList replication)
--
local PANEL = {}

function PANEL:Init()
	BaseClass.Init(self)

	local parent = self:GetParent()

	-- content panel at clockwork position (0.2 screen width/height)
	self.contentPanel = self:Add("DPanel")
	self.contentPanel:SetPos(ScrW() * 0.2, ScrH() * 0.2)
	self.contentPanel:SetSize(ScrW() * 0.5, ScrH() * 0.5)
	self.contentPanel.Paint = function(_, w, h)
		surface.SetDrawColor(COLOR_BACKGROUND)
		surface.DrawRect(0, 0, w, h)
	end

	self.scroll = vgui.Create("DPanelList", self.contentPanel)
	self.scroll:Dock(FILL)
	self.scroll:SetPadding(4)

	self.cards = {}
	self.activeCard = nil
end

function PANEL:OpenList()
	self:SlideUp()
	self:Populate()

	self:GetParent().mainPanel:SetupNavigation(self)
end

function PANEL:OnPrevious()
	if (#self.cards < 2) then return end

	local index = table.KeyFromValue(self.cards, self.activeCard)

	if (index and index > 1) then
		self:OnCardClicked(self.cards[index - 1])
	end
end

function PANEL:OnNext()
	if (#self.cards < 2) then return end

	local index = table.KeyFromValue(self.cards, self.activeCard)

	if (index and index < #self.cards) then
		self:OnCardClicked(self.cards[index + 1])
	end
end

function PANEL:CancelToMain()
	self:SlideDown()

	local mainPanel = self:GetParent().mainPanel
	mainPanel:SetupNavigation(nil)
	mainPanel:Undim()
end

function PANEL:OnCardClicked(card)
	for _, v in ipairs(self.cards) do
		v:SetActive(v == card)
	end

	self.activeCard = card

	local parent = self:GetParent()

	if (parent.mainPanel.FadeModelPanel and card and card.character) then
		parent.mainPanel:FadeModelPanel(card.character:GetModel())
	end
end

function PANEL:Populate()
	self.scroll:Clear()
	self.cards = {}

	for i = 1, #ix.characters do
		local character = ix.char.loaded[ix.characters[i]]

		if (!character) then
			continue
		end

		local card = vgui.Create("cwReplicaCharacterCard", self.scroll)
		card:SetCharacter(character)
		self.scroll:AddItem(card)

		table.insert(self.cards, card)
	end

	if (#self.cards > 0) then
		self:OnCardClicked(self.cards[1])
	end
end

function PANEL:OnSlideUp()
	self.bActive = true
end

function PANEL:OnSlideDown()
	self.bActive = false
end

function PANEL:OnCharacterDeleted(character)
	for i, card in ipairs(self.cards) do
		if (card.character == character or (character and card.character and card.character:GetID() == character:GetID())) then
			table.RemoveByValue(self.cards, card)
			card:Remove()

			break
		end
	end

	if (#self.cards == 0) then
		self.activeCard = nil

		self.emptyLabel = self.scroll:Add("DLabel")
		self.emptyLabel:SetFont("cwMenuTextSmall")
		self.emptyLabel:SetContentAlignment(5)
		self.emptyLabel:SetText(string.upper(L("unknown") or "none"))
		self.emptyLabel:SizeToContents()
		self.emptyLabel:SetPos(0, 0)
	end

	if (#ix.characters <= 0) then
		self:GetParent().mainPanel.loadButton:SetDisabled(true)
	end
end

function PANEL:Paint(width, height)
end

vgui.Register("ixCharMenuLoad", PANEL, "ixSubpanelParent")

