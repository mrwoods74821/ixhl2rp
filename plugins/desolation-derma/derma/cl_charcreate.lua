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
	self.factionButtons = {}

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

		-- re-apply the chosen face/clothing to the new preview entity, then
		-- rebuild both forms (different models expose different skins/groups)
		self:ApplyPreviewSkin()
		self:ApplyPreviewBodygroups()

		if (IsValid(self.faceForm)) then
			self.faceForm:Remove()
			self.faceForm = nil
		end

		if (IsValid(self.facialHairForm)) then
			self.facialHairForm:Remove()
			self.facialHairForm = nil
		end

		if (IsValid(self.clothingForm)) then
			self.clothingForm:Remove()
			self.clothingForm = nil
		end

		local stage = self.stages and self.stages[2]

		if (stage and stage.categoryList) then
			self:BuildFaceForm(stage)
			self:BuildFacialHairForm(stage)
			self:BuildClothingForm(stage)
			stage.categoryList:InvalidateLayout(true)
		end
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
	self:SelectDefaultFaction()
	self:BuildDescriptionStage()
	self:BuildClassStage()
	self:BuildAttributesStage()

	self.previousButton:SetVisible(true)
	self.cancelButton:SetVisible(true)
	self.nextButton:SetVisible(true)

	local available = self:GetAvailableStages()
	self:GoToStage(available[1])
end

