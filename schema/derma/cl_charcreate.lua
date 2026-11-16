--[[
	Clockwork character creation replicated inside the schema's helix derma file.
	Design: Clockwork cl_character.lua stages via cwBasicForm (native DForm +
	DComboBox, CloudSixteen look: dark form, combo selection, form text entries,
	segmented progress bar, bottom navigation). Mechanics: helix payload system,
	ix.char.vars validation, ix.faction/ix.class/ix.attributes registries,
	helix net messages. Fonts/images are created and mapped by
	cl_character.lua (loads first).
]]

local COLOR_BACKGROUND = Color(0, 0, 0, 125)
local COLOR_FOREGROUND = Color(50, 50, 50, 125)
local COLOR_TARGETID = Color(50, 75, 100, 255)
local COLOR_WHITE = Color(255, 255, 255, 255)
local COLOR_INFO = Color(255, 200, 88, 255)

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

local PANEL = {}

function PANEL:Init()
	BaseClass.Init(self)

	self.payload = {}
	self.stages = {}
	self.currentStage = 1
	self.bIsActive = false

	-- content panel at clockwork position (0.2 screen width/height)
	self.contentPanel = self:Add("DPanel")
	self.contentPanel:SetPos(ScrW() * 0.2, ScrH() * 0.2)
	self.contentPanel:SetSize(ScrW() * 0.5, ScrH() * 0.5)
	self.contentPanel.Paint = function(_, w, h)
		surface.SetDrawColor(COLOR_BACKGROUND)
		surface.DrawRect(0, 0, w, h)
	end

	self.stageContainer = vgui.Create("DPanel", self.contentPanel)
	self.stageContainer:Dock(FILL)
	self.stageContainer.Paint = function() end

	self:BuildStages()
end

