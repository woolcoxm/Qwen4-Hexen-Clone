extends Node
## Headless smoke test. Run with:
##   godot --headless --path . res://tests/smoke.tscn
## Verifies project config, input map, physics layer names, SQLite save/load
## round-trip, settings persistence, every registered map, the player rig and
## (M2) the combat stack: weapon doctrine, health/stagger signals and a live
## cone-sweep damage resolution against dummy bodies.
## Exit code 0 = pass, 1 = fail.

const INPUT_ACTIONS := [
	"move_forward", "move_backward", "move_left", "move_right",
	"jump", "crouch", "sprint", "interact", "lantern",
	"attack_primary", "attack_secondary", "quick_spell", "reload", "ultimate",
	"weapon_slot_1", "weapon_slot_2", "weapon_slot_3", "weapon_slot_4", "weapon_slot_5",
	"weapon_cycle_up", "weapon_cycle_down",
	"pause", "map", "journal", "inventory", "quicksave", "quickload",
	"fps_overlay", "photo_mode", "dev_console",
]

const LAYER_NAMES := {
	"layer_1": "World", "layer_2": "Player", "layer_3": "Enemy",
	"layer_4": "Projectile", "layer_5": "Interactable", "layer_6": "Trigger",
}

var _checks := 0
var _failures := 0


func _ready() -> void:
	print("=== VESPERFALL smoke test (M2) ===")
	_check_input_map()
	_check_layer_names()
	_check_save_roundtrip()
	_check_quicksave()
	_check_settings_roundtrip()
	await _check_maps()
	_check_player_scene()
	_check_prop_kit()
	await _check_movement()
	await _check_combat()
	await _check_enemies()
	if _failures == 0:
		print("SMOKE: PASS (%d checks)" % _checks)
		get_tree().quit(0)
	else:
		print("SMOKE: FAIL (%d of %d checks failed)" % [_failures, _checks])
		get_tree().quit(1)


func _ok(cond: bool, label: String) -> void:
	_checks += 1
	if cond:
		print("  ok   - %s" % label)
	else:
		_failures += 1
		printerr("  FAIL - %s" % label)


func _check_input_map() -> void:
	for action in INPUT_ACTIONS:
		_ok(InputMap.has_action(action) and InputMap.action_get_events(action).size() > 0,
				"input action '%s' defined with events" % action)


func _check_layer_names() -> void:
	for key in LAYER_NAMES:
		var value: String = str(ProjectSettings.get_setting("layer_names/3d_physics/" + key))
		_ok(value == LAYER_NAMES[key], "physics %s == '%s'" % [key, LAYER_NAMES[key]])


func _check_save_roundtrip() -> void:
	GameState.set_flag("hub", "smoke_flag", 7)
	GameState.add_item("health_flask", 3)
	GameState.record_kill("ashkin")
	QuestLog.start_quest("q_smoke")
	QuestLog.advance_quest("q_smoke", 2)
	QuestLog.set_flag("met_wickswen", true)

	var saved := SaveManager.save_game(99, "Smoke Slot")
	_ok(saved, "save_game(slot 99)")
	var data := SaveManager.load_game(99)
	_ok(not data.is_empty(), "load_game(slot 99) returns data")
	if data.is_empty():
		return
	var state: Dictionary = data["state"]
	var flags: Dictionary = state["flags"]
	_ok(int(flags.get("hub:smoke_flag", -1)) == 7, "flag round-trip (hub:smoke_flag == 7)")
	_ok(int((state["inventory"] as Dictionary).get("health_flask", 0)) == 3, "inventory round-trip")
	_ok(int((state["bestiary"] as Dictionary).get("ashkin", 0)) == 1, "kill log round-trip")
	var quests: Dictionary = data["quest"]
	var q: Dictionary = (quests["quests"] as Dictionary).get("q_smoke", {})
	_ok(int(q.get("stage", -1)) == 2 and bool(q.get("done", false)) == false, "quest stage round-trip")
	_ok(bool((quests["flags"] as Dictionary).get("met_wickswen", false)) == true, "dialogue flag round-trip")
	_ok(str((data["meta"] as Dictionary).get("name", "")) == "Smoke Slot", "slot metadata round-trip")
	SaveManager.delete_slot(99)


