class_name BaseInteractable
extends Area3D
## Anything the player can use. Keep on physics layer 5 (Interactable) with
## monitoring enabled so interaction rays find it. Subclasses override
## get_prompt() and/or interact().

@export var prompt_text := "Interact"

signal interacted(interactor: Node)


func get_prompt() -> String:
	return prompt_text


func interact(interactor: Node) -> void:
	interacted.emit(interactor)