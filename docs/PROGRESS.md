# VESPERFALL — Production Progress

Version ledger convention: `vMAJOR.MINOR.PATCH.BUILD.RELEASE`.
Current tag: **v0.0.0.0.1** (M1 skeleton). Ladder target: ≥ v1.62.0.1.29.
Convention: BUILD = milestone index; MINOR climbs per content/system drop (realm map packs,
system milestones) toward 62 at launch; MAJOR hits 1 when all five realms are playable (M10);
PATCH = fix batches; RELEASE = sequence within a milestone. Each milestone completion gets a tag.

## Milestone log

### M1 — Skeleton ✅ (2026-12-21, tag v0.0.0.0.1)

Delivered:
- Project scaffold + public repo `woolcoxm/Qwen4-Hexen-Clone`; folder layout per brief §0.
- `project.godot`: 30 input actions (kb/mouse + partial gamepad), 6 named physics layers,
  autoload order, godot-sqlite plugin enabled.
- Autoloads: EventBus, AudioManager (bus layout + sfx/music helpers), SaveManager (SQLite),
  Settings (options + presets scaffold + persistence), QuestLog, GameState, DevTools.
- SQLite persistence: `db/schema.sql` baseline (11 tables, FK cascades), migration runner,
  slot CRUD, quicksave/autosave, settings rows. Round-trip verified in smoke test.
- First-person controller: walk/sprint/crouch/jump, step-assist with headroom ray, head bob,
  sprint FOV kick, footstep events, noclip, pending-spawn portal transfers.
- Interaction system: Interactor raycast (layer 5), EventBus focus signals, HUD prompt,
  BaseInteractable + PortalDoor + LanternShrine + NpcStub.
- Greybox hub (Lantern Spire: 5 sigil gates, dais/brazier, lantern posts, forge, shrine, 2 NPC
  stubs) + greybox Drowned Orchard blockout (terrace, flooded walkway stones/planks, cathedral
  silhouette with rose window, biolume mounds, return portal).
- Headless smoke test: 66 checks, PASS, zero errors/warnings.
- Screenshots captured and vision-reviewed (3 iteration rounds): gates un-buried from wall,
  viewmodel reframed, orchard arrival view cleared, capture look-freeze added.
- Docs: DESIGN.md, STORY.md, PROGRESS.md, ASSET_MANIFEST.md written/updated.

Known notes:
- Software GPU (llvmpipe) in this environment → capture runs need long timeouts; perf targets
  deferred to real hardware (M13).
- Desktop mouse noise rotates captured views; `DevTools.freeze_look` guards screenshot runs.
- Gamepad mapping is partial by design (core actions only); full pad pass in M12.

## How to test (M1)

```bash
cd "Hexen Beyond: The Heretic Returns..."
export XDG_DATA_HOME="$PWD/.godot_data"        # keeps user:// (saves) inside the workspace

# 1) import + parse check (expect exit 0, zero ERROR lines)
godot --headless --path . --import

# 2) headless smoke test (expect "SMOKE: PASS (66 checks)", exit 0)
godot --headless --path . res://tests/smoke.tscn

# 3) visual capture (window appears briefly; PNG lands in docs/screenshots/)
VESPERFALL_CAPTURE="docs/screenshots/m1_hub.png" VESPERFALL_CAPTURE_WAIT=4 \
  godot --path . res://scenes/hub/lantern_spire.tscn
VESPERFALL_CAPTURE="docs/screenshots/m1_orchard.png" VESPERFALL_CAPTURE_WAIT=4 \
  godot --path . res://scenes/realms/orchard_blockout.tscn

# 4) play manually
godot --path .            # WASD move, mouse look, Shift sprint, Space jump, Ctrl crouch,
                         # E interact, Esc releases mouse, ` debug overlay, F10 noclip, F11 god