--
-- stage construction (clockwork cwBasicForm style = native DForm)
--
function PANEL:BuildStages()
	-- faction stage
	local factionStage = self:CreateStage(L("faction") or "faction")

	self.factionCombo = vgui.Create("DComboBox", factionStage)
	self.factionCombo:Dock(TOP)
	self.factionCombo:SetTall(24)

	for _, v in SortedPairs(ix.faction.indices) do
		if (v.index == FACTION_PLAYER or (LocalPlayer().HasWhitelist and LocalPlayer():HasWhitelist(v.uniqueID))) then
			local icon = FACTION_ICONS[string.lower(v.uniqueID or "")]
			self.factionCombo:AddItem(string.upper(v.name or ""), icon and Material(icon) or nil, v.index)
		end
	end

	self.factionCombo.OnSelect = function(combo, index, value, data)
		self.payload.faction = data

		local faction = ix.faction.indices[data]

		if (faction) then
			self:GetParent().mainPanel:FadeModelPanel(faction.models and faction.models[1] or errorModel)
		end
	end

	-- variable stages (ix.char.vars with categories ÃÂ¢ÃÂÃÂ helix data flow)
	local varCategories = {}

	for name, var in pairs(ix.char.vars) do
		if (var.OnDisplay and var.category and var.category != "model") then
			varCategories[var.category] = varCategories[var.category] or {}
			table.insert(varCategories[var.category], {name = name, var = var})
		end
	end

	for category, vars in SortedPairs(varCategories) do
		local stage = self:CreateStage(L(category) or category)

		for _, v in ipairs(vars) do
			local label = vgui.Create("DLabel", stage)
			label:SetFont("cwMenuTextTiny")
			label:SetText(L(v.name) or v.name)
			label:SetDark(true)
			label:Dock(TOP)

			local entry = vgui.Create("DTextEntry", stage)
			entry:Dock(TOP)
			entry:SetTall(24)
			entry:SetFont("cwMenuTextSmall")

			local fieldName = v.name

			entry.OnChange = function(panel)
				self.payload[fieldName] = panel:GetText()
			end

			v.field = entry
		end
	end

	-- attributes stage (if the schema defines any)
	if (ix.attributes and ix.attributes.list and Next(ix.attributes.list)) then
		local attributeStage = self:CreateStage(L("attributes") or "attributes")
		self.attributeStage = attributeStage

		local pointsLine = vgui.Create("DLabel", attributeStage)
		pointsLine:SetFont("cwMonoText")
		pointsLine:SetDark(true)
		pointsLine:Dock(TOP)

		self.pointsLine = pointsLine

		self.UpdatePointsLine = function()
			local total, spent = 0, 0

			for uniqueID, attribute in pairs(ix.attributes.list) do
				total = total + (self.payload[uniqueID] or 0)
			end

			pointsLine:SetText(string.upper(L("points") or "points") .. ": " .. total)
			pointsLine:SizeToContents()
		end

		for uniqueID, attribute in SortedPairs(ix.attributes.list) do
			local baseValue = math.Round((attribute and attribute.startingAmount) or 0)
			self.payload[uniqueID] = baseValue

			local row = vgui.Create("Panel", attributeStage)
			row:Dock(TOP)
			row:SetTall(24)
			row.Paint = function() end

			local icon = FACTION_ICONS[string.lower(uniqueID)]
			local iconImage = vgui.Create("DImage", row)
			iconImage:SetMaterial(Material("desolation/attributes/" .. string.lower(uniqueID) .. ".png"))
			iconImage:SetSize(16, 16)
			iconImage:Dock(LEFT)
			iconImage:SetMarginLeft(4)

			local nameOrder = (attribute and attribute.name) or uniqueID

			local nameOrderLabel = vgui.Create("DLabel", row)
			nameOrderLabel:SetFont("cwMainText")
			nameOrderLabel:SetText(L(nameOrder) or nameOrder)
			nameOrderLabel:SetDark(true)
			nameOrderLabel:Dock(LEFT)
			nameOrderLabel:SetMarginLeft(6)

			local valueLabel = vgui.Create("DLabel", row)
			valueLabel:SetFont("cwMainText")
			valueLabel:SetTextColor(COLOR_INFO)
			valueLabel:Dock(LEFT)
			valueLabel:SetMarginLeft(8)

			local function UpdateValue()
				valueLabel:SetText(tostring(self.payload[uniqueID] or 0))
				valueLabel:SizeToContents()
			end

			local subButton = vgui.Create("DImageButton", row)
			subButton:SetMaterial(Material("icon16/delete.png"))
			subButton:SetSize(16, 16)
			subButton:Dock(LEFT)
			subButton:SetMarginLeft(8)
			subButton.DoClick = function()
				local minimum = math.Round((attribute and attribute:GetMinimumRaiseAmount()) or 0)

				if ((self.payload[uniqueID] or 0) <= minimum) then
					return
				end

				self.payload[uniqueID] = self.payload[uniqueID] - 1
				surface.PlaySound(SOUND_CLICK_RELEASE)
				UpdateValue()

				if (self.UpdatePointsLine) then
					self:UpdatePointsLine()
				end
			end

			local addRow = row

			local addButton = vgui.Create("DImageButton", row)
			addButton:SetMaterial(Material("icon16/add.png"))
			addButton:SetSize(16, 16)
			addButton:Dock(LEFT)
			addButton:SetMarginLeft(8)
			addButton.DoClick = function()
				if ((self.payload[uniqueID] or 0) >= 10) then
					return
				end

				self.payload[uniqueID] = self.payload[uniqueID] + 1
				surface.PlaySound(SOUND_CLICK_RELEASE)
				UpdateValue()

				if (self.UpdatePointsLine) then
					self:UpdatePointsLine()
				end
			end

			UpdateValue()
		end
	end

	-- finalize the stage list
	local order = {"faction"}

	for category in pairs(varCategories) do
		table.insert(order, category)
	end

	if (self.attributeStage) then
		table.insert(order, "attributes")
	end

	self.stageOrder = order

	for _, name in ipairs(order) do
		table.insert(self.stages, {name = name, panel = self.stagePanels[name]})
	end
end

function PANEL:CreateStage(name)
	self.stagePanels = self.stagePanels or {}

	local form = vgui.Create("DForm", self.stageContainer)
	form:SetName(string.upper(L(name) or name))
	form:Dock(TOP)
	form:SetVisible(false)

	self.stagePanels[name] = form

	return form
