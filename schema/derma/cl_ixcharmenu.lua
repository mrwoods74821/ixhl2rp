--[[---------------------------------------------------------------------------
	Character menu override: horizontal button bar docked to the top of the
	screen. The centered title band from the framework is left untouched.

	The schema's derma folder loads after the framework's core/derma, so
	mutating the registered panel tables here applies to every character
	menu created from then on (vgui.GetControlTable pattern, same as
	helix/gamemode/core/derma/cl_overrides.lua).

	ixCharMenuButtonList is shared: the main panel uses it as the button
	bar, the load panel reuses the same class as its scrolling character
	list. Only the main panel's instance gets the horizontal layout; the
	character list keeps the framework behavior. Derma can call
	PerformLayout with no arguments (see ScrollToChild), so sizes come
	from GetSize() and never from the arguments.
-----------------------------------------------------------------------------]]

local buttonGap = ScreenScale(14) * 0.5

local buttonList = vgui.GetControlTable("ixCharMenuButtonList")
local mainPanel = vgui.GetControlTable("ixCharMenuMain")
local dscrollPanel = vgui.GetControlTable("DScrollPanel")

-- true when this instance is the main panel's button bar (field assigned
-- by the framework Init before any buttons are added)
local function isButtonBar(panel)
	local parent = panel:GetParent()

	return parent ~= nil and parent.mainButtonList == panel
end

local function isButtonChild(panel, child)
	return child ~= panel:GetCanvas() and child ~= panel.VBar
end

local function getRowHeight(panel)
	local tallest = 0

	for _, v in ipairs(panel:GetChildren()) do
		if (isButtonChild(panel, v)) then
			tallest = math.max(tallest, v:GetTall())
		end
	end

	return tallest
end

-- horizontal row of buttons, centered in the panel
local function layoutButtonRow(panel, width, height)
	local buttons = {}
	local totalWidth = 0

	for _, v in ipairs(panel:GetChildren()) do
		if (isButtonChild(panel, v) and v:IsVisible()) then
			table.insert(buttons, v)
			totalWidth = totalWidth + v:GetWide()
		end
	end

	if (#buttons == 0) then
		return
	end

	totalWidth = totalWidth + buttonGap * (#buttons - 1)

	local x = math.max(0, (width - totalWidth) * 0.5)

	for _, v in ipairs(buttons) do
		v:SetPos(x, math.max(0, (height - v:GetTall()) * 0.5))
		x = x + v:GetWide() + buttonGap
	end
end

local baseAdd = buttonList.Add
function buttonList:Add(name)
	local panel = baseAdd(self, name)

	if (isButtonBar(self) and IsValid(panel)) then
		-- undock so the row layout owns the position; SizeToContents owns the size
		panel:Dock(NODOCK)
	end

	return panel
end

local baseSizeToContents = buttonList.SizeToContents
function buttonList:SizeToContents()
	if (!isButtonBar(self)) then
		return baseSizeToContents(self)
	end

	local parent = self:GetParent()
	local padding = parent.GetPadding and parent:GetPadding() or 8

	self:SetSize(parent:GetWide() - padding * 2, math.max(getRowHeight(self), 1))
	self:InvalidateLayout(true)
end

local basePerformLayout = dscrollPanel.PerformLayout
function buttonList:PerformLayout(width, height)
	width, height = self:GetSize()

	if (basePerformLayout ~= nil) then
		basePerformLayout(self, width, height)
	end

	if (isButtonBar(self)) then
		layoutButtonRow(self, width, height)
	end
end

function mainPanel:PerformLayout(width, height)
	width, height = self:GetSize()

	local padding = self:GetPadding()

	self.mainButtonList:SetSize(width - padding * 2, math.max(getRowHeight(self.mainButtonList), 1))
	self.mainButtonList:SetPos(padding, padding)
end