-- persuasion stage removed: pick the default whitelisted faction silently
-- so the payload still carries faction + model
function PANEL:SelectDefaultFaction()
	local factions = {}

	for _, v in SortedPairs(ix.faction.teams) do
		if (ix.faction.HasWhitelist(v.index)) then
			factions[#factions + 1] = v
		end
	end

	local chosen = factions[1]

	for _, v in ipairs(factions) do
		if (v.isDefault) then
			chosen = v
			break
		end
	end

	if (chosen) then
		self.payload:Set("faction", chosen.index)

		local models = chosen:GetModels(LocalPlayer())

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

	-- size to the list content, capped like clockwork (0.6 / 0.5 screen)
	stage.categoryList:InvalidateLayout(true)
	local contentTall = stage.categoryList.pnlCanvas:GetTall() + ix.cw.S(8)
	local cap = (self.stageIndex == 2) and scrH * 0.5 or scrH * 0.6

	stage:SetSize(ix.cw.S(512), math.min(contentTall, cap))
	stage:SetPos(scrW * 0.2, y)
	stage.categoryList:StretchToParent(0, 0, 0, 0)
end

function PANEL:GetActiveStage()
	return self.stages[self.stageIndex]
end

function PANEL:GetAvailableStages()
	-- order: BIOGRAPHY (2), ATTRIBUTES (4), CONFIRMATION (3);
	-- persuasion (1) removed. confirmation is always present.
	local available = {2}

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
	-- name/description/clothing/attributes the user just chose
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

	local names = {"PERSUASION", "BIOGRAPHY", "CONFIRMATION", "ATTRIBUTES"}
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
	self.nextButton:SetDisabled(false)

	self:UpdateModelPreview()
end

-- model to the right of the form column, vertically centered on the SCREEN
-- (fixed across stages so it never jumps when stage heights change);
-- hidden on short screens
function PANEL:UpdateModelPreview()
	local scrW, scrH = ScrW(), ScrH()
	local stage = self:GetActiveStage()

	if (scrH < 768 or !stage or !self.payload.model) then
		self.modelPreview:SetAlpha(0)
		return
	end

	local size = math.min(scrW * 0.5, scrH * 0.75)
	self.modelPreview:SetSize(size, size)

	local x = stage.x + stage:GetWide() - ix.cw.S(16)
	local y = scrH * 0.5 - size * 0.5

	self.modelPreview:SetPos(x, y)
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

	-- appearance form: spawn icon grid (cwSpawnIcon list)
	local models = faction:GetModels(LocalPlayer())

	if (#models > 1) then
		local appearanceForm = vgui.Create("ixCWBasicForm")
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
		modelItemsList:SetAutoSize(true)
		modelItemsList:EnableHorizontal(true)
		modelItemsList:EnableVerticalScrollbar(true)
		modelItemsList:SetTall(ix.cw.S(160))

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

		-- complexion (skin), facial hair (male), then clothing
		self:BuildFaceForm(stage)
		self:BuildFacialHairForm(stage)
		self:BuildClothingForm(stage)
	end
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

-- complexion form: skins swap the model's face texture. a row of live head
-- previews, one per skin (0-23); click to select.
function PANEL:BuildFaceForm(stage)
	local entity = IsValid(self.modelPreview) and self.modelPreview.Entity

	if (!IsValid(entity)) then
		return
	end

	local count = math.min(entity:SkinCount(), 5)

	if (count <= 1) then
		self.faceForm = nil
		return
	end

	local modelPath = self:GetSelectedModelPath()

	if (!modelPath) then
		self.faceForm = nil
		return
	end

	local form = vgui.Create("ixCWBasicForm")
	form:SetAutoSize(true)
	form:SetPadding(ix.cw.S(8))
	form:SetSpacing(ix.cw.S(8))
	form:SetText("COMPLEXION")
	form:Help("Select your character's complexion.")

	local list = vgui.Create("DPanelList")
	list:SetPadding(ix.cw.S(4))
	list:SetSpacing(ix.cw.S(8))
	list:SetAutoSize(true)
	list:EnableHorizontal(true)
	list:EnableVerticalScrollbar(false)
	form:AddItem(list)

	self.facePreviews = {}
	local groups = self.payload.bodygroups or {}

	for skin = 0, count - 1 do
		local preview = vgui.Create("ixCWOptionPreview")
		list:AddItem(preview)
		preview:SetupOption(modelPath, skin, groups, "head")

		local skinIndex = skin
		preview.DoClick = function()
			for _, other in pairs(self.facePreviews) do
				other:SetSelectedColor(nil)
			end

			preview:SetSelectedColor(ix.cw.information)
			self.payload:Set("skin", skinIndex)
			self:ApplyPreviewSkin()
		end

		self.facePreviews[skin] = preview
	end

	local current = self.payload.skin or 0

	if (self.facePreviews[current]) then
		self.facePreviews[current]:SetSelectedColor(ix.cw.information)
	end

	self.faceForm = form
	stage.categoryList:AddItem(form)
end

-- facial hair form (male models only): a bodygroup with submodels 0-8,
-- shown as live head previews like the other bodygroup sections.
function PANEL:BuildFacialHairForm(stage)
	if (IsValid(self.facialHairForm)) then
		self.facialHairForm:Remove()
		self.facialHairForm = nil
	end

	-- male only: the selected model path contains /male_
	local modelPath = self:GetSelectedModelPath()

	if (!modelPath or !modelPath:find("/male_", 1, true)) then
		return
	end

	local entity = IsValid(self.modelPreview) and self.modelPreview.Entity

	if (!IsValid(entity)) then
		return
	end

	-- find the facial hair bodygroup by name
	local groupId = nil

	for i = 0, entity:GetNumBodyGroups() - 1 do
		local lower = (entity:GetBodygroupName(i) or ""):lower()

		if (lower:find("facial", 1, true) or lower:find("beard", 1, true)
			or lower:find("hair", 1, true)) then
			groupId = i
			break
		end
	end

	if (groupId == nil) then
		return
	end

	local count = entity:GetBodygroupCount(groupId)
	local maxSub = math.min(8, count - 1)

	if (maxSub < 1) then
		return
	end

	local form = vgui.Create("ixCWBasicForm")
	form:SetAutoSize(true)
	form:SetPadding(ix.cw.S(8))
	form:SetSpacing(ix.cw.S(8))
	form:SetText("FACIAL HAIR")
	form:Help("Select your character's facial hair.")

	local list = vgui.Create("DPanelList")
	list:SetPadding(ix.cw.S(4))
	list:SetSpacing(ix.cw.S(8))
	list:SetAutoSize(true)
	list:EnableHorizontal(true)
	list:EnableVerticalScrollbar(false)
	form:AddItem(list)

	self.payload.bodygroups = self.payload.bodygroups or {}
	self.facialHairPreviews = {}

	for sub = 0, maxSub do
		local groups = {}

		for k, v in pairs(self.payload.bodygroups) do
			groups[k] = v
		end

		groups[groupId] = sub

		local preview = vgui.Create("ixCWOptionPreview")
		list:AddItem(preview)
		preview:SetupOption(modelPath, self.payload.skin or 0, groups, "head")

		local subIndex = sub
		preview.DoClick = function()
			for _, other in pairs(self.facialHairPreviews) do
				other:SetSelectedColor(nil)
			end

			preview:SetSelectedColor(ix.cw.information)
			self.payload.bodygroups[groupId] = subIndex
			self.payload:Set("bodygroups", self.payload.bodygroups)
			self:ApplyPreviewBodygroups()
		end

		self.facialHairPreviews[sub] = preview
	end

	local current = self.payload.bodygroups[groupId] or 0

	if (self.facialHairPreviews[current]) then
		self.facialHairPreviews[current]:SetSelectedColor(ix.cw.information)
	end

	self.facialHairForm = form
	stage.categoryList:AddItem(form)
end

-- apply the chosen bodygroups to the live model preview entity
function PANEL:ApplyPreviewBodygroups()
	local entity = IsValid(self.modelPreview) and self.modelPreview.Entity

	if (!IsValid(entity)) then
		return
	end

	local groups = self.payload.bodygroups or {}

	for i = 0, entity:GetNumBodyGroups() - 1 do
		entity:SetBodygroup(i, groups[i] or 0)
	end
end

-- allowed clothing submodels per bodygroup name (matched case-insensitively).
-- hands/gloves and any other group are intentionally excluded.
ix.cw = ix.cw or {}
ix.cw.clothingAllow = {
	torso = {0, 10, 11, 12, 13},
	legs = {0, 1, 2, 3, 4, 10, 11}
}

-- return the allowed submodel list for a bodygroup name, or nil if excluded
local function allowedSubmodels(name)
	local lower = (name or ""):lower()

	for keyword, list in pairs(ix.cw.clothingAllow) do
		if (lower:find(keyword, 1, true)) then
			return list
		end
	end

	return nil
end

-- clothing form: one labeled row of live previews per allowed bodygroup.
-- only torso/legs with the whitelisted submodels are offered; hands/gloves
-- are excluded. glasses become a separate EYESIGHT checkbox section.
function PANEL:BuildClothingForm(stage)
	local entity = IsValid(self.modelPreview) and self.modelPreview.Entity

	if (!IsValid(entity)) then
		return
	end

	local modelPath = self:GetSelectedModelPath()

	if (!modelPath) then
		self.clothingForm = nil
		return
	end

	local form = vgui.Create("ixCWBasicForm")
	form:SetAutoSize(true)
	form:SetPadding(ix.cw.S(8))
	form:SetSpacing(ix.cw.S(8))
	form:SetText("CLOTHING")
	form:Help("Select your character's clothing.")

	self.payload.bodygroups = self.payload.bodygroups or {}
	self.clothingPreviews = {}
	self.glassesGroup = nil
	local hasAny = false

	for i = 0, entity:GetNumBodyGroups() - 1 do
		local name = entity:GetBodygroupName(i)
		local lower = (name or ""):lower()
		local count = entity:GetBodygroupCount(i)

		-- glasses: handled by the EYESIGHT checkbox, not a preview row
		if (lower:find("glass", 1, true)) then
			self.glassesGroup = i
		else
			local allow = allowedSubmodels(name)

			if (allow and count > 1) then
				hasAny = true

				local label = vgui.Create("DLabel")
				label:SetText(string.NiceName(name):utf8upper())
				label:SetFont("ixCWFormLabel")
				label:SetTextColor(ix.cw.formColor)
				label:SizeToContents()
				form:AddItem(label)

				local list = vgui.Create("DPanelList")
				list:SetPadding(ix.cw.S(4))
				list:SetSpacing(ix.cw.S(8))
				list:SetAutoSize(true)
				list:EnableHorizontal(true)
				list:EnableVerticalScrollbar(false)
				form:AddItem(list)

				self.clothingPreviews[i] = {}
				local groupId = i

				for _, sub in ipairs(allow) do
					if (sub < count) then
						-- render this option with every OTHER group at its
						-- current selection so the preview shows the outfit
						local groups = {}

						for k, v in pairs(self.payload.bodygroups) do
							groups[k] = v
						end

						groups[groupId] = sub

						local preview = vgui.Create("ixCWOptionPreview")
						list:AddItem(preview)
						preview:SetupOption(modelPath, self.payload.skin or 0, groups, name)

						local subIndex = sub
						preview.DoClick = function()
							for _, other in pairs(self.clothingPreviews[groupId]) do
								other:SetSelectedColor(nil)
							end

							preview:SetSelectedColor(ix.cw.information)
							self.payload.bodygroups[groupId] = subIndex
							self.payload:Set("bodygroups", self.payload.bodygroups)
							self:ApplyPreviewBodygroups()
						end

						self.clothingPreviews[i][sub] = preview
					end
				end

				local current = self.payload.bodygroups[i] or 0

				if (self.clothingPreviews[i][current]) then
					self.clothingPreviews[i][current]:SetSelectedColor(ix.cw.information)
				end
			end
		end
	end

	if (hasAny) then
		self.clothingForm = form
		stage.categoryList:AddItem(form)
	else
		self.clothingForm = nil
		form:Remove()
	end

	-- EYESIGHT glasses checkbox (only when the model has a glasses group)
	self:BuildEyesightForm(stage)
end

-- EYESIGHT: a checkmark toggling the glasses bodygroup on/off
function PANEL:BuildEyesightForm(stage)
	if (IsValid(self.eyesightForm)) then
		self.eyesightForm:Remove()
		self.eyesightForm = nil
	end

	local groupId = self.glassesGroup

	if (groupId == nil) then
		return
	end

	local entity = IsValid(self.modelPreview) and self.modelPreview.Entity
	local count = IsValid(entity) and entity:GetBodygroupCount(groupId) or 0

	if (count <= 1) then
		return
	end

	local form = vgui.Create("ixCWBasicForm")
	form:SetAutoSize(true)
	form:SetPadding(ix.cw.S(8))
	form:SetSpacing(ix.cw.S(8))
	form:SetText("EYESIGHT")

	local check = vgui.Create("DCheckBoxLabel")
	check:SetText("Does your character require glasses?")
	check:SetFont("ixCWFormLabel")
	check:SetTextColor(color_white)
	check:SizeToContents()

	-- set the initial value BEFORE assigning OnChange: SetValue fires
	-- OnChange, and we don't want a payload write while the form is building
	check:SetValue((self.payload.bodygroups[groupId] or 0) > 0)

	check.OnChange = function(_, value)
		self.payload.bodygroups[groupId] = value and 1 or 0
		self.payload:Set("bodygroups", self.payload.bodygroups)
		self:ApplyPreviewBodygroups()
	end

	form:AddItem(check)

	self.eyesightForm = form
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

	-- gender + model
	local modelPath = self:GetSelectedModelPath() or ""
	local gender = modelPath:find("/female_", 1, true) and "Female" or "Male"
	addField("Appearance", gender)

	-- complexion (skin index, 1-based for display)
	addField("Complexion", "Face " .. ((self.payload.skin or 0) + 1))

	-- clothing / bodygroups summary
	local entity = IsValid(self.modelPreview) and self.modelPreview.Entity
	local groups = self.payload.bodygroups or {}
	local clothingLines = {}

	if (IsValid(entity)) then
		for i = 0, entity:GetNumBodyGroups() - 1 do
			local name = entity:GetBodygroupName(i)
			local lower = (name or ""):lower()
			local sub = groups[i]

			if (sub and sub > 0) then
				if (lower:find("glass", 1, true)) then
					clothingLines[#clothingLines + 1] = "Glasses: Yes"
				elseif (lower:find("facial", 1, true) or lower:find("beard", 1, true)
					or lower:find("hair", 1, true)) then
					clothingLines[#clothingLines + 1] = "Facial Hair: Option " .. (sub + 1)
				else
					clothingLines[#clothingLines + 1] = string.NiceName(name) .. ": Option " .. (sub + 1)
				end
			elseif (lower:find("glass", 1, true)) then
				clothingLines[#clothingLines + 1] = "Glasses: No"
			end
		end
	end

	addField("Clothing", #clothingLines > 0 and table.concat(clothingLines, "\n") or "Default")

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
