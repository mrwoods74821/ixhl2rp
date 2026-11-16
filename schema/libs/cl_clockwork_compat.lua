--[[--------------------------------------------------------------------
	Clockwork compatibility layer (CLIENT) for the ixhl2rp schema.

	Implements exactly the Clockwork.* surface called by the schema's
	Clockwork derma UI (schema/derma), per the full static audit.
	[PORTED] = verbatim from Clockwork framework sources
	(© CloudSixteen.com — kurozael@gmail.com).
	[ADAPTER] = backed by Helix registries (ix.*) or documented defaults.

	Clockwork is GLOBAL here: the copied panels capture it with
	`local Clockwork = Clockwork;` at file scope, exactly as they do in
	real Clockwork where the kernel defines it globally.

	Load order: schema libs load before schema derma; netstream resolves at
	call time (loaded from schema/libs/thirdparty by the schema loader).
--------------------------------------------------------------------------]]

if (!CLIENT) then return end

local mathRound, mathFloor, mathCeil, mathClamp = math.Round, math.Floor, math.Ceiling, math.Clamp
local unpack = table.unpack or unpack

Clockwork = Clockwork or {}

-- Runtime state referenced by ported bodies (idle defaults; draw paths no-op)
Clockwork.BackgroundBlurs = Clockwork.BackgroundBlurs or {}
Clockwork.CachedTextSizes = Clockwork.CachedTextSizes or {}
Clockwork.Gradients = Clockwork.Gradients or {}
Clockwork.RecognisedNames = Clockwork.RecognisedNames or {}
Clockwork.Cinematics = Clockwork.Cinematics or {}
Clockwork.OrderCooldown = Clockwork.OrderCooldown or { stored = {} }
Clockwork.GradientTexture = nil
Clockwork.ScreenBlur = false
Clockwork.BlackFadeIn = 0
Clockwork.BlackFadeOut = 0
Clockwork.CinematicBarsAlpha = 0
Clockwork.CinematicBarsDrawn = false
Clockwork.CinematicBarsTarget = 0
Clockwork.CinematicInfoAlpha = 0
Clockwork.CinematicInfoDrawn = false
Clockwork.CinematicInfoSlide = 0
Clockwork.CinematicScreenAlpha = 0
Clockwork.CinematicScreenBarLength = 0
Clockwork.CinematicScreenDone = false
Clockwork.CinematicScreenGoBack = false
Clockwork.CinematicScreenTarget = 0
Clockwork.IntroBarsMultiplier = 0
Clockwork.NoticePanel = nil
Clockwork.PlayerInfoBox = nil
Clockwork.PlayerInfoText = nil
Clockwork.TargetIDData = nil
Clockwork.RecogniseMenu = nil
Clockwork.QuickMenu = nil
Clockwork.TitledMenu = nil
Clockwork.InfoMenuPanel = nil
Clockwork.CustomCrosshair = nil
Clockwork.MarkupToolTip = nil
Clockwork.PreviousMainFont = nil
Clockwork.NextGetESPInfo = 0
Clockwork.LastDateTimeInfo = ""
Clockwork.CurrentFactionSelected = nil
Clockwork.Client = LocalPlayer()

-- [ADAPTER] Clockwork's per-player init flag; true once the local character is known.
function playerMeta:HasInitialized()
	return self == LocalPlayer() and LocalPlayer():GetCharacter() ~= nil
end

-- Kernel ------------------------------------------------------------------
Clockwork.kernel = {}
-- [PORTED]
	function Clockwork.kernel:FontScreenScale(size)
		--[[
			This will be the new method.
			return size * (ScrH() / 480.0);
		--]]
	
		return ScreenScale(size);
	end;

-- [PORTED]
	function Clockwork.kernel:DrawSimpleGradientBox(cornerSize, x, y, width, height, color, maxAlpha)
		local gradientAlpha = mathMin(color.a, maxAlpha or 100);
		
		draw.RoundedBox(cornerSize, x, y, width, height, Color(color.r, color.g, color.b, color.a * 0.75));
		
		if (x + cornerSize < x + width and y + cornerSize < y + height) then
			surface.SetDrawColor(gradientAlpha, gradientAlpha, gradientAlpha, gradientAlpha);
			surface.SetMaterial(self:GetGradientTexture());
			surface.DrawTexturedRect(x + cornerSize, y + cornerSize, width - (cornerSize * 2), height - (cornerSize * 2));
		end;
	end;

-- [PORTED]
	function Clockwork.kernel:DrawSimpleText(text, x, y, color, alignX, alignY, shadowless, shadowDepth)
		local mainTextFont = Clockwork.option:GetFont("main_text");
		local realX = mathRound(x);
		local realY = mathRound(y);
		
		if (!shadowless) then
			local outlineColor = Color(25, 25, 25, mathMin(225, color.a));
			
			for i = 1, (shadowDepth or 1) do
				draw.SimpleText(text, mainTextFont, realX + -i, realY + -i, outlineColor, alignX, alignY);
				draw.SimpleText(text, mainTextFont, realX + -i, realY + i, outlineColor, alignX, alignY);
				draw.SimpleText(text, mainTextFont, realX + i, realY + -i, outlineColor, alignX, alignY);
				draw.SimpleText(text, mainTextFont, realX + i, realY + i, outlineColor, alignX, alignY);
			end;
		end;
		
		draw.SimpleText(text, mainTextFont, realX, realY, color, alignX, alignY);
		local width, height = self:GetCachedTextSize(mainTextFont, text);
		
		return realY + height + 2, width;
	end;

-- [PORTED]
	function Clockwork.kernel:GetCachedTextSize(font, text)
		if (!Clockwork.CachedTextSizes) then
			Clockwork.CachedTextSizes = {};
		end;
		
		if (!Clockwork.CachedTextSizes[font]) then
			Clockwork.CachedTextSizes[font] = {};
		end;
		
		if (!Clockwork.CachedTextSizes[font][text]) then
			surface.SetFont(font);
			
			Clockwork.CachedTextSizes[font][text] = { surface.GetTextSize(text) };
		end;
		
		return Clockwork.CachedTextSizes[font][text][1], Clockwork.CachedTextSizes[font][text][2];
	end;

-- [PORTED]
	function Clockwork.kernel:RegisterBackgroundBlur(panel, fCreateTime)
		Clockwork.BackgroundBlurs[panel] = fCreateTime or SysTime();
	end;

-- [PORTED]
	function Clockwork.kernel:RemoveBackgroundBlur(panel)
		Clockwork.BackgroundBlurs[panel] = nil;
	end;

-- [PORTED]
function Clockwork.kernel:Replace(text, find, replace)
	return (text:gsub(find:gsub(MAGIC_CHARACTERS, "%%%1"), replace));
end;

-- [PORTED]
function Clockwork.kernel:UnpackColor(color)
	return color.r, color.g, color.b, color.a;
end;

-- [PORTED]
function Clockwork.kernel:ParseData(text)
	local classes = {"%^", "%!"};
	
	for k, v in pairs(classes) do
		for key in stringGmatch(text, v.."(.-)"..v) do
			local lower = false;
			local amount;
			
			if (stringSub(key, 1, 1) == "(" and stringSub(key, -1) == ")") then
				lower = true;
				amount = tonumber(stringSub(key, 2, -2));
			else
				amount = tonumber(key);
			end;
			
			if (amount) then
				text = stringGsub(text, v..stringGsub(key, "([%(%)])", "%%%1")..v, tostring(self:FormatCash(amount, k == 2, lower)));
			end;
		end;
	end;
	
	for k in stringGmatch(text, "%*(.-)%*") do
		k = stringGsub(k, "[%(%)]", "");
		
		if (k != "") then
			text = stringGsub(text, "%*%("..k.."%)%*", tostring(Clockwork.option:Translate(k, true)));
			text = stringGsub(text, "%*"..k.."%*", tostring(Clockwork.option:Translate(k)));
		end;
	end;
	
	if (CLIENT) then
		for k in stringGmatch(text, ":(.-):") do
			if (k != "" and input.LookupBinding(k)) then
				text = self:Replace(text, ":"..k..":", "<"..stringUpper(tostring(input.LookupBinding(k)))..">");
			end;
		end;
	end;
	
	return Clockwork.config:Parse(text);
end;

-- [PORTED]
function Clockwork.kernel:ValidateTableKeys(baseTable)
	local invalidKeys = {};

	for i = 1, #baseTable do
		if (!baseTable[i]) then
			tableInsert(invalidKeys, i);
		end;
	end;

	for i = #invalidKeys, 1, -1 do
		tableRemove(baseTable, invalidKeys[i]);
	end;
end;

-- [PORTED]
function Clockwork.kernel:HasObjectAccess(player, object)
	local hasAccess = false;
	local faction = player:GetFaction();
	
	if (object.access) then
		if (Clockwork.player:HasAnyFlags(player, object.access)) then
			hasAccess = true;
		end;
	end;
	
	if (object.factions) then
		if (tableHasValue(object.factions, faction)) then
			hasAccess = true;
		end;
	end;
	
	if (object.classes) then
		local team = player:Team();
		local class = Clockwork.class:FindByID(team);
		
		if (class) then
			if (tableHasValue(object.classes, team)
			or tableHasValue(object.classes, class.name)) then
				hasAccess = true;
			end;
		end;
	end;
	
	if (object.traits) then
		for k, v in ipairs(object.traits) do
			if (player:HasTrait(v)) then
				hasAccess = true;
				break;
			end;
		end;
	end;
	
	if (!object.access and !object.factions
	and !object.classes) then
		hasAccess = true;
	end;
	
	if (object.blacklist) then
		local team = player:Team();
		local class = Clockwork.class:FindByID(team);
		
		if (tableHasValue(object.blacklist, faction)) then
			hasAccess = false;
		elseif (class) then
			if (tableHasValue(object.blacklist, team)
			or tableHasValue(object.blacklist, class.name)) then
				hasAccess = false;
			end;
		else
			for k, v in pairs(object.blacklist) do
				if (type(v) == "string") then
					if (Clockwork.player:HasAnyFlags(player, v)) then
						hasAccess = false;
						
						break;
					end;
				end;
			end;
		end;
	end;
	
	if (object.HasObjectAccess) then
		return object:HasObjectAccess(player, hasAccess);
	end;
	
	return hasAccess;
end;

-- [PORTED]
	function Clockwork.kernel:RunCommand(command, ...)
		RunConsoleCommand("cw", command, ...);
	end;

-- [PORTED]
	function Clockwork.kernel:SetNoticePanel(noticePanel)
		Clockwork.NoticePanel = noticePanel;
	end;

