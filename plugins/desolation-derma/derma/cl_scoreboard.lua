-- clockwork-style scoreboard, rebuilt natively for helix.
-- replicates cwScoreboard / cwScoreboardItem from clockwork's framework
-- derma with the hl2rp theme values: grunge transparent panel background,
-- class-grouped forms, 52px rows with model icon + steam avatar + name +
-- faction/description, fade-sliced row background at white alpha 100.
-- helix data flow preserved: faction teams, recognition hooks, character
-- descriptions, ShouldShowPlayerOnScoreboard, player context menu hook.

-- row background slice (hl2rp SCOREBOARD_ITEM_SLICED: grunge/fade, 8)
local rowSlice = ix.cw.Slice("vectorerror/gui/fade.png", 8)
local ROW_BG = Color(255, 255, 255, 100)

-- character icon: helix's spawnicon renderer with recognition tinting.
-- kept from the framework implementation (ModelImage generation contract).
local PANEL = {}
local BODYGROUPS_EMPTY = "000000000"

AccessorFunc(PANEL, "model", "Model", FORCE_STRING)
AccessorFunc(PANEL, "bHidden", "Hidden", FORCE_BOOL)

function PANEL:Init()
	self:SetSize(64, 64)
	self.bodygroups = BODYGROUPS_EMPTY
end