```

Save/load round-trip coverage as of M1: flags (switches/levers), inventory counts, kill log,
quest stages + done flag, dialogue flags, unlocked maps, equipment slots, player stats,
playtime, settings values, slot metadata. Verified by `tests/smoke.gd`.

### M1.5 — Art pass & pipeline directives ✅ (2026-12-21, tag v0.0.0.0.2)

User directives folded in: era fidelity bar, per-biome texture sets (no recycling), ~200-prop
library plan, per-weapon unique VFX identities, animated SVG portals, first-person arms (no player
body model).

Delivered:
- `tools/gen_textures.py`: palette/feature-driven generator → 21 unique textures across 6 biome
  sets + per-realm sigil masks. Hub and Orchard scenes rewired to dedicated sets.
- `scenes/materials/tile_albedo.gdshader` + 15 `.tres` materials (tiling UV scale, emission mask).
- First-person **arms** viewmodel (sleeved forearms + hands, idle sway + bob); player body model
  intentionally nonexistent (FPS).
- Animated SVG pipeline: `tools/gen_svgs.py` (48 frames / 6 biome motifs) →
  `tests/rasterize_svgs.gd` (Godot native SVG rasterizer) → PNG sequences → `PortalDoor` frame
  cycler + `swirl_emit.gdshader`. All five realm gates + hub return portal animate.
- Capture tooling hardened: hybrid frames-or-wallclock budget (llvmpipe-safe), spawn pos/yaw env
  overrides for close-up art checks, `DevTools.freeze_look`.
- Smoke test still PASS (66 checks), import + all capture runs zero errors.

Scope ledger (tracked deliverables):
- **~200 props** scattered per biome via Blender-headless generator (`tools/gen_props.py`, M3):
  kit of ~40 base props × biome variants/tints → scatter rules per map; naming `prop_*`, proxies
  `-col`. First proof-of-pipeline batch lands M3.
- **Per-weapon VFX identities** (M2 Wardbreaker / M5 Oracle+Thornwalker): each weapon gets a unique
  impact/trail/ultimate effect set in `/scenes/vfx` with Low/Med/High/Ultra tiers.
- Biome sets for archive/tundra/vineyard/crown generated, wired when those realms land (M6–M10).

### Perf & launch hardening ✅ (2026-12-21)

User report: 30–50 s load, then lag; controls felt dead. Root causes found by
measurement (note: piping Godot stdout block-buffers it — use `stdbuf -oL` or a
file when timing runs):
1. This host has **no GPU**: Vulkan runs on llvmpipe (software). Forward+ compiles
   hundreds of shader variants on CPU at boot and rasterizes every frame on CPU.
2. **Mesa shader cache was disabled** (read-only `$HOME/.cache`) → every launch
   recompiled all software shaders from scratch.
3. **`$HOME/.local/share` unwritable** in sandboxed shells → `user://` boot errors.
4. At <1 fps, keyboard input is polled once per rendered frame → controls feel
   dead even though the input map is correct.

Fixes shipped:
- `tools/run.sh`: launches with `XDG_DATA_HOME` + `MESA_SHADER_CACHE_DIR` pointed
  inside the project (persistent warm cache; saves stay local; works under locks).
- **Software-GPU auto-detect** in Settings: adapter name containing llvmpipe/softpipe/
  swiftshader → auto-apply **Potato** preset (render scale 0.5, lamp lights hidden,
  directional shadows off). Real GPUs keep Forward+ / High.
- Runtime preset machinery: `Settings.apply_preset()` + `_apply_render_policy()`
  re-applied on every `EventBus.map_changed` (full §9 option suite lands in M11).
- Instrumentation: `VESPERFALL_PERF=1` prints boot ms + per-second fps;
  `VESPERFALL_SELFCHECK=1` drives a synthetic W key and asserts movement, proving
  the input chain end-to-end in the exact launch configuration.

Measured (hub scene, llvmpipe): boot-to-scene **1053 ms** (was 30–50 s), steady
state **30–35 fps** at Potato/0.5 scale on software rendering. Smoke test grew a
synthetic-W movement check: 97/97 PASS, zero errors.

### M2 — Combat core ✅ (2026-12-21, tag v0.0.0.2.1)

- **M2a foundation**: HealthComponent (damage/heal/stagger/hit-stop freeze in real-time ticks),
  juice_camera (kick/shake/roll springs), directional damage wedge (`damage_dir.gd`), request_damage
  routing through block/parry mitigation on the player.
