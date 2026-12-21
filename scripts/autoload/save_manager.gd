extends Node
## SaveManager — SQLite persistence via godot-sqlite GDExtension.
## Raw SQL only. Schema lives in db/schema.sql; upgrades are plain .sql files
## in db/migrations applied in numeric order by schema version.
## Slot layout: 0 = reserved quicksave, 1 = autosave/shrine, 2+ = manual slots.

const DB_DIR := "user://saves"
const DB_PATH := DB_DIR + "/vesperfall.sqlite"
const SCHEMA_PATH := "res://db/schema.sql"
const MIGRATIONS_DIR := "res://db/migrations"
const QUICKSAVE_SLOT := 0
const AUTO_SAVE_SLOT := 1

var db: SQLite


func _ready() -> void:
	DirAccess.make_dir_recursive_absolute(DB_DIR)
	db = SQLite.new()
	db.path = DB_PATH
	db.foreign_keys = true
	if not db.open_db():
		push_error("SaveManager: failed to open database: %s" % db.error_message)
		return
	_migrate()


func _migrate() -> void:
	# Probe sqlite_master first so a fresh database doesn't raise a
	# "no such table" error before the schema is applied.
	var has_meta := false
	if db.query("SELECT name FROM sqlite_master WHERE type='table' AND name='meta';"):
		has_meta = not db.query_result.is_empty()
	var version := _get_schema_version() if has_meta else 0
	if version == 0:
		var sql := FileAccess.get_file_as_string(SCHEMA_PATH)
		if sql.is_empty():
			push_error("SaveManager: schema.sql missing or unreadable")
			return
		if not db.query(sql):
			push_error("SaveManager: schema apply failed: %s" % db.error_message)
			return
		_set_schema_version(1)
		version = 1
	# Apply pending migrations (files named NNNN_description.sql).
	var migrations := DirAccess.get_files_at(MIGRATIONS_DIR)
	migrations.sort()
	for file_name in migrations:
		if not file_name.ends_with(".sql"):
			continue
		var parts := file_name.get_basename().split("_")
		var file_version := int(parts[0]) if parts.size() > 0 and parts[0].is_valid_int() else 0
		if file_version <= version:
			continue
		var msql := FileAccess.get_file_as_string(MIGRATIONS_DIR + "/" + file_name)
		if not db.query(msql):
			push_error("SaveManager: migration %s failed: %s" % [file_name, db.error_message])
			return
		_set_schema_version(file_version)
		version = file_version
	print("SaveManager: schema v%d ready at %s" % [version, DB_PATH])


func _get_schema_version() -> int:
	if not db.query("SELECT value FROM meta WHERE key = 'schema_version';"):
		return 0
	var rows: Array = db.query_result
	if rows.is_empty():
		return 0
	return int(rows[0].get("value", "0"))


func _set_schema_version(v: int) -> void:
	db.query_with_bindings(
		"INSERT INTO meta (key, value) VALUES ('schema_version', ?) "
		+ "ON CONFLICT(key) DO UPDATE SET value = excluded.value;", [str(v)])


# ---------------------------------------------------------------- slots

func list_slots() -> Array:
	if not db.query("SELECT slot_id, name, class_id, difficulty, current_map, "
			+ "playtime_sec, created_at, updated_at, screenshot_path FROM save_slot ORDER BY updated_at DESC;"):
		push_warning("SaveManager: list_slots failed: %s" % db.error_message)
		return []
	return db.query_result.duplicate(true)


func slot_exists(slot_id: int) -> bool:
	if not db.query_with_bindings("SELECT slot_id FROM save_slot WHERE slot_id = ?;", [slot_id]):
		return false
	return not db.query_result.is_empty()


func delete_slot(slot_id: int) -> bool:
	return db.query_with_bindings("DELETE FROM save_slot WHERE slot_id = ?;", [slot_id])


func save_game(slot_id: int, display_name: String, screenshot_path: String = "") -> bool:
	var state := GameState.to_dict()
	var quests := QuestLog.to_dict()
	var now := Time.get_datetime_string_from_system()
	db.query("BEGIN TRANSACTION;")
	# Upsert the slot header.
	var ok := db.query_with_bindings(
		"INSERT INTO save_slot (slot_id, name, class_id, difficulty, current_map, playtime_sec, created_at, updated_at, screenshot_path) "
		+ "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?) "
		+ "ON CONFLICT(slot_id) DO UPDATE SET name = excluded.name, class_id = excluded.class_id, "
		+ "difficulty = excluded.difficulty, current_map = excluded.current_map, playtime_sec = excluded.playtime_sec, "
		+ "updated_at = excluded.updated_at, screenshot_path = CASE WHEN excluded.screenshot_path = '' THEN save_slot.screenshot_path ELSE excluded.screenshot_path END;",
		[slot_id, display_name, state.get("class_id", ""), state.get("difficulty", ""),
			state.get("current_map", ""), float(state.get("playtime_sec", 0.0)), now, now, screenshot_path])
	if not ok:
		db.query("ROLLBACK;")
		push_error("SaveManager: slot header failed: %s" % db.error_message)
		return false
	# Wipe previous child rows for this slot.
	for table in ["player_stats", "flag_state", "kill_log", "inventory_item",
			"quest_state", "dialogue_flag", "unlocked_map", "secret_found", "equipment_slot"]:
		if not db.query_with_bindings("DELETE FROM %s WHERE slot_id = ?;" % table, [slot_id]):
			push_error("SaveManager: wipe %s failed: %s" % [table, db.error_message])
	db.query("COMMIT;")
	# Child rows (outside the short transaction for simplicity at this scale).
	ok = ok and _save_children(slot_id, state, quests)
	if not ok:
		push_error("SaveManager: child rows failed for slot %d" % slot_id)
		return false
	EventBus.save_completed.emit(slot_id, slot_id == QUICKSAVE_SLOT)
	return true


