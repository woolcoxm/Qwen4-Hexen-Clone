extends CanvasLayer
## M1 HUD v0: crosshair, interaction prompt and a placeholder vitals readout.
## Diegetic ember-vial HUD replaces the vitals block in M2.

@onready var _prompt_label: Label = $PromptLabel
@onready var _vitals_label: Label = $VitalsLabel


func _ready() -> void:
	EventBus.interactable_focused.connect(_on_focused)
	EventBus.interactable_unfocused.connect(_on_unfocused)
	GameState.state_changed.connect(_update_vitals)
	_update_vitals()


func _on_focused(target: Node) -> void:
	if target is BaseInteractable:
		_prompt_label.text = (target as BaseInteractable).get_prompt()
		_prompt_label.visible = true


func _on_unfocused(_target: Node) -> void:
	_prompt_label.visible = false


func _update_vitals() -> void:
	_vitals_label.text = "HP %d / %d    MP %d / %d" % [
		roundi(GameState.health), 100, roundi(GameState.mana), 50]