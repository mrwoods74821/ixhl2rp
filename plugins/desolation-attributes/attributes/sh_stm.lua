-- Stamina description override: reflects the desolation leveling effect
-- (max stamina) plus the base OnSetup run-speed bonus, which stays intact
-- because LoadFromDir reuses the existing attribute table.
-- effect is the white tooltip line; description is the amber flavor text.
ATTRIBUTE.name = "Stamina"
ATTRIBUTE.description = "How long you can keep running."
ATTRIBUTE.effect = "INCREASES MAXIMUM STAMINA AND RUNNING SPEED"
