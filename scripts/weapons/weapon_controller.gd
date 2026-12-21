class_name WeaponController
extends Node
## Loads the class loadout from /data/weapons/<class_id>.json, routes combat
## input (LMB/RMB/V/1-5/wheel) and exposes cooldown + charge state to HUD v1.
## Other classes plug in identically once M5 lands.

signal weapon_changed(index: int)
signal charge_changed(progress: float)

var weapons: Array[BaseWeapon] = []
var current_index := 0
var _secondary_was_holding := false
var _charge_emit_accum := 0.0


func loadout_for(class_id: String, player: Node3D, camera: Camera3D) -> void:
	var path := "res://data/weapons/%s.json" % class_id
	if not ResourceLoader.exists(path):
		push_warning("WeaponController: no loadout for class %s" % class_id)
		return
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if parsed == null or not (parsed is Dictionary):
		push_error("WeaponController: invalid loadout json at %s" % path)
		return
	for entry in parsed.get("weapons", []):
		var weapon := BaseWeapon.new()
		weapon.setup(entry, player, camera)
		add_child(weapon)
		weapons.append(weapon)
	weapons.sort_custom(func(a: BaseWeapon, b: BaseWeapon) -> bool:
			return a.slot() < b.slot())
	if not weapons.is_empty():
		current_index = 0
		weapon_changed.emit(current_index)


func current() -> BaseWeapon:
	if weapons.is_empty():
		return null
	return weapons[current_index]


func oath_weapon() -> BaseWeapon:
	for w in weapons:
		if str(w.data.get("type", "")) == "oath":
			return w
	return null


func _process(delta: float) -> void:
	var weapon := current()
	if weapon == null:
		return

	if Input.is_action_just_pressed("attack_primary"):
		weapon.try_primary()
	if Input.is_action_just_pressed("ultimate"):
		var oath := oath_weapon()
		if oath != null:
			oath.try_oath()
	if Input.is_action_just_pressed("weapon_cycle_up"):
		_cycle(-1)
	if Input.is_action_just_pressed("weapon_cycle_down"):
		_cycle(1)
	for i in range(weapons.size()):
		if Input.is_action_just_pressed("weapon_slot_%d" % (i + 1)):
			current_index = i
			weapon_changed.emit(current_index)

	var holding := Input.is_action_pressed("attack_secondary")
	var mode := weapon.secondary_mode()
	if Input.is_action_just_pressed("attack_secondary"):
		match mode:
			"block":
				weapon.set_blocking_held(true)
			"charge":
				weapon.try_secondary()
			"spin":
				weapon.try_secondary()
	if _secondary_was_holding and not holding:
		match mode:
			"block":
				weapon.set_blocking_held(false)
			"charge":
				weapon.release_secondary()
	_secondary_was_holding = holding

	# Charge meter feed for HUD (throttled).
	if mode == "charge" and weapon.charge_progress() > 0.0:
		_charge_emit_accum += delta
		if _charge_emit_accum >= 0.1:
			_charge_emit_accum = 0.0
			charge_changed.emit(weapon.charge_progress())


func _cycle(step: int) -> void:
	if weapons.is_empty():
		return
	current_index = (current_index + step + weapons.size()) % weapons.size()
	weapon_changed.emit(current_index)