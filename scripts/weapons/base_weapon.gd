class_name BaseWeapon
extends Node
## One data-driven weapon from /data/weapons/<class>.json. The controller feeds
## raw intent (primary tap / secondary hold-release); the weapon resolves a cone
## sweep against physics layer 3 (Enemy), applies damage/knockback/stagger,
## spawns its UNIQUE vfx scene and asks the owner's juice component for kick,
## shake and hit-stop contrast. Motif doctrine lives in the json briefs.

signal cooldown_started(seconds: float)
signal swing_started(weapon_id: String)

const ENEMY_LAYER_MASK := 1 << 2  # layer 3: Enemy

var data: Dictionary = {}
var owner_player: Node3D = null
var player_health: HealthComponent = null
var camera: Camera3D = null

var _cooldown_until_ms := 0
var _secondary_cooldown_until_ms := 0
var _chain_index := 0
var _chain_until_ms := 0
var _charging := false
var _charge_started_ms := 0
var _blocking := false
var _block_hold_s := 0.0


func _process(delta: float) -> void:
	# Parry window accumulates scene-time deltas so it stays consistent with
	# everything else in-engine (wall-clock ticks desync under frame stalls).
	if _blocking:
		_block_hold_s += delta


func setup(p_data: Dictionary, p_player: Node3D, p_camera: Camera3D) -> void:
	data = p_data
	owner_player = p_player
	camera = p_camera
	player_health = p_player.get_node_or_null("Health") as HealthComponent


func weapon_id() -> String:
	return str(data.get("id", ""))


func display_name() -> String:
	return str(data.get("name", "?"))


func slot() -> int:
	return int(data.get("slot", 1))


func secondary_mode() -> String:
	var s: Dictionary = data.get("secondary", {})
	return str(s.get("mode", ""))


func is_ready() -> bool:
	return Time.get_ticks_msec() >= _cooldown_until_ms


func cooldown_remaining() -> float:
	return maxf(0.0, (_cooldown_until_ms - Time.get_ticks_msec()) / 1000.0)


func try_primary() -> bool:
	if not is_ready():
		return false
	var now := Time.get_ticks_msec()
	if now > _chain_until_ms:
		_chain_index = 0
	else:
		_chain_index += 1
	_chain_until_ms = now + int(float(data.get("chain_window", 0.0)) * 1000.0)
	var dmg := _chain_damage()
	_execute_swing(dmg, float(data.get("arc_deg", 90.0)), float(data.get("reach", 2.5)),
			float(data.get("knockback", 5.0)), float(data.get("stagger", 10.0)),
			float(data.get("hit_stop", 0.05)))
	_cooldown_until_ms = now + int(float(data.get("cooldown", 0.5)) * 1000.0)
	cooldown_started.emit(cooldown_remaining())
	swing_started.emit(weapon_id())
	return true


func try_oath() -> bool:
	# Breaking Oath: ground-shatter ring centered on the Wardbreaker.
	if not is_ready():
		return false
	var radius := float(data.get("radius", 5.0))
	var damage := float(data.get("damage", 60.0))
	var space := _space()
	if space != null:
		var origin := owner_player.global_position + Vector3.UP * 0.2
		var query := PhysicsShapeQueryParameters3D.new()
		var shape := SphereShape3D.new()
		shape.radius = radius
		query.shape = shape
		query.transform = Transform3D(Basis.IDENTITY, origin)
		query.collision_mask = ENEMY_LAYER_MASK
		query.collide_with_bodies = true
		for hit in space.intersect_shape(query, 16):
			var body := hit.get("collider") as Node3D
			if body == null or body == owner_player:
				continue
			var hp := body.get_node_or_null("Health") as HealthComponent
			if hp == null:
				continue
			var dir := (body.global_position - origin).normalized()
			hp.damage(damage, dir, owner_player)
			hp.freeze(float(data.get("hit_stop", 0.12)))
			hp.add_stagger(float(data.get("stagger", 80.0)))
			if body.has_method("apply_knockback"):
				body.apply_knockback(dir, float(data.get("knockback", 12.0)))
			EventBus.damage_dealt.emit(damage, owner_player, body as Node3D, dir)
	_spawn_vfx(str(data.get("vfx", "")), owner_player.global_position)
	if player_health != null:
		player_health.freeze(float(data.get("hit_stop", 0.12)))
	var juice := owner_player.get_node_or_null("CameraPivot/Camera3D/Juice")
	if juice != null:
		juice.kick(1.5)
		juice.shake(0.8)
	_cooldown_until_ms = Time.get_ticks_msec() + int(float(data.get("cooldown", 45.0)) * 1000.0)
	cooldown_started.emit(cooldown_remaining())
	swing_started.emit(weapon_id())
	return true


func try_secondary() -> bool:
	var mode := secondary_mode()
	match mode:
		"block":
			if not _blocking:
				_blocking = true
				_block_hold_s = 0.0
			return true
		"charge":
			if not _charging:
				_charging = true
				_charge_started_ms = Time.get_ticks_msec()
			return true
		"spin":
			if Time.get_ticks_msec() < _secondary_cooldown_until_ms:
				return false
			var sc: Dictionary = data["secondary"]
			_spin_attack(float(sc.get("radius", 2.0)), float(sc.get("damage", 10.0)))
			_secondary_cooldown_until_ms = Time.get_ticks_msec() \
					+ int(float(sc.get("cooldown", 2.5)) * 1000.0)
			return true
	return false


