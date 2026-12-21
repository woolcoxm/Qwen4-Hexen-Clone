extends Area3D
## Wailer projectile: a visible sonic ring that travels straight and damages
## the player once on contact. Sidestep-able by design (brief §4).

const SPEED := 9.0
const LIFETIME := 3.0

var _direction := Vector3.FORWARD
var _damage := 8.0
var _age := 0.0


func _ready() -> void:
	body_entered.connect(_on_body_entered)


func launch(direction: Vector3, damage: float) -> void:
	_direction = direction.normalized()
	_damage = damage
	rotation.y = atan2(-_direction.x, -_direction.z)


func _physics_process(delta: float) -> void:
	_age += delta
	global_position += _direction * SPEED * delta
	if _age >= LIFETIME:
		queue_free()


func _on_body_entered(body: Node3D) -> void:
	if not (body is CharacterBody3D and body.is_in_group("player")):
		return
	if body.has_method("request_damage"):
		body.request_damage(_damage, _direction, get_parent() as Node3D)
	queue_free()