func _check_quicksave() -> void:
	var saved := SaveManager.save_quicksave()
	_ok(saved, "quicksave writes slot 0")
	var loaded := SaveManager.load_quicksave()
	_ok(loaded and GameState.class_id == "wardbreaker", "quicksave loads into GameState")


func _check_settings_roundtrip() -> void:
	Settings.set_option("settings/master_volume", 0.42)
	var stored := SaveManager.load_settings()
	var value := float(stored.get("settings/master_volume", -1.0))
	_ok(absf(value - 0.42) < 0.001, "setting persists to SQLite")
	Settings.set_option("settings/master_volume", 0.8)


func _check_maps() -> void:
	var maps := MapRegistry.all_maps()
	_ok(maps.size() >= 2, "maps.json lists at least hub + one realm map")
	for m in maps:
		var map_id := str(m.get("id", ""))
		var scene_path := str(m.get("scene", ""))
		_ok(ResourceLoader.exists(scene_path), "map '%s' scene file exists" % map_id)
		if not ResourceLoader.exists(scene_path):
			continue
		var packed := load(scene_path) as PackedScene
		_ok(packed != null, "map '%s' scene loads" % map_id)
		if packed == null:
			continue
		var instance := packed.instantiate()
		_ok(instance != null and instance is Node3D, "map '%s' instantiates as Node3D" % map_id)
		if instance == null:
			continue
		_ok(_count_nodes(instance) > 5, "map '%s' has geometry (%d nodes)" % [map_id, _count_nodes(instance)])
		for spawn in m.get("spawns", []):
			var marker := instance.get_node_or_null("SpawnPoints/" + str(spawn))
			_ok(marker != null, "map '%s' has spawn marker '%s'" % [map_id, str(spawn)])
		instance.free()


func _check_player_scene() -> void:
	var packed := load("res://scenes/player/player.tscn") as PackedScene
	_ok(packed != null, "player scene loads")
	if packed == null:
		return
	var player := packed.instantiate()
	_ok(player is CharacterBody3D, "player root is CharacterBody3D")
	_ok(player.get_node_or_null("CameraPivot/Camera3D") != null, "player has camera")
	_ok(player.get_node_or_null("CameraPivot/Camera3D/Juice") != null, "player has juice component")
	_ok(player.get_node_or_null("CameraPivot/Camera3D/Viewmodel/ArmLeft") != null,
			"player has first-person arms (no body model)")
	_ok(player.get_node_or_null("Health") != null, "player has HealthComponent")
	_ok(player.get_node_or_null("Weapons") != null, "player has WeaponController")
	player.free()


