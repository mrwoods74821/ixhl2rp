-- Stamina description override: reflects the desolation leveling effect
-- (max stamina only). the base stamina plugin's OnSetup adds run speed per
-- point; clear it so stamina only affects how long you can run.
-- effect is the white tooltip line; description is the amber flavor text.
ATTRIBUTE.name = "Stamina"
ATTRIBUTE.description = "How long you can keep running."
ATTRIBUTE.effect = "INCREASES MAXIMUM STAMINA"
ATTRIBUTE.OnSetup = nil
