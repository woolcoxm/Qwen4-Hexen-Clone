# VESPERFALL — Design & Architecture

Original IP. Hub-based dark fantasy first-person action RPG. Godot 4.x / GDScript + Blender.
Fully offline: no cloud, no accounts, no telemetry.

## 1. Pillars

- **KISS**: small focused scripts, composition over inheritance, signals for decoupling.
- **Autoloads only**: EventBus, GameState, SaveManager, AudioManager, Settings, QuestLog (+ DevTools, dev-only).
- **Data-driven**: everything tunable lives in `/data` (JSON today; Resources where editors help).
- **Hub as anchor**: the Lantern Spire is the narrative + gameplay return point between realms.
- **Keys & puzzles are the skeleton**: sigil keys, switch sequences, lever mazes, water levels,
  mirror beams, class-gated shortcuts. Every realm ships a puzzle dependency graph + validator.

## 2. Folder layout

```
/scenes/{hub,realms,actors,weapons,ui,vfx}   # small instanced scenes
/scripts/{autoload,player,interact,core,debug,...}
/data                                        # weapons, spells, enemies, items, dialogue,
                                             # quests, loot tables, graphics presets, maps.json
/assets/{models,textures,audio,anim}         # Blender exports (.glb) + baked textures
/db                                          # schema.sql + migrations/*.sql (plain SQL)
/docs                                        # DESIGN / STORY / PROGRESS / ASSET_MANIFEST
/tests                                       # headless smoke test + future validators
/tools                                       # generators, puzzle-graph validator
/addons                                      # vendored GDExtensions (godot-sqlite)
```

## 3. Autoload contracts

| Autoload | Responsibility | Talks to |
|---|---|---|
| EventBus | every cross-system signal (flags, map changes, saves, combat, quests, footsteps, settings) | nobody (pure hub) |
| AudioManager | bus layout Master/Music/SFX/Voice/Ambient/UI, music state, 2D/3D sfx helpers | EventBus (settings volumes) |
| SaveManager | SQLite via godot-sqlite; raw SQL; schema + migrations; slots; settings rows | GameState, QuestLog, EventBus |
| Settings | options dict + presets, persistence, immediate side effects (volumes, vsync, fps cap) | SaveManager, AudioManager |
| QuestLog | quest stages, decision/dialogue flags | EventBus |
| GameState | run truth: class, stats, flags, inventory, equipment, bestiary, secrets, maps, playtime | EventBus |
| DevTools | noclip/god, debug overlay, screenshot capture hook, cheats (dev-only) | everything read-only + cheats |

Load order in `project.godot` matters: EventBus → AudioManager → SaveManager → Settings →
QuestLog → GameState → DevTools.

## 4. Persistence (SQLite via godot-sqlite GDExtension)

- `db/schema.sql` = baseline for fresh installs (schema v1). Upgrades are plain `.sql` files in
  `db/migrations/NNNN_name.sql`, applied in numeric order by `SaveManager._migrate()`.
- Tables: `meta`, `save_slot`, `player_stats`, `flag_state` (realm:key switches/levers/doors),
  `kill_log`, `inventory_item`, `quest_state`, `dialogue_flag`, `unlocked_map`, `secret_found`,
  `equipment_slot`, `settings`. Foreign keys cascade on slot delete.
- Slot layout: 0 = quicksave (F5/F9), 1 = autosave (shrines + hub), 2+ = manual slots with
  screenshot paths (M11).
- Non-string values are JSON-encoded in TEXT columns (`_enc`/`_dec` helpers).
- All writes use `query_with_bindings` — no string interpolation of user data.

## 5. Input map (kb/mouse + partial gamepad; full pad pass in M12)

