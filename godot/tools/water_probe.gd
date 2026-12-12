extends Node
## Dev tool: `godot --headless --path godot -- --waterprobe`
## Prints every swimmable water body (name, box, surface height) and how deep its floor is on a grid,
## so the deep-water work (scripts/atmos/basins.gd, seabed.gd) can be checked against the real world.

func run(main: Node) -> void:
	await get_tree().create_timer(1.0).timeout
	var space: PhysicsDirectSpaceState3D = main.get_world_3d().direct_space_state
	for n in get_tree().get_nodes_in_group("water_body"):
		var mi := n as MeshInstance3D
		var box: AABB = mi.global_transform * mi.mesh.get_aabb()
		var sy := box.position.y + box.size.y * 0.5
		var depths: Array = []
		var minf_ := INF
		var maxf_ := -INF
		var steps := 6
		for i in steps:
			for j in steps:
				var x := box.position.x + box.size.x * (i + 0.5) / steps
				var z := box.position.z + box.size.z * (j + 0.5) / steps
				if x > 520.0:
					continue
				var q := PhysicsRayQueryParameters3D.create(Vector3(x, sy + 0.5, z), Vector3(x, sy - 80.0, z), 1)
				var hit := space.intersect_ray(q)
				var d: float = (sy - hit.position.y) if not hit.is_empty() else 99.0
				depths.append(snappedf(d, 0.1))
				minf_ = minf(minf_, d)
				maxf_ = maxf(maxf_, d)
		print("[probe] %s  box=(%.1f,%.1f,%.1f)+(%.1f,%.2f,%.1f) surface=%.2f floor depth %.1f..%.1f  %s" % [mi.name, box.position.x, box.position.y, box.position.z, box.size.x, box.size.y, box.size.z, sy, minf_, maxf_, str(depths)])
	# the sea profile along a line out from Samfya Beach
	var line := []
	for x in range(240, 520, 10):
		var q := PhysicsRayQueryParameters3D.create(Vector3(x, 20, -74), Vector3(x, -80, -74), 1)
		var hit := space.intersect_ray(q)
		line.append("%d:%s" % [x, ("%.1f" % hit.position.y) if not hit.is_empty() else "-"])
	print("[probe] sea floor at z=-74: ", " ".join(line))
	get_tree().quit()
