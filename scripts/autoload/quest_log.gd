extends Node
## QuestLog — quest stages, decision flags and dialogue state.
## Persisted by SaveManager alongside GameState.

var quests: Dictionary = {}   # quest_id -> {"stage": int, "done": bool}
var flags: Dictionary = {}    # free-form decision/dialogue flags


func start_quest(quest_id: String) -> void:
	if not quests.has(quest_id):
		quests[quest_id] = {"stage": 0, "done": false}
		EventBus.quest_updated.emit(quest_id)


func advance_quest(quest_id: String, to_stage: int = -1) -> void:
	if not quests.has(quest_id):
		start_quest(quest_id)
	var q: Dictionary = quests[quest_id]
	q["stage"] = to_stage if to_stage >= 0 else int(q["stage"]) + 1
	EventBus.quest_updated.emit(quest_id)


func complete_quest(quest_id: String) -> void:
	if not quests.has(quest_id):
		start_quest(quest_id)
	quests[quest_id]["done"] = true
	EventBus.quest_updated.emit(quest_id)


func get_stage(quest_id: String) -> int:
	return int(quests.get(quest_id, {}).get("stage", -1))


func is_completed(quest_id: String) -> bool:
	return bool(quests.get(quest_id, {}).get("done", false))


func set_flag(key: String, value: Variant) -> void:
	flags[key] = value
	EventBus.flag_changed.emit("dialogue", key, value)


func get_flag(key: String, default: Variant = false) -> Variant:
	return flags.get(key, default)


func to_dict() -> Dictionary:
	return {"quests": quests.duplicate(true), "flags": flags.duplicate(true)}


func apply_dict(d: Dictionary) -> void:
	quests = (d.get("quests", {}) as Dictionary).duplicate(true)
	flags = (d.get("flags", {}) as Dictionary).duplicate(true)