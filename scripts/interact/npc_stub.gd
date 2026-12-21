class_name NpcStub
extends BaseInteractable
## Placeholder hub NPC: cycles canned lines until the dialogue system (M4)
## replaces this with portrait UI, branching flags and QuestLog state.

@export var npc_name := "???"
@export_multiline var dialogue_lines: String = "..."


func get_prompt() -> String:
	return "Talk — %s" % npc_name


func interact(interactor: Node) -> void:
	EventBus.dialogue_started.emit(npc_name)
	var lines := dialogue_lines.split("\n")
	for line in lines:
		print("[NPC %s] %s" % [npc_name, line])
	EventBus.dialogue_ended.emit()
	interacted.emit(interactor)