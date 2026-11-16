# DESIGN — Clockwork Derma UI for ixhl2rp (Helix)

Status: built, static-gated; in-game load test pending (next GMod launch, Elijah's call).

## Goal
Port the Clockwork framework's Derma UI (the 29 files in `~/Downloads/clockwork/framework/derma`,
CloudSixteen license headers intact) into this Helix schema so the Clockwork UI replaces Helix's
where Helix has the equivalent screen. Character menu is the flagship: horizontal top button bar,
title centered (this file's original task, now folded into the full Clockwork layout).

## Architecture
- **Takeover:** `schema/derma/cl_zclockworkreplace.lua` (loads last in the schema derma dir)
  re-registers each Helix entry class with the Clockwork implementation table
  (merge: Clockwork methods win; Helix-only methods the framework calls on
  instances are kept). Pairs: ixCharMenu←cwCharacterMenu, ixMenu←cwMenu,
  ixMenuButton←cwMenuButton, ixClasses←cwClasses, ixBusiness←cwBusiness,
  ixScoreboard←cwScoreboard, ixSettings←cwSettings, ixSpawnIcon←cwSpawnIcon,
  ixStorageView←cwStorage. Clockwork's cl_noticebar already registers
  ixNoticeBar directly.
- **Kept Helix per operator decision: the inventory grid system**
  (ixInventory/ixItemIcon and everything the grid uses — Clockwork's own
  inventory system has no Helix data provider).
- `schema/derma/` — the 29 Clockwork files, verbatim, Clockwork names kept;
  they land under Helix's filename where Helix has the counterpart. The
  panels capture `local Clockwork = Clockwork;` at file scope, so the compat
  layer MUST define Clockwork as a GLOBAL (it does; loader order verified:
  schema libs (line 43) include before schema derma (line 49) in sh_plugin.lua).
- `schema/libs/cl_clockwork_compat.lua` — the Clockwork.* surface: ~150
  [PORTED] bodies extracted nesting-aware from Clockwork's own sources
  (block-depth tracking; strings/comments protected — the first version used
  a naive line scan that corrupted every function containing a loop).
  [ADAPTER]s documented in-file.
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
