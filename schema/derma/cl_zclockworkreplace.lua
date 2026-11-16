--[[--------------------------------------------------------------------
	Clockwork derma takeover (CLIENT)

	The schema's Clockwork derma files ARE this schema's UI: each Helix
	entry class is re-registered under the Clockwork implementation, so
	framework code that creates these panels gets Clockwork's code. Helix
	methods the framework calls on instances are preserved (merged from
	the Helix control table); where both define a method, Clockwork wins.

	Load order: this file sorts last alphabetically in schema/derma, so
	both the Helix registrations (framework derma) and the Clockwork
	registrations (schema derma) already exist when it runs.

	Kept Helix per operator decision: inventory grid system
	(ixInventory/ixItemIcon and everything the grid uses). Also untouched:
	ixNoticeBar (the schema's Clockwork file already registers that name).
--------------------------------------------------------------------------]]

if (!CLIENT) then return end

-- [Helix class, Clockwork control table name, registration parent]
local REPLACE = {
	{ "ixCharMenu",   "cwCharacterMenu", "DPanel" },
	{ "ixMenu",       "cwMenu",          "DPanel" },
	{ "ixMenuButton", "cwMenuButton",    "DPanel" },
	{ "ixClasses",    "cwClasses",       "EditablePanel" },
	{ "ixBusiness",   "cwBusiness",      "EditablePanel" },
	{ "ixScoreboard", "cwScoreboard",    "EditablePanel" },
	{ "ixSettings",   "cwSettings",      "EditablePanel" },
	{ "ixSpawnIcon",  "cwSpawnIcon",     "SpawnIcon" },
	{ "ixStorageView","cwStorage",       "DFrame" },
}

for _, entry in ipairs(REPLACE) do
	local helixName, cwName, parent = entry[1], entry[2], entry[3]
	local clockworkTable = vgui.GetControlTable(cwName)
	local helixTable     = vgui.GetControlTable(helixName)

	if (!clockworkTable) then
		-- schema derma order is alphabetical; if the Clockwork file is ever
		-- renamed ahead of this one the takeover must not silently skip.
		Error("[ClockworkReplace] missing control table: " .. cwName .. "\n")
	elseif (!helixTable) then
		Error("[ClockworkReplace] missing control table: " .. helixName .. "\n")
	else
		local merged = {}
		-- Clockwork first: wins all collisions
		for k, v in pairs(clockworkTable) do
			merged[k] = v
		end
		-- keep Helix-only methods the framework calls on instances
		for k, v in pairs(helixTable) do
			if (merged[k] == nil) then
				merged[k] = v
			end
		end
		vgui.Register(helixName, merged, parent)
	end
end
