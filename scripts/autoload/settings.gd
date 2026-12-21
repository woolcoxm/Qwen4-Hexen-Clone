extends Node
## Settings — runtime options with persistence (SQLite via SaveManager) and
## presets. M1 covers volumes/FOV/bob/sensitivity; the full §9 option suite
## lands in M11. Side effects are applied immediately on change.

signal preset_applied(preset_name: String)

const SETTINGS_PREFIX := "settings/"

var options: Dictionary = {}

var DEFAULTS := {
	# audio (linear 0..1)
	SETTINGS_PREFIX + "master_volume": 0.8,
	SETTINGS_PREFIX + "music_volume": 0.7,
	SETTINGS_PREFIX + "sfx_volume": 0.9,
	SETTINGS_PREFIX + "ambient_volume": 0.8,
	SETTINGS_PREFIX + "ui_volume": 0.8,
	# video
	SETTINGS_PREFIX + "vsync": true,
	SETTINGS_PREFIX + "fps_cap": 0,           # 0 = uncapped
	SETTINGS_PREFIX + "fov_base": 75.0,
	SETTINGS_PREFIX + "render_scale": 1.0,
	SETTINGS_PREFIX + "vsync_quality_preset": "High",
	# gameplay / feel
	SETTINGS_PREFIX + "mouse_sensitivity": 1.0,
	SETTINGS_PREFIX + "invert_y": false,
	SETTINGS_PREFIX + "head_bob": true,
	# hud / accessibility
	SETTINGS_PREFIX + "show_fps": false,
	SETTINGS_PREFIX + "reduce_screen_shake": false,
	SETTINGS_PREFIX + "gore": true,
}

## Preset stubs — full definitions in M11. Keys not listed keep current value.
var PRESETS := {
	"Potato": {"settings/render_scale": 0.5},
	"Low": {"settings/render_scale": 0.75},
	"Medium": {"settings/render_scale": 1.0},
	"High": {"settings/render_scale": 1.0},
	"Ultra": {"settings/render_scale": 1.0},
	"Cinematic": {"settings/render_scale": 1.0},
	"Retro": {"settings/render_scale": 0.5},
}


## Preset render policies: which lamp lights survive and whether directional
## shadows render. Applied at runtime by _apply_render_policy().
const PRESET_RENDER := {
	"Potato": {"lamp_lights": false, "shadows": false, "particles": 0.35},
	"Low": {"lamp_lights": false, "shadows": false, "particles": 0.6},
	"Medium": {"lamp_lights": true, "shadows": true, "particles": 1.0},
	"High": {"lamp_lights": true, "shadows": true, "particles": 1.0},
	"Ultra": {"lamp_lights": true, "shadows": true, "particles": 1.0},
	"Cinematic": {"lamp_lights": true, "shadows": true, "particles": 1.0},
	"Retro": {"lamp_lights": true, "shadows": false, "particles": 0.6},
}

const SOFTWARE_ADAPTER_MARKERS := ["llvmpipe", "softpipe", "swiftshader"]

var current_preset := "High"


func _ready() -> void:
	options = DEFAULTS.duplicate(true)
	load_from_db()
	apply_all()
	EventBus.map_changed.connect(_apply_render_policy)
	if _is_software_gpu():
		print("[Settings] software GPU detected (%s) — auto-applying Potato preset" %
				RenderingServer.get_video_adapter_name())
		apply_preset("Potato")


func has_setting(key: String) -> bool:
	return options.has(key)


func get_option(key: String, fallback: Variant = null) -> Variant:
	return options.get(key, DEFAULTS.get(key, fallback))


func set_option(key: String, value: Variant) -> void:
	options[key] = value
	SaveManager.save_setting(key, value)
	_apply_side_effect(key)
	EventBus.settings_changed.emit(key, value)


func apply_preset(preset_name: String) -> void:
	var preset: Dictionary = PRESETS.get(preset_name, {})
	for key in preset:
		options[key] = preset[key]
		SaveManager.save_setting(key, preset[key])
		_apply_side_effect(key)
		EventBus.settings_changed.emit(key, preset[key])
	current_preset = preset_name
	_apply_render_policy()
	preset_applied.emit(preset_name)


func _is_software_gpu() -> bool:
	var adapter := RenderingServer.get_video_adapter_name().to_lower()
	for marker in SOFTWARE_ADAPTER_MARKERS:
		if adapter.contains(marker):
			return true
	return false


func _apply_render_policy() -> void:
	# Render scale (huge win on software rasterizers).
	if get_tree() != null and get_tree().root != null:
		get_tree().root.content_scale_factor = float(get_option(SETTINGS_PREFIX + "render_scale"))
	var policy: Dictionary = PRESET_RENDER.get(current_preset, {"lamp_lights": true, "shadows": true, "particles": 1.0})
	if get_tree() == null or get_tree().current_scene == null:
		return
	# Particle quality tiers (brief §7): scale env particle amounts by preset.
	var factor := float(policy.get("particles", 1.0))
	for pnode in get_tree().get_nodes_in_group("fx_env"):
		if pnode is GPUParticles3D:
			var gp := pnode as GPUParticles3D
			if not gp.has_meta("base_amount"):
				gp.set_meta("base_amount", gp.amount)
			gp.amount = int(float(gp.get_meta("base_amount")) * factor)
	var stack: Array[Node] = [get_tree().current_scene]
	while not stack.is_empty():
		var node: Node = stack.pop_back()
		for child in node.get_children():
			stack.append(child)
		if node is OmniLight3D:
			var lname := node.name.to_lower()
			if lname.contains("lamp") or lname.contains("mound") or lname.contains("shrine"):
				node.visible = bool(policy["lamp_lights"])
		elif node is DirectionalLight3D:
			node.shadow_enabled = bool(policy["shadows"])


func load_from_db() -> void:
	var stored: Dictionary = SaveManager.load_settings()
	for key in stored:
		options[key] = stored[key]


func apply_all() -> void:
	for key in options:
		_apply_side_effect(key)


func _apply_side_effect(key: String) -> void:
	match key:
		SETTINGS_PREFIX + "master_volume":
			AudioManager.set_bus_volume_db("Master", _linear_to_db(get_option(key)))
		SETTINGS_PREFIX + "music_volume":
			AudioManager.set_bus_volume_db("Music", _linear_to_db(get_option(key)))
		SETTINGS_PREFIX + "sfx_volume":
			AudioManager.set_bus_volume_db("SFX", _linear_to_db(get_option(key)))
		SETTINGS_PREFIX + "ambient_volume":
			AudioManager.set_bus_volume_db("Ambient", _linear_to_db(get_option(key)))
		SETTINGS_PREFIX + "ui_volume":
			AudioManager.set_bus_volume_db("UI", _linear_to_db(get_option(key)))
		SETTINGS_PREFIX + "vsync":
			DisplayServer.window_set_vsync_mode(
				DisplayServer.VSYNC_ENABLED if get_option(key) else DisplayServer.VSYNC_DISABLED)
		SETTINGS_PREFIX + "fps_cap":
			Engine.max_fps = int(get_option(key))
		_:
			pass  # gameplay options are pull-read by systems that use them


func _linear_to_db(linear: float) -> float:
	# 20 * log10(x) == ln(x) * 20 / ln(10)
	return log(maxf(linear, 0.0001)) * 8.685889638065036