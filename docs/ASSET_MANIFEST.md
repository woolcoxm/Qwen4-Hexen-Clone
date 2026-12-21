# VESPERFALL — Asset Manifest

Status vocabulary: **blockout** (greybox placeholder) → **final** (shipped-quality) → **polished**
(post-pass: LODs, baked AO, trim-sheet UVs, particle tiers). Era target: early-2005 fidelity
(DESIGN.md §10) — 512–1024 px hand-painted sets, chunky silhouettes, fullbright accents.

Naming: `env_` environment, `prop_` props, `chr_` characters, `wpn_` weapons, `vfx_` effects,
`tex_<biome>_<role>_<size>` textures, `swirl_<biome>` animated-SVG motifs. Collision proxies
`-col` / `-convcol`. Exports `.glb` to `/assets/models`, animations as separate clips.
LODs LOD0/1/2 for characters and large props.

## Hard rules (user directives, 2026-12-21)

1. Early-2005-era fidelity; iterate on screenshots until the bar passes.
2. Each area = its own biome + texture set. **No texture file may be shared between biomes.**
3. ~200 props scattered through the world (lamps et al.), generated in Blender, unique per biome.
4. Per-weapon unique VFX/effects identities; weapons must look like no other weapon in the world.
5. Animated SVGs for portals and select UI/plate art (sources in `assets/svg/`).
6. Player has no body model — first-person arms only.

## Procedural source-of-truth generators

| Generator | Output | Status |
|---|---|---|
| tools/gen_textures.py | 21 biome textures (hub×4, orchard×3, archive×3, tundra×2, vineyard×2, crown×2, sigils×5) | working |
| tools/gen_svgs.py | 48 SVG frames / 6 biome portal motifs | working |
| tests/rasterize_svgs.gd | SVG → PNG frame sequences (assets/textures/svg_frames/) | working |
| tools/gen_props.py | Blender-headless prop kit (M3) | planned |
| tools/retext_scenes.py | scene material rewiring helper | working (one-shot per mapping) |

## Inventory

| Asset | Path | Type | Status | Notes |
|---|---|---|---|---|
| Hub biome set (flagstone/ashlar/timber/cloth) | assets/textures/tex_hub_* | texture | final-placeholder | 512/256 tileable, era grain |
| Orchard biome set (rotstone/rotwood/spore) | assets/textures/tex_orchard_* | texture | final-placeholder | moss/drip/spore features |
| Archive/tundra/vineyard/crown sets | assets/textures/tex_<biome>_* | texture | generated, unwired | plug in at M6–M10 |
| Per-realm sigil masks | assets/textures/tex_sigil_*_256.png | texture | final-placeholder | glow-mask red channel |
| Portal swirl SVG sources + frames | assets/svg/, assets/textures/svg_frames/ | vfx/ui | working | 8-frame loops, per-biome motifs |
| Tile/swirl shaders + 17 materials | scenes/materials/ | material | working | tiling UV, emission mask, fullbright |
| Greybox hub (gates, dais, posts, forge, shrine, NPCs) | scenes/hub/lantern_spire.tscn | env blockout | blockout→textured | surfaces textured; geometry still kitbash |
| Greybox Orchard slice | scenes/realms/orchard_blockout.tscn | env blockout | blockout→textured | orchard biome set wired |
| First-person arms viewmodel | scenes/player/player.tscn | wpn blockout | blockout | sleeves+hands; class arms replace in M2/M5 |
| M1 verification screenshots | docs/screenshots/m1_*.png (4) | reference | — | vision-reviewed each pass |
| Ashkin / Hollow Hound / Wailer scenes | scenes/actors/*.tscn | chr blockout | blockout | distinct silhouettes; coal-slit eyes; flat era materials, textured in M3+ |
| Sonic ring projectile | scenes/actors/sonic_ring.tscn | vfx/actor | blockout | fullbright cyan disc |
| Death dissolve VFX | scenes/vfx/vfx_death_dissolve.tscn | vfx | final-placeholder | rising ash particles + glow flash |
| Weapon VFX stubs ×4 | scenes/vfx/vfx_{bash,hammer,flail,oath}*.tscn | vfx | final-placeholder | ring mask tinted per weapon + burst + flash; identity layer per weapon |
| HUD vial SVG frames + fills | assets/svg/hud/*, tex_hud_*_fill_32x64.png | ui | final-placeholder | SVG source of truth; clipped vertical fill |
| Prop kit v1: 6 props × hub/orchard | assets/models/props/prop_*_{hub,orchard}.glb | prop blockout | blockout | Blender-headless tools/gen_props.py; 36–514 tris chunky era shapes; `-col` proxies inside each glb; LOD1/2 + textures in M3b |
| PropScatter tooling | scripts/core/prop_scatter.gd | tool | working | deterministic seeded scatter, ray ground-snap, StaticBody wrap with AABB collision from `-col` proxy (hidden after wrap) |
| Style guide reference scene | scenes/tools/style_guide.tscn | tool/reference | functional | palettes + scale + light rig verified on camera; swatch board layout polish queued with M3c |
| Orchard atmosphere set | fog/glow env, 3 shaft planes, 4 fx_env particle layers, water_surface.gdshader + tex_orchard_water_256 | vfx/material | final-placeholder | god-ray shafts + fog vision-verified in m3_orchard_slice.png |
| Light shaft gradient texture | assets/textures/tex_vfx_shaft_128x256.png | texture | final-placeholder | additive-blend vertical gradient |
| M3 screenshots | docs/screenshots/m3_{style_guide,orchard_slice,props_hub,props_orchard}.png | reference | — | vision-reviewed; PlaneMesh-horizontal lesson logged |
| M2 verification screenshots | docs/screenshots/m2_*.png (3) | reference | — | wedge direction + combat tableau vision-verified |

## Prop library plan (~200, M3)

Blender-headless kit: lamps/lanterns, braziers, crates, barrels, books/parchment stacks, bone
piles, ice shards, vine tendrils, rune steles, banners, presses, bells, wells, signposts — each
base prop × biome variant (tint/material/decay) to reach ~200 scattered placements across hub +
5 realms; deterministic scatter seeds stored per map in data/. Every prop gets a `-col` proxy and
LOD1/2 where large. Weapons (M2/M5) follow the uniqueness doctrine: motif brief written before
modeling; view-models 8–12k tris, world models with LODs.

## Blender/MCP note

No Blender MCP server is connected in this environment; identical pipeline via headless
`blender --background --python tools/<gen>.py`. Godot side: text-authored scenes/scripts + headless
runs/screenshots (DESIGN.md §11).