func _save_children(slot_id: int, state: Dictionary, quests: Dictionary) -> bool:
	# player_stats
	var ok := db.query_with_bindings(
		"INSERT INTO player_stats (slot_id, level, xp, stat_points, might, focus, agility, vitality, health, mana) "
		+ "VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?);",
		[slot_id, int(state.get("level", 1)), int(state.get("xp", 0)), int(state.get("stat_points", 0)),
			int((state.get("stats", {}) as Dictionary).get("might", 10)),
			int((state.get("stats", {}) as Dictionary).get("focus", 10)),
			int((state.get("stats", {}) as Dictionary).get("agility", 10)),
			int((state.get("stats", {}) as Dictionary).get("vitality", 10)),
			float(state.get("health", 100.0)), float(state.get("mana", 50.0))])
	# flags / kills / inventory / quests / dialogue flags / maps / secrets / equipment
	for composite in (state.get("flags", {}) as Dictionary):
		var split := str(composite).split(":", false)
		var realm := split[0] if split.size() > 1 else ""
		var key := ":".join(split.slice(1)) if split.size() > 1 else str(composite)
		ok = ok and db.query_with_bindings(
			"INSERT INTO flag_state (slot_id, realm_id, key, value) VALUES (?, ?, ?, ?);",
			[slot_id, realm, key, _enc((state.get("flags", {}) as Dictionary)[composite])])
	for enemy_id in (state.get("bestiary", {}) as Dictionary):
		ok = ok and db.query_with_bindings(
			"INSERT INTO kill_log (slot_id, enemy_id, kills) VALUES (?, ?, ?);",
			[slot_id, str(enemy_id), int((state.get("bestiary", {}) as Dictionary)[enemy_id])])
	for item_id in (state.get("inventory", {}) as Dictionary):
		ok = ok and db.query_with_bindings(
			"INSERT INTO inventory_item (slot_id, item_id, count) VALUES (?, ?, ?);",
			[slot_id, str(item_id), int((state.get("inventory", {}) as Dictionary)[item_id])])
	for map_id in state.get("unlocked_maps", []):
		ok = ok and db.query_with_bindings(
			"INSERT INTO unlocked_map (slot_id, map_id) VALUES (?, ?);", [slot_id, str(map_id)])
	for map_id in (state.get("secrets_found", {}) as Dictionary):
		for secret_id in ((state.get("secrets_found", {}) as Dictionary)[map_id] as Array):
			ok = ok and db.query_with_bindings(
				"INSERT INTO secret_found (slot_id, map_id, secret_id) VALUES (?, ?, ?);",
				[slot_id, str(map_id), str(secret_id)])
	for slot_name in (state.get("equipment", {}) as Dictionary):
		ok = ok and db.query_with_bindings(
			"INSERT INTO equipment_slot (slot_id, slot_name, item_id) VALUES (?, ?, ?);",
			[slot_id, str(slot_name), str((state.get("equipment", {}) as Dictionary)[slot_name])])
	for quest_id in (quests.get("quests", {}) as Dictionary):
		var q: Dictionary = (quests.get("quests", {}) as Dictionary)[quest_id]
		ok = ok and db.query_with_bindings(
			"INSERT INTO quest_state (slot_id, quest_id, stage, done) VALUES (?, ?, ?, ?);",
			[slot_id, str(quest_id), int(q.get("stage", 0)), 1 if bool(q.get("done", false)) else 0])
	for flag_key in (quests.get("flags", {}) as Dictionary):
		ok = ok and db.query_with_bindings(
			"INSERT INTO dialogue_flag (slot_id, key, value) VALUES (?, ?, ?);",
			[slot_id, str(flag_key), _enc((quests.get("flags", {}) as Dictionary)[flag_key])])
	return ok


