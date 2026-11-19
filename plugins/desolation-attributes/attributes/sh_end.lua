-- Endurance repurposed from the stamina plugin's "how long you can run"
-- into damage resilience: how much punishment you can take. this file
-- overrides the helix stamina plugin's definition (gamemode plugins load
-- after helix plugins, and LoadFromDir reuses the existing attribute table).
ATTRIBUTE.name = "Endurance"
ATTRIBUTE.description = "How much damage you can withstand. Increases your damage resistance."
ATTRIBUTE.levelHint = "Level up by taking damage."