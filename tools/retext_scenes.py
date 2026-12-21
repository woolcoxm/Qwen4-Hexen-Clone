#!/usr/bin/env python3
"""Rewire greybox scenes from inline placeholder materials to the shared
tile_albedo ShaderMaterial .tres set. Idempotent-ish: run once per mapping."""
import re

HUB = "scenes/hub/lantern_spire.tscn"
ORCH = "scenes/realms/orchard_blockout.tscn"

MAPPINGS = {
    HUB: {
        "mat_stone": ("m_flag", "scenes/materials/mat_flagstone.tres"),
        "mat_stone_dark": ("m_ash", "scenes/materials/mat_ashlar.tres"),
        "mat_wood": ("m_planks", "scenes/materials/mat_planks.tres"),
        "mat_npc_cloth": ("m_cloth", "scenes/materials/mat_cloth.tres"),
        "mat_gate_orchard": ("m_gate_o", "scenes/materials/mat_sigil_orchard.tres"),
        "mat_gate_archive": ("m_gate_a", "scenes/materials/mat_sigil_archive.tres"),
        "mat_gate_tundra": ("m_gate_t", "scenes/materials/mat_sigil_tundra.tres"),
        "mat_gate_vineyard": ("m_gate_v", "scenes/materials/mat_sigil_vineyard.tres"),
        "mat_gate_crown": ("m_gate_c", "scenes/materials/mat_sigil_crown.tres"),
    },
    ORCH: {
        "mat_stone_moss": ("m_moss", "scenes/materials/mat_mossystone.tres"),
        "mat_stone_dark_moss": ("m_ash", "scenes/materials/mat_ashlar.tres"),
        "mat_wood": ("m_planks", "scenes/materials/mat_planks.tres"),
        "mat_spore": ("m_spore", "scenes/materials/mat_spore.tres"),
        "mat_rose": ("m_rose", "scenes/materials/mat_rose.tres"),
        "mat_portal_amber": ("m_portal", "scenes/materials/mat_portal_amber.tres"),
    },
}


def rewire(path, mapping):
    with open(path) as f:
        text = f.read()
    new_exts = []
    for old, (eid, tres) in mapping.items():
        needle = 'material_override = SubResource("%s")' % old
        if needle not in text:
            print("  warn: %s not referenced in %s" % (old, path))
            continue
        text = text.replace(needle, 'material_override = ExtResource("%s")' % eid)
        new_exts.append('[ext_resource type="ShaderMaterial" path="res://%s" id="%s"]' % (tres, eid))
    if not new_exts:
        print("  no changes for", path)
        return
    lines = text.split("\n")
    idx = max(i for i, l in enumerate(lines) if l.startswith("[ext_resource"))
    lines[idx + 1:idx + 1] = new_exts
    text = "\n".join(lines)
    n_ext = len(re.findall(r"^\[ext_resource", text, re.M))
    n_sub = len(re.findall(r"^\[sub_resource", text, re.M))
    text = re.sub(r"(^\[gd_scene )load_steps=\d+",
                  lambda m: "%sload_steps=%d" % (m.group(1), n_ext + n_sub + 1),
                  text, count=1, flags=re.M)
    with open(path, "w") as f:
        f.write(text)
    print("  rewired %s (%d ext, %d sub)" % (path, n_ext, n_sub))


for path, mapping in MAPPINGS.items():
    rewire(path, mapping)