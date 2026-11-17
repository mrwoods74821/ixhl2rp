-- crafting menu derma (desolation plugin). replaces the plugin's old
-- Wasteland-style list with a Clockwork cwCrafting replica built on Helix:
-- category forms of 56px blueprint icons, click-to-craft through the
-- plugin's ixCraftItem netstream message, live requirement/skill tooltips.
-- the shared recipe registry (STORED_RECIPES) and server flow stay in the
-- crafting plugin; this file only owns presentation.
--
-- Clockwork behavior kept: categories alphabetical, blueprints locked
-- behind character blueprints data, icon tinted by craftability (white =
-- can craft, grey = missing requirements), rebuild on tab select.

-- shared helpers ---------------------------------------------------------

local function GetItemName(uniqueID)
	local itemTable = ix.item.Get(uniqueID)

	return itemTable and L(itemTable.name) or uniqueID
end

-- returns bCanCraft, missing item names, missing skill names
local function CheckRecipe(recipe)
	local character = LocalPlayer():GetCharacter()
	local missingItems, missingSkills = {}, {}

	if (!character) then
		return false, missingItems, missingSkills
	end

	local inventory = character:GetInventory()

	if (inventory) then
		for uniqueID, amount in pairs(recipe.req or {}) do
			if (inventory:GetItemCount(uniqueID) < amount) then
				missingItems[#missingItems + 1] = GetItemName(uniqueID)
			end
		end
	end

	for key, value in pairs(recipe.skill or {}) do
		if (character:GetAttribute(key, 0) < value) then
			local attribute = ix.attributes.list[key]
			missingSkills[#missingSkills + 1] = attribute and L(attribute.name) or key
		end
	end

	return (#missingItems == 0 and #missingSkills == 0), missingItems, missingSkills
end

-- tooltip styled like the desolation item tooltips: amber Mailart title,
-- white Times New Roman body, requirements tinted by availability
local function PopulateRecipeTooltip(tooltip, recipe)
	local bCanCraft, missingItems, missingSkills = CheckRecipe(recipe)

	local title = tooltip:AddRow("title")
	title:SetImportant()
	title:SetText(recipe.name)
	title:SizeToContents()

	if (recipe.desc and recipe.desc != "") then
		local description = tooltip:AddRow("description")
		description:SetText(recipe.desc)
		description:SizeToContents()
	end

	local requirements = tooltip:AddRow("requirements")
	local parts = {}

	for uniqueID, amount in pairs(recipe.req or {}) do
		parts[#parts + 1] = GetItemName(uniqueID) .. " (" .. amount .. "x)"
	end

	requirements:SetText("Requirements: " .. (#parts > 0 and table.concat(parts, ", ") or "none"))
	requirements:SetTextColor(#missingItems == 0 and Color(120, 220, 120) or Color(230, 120, 100))
	requirements:SizeToContents()

	local results = tooltip:AddRow("results")
	parts = {}

	for uniqueID, amount in pairs(recipe.results or {}) do
		parts[#parts + 1] = GetItemName(uniqueID) .. " (" .. amount .. "x)"
	end

	results:SetText("Results: " .. (#parts > 0 and table.concat(parts, ", ") or "none"))
	results:SizeToContents()

	if (recipe.skill and !table.IsEmpty(recipe.skill)) then
		local skill = tooltip:AddRow("skill")
		parts = {}

		for key, value in pairs(recipe.skill) do
			local attribute = ix.attributes.list[key]
			parts[#parts + 1] = (attribute and L(attribute.name) or key) .. " (" .. value .. ")"
		end

		skill:SetText("Required Skills: " .. table.concat(parts, ", "))
		skill:SetTextColor(#missingSkills == 0 and Color(120, 220, 120) or Color(230, 120, 100))
		skill:SizeToContents()
	end

	if (recipe.blueprint) then
		local blueprint = tooltip:AddRow("blueprint")
		blueprint:SetText("Unlocked by Blueprint")
		blueprint:SetTextColor(ix.cw.targetID)
		blueprint:SizeToContents()
	end
end

-- blueprint icon: 56px model square (Clockwork cwCraftingBlueprint) -------

local CRAFT_COOLDOWN = 1.2

PANEL = {}

function PANEL:Init()
	local size = ix.cw.S(56)
	self:SetSize(size, size)

	self.icon = self:Add("ixCWSpawnIcon")
	self.icon:Dock(FILL)
end

function PANEL:SetRecipe(recipe)
	self.recipe = recipe

	self.icon:SetModel(recipe.model or "models/props_c17/oildrum001.mdl", recipe.skin or 0)
	self.icon:SetHelixTooltip(function(tooltip)
		PopulateRecipeTooltip(tooltip, self.recipe)
	end)

	self.icon.DoClick = function()
		self:Craft()
	end

	-- keep the yellow hover border under this instance override
	local basePaintOver = vgui.GetControlTable("ixCWSpawnIcon").PaintOver

	self.icon.PaintOver = function(this, w, h)
		basePaintOver(this, w, h)
	end
end

function PANEL:Craft()
	if ((self.nextCraft or 0) > CurTime()) then
		return
	end

	self.nextCraft = CurTime() + CRAFT_COOLDOWN

	netstream.Start("ixCraftItem", {self.recipe.id})
	surface.PlaySound("buttons/button14.wav")
end

-- Clockwork tints the icon by craftability; requirements change live as
-- items enter/leave the inventory, so re-check every frame like cwThink
function PANEL:Think()
	if (!self.recipe) then
		return
	end

	local bCanCraft = CheckRecipe(self.recipe)
	local tint = bCanCraft and 255 or 90

	self.icon:SetColor(Color(tint, tint, tint, 255))
end

function PANEL:Paint(width, height)
	ix.cw.bgSmallDark:Draw(0, 0, width, height, color_white)
	return true
end

vgui.Register("ixCWCraftingBlueprint", PANEL, "DPanel")

-- main crafting panel: category forms of blueprint icons (cwCrafting) -----

PANEL = {}

function PANEL:Init()
	ix.gui.crafting = self

	self:SetSize(self:GetParent():GetSize())

	self.panelList = self:Add("ixCWPanelList")
	self.panelList:Dock(FILL)
	self.panelList:SetPadding(ix.cw.S(8))
	self.panelList:SetSpacing(ix.cw.S(4))
	self.panelList:SetBackgroundColor(Color(255, 255, 255, 100))

	self:Rebuild()
end

function PANEL:Rebuild()
	self.panelList:Clear()

	local character = LocalPlayer():GetCharacter()
	local blueprints = character and character:GetData("blueprints", {}) or {}
	local categories = {}

	for id, recipe in pairs(STORED_RECIPES or {}) do
		-- blueprint recipes only show once studied (Clockwork HasObjectAccess)
		if (!recipe.blueprint or table.HasValue(blueprints, recipe.blueprint)) then
			local category = recipe.category or "Miscellaneous"
			categories[category] = categories[category] or {}
			categories[category][#categories[category] + 1] = recipe
		end
	end

	local names = {}

	for name in pairs(categories) do
		names[#names + 1] = name
	end

	table.sort(names)

	if (#names == 0) then
		local label = self.panelList:Add("DLabel")
		label:SetFont("ixCWFormLabel")
		label:SetTextColor(ix.cw.information)
		label:SetText("You have no blueprints for crafting.")
		label:SetExpensiveShadow(1, ix.cw.shadow)
		label:SizeToContents()
		label:SetTall(label:GetTall() + ix.cw.S(16))

		self.panelList:InvalidateLayout(true)
		return
	end

	for _, name in ipairs(names) do
		local recipes = categories[name]

		table.sort(recipes, function(a, b)
			return (a.name or "") < (b.name or "")
		end)

		local form = vgui.Create("ixCWBasicForm", self)
		form:SetText(name)

		local flow = vgui.Create("DPanelList", form)
		flow:EnableHorizontal(true)
		flow:SetAutoSize(true)
		flow:SetPadding(ix.cw.S(4))
		flow:SetSpacing(ix.cw.S(4))
		flow:SetPaintBackground(false)

		for _, recipe in ipairs(recipes) do
			local icon = vgui.Create("ixCWCraftingBlueprint", flow)
			icon:SetRecipe(recipe)
			flow:AddItem(icon)
		end

		form:AddItem(flow)
		self.panelList:AddItem(form)
	end

	self.panelList:InvalidateLayout(true)
end

-- rebuild whenever the tab is (re)selected so studied blueprints and
-- newly registered recipes appear without a menu restart
function PANEL:OnSelected()
	self:Rebuild()
end

function PANEL:PerformLayout(width, height)
	self.panelList:Dock(FILL)
end

function PANEL:Paint(width, height)
	ix.cw.bgTransparent:Draw(0, 0, width, height, Color(255, 255, 255, 100))
	return true
end

vgui.Register("ixCrafting", PANEL, "EditablePanel")

-- register the crafting tab (overrides the plugin's old registration;
-- desolation-derma loads after crafting alphabetically). table form with
-- OnSelected so the list rebuilds each time the tab opens.
hook.Add("CreateMenuButtons", "ixCrafting", function(tabs)
	tabs["crafting"] = {
		Create = function(info, container)
			container:Add("ixCrafting")
		end,

		OnSelected = function(info, container)
			for _, child in ipairs(container:GetChildren()) do
				if (IsValid(child) and child.Rebuild) then
					child:Rebuild()
				end
			end
		end
	}
end)