-- [PORTED]
	function Clockwork.kernel:CreateMarkupToolTip(panel)
		panel.OldCursorExited = panel.OnCursorExited;
		panel.OldCursorEntered = panel.OnCursorEntered;
		
		function panel.OnCursorEntered(panel, ...)
			if (panel.OldCursorEntered) then
				panel:OldCursorEntered(...);
			end;
			
			Clockwork.MarkupToolTip = panel;
		end;

		function panel.OnCursorExited(panel, ...)
			if (panel.OldCursorExited) then
				panel:OldCursorExited(...);
			end;
			
			if (Clockwork.MarkupToolTip == panel) then
				Clockwork.MarkupToolTip = nil;
			end;
		end;
		
		function panel.SetMarkupToolTip(panel, text)
			if (!string.find(text, "</font>")) then
				text = Clockwork.kernel:MarkupTextWithColor(text);
			end;
		
			if (!panel.MarkupToolTip or panel.MarkupToolTip.text != text) then
				panel.MarkupToolTip = {
					object = markup.Parse(text, ScrW() * 0.25),
					text = text
				};
				
				self:OverrideMarkupDraw(panel.MarkupToolTip.object);
			end;
		end;
		
		function panel.GetMarkupToolTip(panel)
			return panel.MarkupToolTip;
		end;
		
		function panel.SetToolTip(panel, toolTip)
			panel:SetMarkupToolTip(toolTip);
		end;
		
		return panel;
	end;

