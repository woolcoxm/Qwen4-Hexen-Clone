extends Node3D
## Camera juice: swing kick, directional damage shake and roll noise.
## Child of the player camera; offsets are applied on top of the base pose
## every frame and spring back to zero. Hit-stop freeze lives on the combat
## components (real-time ticks), so juice keeps playing during a freeze —
## that contrast is what makes the freeze read as impact.

const KICK_DECAY := 14.0
const SHAKE_DECAY := 9.0
const ROLL_DECAY := 10.0
const MAX_SHAKE_OFFSET := 0.12
const MAX_ROLL_DEG := 2.5

var _kick := Vector3.ZERO
var _shake_amount := 0.0
var _roll := 0.0
var _base_position := Vector3.ZERO
var _base_rotation := Vector3.ZERO
var _camera: Camera3D


func _ready() -> void:
	_camera = get_parent() as Camera3D
	_base_position = position
	_base_rotation = rotation


func kick(strength: float) -> void:
	# Backwards punch along view direction plus a little upward pop.
	_kick += Vector3(0.0, 0.015 * strength, 0.05 * strength)


func shake(amount: float) -> void:
	_shake_amount = clampf(_shake_amount + amount, 0.0, 1.0)
	_roll += randf_range(-MAX_ROLL_DEG, MAX_ROLL_DEG) * amount


func _process(delta: float) -> void:
	if _camera == null:
		return
	_kick = _kick.lerp(Vector3.ZERO, clampf(KICK_DECAY * delta, 0.0, 1.0))
	_roll = lerpf(_roll, 0.0, clampf(ROLL_DECAY * delta, 0.0, 1.0))
	if _shake_amount > 0.001:
		_shake_amount = maxf(0.0, _shake_amount - SHAKE_DECAY * delta)
	var t := float(Time.get_ticks_msec()) * 0.001
	var shake_offset := Vector3.ZERO
	if _shake_amount > 0.0:
		shake_offset = Vector3(
				sin(t * 47.0) * MAX_SHAKE_OFFSET * _shake_amount,
				cos(t * 39.0) * MAX_SHAKE_OFFSET * _shake_amount,
				sin(t * 53.0) * MAX_SHAKE_OFFSET * 0.5 * _shake_amount)
	position = _base_position + _kick + shake_offset
	rotation = _base_rotation + Vector3(0.0, 0.0, deg_to_rad(_roll))