end

function PANEL:FindFactionByLabel(label)
	for _, v in pairs(ix.faction.indices) do
		if (string.upper(v.name or "") == label) then
			return v
		end
	end
end

--
-- navigation contract (main panel bottom nav drives the wizard)
--
function PANEL:StartWizard()
	self.currentStage = 1
	self:ShowStage()
	self:SlideUp()

	self:GetParent().mainPanel:SetupNavigation(self)
end

function PANEL:ShowStage()
	for _, stage in ipairs(self.stages) do
		stage.panel:SetVisible(self.stages[self.currentStage] == stage)
	end
end

function PANEL:OnPrevious()
	if (self.currentStage > 1) then
		self.currentStage = self.currentStage - 1
		self:ShowStage()
	end
end

function PANEL:OnNext()
	if (self.currentStage < #self.stages) then
		self.currentStage = self.currentStage + 1
		self:ShowStage()
	else
		self:Finish()
	end
end

function PANEL:CancelToMain()
	self:SlideDown()

	local mainPanel = self:GetParent().mainPanel
	mainPanel:SetupNavigation(nil)
	mainPanel:Undim()
end

function PANEL:GetProgressStages()
	local out = {}

	for i, stage in ipairs(self.stages) do
		table.insert(out, {name = stage.name, completed = i < self.currentStage})
	end

	return out
end

function PANEL:Finish()
	if (self.awaitingResponse or self.payload.faction == nil) then
		if (self.payload.faction == nil) then
			self:GetParent():ShowNotice(3, L("faction") or "faction")
		end

		return
	end

	self.awaitingResponse = true

	timer.Create("ixCharacterCreateTimeout", 10, 1, function()
		if (IsValid(self) and self.awaitingResponse) then
			self.awaitingResponse = false
			self:SlideDown()

			self:GetParent().mainPanel:Undim()
			self:GetParent():ShowNotice(3, L("unknownError") or "unknown error")
		end
	end)

	-- helix net flow (verbatim message name and payload format)
	net.Start("ixCharacterCreate")
	net.WriteUInt(table.Count(self.payload), 8)

	for k, v in pairs(self.payload) do
		net.WriteString(k)
		net.WriteType(v)
	end

	net.SendToServer()
end

function PANEL:OnCharAuthed()
	timer.Remove("ixCharacterCreateTimeout")
	self.awaitingResponse = false

	local id = net.ReadUInt(32)
	local indices = net.ReadUInt(6)
	local charList = {}

	for _ = 1, indices do
		charList[#charList + 1] = net.ReadUInt(32)
	end

	ix.characters = charList

	self:SlideDown()

	local parent = self:GetParent()

	parent.mainPanel.loadButton:SetDisabled(#ix.characters < 1)
	parent.mainPanel:Undim()
	parent:ShowNotice(1, L("create") or "create")
end

function PANEL:OnCharAuthFailed()
	timer.Remove("ixCharacterCreateTimeout")
	self.awaitingResponse = false

	local fault = net.ReadString()
	local args = {}

	self:SlideDown()

	local parent = self:GetParent()

	parent.mainPanel:SetupNavigation(nil)
	parent.mainPanel:Undim()
	parent:ShowNotice(3, L(fault, unpack(args)))
end

net.Receive("ixCharacterAuthed", function()
	local menu = ix.gui.characterMenu

	if (IsValid(menu) and IsValid(menu.newCharacterPanel)) then
		menu.newCharacterPanel:OnCharAuthed()
	end
end)

net.Receive("ixCharacterAuthFailed", function()
	local menu = ix.gui.characterMenu

	if (IsValid(menu) and IsValid(menu.newCharacterPanel)) then
		menu.newCharacterPanel:OnCharAuthFailed()
	end
end)

function PANEL:OnSlideUp()
	self.bIsActive = true
end

function PANEL:OnSlideDown()
	self.bIsActive = false
end

function PANEL:Paint(width, height)
end

vgui.Register("ixCharMenuNew", PANEL, "ixSubpanelParent")

