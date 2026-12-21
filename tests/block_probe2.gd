extends Node
## Probe 2 (scene-run so autoloads exist): block mitigation through a live
## player.tscn instance, mirroring the failing smoke path.

func _ready() -> void:
	var packed := load("res://scenes/player/player.tscn") as PackedScene
	var player := packed.instantiate()
	add_child(player)
	await get_tree().process_frame
	await get_tree().process_frame
	var ctl: WeaponController = player.get_node("Weapons")
	var hp: HealthComponent = player.get_node("Health")
	print("P2 weapons=", ctl.weapons.size(), " health=", hp.health)
	player.request_damage(50.0, Vector3.FORWARD, null)
	await get_tree().process_frame
	print("P2 after_unblocked=", hp.health)
	var gauntlet: BaseWeapon = ctl.current()
	print("P2 slot0 mode=", gauntlet.secondary_mode(), " blocking=", gauntlet.is_blocking())
	gauntlet.set_blocking_held(true)
	print("P2 blocking_set=", gauntlet.is_blocking())
	var t0 := Time.get_ticks_msec()
	await get_tree().create_timer(0.3).timeout
	print("P2 elapsed=", Time.get_ticks_msec() - t0, " parry=", gauntlet.parry_active(),
			" blocking=", gauntlet.is_blocking())
	player.request_damage(50.0, Vector3.FORWARD, null)
	await get_tree().process_frame
	print("P2 after_blocked=", hp.health)
	get_tree().quit(0)