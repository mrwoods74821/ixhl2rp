-- Stamina description override: reflects the desolation leveling effect
-- (max stamina) plus the base OnSetup run-speed bonus, which stays intact
-- because LoadFromDir reuses the existing attribute table.
-- levelHint is shown separately from the description in the attributes menu.
ATTRIBUTE.name = "Stamina"
ATTRIBUTE.description = "How long you can keep running. Increases your maximum stamina and running speed."
ATTRIBUTE.levelHint = "Level up by sprinting."