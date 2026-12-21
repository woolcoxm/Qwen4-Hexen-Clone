// Fullbright emission surface for animated-SVG portal swirls.
// albedo_tex is fed the current SVG frame by PortalDoor's frame cycler;
// frames are pre-rasterized PNGs (tests/rasterize_svgs.gd), never parsed at
// runtime. emit_strength drives the bloom-less 2005-era fullbright look.
shader_type spatial;
render_mode cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap;
uniform float emit_strength = 2.0;
uniform vec3 base_tint = vec3(0.02);

void fragment() {
	vec4 tex = texture(albedo_tex, UV);
	ALBEDO = base_tint;
	EMISSION = tex.rgb * emit_strength;
	SPECULAR = 0.0;
	ROUGHNESS = 1.0;
}