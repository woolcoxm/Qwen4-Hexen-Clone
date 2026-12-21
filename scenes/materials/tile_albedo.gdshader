// Tiled albedo material for VESPERFALL greybox→texture pass.
// UV0 scaled by uv_scale.xy (+offset .zw) so primitive meshes tile like
// early-2005 era kitbash. Red channel of the texture doubles as an emission
// mask tinted by emit_color (sigils, stained glass, runes).
shader_type spatial;
render_mode cull_back;

uniform sampler2D albedo_tex : source_color, repeat_enable, filter_linear_mipmap;
uniform vec4 uv_scale = vec4(1.0, 1.0, 0.0, 0.0);
uniform vec3 emit_color = vec3(0.0);
uniform float emit_strength = 0.0;
uniform float rough = 0.92;

void fragment() {
	vec2 uv = UV * uv_scale.xy + uv_scale.zw;
	vec4 tex = texture(albedo_tex, uv);
	ALBEDO = tex.rgb;
	ROUGHNESS = rough;
	SPECULAR = 1.0 - rough * 0.6;
	if (emit_strength > 0.0) {
		EMISSION = emit_color * tex.r * emit_strength;
	}
}