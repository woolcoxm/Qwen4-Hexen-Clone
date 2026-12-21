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
## VESPERFALL_FREEZE_AI=1: enemy AI holds still for clean art captures.
var freeze_ai := false

var _overlay: CanvasLayer
var _overlay_label: Label
var _capture_path := ""
var _capture_min_frames := 60
var _capture_max_sec := 8.0
var _capture_elapsed := 0.0
var _capture_done := 0
var _capture_at_sec := -1.0
var _perf_enabled := false
var _perf_seconds_left := 0.0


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
		var at_text := OS.get_environment("VESPERFALL_CAPTURE_AT")
		if not at_text.is_empty():
			_capture_at_sec = float(at_text)
	if OS.get_environment("VESPERFALL_DEMO") == "1":
		call_deferred("_demo_spawn")
	if OS.get_environment("VESPERFALL_FREEZE_AI") == "1":
		freeze_ai = true
	if OS.get_environment("VESPERFALL_SCATTER") == "1":
		call_deferred("_scatter_demo")
	if OS.get_environment("VESPERFALL_SELFCHECK") == "1":
		_selfcheck()
	if OS.get_environment("VESPERFALL_HURT") == "1":
		call_deferred("_hurt_demo")
	_perf_enabled = OS.get_environment("VESPERFALL_PERF") == "1"
	if _perf_enabled:
		var rd := RenderingServer.get_video_adapter_name()
		print("[perf] boot ticks_ms=%d method=%s adapter=%s" % [
			Time.get_ticks_msec(),
			str(ProjectSettings.get_setting("rendering/renderer/rendering_method")), rd])
		_perf_seconds_left = 8.0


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
	if _perf_enabled and _perf_seconds_left > 0.0:
		_perf_seconds_left -= delta
		if _perf_seconds_left <= 0.0 or fmod(float(Time.get_ticks_msec()), 1000.0) < delta * 1000.0:
			print("[perf] fps=%d frame_ms=%.1f" % [
				Engine.get_frames_per_second(), 1000.0 / maxf(1.0, Engine.get_frames_per_second())])
	if _capture_path != "" and _capture_done >= 0:
		_capture_elapsed += delta
		_capture_done += 1
		var due := _capture_elapsed >= _capture_at_sec if _capture_at_sec > 0.0 \
				else (_capture_done >= _capture_min_frames or _capture_elapsed >= _capture_max_sec)
		if due:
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


func spawn_enemy(type_id: String, at: Vector3) -> Node:
	var path := "res://scenes/actors/%s.tscn" % type_id
	if not ResourceLoader.exists(path):
		push_warning("[DevTools] no enemy scene: %s" % path)
		return null
	var scene := load(path) as PackedScene
	if scene == null:
		return null
	var inst := scene.instantiate()
	get_tree().current_scene.add_child(inst)
	if inst is Node3D:
		(inst as Node3D).global_position = at
	return inst


func _selfcheck() -> void:
	# Proves the whole input chain in the exact launch configuration:
	# synthetic key event -> input map action -> controller -> movement.
	await get_tree().create_timer(1.0).timeout
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		print("[selfcheck] FAIL: no player in scene")
		get_tree().quit(1)
		return
	var p0 := player.global_position
	var down := InputEventKey.new()
	down.physical_keycode = KEY_W
	down.pressed = true
	Input.parse_input_event(down)
	await get_tree().create_timer(0.6).timeout
	var up := InputEventKey.new()
	up.physical_keycode = KEY_W
	up.pressed = false
	Input.parse_input_event(up)
	await get_tree().create_timer(0.2).timeout
	var moved: float = Vector2(p0.x - player.global_position.x,
			p0.z - player.global_position.z).length()
	print("[selfcheck] moved=%.2f m -> %s" % [moved, "PASS" if moved > 0.3 else "FAIL"])
	get_tree().quit(0 if moved > 0.3 else 1)


func _hurt_demo() -> void:
	# VESPERFALL_HURT=1: take a hit so HUD vials + damage wedge show in captures.
	await get_tree().create_timer(0.8).timeout
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player != null and player.has_method("request_damage"):
		player.request_damage(18.0, player.global_transform.basis.x, null)


func _scatter_demo() -> void:
	# VESPERFALL_SCATTER=1: sprinkle the biome prop kit around the player for
	# pipeline verification captures.
	var root := get_tree().current_scene
	if root == null:
		return
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	var scene_path := str(get_tree().current_scene.scene_file_path) \
			if get_tree().current_scene != null else ""
	var biome := "orchard" if scene_path.contains("orchard") else "hub"
	var paths: Array[String] = []
	var dir := DirAccess.open("res://assets/models/props")
	if dir != null:
		dir.list_dir_begin()
		var entry := dir.get_next()
		while entry != "":
			if entry.ends_with("_%s.glb" % biome):
				paths.append("res://assets/models/props/" + entry)
			entry = dir.get_next()
	var n := PropScatter.scatter_into(root, player.global_position, Vector2(12, 12), 26, paths, 1234)
	print("[DevTools] scattered %d props (%s kit)" % [n, biome])
	if OS.get_environment("VESPERFALL_SCATTER_DEBUG") == "1":
		var bodies: Array[Node] = []
		for child in root.get_children():
			if child is StaticBody3D:
				bodies.append(child)
		var start := maxi(0, bodies.size() - 4)
		for bi in range(start, bodies.size()):
			var body := bodies[bi] as StaticBody3D
			var meshes := 0
			var stack: Array[Node] = [body]
			while not stack.is_empty():
				var node: Node = stack.pop_back()
				for gc in node.get_children():
					stack.append(gc)
				if node is MeshInstance3D:
					meshes += 1
					print("   mesh %s visible=%s pos=%s scale=%s" % [
						(node as MeshInstance3D).name,
						str((node as MeshInstance3D).visible),
						str((node as Node3D).global_position.round()),
						str((node as Node3D).global_scale)])
			print("   body %s at %s meshes=%d" % [body.name, str(body.global_position.round()), meshes])


func _demo_spawn() -> void:
	# VESPERFALL_DEMO=1: stage a live combat vignette for screenshots.
	var player := get_tree().get_first_node_in_group("player") as Node3D
	if player == null:
		return
	var fwd := -player.global_transform.basis.z
	spawn_enemy("ashkin", player.global_position + fwd * 7.5 + Vector3(1.8, 0, 0))
	spawn_enemy("hollow_hound", player.global_position + fwd * 9.0 + Vector3(-2.8, 0, 0))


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