func release_secondary() -> bool:
	var mode := secondary_mode()
	match mode:
		"block":
			_blocking = false
			return true
		"charge":
			if not _charging:
				return false
			_charging = false
			var sc: Dictionary = data["secondary"]
			var held := float(Time.get_ticks_msec() - _charge_started_ms) / 1000.0
			var mult := clampf(held / maxf(0.01, float(sc.get("max_hold", 1.0))), 0.35, 1.0) \
					* float(sc.get("multiplier", 2.0))
			_execute_swing(float(data.get("damage", [10.0])[0] if data.get("damage") is Array
					else data.get("damage", 10.0)) * mult,
					float(data.get("arc_deg", 90.0)), float(data.get("reach", 2.5)) + 0.4,
					float(data.get("knockback", 6.0)) * 1.5, float(data.get("stagger", 20.0)) * 1.5,
					float(data.get("hit_stop", 0.08)) * 1.5)
			return true
	return false


func is_blocking() -> bool:
	return _blocking


func parry_active() -> bool:
	if not _blocking:
		return false
	var window := float(data.get("secondary", {}).get("parry_window", 0.0))
	return _block_hold_s <= window


func set_blocking_held(held: bool) -> void:
	if held and secondary_mode() == "block":
		try_secondary()
	elif not held and _blocking:
		release_secondary()


func charge_progress() -> float:
	if not _charging:
		return 0.0
	var max_hold := maxf(0.01, float(data.get("secondary", {}).get("max_hold", 1.0)))
	return clampf(float(Time.get_ticks_msec() - _charge_started_ms) / 1000.0 / max_hold, 0.0, 1.0)


# ---------------------------------------------------------------- internals

func _chain_damage() -> float:
	var dmg = data.get("damage", 10.0)
	if dmg is Array:
		return float(dmg[min(_chain_index, dmg.size() - 1)])
	return float(dmg)


func _forward() -> Vector3:
	return (-camera.global_transform.basis.z).normalized() if camera != null else -Vector3.FORWARD


func _execute_swing(damage: float, arc_deg: float, reach: float, knockback: float,
		stagger_amount: float, hit_stop: float) -> void:
	var forward := _forward()
	var origin := (camera.global_position if camera != null else owner_player.global_position) \
			+ forward * 0.4
	var hits := _cone_query(origin, origin + forward * reach * 0.6, reach * 0.5, forward, arc_deg)
	var hit_any := false
	for hit in hits:
		var body := hit.get("collider") as Node3D
		if body == null or body == owner_player:
			continue
		var hp := body.get_node_or_null("Health") as HealthComponent
		if hp == null:
			continue
		hit_any = true
		var dir := (body.global_position - origin).normalized()
		hp.damage(damage, dir, owner_player)
		hp.freeze(hit_stop)
		hp.add_stagger(stagger_amount)
		if body.has_method("apply_knockback"):
			body.apply_knockback(dir, knockback)
		_spawn_vfx(str(data.get("vfx", "")), hit.get("position", origin + forward * reach))
		EventBus.damage_dealt.emit(damage, owner_player, body as Node3D, dir)
	# Attacker-side freeze only on connect: the freeze contrast sells impact
	# without stuttering whiffed swings. Juice plays either way.
	if hit_any and player_health != null:
		player_health.freeze(hit_stop)
	var juice := owner_player.get_node_or_null("CameraPivot/Camera3D/Juice")
	if juice != null:
		juice.kick(clampf(damage / 30.0, 0.3, 1.5))
		juice.shake(0.15 + clampf(damage / 120.0, 0.0, 0.3))


func _spin_attack(radius: float, damage: float) -> void:
	var space := _space()
	if space == null:
		return
	var origin := owner_player.global_position + Vector3.UP
	var query := PhysicsShapeQueryParameters3D.new()
	var shape := SphereShape3D.new()
	shape.radius = radius
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, origin)
	query.collision_mask = ENEMY_LAYER_MASK
	query.collide_with_bodies = true
	for hit in space.intersect_shape(query, 12):
		var body := hit.get("collider") as Node3D
		var hp := body.get_node_or_null("Health") as HealthComponent if body != null else null
		if hp == null:
			continue
		var dir := (body.global_position - origin).normalized()
		hp.damage(damage, dir, owner_player)
		hp.add_stagger(12.0)
		EventBus.damage_dealt.emit(damage, owner_player, body as Node3D, dir)
	_spawn_vfx(str(data.get("vfx", "")), origin)


func _cone_query(arc_origin: Vector3, center: Vector3, radius: float, forward: Vector3,
		arc_deg: float) -> Array:
	var space := _space()
	if space == null:
		return []
	var query := PhysicsShapeQueryParameters3D.new()
	var shape := SphereShape3D.new()
	shape.radius = radius
	query.shape = shape
	query.transform = Transform3D(Basis.IDENTITY, center)
	query.collision_mask = ENEMY_LAYER_MASK
	query.collide_with_bodies = true
	var results: Array = []
	for hit in space.intersect_shape(query, 12):
		var point: Vector3 = hit.get("position", center)
		var to_target := (point - arc_origin).normalized()
		if forward.dot(to_target) >= cos(deg_to_rad(arc_deg * 0.5)):
			results.append(hit)
	return results


func _space() -> PhysicsDirectSpaceState3D:
	if owner_player == null or owner_player.get_world_3d() == null:
		return null
	return owner_player.get_world_3d().direct_space_state


func _spawn_vfx(path: String, at: Vector3) -> void:
	if path.is_empty() or not ResourceLoader.exists(path):
		return
	var scene := load(path) as PackedScene
	if scene == null:
		return
	var instance := scene.instantiate()
	owner_player.get_tree().current_scene.add_child(instance)
	if instance is Node3D:
		(instance as Node3D).global_position = at