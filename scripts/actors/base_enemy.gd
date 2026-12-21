class_name BaseEnemy
extends CharacterBody3D
## Lightweight FSM enemy: IDLE -> ALERT -> CHASE -> ATTACK, plus STAGGER and
## DEAD. Stats come from data/enemies/<enemy_id>.json. Vision is a LOS raycast;
## alert state propagates to nearby allies (group tactics). NavigationAgent3D
## is wired for pathing once maps ship navmesh regions (M6); until then the
## enemy steers directly, so greybox maps still play correctly.

enum State { IDLE, PATROL, ALERT, CHASE, ATTACK, STAGGER, DEAD }

const PLAYER_GROUP := "player"
const OCCLUDER_MASK := 1 << 0  # layer 1: World

@export var enemy_id := ""
@export var patrol_points: Array[Node3D] = []

var state: State = State.IDLE
var data: Dictionary = {}
var health: HealthComponent
var player: Node3D = null

var _agent: NavigationAgent3D
var _attack_cooldown_left := 0.0
var _windup_left := 0.0
var _windup_active := false
var _stagger_left := 0.0
var _bob_phase := randf() * TAU
var _leap_left := 0.0
var _patrol_index := 0


func _ready() -> void:
	data = _load_data()
	health = $Health as HealthComponent
	_agent = get_node_or_null("NavAgent") as NavigationAgent3D
	if health != null:
		health.max_health = float(data.get("health", 40.0))
		health.health = health.max_health  # child _ready already ran; sync now
		health.stagger_threshold = float(data.get("stagger_threshold", 30.0))
		health.died.connect(_on_died)
		health.staggered.connect(_on_staggered)


func _load_data() -> Dictionary:
	var path := "res://data/enemies/%s.json" % enemy_id
	if not ResourceLoader.exists(path):
		push_warning("BaseEnemy: no data for %s" % enemy_id)
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


func _physics_process(delta: float) -> void:
	if state == State.DEAD:
		return
	if DevTools.freeze_ai:
		return  # clean art captures: AI tableau holds still
	if health != null and health.is_frozen():
		velocity = Vector3.ZERO
		return
	if _attack_cooldown_left > 0.0:
		_attack_cooldown_left -= delta
	_bob_phase += delta

	match state:
		State.IDLE:
			_tick_idle(delta)
		State.PATROL:
			_tick_patrol(delta)
		State.ALERT:
			_tick_alert(delta)
		State.CHASE:
			_tick_chase(delta)
		State.ATTACK:
			_tick_attack(delta)
		State.STAGGER:
			_tick_stagger(delta)
	_state_physics(delta)
	_animate_visuals()


## Pre-rig procedural animation stubs (era-acceptable limb sway); Blender rigs
## replace these in M6+ per the brief's animation pipeline.
func _animate_visuals() -> void:
	if state == State.DEAD:
		return
	var moving := Vector2(velocity.x, velocity.z).length() > 0.4
	var t := _bob_phase
	if str(data.get("move_type", "ground")) == "float":
		var bell := get_node_or_null("Bell") as Node3D
		if bell != null:
			bell.rotation.z = sin(t * 1.7) * 0.12
		for i in range(1, 4):
			var veil := get_node_or_null("Veil%d" % i) as Node3D
			if veil != null:
				veil.rotation.x = sin(t * 2.3 + float(i)) * 0.25
	elif float(data.get("leap_force", 0.0)) > 0.0:
		var body := get_node_or_null("Body") as Node3D
		if body != null and moving:
			body.rotation.x = 0.12 + sin(t * 6.0) * 0.08
		for leg_name in ["LegFL", "LegFR", "LegBL", "LegBR"]:
			var leg := get_node_or_null(leg_name) as Node3D
			if leg != null and moving:
				leg.rotation.x = sin(t * 9.0 + float(leg_name.hash() % 4)) * 0.5
	else:
		var torso := get_node_or_null("Torso") as Node3D
		if torso != null and moving:
			torso.rotation.z = sin(t * 4.0) * 0.06
			torso.rotation.x = 0.3 + sin(t * 4.0) * 0.04


func _state_physics(delta: float) -> void:
	if str(data.get("move_type", "ground")) == "float":
		# Hover: no gravity, gentle bob around spawn height.
		var target_y := global_position.y
		velocity.y = (target_y - global_position.y) * 4.0 + sin(_bob_phase * 2.0) * 0.15
	else:
		if not is_on_floor():
			velocity.y -= float(ProjectSettings.get_setting("physics/3d/default_gravity")) * delta
	move_and_slide()