func load_game(slot_id: int) -> Dictionary:
	if not slot_exists(slot_id):
		return {}
	var meta := {}
	if db.query_with_bindings("SELECT * FROM save_slot WHERE slot_id = ?;", [slot_id]):
		meta = db.query_result[0]
	var state := {
		"class_id": meta.get("class_id", ""), "difficulty": meta.get("difficulty", "veteran"),
		"current_map": meta.get("current_map", ""), "playtime_sec": float(meta.get("playtime_sec", 0.0)),
		"stats": {}, "unlocked_maps": [], "flags": {}, "inventory": {}, "equipment": {},
		"bestiary": {}, "secrets_found": {},
	}
	if db.query_with_bindings("SELECT * FROM player_stats WHERE slot_id = ?;", [slot_id]):
		if not db.query_result.is_empty():
			var row: Dictionary = db.query_result[0]
			state["level"] = int(row.get("level", 1))
			state["xp"] = int(row.get("xp", 0))
			state["stat_points"] = int(row.get("stat_points", 0))
			state["health"] = float(row.get("health", 100.0))
			state["mana"] = float(row.get("mana", 50.0))
			state["stats"] = {"might": int(row.get("might", 10)), "focus": int(row.get("focus", 10)),
				"agility": int(row.get("agility", 10)), "vitality": int(row.get("vitality", 10))}
	if db.query_with_bindings("SELECT realm_id, key, value FROM flag_state WHERE slot_id = ?;", [slot_id]):
		for row in db.query_result:
			state["flags"]["%s:%s" % [row.get("realm_id", ""), row.get("key", "")]] = _dec(str(row.get("value", "")))
	if db.query_with_bindings("SELECT enemy_id, kills FROM kill_log WHERE slot_id = ?;", [slot_id]):
		for row in db.query_result:
			state["bestiary"][str(row.get("enemy_id", ""))] = int(row.get("kills", 0))
	if db.query_with_bindings("SELECT item_id, count FROM inventory_item WHERE slot_id = ?;", [slot_id]):
		for row in db.query_result:
			state["inventory"][str(row.get("item_id", ""))] = int(row.get("count", 0))
	if db.query_with_bindings("SELECT map_id FROM unlocked_map WHERE slot_id = ?;", [slot_id]):
		for row in db.query_result:
			state["unlocked_maps"].append(str(row.get("map_id", "")))
	if db.query_with_bindings("SELECT slot_name, item_id FROM equipment_slot WHERE slot_id = ?;", [slot_id]):
		for row in db.query_result:
			state["equipment"][str(row.get("slot_name", ""))] = str(row.get("item_id", ""))
	if db.query_with_bindings("SELECT map_id, secret_id FROM secret_found WHERE slot_id = ?;", [slot_id]):
		for row in db.query_result:
			var mid := str(row.get("map_id", ""))
			if not state["secrets_found"].has(mid):
				state["secrets_found"][mid] = []
			(state["secrets_found"][mid] as Array).append(str(row.get("secret_id", "")))
	var quests := {"quests": {}, "flags": {}}
	if db.query_with_bindings("SELECT quest_id, stage, done FROM quest_state WHERE slot_id = ?;", [slot_id]):
		for row in db.query_result:
			quests["quests"][str(row.get("quest_id", ""))] = {
				"stage": int(row.get("stage", 0)), "done": bool(int(row.get("done", 0)))}
	if db.query_with_bindings("SELECT key, value FROM dialogue_flag WHERE slot_id = ?;", [slot_id]):
		for row in db.query_result:
			quests["flags"][str(row.get("key", ""))] = _dec(str(row.get("value", "")))
	return {"meta": meta, "state": state, "quest": quests}


## Load a slot and apply it to GameState + QuestLog.
func load_into_state(slot_id: int) -> bool:
	var data := load_game(slot_id)
	if data.is_empty():
		return false
	GameState.apply_dict(data["state"])
	QuestLog.apply_dict(data["quest"])
	EventBus.load_completed.emit(slot_id)
	return true


func save_quicksave() -> bool:
	return save_game(QUICKSAVE_SLOT, "Quicksave")


func load_quicksave() -> bool:
	return load_into_state(QUICKSAVE_SLOT)


func auto_save() -> bool:
	var map_name := GameState.current_map
	var display := "Autosave — %s" % (MapRegistry.display_name_for_id(map_name) if MapRegistry.has_id(map_name) else map_name)
	return save_game(AUTO_SAVE_SLOT, display)


# ------------------------------------------------------------- settings

func save_setting(key: String, value: Variant) -> void:
	db.query_with_bindings(
		"INSERT INTO settings (key, value) VALUES (?, ?) ON CONFLICT(key) DO UPDATE SET value = excluded.value;",
		[key, _enc(value)])


func load_settings() -> Dictionary:
	var out := {}
	if not db.query("SELECT key, value FROM settings;"):
		return out
	for row in db.query_result:
		out[str(row.get("key", ""))] = _dec(str(row.get("value", "")))
	return out


# ------------------------------------------------------------- helpers

func _enc(value: Variant) -> String:
	return JSON.stringify(value)


func _dec(text: String) -> Variant:
	var parsed: Variant = JSON.parse_string(text)
	return text if parsed == null else parsed