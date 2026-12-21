class_name MapRegistry
extends RefCounted
## Static registry over data/maps.json — the single list of maps, scenes,
## spawn points and realm membership. Used by portals, DevTools, the smoke
## test and (later) the puzzle validator and auto-map.

static var _maps: Array = []
static var _loaded := false


static func _ensure_loaded() -> void:
	if _loaded:
		return
	_loaded = true
	var text := FileAccess.get_file_as_string("res://data/maps.json")
	if text.is_empty():
		push_error("MapRegistry: data/maps.json missing")
		return
	var parsed: Variant = JSON.parse_string(text)
	if parsed == null or not (parsed is Dictionary):
		push_error("MapRegistry: data/maps.json invalid")
		return
	_maps = parsed.get("maps", [])


static func all_maps() -> Array:
	_ensure_loaded()
	return _maps


static func has_id(map_id: String) -> bool:
	_ensure_loaded()
	for m in _maps:
		if str(m.get("id", "")) == map_id:
			return true
	return false


static func display_name_for_id(map_id: String) -> String:
	_ensure_loaded()
	for m in _maps:
		if str(m.get("id", "")) == map_id:
			return str(m.get("name", map_id))
	return map_id


static func scene_path_for_id(map_id: String) -> String:
	_ensure_loaded()
	for m in _maps:
		if str(m.get("id", "")) == map_id:
			return str(m.get("scene", ""))
	return ""


static func id_for_scene(scene_path: String) -> String:
	_ensure_loaded()
	for m in _maps:
		if str(m.get("scene", "")) == scene_path:
			return str(m.get("id", ""))
	return ""


static func spawn_points_for_id(map_id: String) -> Array:
	_ensure_loaded()
	for m in _maps:
		if str(m.get("id", "")) == map_id:
			return m.get("spawns", [])
	return []