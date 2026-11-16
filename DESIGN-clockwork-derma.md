# DESIGN — Clockwork Derma UI for ixhl2rp (Helix)

Status: built, static-gated; in-game load test pending (next GMod launch, Elijah's call).

## Goal
Port the Clockwork framework's Derma UI (the 29 files in `~/Downloads/clockwork/framework/derma`,
CloudSixteen license headers intact) into this Helix schema so the Clockwork UI replaces Helix's
where Helix has the equivalent screen. Character menu is the flagship: horizontal top button bar,
title centered (this file's original task, now folded into the full Clockwork layout).

## Architecture
- `schema/derma/` — the 29 Clockwork files, verbatim, Clockwork names kept (`cw*` registrations;
  the set is self-contained). They land under Helix's filename where Helix has the counterpart
  (character/menu/menubutton/inventory/storage/scoreboard/settings/business/classes/spawnicon/
  voice/attribute) and register under Clockwork's own names so Helix registrations never collide.
- `schema/libs/cl_clockwork_compat.lua` — implements exactly the `Clockwork.*` surface the panels
  call (full static audit). `[PORTED]` bodies verbatim from Clockwork's own sources (kernel 19+,
  option 5+, fonts, theme, plugin, lang incl. global `T`, datastream→netstream signature adapter,
  registry accessors). `[ADAPTER]` items are documented individually in-file:
  - Registries backed by Helix: class→`ix.class.list`, faction→`ix.faction.indices`,
    character→`ix.char.loaded`, item→`ix.item.stored`, attribute(s)→`ix.attributes.list`
    (populated at `InitializedSchema` — loader order guarantees registries fill first).
  - Clockwork-only data systems stay empty (quiz, donations, directory, crafting, setting,
    system, menu/MenuItems, cooldown, trait): panels load, open, render empty lists. Agreed scope.
  - Player-meta helpers whose originals live outside the ported tree: `HasAnyFlags`→true
    (Clockwork admin flags), `PlaySound`→option sound, `GetSharedVar("Cash")`→`GetMoney()`.
  - `Player:HasInitialized()` — Clockwork's per-player init flag, Helix equivalent = local
    character known.
- `schema/derma/cl_ixcharmenu.lua` — this session's earlier Helix-panel override (top bar,
  centered title) renamed so the Clockwork file keeps `cl_character.lua`; still effective
  (schema derma loads after framework derma; `vgui.GetControlTable` mutation pattern).
- Loader order verified: schema libs load before schema derma; schema derma loads after core derma.
- GMod ships the `icon16/*` set natively; desolation content covers the schema's own icons —
  no asset copy needed.

## Honest boundaries (agreed)
- Server round-trips: netstream receivers registered for parity; the Helix server sends no
  Clockwork messages, so receivers stay quiet. Data-producing RPCs do nothing server-side.
- Fonts created once at schema init from Clockwork's theme definitions (no rescale on
  resolution change).
- Clockwork's language files contain none of the panels' keys either — lookups fall through to
  the library's own fallbacks, same as real Clockwork.

## Gates (this pass)
- Static resolver: every `Clockwork.*` call in the 33 panel files + compat resolves to the compat
  layer or verified native/Helix meta method. CLEAN.
- `luac5.1 -p` on all 34 files: zero non-dialect errors; remaining failures are only on GMod's
  `!` operator lines (stock parser, GMod accepts them).
- `netstream.Start(player, name, ...)` signature matched; datastream adapter injects
  `LocalPlayer()` for the panels' two-arg `(name, data)` calls.

## Next
In-game load test on next launch (no errors in console on schema load; open each panel).
If Clockwork-only panels need data later, that's provider plugins in the schema — separate work.