function PANEL:SetModel(model, skin, bodygroups)
	model = model:gsub("\\", "/")

	if (isstring(bodygroups)) then
		if (bodygroups:len() == 9) then
			for i = 1, bodygroups:len() do
				self:SetBodygroup(i, tonumber(bodygroups[i]) or 0)
			end
		else
			self.bodygroups = BODYGROUPS_EMPTY
		end
	end

	self.model = model
	self.skin = skin
	self.path = "materials/spawnicons/" ..
		model:sub(1, #model - 4) ..
		((isnumber(skin) and skin > 0) and ("_skin" .. tostring(skin)) or "") ..
		(self.bodygroups != BODYGROUPS_EMPTY and ("_" .. self.bodygroups) or "") ..
		".png"

	local material = Material(self.path, "smooth")

	if (material:IsError()) then
		self.id = "ixScoreboardIcon" .. self.path
		self.renderer = self:Add("ModelImage")
		self.renderer:SetVisible(false)
		self.renderer:SetModel(model, skin, self.bodygroups)
		self.renderer:RebuildSpawnIcon()

		hook.Add("SpawniconGenerated", self.id, function(lastModel, filePath, modelsLeft)
			filePath = filePath:gsub("\\", "/"):lower()

			if (filePath == self.path) then
				hook.Remove("SpawniconGenerated", self.id)

				self.material = Material(filePath, "smooth")
				self.renderer:Remove()
			end
		end)
	else
		self.material = material
	end
end

function PANEL:SetBodygroup(k, v)
	if (k < 0 or k > 8 or v < 0 or v > 9) then
		return
	end

	self.bodygroups = self.bodygroups:SetChar(k + 1, v)
end

function PANEL:GetModel()
	return self.model or "models/error.mdl"
end

function PANEL:GetSkin()
	return self.skin or 1
end

function PANEL:DoClick()
end

function PANEL:DoRightClick()
end

function PANEL:OnMouseReleased(key)
	if (key == MOUSE_LEFT) then
		self:DoClick()
	elseif (key == MOUSE_RIGHT) then
		self:DoRightClick()
	end
end

function PANEL:Paint(width, height)
	if (!self.material) then
		return
	end

	surface.SetMaterial(self.material)
	surface.SetDrawColor(self.bHidden and color_black or color_white)
	surface.DrawTexturedRect(0, 0, width, height)
end

function PANEL:Remove()
	if (self.id) then
		hook.Remove("SpawniconGenerated", self.id)
	end
end

vgui.Register("ixScoreboardIcon", PANEL, "Panel")

-- cwScoreboardItem: 52px row, model icon at 6,6 (40x40), steam avatar at
-- 46,6 (40x40), name at 94,2, faction/description tucked under the name.
PANEL = {}

function PANEL:Init()
	self:SetTall(ix.cw.S(52))

	self.icon = self:Add("ixScoreboardIcon")
	self.icon:SetSize(ix.cw.S(40), ix.cw.S(40))

	self.icon.DoClick = function()
		self:OpenPlayerMenu()
	end

	self.icon.DoRightClick = function()
		self:OpenPlayerMenu()
	end

	self.icon:SetHelixTooltip(function(tooltip)
		local client = self.player

		if (IsValid(self) and IsValid(client)) then
			ix.hud.PopulatePlayerTooltip(tooltip, client)
		end
	end)

	self.avatar = self:Add("AvatarImage")
	self.avatar:SetSize(ix.cw.S(40), ix.cw.S(40))

	self.avatarButton = self.avatar:Add("DButton")
	self.avatarButton:Dock(FILL)
	self.avatarButton:SetText("")
	self.avatarButton:SetDrawBorder(false)
	self.avatarButton:SetDrawBackground(false)
	self.avatarButton.DoClick = function()
		if (IsValid(self.player)) then
			self.player:ShowProfile()
		end
	end

	self.name = self:Add("DLabel")
	self.name:SetFont("ixCWMenuTiny")
	self.name:SetTextColor(color_white)
	self.name:SetExpensiveShadow(1, ix.cw.shadow)

	self.nextThink = CurTime() + 1
end

function PANEL:OpenPlayerMenu()
	local client = self.player

	if (!IsValid(client)) then
		return
	end

	local menu = DermaMenu()

	menu:AddOption(L("viewProfile"), function()
		client:ShowProfile()
	end)

	menu:AddOption(L("copySteamID"), function()
		SetClipboardText(client:IsBot() and client:EntIndex() or client:SteamID())
	end)

	hook.Run("PopulateScoreboardPlayerMenu", client, menu)
	menu:Open()
end

function PANEL:SetPlayer(client)
	self.player = client
	self.team = client:Team()
	self.character = client:GetCharacter()

	if (client:IsBot()) then
		self.avatar:SetPlayer(client)
	else
		self.avatar:SetPlayer(client, 64)
	end

	self.avatarButton:SetTooltip(client:Nick() .. "\n" .. (client:IsBot() and "BOT" or client:SteamID()))

	self:Update()
end

function PANEL:Update()
	local client = self.player

	if (!IsValid(client)) then
		return
	end

	local model = client:GetModel()
	local skin = client:GetSkin()
	local name = client:GetName()
	local character = client:GetCharacter()
	local faction = character and ix.faction.indices[character:GetFaction()]

	-- unrecognized characters show a blacked-out icon (clockwork shows an
	-- unknown image; helix's recognition system tints the model instead)
	local bRecognize = false
	local localCharacter = LocalPlayer():GetCharacter()

	if (localCharacter and character) then
		bRecognize = hook.Run("IsCharacterRecognized", localCharacter, character:GetID())
			or hook.Run("IsPlayerRecognized", client)
	end

	self.icon:SetHidden(!bRecognize)
	self:SetZPos(bRecognize and 1 or 2)

	for _, v in pairs(client:GetBodyGroups()) do
		self.icon:SetBodygroup(v.id, client:GetBodygroup(v.id))
	end

	if (self.icon:GetModel() != model or self.icon:GetSkin() != skin) then
		self.icon:SetModel(model, skin)
	end

	if (self.name:GetText() != name) then
		self.name:SetText(name)
		self.name:SizeToContents()
	end

	-- faction color on the name when the faction defines one
	if (faction and faction.color) then
		self.name:SetTextColor(faction.color)
	else
		self.name:SetTextColor(color_white)
	end
end

function PANEL:Think()
	if (CurTime() >= self.nextThink) then
		local client = self.player

		if (!IsValid(client) or !client:GetCharacter() or self.character != client:GetCharacter() or self.team != client:Team()) then
			local parent = self:GetParent()
			self:Remove()

			if (IsValid(parent)) then
				parent:InvalidateLayout(true)
			end
		else
			self:Update()
		end

		self.nextThink = CurTime() + 1
	end
end

function PANEL:PerformLayout(w, h)
	local pad = ix.cw.S(6)
	local iconSize = ix.cw.S(40)

	self.icon:SetPos(pad, pad)
	self.icon:SetSize(iconSize, iconSize)
	self.avatar:SetPos(pad + iconSize, pad)
	self.avatar:SetSize(iconSize, iconSize)

	local textX = pad + iconSize * 2 + ix.cw.S(8)
	self.name:SizeToContents()
	self.name:SetPos(textX, h * 0.5 - self.name:GetTall() * 0.5)
end

function PANEL:Paint(width, height)
	rowSlice:Draw(0, 0, width, height, ROW_BG)
	return true
end

vgui.Register("ixScoreboardRow", PANEL, "DPanel")

-- class/faction grouping form (cwBasicForm with the faction name title)
PANEL = {}

function PANEL:Init()
	self:SetAutoSize(true)
	self:SetSpacing(ix.cw.S(4))
	self:SetPadding(ix.cw.S(4))
	self:SetPaintBackground(false)

	self.rows = {}
	self.nextThink = 0
end

function PANEL:SetFaction(faction)
	self.faction = faction
	self:SetText(L(faction.name))

	if (faction.color) then
		self.Label:SetTextColor(faction.color)
	end
end

function PANEL:AddPlayer(client)
	if (!IsValid(client) or !client:GetCharacter() or hook.Run("ShouldShowPlayerOnScoreboard", client) == false) then
		return false
	end

	-- one row per player across all forms (a faction change moves the row)
	if (IsValid(client.ixScoreboardSlot)) then
		if (client.ixScoreboardSlot:GetParent() == self:GetCanvas()) then
			return false
		end

		client.ixScoreboardSlot:Remove()
	end

	local row = vgui.Create("ixScoreboardRow", self)
	row:SetPlayer(client)
	row:SetWide(math.max(self:GetWide() - ix.cw.S(16), ix.cw.S(200)))
	self:AddItem(row)

	self.rows[#self.rows + 1] = row
	client.ixScoreboardSlot = row

	return true
end

function PANEL:Update()
	local faction = self.faction

	if (!faction or team.NumPlayers(faction.index) == 0) then
		self:SetVisible(false)
		return
	end

	local bHasPlayers

	for _, client in ipairs(team.GetPlayers(faction.index)) do
		-- AddItem reparents rows to the scroll canvas, so compare against
		-- the canvas, not the form itself
		if (!IsValid(client.ixScoreboardSlot) or client.ixScoreboardSlot:GetParent() != self:GetCanvas()) then
			if (self:AddPlayer(client)) then
				bHasPlayers = true
			end
		else
			client.ixScoreboardSlot:Update()
			bHasPlayers = true
		end
	end

	self:SetVisible(bHasPlayers or false)
end

-- keep row widths in sync with the form width
function PANEL:PerformLayout(w, h)
	DPanelList.PerformLayout(self, w, h)

	local rowWidth = math.max(w - ix.cw.S(16), ix.cw.S(200))

	for _, row in ipairs(self.rows) do
		if (IsValid(row)) then
			row:SetWide(rowWidth)
		end
	end
end

vgui.Register("ixScoreboardFaction", PANEL, "ixCWBasicForm")

-- main scoreboard panel: grunge background, help text, faction forms
PANEL = {}

function PANEL:Init()
	if (IsValid(ix.gui.scoreboard)) then
		ix.gui.scoreboard:Remove()
	end

	self.factions = {}
	self.nextThink = 0

	self.list = self:Add("ixCWPanelList")
	self.list:Dock(FILL)
	self.list:DockMargin(ix.cw.S(4), ix.cw.S(4), ix.cw.S(4), ix.cw.S(4))
	self.list:SetPadding(ix.cw.S(8))
	self.list:SetSpacing(ix.cw.S(8))
	self.list:SetBackgroundColor(Color(0, 0, 0, 0))

	-- DScrollPanel's scrollbar is always active; style it to match the
	-- grunge theme instead of the default derma bar
	local vbar = self.list:GetVBar()
	vbar:SetWide(ix.cw.S(6))
	vbar:SetHideButtons(true)
	vbar.Paint = function(_, w, h)
		ix.cw.bgSmall:Draw(0, 0, w, h, Color(80, 80, 80, 150), 3)
	end
	vbar.btnGrip.Paint = function(_, w, h)
		ix.cw.bgSmall:Draw(0, 0, w, h, Color(180, 180, 180, 200), 3)
	end

	local help = vgui.Create("DLabel", self)
	help:SetText("Click a character's model icon for options. Click their avatar to view their Steam profile.")
	help:SetFont("ixCWMenuTiny")
	help:SetTextColor(color_white)
	help:SetExpensiveShadow(1, ix.cw.shadow)
	help:SetWrap(true)
	help:SetAutoStretchVertical(true)
	help:SetTextInset(ix.cw.S(8), ix.cw.S(4))
	self.list:AddItem(help)

	for i = 1, #ix.faction.indices do
		local faction = ix.faction.indices[i]
		local form = vgui.Create("ixScoreboardFaction", self)
		form:SetFaction(faction)
		self.list:AddItem(form)

		self.factions[i] = form
	end

	ix.gui.scoreboard = self
end

function PANEL:Think()
	if (CurTime() >= self.nextThink) then
		for i = 1, #self.factions do
			self.factions[i]:Update()
		end

		self.nextThink = CurTime() + 0.5
	end
end

function PANEL:Paint(width, height)
	ix.cw.bgTransparent:Draw(0, 0, width, height, color_white, 8)
	return true
end

vgui.Register("ixScoreboard", PANEL, "EditablePanel")

hook.Add("CreateMenuButtons", "ixScoreboard", function(tabs)
	tabs["scoreboard"] = function(container)
		local panel = container:Add("ixScoreboard")
		panel:Dock(FILL)
	end
end)
