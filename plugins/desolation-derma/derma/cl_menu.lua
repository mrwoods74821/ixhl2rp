-- clockwork-style TAB menu shell, rebuilt natively for helix.
-- replicates cwMenu / cwMenuButton from clockwork's framework derma with
-- the hl2rp theme values: left label-button column over a gradient box,
-- selected panel slides in from offscreen right (width min(70%, 768),
-- height 75%, top 10%). helix's CreateMenuButtons tab registry and the
-- character-overview camera contract are preserved so every existing tab
-- (you/inv/classes/business/help/settings/scoreboard/config) keeps working.

local animationTime = 0.4

-- theme constants: button column hugs the left edge with a small margin.
-- menu item text uses menu_text_tiny (ScreenScale 10).
local TAB_X = 16
local TAB_Y = 112

-- menu item icons (hl2rp2/menuitems/*.png, copied to desolation/menuitems)
local tabIcons = {
	you = "directory",
	inv = "inventory",
	classes = "classes",
	crafting = "crafting",
	business = "business",
	help = "directory",
	settings = "settings",
	scoreboard = "scoreboard",
	config = "system",
	attributes = "attributes"
}

-- display name overrides (clockwork calls the help menu the directory)
local tabNames = {
	help = "Directory",
	config = "System"
}

-- fixed middle-group order; unlisted tabs follow alphabetically.
-- scoreboard/config are pinned to the bottom group instead (pinnedTabs).
local tabListOrder = {"business", "crafting", "attributes", "inv", "help", "settings"}

-- bottom-left pinned group, in order: Scoreboard, Community, System.
-- community is a URL button, the others are real tabs pulled out of the
-- middle loop in BuildButtons.
local pinnedTabs = {"scoreboard", "config"}

-- tabs removed from the menu entirely (character info will be redone)
local hiddenTabs = {
	you = true
}

-- section icons (config's plugins sub-button)
local sectionIcons = {
	plugins = "plugincenter"
}

-- menu item tooltips (clockwork language fallbacks)
local tabTips = {
	you = "View your character's information.",
	attributes = "View your character's attributes.",
	inv = "View the items your character is carrying.",
	classes = "Select a class within your faction.",
	business = "Purchase goods and shipments.",
	help = "View help categories and commands.",
	settings = "Adjust your client settings.",
	scoreboard = "View the players on the server.",
	config = "Manage the server configuration."
}

-- cwMenuButton: icon left, uppercase tiny label right, no background.
-- the active item stays amber while its panel is open.
local PANEL = {}

function PANEL:Init()
	self.label = self:Add("ixCWLabelButton")
	self.label:SetFont("ixCWMenuTiny")
	self.label:SetContentAlignment(4)
	self.label:SetTextInset(0, 0)

	self.icon = self:Add("DImage")
	self.icon:SetVisible(false)
	self.active = false
end

function PANEL:Setup(name, tip, iconPath, callback)
	self.label:SetText(name)
	self.label:SizeToContents()
	self.label.DoClick = callback

	-- restore amber on hover-exit while this item's panel is open
	self.label.OnCursorExited = function(button)
		button:SetTextColor(self.active and ix.cw.information or color_white)
	end

	self.label.OnMouseReleased = function(button)
		button:SetTextColor(self.active and ix.cw.information or color_white)
	end

	if (tip and tip != "") then
		self.label:SetTooltip(tip)
	end

	if (iconPath) then
		local material = Material(iconPath, "smooth")

		if (!material:IsError()) then
			local size = ix.cw.S(48)
			self.icon:SetMaterial(material)
			self.icon:SetSize(size, size)
			self.icon:SetVisible(true)
		end
	end

	self:UpdatePositioning()
end

function PANEL:SetActive(bValue)
	self.active = bValue
	self.label:SetTextColor(bValue and ix.cw.information or color_white)
end

function PANEL:UpdatePositioning()
	local label = self.label
	local x = 0

	if (self.icon:IsVisible()) then
		x = self.icon:GetWide() + ix.cw.S(8)
		self.icon:SetPos(0, label.y + label:GetTall() * 0.5 - self.icon:GetTall() * 0.5)
	end

	label:SetPos(x, 0)

	local iconPad = self.icon:IsVisible()
		and math.max(ix.cw.S(16), self.icon:GetTall() * 0.5)
		or ix.cw.S(16)

	self:SetSize(x + label:GetWide() + ix.cw.S(8), label:GetTall() + iconPad)
end

function PANEL:Paint()
	return true
end

vgui.Register("ixCWMenuButton", PANEL, "DPanel")

-- the menu shell
DEFINE_BASECLASS("DPanel")
PANEL = {}

AccessorFunc(PANEL, "bCharacterOverview", "CharacterOverview", FORCE_BOOL)

function PANEL:Init()
	if (IsValid(ix.gui.menu)) then
		ix.gui.menu:Remove()
	end

	ix.gui.menu = self

	self:SetSize(ScrW(), ScrH())
	self:SetPos(0, 0)
	self:SetPaintBackground(false)

	self.tabs = {}
	self.tabOrder = {}
	self.activeTab = nil
	self.bClosing = false
	self.currentAlpha = 0
	self.closeFraction = 0

	-- character overview state (helix CalcView contract)
	self.overviewFraction = 0
	self.bOverviewOut = false
	self.rotationOffset = Angle(0, 180, 0)
	self.projectedTexturePosition = Vector(0, 0, 6)
	self.projectedTextureRotation = Angle(-45, 60, 0)

	self:MakePopup()
	self:BuildButtons()

	-- clockwork slides the button column in from offscreen left.
	-- BuildButtons placed the buttons at the resting x, so track that as
	-- the baseline; Think moves them by the delta from here each frame.
	self.columnX = -ix.cw.S(400)
	self.lastColumnX = ix.cw.S(TAB_X)

	self:CreateAnimation(animationTime, {
		target = {currentAlpha = 255, columnX = ix.cw.S(TAB_X)},
		easing = "outQuint",
		Think = function(animation, panel)
			panel:SetAlpha(panel.currentAlpha)
		end
	})
end

-- panel geometry: clockwork menu width/height, resting right-anchored
function PANEL:GetMenuWidth()
	return math.min(ScrW() * 0.7, ix.cw.S(768))
end

function PANEL:GetMenuHeight()
	return ScrH() * 0.75
end

function PANEL:GetPanelRestX(width)
	return ScrW() - width - ScrW() * 0.04
end

function PANEL:GetPanelY()
	return ScrH() * 0.1
end

function PANEL:BuildButtons()
	local tabs = {}
	hook.Run("CreateMenuButtons", tabs)

	for name in pairs(hiddenTabs) do
		tabs[name] = nil
	end

	local tabX, tabY = ix.cw.S(TAB_X), ix.cw.S(TAB_Y)

	-- pinned top buttons: CLOSE MENU, then CHARACTERS (clockwork Rebuild)
	self.closeButton = self:Add("ixCWLabelButton")
	self.closeButton:SetFont("ixCWMenuTiny")
	self.closeButton:SetText("Close Menu")
	self.closeButton:SetTooltip("Close the menu.")
	self.closeButton:SizeToContents()
	self.closeButton:SetPos(tabX, tabY)
	self.closeButton.DoClick = function()
		self:Remove()
	end

	self.characterButton = self:Add("ixCWLabelButton")
	self.characterButton:SetFont("ixCWMenuTiny")
	self.characterButton:SetText("Characters")
	self.characterButton:SetTooltip("Return to the character menu.")
	self.characterButton:SizeToContents()
	self.characterButton:SetPos(tabX, self.closeButton.y + self.closeButton:GetTall() + ix.cw.S(8))
	self.characterButton.DoClick = function()
		self:Remove()
		vgui.Create("ixCharMenu")
	end

	-- alphabetized menu items below (clockwork sorts by text)
	local y = self.characterButton.y + self.characterButton:GetTall() * 3
	local maxWidth = self.characterButton:GetWide()
	local defaultTab

	-- middle group in fixed order, then any remaining tabs alphabetically.
	-- pinned tabs (scoreboard/config) are pulled out and built in the
	-- bottom group instead.
	local pinnedLookup = {}

	for _, name in ipairs(pinnedTabs) do
		pinnedLookup[name] = true
	end

	local ordered = {}

	for _, name in ipairs(tabListOrder) do
		if (tabs[name]) then
			ordered[#ordered + 1] = {name = name, info = tabs[name]}
			tabs[name] = nil
		end
	end

	for name, info in SortedPairs(tabs) do
		if (!pinnedLookup[name]) then
			ordered[#ordered + 1] = {name = name, info = info}
		end
	end

	for _, item in ipairs(ordered) do
		local name, info = item.name, item.info
		local button = self:Add("ixCWMenuButton")
		local icon = tabIcons[name]
		local iconPath = icon and ("vectorerror/menu/" .. icon .. ".png") or nil

		button:Setup(tabNames[name] or L(name), tabTips[name] or "", iconPath, function()
			self:OpenTab(name)
		end)
		button:SetPos(tabX, y)
		y = y + button:GetTall()

		if (button:GetWide() > maxWidth) then
			maxWidth = button:GetWide()
		end

		local entry = {
			name = name,
			info = info,
			button = button,
			panel = nil,
			populated = false,
			sections = {},
			sectionsBuilt = false
		}

		self.tabs[name] = entry
		self.tabOrder[#self.tabOrder + 1] = entry

		if (istable(info) and info.bDefault) then
			defaultTab = name
		end
	end

	self.columnWidth = maxWidth

	-- bottom-left pinned group: SCOREBOARD, COMMUNITY, SYSTEM (in order).
	-- scoreboard/config are real tabs whose buttons live in self.pinnedOrder;
	-- community stays a URL button. y positions are assigned in RestackButtons.
	self.pinnedOrder = {}

	local scoreboardInfo = tabs["scoreboard"]

	if (scoreboardInfo) then
		local button = self:Add("ixCWMenuButton")
		button:Setup(tabNames["scoreboard"] or L("scoreboard"), tabTips["scoreboard"] or "", "vectorerror/menu/scoreboard.png", function()
			self:OpenTab("scoreboard")
		end)

		local entry = {
			name = "scoreboard",
			info = scoreboardInfo,
			button = button,
			panel = nil,
			populated = false,
			sections = {},
			sectionsBuilt = false
		}

		self.tabs["scoreboard"] = entry
		self.tabOrder[#self.tabOrder + 1] = entry
		self.pinnedOrder[#self.pinnedOrder + 1] = button

		if (istable(scoreboardInfo) and scoreboardInfo.bDefault) then
			defaultTab = "scoreboard"
		end
	end

	self.communityButton = self:Add("ixCWMenuButton")
	self.communityButton:Setup("COMMUNITY", "Visit our community.", "vectorerror/menu/community.png", function()
		local url = ix.config.Get("communityURL", "")

		if (url != "") then
			gui.OpenURL(url)
		end
	end)
	self.pinnedOrder[#self.pinnedOrder + 1] = self.communityButton

	local configInfo = tabs["config"]

	if (configInfo) then
		local button = self:Add("ixCWMenuButton")
		button:Setup(tabNames["config"] or L("config"), tabTips["config"] or "", "vectorerror/menu/system.png", function()
			self:OpenTab("config")
		end)

		local entry = {
			name = "config",
			info = configInfo,
			button = button,
			panel = nil,
			populated = false,
			sections = {},
			sectionsBuilt = false
		}

		self.tabs["config"] = entry
		self.tabOrder[#self.tabOrder + 1] = entry
		self.pinnedOrder[#self.pinnedOrder + 1] = button
	end

	self:RestackButtons()

	-- restore the last opened tab, else the default, else the first
	local restore = ix.gui.lastMenuTab

	if (!restore or !self.tabs[restore]) then
		restore = defaultTab
	end

	if (!restore and #self.tabOrder > 0) then
		restore = self.tabOrder[1].name
	end

	if (restore) then
		-- slide the first panel in too (bInstant would snap it into place)
		self:OpenTab(restore)
	end
end

-- create the tab's content panel lazily (clockwork creates all panels up
-- front; lazy creation keeps helix's expensive tabs cheap until opened)
function PANEL:GetTabPanel(entry)
	if (IsValid(entry.panel)) then
		return entry.panel
	end

	local panel = self:Add("EditablePanel")
	panel:SetSize(self:GetMenuWidth(), self:GetMenuHeight())
	panel:SetPos(ScrW() + ix.cw.S(400), self:GetPanelY())
	panel:SetVisible(false)
	panel:SetAlpha(255)
	panel.subpanelName = entry.name
	panel.info = entry.info

	-- grunge panel background (cwScoreboard/cwSettings Paint)
	panel.Paint = function(this, w, h)
		ix.cw.bgTransparent:Draw(0, 0, w, h, color_white, 8)
		return true
	end

	entry.panel = panel
	return panel
end

function PANEL:PopulateTab(entry, panel)
	if (entry.populated) then
		return
	end

	local info = entry.info

	if (istable(info) and info.Create) then
		info:Create(panel)
	elseif (isfunction(info)) then
		info(panel)
	end

	hook.Run("MenuSubpanelCreated", entry.name, panel)
	entry.populated = true

	-- config-style sections: indented sub-buttons under the parent item
	if (istable(info) and info.Sections and !entry.sectionsBuilt) then
		self:BuildSections(entry)
	end
end

function PANEL:BuildSections(entry)
	entry.sectionsBuilt = true

	for sectionName, sectionInfo in SortedPairs(entry.info.Sections) do
		local qualifiedName = entry.name .. "/" .. sectionName
		local section = {name = sectionName, info = sectionInfo, populated = false}

		local icon = sectionIcons[sectionName]
		local iconPath = icon and ("vectorerror/menu/" .. icon .. ".png") or nil

		local button = self:Add("ixCWMenuButton")
		button:Setup(L(sectionName), "", iconPath, function()
			self:OpenSection(entry, section, qualifiedName)
		end)

		section.button = button
		entry.sections[qualifiedName] = section
	end

	self:RestackButtons()
end

-- re-stack the button column from the pinned buttons down, skipping
-- hidden section buttons so collapsing leaves no gap
function PANEL:RestackButtons()
	local tabY = ix.cw.S(TAB_Y)
	-- x comes straight from columnX (the same value Think positions from),
	-- so restacking on a tab click never shifts the column horizontally
	local colX = self.columnX or ix.cw.S(TAB_X)
	local sectionX = colX + ix.cw.S(24)
	local y = tabY

	self.closeButton:SetPos(colX, y)
	y = y + self.closeButton:GetTall() + ix.cw.S(8)

	self.characterButton:SetPos(colX, y)
	y = y + self.characterButton:GetTall() * 3

	-- bottom-left pinned group stacked upward from the screen bottom:
	-- SCOREBOARD, COMMUNITY, SYSTEM top-to-bottom. positioned before the
	-- section buttons so a pinned overlay can read the parent's final spot
	if (self.pinnedOrder) then
		local bottomY = ScrH() - ix.cw.S(16)

		for i = #self.pinnedOrder, 1, -1 do
			local button = self.pinnedOrder[i]

			if (IsValid(button)) then
				bottomY = bottomY - button:GetTall()
				button:SetPos(colX, bottomY)
			end
		end
	end

	for _, entry in ipairs(self.tabOrder) do
		local bPinned = (entry.name == "scoreboard" or entry.name == "config")

		-- pinned tab buttons were placed by the pinnedOrder block above
		if (!bPinned) then
			entry.button:SetPos(colX, y)
			y = y + entry.button:GetTall()
		end

		if (entry == self.activeEntry) then
			for _, section in pairs(entry.sections) do
				if (IsValid(section.button)) then
					section.button:SetVisible(true)

					if (bPinned) then
						-- config's PLUGINS sub-button sits beside SYSTEM on the
						-- right, same row: parent's right edge plus a gap;
						-- MoveToFront keeps draw order stable while hovered
						local parentX, parentY = entry.button:GetPos()
						section.button:SetPos(parentX + entry.button:GetWide() + ix.cw.S(8), parentY)
						section.button:MoveToFront()
					else
						section.button:SetPos(sectionX, y)
						y = y + section.button:GetTall()
					end
				end
			end
		else
			for _, section in pairs(entry.sections) do
				if (IsValid(section.button)) then
					section.button:SetVisible(false)
				end
			end
		end
	end

	-- keep the slide-animation baseline in sync with the rebuilt layout
	self.lastColumnX = colX
end

function PANEL:OpenSection(entry, section, qualifiedName)
	local frame = self:GetTabPanel(entry)
	self:PopulateTab(entry, frame)

	if (!IsValid(section.panel)) then
		-- sections render inside the same right-side frame as the parent
		local container = frame:Add("EditablePanel")
		container:Dock(FILL)
		container:SetVisible(false)
		container.subpanelName = qualifiedName
		container.info = section.info
		section.panel = container
	end

	local panel = section.panel

	if (!section.populated) then
		local info = section.info

		if (istable(info) and info.Create) then
			info:Create(panel)
		elseif (isfunction(info)) then
			info(panel)
		end

		hook.Run("MenuSubpanelCreated", qualifiedName, panel)
		section.populated = true
	end

	-- hide the parent's direct content, show only this section
	for _, child in ipairs(frame:GetChildren()) do
		local bSection = false

		for _, other in pairs(entry.sections) do
			if (other.panel == child) then
				bSection = true
				child:SetVisible(child == panel)
			end
		end

		if (!bSection) then
			child:SetVisible(false)
		end
	end

	self:ShowPanel(entry, panel, qualifiedName)
end

function PANEL:OpenTab(name, bInstant)
	local entry = self.tabs[name]

	if (!entry) then
		return
	end

	local panel = self:GetTabPanel(entry)
	self:PopulateTab(entry, panel)

	-- restore direct content visibility when returning from a section
	for _, child in ipairs(panel:GetChildren()) do
		local bSection = false

		for _, section in pairs(entry.sections) do
			if (section.panel == child) then
				bSection = true
				child:SetVisible(false)
			end
		end

		if (!bSection) then
			child:SetVisible(true)
		end
	end

	self:ShowPanel(entry, panel, name, bInstant)
end

function PANEL:ShowPanel(entry, panel, activeName, bInstant)
	local last = self.activeEntry
	local lastPanel = last and IsValid(last.panel) and last.panel or nil

	if (activeName == self.activeTab and IsValid(panel) and panel:IsVisible()) then
		return
	end

	-- deselect the previous tab
	if (IsValid(lastPanel) and lastPanel != panel) then
		local lastInfo = last.info

		if (istable(lastInfo) and lastInfo.OnDeselected) then
			lastInfo:OnDeselected(lastPanel)
		end

		-- sections render inside the parent's frame; hiding the frame for
		-- a section switch would hide the section we're about to show
		if (last != entry) then
			lastPanel:SetVisible(false)
		end
	end

	if (last and IsValid(last.button)) then
		last.button:SetActive(false)

		for _, section in pairs(last.sections) do
			if (IsValid(section.button)) then
				section.button:SetActive(false)
			end
		end
	end

	self.activeEntry = entry
	self.activeTab = activeName
	self.activePanel = panel
	entry.button:SetActive(true)

	for _, section in pairs(entry.sections) do
		if (IsValid(section.button)) then
			section.button:SetActive(section.panel == panel)
		end
	end

	ix.gui.lastMenuTab = activeName

	-- show only the active tab's section buttons; collapse the rest
	self:RestackButtons()

	local width = self:GetMenuWidth()

	-- section panels are docked children of the tab frame: the frame owns
	-- the screen position/size, the child fills it via Dock(FILL). applying
	-- screen coordinates to the child would offset it inside the frame.
	local bIsSection = (panel != entry.panel)

	if (bIsSection) then
		local frame = entry.panel
		frame:SetSize(width, self:GetMenuHeight())
		frame:SetVisible(true)

		-- the section container is a plain EditablePanel child of the frame.
		-- VGUI's IsWithinTraverse skips any panel (and all its children) whose
		-- mouse input is disabled, so explicitly enable input on the frame and
		-- the section, and bring the frame to front like the normal tab branch
		-- does via MakePopup. without this the plugin manager can't be clicked
		-- or scrolled.
		frame:SetMouseInputEnabled(true)
		frame:SetKeyboardInputEnabled(true)
		frame:MoveToFront()
		panel:SetMouseInputEnabled(true)
		panel:SetKeyboardInputEnabled(true)

		-- slide the frame in like any other panel (clockwork OpenPanel)
		local restX = self:GetPanelRestX(width)

		if (bInstant) then
			frame:SetPos(restX, self:GetPanelY())
		else
			frame:SetPos(ScrW() + ix.cw.S(400), self:GetPanelY())
			frame:MoveTo(restX, self:GetPanelY(), animationTime, 0, 4)
			LocalPlayer():EmitSound("Helix.Whoosh")
		end
	else
		panel:SetSize(width, self:GetMenuHeight())
		panel:SetVisible(true)
		panel:MakePopup()
		panel:MoveToFront()

		-- clockwork OpenPanel: slide in from offscreen right
		local restX = self:GetPanelRestX(width)

		if (bInstant) then
			panel:SetPos(restX, self:GetPanelY())
		else
			panel:SetPos(ScrW() + ix.cw.S(400), self:GetPanelY())
			panel:MoveTo(restX, self:GetPanelY(), animationTime, 0, 4)

			if (IsValid(lastPanel)) then
				LocalPlayer():EmitSound("Helix.Whoosh")
			end
		end
	end

	local info = panel.info or entry.info

	if (istable(info) and info.OnSelected) then
		info:OnSelected(panel)
	end

	if (panel.OnSelected) then
		panel:OnSelected()
	end
end

function PANEL:GetActiveTab()
	return self.activeTab
end

function PANEL:SetCharacterOverview(bValue, length)
	bValue = tobool(bValue)
	length = length or animationTime

	if (bValue) then
		if (!IsValid(self.projectedTexture)) then
			self.projectedTexture = ProjectedTexture()
		end

		local faction = ix.faction.indices[LocalPlayer():Team()]
		local color = faction and faction.color or color_white

		self.projectedTexture:SetEnableShadows(false)
		self.projectedTexture:SetNearZ(12)
		self.projectedTexture:SetFarZ(64)
		self.projectedTexture:SetFOV(90)
		self.projectedTexture:SetColor(color)
		self.projectedTexture:SetTexture("effects/flashlight/soft")

		self:CreateAnimation(length, {
			index = 3,
			target = {overviewFraction = 1},
			easing = "outQuint",
			bIgnoreConfig = true
		})

		self.bOverviewOut = false
		self.bCharacterOverview = true
	else
		self:CreateAnimation(length, {
			index = 3,
			target = {overviewFraction = 0},
			easing = "outQuint",
			bIgnoreConfig = true,

			OnComplete = function(animation, panel)
				panel.bCharacterOverview = false

				if (IsValid(panel.projectedTexture)) then
					panel.projectedTexture:Remove()
				end
			end
		})

		self.bOverviewOut = true
	end
end

function PANEL:GetOverviewInfo(origin, angles, fov)
	local originAngles = Angle(0, angles.yaw, angles.roll)
	local target = LocalPlayer():GetObserverTarget()
	local fraction = self.overviewFraction
	local bDrawPlayer = ((fraction > 0.2) or (!self.bOverviewOut and (fraction > 0.2))) and !IsValid(target)
	local forward = originAngles:Forward() * 58 - originAngles:Right() * 16
	forward.z = 0

	local newOrigin

	if (IsValid(target)) then
		newOrigin = target:GetPos() + forward
	else
		newOrigin = origin - LocalPlayer():OBBCenter() * 0.6 + forward
	end

	local newAngles = originAngles + self.rotationOffset
	newAngles.pitch = 5
	newAngles.roll = 0

	return LerpVector(fraction, origin, newOrigin), LerpAngle(fraction, angles, newAngles), Lerp(fraction, fov, 90), bDrawPlayer
end

-- the clockwork shell has no blur background; these satisfy tab info calls
function PANEL:HideBackground()
end

function PANEL:ShowBackground()
end

function PANEL:OnKeyCodePressed(key)
	if (key == KEY_TAB) then
		self:Remove()
	end
end

function PANEL:Think()
	if (IsValid(self.projectedTexture)) then
		local forward = LocalPlayer():GetForward()
		forward.z = 0

		local right = LocalPlayer():GetRight()
		right.z = 0

		self.projectedTexture:SetBrightness(self.overviewFraction * 4)
		self.projectedTexture:SetPos(LocalPlayer():GetPos() + right * 16 - forward * 8 + self.projectedTexturePosition)
		self.projectedTexture:SetAngles(forward:Angle() + self.projectedTextureRotation)
		self.projectedTexture:Update()
	end

	-- bag windows parent into the inventory canvas and paint manually;
	-- forward their painting here like the framework shell does
	if (IsValid(ix.gui.inv1) and ix.gui.inv1.childPanels) then
		for i = 1, #ix.gui.inv1.childPanels do
			local panel = ix.gui.inv1.childPanels[i]

			if (IsValid(panel)) then
				panel:PaintManual()
			end
		end
	end

	-- position the button column absolutely from columnX each frame. the
	-- intro slide tweens columnX; restack only manages y. absolute positioning
	-- means a tab click (which restacks) can never perturb the column's x.
	local colX = self.columnX or ix.cw.S(TAB_X)
	local sectionX = colX + ix.cw.S(24)

	self.closeButton:SetPos(colX, self.closeButton.y)
	self.characterButton:SetPos(colX, self.characterButton.y)

	if (self.pinnedOrder) then
		for _, button in ipairs(self.pinnedOrder) do
			if (IsValid(button)) then
				button:SetPos(colX, button.y)
			end
		end
	end

	for _, entry in ipairs(self.tabOrder) do
		local bPinned = (entry.name == "scoreboard" or entry.name == "config")

		-- pinned buttons get their x from the pinnedOrder loop above;
		-- positioning them again here would use a stale middle-group y
		if (!bPinned) then
			entry.button:SetPos(colX, entry.button.y)
		end

		for _, section in pairs(entry.sections) do
			if (IsValid(section.button)) then
				if (bPinned && entry == self.activeEntry) then
					-- the pinned side-button rides on the parent's right edge
					-- through the slide tween: parent x + width + gap
					section.button:SetPos(colX + entry.button:GetWide() + ix.cw.S(8), section.button.y)
				else
					section.button:SetPos(sectionX, section.button.y)
				end
			end
		end
	end

	self.lastColumnX = colX

	if (self.bClosing) then
		return
	end

	if (gui.IsGameUIVisible()) then
		self:Remove()

		if (ix.option.Get("escCloseMenu", false)) then
			gui.HideGameUI()
		end
	end
end

function PANEL:Paint(width, height)
	-- no background: the button column floats over the game like the
	-- hl2rp theme's menu (its PostMainMenuPaint hook draws nothing)
	return true
end

function PANEL:Remove()
	if (self.bClosing) then
		return
	end

	self.bClosing = true
	self:SetMouseInputEnabled(false)
	self:SetKeyboardInputEnabled(false)
	self:SetCharacterOverview(false, animationTime * 0.5)

	-- release focus from inventory bag windows
	if (IsValid(ix.gui.inv1) and ix.gui.inv1.childPanels) then
		for i = 1, #ix.gui.inv1.childPanels do
			local panel = ix.gui.inv1.childPanels[i]

			if (IsValid(panel)) then
				panel:SetMouseInputEnabled(false)
				panel:SetKeyboardInputEnabled(false)
			end
		end
	end

	CloseDermaMenus()
	gui.EnableScreenClicker(false)

	-- slide the active content panel off-screen right and the button
	-- column off-screen left (mirrors the intro slide), then remove.
	-- use the tab frame, not activePanel: sections are docked children
	-- whose position is owned by the frame.
	local closeEntry = self.activeEntry
	local closePanel = closeEntry and IsValid(closeEntry.panel) and closeEntry.panel or nil
	local panelStartX = closePanel and closePanel.x or 0
	local panelY = self:GetPanelY()
	local panelOffX = ScrW() + ix.cw.S(400)
	local columnStartX = self.columnX or ix.cw.S(TAB_X)
	local columnOffX = -ix.cw.S(400)

	self:CreateAnimation(animationTime * 0.5, {
		target = {closeFraction = 1},
		easing = "inQuint",

		Think = function(animation, panel)
			local f = panel.closeFraction

			if (IsValid(closePanel)) then
				closePanel:SetPos(panelStartX + (panelOffX - panelStartX) * f, panelY)
			end

			panel.columnX = columnStartX + (columnOffX - columnStartX) * f
		end,

		OnComplete = function(animation, panel)
			if (IsValid(panel.projectedTexture)) then
				panel.projectedTexture:Remove()
			end

			BaseClass.Remove(panel)
		end
	})
end

vgui.Register("ixMenu", PANEL, "DPanel")

if (IsValid(ix.gui.menu)) then
	ix.gui.menu:Remove()
end

ix.gui.lastMenuTab = nil
