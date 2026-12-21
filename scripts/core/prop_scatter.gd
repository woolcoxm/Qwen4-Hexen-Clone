class_name PropScatter
extends RefCounted
## Deterministic prop scattering over Blender-kit .glb exports (M3a+).
## Instances are wrapped in StaticBody3D with a collision box derived from the
## kit's "<prop>-col" proxy mesh (hidden after wrap), ray-snapped to world
## geometry so kits sit on floors/terraces without hand placement.

static func scatter_into(root: Node, center: Vector3, half_extents: Vector2,
		count: int, prop_paths: Array[String], seed_value: int) -> int:
	if root == null or prop_paths.is_empty():
		return 0
	var world = root.get_world_3d()
	if world == null:
		return 0
	var space: PhysicsDirectSpaceState3D = world.direct_space_state
	var rnd := RandomNumberGenerator.new()
	rnd.seed = seed_value
	var placed := 0
	for i in range(count):
		var path: String = prop_paths[rnd.randi_range(0, prop_paths.size() - 1)]
		if not ResourceLoader.exists(path):
			continue
		var packed := load(path) as PackedScene
		if packed == null:
			continue
		var x := center.x + rnd.randf_range(-half_extents.x, half_extents.x)
		var z := center.z + rnd.randf_range(-half_extents.y, half_extents.y)
		var query := PhysicsRayQueryParameters3D.create(
				Vector3(x, center.y + 8.0, z), Vector3(x, center.y - 8.0, z), 1 << 0)
		var hit: Dictionary = space.intersect_ray(query)
		if hit.is_empty():
			continue
		var inst := packed.instantiate()
		root.add_child(inst)
		var body := StaticBody3D.new()
		body.collision_layer = 1
		body.collision_mask = 0
		body.global_position = Vector3(x, float((hit["position"] as Vector3).y), z)
		root.remove_child(inst)
		body.add_child(inst)
		inst.position = Vector3.ZERO
		var proxy := _find_proxy(inst)
		if proxy != null:
			_wrap_collision(body, proxy)
			proxy.visible = false
		root.add_child(body)
		placed += 1
	return placed


static func _find_proxy(root: Node) -> MeshInstance3D:
	if root is MeshInstance3D and root.name.ends_with("-col"):
		return root as MeshInstance3D
	for child in root.get_children():
		var found := _find_proxy(child)
		if found != null:
			return found
	return null


static func _wrap_collision(body: StaticBody3D, proxy: MeshInstance3D) -> void:
	var mesh := proxy.mesh
	if mesh == null:
		return
	var aabb := mesh.get_aabb()
	var size := Vector3(
			aabb.size.x * absf(proxy.scale.x),
			aabb.size.y * absf(proxy.scale.y),
			aabb.size.z * absf(proxy.scale.z))
	if size.length_squared() < 0.0001:
		return
	var shape := BoxShape3D.new()
	shape.size = size
	var aabb_center := aabb.position + aabb.size * 0.5
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.position = proxy.position + Vector3(aabb_center.x * proxy.scale.x,
			aabb_center.y * proxy.scale.y, aabb_center.z * proxy.scale.z)
	body.add_child(cs)