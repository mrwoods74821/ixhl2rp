-- character creation, rebuilt to match Clockwork exactly (not Helix).
-- Clockwork's cwCharacterMenu is ONE full-screen panel that:
--   * draws the top gradient bar + segmented creation-progress tabs in Paint
--   * holds PREVIOUS / CANCEL / NEXT + the model as direct children
--   * positions the active stage at (ScrW*0.2, ScrH*0.2), model to its right
-- Each stage (cwCharacterStageOne..Four) is a plain EditablePanel with an
-- empty Paint, holding a cwPanelList (grunge bg) of cwBasicForm DPanelLists.
-- This panel is a clean EditablePanel: NO Helix subpanel manual-paint hijack,
-- NO dim/scale matrix. Children paint and hit-test normally.

local errorModel = "models/error.mdl"

-- creation panel
DEFINE_BASECLASS("EditablePanel")
local PANEL = {}

AccessorFunc(PANEL, "animationTime", "AnimationTime", FORCE_NUMBER)

function PANEL:Init()
	local parent = self:GetParent()

	-- full-screen like the old base did (EditablePanel defaults to a tiny size)
	self:SetSize(parent:GetSize())
	self:SetPos(0, 0)

	self.animationTime = 0.5
	self:SetMouseInputEnabled(true)
	self:SetKeyboardInputEnabled(true)

	self:ResetPayload(true)

	self.stages = {}
	self.stageIndex = 0

	-- segmented progress tabs, drawn in Paint flush at the top of the screen
	self.progressSegments = {}
	self.progressFraction = 0
	self.progressTarget = 0

	-- the four clockwork stages as plain panels (empty Paint), each holding
	-- a grunge cwPanelList of forms
	for i = 1, 4 do
		local stage = vgui.Create("EditablePanel", self)
		stage.Paint = function() end
		stage:SetVisible(false)
		stage:SetMouseInputEnabled(true)
		stage:SetKeyboardInputEnabled(true)

		stage.categoryList = vgui.Create("ixCWPanelList", stage)
		stage.categoryList:SetPadding(ix.cw.S(8))
		stage.categoryList:SetSpacing(ix.cw.S(8))

		self.stages[i] = stage
	end

	-- model preview (cwCharacterModel), sized like clockwork
	local modelSize = math.min(ScrW() * 0.5, ScrH() * 0.75)
	self.modelPreview = vgui.Create("ixModelPanel", self)
	self.modelPreview:SetModel(errorModel)
	self.modelPreview:SetSize(modelSize, modelSize)
	self.modelPreview:SetFOV(70)
	self.modelPreview:SetAlpha(0)
	self.modelPreview:SetVisible(false)
	self.modelPreview.PaintModel = self.modelPreview.Paint

	-- navigation buttons as DIRECT children of this panel (never disabled,
	-- always on top) — clockwork keeps them on the container, not a subpanel
	self.previousButton = self:AddNavButton("PREVIOUS", function() self:PreviousStage() end)
	self.cancelButton = self:AddNavButton("CANCEL", function() self:Cancel() end)
	self.nextButton = self:AddNavButton("NEXT", function() self:NextStage() end)

	-- payload hooks
	self:AddPayloadHook("model", function(value)
		local faction = ix.faction.indices[self.payload.faction]

		if (faction) then
			local model = faction:GetModels(LocalPlayer())[value]

			if (istable(model)) then
				self.modelPreview:SetModel(model[1], model[2] or 0, model[3])
			elseif (isstring(model)) then
				self.modelPreview:SetModel(model)
			end
		end

		-- re-apply the chosen skin to the new preview entity, then rebuild the
		-- forms that depend on the faction/model
		self:ApplyPreviewSkin()
		self:ApplyPreviewBodygroups()

		local stage = self.stages and self.stages[2]

		if (!stage or !stage.categoryList) then
			return
		end

		if (self.appearanceFaction != self.payload.faction) then
			-- faction changed: tear down the whole appearance block (model grid
			-- + face/glasses for multi-model factions, skin picker for the
			-- Vortigaunt) and rebuild it for the new faction
			for _, key in ipairs({"appearanceForm", "faceForm", "glassesForm", "skinForm", "storyForm"}) do
				if (IsValid(self[key])) then
					self[key]:Remove()
					self[key] = nil
				end
			end

			self.genderButtons = nil

			-- skin/face indices, story ids and glasses bodygroups are
			-- per-faction: a value carried over from another faction is
			-- meaningless (or invalid) here, so drop them all and let the
			-- new faction's forms fall back to their own defaults (citizen
			-- face 1, Vortigaunt skin 0)
			self.payload.skin = nil
			self.payload.story = nil
			self.payload.bodygroups = nil

			self:BuildAppearanceForm(stage)
			self:BuildStoryForm(stage)
		else
			-- same faction, different model: only the face/glasses forms depend
			-- on the chosen model (models expose different skin counts)
			if (IsValid(self.faceForm)) then
				self.faceForm:Remove()
				self.faceForm = nil
			end

			if (IsValid(self.glassesForm)) then
				self.glassesForm:Remove()
				self.glassesForm = nil
			end

			self:BuildFaceForm(stage)
			self:BuildGlassesForm(stage)

			-- re-add the story form so it stays at the bottom of the stage
			self:BuildStoryForm(stage)
		end

		stage.categoryList:InvalidateLayout(true)
	end)

	-- creation response handlers (helix protocol, unchanged)
	net.Receive("ixCharacterAuthed", function()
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

		if (!IsValid(self) or !IsValid(parent)) then
			return
		end

		if (LocalPlayer():GetCharacter()) then
			parent.mainPanel:Undim()
			parent:ShowNotice(2, L("charCreated"))
		elseif (id) then
			self.bMenuShouldClose = true

			net.Start("ixCharacterChoose")
				net.WriteUInt(id, 32)
			net.SendToServer()
		else
			self:SlideDown()
		end
	end)

	net.Receive("ixCharacterAuthFailed", function()
		timer.Remove("ixCharacterCreateTimeout")
		self.awaitingResponse = false

		local fault = net.ReadString()
		local args = net.ReadTable()

		self:SlideDown()

		parent.mainPanel:Undim()
		parent:ShowNotice(3, L(fault, unpack(args)))
	end)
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

function PANEL:OnSlideUp()
	self:ResetPayload()
	self:PrepareFactionDefault()

	-- faction is now the first stage of the flow: same panel style, same nav
	-- buttons, same progress tabs as every other stage
	self:BuildFactionStage()
	self:BuildDescriptionStage()
	self:BuildClassStage()
	self:BuildAttributesStage()

	self.cancelButton:SetVisible(true)
	self.nextButton:SetVisible(true)

	local available = self:GetAvailableStages()
	self:GoToStage(available[1])
end

