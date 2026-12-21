class_name LanternShrine
extends BaseInteractable
## Save point: heals the Emberbound and writes an autosave slot. Shrines also
## anchor mana-regen shrines for the Ember Oracle (M5) and hub fast travel
## once the network is built (M6+).

@export var heal_on_rest := true


func get_prompt() -> String:
	return prompt_text


func interact(interactor: Node) -> void:
	if heal_on_rest:
		GameState.health = 100.0
		GameState.mana = 50.0
		GameState.state_changed.emit()
	SaveManager.auto_save()
	interacted.emit(interactor)