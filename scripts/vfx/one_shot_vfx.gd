extends Node3D
## Generic one-shot VFX driver: expands a tinted ring mesh, fades its flash
## light and self-frees. Weapon scenes compose this with per-weapon colors,
## spin and burst particles — the identity layer of each weapon's effect set.

@export var duration := 0.4
@export var expand_to := 2.5
@export var spin_deg_per_sec := 0.0

var _t := 0.0
var _ring: MeshInstance3D
var _light: OmniLight3D
var _light_start := 0.0


func _ready() -> void:
	_ring = get_node_or_null("Ring") as MeshInstance3D
	_light = get_node_or_null("Flash") as OmniLight3D
	if _light != null:
		_light_start = _light.light_energy


func _process(delta: float) -> void:
	_t += delta
	var k := clampf(_t / maxf(0.01, duration), 0.0, 1.0)
	if _ring != null:
		_ring.scale = Vector3.ONE * lerpf(0.35, expand_to, k)
		_ring.rotation.y += deg_to_rad(spin_deg_per_sec) * delta
	if _light != null:
		_light.light_energy = _light_start * (1.0 - k)
	if _t >= duration:
		queue_free()