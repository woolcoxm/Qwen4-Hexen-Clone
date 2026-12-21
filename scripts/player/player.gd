extends CharacterBody3D
## M1 first-person controller: walk / sprint / crouch / jump with step-assist,
## mouse look, head bob, sprint FOV kick, footstep events and DevTools noclip.
## Ledge mantle polish, swim and class movement perks land in later milestones.

const EYE_STAND := 1.62
const EYE_CROUCH := 1.05
const SPEED_WALK := 5.0
const SPEED_SPRINT := 7.6
const SPEED_CROUCH := 2.4
const SPEED_NOCLIP := 22.0
const ACCEL_GROUND := 14.0
const ACCEL_AIR := 4.0
const JUMP_VELOCITY := 4.9
const STEP_HEIGHT := 0.55
const MOUSE_SENS := 0.0024
const BOB_FREQ := 9.0
const BOB_AMP := 0.035
const FOOTSTEP_INTERVAL := 2.2
const FOV_SPRINT_BONUS := 6.0
const INTERACT_LAYER_MASK := 1 << 4  # layer 5: Interactable (ray mask lives on Interactor)

var _camera_pivot: Node3D
var _camera: Camera3D
var _viewmodel: Node3D
var _health: HealthComponent
var _pitch := 0.0
var _bob_phase := 0.0
var _bob_offset := 0.0
var _eye_height := EYE_STAND
var _gravity := 9.8
var _foot_accum := 0.0


func _ready() -> void:
	_camera_pivot = $CameraPivot
	_camera = $CameraPivot/Camera3D
	_viewmodel = $CameraPivot/Camera3D/Viewmodel
	_health = $Health as HealthComponent
	_gravity = float(ProjectSettings.get_setting("physics/3d/default_gravity"))
	Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	if _health != null:
		_health.damaged.connect(_on_player_damaged)
	($Weapons as WeaponController).loadout_for(GameState.class_id, self, _camera)
	_apply_pending_spawn()
	if OS.get_environment("VESPERFALL_DEBUG_SPAWN") == "1":
		print("[player] spawn pos=%s rot=%s pending='%s'" % [global_position, rotation, GameState.pending_spawn])


func _apply_pending_spawn() -> void:
	# Art-check override: VESPERFALL_SPAWN_POS="x,y,z" + VESPERFALL_YAW="deg"
	# place the camera anywhere for close-up screenshot verification.
	var pos_text := OS.get_environment("VESPERFALL_SPAWN_POS")
	if not pos_text.is_empty():
		var parts := pos_text.split(",")
		if parts.size() == 3:
			global_position = Vector3(float(parts[0]), float(parts[1]), float(parts[2]))
	var yaw_text := OS.get_environment("VESPERFALL_YAW")
	if not yaw_text.is_empty():
		rotation = Vector3(0.0, deg_to_rad(float(yaw_text)), 0.0)
	if GameState.pending_spawn == "":
		return
	var marker := get_tree().current_scene.get_node_or_null("SpawnPoints/" + GameState.pending_spawn)
	if marker != null:
		global_position = marker.global_position
		rotation = marker.rotation
	GameState.pending_spawn = ""


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if DevTools.freeze_look:
			return  # deterministic screenshot runs ignore desktop mouse noise
		var sens := MOUSE_SENS * float(Settings.get_option("settings/mouse_sensitivity", 1.0))
		rotate_y(-event.relative.x * sens)
		var invert := -1.0 if bool(Settings.get_option("settings/invert_y", false)) else 1.0
		_pitch = clampf(_pitch - event.relative.y * sens * invert, deg_to_rad(-85.0), deg_to_rad(85.0))
		_camera.rotation.x = _pitch
	if event.is_action_pressed("pause"):
		Input.mouse_mode = (Input.MOUSE_MODE_VISIBLE if Input.mouse_mode == Input.MOUSE_MODE_CAPTURED
				else Input.MOUSE_MODE_CAPTURED)


func _physics_process(delta: float) -> void:
	if DevTools.noclip:
		_noclip_move(delta)
		return
	# Hit-stop freeze: combat components freeze in real-time ticks; while
	# frozen the body holds still but camera juice keeps playing.
	if _health != null and _health.is_frozen():
		velocity = Vector3.ZERO
		return
	var want_crouch := Input.is_action_pressed("crouch")
	_eye_height = lerpf(_eye_height, EYE_CROUCH if want_crouch else EYE_STAND, clampf(12.0 * delta, 0.0, 1.0))

	var iv := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	var direction := global_transform.basis * Vector3(iv.x, 0.0, iv.y)
	direction.y = 0.0
	if direction.length_squared() > 0.001:
		direction = direction.normalized()

	var sprinting := Input.is_action_pressed("sprint") and iv.length() > 0.1 and not want_crouch
	var speed := SPEED_CROUCH if want_crouch else (SPEED_SPRINT if sprinting else SPEED_WALK)
	var accel := ACCEL_GROUND if is_on_floor() else ACCEL_AIR
	var t := clampf(accel * delta, 0.0, 1.0)
	velocity.x = lerpf(velocity.x, direction.x * speed, t)
	velocity.z = lerpf(velocity.z, direction.z * speed, t)

	if not is_on_floor():
		velocity.y -= _gravity * delta
	if is_on_floor() and Input.is_action_just_pressed("jump"):
		velocity.y = JUMP_VELOCITY

	move_and_slide()
	_step_assist(direction)
	_footsteps(delta, sprinting)
	_bob_and_fov(delta, sprinting)
	_camera_pivot.position.y = _eye_height + _bob_offset


