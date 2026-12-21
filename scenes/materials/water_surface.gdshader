// Orchard water surface: scrolling caustic albedo, translucent, faint bio-glow.
// Era approach: flat animated texture instead of heavy refraction/tessellation.
shader_type spatial;
render_mode blend_mix, cull_back;

uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform vec4 uv_scale = vec4(4.0, 4.0, 0.0, 0.0);
uniform vec2 scroll = vec2(0.021, 0.013);
uniform vec3 glow_tint = vec3(0.05, 0.2, 0.18);

void fragment() {
	vec2 uv = UV * uv_scale.xy + uv_scale.zw + TIME * scroll;
	vec4 tex = texture(albedo_tex, uv);
	ALBEDO = tex.rgb;
	ALPHA = tex.a;
	EMISSION = glow_tint * tex.r;
	SPECULAR = 0.4;
	ROUGHNESS = 0.25;
}