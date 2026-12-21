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