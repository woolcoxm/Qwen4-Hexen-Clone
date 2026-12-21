class_name HealthComponent
extends Node
## Composition-first health/stagger block. Attach to anything that can take
## damage (player, enemies, destructibles). Real-time freeze window (ticks)
## powers combat hit-stop without touching SceneTree.time_scale.

signal damaged(amount: float, direction: Vector3, source: Node3D)
signal healed(amount: float)
signal died(victim: Node3D)
signal staggered(victim: Node3D)

@export var max_health := 100.0
@export var stagger_threshold := 40.0
@export var stagger_decay_per_sec := 25.0
@export var hit_stop_seconds := 0.06

var health := 100.0
var stagger := 0.0
var is_dead := false
var _frozen_until_ms := 0


func _ready() -> void:
	health = max_health


func is_frozen() -> bool:
	return Time.get_ticks_msec() < _frozen_until_ms


func freeze(seconds: float) -> void:
	_frozen_until_ms = maxi(_frozen_until_ms, Time.get_ticks_msec() + int(seconds * 1000.0))


func damage(amount: float, direction := Vector3.ZERO, source: Node3D = null) -> void:
	if is_dead or amount <= 0.0:
		return
	health -= amount
	damaged.emit(amount, direction, source)
	if hit_stop_seconds > 0.0:
		freeze(hit_stop_seconds)
	if health <= 0.0:
		is_dead = true
		health = 0.0
		died.emit(get_parent() as Node3D)


func heal(amount: float) -> void:
	if is_dead:
		return
	health = minf(max_health, health + amount)
	healed.emit(amount)


func add_stagger(amount: float) -> void:
	if is_dead:
		return
	stagger += amount
	if stagger >= stagger_threshold:
		stagger = 0.0
		staggered.emit(get_parent() as Node3D)


func _process(delta: float) -> void:
	if stagger > 0.0 and not is_frozen():
		stagger = maxf(0.0, stagger - stagger_decay_per_sec * delta)