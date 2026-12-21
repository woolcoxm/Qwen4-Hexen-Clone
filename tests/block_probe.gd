extends SceneTree
## Diagnostic probe for the block/parry mitigation path (M2 smoke failure).

func _initialize() -> void:
	var parsed: Variant = JSON.parse_string(
			FileAccess.get_file_as_string("res://data/weapons/wardbreaker.json"))
	var gauntlet_data: Dictionary = {}
	for w in parsed.get("weapons", []):
		if str(w.get("id", "")) == "oath_gauntlet":
			gauntlet_data = w
	print("PROBE secondary=", gauntlet_data.get("secondary"))
	var player := Node3D.new()
	var hp_node := Node.new()
	hp_node.set_script(load("res://scripts/combat/health_component.gd"))
	player.add_child(hp_node)
	hp_node.name = "Health"
	root.add_child(player)
	var cam := Camera3D.new()
	cam.position = Vector3(0, 1.6, 0)
	player.add_child(cam)
	var ctl_node := Node.new()
	ctl_node.set_script(load("res://scripts/weapons/weapon_controller.gd"))
	player.add_child(ctl_node)
	ctl_node.call("loadout_for", "wardbreaker", player, cam)
	await process_frame
	await process_frame
	var weapons: Array = ctl_node.get("weapons")
	print("PROBE weapons=", weapons.size())
	if weapons.is_empty():
		quit(1)
		return
	weapons[0].call("set_blocking_held", true)
	print("PROBE blocking=", weapons[0].call("is_blocking"))
	var t0 := Time.get_ticks_msec()
	await create_timer(0.3).timeout
	print("PROBE elapsed_ms=", Time.get_ticks_msec() - t0)
	print("PROBE parry_active=", weapons[0].call("parry_active"))
	print("PROBE blocking_after_wait=", weapons[0].call("is_blocking"))
	# simulate request_damage math manually
	var w_data: Dictionary = weapons[0].get("data")
	var mitigation := float(w_data.get("secondary", {}).get("mitigation", 0.5))
	print("PROBE mitigation=", mitigation)
	quit(0)