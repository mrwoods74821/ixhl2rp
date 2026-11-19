-- credits page for the directory. desolation's own credits lead the page;
-- the helix framework credits follow below in compact form: the three core
-- developers side by side, then the framework acknowledgements.

-- desolation credits (fill in roles/names as needed)
local DESOLATION_CREDITS = {
	{"Mr Woods", {"Developer"}},
	{"Riggs", {"Server Provider"}},
	{"CloudSixteen", {"Inspiration"}}
}

local DESOLATION_MISC = {}

-- helix framework developers, shown horizontally
local HELIX_DEVS = {
	{"Alex Grist", {"creditLeadDeveloper", "creditManager"}},
	{"Igor Radovanovic", {"creditLeadDeveloper", "creditUIDesigner"}},
	{"Jaydawg", {"creditTester"}}
}

local MISC = {
	"nebulous",
	"Contributors",
	"NutScript"
}

local function padding()
	return ix.cw.S(8)
end

local function gap()
	return ix.cw.S(4)
end

-- compact fonts sized for the tab panel. created lazily: derma files
-- include alphabetically, so cl_credits loads before cl_cwcontrols defines
-- ix.cw.S — calling it at include time would error.
local function createFonts()
	surface.CreateFont("ixCWDirectoryTitle", {
		font = ix.cw.font, size = ix.cw.S(30), weight = 600, antialias = true, extended = true
	})
end

hook.Add("ScreenResolutionChanged", "ixCWDirectoryFonts", createFonts)

-- name row: name left of the divider, roles right
local PANEL = {}

function PANEL:Init()
	self:DockMargin(0, gap(), 0, 0)
	self:Dock(TOP)

	self.name = self:Add("DLabel")
	self.name:SetFont("ixCWMenuTiny")
	self.name:SetTextColor(color_white)
	self.name:SetExpensiveShadow(1, ix.cw.shadow)

	self.tags = self:Add("DLabel")
	self.tags:SetFont("ixCWMenuTiny")
	self.tags:SetTextColor(ix.cw.targetID)
	self.tags:SetExpensiveShadow(1, ix.cw.shadow)

	self:SizeToContents()
end

function PANEL:SetName(name)
	self.name:SetText(name)
end

function PANEL:SetTags(tags)
	local translated = {}

	for i = 1, #tags do
		translated[i] = L(tags[i])
	end

	self.tags:SetText(table.concat(translated, ", "))
end

function PANEL:Paint(width, height)
	surface.SetDrawColor(ix.config.Get("color"))
	surface.DrawRect(width * 0.5 - 1, 0, 1, height)
end

function PANEL:PerformLayout(width, height)
	self.name:SetPos(width * 0.5 - self.name:GetWide() - padding(), 0)
	self.tags:SetPos(width * 0.5 + padding(), 0)
end

function PANEL:SizeToContents()
	self.name:SizeToContents()
	self.tags:SizeToContents()

	self:SetTall(math.max(self.name:GetTall(), self.tags:GetTall()))
end

vgui.Register("ixCreditsRow", PANEL, "Panel")

-- horizontal developer row: name over roles, columns side by side
PANEL = {}

function PANEL:Init()
	self.entries = {}
	self:Dock(TOP)
	self:DockMargin(0, gap(), 0, 0)
end

function PANEL:AddDeveloper(name, tags)
	local nameLabel = self:Add("DLabel")
	nameLabel:SetFont("ixCWMenuTiny")
	nameLabel:SetText(name)
	nameLabel:SetTextColor(color_white)
	nameLabel:SetExpensiveShadow(1, ix.cw.shadow)
	nameLabel:SetContentAlignment(5)
	nameLabel:Dock(TOP)
	nameLabel:DockMargin(0, gap(), 0, 0)
	nameLabel:SizeToContents()

	self.entries[#self.entries + 1] = nameLabel
end

function PANEL:SizeToContents()
	local tall = 0

	for _, label in ipairs(self.entries) do
		local _, top, _, bottom = label:GetDockMargin()
		tall = tall + label:GetTall() + top + bottom
	end

	self:SetTall(tall)
end

vgui.Register("ixCreditsDevRow", PANEL, "Panel")

-- section header (both page titles use the same size and amber color)
local function addSection(parent, text)
	local header = parent:Add("DLabel")
	header:SetFont("ixCWDirectoryTitle")
	header:SetText(text:utf8upper())
	header:SetTextColor(ix.cw.information)
	header:SetExpensiveShadow(1, ix.cw.shadow)
	header:SetContentAlignment(5)
	header:DockMargin(0, padding(), 0, gap())
	header:Dock(TOP)
	header:SizeToContents()

	return header
end

-- misc entry: centered name only
local function addMisc(parent, title)
	local label = parent:Add("DLabel")
	label:SetFont("ixCWMenuTiny")
	label:SetText(title)
	label:SetTextColor(color_white)
	label:SetExpensiveShadow(1, ix.cw.shadow)
	label:SetContentAlignment(5)
	label:SizeToContents()
	label:DockMargin(0, gap(), 0, 0)
	label:Dock(TOP)
end

PANEL = {}

function PANEL:Init()
	createFonts()

	-- vector error header
	local title = self:Add("DLabel")
	title:SetFont("ixCWDirectoryTitle")
	title:SetText(("Vector Error"):utf8upper())
	title:SetTextColor(ix.cw.information)
	title:SetExpensiveShadow(1, ix.cw.shadow)
	title:SetContentAlignment(5)
	title:DockMargin(0, padding(), 0, 0)
	title:Dock(TOP)
	title:SizeToContents()

	for _, v in ipairs(DESOLATION_CREDITS) do
		local row = self:Add("ixCreditsRow")
		row:SetName(v[1])
		row:SetTags(v[2])
		row:SizeToContents()
	end

	for _, v in ipairs(DESOLATION_MISC) do
		addMisc(self, v)
	end

	-- push the helix credits down below the desolation section
	local spacer = self:Add("Panel")
	spacer:SetTall(ix.cw.S(220))
	spacer:Dock(TOP)

	-- helix framework credits below
	addSection(self, L("helix"))

	local devRow = self:Add("ixCreditsDevRow")

	for _, v in ipairs(HELIX_DEVS) do
		devRow:AddDeveloper(v[1], v[2])
	end

	devRow:SizeToContents()

	for _, v in ipairs(MISC) do
		addMisc(self, v)
	end

	self:Dock(TOP)
	self:SizeToContents()
end

function PANEL:SizeToContents()
	local height = padding()

	for _, v in pairs(self:GetChildren()) do
		local _, top, _, bottom = v:GetDockMargin()
		height = height + v:GetTall() + top + bottom
	end

	self:SetTall(height)
end

vgui.Register("ixCredits", PANEL, "Panel")

hook.Add("PopulateHelpMenu", "ixCredits", function(tabs)
	tabs["credits"] = function(container)
		container:Add("ixCredits")
	end
end)
