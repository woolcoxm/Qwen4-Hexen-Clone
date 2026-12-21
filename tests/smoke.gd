extends Node
## Headless smoke test. Run with:
##   godot --headless --path . res://tests/smoke.tscn
## Verifies project config, input map, physics layer names, the SQLite
## save/load round-trip, settings persistence, and that every registered map
## loads, instantiates and contains its declared spawn markers.
## Exit code 0 = pass, 1 = fail. Errors are printed for grep.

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
	print("=== VESPERFALL smoke test (M1) ===")
	_check_input_map()
	_check_layer_names()
	_check_save_roundtrip()
	_check_quicksave()
	_check_settings_roundtrip()
	_check_maps()
	_check_player_scene()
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
	_ok(player.get_node_or_null("CameraPivot/Camera3D/Viewmodel") != null, "player has viewmodel stub")
	_ok(player.get_node_or_null("CameraPivot/Camera3D/Interactor") != null, "player has interactor")
	_ok(player.get_node_or_null("HUD") != null, "player carries HUD")
	player.free()


func _count_nodes(node: Node) -> int:
	var count := 1
	for child in node.get_children():
		count += _count_nodes(child)
	return count