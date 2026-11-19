PLUGIN.name = "Unconscious"
PLUGIN.author = "Mr. Woods"
PLUGIN.description = "Knockout system: black screen, UNCONSCIOUS title, wake-up timer. First trigger: fatigue hitting zero."

ix.config.Add("unconsciousDuration", 60, "Seconds a knockout lasts.", nil, {
	data = {min = 5, max = 600},
	category = "unconscious"
})

ix.config.Add("unconsciousWakeFatigue", 25, "Fatigue restored on waking (not enough to feel rested).", nil, {
	data = {min = 1, max = 99},
	category = "unconscious"
})

ix.unconscious = ix.unconscious or {}

-- plugin-root extras are not auto-included by helix; load them explicitly
ix.util.Include("sv_unconscious.lua")