func _tick_idle(delta: float) -> void:
	velocity.x = lerpf(velocity.x, 0.0, 8.0 * delta)
	velocity.z = lerpf(velocity.z, 0.0, 8.0 * delta)
	if _seen_player():
		_set_state(State.ALERT)


func _tick_patrol(delta: float) -> void:
	if patrol_points.is_empty():
		_tick_idle(delta)
		return
	var target := patrol_points[_patrol_index % patrol_points.size()].global_position
	var dir := (target - global_position)
	dir.y = 0.0
	if dir.length() < 0.6:
		_patrol_index += 1
	else:
		_steer_toward(dir.normalized(), float(data.get("speed", 3.0)) * 0.6, delta)
	if _seen_player():
		_set_state(State.ALERT)


func _tick_alert(delta: float) -> void:
	# Brief pause so the telegraph reads, then commit to the chase.
	velocity.x = lerpf(velocity.x, 0.0, 10.0 * delta)
	velocity.z = lerpf(velocity.z, 0.0, 10.0 * delta)
	if _seen_player():
		_propagate_alert()
		_set_state(State.CHASE)
	else:
		_set_state(State.IDLE)


func _tick_chase(delta: float) -> void:
	var target := _find_player()
	if target == null:
		_set_state(State.IDLE)
		return
	player = target
	var to_player := target.global_position - global_position
	to_player.y = 0.0
	var dist := to_player.length()
	var speed := float(data.get("speed", 3.0))
	if dist <= float(data.get("attack_range", 2.0)):
		_set_state(State.ATTACK)
		return
	if _agent != null and _agent.is_navigation_finished() == false and _agent.get_current_velocity() != Vector3.ZERO:
		var path_pos := _agent.get_next_path_position()
		_steer_toward((path_pos - global_position).normalized(), speed, delta)
	else:
		_steer_toward(to_player.normalized(), speed, delta)
	_face(target.global_position, delta)


func _tick_attack(delta: float) -> void:
	var target := _find_player()
	if target == null:
		_set_state(State.CHASE)
		return
	player = target
	var to_player := target.global_position - global_position
	to_player.y = 0.0
	var dist := to_player.length()
	_face(target.global_position, delta)
	velocity.x = lerpf(velocity.x, 0.0, 10.0 * delta)
	velocity.z = lerpf(velocity.z, 0.0, 10.0 * delta)

	if _windup_active:
		_windup_left -= delta
		if _windup_left <= 0.0:
			_windup_active = false
			_execute_attack(target, dist)
			_attack_cooldown_left = float(data.get("attack_cooldown", 1.5))
		return

	if _leap_left > 0.0:
		_leap_left -= delta
		if dist <= float(data.get("attack_range", 2.0)):
			_land_leap_hit(target)
		return

	if dist <= float(data.get("attack_range", 2.0)) + 0.4 and _attack_cooldown_left <= 0.0:
		_windup_active = true
		_windup_left = float(data.get("windup", 0.35))
		_set_telegraph(true)


func _tick_stagger(delta: float) -> void:
	_stagger_left -= delta
	velocity.x = lerpf(velocity.x, 0.0, 12.0 * delta)
	velocity.z = lerpf(velocity.z, 0.0, 12.0 * delta)
	if _stagger_left <= 0.0:
		_set_state(State.CHASE if player != null else State.IDLE)


func _execute_attack(target: Node3D, dist: float) -> void:
	_set_telegraph(false)
	var dir := (target.global_position - global_position).normalized()
	match str(data.get("move_type", "ground")):
		"float":
			_spawn_projectile(dir)
		_:
			if float(data.get("leap_force", 0.0)) > 0.0 and dist > 1.6:
				# Hound leap: commit velocity, hit lands on proximity during flight.
				velocity = dir * float(data["leap_force"]) + Vector3.UP * 4.0
				_leap_left = 0.5
			else:
				if dist <= float(data.get("attack_range", 2.0)):
					_deal_damage(target, dir)


func _deal_damage(target: Node3D, dir: Vector3) -> void:
	var damage := float(data.get("attack_damage", 10.0))
	if target.has_method("request_damage"):
		target.request_damage(damage, dir, self)
	else:
		var hp := target.get_node_or_null("Health") as HealthComponent
		if hp != null:
			hp.damage(damage, dir, self)


