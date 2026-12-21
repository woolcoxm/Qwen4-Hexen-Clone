extends Node3D
## Interactor — forward raycast interaction detector. Child of the player
## camera so it inherits look direction. Finds BaseInteractable areas on
## layer 5, broadcasts focus through EventBus and triggers interact().

const INTERACT_RANGE := 3.0
const INTERACT_LAYER_MASK := 1 << 4  # layer 5: Interactable

var focused: BaseInteractable = null


func _process(_delta: float) -> void:
	var space := get_world_3d().direct_space_state
	if space == null:
		return
	var forward := -global_transform.basis.z
	var query := PhysicsRayQueryParameters3D.create(
			global_position, global_position + forward * INTERACT_RANGE, INTERACT_LAYER_MASK)
	query.collide_with_areas = true
	var hit := space.intersect_ray(query)
	if hit.is_empty():
		_set_focused(null)
		return
	var collider: Node = hit.get("collider")
	if collider is BaseInteractable:
		_set_focused(collider as BaseInteractable)
	else:
		_set_focused(null)
	if focused != null and Input.is_action_just_pressed("interact"):
		focused.interact(self)


func _set_focused(target: BaseInteractable) -> void:
	if target == focused:
		return
	if focused != null:
		EventBus.interactable_unfocused.emit(focused)
	focused = target
	if focused != null:
		EventBus.interactable_focused.emit(focused)