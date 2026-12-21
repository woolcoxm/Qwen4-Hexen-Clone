class_name PortalDoor
extends BaseInteractable
## Realm gate / portal. Optionally locked behind a GameState flag (sigil keys,
## M4+). On use: records the destination spawn, switches scene and emits
## EventBus.map_changed so systems (music, autosave, hub evolution) react.

@export_file("*.tscn") var target_scene_path := ""
@export var target_spawn := ""
## "realm:key" that must be truthy to pass. Empty = always open.
@export var required_flag := ""
@export var locked_prompt := "A sigil seals this gate."
## Animated-SVG swirl frame set under assets/textures/svg_frames/<prefix>/.
## Frames are pre-rasterized PNGs; this timer cycles the shader texture.
@export var swirl_prefix := ""
@export var swirl_fps := 10.0

var _swirl_textures: Array[Texture2D] = []
var _swirl_index := 0
var _swirl_material: ShaderMaterial


func _ready() -> void:
	if swirl_prefix.is_empty():
		return
	var dir := "res://assets/textures/svg_frames/" + swirl_prefix + "/"
	for frame in range(8):
		var path := "%s%s_f%02d.png" % [dir, swirl_prefix, frame]
		if ResourceLoader.exists(path):
			_swirl_textures.append(load(path) as Texture2D)
	for child in get_children():
		if child is MeshInstance3D and (child as MeshInstance3D).material_override is ShaderMaterial:
			_swirl_material = (child as MeshInstance3D).material_override
			break
	if _swirl_material != null and not _swirl_textures.is_empty():
		var timer := Timer.new()
		timer.wait_time = 1.0 / swirl_fps
		timer.autostart = true
		timer.timeout.connect(_advance_swirl)
		add_child(timer)


func _advance_swirl() -> void:
	if _swirl_textures.is_empty():
		return
	_swirl_index = (_swirl_index + 1) % _swirl_textures.size()
	_swirl_material.set_shader_parameter("albedo_tex", _swirl_textures[_swirl_index])


func get_prompt() -> String:
	if _is_locked():
		return "%s — %s" % [prompt_text, locked_prompt]
	return prompt_text


func interact(interactor: Node) -> void:
	if _is_locked():
		print("[PortalDoor] locked: %s (%s)" % [name, required_flag])
		return
	if target_scene_path.is_empty():
		push_warning("[PortalDoor] %s has no target scene" % name)
		return
	GameState.pending_spawn = target_spawn
	var target_id := MapRegistry.id_for_scene(target_scene_path)
	if target_id != "":
		GameState.current_map = target_id
		GameState.unlock_map(target_id)
	interacted.emit(interactor)
	get_tree().change_scene_to_file(target_scene_path)
	EventBus.map_changed.emit(target_id if target_id != "" else GameState.current_map)


func _is_locked() -> bool:
	if required_flag.is_empty():
		return false
	var parts := required_flag.split(":", false)
	if parts.size() < 2:
		return true
	return not bool(GameState.get_flag(parts[0], parts[1], false))