func _step_assist(direction: Vector3) -> void:
	if direction == Vector3.ZERO or not is_on_floor() or get_slide_collision_count() == 0:
		return
	var hit_wall := false
	for i in get_slide_collision_count():
		var collision := get_slide_collision(i)
		if absf(collision.get_normal().y) < 0.7:
			hit_wall = true
			break
	if not hit_wall:
		return
	var new_y := global_position.y + STEP_HEIGHT
	# Headroom check so we never step into a ceiling.
	var space := get_world_3d().direct_space_state
	var from := Vector3(global_position.x, new_y + 1.7, global_position.z)
	var query := PhysicsRayQueryParameters3D.create(from, from + Vector3.UP * 0.4)
	query.exclude = [get_rid()]
	if space.intersect_ray(query).is_empty():
		global_position.y = new_y
		velocity.y = minf(velocity.y, -0.1)


func _footsteps(delta: float, sprinting: bool) -> void:
	var h_speed := Vector2(velocity.x, velocity.z).length()
	if not is_on_floor() or h_speed < 0.5:
		return
	_foot_accum += h_speed * delta
	var interval := FOOTSTEP_INTERVAL * (0.75 if sprinting else 1.0)
	if _foot_accum >= interval:
		_foot_accum = 0.0
		EventBus.footstep_requested.emit("stone")  # surface detection lands with M6 materials


func _bob_and_fov(delta: float, sprinting: bool) -> void:
	var h_speed := Vector2(velocity.x, velocity.z).length()
	var bob_enabled := bool(Settings.get_option("settings/head_bob", true))
	if is_on_floor() and h_speed > 0.5 and bob_enabled:
		_bob_phase += delta * BOB_FREQ * clampf(h_speed / SPEED_WALK, 0.5, 1.6)
		_bob_offset = sin(_bob_phase) * BOB_AMP * clampf(h_speed / SPEED_WALK, 0.0, 1.3)
	else:
		_bob_offset = lerpf(_bob_offset, 0.0, clampf(10.0 * delta, 0.0, 1.0))
		_bob_phase = 0.0
	if _viewmodel != null:
		var t := float(Time.get_ticks_msec()) * 0.001
		# Arms group sway: bob drives vertical, gentle idle drift on top.
		_viewmodel.position = Vector3(0.0, -0.06 + _bob_offset * 0.8, -0.12)
		_viewmodel.rotation = Vector3(
				0.015 * sin(t * 1.7), 0.02 * sin(t * 1.1), 0.01 * sin(t * 2.3))

	var base_fov := float(Settings.get_option("settings/fov_base", 75.0))
	var target_fov := base_fov + (FOV_SPRINT_BONUS if sprinting and h_speed > SPEED_WALK + 0.5 else 0.0)
	_camera.fov = lerpf(_camera.fov, target_fov, clampf(6.0 * delta, 0.0, 1.0))


func _noclip_move(delta: float) -> void:
	var iv := Input.get_vector("move_left", "move_right", "move_forward", "move_backward")
	var move := global_transform.basis * Vector3(iv.x, 0.0, iv.y)
	move = move.normalized() if move.length_squared() > 0.001 else Vector3.ZERO
	var vertical := 0.0
	if Input.is_action_pressed("jump"):
		vertical += 1.0
	if Input.is_action_pressed("crouch"):
		vertical -= 1.0
	global_position += (move + Vector3.UP * vertical) * SPEED_NOCLIP * delta


# ------------------------------------------------------------- damage intake

## Enemies route player damage through here so block/parry mitigation applies.
func request_damage(amount: float, direction: Vector3, source: Node3D = null) -> void:
	if _health == null or _health.is_dead:
		return
	var ctl := $Weapons as WeaponController
	var weapon := ctl.current() if ctl != null else null
	if OS.get_environment("VESPERFALL_DEBUG_COMBAT") == "1":
		print("[combat] request amount=%f mode=%s blocking=%s parry=%s hp=%.1f block_age_ms=%d" % [
			amount,
			weapon.secondary_mode() if weapon != null else "?",
			weapon.is_blocking() if weapon != null else false,
			weapon.parry_active() if weapon != null else false,
			_health.health,
			int(weapon.get("_block_hold_s") * 1000.0) if weapon != null else -1])
	if weapon != null and weapon.secondary_mode() == "block" and weapon.is_blocking():
		if weapon.parry_active():
			# Perfect parry: negate, stagger the attacker, no damage taken.
			if source != null:
				var shp := source.get_node_or_null("Health") as HealthComponent
				if shp != null:
					shp.add_stagger(float(weapon.data.get("secondary", {})
							.get("parry_stagger", 40.0)))
			return
		var mitigation := float(weapon.data.get("secondary", {}).get("mitigation", 0.5))
		amount *= (1.0 - mitigation)
	_health.damage(amount, direction, source)


func _on_player_damaged(amount: float, direction: Vector3, source: Node3D) -> void:
	EventBus.player_damaged.emit(amount, direction)
	var juice := _camera.get_node_or_null("Juice")
	if juice != null and juice.has_method("shake"):
		juice.shake(clampf(0.25 + amount / 60.0, 0.25, 1.0))
	if _health != null and _health.is_dead:
		EventBus.player_died.emit()