-- [PORTED]
	function Clockwork.kernel:CreateCustomCategoryPanel(categoryName, parent)
		if (!parent.CategoryList) then
			parent.CategoryList = {};
		end;
		
		local collapsibleCategory = vgui.Create("DCollapsibleCategory", parent);
			collapsibleCategory:SetExpanded(true);
			collapsibleCategory:SetPadding(4);
			collapsibleCategory:SetLabel(categoryName);
		parent.CategoryList[#parent.CategoryList + 1] = collapsibleCategory;
		
		return collapsibleCategory;
	end;

-- [PORTED]
	function Clockwork.kernel:AddMenuFromData(menuPanel, data, Callback, minimumWidth, manualOpen)
		local isCreated = false;
		local options = {};
		
		if (!menuPanel) then
			isCreated = true; menuPanel = DermaMenu();
			
			if (minimumWidth) then
				menuPanel:SetMinimumWidth(minimumWidth);
			end;
		end;
		
		for k, v in pairs(data) do
			options[#options + 1] = {k, v};
		end;
		
		tableSort(options, function(a, b)
			return a[1] < b[1];
		end);
		
		for k, v in pairs(options) do
			if (type(v[2]) == "table" and !v[2].isArgTable) then
				if (tableCount(v[2]) > 0) then
					self:AddMenuFromData(menuPanel:AddSubMenu(T(v[1])), v[2], Callback);
				end;
			elseif (type(v[2]) == "function") then
				menuPanel:AddOption(T(v[1]), v[2]);
			elseif (Callback) then
				Callback(menuPanel, v[1], v[2]);
			end;
		end;
		
		if (!isCreated) then return; end;
		
		if (!manualOpen) then
			if (#options > 0) then
				menuPanel:Open();
			else
				menuPanel:Remove();
			end;
		end;
		
		return menuPanel;
	end;

-- [PORTED]
	function Clockwork.kernel:HandleItemSpawnIconClick(itemTable, spawnIcon, Callback)
		local customFunctions = itemTable("customFunctions");
		local itemFunctions = {};
		
		if (itemTable.OnUse and !itemTable.noInventoryUse) then
			itemFunctions[#itemFunctions + 1] = itemTable("useText", "Use");
		end;
		
		if (itemTable.OnDrop) then
			itemFunctions[#itemFunctions + 1] = itemTable("dropText", "Drop");
		end;
		
		if (itemTable.OnDestroy) then
			itemFunctions[#itemFunctions + 1] = itemTable("destroyText", "Destroy");
		end;
		
		if (customFunctions) then
			for k, v in pairs(customFunctions) do
				itemFunctions[#itemFunctions + 1] = v;
			end;
		end;

		if (itemTable.GetOptions) then
			local options = itemTable:GetOptions(nil, nil);
			
			for k, v in pairs(options) do
				itemFunctions[#itemFunctions + 1] = {title = k, name = v};
			end
		end
		
		if (itemTable.OnEditFunctions) then
			itemTable:OnEditFunctions(itemFunctions);
		end;
		
		Clockwork.plugin:Call("PlayerAdjustItemFunctions", itemTable, itemFunctions);
		
		self:ValidateTableKeys(itemFunctions);
		
		tableSort(itemFunctions, function(a, b)
			return ((type(a) == "table" and a.title) or a) < ((type(b) == "table" and b.title) or b);
		end);
		
		if (#itemFunctions == 0 and !Callback) then
			return;
		end;
		
		local options = {};
		
		if (itemTable.GetEntityMenuOptions) then
			itemTable:GetEntityMenuOptions(nil, options);
		end;
	
		local itemMenu = self:AddMenuFromData(nil, options, function(menuPanel, option, arguments)
			menuPanel:AddOption(T(option), function()
				if (type(arguments) == "table" and arguments.isArgTable) then
					if (arguments.Callback) then
						arguments.Callback();
					end;
				elseif (arguments == "function") then
					arguments();
				end;
				
				timer.Simple(FrameTime(), function()
					self:RemoveActiveToolTip();
				end);
			end);
			
			menuPanel.Items = menuPanel:GetChildren();
			
			local panel = menuPanel.Items[#menuPanel.Items];
			
			if (IsValid(panel)) then
				if (type(arguments) == "table") then
					if (arguments.toolTip) then
						self:CreateMarkupToolTip(panel);
						
						panel:SetMarkupToolTip(arguments.toolTip);
					end;
				end;
			end;
		end, nil, true);
		
		if (Callback) then
			Callback(itemMenu);
		end;
		
		itemMenu:SetMinimumWidth(100);
		
		Clockwork.plugin:Call("PlayerAdjustItemMenu", itemTable, itemMenu, itemFunctions);
			
		for k, v in pairs(itemFunctions) do
			local useText = itemTable("useText", "Use");
			local dropText = itemTable("dropText", "Drop");
			local destroyText = itemTable("destroyText", "Destroy");
			
			if (v == useText) then
				itemMenu:AddOption(T(v), function()
					if (itemTable) then
						if (itemTable.OnHandleUse) then
							itemTable:OnHandleUse(function()
								self:RunCommand(
									"InvAction", "use", itemTable("uniqueID"), itemTable("itemID")
								);
							end);
						else
							self:RunCommand(
								"InvAction", "use", itemTable("uniqueID"), itemTable("itemID")
							);
						end;
					end;
				end);
			elseif (v == dropText) then
				itemMenu:AddOption(T(v), function()
					if (itemTable) then
						self:RunCommand(
							"InvAction", "drop", itemTable("uniqueID"), itemTable("itemID")
						);
					end;
				end);
			elseif (v == destroyText) then
				local subMenu = itemMenu:AddSubMenu(T(v));
				
				subMenu:AddOption("Yes", function()
					if (itemTable) then
						self:RunCommand(
							"InvAction", "destroy", itemTable("uniqueID"), itemTable("itemID")
						);
					end;
				end);
				
				subMenu:AddOption("No", function() end);
			elseif (type(v) == "table") then
				itemMenu:AddOption(T(v.title), function()
					local defaultAction = true;
					
					if (itemTable.HandleOptions) then
						local transmit, data = itemTable:HandleOptions(v.name);
						
						if (transmit) then
							Clockwork.datastream:Start("MenuOption", {option = v.name, data = data, item = itemTable("itemID")});
							defaultAction = false;
						end;
					end;
					
					if (defaultAction) then
						self:RunCommand(
							"InvAction", v.name, itemTable("uniqueID"), itemTable("itemID")
						);
					end;
				end);
			else
				if (itemTable.OnCustomFunction) then
					itemTable:OnCustomFunction(v);
				end;
				
				itemMenu:AddOption(T(v), function()
					if (itemTable) then
						self:RunCommand(
							"InvAction", v, itemTable("uniqueID"), itemTable("itemID")
						);
					end;
				end);
			end;
		end;
		
		itemMenu:Open();
	end;

-- [PORTED]
	function Clockwork.kernel:HandleItemSpawnIconRightClick(itemTable, spawnIcon)
		if (itemTable.OnHandleRightClick) then
			local functionName = itemTable:OnHandleRightClick();
			
			if (functionName and functionName != "Use") then
				local customFunctions = itemTable("customFunctions");
				
				if (customFunctions and tableHasValue(customFunctions, functionName)) then
					if (itemTable.OnCustomFunction) then
						itemTable:OnCustomFunction(v);
					end;
				end;
				
				self:RunCommand(
					"InvAction", stringLower(functionName), itemTable("uniqueID"), itemTable("itemID")
				);
				return;
			end;
		end;
		
		if (itemTable.OnUse) then
			if (itemTable.OnHandleUse) then
				itemTable:OnHandleUse(function()
					self:RunCommand("InvAction", "use", itemTable("uniqueID"), itemTable("itemID"));
				end);
			else
				self:RunCommand("InvAction", "use", itemTable("uniqueID"), itemTable("itemID"));
			end;
		end;
	end;

-- [PORTED]
function Clockwork.kernel:FormatCash(amount, singular, lowerName)
	local output = {};
	local cashName = Clockwork.option:GetKey("name_cash");

	if (SERVER) then
		if (singular) then
			output = {"CashAmountSingular", amount};
		else
			output = {"CashAmount", amount, lowerName and string.lower(cashName) or cashName};
		end;
	else
		if (singular) then
			output = L("CashAmountSingular", amount);
		else
			output = L("CashAmount", amount, lowerName and string.lower(cashName) or cashName);
		end;
	end;

	return output;
end;

-- [PORTED]
	function Clockwork.kernel:MarkupTextWithColor(text, color, scale)
		local fontName = Clockwork.fonts:GetMultiplied("cwTooltip", scale or 1);
		local finalText = text;
		
		if (color) then
			finalText = self:ColorToMarkup(color)..text.."</color>";
		end;
		
		finalText = "<font="..fontName..">"..finalText.."</font>";
		
		return finalText;
	end;

-- [PORTED]
function Clockwork.kernel:NewMetaTable(baseTable)
	local object = {};
		setmetatable(object, baseTable);
		baseTable.__index = baseTable;
	return object;
end;

-- [PORTED]
function Clockwork.kernel:OnNextFrame(name, Callback)
	self:CreateTimer(name, FrameTime(), 1, Callback);
end;

-- [PORTED]
	function Clockwork.kernel:GetFontSize3D()
		return self:FontScreenScale(32);
	end;

-- [PORTED]
	function Clockwork.kernel:AddCinematicText(text, color, barLength, hangTime, font, bThisOnly)
		local colorWhite = Clockwork.option:GetColor("white");
		local cinematicTable = {
			barLength = barLength or (ScrH() * 8),
			hangTime = hangTime or 3,
			color = color or colorWhite,
			font = font,
			text = T(text),
			add = 0
		};
		
		if (bThisOnly) then
			Clockwork.Cinematics[1] = cinematicTable;
		else
			Clockwork.Cinematics[#Clockwork.Cinematics + 1] = cinematicTable;
		end;
	end;

-- [PORTED]
function Clockwork.kernel:AddFile(fileName)
	if (_file.Exists(fileName, "GAME")) then
		resource.AddFile(fileName);
	else
		-- print(Format("[Clockwork] File does not exist: %s.", fileName));
	end;
end;

-- [PORTED]
function Clockwork.kernel:GetShortCRC(value)
	return mathCeil(util.CRC(value) / 100000);
end;

-- [PORTED]
function Clockwork.kernel:ModifyPhysDesc(description)
	if (stringLen(description) <= 128) then
		if (!stringFind(stringSub(description, -2), "%p")) then
			return description..".";
		else
			return description;
		end;
	else
		return stringSub(description, 1, 125).."...";
	end;
end;

-- [PORTED]
function Clockwork.kernel:NewLibrary(libName)
	if (!Clockwork.Libraries[libName]) then
		Clockwork.Libraries[libName] = self:NewMetaTable(LIBRARY);
	end;
	
	return Clockwork.Libraries[libName];
end;


-- Fonts -------------------------------------------------------------------
Clockwork.fonts = { stored = {}, sizes = {} }
Clockwork.fonts.stored["cwMainText"] = { font = "Arial", size = ScreenScale(7), weight = 700, extended = false, shadow = false, additive = false, symbols = false };
Clockwork.fonts.stored["cwESPText"] = { font = "Arial", size = ScreenScale(5.5), weight = 700, extended = false, shadow = false, additive = false, symbols = false };
Clockwork.fonts.stored["cwTooltip"] = { font = "Arial", size = ScreenScale(5), weight = 700, extended = false, shadow = false, additive = false, symbols = false };
Clockwork.fonts.stored["cwMenuTextBig"] = { font = "Arial", size = ScreenScale(18), weight = 700, extended = false, shadow = false, additive = false, symbols = false };
Clockwork.fonts.stored["cwMenuTextTiny"] = { font = "Arial", size = ScreenScale(7), weight = 700, extended = false, shadow = false, additive = false, symbols = false };
Clockwork.fonts.stored["cwInfoTextFont"] = { font = "Arial", size = ScreenScale(6), weight = 700, extended = false, shadow = false, additive = false, symbols = false };
Clockwork.fonts.stored["cwMenuTextHuge"] = { font = "Arial", size = ScreenScale(30), weight = 700, extended = false, shadow = false, additive = false, symbols = false };
Clockwork.fonts.stored["cwMenuTextSmall"] = { font = "Arial", size = ScreenScale(10), weight = 700, extended = false, shadow = false, additive = false, symbols = false };
Clockwork.fonts.stored["cwIntroTextBig"] = { font = "Arial", size = ScreenScale(18), weight = 700, extended = false, shadow = false, additive = false, symbols = false };
Clockwork.fonts.stored["cwIntroTextTiny"] = { font = "Arial", size = ScreenScale(9), weight = 700, extended = false, shadow = false, additive = false, symbols = false };
Clockwork.fonts.stored["cwIntroTextSmall"] = { font = "Arial", size = ScreenScale(7), weight = 700, extended = false, shadow = false, additive = false, symbols = false };
Clockwork.fonts.stored["cwLarge3D2D"] = { font = "Arial", size = Clockwork.kernel:GetFontSize3D(), weight = 700, extended = false, shadow = false, additive = false, symbols = false };
Clockwork.fonts.stored["cwScoreboardName"] = { font = "Arial", size = 20, weight = 600, extended = false, shadow = false, additive = false, symbols = false };
Clockwork.fonts.stored["cwScoreboardDesc"] = { font = "Arial", size = 16, weight = 600, extended = false, shadow = false, additive = false, symbols = false };
Clockwork.fonts.stored["cwScoreboardClass"] = { font = "Arial", size = 25, weight = 700, extended = false, shadow = false, additive = false, symbols = false };
Clockwork.fonts.stored["cwCinematicText"] = { font = "Trebuchet", size = ScreenScale(8), weight = 700, extended = false, shadow = false, additive = false, symbols = false };
Clockwork.fonts.stored["cwChatSyntax"] = { font = "Courier New", size = ScreenScale(7), weight = 600, extended = false, shadow = false, additive = false, symbols = false };

-- [PORTED] fonts GetSize
function Clockwork.fonts:GetSize(name, size)
	local fontKey = name..size;
	
	if (self.sizes[fontKey]) then
		return fontKey;
	end;
	
	if (not self.stored[name]) then
		return name;
	end;
	
	self.sizes[fontKey] = table.Copy(self.stored[name]);
	self.sizes[fontKey].size = size;
	
	CreateFont(fontKey, self.sizes[fontKey]);
	return fontKey;
end;

-- [PORTED] fonts GetMultiplied
function Clockwork.fonts:GetMultiplied(name, multiplier)
	local fontTable = self:FindByName(name);
	if (fontTable == nil) then return name; end;
	
	return self:GetSize(name, fontTable.size * multiplier);
end;

-- Option ------------------------------------------------------------------
-- [PORTED] lookups from framework/libraries (cl_option.lua), seeded with the
-- defaults framework/cl_theme.lua applies at runtime (values verbatim).
Clockwork.option = { colors = {}, keys = {}, sounds = {}, fonts = {}, translate = {}, data = {} }

-- [PORTED] option GetKey
function Clockwork.option:GetKey(key, lowerValue)
	local value = self.keys[key];
	
	if (lowerValue and type(value) == "string") then
		return string.lower(value);
	else
		return value;
	end;
end;

-- [PORTED] option Translate
function Clockwork.option:Translate(key)
	local value = T(self.keys[key]);
	
	if (lowerValue and type(value) == "string") then
		return string.lower(value);
	else
		return value;
	end;
end;

-- [PORTED] option GetColor
	function Clockwork.option:GetColor(name)
		return self.colors[name];
	end;

-- [PORTED] option GetFont
	function Clockwork.option:GetFont(name)
		return self.fonts[name];
	end;

-- [PORTED] option PlaySound
function Clockwork.option:PlaySound(name)
	local sound = self:GetSound(name);
	
	if (sound) then
		if (CLIENT) then
			surface.PlaySound(sound);
		else
			Clockwork.player:PlaySound(nil, sound);
		end;
	end;
end;

-- [PORTED] option GetSound
function Clockwork.option:GetSound(name)
	return self.sounds[name];
end;

-- [PORTED] option SetColor
	function Clockwork.option:SetColor(name, color)
		self.colors[name] = color;
	end;

-- [PORTED] option SetKey
function Clockwork.option:SetKey(key, value)
	self.keys[key] = value;
end;

-- [PORTED] option SetSound
function Clockwork.option:SetSound(name, sound)
	self.sounds[name] = sound;
end;

-- seed: cl_theme.lua values verbatim
Clockwork.option.fonts["schema_description"] = "cwMainText";
Clockwork.option.fonts["scoreboard_desc"] = "cwScoreboardDesc";
Clockwork.option.fonts["scoreboard_name"] = "cwScoreboardName";
Clockwork.option.fonts["scoreboard_class"] = "cwScoreboardClass";
Clockwork.option.fonts["player_info_text"] = "cwMainText";
Clockwork.option.fonts["intro_text_small"] = "cwIntroTextSmall";
Clockwork.option.fonts["intro_text_tiny"] = "cwIntroTextTiny";
Clockwork.option.fonts["menu_text_small"] = "cwMenuTextSmall";
Clockwork.option.fonts["chat_box_syntax"] = "cwChatSyntax";
Clockwork.option.fonts["menu_text_huge"] = "cwMenuTextHuge";
Clockwork.option.fonts["intro_text_big"] = "cwIntroTextBig";
Clockwork.option.fonts["info_text_font"] = "cwInfoTextFont";
Clockwork.option.fonts["menu_text_tiny"] = "cwMenuTextTiny";
Clockwork.option.fonts["date_time_text"] = "cwMenuTextSmall";
Clockwork.option.fonts["cinematic_text"] = "cwCinematicText";
Clockwork.option.fonts["target_id_text"] = "cwMainText";
Clockwork.option.fonts["auto_bar_text"] = "cwMainText";
Clockwork.option.fonts["menu_text_big"] = "cwMenuTextBig";
Clockwork.option.fonts["chat_box_text"] = "cwMainText";
Clockwork.option.fonts["large_3d_2d"] = "cwLarge3D2D";
Clockwork.option.fonts["hints_text"] = "cwIntroTextTiny";
Clockwork.option.fonts["main_text"] = "cwMainText";
Clockwork.option.fonts["bar_text"] = "cwMainText";
Clockwork.option.fonts["esp_text"] = "cwESPText";
Clockwork.option:SetColor("columnsheet_shadow_normal", Color(0, 0, 0, 255));
Clockwork.option:SetColor("columnsheet_text_normal", Color(255, 255, 255, 255));
Clockwork.option:SetColor("columnsheet_shadow_active", Color(255, 255, 255, 255));
Clockwork.option:SetColor("columnsheet_text_active", Color(50, 50, 50, 255));
Clockwork.option:SetColor("basic_form_highlight", Color(0, 0, 0, 255));
Clockwork.option:SetColor("basic_form_color", Color(0, 0, 0, 255));
Clockwork.option:SetColor("scoreboard_name", Color(0, 0, 0, 255));
Clockwork.option:SetColor("scoreboard_desc", Color(0, 0, 0, 255));
Clockwork.option:SetColor("scoreboard_item_background", Color(255, 255, 255, 255));
Clockwork.option:SetColor("positive_hint", Color(100, 175, 100, 255));
Clockwork.option:SetColor("negative_hint", Color(175, 100, 100, 255));
Clockwork.option:SetColor("background", Color(0, 0, 0, 125));
Clockwork.option:SetColor("foreground", Color(50, 50, 50, 125));
Clockwork.option:SetColor("target_id", Color(50, 75, 100, 255));
Clockwork.option:SetColor("white", Color(255, 255, 255, 255));
Clockwork.option:SetKey("icon_data_classes", {path = "", size = nil});
Clockwork.option:SetKey("icon_data_settings", {path = "", size = nil});
Clockwork.option:SetKey("icon_data_donations", {path = "", size = nil});
Clockwork.option:SetKey("icon_data_system", {path = "", size = nil});
Clockwork.option:SetKey("icon_data_scoreboard", {path = "", size = nil});
Clockwork.option:SetKey("icon_data_inventory", {path = "", size = nil});
Clockwork.option:SetKey("icon_data_directory", {path = "", size = nil});
Clockwork.option:SetKey("icon_data_attributes", {path = "", size = nil});
Clockwork.option:SetKey("icon_data_business", {path = "", size = nil});
Clockwork.option:SetKey("top_bar_width_scale", 0.3);
Clockwork.option:SetKey("info_text_icon_size", 20);
Clockwork.option:SetKey("info_text_red_icon", "icon16/exclamation.png");
Clockwork.option:SetKey("info_text_green_icon", "icon16/tick.png");
Clockwork.option:SetKey("info_text_orange_icon", "icon16/error.png");
Clockwork.option:SetKey("info_text_blue_icon", "icon16/information.png");
Clockwork.option:SetKey("gradient", "gui/gradient_up");
Clockwork.option:SetSound("click_release", "ui/buttonclickrelease.wav");
Clockwork.option:SetSound("rollover", "ui/buttonrollover.wav");
Clockwork.option:SetSound("click", "ui/buttonclick.wav");
Clockwork.option:SetSound("tick", "common/talk.wav");

-- Theme -------------------------------------------------------------------
-- No themes register on Helix; active = nil: Call returns nil and
-- panels take their native draw path (same as real Clockwork).
Clockwork.theme = { stored = {}, active = nil }

-- [PORTED] theme Call
function Clockwork.theme:Call(hookName, ...)
	if (self.active and self.active.hooks[hookName]) then
		return self.active.hooks[hookName](self.active.hooks, ...);
	end;
end;

-- [PORTED] theme GetMarkupObject
function Clockwork.theme:GetMarkupObject()
	return Clockwork.kernel:NewMetaTable(MARKUP_OBJECT);
end;

-- Plugin ------------------------------------------------------------------
-- Clockwork plugins are not ported; empty registry = plugin:Call no-op.
Clockwork.plugin = { stored = {}, activePlugins = {} }

-- [PORTED] plugin Call
function Clockwork.plugin:Call(name, ...)
	return self:RunHooks(name, true, ...);
end;

-- Lang --------------------------------------------------------------------
-- No language data files load on Helix for these panels; lookups fall
-- through exactly as they do in real Clockwork for missing keys.
Clockwork.lang = { stored = {}, codes = {}, natives = {}, default = "English" }

-- [PORTED] lang GetFromCode
function Clockwork.lang:GetFromCode(code)
	return self.codes[code];
end;

-- [PORTED] lang GetNative
function Clockwork.lang:GetNative(name)
	return Clockwork.lang.natives[name];
end;

-- [PORTED] lang GetAll
function Clockwork.lang:GetAll()
	return self.stored;
end;

-- [PORTED] lang GetString
function Clockwork.lang:GetString(language, identifier, ...)
	local subs = {...};
	local output = nil;
	
	if (!language) then
		language = self.default;
	end;
	
	if (self.stored[language]) then
		output = self.stored[language][identifier];
	end;
	
	if (!output) then
		output = self.stored[self.default][identifier] or identifier;
	end;
	
	if (type(subs[1]) == "function") then
		local process = subs[1];
		
		output = process(output);
		
		table.remove(subs, 1);
	end;
	
	if (type(output) == "table") then
		for k, v in ipairs(output) do
			if (type(v) == "string") then
				output[k] = self:ReplaceSubs(language, v, subs);
			end;
		end;
		
		return output;
	else
		return self:ReplaceSubs(language, output, subs);
	end;
end;

-- global translate aliases (sh_lang.lua, verbatim)
	function T(data)
		if (type(data) == "table") then
			return L(unpack(data));
		else
			return L(data);
		end;
	end;

	function L(player, identifier, ...)
		if (player != nil) then
			if (type(player) != "string") then
				local language = player:GetInfo("cwLang");
				return Clockwork.lang:GetString(language, identifier, ...);
			else
				return Clockwork.lang:GetString(nil, player, identifier, ...);
			end;
		else
			return Clockwork.lang:GetString(nil, identifier, ...);
		end;
	end;

-- Datastream --------------------------------------------------------------
-- [ADAPTER] panels call datastream:Start(name, data) two-argument; Helix
-- netstream takes (player, name, ...) — the adapter injects the local player.
Clockwork.datastream = { stored = {} }
function Clockwork.datastream:Start(name, data, ...)
	if (netstream) then
		return netstream.Start(LocalPlayer(), name, data, ...)
	end
end
function Clockwork.datastream:Hook(name, Callback)
	self.stored[name] = Callback
	if (netstream) then
		netstream.Hook(name, Callback)
	end
end

-- Registries --------------------------------------------------------------

Clockwork.character = { stored = {}, panels = {}, faults = {}, creationInfo = {}, creationPanels = {}, creationProgress = {}, previousCreationPanel = nil, activePanel = nil, isMenuReset = true, panel = nil, panelList = nil }

-- [PORTED] character Add
function Clockwork.character:Add(characterID, data)
	self.stored[characterID] = data;
end;

-- [PORTED] character FadeInNavigation
function Clockwork.character:FadeInNavigation()
	if (IsValid(self.panel)) then
		self.panel:FadeInNavigation();
	end;
end;

-- [PORTED] character GetActivePanel
function Clockwork.character:GetActivePanel()
	if (IsValid(self.activePanel)) then
		return self.activePanel;
	end;
end;

-- [PORTED] character GetAll
function Clockwork.character:GetAll()
	return self.stored;
end;

-- [PORTED] character GetCreationInfo
function Clockwork.character:GetCreationInfo()
	return self:GetPanel().info;
end;

-- [PORTED] character GetCreationPanels
function Clockwork.character:GetCreationPanels(availableOnly)
	if (availableOnly) then
		local info = self:GetCreationInfo();
		local availablePanels = {};
		
		for k, v in ipairs(self.creationPanels) do
			if (!v.Condition or v.Condition(info)) then
				table.insert(availablePanels, v);
			end;
		end;
		
		return availablePanels;
	end;

	return self.creationPanels;
end;

-- [PORTED] character GetCreationProgress
function Clockwork.character:GetCreationProgress()
	return (100 / #self:GetCreationPanels(true)) * self:GetCreationInfo().index;
end;

-- [PORTED] character GetFault
function Clockwork.character:GetFault()
	return self.fault;
end;

-- [PORTED] character GetPanel
function Clockwork.character:GetPanel()
	return self.panel;
end;

-- [PORTED] character GetPanelList
function Clockwork.character:GetPanelList()
	local panel = self:GetActivePanel();
	
	if (panel and panel.isCharacterList) then
		return panel;
	end;
end;

-- [PORTED] character GetPreviousCreationPanel
function Clockwork.character:GetPreviousCreationPanel()
	local info = self:GetCreationInfo();
	local index = info.index - 1;
	
	while (self.creationPanels[index]) do
		local panelInfo = self.creationPanels[index];
		
		if (!panelInfo.Condition
		or panelInfo.Condition(info)) then
			return panelInfo;
		end;
		
		index = index - 1;
	end;
end;

-- [PORTED] character GetWhitelisted
function Clockwork.character:GetWhitelisted()
	return self.whitelisted;
end;

-- [PORTED] character IsCreationProcessActive
function Clockwork.character:IsCreationProcessActive()
	local activePanel = self:GetActivePanel();
	
	if (activePanel and activePanel.isCreationProcess) then
		return true;
	else
		return false;
	end;
end;

-- [PORTED] character IsMenuReset
function Clockwork.character:IsMenuReset()
	return self.isMenuReset;
end;

-- [PORTED] character IsPanelLoading
function Clockwork.character:IsPanelLoading()
	return self.isLoading;
end;

-- [PORTED] character IsPanelOpen
function Clockwork.character:IsPanelOpen()
	return self.isOpen;
end;

-- [PORTED] character IsWhitelisted
function Clockwork.character:IsWhitelisted(faction)
	return table.HasValue(self:GetWhitelisted(), faction);
end;

-- [PORTED] character OpenNextCreationPanel
function Clockwork.character:OpenNextCreationPanel()
	local activePanel = self:GetActivePanel();
	local nextPanel = self:GetNextCreationPanel();
	local panel = self:GetPanel();
	local info = self:GetCreationInfo();
	
	if (info.index > 0 and activePanel and activePanel.OnNext
	and activePanel:OnNext() == false) then
		return;
	end;
	
	if (!nextPanel) then
		Clockwork.plugin:Call(
			"PlayerAdjustCharacterCreationInfo", self:GetActivePanel(), info
		);
		
		Clockwork.datastream:Start("CreateCharacter", info);
	else
		info.index = nextPanel.index;
		panel:OpenPanel(nextPanel.vguiName, info);
	end;
end;

-- [PORTED] character OpenPreviousCreationPanel
function Clockwork.character:OpenPreviousCreationPanel()
	local previousPanel = self:GetPreviousCreationPanel();
	local activePanel = self:GetActivePanel();
	local panel = self:GetPanel();
	local info = self:GetCreationInfo();
	
	if (info.index > 0 and activePanel and activePanel.OnPrevious
	and activePanel:OnPrevious() == false) then
		return;
	end;
	
	if (previousPanel) then
		info.index = previousPanel.index;
		panel:OpenPanel(previousPanel.vguiName, info);
	end;
end;

-- [PORTED] character RefreshPanelList
function Clockwork.character:RefreshPanelList()
	local factionScreens = {};
	local factionList = {};
	local panelList = self:GetPanelList();
	
	if (panelList) then
		panelList:Clear();
		
		for k, v in pairs(self:GetAll()) do
			local faction = Clockwork.plugin:Call("GetPlayerCharacterScreenFaction", v);
			if (!factionScreens[faction]) then factionScreens[faction] = {}; end;
			
			factionScreens[faction][#factionScreens[faction] + 1] = v;
		end;
		
		for k, v in pairs(factionScreens) do
			table.sort(v, function(a, b)
				return Clockwork.plugin:Call("CharacterScreenSortFactionCharacters", k, a, b);
			end);
			
			factionList[#factionList + 1] = {name = k, characters = v};
		end;
		
		table.sort(factionList, function(a, b)
			return a.name < b.name;
		end);
		
		for k, v in pairs(factionList) do
			for k2, v2 in pairs(v.characters) do
				panelList.customData = {
					name = v2.name,
					model = v2.model,
					banned = v2.banned,
					faction = v.name,
					details = v2.details,
					charTable = v2,
					characterID = v2.characterID
				};
				
				v2.panel = vgui.Create("cwCharacterPanel", panelList);
				
				if (IsValid(v2.panel)) then
					panelList:AddPanel(v2.panel);
				end;
			end;
		end;
	end;
end;

-- [PORTED] character RegisterCreationPanel
function Clockwork.character:RegisterCreationPanel(friendlyName, vguiName, index, Condition)	
	if (index) then
		for k, v in pairs(Clockwork.character.creationPanels) do
			if (v.index >= index) then
				v.index = v.index + 1;
			end;
		end;
	end;

	table.insert(Clockwork.character.creationPanels, index or #Clockwork.character.creationPanels + 1, {
		index = index or #Clockwork.character.creationPanels + 1,
		vguiName = vguiName,
		Condition = Condition,
		friendlyName = friendlyName
	});
end;

-- [PORTED] character ResetCreationInfo
function Clockwork.character:ResetCreationInfo()
	self:GetPanel().info = {index = 0};
end;

-- [PORTED] character SetFault
function Clockwork.character:SetFault(fault)
	if (fault) then
		Clockwork.kernel:AddCinematicText(fault, Color(255, 255, 255, 255), 32, 6, Clockwork.option:GetFont("menu_text_tiny"), true);
	end;
	
	self.fault = fault;
end;

-- [PORTED] character SetPanelMainMenu
function Clockwork.character:SetPanelMainMenu()
	local panel = self:GetPanel();
	
	if (panel) then
		panel:ReturnToMainMenu();
	end;
end;

-- [PORTED] character SetPanelLoading
function Clockwork.character:SetPanelLoading(loading)
	self.loading = loading;
end;

-- [PORTED] character SetPanelOpen
function Clockwork.character:SetPanelOpen(open, bReset)
	local panel = self:GetPanel();
	
	if (!open) then
		if (!bReset) then
			self.isOpen = false;
		else
			self.isOpen = true;
		end;
		
		if (panel) then
			panel:SetVisible(self:IsPanelOpen());
		end;
	elseif (panel) then
		panel:SetVisible(true);
		panel.createTime = SysTime();
		self.isOpen = true;
	else
		self:SetPanelPolling(true);
	end;
	
	gui.EnableScreenClicker(self:IsPanelOpen());
end;

Clockwork.class = { stored = {} }

-- [PORTED] class FindByID
function Clockwork.class:FindByID(identifier)
	if (!identifier) then return; end;

	if (tonumber(identifier)) then
		return self.buffer[tonumber(identifier)];
	else
		return self.stored[identifier];
	end;
end;

-- [PORTED] class GetAll
function Clockwork.class:GetAll()
	return Clockwork.class.stored;
end;

-- [PORTED] class GetAppropriateModel
function Clockwork.class:GetAppropriateModel(name, player, noSubstitute)
	local defaultModel;
	local class = self:FindByID(name);
	local model;
	local skin;

	if (SERVER) then
		defaultModel = player:GetDefaultModel();
	else
		defaultModel = player:GetSharedVar("Model");
	end;

	if (class) then
		model, skin = self:GetModelByGender(name, player:GetGender());

		if (class.GetModel) then
			model, skin = class:GetModel(player, defaultModel);
		end;
	end;

	if (!model and !noSubstitute) then
		model = defaultModel;
	end;

	if (!skin and !noSubstitute) then
		skin = 1;
	end;

	return model, skin;
end;

-- [PORTED] class GetLimit
function Clockwork.class:GetLimit(name)
	local class = self:FindByID(name);

	if (class) then
		if (class.limit != 128) then
			return math.ceil(class.limit / (128 / #cwPlayer.GetAll()));
		else
			return game.MaxPlayers();
		end;
	else
		return 0;
	end;
end;

-- [PORTED] class HasAnyFlags
function Clockwork.class:HasAnyFlags(name, flags)
	local flagString = self:Query(name, "flags")

	if (flagString) then
		for i = 1, #flags do
			local flag = string.utf8sub(flags, i, i);

			if (string.find(flagString, flag)) then
				return true;
			end;
		end;
	end;
end;

-- [PORTED] class HasFlags
function Clockwork.class:HasFlags(name, flags)
	local flagString = self:Query(name, "flags")

	if (flagString) then
		for i = 1, #flags do
			local flag = string.utf8sub(flags, i, i);

			if (!string.find(flagString, flag)) then
				return false;
			end;
		end;

		return true;
	end;
end;

-- [PORTED] class Query
function Clockwork.class:Query(name, key, default)
	local class = self:FindByID(name);

	if (class) then
		return class[key] or default;
	else
		return default;
	end;
end;

Clockwork.faction = { stored = {} }

-- [PORTED] faction FindByID
function Clockwork.faction:FindByID(identifier)
	if (!identifier) then return; end;
	
	if (tonumber(identifier)) then
		return self.buffer[tonumber(identifier)];
	elseif (self.stored[identifier]) then
		return self.stored[identifier];
	else
		local shortest = nil;
		local shortestLength = math.huge;
		local lowerIdentifier = string.lower(identifier);

		for k, v in pairs(self:GetAll())do
			if (string.find(string.lower(k), lowerIdentifier)
				and string.utf8len(k) < shortestLength) then
				shortestLength = string.utf8len(k);
				shortest = v;
			end;
		end;

		return shortest;
	end;
end;

-- [PORTED] faction HasReachedMaximum
	function Clockwork.faction:HasReachedMaximum(player, faction)
		local factionTable = self:FindByID(faction);
		local characters = player:GetCharacters();
		
		if (factionTable and factionTable.maximum) then
			local totalCharacters = 0;
			
			for k, v in pairs(characters) do
				if (v.faction == factionTable.name) then
					totalCharacters = totalCharacters + 1;
				end;
			end;
			
			if (totalCharacters >= factionTable.maximum) then
				return true;
			end;
		end;
	end;

-- [PORTED] faction IsGenderValid
function Clockwork.faction:IsGenderValid(faction, gender)
	local factionTable = self:FindByID(faction);
	
	if (factionTable and (gender == GENDER_MALE or gender == GENDER_FEMALE)) then
		if (!factionTable.singleGender or gender == factionTable.singleGender) then
			return true;
		end;
	end;
end;

-- [PORTED] faction GetHighestRank
function Clockwork.faction:GetHighestRank(faction)
	local faction = Clockwork.faction:FindByID(faction);
	
	if (istable(faction.ranks)) then
		local lowestPos;
		local highestRank;
		local rankTable;
		
		for k, v in pairs(faction.ranks) do
			if (!lowestPos) then
				lowestPos = v.position;
				rankTable = v;
				highestRank = k;
			else
				if (v.position) then
					if (math.min(lowestPos, v.position) == v.position) then
						highestRank = k;
						rankTable = v;
						lowestPos = v.position;
					end;
				end;
			end;
		end;
		
		return highestRank, rankTable;
	end;
end;

-- [PORTED] faction GetLowestRank
function Clockwork.faction:GetLowestRank(faction)
	local faction = Clockwork.faction:FindByID(faction);
	
	if (istable(faction.ranks)) then
		local highestPos;
		local lowestRank;
		local rankTable;
		
		for k, v in pairs(faction.ranks) do
			if (!highestPos) then
				highestPos = v.position;
				lowestRank = k;
				rankTable = v;
			else
				if (v.position) then
					if (math.max(highestPos, v.position) == v.position) then
						lowestRank = k;
						rankTable = v;
						highestPos = v.position;
					end;
				end;
			end;
		end;
		
		return lowestRank, rankTable;
	end;
end;

Clockwork.attribute = { stored = {} }

-- [PORTED] attribute FindByID
function Clockwork.attribute:FindByID(identifier)
	if (!identifier) then return; end;
	
	if (self.buffer[identifier]) then
		return self.buffer[identifier];
	elseif (self.stored[identifier]) then
		return self.stored[identifier];
	end;
	
	local attribute = nil;
	
	for k, v in pairs(self.stored) do
		if (string.find(string.lower(v.name), string.lower(identifier))) then
			if (attribute) then
				if (string.utf8len(v.name) < string.utf8len(attribute.name)) then
					attribute = v;
				end;
			else
				attribute = v;
			end;
		end;
	end;
	
	return attribute;
end;

-- [PORTED] attribute GetAll
function Clockwork.attribute:GetAll()
	return self.stored;
end;

Clockwork.attributes = { stored = {}, boosts = {}, panel = nil }

Clockwork.item = { stored = {}, instances = {} }

-- [PORTED] item CreateInstance
function Clockwork.item:CreateInstance(uniqueID, itemID, data)
	local itemTable = Clockwork.item:FindByID(uniqueID);
	if (itemID) then itemID = tonumber(itemID); end;
	
	if (itemTable) then
		if (!itemID) then
			itemID = self:GenerateID();
		end;
		
		if (!self.instances[itemID]) then
			self.instances[itemID] = table.Copy(itemTable);
				self.instances[itemID].itemID = itemID;
			setmetatable(self.instances[itemID], CLASS_TABLE);
		end;
		
		if (data) then
			table.Merge(self.instances[itemID].data, data);
		end;
		
		if (self.instances[itemID].OnInstantiated) then
			self.instances[itemID]:OnInstantiated();
		end;
		
		return self.instances[itemID];
	end;
end;

-- [PORTED] item FindByID
function Clockwork.item:FindByID(identifier)
	if (identifier and identifier != 0 and type(identifier) != "boolean") then
		if (self.buffer[identifier]) then
			return self.buffer[identifier];
		elseif (self.stored[identifier]) then
			return self.stored[identifier];
		elseif (self.weapons[identifier]) then
			return self.weapons[identifier];
		end;
		
		local lowerName = string.lower(identifier);
		local itemTable = nil;
		
		for k, v in pairs(self.stored) do
			local itemName = v("name");
			
			if (string.find(string.lower(itemName), lowerName)
			and (!itemTable or string.utf8len(itemName) < string.utf8len(itemTable("name")))) then
				itemTable = v;
			end;
		end;
		
		return itemTable;
	end;
end;

-- [PORTED] item GetAll
function Clockwork.item:GetAll()
	return self.stored;
end;

-- [PORTED] item GetByWeapon
function Clockwork.item:GetByWeapon(weapon)
	if (IsValid(weapon)) then
		local itemID = tonumber(weapon:GetNetworkedString("ItemID"));
		if (itemID and itemID != 0) then
			return self:FindInstance(itemID);
		end;
	end;
end;

-- [PORTED] item GetIconInfo
	function Clockwork.item:GetIconInfo(itemTable)
		local model = itemTable("iconModel", itemTable("model"));
		local skin = itemTable("iconSkin", itemTable("skin"));
		
		if (itemTable.GetClientSideModel) then
			model = itemTable:GetClientSideModel();
		end;
		
		if (itemTable.GetClientSideSkin) then
			skin = itemTable:GetClientSideSkin();
		end;
		
		if (not model) then
			model = "models/props_c17/oildrum001.mdl";
		end;
		
		return model, skin;
	end;

-- [PORTED] item GetMarkupToolTip
	function Clockwork.item:GetMarkupToolTip(itemTable, isBusinessStyle, Callback)
		local informationColor = Clockwork.option:GetColor("information");
		local description = L(itemTable("description"));
		local weightText = itemTable("weightText");
		local toolTip = itemTable("toolTip");
		local weight = itemTable("weight").."kg";
		local space = itemTable("space").."l";
		local name = L(itemTable("name"));
		
		if (weightText) then
			weight = weightText;
		elseif (itemTable("weight") == 0) then
			weight = L("Weightless");
		end;
		
		local spaceText = itemTable("spaceText");
		if (spaceText) then
			space = spaceText;
		elseif (itemTable("space") == 0) then
			space = L("Spaceless");
		end;
		
		if (itemTable.GetClientSideName
		and itemTable:GetClientSideName()) then
			name = itemTable:GetClientSideName();
		end;
		
		if (isBusinessStyle and itemTable("batch") > 1) then
			name = L("AmountOfThing", itemTable("batch"), name);
		end;
		
		local toolTipTitle = ""
		local toolTipColor = informationColor;
		local markupObject = Clockwork.theme:GetMarkupObject();
		
		if (itemTable.GetClientSideInfo
		and itemTable:GetClientSideInfo()) then
			toolTip = itemTable:GetClientSideInfo(markupObject);
		end;
		
		if (itemTable.GetClientSideDescription
		and itemTable:GetClientSideDescription()) then
			description = itemTable:GetClientSideDescription();
		end;
		
		local displayInfo = {
			itemTitle = nil,
			toolTip = toolTip,
			weight = weight,
			space = space,
			name = name
		};
		
		if (Callback) then
			Callback(displayInfo);
		end;
		
		if (Clockwork.inventory:UseSpaceSystem()) then
			toolTipTitle = displayInfo.name..", "..displayInfo.weight..", "..displayInfo.space;
		else
			toolTipTitle = displayInfo.name..", "..displayInfo.weight;
		end;
		
		if (displayInfo.itemTitle) then
			toolTipTitle = displayInfo.itemTitle;
		end;
		
		if (itemTable("color")) then
			toolTipColor = itemTable("color");
		end;
		
		markupObject:Title(toolTipTitle, toolTipColor);
		
		if (displayInfo.toolTip) then
			markupObject:Add(description);
			markupObject:Title(L("Information"));
			markupObject:Add(displayInfo.toolTip);
		else
			markupObject:Add(description);
		end;
		
		if (isBusinessStyle) then
			local redColor = Color(255, 50, 50, 255);
			local greenColor = Color(50, 255, 50, 255);
			
			if (#itemTable.recipes > 0) then
				local numRecipe = 1;
				
				for k, v in ipairs(itemTable.recipes) do
					if (Clockwork.kernel:HasObjectAccess(Clockwork.Client, v)) then
						markupObject:Title(L("RecipeNumber", numRecipe));
						
						for k2, v2 in pairs(v.ingredients) do
							local colorToUse = redColor;
							local requiredItem = Clockwork.item:FindByID(k2);
							
							if (requiredItem) then
								local numItems = Clockwork.inventory:GetItemsByID(
									Clockwork.inventory:GetClient(), k2
								);
								
								if (numItems and table.Count(numItems) >= v2) then
									colorToUse = greenColor;
								end;
								
								local itemName = L(requiredItem("name"));
								local nameString = L("AmountOfThing", v2, itemName);
								
								markupObject:Add(nameString, colorToUse, 0.95);
							end;
						end;
						
						numRecipe = numRecipe + 1;
					end;
				end;
			end;
			
			local totalCost = itemTable("cost") * itemTable("batch");
			
			if (Clockwork.config:Get("cash_enabled"):Get()
			and totalCost != 0) then
				local costString = Clockwork.kernel:FormatCash(totalCost);
				local colorToUse = redColor;
				
				if (Clockwork.player:GetCash() >= totalCost) then
					colorToUse = greenColor;
				end;
				
				markupObject:Title(L("Price"));
				markupObject:Add(costString, colorToUse, 1);
			end;
		end;

		markupObject:Title(L("Weight"));
		markupObject:Add(itemTable("weight").."kg");
		
		markupObject:Title(L("Category"));
		markupObject:Add(itemTable("category"));
		
		return markupObject:GetText();
	end;

-- [PORTED] item FindInstance
function Clockwork.item:FindInstance(itemID)
	return self.instances[tonumber(itemID)];
end;

Clockwork.inventory = { panel = nil }

-- [PORTED] inventory AddInstance
function Clockwork.inventory:AddInstance(inventory, itemTable, quantity)
	quantity = quantity or 1;

	if (itemTable == nil) then
		return false;
	end;

	if (!itemTable:IsInstance()) then
		debug.Trace();
		return false;
	end;
	
	if (!inventory[itemTable("uniqueID")]) then
		inventory[itemTable("uniqueID")] = {};
	end;
	
	inventory[itemTable("uniqueID")][itemTable("itemID")] = itemTable;
	
	if (quantity != 1) then
		self:AddInstance(inventory, Clockwork.item:CreateInstance(itemTable("uniqueID")), quantity - 1);
	end;
	
	return itemTable;
end;

-- [PORTED] inventory CalculateSpace
function Clockwork.inventory:CalculateSpace(inventory)
	local space = 0;
	
	for k, v in pairs(self:GetAsItemsList(inventory)) do
		local spaceUsed = v("space");
		if (spaceUsed) then space = space + spaceUsed; end;
	end;
	
	return space;
end;

-- [PORTED] inventory CalculateWeight
function Clockwork.inventory:CalculateWeight(inventory)
	local weight = 0;
	
	for k, v in pairs(self:GetAsItemsList(inventory)) do
		if (v("weight")) then
			weight = weight + v("weight");
		end;
	end;
	
	return weight;
end;

-- [PORTED] inventory GetClient
	function Clockwork.inventory:GetClient()
		return self.client;
	end;

-- [PORTED] inventory Rebuild
	function Clockwork.inventory:Rebuild(bForceRebuild)
		if (Clockwork.menu:IsPanelActive(self:GetPanel()) or bForceRebuild) then
			Clockwork.kernel:OnNextFrame("RebuildInv", function()
				if (IsValid(self:GetPanel())) then
					self:GetPanel():Rebuild();
				end;
			end);
		end;
	end;

-- [PORTED] inventory RemoveUniqueID
function Clockwork.inventory:RemoveUniqueID(inventory, uniqueID, itemID)
	local itemTable = Clockwork.item:FindByID(uniqueID);
	if (itemID) then itemID = tonumber(itemID); end;
	
	if (itemTable and inventory[itemTable("uniqueID")]) then
		if (!itemID) then
			local firstValue = table.GetFirstValue(inventory[itemTable("uniqueID")]);
			
			if (firstValue) then
				inventory[itemTable("uniqueID")][firstValue.itemID] = nil;
				return Clockwork.item:FindInstance(firstValue.itemID);
			end;
		else
			inventory[itemTable("uniqueID")][itemID] = nil;
		end;
	end;
end;

-- [PORTED] inventory UseSpaceSystem
function Clockwork.inventory:UseSpaceSystem()
	return Clockwork.config:Get("enable_space_system"):Get();
end;

-- [PORTED] inventory GetItemsByID
function Clockwork.inventory:GetItemsByID(inventory, uniqueID)
	local itemTable = Clockwork.item:FindByID(uniqueID);
	
	if (itemTable) then
		return inventory[itemTable("uniqueID")];
	else
		return {};
	end;
end;

-- [PORTED] inventory HasItemByID
function Clockwork.inventory:HasItemByID(inventory, uniqueID)
	local itemTable = Clockwork.item:FindByID(uniqueID);
	
	if (itemTable) then
		return (inventory[itemTable("uniqueID")] and table.Count(inventory[itemTable("uniqueID")]) > 0);
	else
		return false;
	end;
end;

-- [PORTED] inventory HasItemCountByID
function Clockwork.inventory:HasItemCountByID(inventory, uniqueID, amount)
	local amountInInventory = self:GetItemCountByID(inventory, uniqueID);
	
	if (amountInInventory >= amount) then
		return true;
	else
		return false;
	end;
end;

-- [PORTED] inventory GetAsItemsList
function Clockwork.inventory:GetAsItemsList(inventory)
	local itemsList = {};
	
	for k, v in pairs(inventory) do
		table.Add(itemsList, v);
	end;
	
	return itemsList;
end;

Clockwork.config = {}

-- [PORTED] config Get
function Clockwork.config:Get(key)
	if (!self.cache[key]) then
		local configObject = CLASS_TABLE:Create(key);
		
		if (configObject.data) then
			self.cache[key] = configObject;
		end;
		
		return configObject;
	else
		return self.cache[key];
	end;
end;

-- [PORTED] config Parse
function Clockwork.config:Parse(text)
	for key in string.gmatch(text, "%$(.-)%$") do
		local value = self:Get(key):Get();
		
		if (value != nil) then
			text = Clockwork.kernel:Replace(text, "$"..key.."$", tostring(value));
		end;
	end;
	
	return text;
end;

Clockwork.command = {}

-- [PORTED] command FindByID
function Clockwork.command:FindByID(identifier)
	return self.stored[string.lower(string.gsub(identifier, "%s", ""))];
end;

Clockwork.cooldown = { stored = {} }

-- [PORTED] cooldown DrawBox
function Clockwork.cooldown:DrawBox(x, y, width, height, progress, color, textureID, bCenter)
	local cooldownTable = self:GetTable(width, height, true);
	local octant = math.Clamp((8 / 100) * progress, 0, 8);
	
	if (!bCenter) then
		x = x + (width / 2);
		y = y + (height / 2);
	end;
	
	surface.SetTexture(textureID);
	surface.SetDrawColor(color.r, color.g, color.b, color.a);
	
	local polygons = {{x = x, y = y, u = 0.5, v = 0.5}};
	
	for i = 1, 8 do
		if (math.ceil(octant) == i) then
			local fraction = 1 - (i - octant);
			local nx, ny = cooldownTable.editTable[i][2].c();
			
			cooldownTable.editTable[i][2].x = x + cooldownTable.verticies[i][2].x + nx + (-nx * fraction);
			cooldownTable.editTable[i][2].y = y + cooldownTable.verticies[i][2].y + ny + (-ny * fraction);
			cooldownTable.editTable[i][1].x = x + cooldownTable.verticies[i][1].x;
			cooldownTable.editTable[i][1].y = y + cooldownTable.verticies[i][1].y;
			
			table.Add(polygons, cooldownTable.editTable[i]);
		elseif (octant > i) then
			for j = 1, 2 do
				cooldownTable.editTable[i][j].x = x + cooldownTable.verticies[i][j].x;
				cooldownTable.editTable[i][j].y = y + cooldownTable.verticies[i][j].y;
			end;
			
			table.Add(polygons, cooldownTable.editTable[i]);
		end;
	end;
	
	surface.DrawPoly(polygons);
end;

Clockwork.crafting = { panel = nil }

-- [PORTED] crafting GetAll
function Clockwork.crafting:GetAll()
	return self.stored;
end;

-- [PORTED] crafting GetIconInfo
	function Clockwork.crafting:GetIconInfo(blueprintTable)
		local model = blueprintTable("iconModel", blueprintTable("model"));
		local skin = blueprintTable("iconSkin", blueprintTable("skin"));
		
		if (blueprintTable.GetClientSideModel) then
			model = blueprintTable:GetClientSideModel();
		end;
		
		if (blueprintTable.GetClientSideSkin) then
			skin = blueprintTable:GetClientSideSkin();
		end;
		
		if (!model) then
			model = "models/props_c17/oildrum001.mdl";
		end;
		
		return model, skin;
	end;

-- [PORTED] crafting GetMarkupToolTip
	function Clockwork.crafting:GetMarkupToolTip(blueprintTable, isBusinessStyle, Callback)
		local informationColor = Clockwork.option:GetColor("information");
		local description = L(blueprintTable("description"));
		local name = L(blueprintTable("name"));
		
		if (blueprintTable.GetClientSideName and blueprintTable:GetClientSideName()) then
			name = blueprintTable:GetClientSideName();
		end;
		
		if (blueprintTable.GetClientSideDescription and blueprintTable:GetClientSideDescription()) then
			description = blueprintTable:GetClientSideDescription();
		end;
		
		local displayInfo = {
			itemTitle = nil,
			name = name
		};
		
		if (Callback) then
			Callback(displayInfo);
		end;
		
		local markupObject = Clockwork.theme:GetMarkupObject();
		
		local toolTipTitle = displayInfo.name;
		local toolTipColor = informationColor;
		
		if (displayInfo.itemTitle) then
			toolTipTitle = displayInfo.itemTitle;
		end;
		
		if (blueprintTable("color")) then
			toolTipColor = blueprintTable("color");
		end;
		
		markupObject:Title(toolTipTitle, toolTipColor);
		
		if (displayInfo.toolTip) then
			markupObject:Add(description);
			markupObject:Title(L("Information"));
			markupObject:Add(displayInfo.toolTip);
		else
			markupObject:Add(description);
		end;
		
		if (blueprintTable("takeCash") > 0) then
			markupObject:Title(L("Cost"), informationColor);
			markupObject:Add(blueprintTable("takeCash"));
		end;
		
		markupObject:Title(L("Requirements"), informationColor);
		markupObject:Add(Clockwork.crafting:FormatRequirements(Clockwork.inventory.client, blueprintTable));
		
		markupObject:Title(L("Category"));
		markupObject:Add(blueprintTable("category"));
		
		return markupObject:GetText();
	end;

-- [PORTED] crafting FormatRequirements
function Clockwork.crafting:FormatRequirements(inventory, blueprintTable)
	local itemRequirements = blueprintTable.itemRequirements;
	local formattedRequirements = "";
	
	if (type(itemRequirements) == "table") then
		for k, v in pairs (itemRequirements) do
			if (type(k) == "number" and type(v) == "string") then
				formattedRequirements = formattedRequirements .. Clockwork.crafting:CheckFormatRequirements(inventory, v, 1);
			elseif (type(k) == "string" and type(v) == "number") then
				formattedRequirements = formattedRequirements .. Clockwork.crafting:CheckFormatRequirements(inventory, k, v);
			elseif (type(v) == "table") then
				local amount, item = nil;
				
				if (type(v[1]) == "number") then
					formattedRequirements = formattedRequirements .. Clockwork.crafting:CheckFormatRequirements(inventory, v[2], v[1]);
				elseif (type(v[2]) == "number") then
					formattedRequirements = formattedRequirements .. Clockwork.crafting:CheckFormatRequirements(inventory, v[1], v[2]);
				end;
			end;
			
			formattedRequirements = formattedRequirements .. "\n";
		end;
		
		formattedRequirements = string.TrimRight(formattedRequirements, "\n");
	elseif (type(itemRequirements) == "string") then
		formattedRequirements = formattedRequirements .. Clockwork.crafting:CheckFormatRequirements(inventory, itemRequirements, 1);
	end;
	
	return formattedRequirements;
end;

-- [PORTED] crafting CheckFormatRequirements
function Clockwork.crafting:CheckFormatRequirements(inventory, uniqueID, amount)
	local requirement = nil;
	
	if (inventory and uniqueID and amount) then
		local itemTable = Clockwork.item:FindByID(uniqueID);
		
		if (itemTable) then
			local positiveColor = Clockwork.option:GetColor("positive_hint");
			local negativeColor = Clockwork.option:GetColor("negative_hint");
			
			if (amount > 1) then
				if (Clockwork.inventory:HasItemCountByID(inventory, uniqueID, amount)) then
					requirement = Clockwork.kernel:MarkupTextWithColor(L("AmountOfThing", amount, L(itemTable("name"))), positiveColor);
				else
					requirement = Clockwork.kernel:MarkupTextWithColor(L("AmountOfThing", amount, L(itemTable("name"))), negativeColor);
				end;
			else
				if (Clockwork.inventory:HasItemByID(inventory, uniqueID)) then
					requirement = Clockwork.kernel:MarkupTextWithColor(L("AmountOfThing", amount, L(itemTable("name"))), positiveColor);
				else
					requirement = Clockwork.kernel:MarkupTextWithColor(L("AmountOfThing", amount, L(itemTable("name"))), negativeColor);
				end;
			end;
		end;
	end;
	
	return requirement;
end;

-- [PORTED] crafting CheckGiveItems
function Clockwork.crafting:CheckGiveItems(player, item, amount)
	if (player and item and amount) then
		if (amount > 1) then
			local itemsToGive = {};
			
			for i = 1, amount do
				itemsToGive[#itemsToGive + 1] = item;
			end;
			
			player:GiveItems(itemsToGive);
		else
			player:GiveItem(item);
		end;
	end;
end;

-- [PORTED] crafting CheckTakeItems
function Clockwork.crafting:CheckTakeItems(player, item, amount)
	if (player and item and amount) then
		if (amount > 1) then
			local itemsToTake = {};
			local itemsInInventoryWithSameID = Clockwork.inventory:GetItemsByID(player:GetInventory(), item);
			local amountAddedInItemsToTake = 1;

			for k, v in pairs(itemsInInventoryWithSameID) do
				if (amountAddedInItemsToTake <= amount) then
					itemsToTake[#itemsToTake + 1] = v;
					amountAddedInItemsToTake = amountAddedInItemsToTake + 1;
				else
					break;
				end;
			end;

			player:TakeItems(itemsToTake);
		else
			player:TakeItem(player:FindItemByID(item));
		end;
	end;
end;

Clockwork.directory = { stored = {}, panel = nil }

-- [PORTED] directory GetCategory
function Clockwork.directory:GetCategory(category)
	for k, v in pairs(self.stored) do
		if (v.category == category) then
			return v, k;
		end;
	end;
end;

-- [PORTED] directory GetCategoryFormatting
function Clockwork.directory:GetCategoryFormatting(category)
	return self.formatting[category] or self.formatDefault;
end;

-- [PORTED] directory GetCategorySorting
function Clockwork.directory:GetCategorySorting(category)
	return self.sorting[category];
end;

-- [PORTED] directory GetCategoryTip
function Clockwork.directory:GetCategoryTip(category)
	return self.tips[category];
end;

-- [PORTED] directory GetFriendlyName
function Clockwork.directory:GetFriendlyName(category)
	return self.friendlyNames[category] or category;
end;

-- [PORTED] directory GetMasterFormatting
function Clockwork.directory:GetMasterFormatting()
	return self.formatMaster;
end;

-- [PORTED] directory ReplaceMatches
function Clockwork.directory:ReplaceMatches(category, htmlCode)
	htmlCode = string.gsub(htmlCode, "<lang>(.-)</lang>", function(target)
		return L(target);
	end);
	
	if (!self.matches[category]) then
		return htmlCode;
	end;
	
	for k, v in pairs(self.matches[category]) do
		htmlCode = Clockwork.kernel:Replace(htmlCode, k, v);
	end;
	
	return htmlCode;
end;

Clockwork.donation = { stored = {} }

-- [PORTED] donation HasDonated
	function Clockwork.donation:HasDonated()
		return self.hasDonated;
	end;

-- [PORTED] donation IsSubscribed
	function Clockwork.donation:IsSubscribed(player, uniqueID)
		local expireTime = player.cwDonations[uniqueID];
		
		if (expireTime and (expireTime == 0 or os.clock() < expireTime)) then
			return expireTime;
		end;
		
		return false;
	end;

Clockwork.door = { panel = nil, entity = nil, name = "", owner = nil, accessList = {}, unsellable = false, isParent = false, cwDoorSharedAxs = {}, cwDoorSharedTxt = {} }

-- [PORTED] door GetAccessList
function Clockwork.door:GetAccessList()
	return self.accessList;
end;

-- [PORTED] door GetEntity
function Clockwork.door:GetEntity()
	return self.entity;
end;

-- [PORTED] door GetName
function Clockwork.door:GetName()
	return self.name;
end;

-- [PORTED] door GetOwner
function Clockwork.door:GetOwner()
	if (IsValid(self.owner)) then
		return self.owner;
	end;
end;

-- [PORTED] door GetPanel
function Clockwork.door:GetPanel()
	if (IsValid(self.panel)) then
		return self.panel;
	end;
end;

-- [PORTED] door HasSharedAccess
function Clockwork.door:HasSharedAccess()
	return self.cwDoorSharedAxs;
end;

-- [PORTED] door HasSharedText
function Clockwork.door:HasSharedText()
	return self.cwDoorSharedTxt;
end;

-- [PORTED] door IsParent
function Clockwork.door:IsParent()
	return self.isParent;
end;

-- [PORTED] door IsUnsellable
function Clockwork.door:IsUnsellable()
	return self.unsellable;
end;

Clockwork.entity = {}

-- [PORTED] entity GetDoorName
function Clockwork.entity:GetDoorName(entity)
	return entity:GetNetworkedString("Name");
end;

-- [PORTED] entity GetDoorText
function Clockwork.entity:GetDoorText(entity)
	return entity:GetNetworkedString("Text");
end;

-- [PORTED] entity HasOwner
	function Clockwork.entity:HasOwner(entity)
		return self:QueryProperty(entity, "owned");
	end;

Clockwork.menu = { stored = {}, panel = nil, activePanel = nil, width = 420, height = 480, bIsOpen = false }

-- [PORTED] menu Create
function Clockwork.menu:Create(setOpen)
	local panel = self:GetPanel();
	
	if (!panel) then
		self.panel = vgui.Create("cwMenu");
		
		if (IsValid(self.panel)) then
			self.panel:SetOpen(setOpen);
			self.panel:MakePopup();
		end;
	end;
end;

-- [PORTED] menu GetActivePanel
function Clockwork.menu:GetActivePanel()
	local panel = self:GetPanel();
	
	if (panel) then
		return panel.activePanel;
	end;
end;

-- [PORTED] menu GetHeight
function Clockwork.menu:GetHeight()
	return self.height;
end;

-- [PORTED] menu GetItems
function Clockwork.menu:GetItems()
	return self.stored;
end;

-- [PORTED] menu GetOpen
function Clockwork.menu:GetOpen()
	return self.bIsOpen;
end;

-- [PORTED] menu GetPanel
function Clockwork.menu:GetPanel()
	if (IsValid(self.panel)) then
		return self.panel;
	end;
end;

-- [PORTED] menu GetWidth
function Clockwork.menu:GetWidth()
	return self.width;
end;

-- [PORTED] menu IsPanelActive
function Clockwork.menu:IsPanelActive(panel)
	return (Clockwork.menu:GetOpen() and self:GetActivePanel() == panel);
end;

-- [PORTED] menu SetOpen
function Clockwork.menu:SetOpen(bIsOpen)
	local panel = self:GetPanel();
	
	if (panel) then
		panel:SetOpen(bIsOpen);
	end;
end;

Clockwork.quiz = { panel = nil }

-- [PORTED] quiz GetEnabled
function Clockwork.quiz:GetEnabled()
	return self.enabled;
end;

-- [PORTED] quiz GetName
function Clockwork.quiz:GetName()
	return self.name or "MenuQuizTitle";
end;

-- [PORTED] quiz GetQuestions
function Clockwork.quiz:GetQuestions()
	return self.stored;
end;

Clockwork.scoreboard = { panel = nil }
-- [ADAPTER] Rebuild — refresh path; no Clockwork server data on Helix
function Clockwork.scoreboard:Rebuild()
end

Clockwork.setting = { stored = {}, panel = nil }

Clockwork.storage = { panel = nil, entity = nil, name = "", owner = nil, inventory = nil, cash = 0, space = 0, weight = 0, noCashSpace = 0, noCashWeight = 0, isOneSided = false }

-- [PORTED] storage CanGiveTo
function Clockwork.storage:CanGiveTo(itemTable)
	local entity = Clockwork.storage:GetEntity();
	local isPlayer = (entity and entity:IsPlayer());
	
	if (itemTable) then
		local allowPlayerStorage = (!isPlayer or itemTable("allowPlayerStorage") != false);
		local allowEntityStorage = (isPlayer or itemTable("allowEntityStorage") != false);
		local allowPlayerGive = (!isPlayer or itemTable("allowPlayerGive") != false);
		local allowEntityGive = (isPlayer or itemTable("allowEntityGive") != false);
		local allowStorage = (itemTable("allowStorage") != false);
		local isShipment = (entity and entity:GetClass() == "cw_shipment");
		local allowGive = (itemTable("allowGive") != false);
		
		if (isShipment or (allowPlayerStorage and allowPlayerGive
		and allowEntityStorage and allowStorage and allowGive
		and allowEntityGive)) then
			return true;
		end;
	end;
end;

-- [PORTED] storage CanTakeFrom
function Clockwork.storage:CanTakeFrom(itemTable)
	local entity = Clockwork.storage:GetEntity();
	local isPlayer = (entity and entity:IsPlayer());
	
	if (itemTable) then
		local allowPlayerStorage = (!isPlayer or itemTable("allowPlayerStorage") != false);
		local allowEntityStorage = (isPlayer or itemTable("allowEntityStorage") != false);
		local allowPlayerTake = (!isPlayer or itemTable("allowPlayerTake") != false);
		local allowEntityTake = (isPlayer or itemTable("allowEntityTake") != false);
		local allowStorage = (itemTable("allowStorage") != false);
		local isShipment = (entity and entity:GetClass() == "cw_shipment");
		local allowTake = (itemTable("allowTake") != false);
		
		if (isShipment or (allowPlayerStorage and allowPlayerTake
		and allowEntityStorage and allowStorage and allowTake
		and allowEntityTake)) then
			return true;
		end;
	end;
end;

-- [PORTED] storage GetCash
function Clockwork.storage:GetCash()
	if (Clockwork.config:Get("cash_enabled"):Get()) then
		return self.cash;
	else
		return 0;
	end;
end;

-- [PORTED] storage GetEntity
function Clockwork.storage:GetEntity()
	return self.entity;
end;

-- [PORTED] storage GetInventory
function Clockwork.storage:GetInventory()
	return self.inventory;
end;

-- [PORTED] storage GetIsOneSided
function Clockwork.storage:GetIsOneSided()
	return self.isOneSided;
end;

-- [PORTED] storage GetName
function Clockwork.storage:GetName()
	return self.name;
end;

-- [PORTED] storage GetNoCashSpace
function Clockwork.storage:GetNoCashSpace()
	return self.noCashSpace;
end;

-- [PORTED] storage GetNoCashWeight
function Clockwork.storage:GetNoCashWeight()
	return self.noCashWeight;
end;

-- [PORTED] storage GetPanel
function Clockwork.storage:GetPanel()
	return self.panel;
end;

-- [PORTED] storage GetSpace
function Clockwork.storage:GetSpace()
	return self.space;
end;

-- [PORTED] storage GetWeight
function Clockwork.storage:GetWeight()
	return self.weight;
end;

-- [PORTED] storage IsStorageOpen
function Clockwork.storage:IsStorageOpen()
	local panel = self:GetPanel();
	
	if (IsValid(panel) and panel:IsVisible()) then
		return true;
	end;
end;

Clockwork.system = { stored = {}, panel = nil }

-- [PORTED] system FindByID
function Clockwork.system:FindByID(identifier)
	return self.stored[identifier];
end;

-- [PORTED] system GetAll
function Clockwork.system:GetAll()
	return self.stored;
end;

Clockwork.trait = { panel = nil }

-- [PORTED] trait GetAll
function Clockwork.trait:GetAll()
	return self.stored;
end;

Clockwork.player = {}

-- [PORTED] player DoesRecognise
function Clockwork.player:DoesRecognise(player, status, isAccurate)
	if (!status) then
		return self:DoesRecognise(player, RECOGNISE_PARTIAL);
	elseif (Clockwork.config:Get("recognise_system"):Get()) then
		local key = self:GetCharacterKey(player);
		local realValue = false;
		
		if (self:GetCharacterKey(Clockwork.Client) == key) then
			return true;
		elseif (Clockwork.RecognisedNames[key]) then
			if (isAccurate) then
				realValue = (Clockwork.RecognisedNames[key] == status);
			else
				realValue = (Clockwork.RecognisedNames[key] >= status);
			end;
		end;
		
		return Clockwork.plugin:Call("PlayerDoesRecognisePlayer", player, status, isAccurate, realValue);
	else
		return true;
	end;
end;

-- [PORTED] player GetCash
function Clockwork.player:GetCash()
	return Clockwork.Client:GetSharedVar("Cash");
end;

-- [PORTED] player GetMaxSpace
function Clockwork.player:GetMaxSpace()
	local itemsList = Clockwork.inventory:GetAsItemsList(
		Clockwork.inventory:GetClient()
	);
	local space = Clockwork.Client:GetSharedVar("InvSpace") or Clockwork.config:Get("default_inv_space"):Get();
	
	for k, v in pairs(itemsList) do
		local addInvSpace = v("addInvVolume");
		
		if (addInvSpace) then
			space = space + addInvSpace;
		end;
	end;
	
	return space;
end;

-- [PORTED] player GetMaxWeight
function Clockwork.player:GetMaxWeight()
	local itemsList = Clockwork.inventory:GetAsItemsList(
		Clockwork.inventory:GetClient()
	);
	
	local weight = Clockwork.Client:GetSharedVar("InvWeight") or Clockwork.config:Get("default_inv_weight"):Get();
	
	for k, v in pairs(itemsList) do
		local addInvWeight = v("addInvSpace");
		
		if (addInvWeight) then
			weight = weight + addInvWeight;
		end;
	end;
	
	return weight;
end;

-- [PORTED] player GetMaximumCharacters
function Clockwork.player:GetMaximumCharacters()
	local whitelisted = Clockwork.character:GetWhitelisted();
	local maximum = Clockwork.config:Get("additional_characters"):Get(2);
	
	for k, v in pairs(Clockwork.faction.stored) do
		if (!v.whitelist or table.HasValue(whitelisted, v.name)) then
			maximum = maximum + 1;
		end;
	end;
	
	return maximum;
end;

-- [PORTED] player GetUnrecognisedName
function Clockwork.player:GetUnrecognisedName(player)
	local unrecognisedPhysDesc = self:GetPhysDesc(player);
	local unrecognisedName = Clockwork.config:Get("unrecognised_name"):Get();
	local usedPhysDesc;
	
	if (unrecognisedPhysDesc) then
		unrecognisedName = unrecognisedPhysDesc;
		usedPhysDesc = true;
	end;
	
	return unrecognisedName, usedPhysDesc;
end;

-- [PORTED] player GetChatIcon
function Clockwork.player:GetChatIcon(player)
	local icon;
	
	for k, v in pairs(Clockwork.icon:GetAll()) do
		if (v.callback(player)) then
			if (!icon) then
				icon = v.path;
			end;
			
			if (v.isPlayer) then
				icon = v.path;
				break;
			end;
		end;
	end;
	
	if (!icon) then
		local faction = player:GetFaction();
		
		icon = "icon16/user.png";
		
		if (faction and Clockwork.faction.stored[faction]) then
			if (Clockwork.faction.stored[faction].whitelist) then
				icon = "icon16/add.png";
			end;
		end;
	end;
	
	return icon;
end;

-- [PORTED] player GetSymptoms
function Clockwork.player:GetSymptoms(player)
	local diseases = self:GetDiseases(player);
	local symptoms = {};

	for k, v in pairs(diseases) do
		if (Clockwork.disease:IsValid(v)) then
			local diseaseSymptoms = Clockwork.disease:GetSymptoms(v);

			for k2, v2 in pairs(diseaseSymptoms) do
				symptoms[k2] = v2;
			end;
		end;
	end;

	return symptoms;
end;

Clockwork.disease = { stored = {} }

-- [PORTED] disease GetSymptoms
function Clockwork.disease:GetSymptoms(diseaseID)
	if (diseaseID) then
		if (self:IsValid(diseaseID)) then
			local symptoms = {};

			for k, v in pairs(self.stored.diseases[diseaseID]) do
				symptoms[v] = self.stored.symptoms[v];
			end;

			return symptoms;
		else
			ErrorNoHalt("Attempting to get symptoms of nonexistant disease '"..diseaseID.."'.");
		end;
	else
		ErrorNoHalt("Attempting to get symptoms of nil disease.");
	end
end;

-- [PORTED] disease IsValid
function Clockwork.disease:IsValid(diseaseID)
	if (self.stored.diseases[diseaseID]) then
		return true;
	else
		return false;
	end;
end;

Clockwork.icon = { stored = {}, data = {} }

-- [PORTED] icon GetAll
function Clockwork.icon:GetAll()
	return Clockwork.icon.stored;
end;

-- [PORTED] LIBRARY base mechanism (sh_kernel.lua). Real Clockwork libraries
-- inherit this through a shared metatable base; attached directly here because
-- Clockwork.player is the only consumer in the audited call graph.
function Clockwork.player:AddToMetaTable(metaName, funcName, newName)
	local metaTable = FindMetaTable(metaName)

	metaTable[newName or funcName] = function(...)
		return self[funcName](self, ...)
	end
end

Clockwork.MenuItems = { stored = {} }

-- Player-meta adapters (Clockwork meta extensions outside the ported tree) --
-- [ADAPTER] GetSharedVar — panels read only "Cash"; Helix source is the
-- character object. Other keys return default, like Clockwork for unset keys.
function playerMeta:GetSharedVar(key, default)
	if (key == "Cash" and self:GetCharacter()) then
		return self:GetCharacter():GetMoney()
	end

	return default
end

-- [ADAPTER] Clockwork admin flags are server-side data the client cannot
-- resolve; panels take their visible path.
function playerMeta:HasAnyFlags(flags)
	return true
end

-- [ADAPTER] Clockwork UI sound helper.
function playerMeta:PlaySound(name)
	local sound = Clockwork.option:GetSound(name)

	if (sound) then
		PlaySound(sound)
	end
end

-- Init-time population ------------------------------------------------------
-- [ADAPTER] Helix-backed registries + font creation at InitializedSchema
-- (loader order guarantees ix.* registries are populated first).
hook.Add("InitializedSchema", "ClockworkCompat", function()
	for name, def in pairs(Clockwork.fonts.stored) do
		surface.CreateFont(name, def)
	end

	for id, def in pairs(ix.class.list) do
		def.index = def.index or id
		def.factions = def.factions or { def.faction }
		def.color = def.color or Color(255, 255, 255, 255)
		def.isOnCharScreen = def.isOnCharScreen != nil and def.isOnCharScreen or true
		def.models = def.models or {}
		Clockwork.class.stored[id] = def
	end

	for index, def in ipairs(ix.faction.indices) do
		def.index = def.index or index
		def.models = def.models or {}
		def.whitelist = def.whitelist or false
		Clockwork.faction.stored[index] = def
	end

	Clockwork.character.stored = ix.char.loaded
	if (ix.item.stored) then Clockwork.item.stored = ix.item.stored end
	if (ix.attributes and ix.attributes.list) then
		Clockwork.attributes.stored = ix.attributes.list
		Clockwork.attribute.stored = ix.attributes.list
	end
end)