func _check_combat() -> void:
	# --- weapon doctrine + loadout data
	var parsed: Variant = JSON.parse_string(
			FileAccess.get_file_as_string("res://data/weapons/wardbreaker.json"))
	_ok(parsed != null and parsed is Dictionary, "wardbreaker loadout json parses")
	if parsed == null:
		return
	var weapons: Array = parsed.get("weapons", [])
	_ok(weapons.size() == 4, "wardbreaker has 4 weapons + ultimate entry")
	var ids := {}
	for w in weapons:
		ids[str(w.get("id", ""))] = true
		_ok(str(w.get("motif", "")).length() > 20,
				"weapon '%s' carries a uniqueness motif brief" % str(w.get("id", "")))
	_ok(ids.size() == weapons.size(), "weapon ids unique")

	# --- HealthComponent signals
	var hp := HealthComponent.new()
	hp.max_health = 100.0
	add_child(hp)
	var damaged_hits := []
	hp.damaged.connect(func(a: float, d: Vector3, s: Node3D) -> void: damaged_hits.append(a))
	var staggered_hits := []
	hp.staggered.connect(func(v: Node3D) -> void: staggered_hits.append(v))
	hp.damage(60.0, Vector3.FORWARD, null)
	_ok(absf(hp.health - 40.0) < 0.001 and damaged_hits.size() == 1, "HealthComponent damage + signal")
	hp.add_stagger(50.0)
	_ok(staggered_hits.size() == 1, "stagger threshold fires staggered")
	hp.freeze(0.05)
	_ok(hp.is_frozen(), "hit-stop freeze window active")
	hp.damage(1000.0, Vector3.ZERO, null)
	_ok(hp.is_dead, "HealthComponent death flag")
	hp.free()

	# --- live cone-sweep resolution against dummy bodies
	await get_tree().physics_frame
	var dummy_player := Node3D.new()
	dummy_player.name = "CombatDummyPlayer"
	var dummy_hp := HealthComponent.new()
	dummy_hp.name = "Health"
	dummy_player.add_child(dummy_hp)
	add_child(dummy_player)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.6, 0)
	dummy_player.add_child(cam)

	var target := _make_dummy(Vector3(0, 0.5, -2.0))
	var far_target := _make_dummy(Vector3(3.5, 0.5, -1.0))
	await get_tree().physics_frame
	await get_tree().physics_frame

	var ctl := WeaponController.new()
	add_child(ctl)
	ctl.loadout_for("wardbreaker", dummy_player, cam)
	_ok(ctl.weapons.size() == 4, "loadout instantiates 4 BaseWeapon nodes")
	if ctl.weapons.size() != 4:
		return
	var target_hp := target.get_node_or_null("Health") as HealthComponent
	var far_hp := far_target.get_node_or_null("Health") as HealthComponent

	ctl.current_index = 1  # greathammer
	var hammer := ctl.current()
	var before := target_hp.health
	hammer.try_primary()
	await get_tree().physics_frame
	_ok(target_hp.health < before, "greathammer cone sweep damages dummy in front (%.0f -> %.0f)"
			% [before, target_hp.health])
	_ok(far_hp.health >= 100.0 - 0.001 or far_target.global_position.distance_to(
			dummy_player.global_position) > hammer_reach(hammer), "out-of-arc dummy untouched")

	ctl.current_index = 3  # Breaking Oath
	var oath := ctl.oath_weapon()
	oath.try_oath()
	await get_tree().physics_frame
	_ok(far_hp.health < 100.0, "Breaking Oath ring damages nearby dummy (%.0f)" % far_hp.health)

	# knockback + stagger plumbing on enemies comes with BaseEnemy (M2c);
	# verify the player-side mitigation path instead.
	var player_packed := load("res://scenes/player/player.tscn") as PackedScene
	var live_player := player_packed.instantiate()
	add_child(live_player)
	await get_tree().physics_frame
	var ctl2 := live_player.get_node("Weapons") as WeaponController
	ctl2.current_index = 0  # gauntlet block mode
	live_player.request_damage(50.0, Vector3.FORWARD, null)
	await get_tree().physics_frame
	var ph: HealthComponent = live_player.get_node("Health")
	_ok(absf(ph.health - 50.0) < 0.01, "unblocked request_damage applies full damage (%.0f)" % ph.health)
	var gauntlet := ctl2.current()
	gauntlet.set_blocking_held(true)
	if OS.get_environment("VESPERFALL_DEBUG_COMBAT") == "1":
		print("[combat] block started at ", Time.get_ticks_msec())
	await get_tree().create_timer(0.3).timeout  # past the parry window
	if OS.get_environment("VESPERFALL_DEBUG_COMBAT") == "1":
		print("[combat] timer done at ", Time.get_ticks_msec())
	live_player.request_damage(50.0, Vector3.FORWARD, null)
	await get_tree().physics_frame
	_ok(absf(ph.health - 35.0) < 0.5, "blocking mitigates to 30%% damage (%.0f)" % ph.health)
	live_player.free()

	target.free()
	far_target.free()
	dummy_player.free()


func hammer_reach(w: BaseWeapon) -> float:
	return float(w.data.get("reach", 2.5))


func _make_dummy(at: Vector3) -> Node3D:
	var body := StaticBody3D.new()
	body.collision_layer = 4  # layer 3: Enemy
	body.collision_mask = 0
	body.position = at
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.8, 1.8, 0.8)
	shape.shape = box
	shape.position = Vector3(0, 0.9, 0)
	body.add_child(shape)
	var hp := HealthComponent.new()
	hp.name = "Health"
	hp.max_health = 100.0
	body.add_child(hp)
	add_child(body)
	return body


func _count_nodes(node: Node) -> int:
	var count := 1
	for child in node.get_children():
		count += _count_nodes(child)
	return count


