extends Node3D
## Tiny lifetime helper: frees the subtree after `wait` seconds. Used by
## one-shot VFX that don't need scaling/fade logic.

@export var wait := 1.0


func _ready() -> void:
	get_tree().create_timer(wait).timeout.connect(queue_free)