func _land_leap_hit(target: Node3D) -> void:
	_leap_left = 0.0
	if (target.global_position - global_position).length() <= float(data.get("attack_range", 2.0)):
		_deal_damage(target, (target.global_position - global_position).normalized())


func _spawn_projectile(dir: Vector3) -> void:
	var path := "res://scenes/actors/sonic_ring.tscn"
	if not ResourceLoader.exists(path):
		return
	var scene := load(path) as PackedScene
	if scene == null:
		return
	var ring := scene.instantiate()
	get_tree().current_scene.add_child(ring)
	if ring is Node3D:
		(ring as Node3D).global_position = global_position + Vector3.UP * float(data.get("hover_height", 1.8))
	if ring.has_method("launch"):
		ring.call("launch", dir, float(data.get("attack_damage", 8.0)))


func _seen_player() -> bool:
	var target := _find_player()
	if target == null:
		return false
	player = target
	var eye := global_position + Vector3.UP * 1.4
	var to_eye := target.global_position + Vector3.UP * 1.2 - eye
	var dist := to_eye.length()
	if dist > float(data.get("sight_range", 15.0)):
		return false
	var space := get_world_3d().direct_space_state
	if space == null:
		return true
	var query := PhysicsRayQueryParameters3D.create(eye, eye + to_eye, OCCLUDER_MASK)
	query.exclude = [get_rid()]
	return space.intersect_ray(query).is_empty()


func _find_player() -> Node3D:
	var found := get_tree().get_first_node_in_group(PLAYER_GROUP)
	return found as Node3D


func _propagate_alert() -> void:
	for enemy in get_tree().get_nodes_in_group("enemy"):
		if enemy == self:
			continue
		var other := enemy as BaseEnemy
		if other != null and other.state in [State.IDLE, State.PATROL] \
				and other.global_position.distance_to(global_position) \
				<= float(data.get("alert_radius", 8.0)):
			other._set_state(State.CHASE)


func _steer_toward(dir: Vector3, speed: float, delta: float) -> void:
	velocity.x = lerpf(velocity.x, dir.x * speed, clampf(10.0 * delta, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, dir.z * speed, clampf(10.0 * delta, 0.0, 1.0))


func _face(point: Vector3, delta: float) -> void:
	var to := point - global_position
	to.y = 0.0
	if to.length_squared() < 0.001:
		return
	var target_yaw := atan2(-to.x, -to.z)
	rotation.y = lerp_angle(rotation.y, target_yaw, clampf(8.0 * delta, 0.0, 1.0))


func _set_telegraph(on: bool) -> void:
	var light := get_node_or_null("Telegraph") as OmniLight3D
	if light != null:
		light.light_energy = 3.0 if on else 0.0


func _set_state(next: State) -> void:
	if state == next or state == State.DEAD:
		return
	state = next
	if next == State.STAGGER:
		_stagger_left = 0.6
		_set_telegraph(false)
		_windup_active = false


func _on_staggered(_victim: Node3D) -> void:
	if state != State.DEAD:
		_set_state(State.STAGGER)


func _on_died(_victim: Node3D) -> void:
	state = State.DEAD
	_set_telegraph(false)
	GameState.record_kill(enemy_id)
	EventBus.enemy_killed.emit(enemy_id, global_position)
	_spawn_death_vfx()
	set_physics_process(false)
	var timer := get_tree().create_timer(0.6)
	timer.timeout.connect(queue_free)


func _spawn_death_vfx() -> void:
	var path := "res://scenes/vfx/vfx_death_dissolve.tscn"
	if not ResourceLoader.exists(path):
		return
	var scene := load(path) as PackedScene
	if scene == null:
		return
	var vfx := scene.instantiate()
	get_tree().current_scene.add_child(vfx)
	if vfx is Node3D:
		(vfx as Node3D).global_position = global_position


func apply_knockback(direction: Vector3, force: float) -> void:
	if state == State.DEAD:
		return
	var resist := float(data.get("knockback_resist", 0.0))
	velocity += direction * force * (1.0 - resist)
	velocity.y = maxf(velocity.y, force * 0.25 * (1.0 - resist))


func state_name() -> String:
	return State.keys()[state]