func _check_movement() -> void:
	var packed := load("res://scenes/player/player.tscn") as PackedScene
	if packed == null:
		_ok(false, "player scene loads for movement check")
		return
	var player := packed.instantiate() as Node3D
	if player == null:
		return
	add_child(player)
	await get_tree().physics_frame
	await get_tree().physics_frame
	var p0 := player.global_position
	var down := InputEventKey.new()
	down.physical_keycode = KEY_W
	down.pressed = true
	Input.parse_input_event(down)
	await get_tree().create_timer(0.4).timeout
	var up := InputEventKey.new()
	up.physical_keycode = KEY_W
	up.pressed = false
	Input.parse_input_event(up)
	await get_tree().create_timer(0.15).timeout
	var moved := Vector2(p0.x - player.global_position.x,
			p0.z - player.global_position.z).length()
	_ok(moved > 0.3, "synthetic W key drives player movement (%.2f m)" % moved)
	player.free()


func _check_prop_kit() -> void:
	var dir := DirAccess.open("res://assets/models/props")
	_ok(dir != null, "prop kit directory exists")
	if dir == null:
		return
	var glbs: Array[String] = []
	dir.list_dir_begin()
	var entry := dir.get_next()
	while entry != "":
		if entry.ends_with(".glb"):
			glbs.append("res://assets/models/props/" + entry)
		entry = dir.get_next()
	_ok(glbs.size() >= 12, "prop kit has at least 12 glb exports (%d)" % glbs.size())
	if glbs.is_empty():
		return
	var packed := load(glbs[0]) as PackedScene
	_ok(packed != null, "first prop glb imports in Godot: %s" % glbs[0].get_file())
	if packed == null:
		return
	var inst := packed.instantiate()
	_ok(inst != null and _count_nodes(inst) >= 2, "prop glb instantiates with mesh nodes")
	if inst == null:
		return
	var has_col := _has_child_suffix(inst, "-col")
	_ok(has_col, "prop carries a -col collision proxy node")
	inst.free()


func _has_child_suffix(node: Node, suffix: String) -> bool:
	if node.name.ends_with(suffix):
		return true
	for child in node.get_children():
		if _has_child_suffix(child, suffix):
			return true
	return false


func _check_enemies() -> void:
	var spawned := {}
	for type_id in ["ashkin", "hollow_hound", "wailer"]:
		var path := "res://scenes/actors/%s.tscn" % type_id
		_ok(ResourceLoader.exists(path), "enemy scene exists: %s" % type_id)
		if not ResourceLoader.exists(path):
			continue
		var packed := load(path) as PackedScene
		var inst := packed.instantiate()
		_ok(inst != null and inst.get_script() != null,
				"%s instantiates with a script attached" % type_id)
		if inst == null:
			continue
		_ok(inst.get_node_or_null("Health") != null and inst.get_node_or_null("NavAgent") != null
				and inst.get_node_or_null("Telegraph") != null,
				"%s carries Health + NavAgent + Telegraph" % type_id)
		spawned[type_id] = inst
		add_child(inst)
	await get_tree().physics_frame

	var ashkin := spawned.get("ashkin") as BaseEnemy
	if ashkin == null:
		return
	var dummy_player := Node3D.new()
	dummy_player.add_to_group("player")
	add_child(dummy_player)
	dummy_player.global_position = ashkin.global_position + Vector3(0, 0, -6)
	await get_tree().create_timer(0.4).timeout
	_ok(ashkin.state_name() in ["ALERT", "CHASE", "ATTACK"],
			"ashkin detects player dummy and escalates (%s)" % ashkin.state_name())

	var v0 := ashkin.velocity.length()
	ashkin.apply_knockback(Vector3.FORWARD, 6.0)
	_ok(ashkin.velocity.length() > v0, "knockback impulse applied")

	var before := int(GameState.bestiary.get("ashkin", 0))
	var killed_ids: Array = []
	EventBus.enemy_killed.connect(func(id: String, _pos: Vector3) -> void: killed_ids.append(id))
	(ashkin.get_node("Health") as HealthComponent).damage(999.0, Vector3.ZERO, null)
	await get_tree().physics_frame
	_ok(int(GameState.bestiary.get("ashkin", 0)) > before and "ashkin" in killed_ids,
			"death records bestiary kill + emits enemy_killed")
	for type_id in spawned:
		if type_id != "ashkin":
			spawned[type_id].free()
	await get_tree().create_timer(0.8).timeout  # let ashkin self-free after death