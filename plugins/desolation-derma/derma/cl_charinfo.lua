-- F1 character info menu (Clockwork's info menu replica). hold F1
-- (gm_showhelp) to show a centered character info card with the limb
-- damage body diagram to its right; release to close, exactly like
-- Clockwork's IsInfoMenuOpen/KEY_F1 think loop.
--
-- info card: character name, class, faction, money (Clockwork
-- GetPlayerInfoText: NAME/CLASS sub-boxes + CASH line). limb diagram:
-- Clockwork DrawDateTime's limb block -- body silhouette at 150 alpha,
-- each limb overlaid tinted by its health color, hover for the
-- "Limb: N% health" list.

local PANEL = {}

function PANEL:Init()
	self:SetSize(ScrW(), ScrH())
	self:SetPos(0, 0)
	self:MakePopup()

	self.alpha = 0
	self:AlphaTo(255, 0.2, 0)

	-- character info card (left) ------------------------------------
	self.card = self:Add("DPanel")
	self.card:SetPaintBackground(false)

	local character = LocalPlayer():GetCharacter()
	local lines = {}

	if (character) then
		local money = character:GetMoney()

		if (money > 0) then
			lines[#lines + 1] = {text = "CASH: " .. ix.currency.Get(money), color = color_white}
		end

		lines[#lines + 1] = {text = "NAME: " .. character:GetName(), color = ix.cw.information, big = true}

		local class = ix.class.list[character:GetClass()]

		if (class) then
			lines[#lines + 1] = {text = "CLASS: " .. L(class.name), color = ix.cw.information, big = true}
		end

		local faction = ix.faction.indices[LocalPlayer():Team()]

		if (faction) then
			lines[#lines + 1] = {text = "FACTION: " .. L(faction.name), color = ix.cw.information, big = true}
		end
	end

	self.lines = lines

	-- measure the info lines; the description is wrapped to the final
	-- card width with markup so its height is known up front (no dock
	-- margins or deferred timers, which raced the layout and produced
	-- short/stretched cards)
	local pad = ix.cw.S(12)
	local width, linesHeight = ix.cw.S(220), ix.cw.S(8)

	for _, line in ipairs(lines) do
		surface.SetFont(line.big and "ixCWFormTitle" or "ixCWTooltipText")
		local w, h = surface.GetTextSize(line.text)
		width = math.max(width, w + pad * 2)
		linesHeight = linesHeight + h + ix.cw.S(6)
	end

	-- description markup wrapped to the card's inner width
	local descHeight = 0

	if (character) then
		local description = character:GetDescription()

		if (description and description != "") then
			self.descMarkup = ix.markup.Parse(
				'<font=ixCWTooltipText>' .. description:gsub("<", "&lt;") .. '</font>',
				width - pad * 2
			)

			descHeight = self.descMarkup:GetHeight() + ix.cw.S(10)
		end
	end

	self.card:SetSize(width, linesHeight + descHeight + ix.cw.S(8))
	self.card.Paint = function(this, w, h)
		ix.cw.bgTransparent:Draw(0, 0, w, h, Color(255, 255, 255, 140))

		local y = ix.cw.S(8)

		for _, line in ipairs(self.lines) do
			local font = line.big and "ixCWFormTitle" or "ixCWTooltipText"

			draw.SimpleText(line.text, font, pad, y, line.color, TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)

			surface.SetFont(font)
			local _, th = surface.GetTextSize(line.text)
			y = y + th + ix.cw.S(6)
		end

		if (self.descMarkup) then
			self.descMarkup:draw(pad, y + ix.cw.S(2), TEXT_ALIGN_LEFT, TEXT_ALIGN_TOP)
		end
	end

	-- clickable description region: opens the framework's CharDesc
	-- string editor (server RequestString, same as the you-tab label)
	if (self.descMarkup) then
		self.descButton = self.card:Add("DButton")
		self.descButton:SetText("")
		self.descButton:SetCursor("hand")
		self.descButton:SetTooltip("Click to edit your character description.")
		self.descButton:SetPos(pad, linesHeight + ix.cw.S(2))
		self.descButton:SetSize(width - pad * 2, descHeight - ix.cw.S(6))
		self.descButton.Paint = function(this, w, h)
			if (this:IsHovered()) then
				surface.SetDrawColor(243, 210, 104, 25)
				surface.DrawRect(0, 0, w, h)
			end
		end
		self.descButton.DoClick = function()
			ix.command.Send("CharDesc")
		end
	end

	-- limb diagram (right of the card, Clockwork's 120x240 at 1080p) --
	self.limbPanel = self:Add("DPanel")
	self.limbPanel:SetSize(ix.cw.S(120), ix.cw.S(240))
	self.limbPanel:SetPaintBackground(false)
	self.limbPanel.Paint = function(this, w, h)
		-- body silhouette
		surface.SetDrawColor(255, 255, 255, 150)
		surface.SetMaterial(ix.limb.textures["body"])
		surface.DrawTexturedRect(0, 0, w, h)

		-- each limb tinted by health (Clockwork limb:GetColor ramp)
		for hitGroup, name in pairs(ix.limb.names) do
			local health = ix.limb.GetHealth(hitGroup)
			local color = ix.limb.GetColor(health)

			surface.SetDrawColor(color.r, color.g, color.b, 150)
			surface.SetMaterial(ix.limb.textures[hitGroup])
			surface.DrawTexturedRect(0, 0, w, h)
		end
	end

	-- hover tooltip: each limb's condition (the mental-state phrase now
	-- lives in the inner-thoughts panel on the left). the populate logic is
	-- shared so a Think hook can refresh the visible rows in real-time.
	local function PopulateStatus(collector)
		local title = collector("title")
		title:SetImportant()
		title:SetText("STATUS")
		title:SizeToContents()

		-- head first, then torso, then limbs (readable order)
		local order = {HITGROUP_HEAD, HITGROUP_CHEST, HITGROUP_STOMACH,
			HITGROUP_LEFTARM, HITGROUP_RIGHTARM, HITGROUP_LEFTLEG, HITGROUP_RIGHTLEG}

		for _, hitGroup in ipairs(order) do
			local health = ix.limb.GetHealth(hitGroup)
			local row = collector("limb" .. hitGroup)

			-- the limb's status word reflects its current state, in priority
			-- order: BLEEDING > BANDAGED > conditions (FROSTBITE/BURNT/INFECTED)
			-- > the normal health word (Good/Wounded/...). multiple conditions
			-- are joined with " & ".
			local statusWord
			local statusColor

			if (ix.limb.IsBleeding and ix.limb.IsBleeding(hitGroup)) then
				statusWord = "Bleeding"
				statusColor = Color(222, 57, 57)
			elseif (ix.limb.IsBandaged and ix.limb.IsBandaged(hitGroup)) then
				statusWord = "Bandaged"
				statusColor = Color(120, 220, 120)
			else
				local present = ix.limb.GetConditions and ix.limb.GetConditions(hitGroup) or {}

				if (#present > 0) then
					local labels = {}

					for _, condition in ipairs(present) do
						local meta = ix.limb.conditions[condition]
						labels[#labels + 1] = meta and meta.label or (condition:sub(1, 1):upper() .. condition:sub(2))
					end

					statusWord = table.concat(labels, " & ")
					-- color by the first (highest-priority) condition
					local firstMeta = ix.limb.conditions[present[1]]
					statusColor = firstMeta and firstMeta.color or ix.limb.GetColor(health)
				else
					statusWord = ix.limb.GetStatusWord(health)
					statusColor = ix.limb.GetColor(health)
				end
			end

			row:SetText(ix.limb.names[hitGroup] .. ": " .. statusWord)
			row:SetTextColor(statusColor)
			row:SizeToContents()
		end

		-- bottom padding so the last limb (Right Leg) isn't clipped by the
		-- tooltip's scissor rect
		local bottom = collector("bottomPad")
		bottom:SetText("")
		bottom:SetTall(ix.cw.S(6))
	end

	self.limbPanel:SetHelixTooltip(function(tooltip)
		PopulateStatus(function(id)
			return tooltip:AddRow(id)
		end)
	end)

	-- right-click the limb diagram: list bandaged limbs so a healed one's
	-- bandage can be removed (comes back dirty). still-healing limbs show
	-- their progress and can't be removed yet.
	self.limbPanel.OnMousePressed = function(panel, code)
		if (code != MOUSE_RIGHT) then
			return
		end

		local character = LocalPlayer():GetCharacter()

		if (!character) then
			return
		end

		local bandaged = character:GetData("limbBandaged", {})

		if (!next(bandaged)) then
			return
		end

		local menu = DermaMenu()
		local order = {HITGROUP_HEAD, HITGROUP_CHEST, HITGROUP_STOMACH,
			HITGROUP_LEFTARM, HITGROUP_RIGHTARM, HITGROUP_LEFTLEG, HITGROUP_RIGHTLEG}
		local bAny = false

		for _, hitGroup in ipairs(order) do
			if (bandaged[hitGroup]) then
				local health = ix.limb.GetHealth(hitGroup)
				local healed = health >= 100
				local label = ix.limb.names[hitGroup] .. (healed and " — remove bandage" or " — remove early (may re-bleed, " .. math.floor(health) .. "% healed)")

				local option = menu:AddOption(label, function()
					ix.limb.RequestRemoveBandage(hitGroup)
					surface.PlaySound("buttons/button14.wav")
				end)

				option:SetImage(healed and "icon16/heart_delete.png" or "icon16/heart.png")
				bAny = true
			end
		end

		if (bAny) then
			menu:Open()
		end
	end

	-- live refresh: Helix builds the tooltip once on hover and never updates
	-- it, so limb/mental changes only show after re-hovering. find the open
	-- tooltip each tick and rewrite its rows in place (no rebuild, no flicker).
	local nextRefresh = 0

	self.limbPanel.Think = function(panel)
		if (CurTime() < nextRefresh) then
			return
		end

		nextRefresh = CurTime() + 0.1

		-- locate the visible tooltip built from this panel's callback
		local tooltip
		for _, v in ipairs(vgui.GetWorldPanel():GetChildren()) do
			if (IsValid(v) and v.GetRow and v:GetRow("title")
				and v:GetRow("limb" .. HITGROUP_HEAD)) then
				tooltip = v

				break
			end
		end

		if (!IsValid(tooltip)) then
			return
		end

		-- capture the desired text/color/height per row via a lightweight
		-- proxy, then apply only what changed to the real rows
		local desired = {}

		PopulateStatus(function(id)
			local entry = {}
			desired[id] = entry

			return {
				SetImportant = function() end,
				SetText = function(_, text) entry.text = text end,
				SetTextColor = function(_, color) entry.color = color end,
				SetTall = function(_, tall) entry.tall = tall end,
				SizeToContents = function() end
			}
		end)

		local bChanged = false

		for id, entry in pairs(desired) do
			local row = tooltip:GetRow(id)

			if (IsValid(row)) then
				if (entry.text and row:GetText() != entry.text) then
					row:SetText(entry.text)
					row:SizeToContents()
					bChanged = true
				end

				if (entry.color) then
					local current = row:GetTextColor()

					if (!current or current.r != entry.color.r or current.g != entry.color.g
						or current.b != entry.color.b or current.a != entry.color.a) then
						row:SetTextColor(entry.color)
						bChanged = true
					end
				end

				if (entry.tall and row:GetTall() != entry.tall) then
					row:SetTall(entry.tall)
					bChanged = true
				end
			end
		end

		if (bChanged) then
			tooltip:SizeToContents()
		end
	end

	self:BuildThoughts()
	self:BuildActs()
	self:PositionPanels()
end

-- inner-thoughts panel (left): a scrolling log of everything affecting the
-- character, newest at the bottom, each line colored by severity. thoughts
-- are appended only when something happens (event-driven); nothing rotates
-- or refreshes on a timer.
function PANEL:BuildThoughts()
	self.thoughtPanel = self:Add("DPanel")
	self.thoughtPanel:SetPaintBackground(false)
	self.thoughtPanel.Paint = function(this, w, h)
		ix.cw.bgTransparent:Draw(0, 0, w, h, Color(255, 255, 255, 140))
	end

	-- title
	self.thoughtTitle = self.thoughtPanel:Add("DLabel")
	self.thoughtTitle:SetFont("ixCWFormTitle")
	self.thoughtTitle:SetText("INNER THOUGHTS")
	self.thoughtTitle:SetTextColor(ix.cw.information)
	self.thoughtTitle:Dock(TOP)
	self.thoughtTitle:DockMargin(ix.cw.S(12), ix.cw.S(10), ix.cw.S(12), ix.cw.S(6))
	self.thoughtTitle:SizeToContents()

	-- scrolling log of recent thoughts
	self.thoughtScroll = self.thoughtPanel:Add("DScrollPanel")
	self.thoughtScroll:Dock(FILL)
	self.thoughtScroll:DockMargin(ix.cw.S(8), 0, ix.cw.S(8), ix.cw.S(10))

	self.thoughtList = self.thoughtScroll:Add("DPanel")
	self.thoughtList:Dock(TOP)
	self.thoughtList:SetPaintBackground(false)
	self.thoughtList.PerformLayout = function(this, w, h)
		local y = 0

		for _, child in ipairs(this:GetChildren()) do
			child:SetPos(0, y)
			child:SetWide(w)
			y = y + child:GetTall() + ix.cw.S(4)
		end

		this:SetTall(y)
	end

	-- rebuild the log rows (only when a new thought arrives, not every tick)
	self.RefreshThoughts = function(this)
		if (!IsValid(this.thoughtPanel)) then
			return
		end

		-- rebuild log rows (oldest first, newest at the bottom)
		this.thoughtList:Clear()

		local log = ix.thoughts and ix.thoughts.log or {}

		for _, entry in ipairs(log) do
			local label = this.thoughtList:Add("DLabel")
			label:SetFont("ixCWTooltipText")
			label:SetText(entry.text)
			label:SetTextColor(entry.color)
			label:SetWrap(true)
			label:SetAutoStretchVertical(true)
			label:Dock(TOP)
			label:DockMargin(ix.cw.S(4), 0, ix.cw.S(4), 0)
		end

		this.thoughtList:InvalidateLayout(true)

		-- keep the newest thought in view
		local children = this.thoughtList:GetChildren()
		this.thoughtScroll:ScrollToChild(children[#children] or this.thoughtList)
	end

	self:RefreshThoughts()
end

-- quick actions: act dropdown plays single-variant acts on selection;
-- multi-variant acts reveal a variant dropdown that plays on selection.
-- runs the same Act<Name> chat commands the act plugin registers
-- (ix.command.Send), so all server-side checks stay in force.
local function StyleCombo(combo, placeholder)
	combo:SetFont("ixCWInputSmall")
	combo:SetSortItems(false)
	combo:SetTall(ix.cw.S(26))
	combo:SetTextInset(ix.cw.S(8), 0)
	combo:SetTextColor(color_white)
	combo:SetExpensiveShadow(1, ix.cw.shadow)
	combo:SetValue(placeholder)

	-- grunge box + amber hover, same treatment as the form ComboBox
	combo.Paint = function(this, w, h)
		ix.cw.bgSmall:Draw(0, 0, w, h, Color(150, 150, 150, 255), 4)

		if (this.Hovered or this:IsMenuOpen()) then
			ix.cw.bgSmall:Draw(0, 0, w, h, ColorAlpha(ix.cw.targetID, 40), 4)
		end
	end

	combo.DropButton.Paint = function(_, w, h)
		local cx, cy = w * 0.5, h * 0.5
		surface.SetDrawColor(255, 255, 255, 200)
		surface.DrawLine(cx - 4, cy - 2, cx, cy + 2)
		surface.DrawLine(cx, cy + 2, cx + 4, cy - 2)
	end
end

function PANEL:BuildActs()
	if (!ix.act or !ix.act.stored) then
		return
	end

	local modelClass = ix.anim.GetModelClass(LocalPlayer():GetModel())
	local acts = {}

	for name, classes in pairs(ix.act.stored) do
		local data = classes[modelClass]

		if (data) then
			acts[#acts + 1] = {name = name, variants = #data.sequence}
		end
	end

	if (#acts == 0) then
		return
	end

	table.sort(acts, function(a, b)
		return a.name < b.name
	end)

	self.actForm = self:Add("ixCWBasicForm")
	self.actForm:SetText("Quick Actions")

	-- shared send: same Act<Name> chat command path, server checks intact
	local function Perform(act, variant)
		if ((self.nextAct or 0) > CurTime()) then
			return
		end

		self.nextAct = CurTime() + 0.5

		if (variant and variant > 1) then
			ix.command.Send("Act" .. act.name, variant)
		else
			ix.command.Send("Act" .. act.name)
		end

		surface.PlaySound("buttons/button14.wav")
	end

	-- variant dropdown: created up front and kept hidden until a
	-- multi-variant act is picked. it is added to the form between the act
	-- dropdown and the sleep button so it always appears directly below the
	-- animation selection; DPanelList skips invisible items, so a hidden
	-- combo takes no space for single-variant acts
	local variantCombo = vgui.Create("DComboBox", self.actForm)
	StyleCombo(variantCombo, "Select a variant...")
	variantCombo:SetTooltip("Choose a variant to perform.")
	variantCombo.OnSelect = function(_, index, label, variant)
		local choiceID = self.actCombo:GetSelectedID()
		local current = choiceID and self.actCombo:GetOptionData(choiceID)

		if (current) then
			Perform(current, variant)
		end
	end
	variantCombo:SetVisible(false)

	local function ShowVariants(act)
		variantCombo:Clear()

		for variant = 1, act.variants do
			variantCombo:AddChoice("VARIANT " .. variant, variant)
		end

		variantCombo:SetValue("Select a variant...")
		variantCombo:SetVisible(true)
	end

	local function HideVariants()
		variantCombo:SetVisible(false)
	end

	-- act dropdown: single-variant acts play immediately on selection;
	-- multi-variant acts reveal the variant dropdown
	local actCombo = vgui.Create("DComboBox", self.actForm)
	StyleCombo(actCombo, "Select an act...")
	actCombo:SetTooltip("Choose an act to perform.")
	self.actCombo = actCombo

	for _, act in ipairs(acts) do
		local label = act.name:utf8upper()

		if (act.variants > 1) then
			label = label .. " (" .. act.variants .. " VARIANTS)"
		end

		actCombo:AddChoice(label, act)
	end

	actCombo.OnSelect = function(_, index, label, act)
		if (act.variants > 1) then
			ShowVariants(act)
		else
			HideVariants()

			Perform(act, 1)
		end

		self.actForm:InvalidateLayout(true)
	end

	self.actForm:AddItem(actCombo)

	-- inserted directly after the act dropdown and before the sleep button,
	-- so a revealed variant dropdown always sits below the act selection
	self.actForm:AddItem(variantCombo)

	-- sleep anywhere: lie down on flat ground using the bed animations.
	-- emergency rest -- restores less fatigue than a sofa or bed.
	local sleepButton = self.actForm:Add("DButton")
	sleepButton:SetText("Sleep on ground")
	sleepButton:SetFont("ixCWInputSmall")
	sleepButton:SetTextColor(color_white)
	sleepButton:SetTall(ix.cw.S(26))
	sleepButton:SetExpensiveShadow(1, ix.cw.shadow)
	sleepButton:SetTooltip("Lie down and sleep on the ground. Requires flat ground. Restores less sleep than a bed or sofa.")
	sleepButton.Paint = function(this, w, h)
		ix.cw.bgSmall:Draw(0, 0, w, h, Color(150, 150, 150, 255), 4)

		if (this:IsHovered()) then
			ix.cw.bgSmall:Draw(0, 0, w, h, ColorAlpha(ix.cw.targetID, 40), 4)
		end
	end
	sleepButton.DoClick = function()
		net.Start("ixFurnitureGroundSleep")
		net.SendToServer()

		surface.PlaySound("buttons/button14.wav")
		self:Close()
	end

	self.actForm:AddItem(sleepButton)
end

function PANEL:PositionPanels()
	-- Clockwork: info box centered at 20% screen height, limb diagram
	-- 32px to the right of the box
	local cardX = ScrW() / 2 - self.card:GetWide() / 2
	local cardY = ScrH() * 0.2

	self.card:SetPos(cardX, cardY)
	self.limbPanel:SetPos(cardX + self.card:GetWide() + ix.cw.S(32), cardY + ix.cw.S(8))

	-- inner-thoughts panel on the left, aligned with the info card top and
	-- spanning a comfortable reading height
	if (IsValid(self.thoughtPanel)) then
		local thoughtW = ix.cw.S(300)
		local thoughtH = math.min(ScrH() * 0.6, ix.cw.S(520))
		local thoughtX = math.max(ix.cw.S(24), cardX - thoughtW - ix.cw.S(40))

		self.thoughtPanel:SetSize(thoughtW, thoughtH)
		self.thoughtPanel:SetPos(thoughtX, cardY)
	end

	-- quick actions form below the info card, matched to its width
	if (IsValid(self.actForm)) then
		self.actForm:SetWide(math.max(self.card:GetWide(), ix.cw.S(280)))
		self.actForm:InvalidateLayout(true)
		self.actForm:SetPos(cardX, cardY + self.card:GetTall() + ix.cw.S(12))
	end
end

function PANEL:OnScreenSizeChanged()
	self:SetSize(ScrW(), ScrH())
	self:PositionPanels()
end

function PANEL:Paint(width, height)
	-- light dim so the info reads over the world (Clockwork blurs; a
	-- dim is the cheap equivalent that keeps the limb colors legible)
	surface.SetDrawColor(0, 0, 0, 120)
	surface.DrawRect(0, 0, width, height)
end

function PANEL:Close()
	if (self.bClosing) then
		return
	end

	self.bClosing = true
	ix.gui.characterInfo = nil

	self:SetMouseInputEnabled(false)
	self:SetKeyboardInputEnabled(false)
	self:AlphaTo(0, 0.15, 0, function(_, this)
		if (IsValid(this)) then
			this:Remove()
		end
	end)
end

function PANEL:OnKeyCodePressed(key)
	if (key == KEY_ESCAPE or key == KEY_F1) then
		self:Close()
	end
end

vgui.Register("ixCWCharacterInfo", PANEL, "EditablePanel")

-- toggle F1 (Clockwork's hold-to-show can't host clickable buttons: the
-- menu would close the moment F1 is released to click). press F1 to open,
-- press F1 again or Escape to close.
hook.Add("PlayerBindPress", "ixCWCharacterInfoOpen", function(client, bind, pressed)
	if (bind == "gm_showhelp" and pressed) then
		if (IsValid(ix.gui.characterInfo)) then
			ix.gui.characterInfo:Close()

			return true
		end

		-- don't open over the main menu or character menu
		if (IsValid(ix.gui.menu) or (IsValid(ix.gui.characterMenu) and !ix.gui.characterMenu:IsClosing())) then
			return true
		end

		ix.gui.characterInfo = vgui.Create("ixCWCharacterInfo")

		return true
	end
end)
