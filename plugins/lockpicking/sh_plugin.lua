local PLUGIN = PLUGIN

PLUGIN.name = "Lockpicking"
PLUGIN.author = "Mr. Woods"
PLUGIN.description = "Skyrim-style lockpicking for locked doors. Ported from Exho's DarkRP Skyrim Lockpick (Workshop 3665127890)."

ix.config.Add("lockpickBreakTime", 0.3, "Seconds of turning the cylinder at a wrong angle before the pick breaks.", nil, {
	data = {min = 0.05, max = 3, decimals = 2},
	category = "lockpicking"
})

ix.config.Add("lockpickTolerance", 10, "Degrees of slack around the lock's sweet spot.", nil, {
	data = {min = 1, max = 45},
	category = "lockpicking"
})

ix.config.Add("lockpickBreakChance", 50, "Percent chance a failed turn snaps the lockpick.", nil, {
	data = {min = 0, max = 100},
	category = "lockpicking"
})

ix.config.Add("lockpickReach", 32, "How close (in units) you must stay to the door while picking.", nil, {
	data = {min = 32, max = 256},
	category = "lockpicking"
})

ix.lockpick = ix.lockpick or {}

-- plugin-root extras are not auto-included by helix; load them explicitly
ix.util.Include("sv_lockpick.lua")