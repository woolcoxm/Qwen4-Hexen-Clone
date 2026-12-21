extends Node
## GameState — single source of truth for the current run.
## Holds class, stats, flags, inventory, map progress. Serialized through
## SaveManager (SQLite). Never touches the DB directly itself.

signal state_changed

const STAT_KEYS := ["might", "focus", "agility", "vitality"]

var class_id: String = ""
var difficulty: String = "veteran"
var level: int = 1
var xp: int = 0
var stat_points: int = 0
var stats: Dictionary = {}
var health: float = 100.0
var mana: float = 50.0
var current_map: String = ""
## Spawn name the next scene should place the player at (set by portals).
var pending_spawn: String = ""
var unlocked_maps: Dictionary = {}     # map_id -> true
var flags: Dictionary = {}             # "realm:key" -> Variant (switches, levers, doors)
var inventory: Dictionary = {}         # item_id -> count
var equipment: Dictionary = {"helm": "", "chest": "", "charm": "", "ring": ""}
var bestiary: Dictionary = {}          # enemy_id -> kill count
var secrets_found: Dictionary = {}     # map_id -> Array[String]
var playtime_sec: float = 0.0


func _ready() -> void:
	# M1 placeholder boot: new game as Wardbreaker until the class-select
	# menu lands in M5/M11. If a quicksave exists, DevTools/tests can load it.
	if class_id == "":
		new_game("wardbreaker")


func new_game(p_class_id: String) -> void:
	class_id = p_class_id
	difficulty = "veteran"
	level = 1
	xp = 0
	stat_points = 0
	stats.clear()
	for k in STAT_KEYS:
		stats[k] = 10
	health = 100.0
	mana = 50.0
	current_map = "hub_lantern_spire"
	pending_spawn = ""
	unlocked_maps.clear()
	unlocked_maps["hub_lantern_spire"] = true
	flags.clear()
	inventory.clear()
	equipment = {"helm": "", "chest": "", "charm": "", "ring": ""}
	bestiary.clear()
	secrets_found.clear()
	playtime_sec = 0.0
	state_changed.emit()


func set_flag(realm_id: String, key: String, value: Variant) -> void:
	var composite := "%s:%s" % [realm_id, key]
	if flags.get(composite, null) == value:
		return
	flags[composite] = value
	EventBus.flag_changed.emit(realm_id, key, value)
	state_changed.emit()


func get_flag(realm_id: String, key: String, default: Variant = false) -> Variant:
	return flags.get("%s:%s" % [realm_id, key], default)


func unlock_map(map_id: String) -> void:
	if not unlocked_maps.has(map_id):
		unlocked_maps[map_id] = true
		state_changed.emit()


func record_kill(enemy_id: String) -> void:
	bestiary[enemy_id] = int(bestiary.get(enemy_id, 0)) + 1


func add_item(item_id: String, count: int = 1) -> void:
	inventory[item_id] = int(inventory.get(item_id, 0)) + count
	EventBus.item_picked_up.emit(item_id, count)
	state_changed.emit()


func remove_item(item_id: String, count: int = 1) -> bool:
	var have := int(inventory.get(item_id, 0))
	if have < count:
		return false
	inventory[item_id] = have - count
	if inventory[item_id] <= 0:
		inventory.erase(item_id)
	state_changed.emit()
	return true


func add_xp(amount: int) -> void:
	xp += amount
	state_changed.emit()


func to_dict() -> Dictionary:
	return {
		"class_id": class_id,
		"difficulty": difficulty,
		"level": level,
		"xp": xp,
		"stat_points": stat_points,
		"stats": stats.duplicate(),
		"health": health,
		"mana": mana,
		"current_map": current_map,
		"unlocked_maps": unlocked_maps.keys(),
		"flags": flags.duplicate(true),
		"inventory": inventory.duplicate(),
		"equipment": equipment.duplicate(),
		"bestiary": bestiary.duplicate(),
		"secrets_found": secrets_found.duplicate(true),
		"playtime_sec": playtime_sec,
	}


func apply_dict(d: Dictionary) -> void:
	class_id = str(d.get("class_id", "wardbreaker"))
	difficulty = str(d.get("difficulty", "veteran"))
	level = int(d.get("level", 1))
	xp = int(d.get("xp", 0))
	stat_points = int(d.get("stat_points", 0))
	stats = d.get("stats", {}).duplicate()
	health = float(d.get("health", 100.0))
	mana = float(d.get("mana", 50.0))
	current_map = str(d.get("current_map", "hub_lantern_spire"))
	unlocked_maps.clear()
	for m in d.get("unlocked_maps", []):
		unlocked_maps[str(m)] = true
	flags = (d.get("flags", {}) as Dictionary).duplicate(true)
	inventory = (d.get("inventory", {}) as Dictionary).duplicate()
	equipment = (d.get("equipment", {"helm": "", "chest": "", "charm": "", "ring": ""}) as Dictionary).duplicate()
	bestiary = (d.get("bestiary", {}) as Dictionary).duplicate()
	secrets_found = (d.get("secrets_found", {}) as Dictionary).duplicate(true)
	playtime_sec = float(d.get("playtime_sec", 0.0))
	state_changed.emit()