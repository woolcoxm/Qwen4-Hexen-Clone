extends Node
## DevTools — debug overlay, noclip/god toggles, screenshot capture hook and
## progression cheats. Development-only; a release gate lands with M13 export
## presets. Screenshot capture is driven by the VESPERFALL_CAPTURE env var or
## a --capture=<path> user argument, used to verify art direction visually.

var noclip := false
var god := false
## Set during automated screenshot runs so desktop mouse noise can't rotate
## the captured camera between frames.
var freeze_look := false

var _overlay: CanvasLayer
var _overlay_label: Label
var _capture_path := ""
var _capture_min_frames := 60
var _capture_max_sec := 8.0
var _capture_elapsed := 0.0
var _capture_done := 0


func _ready() -> void:
	_capture_path = OS.get_environment("VESPERFALL_CAPTURE")
	if _capture_path.is_empty():
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--capture="):
				_capture_path = arg.get_slice("=", 1)
	if not _capture_path.is_empty():
		freeze_look = true
		var wait_text := OS.get_environment("VESPERFALL_CAPTURE_WAIT")
		var wait := float(wait_text) if not wait_text.is_empty() else 2.0
		# Hybrid budget: enough frames for the scene to settle, capped by
		# wall-clock so software rasterizers (llvmpipe, ~1 fps) can't stall
		# the run until the OS timeout kills it.
		_capture_min_frames = 60
		_capture_max_sec = maxf(wait, 8.0)
		_capture_elapsed = 0.0
		_capture_done = 0


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("dev_console"):
		_toggle_overlay()
	if event is InputEventKey and event.pressed and not event.echo:
		match event.physical_keycode:
			KEY_F10:
				noclip = not noclip
				print("[DevTools] noclip: %s" % str(noclip))
			KEY_F11:
				god = not god
				print("[DevTools] god: %s" % str(god))


func _process(delta: float) -> void:
	if _capture_path != "" and _capture_done >= 0:
		_capture_elapsed += delta
		_capture_done += 1
		if _capture_done >= _capture_min_frames or _capture_elapsed >= _capture_max_sec:
			_do_capture()
	if _overlay_label != null and _overlay_label.visible:
		_update_overlay()


# ------------------------------------------------- cheats (API for now)

func teleport_to_map(map_id: String) -> void:
	var scene_path := MapRegistry.scene_path_for_id(map_id)
	if scene_path.is_empty():
		push_warning("[DevTools] unknown map id: %s" % map_id)
		return
	GameState.pending_spawn = ""
	get_tree().change_scene_to_file(scene_path)
	EventBus.map_changed.emit(map_id)


func set_flag(realm: String, key: String, value: Variant = true) -> void:
	GameState.set_flag(realm, key, value)
	print("[DevTools] flag %s:%s = %s" % [realm, key, str(value)])


func give_item(item_id: String, count: int = 1) -> void:
	GameState.add_item(item_id, count)
	print("[DevTools] gave %d x %s" % [count, item_id])


# ------------------------------------------------------------- internals

func _toggle_overlay() -> void:
	if _overlay == null:
		_overlay = CanvasLayer.new()
		_overlay.layer = 100
		add_child(_overlay)
		_overlay_label = Label.new()
		_overlay_label.position = Vector2(12, 8)
		_overlay_label.add_theme_color_override("font_color", Color(0.55, 1.0, 0.55))
		_overlay_label.add_theme_font_size_override("font_size", 16)
		_overlay.add_child(_overlay_label)
	_overlay_label.visible = not _overlay_label.visible


func _update_overlay() -> void:
	var pos := Vector3.ZERO
	var player := get_tree().get_first_node_in_group("player")
	if player != null:
		pos = player.global_position
	var map_name := MapRegistry.display_name_for_id(GameState.current_map)
	_overlay_label.text = "FPS %d\npos %s\nmap %s (%s)\nclass %s  flags %d\nnoclip %s  god %s" % [
		Engine.get_frames_per_second(), str(pos.round()), GameState.current_map, map_name,
		GameState.class_id, GameState.flags.size(), str(noclip), str(god)]


func _do_capture() -> void:
	var path := _capture_path
	if path.begins_with("res://") or path.begins_with("user://"):
		path = ProjectSettings.globalize_path(path)
	elif not path.is_absolute_path():
		path = ProjectSettings.globalize_path("res://").trim_suffix("/") + "/" + path
	var img := get_viewport().get_texture().get_image()
	if img == null:
		push_error("[DevTools] capture failed: viewport image null")
		get_tree().quit(1)
		return
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var err := img.save_png(path)
	print("[DevTools] screenshot -> %s (err %d)" % [path, err])
	get_tree().quit(OK if err == OK else 1)