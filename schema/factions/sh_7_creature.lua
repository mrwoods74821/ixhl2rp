-- Creature faction: the Barnacle. Whitelist-only (no isDefault), so it only
-- appears for players granted the faction with /pslot-style admin whitelist.
-- Art: materials/vectorerror/factions/creature.png.

FACTION.name = "Creature"
FACTION.description = "A grotesque barnacle, twisted in a Combine biolab and left to fatten in the rafters of City 17. It hangs by a sinewy tongue, patient and blind, dragging the careless up into the dark to be digested slowly. Most citizens learn to watch the ceilings. This one has learned to hunt."
FACTION.color = Color(165, 90, 120)
FACTION.isDefault = false

FACTION.models = {
	"models/barnacle.mdl"
}

FACTION_CREATURE = FACTION.index
