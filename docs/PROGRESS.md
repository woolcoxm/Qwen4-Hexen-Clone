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

## Next up — M2 (Combat core)

Wardbreaker full kit (shield-bash gauntlet, greathammer, chain-flail + Breaking Oath ultimate),
BaseEnemy + Ashkin / Hollow Hound / Wailer, damage/health/stagger, hit-stop + camera juice,
HUD v1 (ember vials, ammo/charge), line-based dev console, directional damage indicators.