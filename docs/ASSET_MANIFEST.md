# VESPERFALL — Asset Manifest

Status vocabulary: **blockout** (greybox placeholder) → **final** (shipped-quality) → **polished**
(post-pass: LODs, baked AO, trim-sheet UVs, particle tiers). Era target: early-2005 fidelity
(DESIGN.md §10) — 512–1024 px hand-painted PBR-ish sets (albedo/normal/ORM), chunky silhouettes.

Naming: `env_` environment, `prop_` props, `chr_` characters, `wpn_` weapons, `vfx_` effects.
Collision proxies: `-col` (simple) / `-convcol` (convex hull). Exports: `.glb` to `/assets/models`,
animations as separate clips. LODs: LOD0/1/2 for characters and large props.

## Current inventory (M1)

| Asset | Path | Type | Status | Notes |
|---|---|---|---|---|
| Greybox hub courtyard + walls | scenes/hub/lantern_spire.tscn | env blockout | blockout | 42×42 m, step-assist dais |
| Five sigil gates (teal/orange/cyan/crimson/violet) | scenes/hub/lantern_spire.tscn | env+interactable | blockout | emissive placeholder doors; PortalDoor logic live |
| Brazier + lantern posts + shrine pedestal | scenes/hub/lantern_spire.tscn | prop blockout | blockout | omni lights stand in for M3 baked/lightmapped pass |
| Forge station, NPC capsule stubs ×2 | scenes/hub/lantern_spire.tscn | prop/chr blockout | blockout | NpcStub dialogue lines canned until M4 |
| Orchard terrace + flooded walkway | scenes/realms/orchard_blockout.tscn | env blockout | blockout | shallow water plane, stones/planks |
| Cathedral silhouette + rose window | scenes/realms/orchard_blockout.tscn | env blockout | blockout | fill light added for column read |
| Biolume mounds ×5 | scenes/realms/orchard_blockout.tscn | prop blockout | blockout | spore-emissive; M3 swaps to GPUParticles + sway shader |
| Return portal (hub gate) | scenes/realms/orchard_blockout.tscn | env+interactable | blockout | amber emissive panel |
| First-person viewmodel stub | scenes/player/player.tscn | wpn blockout | blockout | tilted held-object box; class arms replace in M2/M5 |
| Placeholder materials (stone/wood/brass/emissives/water/spore) | inline sub-resources | material | blockout | replaced by trim-sheet PBR sets per realm in M3 |
| M1 verification screenshots ×2 | docs/screenshots/m1_*.png | reference | — | vision-reviewed; era/colour bar documented |

## Planned pipeline (M3 onward)

1. **Style guide scene first** (Blender, headless via `blender --background --python`): palette
   swatches per realm, material library, trim sheets, lighting reference, scale reference
   (1 unit = 1 m, player height 1.8 m). Screenshot-verify before any realm art.
2. Modular kits per realm (walls/arches/pillars/stairs/bridges/windows/set pieces) + unique hero
   props; kitbash via glTF scenes. Blockout already exists for hub + orchard slice → replace,
   don't redesign.
3. Characters: enemies ~10–20k tris, bosses ~6–10k, heroes ~30k; full rigs + facial expressions
   for NPC portraits; shared skeletons where possible; AnimationTree state machines; root motion
   for lunges/dodges; animation events for hit frames/footsteps/VFX/sound.
4. Textures: 512–1024 px sets (era target), trim sheet + tileables + vertex-colour variation,
   baked AO from high-poly where valuable.
5. VFX library in /scenes/vfx with Low/Med/High/Ultra tiers (particle-count + feature multipliers
   from graphics settings).
6. Update this manifest per milestone; every asset row gets a status change at commit time.

## Blender/MCP note

No Blender MCP server is connected in this environment; the same pipeline runs via headless
`blender --background --python tools/<generator>.py` scripts (procedural generators for rocks,
trees, columns, books, bones per brief §11.6). Godot side: text-authored scenes/scripts + headless
runs/screenshots (DESIGN.md §11).