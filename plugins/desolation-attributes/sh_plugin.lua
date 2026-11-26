local PLUGIN = PLUGIN

PLUGIN.name = "Desolation Attributes"
PLUGIN.author = "Mr. Woods"
PLUGIN.description = "Desolation attribute systems."

-- leveling core + server mechanics live outside the auto-included dirs
ix.util.Include("sh_leveling.lua")
ix.util.Include("sv_leveling.lua")