Move WASD/arrows/left-stick · jump Space/A · crouch Ctrl/B · sprint Shift/L1-ish(6) ·
interact E/X · lantern F · attack LMB/RT · secondary RMB/LT · quick spell Q · reload R ·
ultimate V · weapon slots 1-5 · wheel cycle · pause Esc/Start · map M · journal J ·
inventory Tab · quicksave F5 · quickload F9 · FPS overlay F3 · photo mode P (M11) ·
dev console ` (overlay), F10 noclip, F11 god (DevTools).

## 6. Physics layers

1 World · 2 Player · 3 Enemy · 4 Projectile · 5 Interactable · 6 Trigger.
Player body: layer 2, mask 1. Interactables: Area3D on layer 5, monitorable, found by the
Interactor's forward ray (3 m).

## 7. Scene conventions

- `BaseInteractable` (Area3D, layer 5) + subclasses: `PortalDoor` (scene change + spawn transfer
  via `GameState.pending_spawn`), `LanternShrine` (heal + autosave), `NpcStub` (M4 dialogue).
- Maps register in `data/maps.json` (id, scene, realm, name, spawns). `MapRegistry` is the single
  reader; portals, DevTools teleport, smoke test and the future auto-map all use it.
- Every map scene owns a `SpawnPoints/Node3D` with named markers; players honor
  `GameState.pending_spawn` on `_ready`.
- Greybox first (CSG/boxes), kitbash art replaces mesh+material sub-resources per M3 pipeline.

## 8. Player controller (M1 state)

CharacterBody3D capsule (r0.35 h1.8), eye 1.62 / crouch 1.05, walk 5.0 / sprint 7.6 / crouch 2.4,
accel-grounded lerp + air control, jump 4.9, step-assist ≤0.55 m with headroom ray, head bob +
sprint FOV kick (+6°), footstep events (surface types from M6), noclip via DevTools.
Ledge mantle polish, swim, ladder and class movement perks land in M2/M5/M6.

## 9. Combat feel roadmap (M2)

Hit-stop, camera kick, screen shake, directional damage indicators, stagger/flinch, gib toggle;
Wardbreaker block/parry; weapons LMB/RMB/Q/1-5/wheel/R per brief §3.

## 10. Art direction — USER-DIRECTED ERA TARGET (2026-12-21)

**Assets must read "early 2005-ish"**: low-to-mid poly chunky silhouettes, 512–1024 px hand-painted
textures with visible tiling, fullbright/emissive accents, baked-feel lighting, heavy fog to hide
budget, PS2/Xbox-class shapes. Reference mood: Doom 3 / Oblivion / F.E.A.R. era, not modern PBR
photoreal. Every captured screenshot is inspected with vision and iterated until it passes this bar.
Realm palettes (brief §5) still govern hue; the era governs fidelity. Hub: lantern amber vs twilight
blue, brightening with progress.

**Biome texture sets — no recycling (USER DIRECTIVE 2026-12-21):** each area is its own biome with
its own texture set produced by `tools/gen_textures.py` (palette + feature-driven; shared algorithm,
unique assets). Sets so far: `tex_hub_*` (flagstone/ashlar/timber/cloth), `tex_orchard_*`
(rotstone/rotwood/spore); sets for archive/tundra/vineyard/crown are generated and ready for M6–M10
plug-in. A texture file may never be referenced by two biomes.

**Animated SVGs (USER DIRECTIVE 2026-12-21):** portal swirls and select UI/plate art are authored as
real `.svg` sources in `assets/svg/` (8-frame loops, one motif per biome), pre-rasterized to PNG
frame sequences by `tests/rasterize_svgs.gd` (Godot's native SVG loader), then cycled at runtime by
`PortalDoor`'s frame timer through `swirl_emit.gdshader`. The game never parses SVG at runtime.

**Weapon uniqueness doctrine (USER DIRECTIVE 2026-12-21):** every weapon in VESPERFALL must have a
one-of-a-kind silhouette and design language — "no other weapon in the world" looks like it. No
stock sword/dagger/hammer archetypes; each of the 15 class weapons (+3 ultimates) gets a written
motif brief before modeling (e.g., Wardbreaker's shield-bash gauntlet = oath-plate bulwark with
reliquary knuckle; greathammer = cathedral-bell head on a bound-spine haft; chain-flail = censer-head
with votive chain). Enforced in the Blender generator design brief per weapon (M2/M5).

## 11. Pipeline notes (this environment)

- No Godot/Blender MCP servers are connected here; the identical pipelines run headless:
  scenes/scripts authored as text, `godot --headless` for smoke/import, `blender --background
  --python` for model/rig/animation/export work (M3+), screenshots via DevTools capture hook.
- GPU here is **llvmpipe (software Vulkan)**: renders correctly but slowly; first-frame shader
  compiles can take a minute — use generous timeouts for capture runs. Perf targets (60 FPS High /
  120+ Medium) must be validated on real hardware in M13.
- Sandbox blocks `~/.local/share`; CLI runs set `XDG_DATA_HOME=$PWD/.godot_data` so `user://`
  stays inside the workspace (gitignored).
- Screenshot runs freeze mouse-look (`DevTools.freeze_look`) so desktop mouse noise can't rotate
  the captured camera.
- **Launch via `tools/run.sh`**: pins `XDG_DATA_HOME` + `MESA_SHADER_CACHE_DIR` into the project so
  read-only/sandboxed homes still boot (and the software shader cache persists between runs).
- **Software-GPU auto-detect**: llvmpipe/softpipe/swiftshader adapters auto-apply the Potato preset
  at boot; real GPUs keep Forward+ with the saved preset. Perf probes: `VESPERFALL_PERF=1`,
  `VESPERFALL_SELFCHECK=1`.

## 12. Debug tooling (built so far / planned)

Built: noclip (F10), god flag (F11), overlay (dev console `), teleport-to-map / set-flag /
give-item APIs, headless smoke test (`tests/smoke.tscn`), screenshot capture hook.
Planned: line-based console (M2), puzzle-graph viewer + solvability validator (M4/M6), benchmark
scene (M11), FPS/GPU/VRAM overlay hardening (M11).