- **M2b Wardbreaker kit** (data-driven, `data/weapons/wardbreaker.json`): Oath-Bulwark Gauntlet
  (bash + block/parry window), Vesperfall Greathammer (3-hit chain + charged smash), Votive
  Chain-Flail (wide sweep + spin), Breaking Oath ultimate (ground-shatter ring). Cone-sweep hit
  resolution vs physics layer 3; knockback/stagger/hit-stop per weapon; unique VFX scene per weapon
  (`scenes/vfx/vfx_*`); motif briefs enforce the uniqueness doctrine.
- **M2c enemies**: BaseEnemy FSM (IDLE/PATROL/ALERT/CHASE/ATTACK/STAGGER/DEAD) + NavigationAgent3D
  (direct-steer fallback until M6 navmeshes), LOS raycast vision, alert propagation to allies,
  telegraph lights, leap (hound) and projectile (wailer sonic ring) attacks, death dissolve VFX +
  bestiary record. Ashkin / Hollow Hound / Wailer scenes with distinct silhouettes; four placed in
  the orchard blockout for live verification.
- **M2d HUD v1**: SVG-framed ember/mana vials with clipped vertical fills (`assets/svg/hud/*` →
  rasterized), weapon name + charge/cooldown readout, numeric vitals, crosshair, prompt, damage
  wedge. Vision-verified: wedge arcs toward hit source; vials track health.
- **M2e verification**: smoke 97/97 PASS zero errors (incl. synthetic-W movement, FSM escalation,
  knockback, death/bestiary, block mitigation); captures `m2_hud_vials.png`, `m2_combat_demo.png`
  vision-reviewed and iterated (eye slits, AI freeze flag for clean tableaux, deterministic
  `VESPERFALL_CAPTURE_AT`).

Version ledger note: BUILD slot now tracks milestone index (M2 → v0.0.0.2.x).

### M3a — Blender-headless pipeline proof ✅ (2026-12-21)

- `tools/gen_props.py` runs under `blender --background --python`: builds era-chunky primitive
  kits per prop, tints/jitters per biome palette, emits one `.glb` per prop with an embedded
  `-col` convex proxy. First batch: lantern_post, brazier, crate, barrel, bookstack, rune_stele ×
  {hub, orchard} = 12 glbs (36–514 tris each).
- `scripts/core/prop_scatter.gd`: seeded scatter, ray ground-snap onto World geometry, StaticBody
  wrapper with BoxShape collision derived from the proxy AABB; proxy hidden after wrap.
- Godot side verified: smoke imports a kit glb headless (mesh nodes + `-col` presence checks),
  `VESPERFALL_SCATTER=1` demos placements; captures `m3_props_hub/orchard.png` vision-reviewed —
  kits read correctly in both biomes (one fix: wrapper bodies were never added to the scene).
- Toolchain facts: Blender 5.3.1 headless + glTF addon confirmed working here; Godot 4.8 imports
  the exports without warnings.

### M3b — Art/VFX vertical slice pass 1 ✅ (2026-12-21)

- **Style guide scene** (`scenes/tools/style_guide.tscn`, captured `m3_style_guide.png`): six-realm
  palette swatches, 1.8 m player capsule + 1 m metro cube scale reference (1 unit = 1 m), omni/spot
  light-rig sample. Known limitation: upper swatch rows need board-layout polish — folded into M3c.
- **Orchard atmosphere pass** (`m3_orchard_slice.png`, vision-verified): simple fog (density/depth
  curve probed against this Godot build's real property names), subtle glow, three additive god-ray
  shaft planes, spore-drift + water-mist GPUParticles3D layers in group `fx_env` scaled by preset
  particle tier, scrolling-caustics water shader (`water_surface.gdshader` + orchard water texture).
- **Enemy animation stubs** in BaseEnemy: procedural sway (torso bob, hound leg scuttle, wailer bell
  sway) until M6 Blender rigs replace them.
- Lesson logged: Godot `PlaneMesh` is **horizontal by default** — vertical quads need +90° X rotation
  (bit me on shafts and swatch boards).
- Smoke still 102/102 PASS, zero errors; all capture runs exit-clean.

## Next up — M3 (Art/VFX vertical slice)

Blender-headless pipeline proof (`tools/gen_props.py` first kit batch toward the ~200-prop plan),
Orchard slice with final materials/lighting/fog/particles, animated enemy pass, graphics settings
menu v1, style-guide screenshot verification before any further realm art.