-- make sure the payload carries a whitelisted faction before the stages
-- read it; keeps a previously chosen faction while it stays valid
function PANEL:PrepareFactionDefault()
	local current = ix.faction.indices[self.payload.faction]

	if (current && ix.faction.HasWhitelist(current.index)) then
		return
	end

	local factions = ix.factionSelect.GetDisplayFactions()
	local chosen = factions[1]

	for _, v in ipairs(factions) do
		if (v.isDefault) then
			chosen = v
			break
		end
	end

	if (chosen) then
		self:ApplyFactionSelection(chosen.index)
	end
end

-- store the chosen faction on the payload + pick a starting model
function PANEL:ApplyFactionSelection(index)
	local faction = ix.faction.indices[index]

	if (!faction) then
		return
	end

	self.payload:Set("faction", faction.index)

	local models = faction:GetModels(LocalPlayer())

	-- default to a male model; fall back to any model if none are male
	local maleIndices = {}

	for k, v in pairs(models) do
		local path = isstring(v) and v or v[1]

		if (path:find("/male_", 1, true)) then
			maleIndices[#maleIndices + 1] = k
		end
	end

	if (#maleIndices > 0) then
		self.payload:Set("model", maleIndices[math.random(1, #maleIndices)])
	else
		self.payload:Set("model", math.random(1, #models))
	end
end

-- stage one: faction. the faction arts displayed side by side, centered on
-- screen with no panels around them. hover raises opacity and size; clicking
-- a faction applies it and moves on into character creation
function PANEL:BuildFactionStage()
	local stage = self.stages[1]
	self:ClearStage(stage)
	stage.categoryList:SetVisible(false)

	if (IsValid(self.factionCarousel)) then
		self.factionCarousel:Remove()
		self.factionCarousel = nil
	end

	local factions = ix.factionSelect.GetDisplayFactions()
	self.factionFactions = factions

	if (istable(self.factionTiles)) then
		for _, tile in ipairs(self.factionTiles) do
			if (IsValid(tile)) then
				tile:Remove()
			end
		end
	end

	self.factionTiles = {}

	for _, faction in ipairs(factions) do
		local tile = vgui.Create("EditablePanel", stage)
		tile:SetMouseInputEnabled(true)
		tile.faction = faction
		tile.hoverT = 0
		tile.selected = faction.index == self.payload.faction
		tile.whitelisted = ix.faction.HasWhitelist(faction.index)
		local path = ix.factionSelect.FindFactionImage(faction.uniqueID)
		-- "mips" matters here: the arts are drawn at roughly half size and
		-- keep mipmaps so the hover scale animates smoothly. the mips
		-- variant can report power-of-two texture dimensions though
		-- (477 -> 512 etc), which warped every tile to the same width, so
		-- the true art aspect comes from the plain material handle
		tile.material = path and Material(path, "smooth mips") or false

		if (tile.material) then
			local plain = Material(path, "smooth")
			tile.aspect = plain:Width() / plain:Height()
		else
			-- portrait-ish default for factions without art
			tile.aspect = 0.5
		end

		tile.Paint = function(panel, width, height)
			local hoverT = panel.hoverT
			local alpha = 130 + 125 * hoverT

			if (panel.selected) then
				alpha = math.max(alpha, 235)
			end

			if (!panel.whitelisted) then
				-- locked factions stay visibly dimmer, hover included
				alpha = math.min(alpha, 150)
			end

			-- growth stays INSIDE the panel bounds: the panel is the image
			-- rectangle plus the hover margin, so nothing can ever be
			-- clipped at the top or bottom when a tile scales up
			local drawScale = math.min(0.88 + 0.12 * hoverT + (panel.selected and 0.06 or 0), 1)
			local dw = width * drawScale
			local dh = height * drawScale
			local x = (width - dw) * 0.5
			local y = (height - dh) * 0.5

			if (panel.material) then
				surface.SetMaterial(panel.material)
				surface.SetDrawColor(255, 255, 255, alpha)
				surface.DrawTexturedRect(x, y, dw, dh)
			else
				-- no art for this faction: its name stands in, no boxes
				surface.SetFont("ixCWFormTitle")
				surface.SetTextColor(255, 255, 255, alpha)

				local text = string.upper(panel.faction.name or "")
				local tw2, th2 = surface.GetTextSize(text)
				surface.SetTextPos((width - tw2) * 0.5, (height - th2) * 0.5)
				surface.DrawText(text)
			end

		end

		tile.Think = function(panel)
			panel.hoverT = Lerp(RealFrameTime() * 10, panel.hoverT, panel:IsHovered() and 1 or 0)
			panel:SetCursor("hand")
		end

		-- a plain EditablePanel never invokes DoClick on its own; dispatch
		-- it from the press, exactly like the checkbox widget does
		tile.OnMousePressed = function(panel, code)
			if (code == MOUSE_LEFT) then
				panel:DoClick()
				return true
			end
		end

		tile.DoClick = function()
			if (!tile.whitelisted) then
				ix.util.Notify("You are not whitelisted for the " .. (faction.name or "chosen") .. " faction.")
				return
			end

			self:ApplyFactionSelection(faction.index)

			for _, other in ipairs(self.factionTiles) do
				other.selected = false
			end

			tile.selected = true

			local available = self:GetAvailableStages()
			self:GoToStage(available[2] or available[1])
		end

		self.factionTiles[#self.factionTiles + 1] = tile
	end
end

-- side-by-side row of faction arts centered in the stage
-- row of faction arts centered on screen. tile columns sit on the same
-- 20%-of-screen x grid the PREVIOUS/CANCEL/NEXT buttons use, so the arts
-- line up with the button row; tiles are as large as the column spacing
-- and the stage height allow
-- row of faction arts centered on screen. every tile has the exact aspect
-- of its art, so the clickable button and the visible image are the same
-- rectangle. the shared row height is as large as the stage and the total
-- row width allow
function PANEL:LayoutFactionTiles(width, height)
	if (!istable(self.factionTiles)) then
		return
	end

	local n = #self.factionTiles

	if (n == 0) then
		return
	end

	local gap = ix.cw.S(160)
	local aspects = 0

	for _, tile in ipairs(self.factionTiles) do
		aspects = aspects + (tile.aspect or 0.5)
	end

	local rowHeight = math.min(height * 0.86, (width - gap * (n - 1)) / aspects)
	local x = (width - (rowHeight * aspects + gap * (n - 1))) * 0.5
	local y = (height - rowHeight) * 0.5

	for _, tile in ipairs(self.factionTiles) do
		local tileWidth = rowHeight * (tile.aspect or 0.5)

		tile:SetSize(tileWidth, rowHeight)
		tile:SetPos(x, y)
		x = x + tileWidth + gap
	end
end

function PANEL:OnSlideDown()
	self.previousButton:SetVisible(false)
	self.cancelButton:SetVisible(false)
	self.nextButton:SetVisible(false)
	self.modelPreview:SetAlpha(0)

	for _, stage in ipairs(self.stages) do
		stage:SetVisible(false)
	end
end

-- clear a stage's list
function PANEL:ClearStage(stage)
	stage.categoryList:Clear()
end

-- clockwork OpenPanel: active stage at (ScrW*0.2, ScrH*0.2), 11% under 768px
function PANEL:LayoutStage(stage)
	local scrW, scrH = ScrW(), ScrH()
	local y = scrH < 768 and scrH * 0.11 or scrH * 0.2
	local cap = (self.stageIndex == 2) and scrH * 0.5 or scrH * 0.6

	-- faction stage: a transparent full-width row; the arts are laid out by
	-- LayoutFactionTiles, nothing else is on this stage
	if (stage == self.stages[1]) then
		local stageW, stageH = scrW * 0.9, scrH * 0.62

		stage:SetSize(stageW, stageH)
		stage:SetPos(scrW * 0.05, y)
		stage.categoryList:SetVisible(false)
		self:LayoutFactionTiles(stageW, stageH)

		return
	end

	-- size to the list content, capped like clockwork (0.6 / 0.5 screen)
	stage.categoryList:InvalidateLayout(true)
	local contentTall = stage.categoryList.pnlCanvas:GetTall() + ix.cw.S(8)

	stage:SetSize(ix.cw.S(512), math.min(contentTall, cap))
	stage:SetPos(scrW * 0.2, y)
	stage.categoryList:StretchToParent(0, 0, 0, 0)
end

function PANEL:GetActiveStage()
	return self.stages[self.stageIndex]
end

function PANEL:GetAvailableStages()
	-- order: FACTION (1), BIOGRAPHY (2), ATTRIBUTES (4), CONFIRMATION (3);
	-- confirmation is always present.
	local available = {1, 2}

	local maximum = hook.Run("GetDefaultAttributePoints", LocalPlayer(), self.payload) or 10

	if (maximum > 0 and !table.IsEmpty(ix.attributes.list)) then
		available[#available + 1] = 4
	end

	available[#available + 1] = 3

	return available
end

function PANEL:GoToStage(index)
	local stage = self.stages[index]

	if (!stage) then
		return
	end

	self.stageIndex = index

	-- rebuild the confirmation summary on entry so it reflects the latest
	-- name/description/attributes the user just chose
	if (index == 3) then
		self:BuildClassStage()
	end

	for i, stagePanel in ipairs(self.stages) do
		stagePanel:SetVisible(i == index)
	end

	self:LayoutStage(stage)

	-- progress tabs rebuilt from the available stages
	local available = self:GetAvailableStages()
	self.progressSegments = {}

	local names = {"FACTION", "BIOGRAPHY", "CONFIRMATION", "ATTRIBUTES"}
	local position = 1

	for i, stageNum in ipairs(available) do
		self.progressSegments[#self.progressSegments + 1] = names[stageNum]

		if (stageNum == index) then
			position = i
		end
	end

	self.progressTarget = position / math.max(#self.progressSegments, 1)

	-- hide previous when there is no earlier stage; next stays visible on
	-- the last stage because it submits the character
	self.previousButton:SetVisible(available[1] != index)

	-- the faction stage is only left by clicking a faction art: NEXT must
	-- not skip the selection. it returns on every other stage (and submits
	-- on the confirmation stage).
	self.nextButton:SetVisible(index != 1)
	self.nextButton:SetDisabled(false)

	self:UpdateModelPreview()
end

-- model to the right of the form column, vertically centered on the SCREEN
-- (fixed across stages so it never jumps when stage heights change);
-- hidden on short screens
function PANEL:UpdateModelPreview()
	local scrW, scrH = ScrW(), ScrH()
	local stage = self:GetActiveStage()

	-- the faction stage shows the faction art instead of the model preview.
	-- the panel must actually be hidden: an alpha-0 ixModelPanel still
	-- swallows mouse input, and at its default (0, 0) it sat over the
	-- leftmost faction tile and made citizen unclickable
	if (scrH < 768 or !stage or !self.payload.model or self.stageIndex == 1) then
		self.modelPreview:SetAlpha(0)
		self.modelPreview:SetVisible(false)
		return
	end

	local size = math.min(scrW * 0.5, scrH * 0.75)
	self.modelPreview:SetSize(size, size)

	local x = stage.x + stage:GetWide() - ix.cw.S(16)
	local y = scrH * 0.5 - size * 0.5

	self.modelPreview:SetPos(x, y)
	self.modelPreview:SetVisible(true)
	self.modelPreview:SetAlpha(255)
end

function PANEL:NextStage()
	local stageNames = {"faction", "description", "class", "attributes"}
	local category = stageNames[self.stageIndex]

	if (category == "description" and !self:VerifyProgression("description")) then
		return
	end

	local available = self:GetAvailableStages()

	for i, stageNum in ipairs(available) do
		if (stageNum == self.stageIndex) then
			if (available[i + 1]) then
				self:GoToStage(available[i + 1])
			else
				self:SendPayload()
			end

			return
		end
	end
end

function PANEL:PreviousStage()
	local available = self:GetAvailableStages()

	for i, stageNum in ipairs(available) do
		if (stageNum == self.stageIndex and available[i - 1]) then
			self:GoToStage(available[i - 1])
			return
		end
	end
end

function PANEL:Cancel()
	self:SlideDown()
	self:GetParent().mainPanel:Undim()
end

-- stage two: name, physical description, appearance (cwCharacterStageTwo)
function PANEL:BuildDescriptionStage()
	local stage = self.stages[2]
	self:ClearStage(stage)

	local faction = ix.faction.indices[self.payload.faction]

	if (!faction) then
		return
	end

	-- name form
	local nameForm = vgui.Create("ixCWBasicForm")
	nameForm:SetAutoSize(true)
	nameForm:SetPadding(ix.cw.S(8))
	nameForm:SetSpacing(ix.cw.S(8))
	nameForm:SetText("NAME")
	nameForm:Help("Write your character's full name.")

	local nameEntry = nameForm:TextEntry()
	nameEntry:SetUpdateOnType(true)
	nameEntry.OnValueChange = function(_, text)
		self.payload:Set("name", text)
	end

	local nameVar = ix.char.vars.name

	if (nameVar and nameVar.OnPostSetup) then
		nameVar:OnPostSetup(nameEntry, self.payload)
	end

	stage.categoryList:AddItem(nameForm)

	-- physical description form
	local descForm = vgui.Create("ixCWBasicForm")
	descForm:SetAutoSize(true)
	descForm:SetPadding(ix.cw.S(8))
	descForm:SetSpacing(ix.cw.S(8))
	descForm:SetText("DESCRIPTION")
	descForm:Help("Write a physical description for your character in full English.")

	local descEntry = descForm:TextEntry()
	descEntry:SetMultiline(true)
	descEntry:SetTall(ix.cw.S(64))
	descEntry:SetUpdateOnType(true)
	descEntry.OnValueChange = function(_, text)
		self.payload:Set("description", text)
	end

	local descVar = ix.char.vars.description

	if (descVar and descVar.OnPostSetup) then
		descVar:OnPostSetup(descEntry, self.payload)
	end

	-- the var's OnPostSetup forces ixMenuButtonFont and doubles the height;
	-- re-apply the smaller readable font and a compact height after it
	descEntry:SetFont("ixCWInputSmall")
	descEntry:SetTall(ix.cw.S(64))

	stage.categoryList:AddItem(descForm)

	-- relocation form: which city the character was relocated from
	local relocationForm = vgui.Create("ixCWBasicForm")
	relocationForm:SetAutoSize(true)
	relocationForm:SetPadding(ix.cw.S(8))
	relocationForm:SetSpacing(ix.cw.S(8))
	relocationForm:SetText("RELOCATION")
	relocationForm:Help("Select the city your character was relocated from.")

	local cityCombo = relocationForm:ComboBox("City")

	for _, v in ipairs(ix.cw.relocationCities) do
		cityCombo:AddChoice("City " .. v.city .. " (" .. v.location .. ")", v.city)
	end

	cityCombo.OnSelect = function(_, _, _, data)
		self.payload:Set("relocation", data)
	end

	stage.categoryList:AddItem(relocationForm)

	-- appearance block: model grid + gender toggle + face/glasses for
	-- multi-model factions; the skin picker for the Vortigaunt
	self:BuildAppearanceForm(stage)

	-- story path last, at the bottom of the stage; only factions with
	-- registered story options build anything
	self:BuildStoryForm(stage)
end

-- the appearance block of stage two. Built with the rest of the stage on
-- slide-up, and rebuilt on its own whenever the faction changes (model
-- payload hook).
function PANEL:BuildAppearanceForm(stage)
	local faction = ix.faction.indices[self.payload.faction]

	if (!faction) then
		return
	end

	self.appearanceFaction = self.payload.faction

	local models = faction:GetModels(LocalPlayer())

	-- Vortigaunt: one model, no gender, and the appearance choice is the
	-- model's skin itself
	if (self:IsVortigauntCreation()) then
		self:BuildSkinForm(stage)
		return
	end

	if (#models > 1) then
		local appearanceForm = vgui.Create("ixCWBasicForm")
		self.appearanceForm = appearanceForm
		appearanceForm:SetAutoSize(true)
		appearanceForm:SetPadding(ix.cw.S(8))
		appearanceForm:SetSpacing(ix.cw.S(8))
		appearanceForm:SetText("APPEARANCE")
		appearanceForm:Help("Select a model for your character.")

		-- split the faction's models by gender (path prefix), keeping each
		-- model's index into the full list so the payload stays valid
		local genderModels = {male = {}, female = {}}
		local hasGender = false

		for k, v in SortedPairs(models) do
			local path = isstring(v) and v or v[1]
			local gender = path:find("/female_", 1, true) and "female"
				or path:find("/male_", 1, true) and "male"

			if (gender) then
				hasGender = true
				genderModels[gender][k] = v
			end
		end

		self.modelIcons = {}
		self.modelGender = {}

		-- gender toggle (only when the faction offers both)
		if (hasGender and !table.IsEmpty(genderModels.male) and !table.IsEmpty(genderModels.female)) then
			local toggleRow = vgui.Create("DPanel")
			toggleRow:SetPaintBackground(false)
			toggleRow:SetTall(ix.cw.S(32))

			local maleButton = toggleRow:Add("ixCWLabelButton")
			maleButton:SetText("Male")
			maleButton:SizeToContents()
			maleButton:Dock(LEFT)
			maleButton:DockMargin(0, 0, ix.cw.S(24), 0)

			local femaleButton = toggleRow:Add("ixCWLabelButton")
			femaleButton:SetText("Female")
			femaleButton:SizeToContents()
			femaleButton:Dock(LEFT)

			appearanceForm:AddItem(toggleRow)

			self.genderButtons = {male = maleButton, female = femaleButton}
		end

		local modelItemsList = vgui.Create("DPanelList")
		modelItemsList:SetPadding(ix.cw.S(4))
		modelItemsList:SetSpacing(ix.cw.S(16))
		-- size to content so the complexion form sits directly under the
		-- icons with the same tight gap for both genders (male 2 rows,
		-- female 1). no internal scrollbar and no fixed height, so female
		-- never gets a blank band between its icons and the face picker.
		modelItemsList:SetAutoSize(true)
		modelItemsList:EnableHorizontal(true)
		modelItemsList:EnableVerticalScrollbar(false)

		appearanceForm:AddItem(modelItemsList)
		self.modelItemsList = modelItemsList

		for k, v in SortedPairs(models) do
			local icon = vgui.Create("ixCWSpawnIcon")
			icon:SetSize(ix.cw.S(64), ix.cw.S(128))

			if (isstring(v)) then
				icon:SetModel(v)
			else
				icon:SetModel(v[1], v[2] or 0, v[3])
			end

			icon.DoClick = function()
				for _, other in pairs(self.modelIcons) do
					other:SetSelectedColor(nil)
				end

				icon:SetSelectedColor(ix.cw.information)
				self.payload:Set("model", k)
				self:UpdateModelPreview()
			end

			modelItemsList:AddItem(icon)
			self.modelIcons[k] = icon

			local path = isstring(v) and v or v[1]
			self.modelGender[k] = path:find("/female_", 1, true) and "female"
				or path:find("/male_", 1, true) and "male"
		end

		-- show only the selected gender's models; indices stay intact
		self.SetGender = function(this, gender)
			this.gender = gender

			for k, icon in pairs(this.modelIcons) do
				icon:SetVisible(!this.modelGender[k] or this.modelGender[k] == gender)
			end

			if (this.genderButtons) then
				this.genderButtons.male:SetTextColor(gender == "male" and ix.cw.information or color_white)
				this.genderButtons.female:SetTextColor(gender == "female" and ix.cw.information or color_white)
			end

			-- keep the selection on a visible model
			local selected = this.payload.model

			if (!selected or (this.modelGender[selected] and this.modelGender[selected] != gender)) then
				for k, icon in pairs(this.modelIcons) do
					if (this.modelGender[k] == gender) then
						for _, other in pairs(this.modelIcons) do
							other:SetSelectedColor(nil)
						end

						icon:SetSelectedColor(ix.cw.information)
						this.payload:Set("model", k)
						this:UpdateModelPreview()
						break
					end
				end
			end

			if (IsValid(this.modelItemsList)) then
				this.modelItemsList:InvalidateLayout(true)
				-- the grid auto-sizes to the visible gender's row count, but
				-- SetTall only marks the panel itself for layout, never its
				-- parent. walk the ancestor chain (grid -> appearance form ->
				-- category list) so each re-measures the new height and the
				-- docked complexion form below moves up. without this the form
				-- keeps the taller male (2-row) height after switching to
				-- female (1 row), leaving a blank band above the face picker.
				local pnl = this.modelItemsList
				while (IsValid(pnl)) do
					pnl:InvalidateParent(true)
					pnl = pnl:GetParent()
				end
			end
		end

		if (self.genderButtons) then
			self.genderButtons.male.DoClick = function()
				self:SetGender("male")
			end

			self.genderButtons.female.DoClick = function()
				self:SetGender("female")
			end

			-- keep the active gender amber even after hover exits
			for gender, button in pairs(self.genderButtons) do
				button.OnCursorExited = function(this)
					this:SetTextColor(self.gender == gender and ix.cw.information or color_white)
				end

				button.OnMouseReleased = function(this)
					this:SetTextColor(self.gender == gender and ix.cw.information or color_white)
				end
			end
		end

		-- initial gender from the current payload model, else male
		local initialGender = "male"

		if (self.payload.model and self.modelGender[self.payload.model]) then
			initialGender = self.modelGender[self.payload.model]
		elseif (table.IsEmpty(genderModels.male)) then
			initialGender = "female"
		end

		if (hasGender) then
			self:SetGender(initialGender)
		elseif (self.payload.model and self.modelIcons[self.payload.model]) then
			self.modelIcons[self.payload.model]:SetSelectedColor(ix.cw.information)
		end

		stage.categoryList:AddItem(appearanceForm)

		-- complexion (face skin) selection
		self:BuildFaceForm(stage)

		-- glasses selection: a tick box asking whether the character
		-- requires glasses (stored as glasses submodel 1 when ticked)
		self:BuildGlassesForm(stage)
	end
end

-- story form: the narrative path recorded at creation. only factions with
-- entries in ix.cw.storyOptions (Citizen, Vortigaunt) build anything. each
-- option is a clickable row: amber boxed title when selected, wrapped
-- description below. the chosen id goes out as the "story" payload key and
-- persists to the data column (see the story char var in sh_plugin.lua).
function PANEL:BuildStoryForm(stage)
	if (IsValid(self.storyForm)) then
		self.storyForm:Remove()
		self.storyForm = nil
		self.storyRows = nil
	end

	local options = ix.cw.GetStoryOptions(self.payload.faction)

	if (!options) then
		return
	end

	-- keep the selection valid for this faction; a story id carried over
	-- from another faction is dropped in favor of the first option
	local selected

	for _, option in ipairs(options) do
		if (option.id == self.payload.story) then
			selected = option.id
			break
		end
	end

	if (!selected) then
		selected = options[1].id
		self.payload:Set("story", selected)
	end

	local form = vgui.Create("ixCWBasicForm")
	form:SetAutoSize(true)
	form:SetPadding(ix.cw.S(8))
	form:SetSpacing(ix.cw.S(6))
	form:SetText("STORY")
	form:Help("Decide the path your character starts on.")

	self.storyForm = form
	self.storyRows = {}

	local titleFont = "ixCWFormLabel"
	local descFont = "ixCWStoryDesc"
	local titleH = draw.GetFontHeight(titleFont)
	local descH = draw.GetFontHeight(descFont)

	for _, option in ipairs(options) do
		local row = vgui.Create("DButton")
		row:SetText("")
		row.option = option
		row.selected = option.id == selected
		row.lines = nil

		local function wrap(width)
			local lines = {}
			local current = ""

			surface.SetFont(descFont)

			for word in option.description:gmatch("%S+") do
				local test = (current == "" and word) or (current .. " " .. word)

				if (surface.GetTextSize(test) > width and current != "") then
					lines[#lines + 1] = current
					current = word
				else
					current = test
				end
			end

			if (current != "") then
				lines[#lines + 1] = current
			end

			return lines
		end

		function row:PerformLayout()
			local lines = wrap(math.max(self:GetWide(), 100) - ix.cw.S(24))
			local tall = ix.cw.S(8) + titleH + ix.cw.S(5) + #lines * descH + ix.cw.S(8)

			self.lines = lines

			if (self:GetTall() != tall) then
				self:SetTall(tall)

				local parent = self:GetParent()

				while (IsValid(parent)) do
					parent:InvalidateParent(true)
					parent = parent:GetParent()
				end
			end
		end

		function row:Paint(width, height)
			local accent = ix.cw.information

			if (self.selected) then
				surface.SetDrawColor(accent.r, accent.g, accent.b, 26)
				surface.DrawRect(0, 0, width, height)

				surface.SetDrawColor(accent.r, accent.g, accent.b, 160)
				surface.DrawRect(0, 0, width, 1)
				surface.DrawRect(0, height - 1, width, 1)
				surface.DrawRect(0, 0, 1, height)
				surface.DrawRect(width - 1, 0, 1, height)
			end

			local x = ix.cw.S(10)
			local y = ix.cw.S(8)

			draw.SimpleText(self.option.name, titleFont, x, y, self.selected and accent or color_white, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

			y = y + titleH + ix.cw.S(5)

			surface.SetFont(descFont)

			local alpha = (self.selected or self:IsHovered()) and 215 or 165

			for _, line in ipairs(self.lines or {}) do
				surface.SetTextColor(255, 255, 255, alpha)
				surface.SetTextPos(x, y)
				surface.DrawText(line)

				y = y + descH
			end

			return true
		end

		function row:Think()
			self:SetCursor(self:IsHovered() and "hand" or "arrow")
		end

		-- closure form: self stays the creation panel, row/option captured
		row.DoClick = function()
			for _, other in ipairs(self.storyRows) do
				other.selected = false
			end

			row.selected = true
			self.payload:Set("story", option.id)
			self:RefreshStoryPreviews()
		end

		self.storyRows[#self.storyRows + 1] = row
		form:AddItem(row)
	end

	stage.categoryList:AddItem(form)

	-- the story default may have just been set; sync the previews
	self:RefreshStoryPreviews()
end

-- the Vortigaunt faction creates with a single model: no gender selection,
-- no model grid; the appearance choice is the model's skin (skin 0 and
-- skin 1 on models/vectorerror/vortigaunt/vortigaunt.mdl). Detected by
-- faction index so every other faction keeps its existing appearance UI.
function PANEL:IsVortigauntCreation()
	local faction = ix.faction.indices[self.payload.faction]

	return faction != nil and FACTION_VORTIGAUNT != nil and faction.index == FACTION_VORTIGAUNT
end

-- Vortigaunt appearance form: one live preview per skin the model exposes
-- (0 through SkinCount-1), full-body framing since the skins recolor the
-- whole model. The chosen index goes out as the "skin" payload key, which
-- desolation-derma's skin char var persists to the data column; sv_hooks
-- and the clothing plugin re-apply it on spawn.
function PANEL:BuildSkinForm(stage)
	if (IsValid(self.skinForm)) then
		self.skinForm:Remove()
		self.skinForm = nil
	end

	local entity = IsValid(self.modelPreview) and self.modelPreview.Entity

	if (!IsValid(entity)) then
		return
	end

	local modelPath = self:GetSelectedModelPath()

	if (!modelPath) then
		return
	end

	local skinCount = entity:SkinCount()

	if (skinCount < 2) then
		return
	end

	local form = vgui.Create("ixCWBasicForm")
	form:SetAutoSize(true)
	form:SetPadding(ix.cw.S(8))
	form:SetSpacing(ix.cw.S(8))
	form:SetText("APPEARANCE")
	form:Help("Select your character's skin.")

	local list = vgui.Create("DPanelList")
	list:SetPadding(ix.cw.S(4))
	list:SetSpacing(ix.cw.S(8))
	list:SetAutoSize(true)
	list:EnableHorizontal(true)
	list:EnableVerticalScrollbar(false)
	form:AddItem(list)

	self.skinPreviews = {}

	for skin = 0, skinCount - 1 do
		local preview = vgui.Create("ixCWOptionPreview")
		list:AddItem(preview)
		preview.skinIndex = skin
		preview:SetupOption(modelPath, skin, self:GetStoryBodygroups())

		preview.DoClick = function()
			for _, other in pairs(self.skinPreviews) do
				other:SetSelectedColor(nil)
			end

			preview:SetSelectedColor(ix.cw.information)
			self.payload:Set("skin", skin)
			self:ApplyPreviewSkin()
		end

		self.skinPreviews[skin + 1] = preview
	end

	-- skin 0 is the default; keep the stored choice inside this model's
	-- skins (a face skin picked on another faction may not exist here)
	local current = math.Clamp(self.payload.skin or 0, 0, skinCount - 1)

	if (self.payload.skin != current) then
		self.payload:Set("skin", current)
		self:ApplyPreviewSkin()
	end

	if (self.skinPreviews[current + 1]) then
		self.skinPreviews[current + 1]:SetSelectedColor(ix.cw.information)
	end

	self.skinForm = form
	stage.categoryList:AddItem(form)
end

-- apply the chosen skin (face) to the live model preview entity
function PANEL:ApplyPreviewSkin()
	local entity = IsValid(self.modelPreview) and self.modelPreview.Entity

	if (!IsValid(entity)) then
		return
	end

	entity:SetSkin(self.payload.skin or 0)
end

-- current selected model path (for building option previews)
function PANEL:GetSelectedModelPath()
	local faction = ix.faction.indices[self.payload.faction]

	if (!faction or !self.payload.model) then
		return nil
	end

	local model = faction:GetModels(LocalPlayer())[self.payload.model]

	if (istable(model)) then
		return model[1]
	elseif (isstring(model)) then
		return model
	end

	return nil
end

-- complexion form: always six face slots. the vectorerror citizens lay their
-- skins out as [base map] + 4 eye colors x N faces, so the distinct faces live
-- at skin indices 1..N (first eye-color block). models with fewer than six
-- face textures (kim/lakeetra have 5) wrap the extra slots back onto face 1.
-- click a preview to select.
function PANEL:BuildFaceForm(stage)
	local entity = IsValid(self.modelPreview) and self.modelPreview.Entity

	if (!IsValid(entity)) then
		return
	end

	local modelPath = self:GetSelectedModelPath()

	if (!modelPath) then
		self.faceForm = nil
		return
	end

	-- distinct faces = (total skins - 1 base) / 4 eye colors
	local faceCount = math.floor((entity:SkinCount() - 1) / 4)

	if (faceCount < 1) then
		self.faceForm = nil
		return
	end

	local form = vgui.Create("ixCWBasicForm")
	form:SetAutoSize(true)
	form:SetPadding(ix.cw.S(8))
	form:SetSpacing(ix.cw.S(8))
	form:SetText("COMPLEXION")
	form:Help("Select your character's face.")

	local list = vgui.Create("DPanelList")
	list:SetPadding(ix.cw.S(4))
	list:SetSpacing(ix.cw.S(8))
	list:SetAutoSize(true)
	list:EnableHorizontal(true)
	list:EnableVerticalScrollbar(false)
	form:AddItem(list)

	self.facePreviews = {}

	-- one slot per distinct face. the vectorerror citizens lay skins out as
	-- [base] + 4 eye-color blocks of N faces, so face k lives at skin k
	-- (first eye-color block). models with fewer than six faces wrap the
	-- extra slots back onto face 1; models with more (e.g. an added donor
	-- complexion) get a slot for every face so none is hidden.
	local slotCount = math.max(6, faceCount)

	for slot = 1, slotCount do
		local skinIndex = ((slot - 1) % faceCount) + 1

		local preview = vgui.Create("ixCWOptionPreview")
		list:AddItem(preview)
		preview:SetupOption(modelPath, skinIndex, nil, "head")

		preview.DoClick = function()
			for _, other in pairs(self.facePreviews) do
				other:SetSelectedColor(nil)
			end

			preview:SetSelectedColor(ix.cw.information)
			self.payload:Set("skin", skinIndex)
			self:ApplyPreviewSkin()
		end

		self.facePreviews[slot] = preview
	end

	-- keep the selection on a valid face skin for this model
	local current = math.Clamp(self.payload.skin or 1, 1, faceCount)

	if (self.payload.skin != current) then
		self.payload:Set("skin", current)
		self:ApplyPreviewSkin()
	end

	-- highlight the slot showing the selected face
	local currentSlot = ((current - 1) % slotCount) + 1

	if (self.facePreviews[currentSlot]) then
		self.facePreviews[currentSlot]:SetSelectedColor(ix.cw.information)
	end

	self.faceForm = form
	stage.categoryList:AddItem(form)
end

-- apply the chosen creation bodygroups (glasses) to the live preview entity
-- bodygroups prescribed by the currently selected story option (collar and
-- shackles for an enslaved Vortigaunt), or nil when no story prescribes a
-- look
function PANEL:GetStoryBodygroups()
	local options = ix.cw.GetStoryOptions(self.payload.faction)

	if (options) then
		for _, option in ipairs(options) do
			if (option.id == self.payload.story and istable(option.bodygroups)) then
				return option.bodygroups
			end
		end
	end
end

-- push the story's bodygroups through to every live preview: the big model
-- panel and the per-skin thumbnails
function PANEL:RefreshStoryPreviews()
	self:ApplyPreviewBodygroups()

	local groups = self:GetStoryBodygroups()
	local modelPath = self:GetSelectedModelPath()

	if (modelPath and self.skinPreviews) then
		for _, preview in pairs(self.skinPreviews) do
			if (IsValid(preview) and preview.skinIndex) then
				preview:SetupOption(modelPath, preview.skinIndex, groups)
			end
		end
	end
end

function PANEL:ApplyPreviewBodygroups()
	local entity = IsValid(self.modelPreview) and self.modelPreview.Entity

	if (!IsValid(entity)) then
		return
	end

	-- a story's prescribed bodygroups win over the payload's (the glasses
	-- checkbox never shows for story-restraint factions, and a carried-over
	-- value is cleared on faction change)
	local groups = self:GetStoryBodygroups() or self.payload.bodygroups or {}

	for i = 0, entity:GetNumBodyGroups() - 1 do
		entity:SetBodygroup(i, groups[i] or 0)
	end
end

-- glasses form: a single tick box asking whether the character requires
-- glasses. ticking it stores glasses submodel 1 in payload.bodygroups (the
-- framework persists it as character "groups" data); the clothing plugin
-- outfits the standard glasses item on creation and the eyesight blur reads
-- the same value: no glasses on = blurry for glasses-wearers, glasses on =
-- blurry for everyone else.
function PANEL:BuildGlassesForm(stage)
	if (IsValid(self.glassesForm)) then
		self.glassesForm:Remove()
		self.glassesForm = nil
	end

	local entity = IsValid(self.modelPreview) and self.modelPreview.Entity

	if (!IsValid(entity)) then
		return
	end

	-- locate the glasses bodygroup by name
	local groupId = nil

	for i = 0, entity:GetNumBodyGroups() - 1 do
		local name = entity:GetBodygroupName(i)

		if (name and name:lower():find("glasses", 1, true)) then
			groupId = i
			break
		end
	end

	if (groupId == nil) then
		return
	end

	if (entity:GetBodygroupCount(groupId) <= 1) then
		return
	end

	local form = vgui.Create("ixCWBasicForm")
	form:SetAutoSize(true)
	form:SetPadding(ix.cw.S(8))
	form:SetSpacing(ix.cw.S(8))
	form:SetText("EYESIGHT")
	form:Help("Your character starts with glasses. Vision blurs without them.")

	self.payload.bodygroups = self.payload.bodygroups or {}

	local checkbox = vgui.Create("DCheckBoxLabel")
	checkbox:SetText("Requires glasses")
	checkbox:SetFont("ixCWFormLabel")
	checkbox:SetTextColor(ix.cw.formHelp)
	checkbox:SetValue((self.payload.bodygroups[groupId] or 0) > 0)
	checkbox:SizeToContents()
	checkbox:DockMargin(8, 0, 8, 8)

	checkbox.OnChange = function(_, bChecked)
		self.payload.bodygroups[groupId] = bChecked and 1 or 0
		self.payload:Set("bodygroups", self.payload.bodygroups)
		self:ApplyPreviewBodygroups()
	end

	form:AddItem(checkbox)

	-- keep the stored selection valid for this model and show it on the preview
	local current = math.Clamp(self.payload.bodygroups[groupId] or 0, 0, entity:GetBodygroupCount(groupId) - 1)
	self.payload.bodygroups[groupId] = current
	self.payload:Set("bodygroups", self.payload.bodygroups)
	self:ApplyPreviewBodygroups()

	self.glassesForm = form
	stage.categoryList:AddItem(form)
end

-- stage three: confirmation summary of everything chosen (replaces the
-- preferred-role/class picker; class is set silently to the faction default)
function PANEL:BuildClassStage()
	local stage = self.stages[3]
	self:ClearStage(stage)

	local faction = ix.faction.indices[self.payload.faction]

	if (!faction) then
		return
	end

	-- silently select the faction's default class (no in-menu role choice;
	-- civil worker's union etc. is handled in-game)
	if (!self.payload.class) then
		for _, v in pairs(ix.class.list) do
			if (v.faction == faction.index and v.isDefault) then
				self.payload:Set("class", v.index)
				break
			end
		end
	end

	local form = vgui.Create("ixCWBasicForm")
	form:SetAutoSize(true)
	form:SetPadding(ix.cw.S(8))
	form:SetSpacing(ix.cw.S(8))
	form:SetText("CONFIRMATION")
	form:Help("Review your character before finishing. Press NEXT to create them.")

	-- helper: a yellow label row with a white value beneath it
	local function addField(labelText, valueText)
		local label = vgui.Create("DLabel")
		label:SetText(labelText:utf8upper())
		label:SetFont("ixCWFormLabel")
		label:SetTextColor(ix.cw.formColor)
		label:SizeToContents()
		form:AddItem(label)

		local value = vgui.Create("DLabel")
		value:SetText(valueText or "")
		value:SetFont("ixCWInput")
		value:SetTextColor(color_white)
		value:SetWrap(true)
		value:SetAutoStretchVertical(true)
		value:SetTextInset(ix.cw.S(8), 0)
		form:AddItem(value)
		value:InvalidateLayout(true)
	end

	-- name
	addField("Name", self.payload.name or "")

	-- faction
	addField("Faction", L(faction.name) or faction.name or "")

	-- description
	addField("Description", self.payload.description or "")

	-- relocation city
	local cityText = "None"

	if (self.payload.relocation) then
		for _, v in ipairs(ix.cw.relocationCities or {}) do
			if (v.city == self.payload.relocation) then
				cityText = "City " .. v.city .. " (" .. v.location .. ")"
				break
			end
		end
	end

	addField("Relocation", cityText)

	-- appearance: gender + face for multi-model factions; the chosen skin
	-- index (0 or 1) for the Vortigaunt
	local modelPath = self:GetSelectedModelPath() or ""

	if (self:IsVortigauntCreation()) then
		addField("Appearance", "Skin " .. (self.payload.skin or 0))
	else
		local gender = modelPath:find("/female_", 1, true) and "Female" or "Male"
		addField("Appearance", gender)

		-- complexion (skin index, 1-based for display)
		addField("Complexion", "Face " .. ((self.payload.skin or 1)))
	end

	-- story path: only factions with story options show this row
	local storyOptions = ix.cw.GetStoryOptions(self.payload.faction)

	if (storyOptions) then
		local storyName = "None"

		for _, option in ipairs(storyOptions) do
			if (option.id == self.payload.story) then
				storyName = option.name
				break
			end
		end

		addField("Story", storyName)
	end

	-- attributes (only those with points spent)
	local attrLines = {}

	for k, v in SortedPairsByMemberValue(ix.attributes.list, "name") do
		local points = (self.payload.attributes or {})[k] or 0

		if (points > 0) then
			attrLines[#attrLines + 1] = L(v.name) .. ": " .. points
		end
	end

	addField("Attributes", #attrLines > 0 and table.concat(attrLines, "\n") or "None")

	stage.categoryList:AddItem(form)
end

-- stage four: attributes (cwCharacterStageFour)
function PANEL:BuildAttributesStage()
	local stage = self.stages[4]
	self:ClearStage(stage)

	local maximum = hook.Run("GetDefaultAttributePoints", LocalPlayer(), self.payload) or 10

	if (maximum < 1 or table.IsEmpty(ix.attributes.list)) then
		return
	end

	local form = vgui.Create("ixCWBasicForm")
	form:SetAutoSize(true)
	form:SetPadding(ix.cw.S(8))
	form:SetSpacing(ix.cw.S(8))
	form:SetText("ATTRIBUTES")

	self.payload.attributes = {}

	local total = 0
	local helpText = form:Help("You can spend " .. maximum .. " more point(s).")

	for k, v in SortedPairsByMemberValue(ix.attributes.list, "name") do
		self.payload.attributes[k] = 0

		local row = vgui.Create("ixCWAttributeRow")
		-- bar fills against the full attribute scale (maxAttributes, default
		-- 100) so each point is a small increment; the creation budget still
		-- limits clicks via OnChanged below
		row:SetMax(v.maxValue or ix.config.Get("maxAttributes", 100))
		row:SetText(L(v.name))
		row:SetAttribute(k)
		row:SetReadOnly(v.noStartBonus)
		row.OnChanged = function(_, difference)
			if (total + difference > maximum) then
				return false
			end

			total = total + difference
			self.payload.attributes[k] = self.payload.attributes[k] + difference
			helpText:SetText("You can spend " .. (maximum - total) .. " more point(s).")
		end

		form:AddItem(row)
	end

	stage.categoryList:AddItem(form)
end

-- payload plumbing (helix, unchanged)
function PANEL:SendPayload()
	if (self.awaitingResponse or !self:VerifyProgression()) then
		return
	end

	self.awaitingResponse = true

	timer.Create("ixCharacterCreateTimeout", 10, 1, function()
		if (IsValid(self) and self.awaitingResponse) then
			local parent = self:GetParent()

			self.awaitingResponse = false
			self:SlideDown()

			parent.mainPanel:Undim()
			parent:ShowNotice(3, L("unknownError"))
		end
	end)

	self.payload:Prepare()

	net.Start("ixCharacterCreate")
	net.WriteUInt(table.Count(self.payload), 8)

	for k, v in pairs(self.payload) do
		net.WriteString(k)
		net.WriteType(v)
	end

	net.SendToServer()
end

function PANEL:ResetPayload(bWithHooks)
	if (bWithHooks) then
		self.hooks = {}
	end

	self.payload = {}

	function self.payload.Set(payload, key, value)
		self:SetPayload(key, value)
	end

	function self.payload.AddHook(payload, key, callback)
		self:AddPayloadHook(key, callback)
	end

	function self.payload.Prepare(payload)
		self.payload.Set = nil
		self.payload.AddHook = nil
		self.payload.Prepare = nil
	end
end

function PANEL:SetPayload(key, value)
	self.payload[key] = value
	self:RunPayloadHook(key, value)
end

function PANEL:AddPayloadHook(key, callback)
	if (!self.hooks[key]) then
		self.hooks[key] = {}
	end

	self.hooks[key][#self.hooks[key] + 1] = callback
end

function PANEL:RunPayloadHook(key, value)
	local hooks = self.hooks[key] or {}

	for _, v in ipairs(hooks) do
		v(value)
	end
end

function PANEL:VerifyProgression(name)
	for k, v in SortedPairsByMemberValue(ix.char.vars, "index") do
		if (name ~= nil and (v.category or "description") != name) then
			continue
		end

		local value = self.payload[k]

		if (!v.bNoDisplay or v.OnValidate) then
			if (v.OnValidate) then
				local result = {v:OnValidate(value, self.payload, LocalPlayer())}

				if (result[1] == false) then
					self:GetParent():ShowNotice(3, L(unpack(result, 2)))
					return false
				end
			end

			self.payload[k] = value
		end
	end

	return true
end

function PANEL:Think()
	-- ease the progress fill toward the current stage
	self.progressFraction = math.Approach(self.progressFraction or 0, self.progressTarget or 0, FrameTime() * 2)

	-- keep the active stage sized to its content (clockwork Think invalidates)
	local stage = self:GetActiveStage()

	if (stage and stage:IsVisible()) then
		stage:InvalidateLayout(true)
	end
end

function PANEL:PerformLayout(width, height)
	local scrW, scrH = ScrW(), ScrH()

	-- nav buttons: clockwork anchors 20% / 50% / 80% width at 90% height
	self.previousButton:SetPos(scrW * 0.2 - self.previousButton:GetWide() * 0.5, scrH * 0.9)
	self.cancelButton:SetPos(scrW * 0.5 - self.cancelButton:GetWide() * 0.5, scrH * 0.9)
	self.nextButton:SetPos(scrW * 0.8 - self.nextButton:GetWide() * 0.5, scrH * 0.9)

	local stage = self:GetActiveStage()

	if (stage and stage:IsVisible()) then
		self:LayoutStage(stage)
	end

	self:UpdateModelPreview()
end

-- the segmented progress tabs sit flush at the very top of the screen
function PANEL:Paint(width, height)
	local scrW = ScrW()

	-- creation progress tabs at y=0
	local count = #(self.progressSegments or {})

	if (count > 0) then
		local progressHeight = (draw.GetFontHeight("ixCWMenuTiny") or 16) + 16
		local progressY = 0
		local fraction = self.progressFraction or 0

		-- slightly lighter backing
		surface.SetDrawColor(50, 50, 50, 100)
		surface.DrawRect(0, progressY, scrW, progressHeight)

		-- segment dividers
		surface.SetDrawColor(255, 255, 255, 150)

		for i = 1, count do
			surface.DrawRect((scrW / count) * i, progressY, 1, progressHeight)
		end

		-- amber fill up to the current stage
		local color = ix.cw.targetID
		surface.SetDrawColor(color.r, color.g, color.b, 200)
		surface.DrawRect(0, progressY, scrW * fraction, progressHeight)

		if (fraction > 0 and fraction < 1) then
			surface.SetDrawColor(255, 255, 255, 200)
			surface.DrawRect(scrW * fraction, progressY, 1, progressHeight)
		end

		-- centered segment labels
		for i = 1, count do
			draw.SimpleText(self.progressSegments[i], "ixCWMenuTiny",
				(scrW / count) * (i - 0.5), progressY + progressHeight * 0.5 - 1,
				Color(255, 255, 255, 200), TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER)
		end

		surface.SetDrawColor(255, 255, 255, 200)
		surface.DrawRect(0, progressY + progressHeight, scrW, 1)
	end
end

vgui.Register("ixCharMenuNew", PANEL, "EditablePanel")