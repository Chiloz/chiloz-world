extends Node
## Dev tool: `godot --headless --path godot -- --oceanprobe`
## Play-test bug 9: dives in the sea, the park lake and the mountain lake for a long time at many places and reports
## anyone who ends up under the floor, out of swim mode, or stuck. Also lists what lies UNDER the seabed.

var main: Node
var player: Node


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func run(m: Node) -> void:
	main = m
	player = m.player
	main.time_scale = 0.0
	await frames(10)
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var D: Node = main.deep
	# what is under the seabed?
	for z in [-300.0, -74.0, 0.0, 200.0]:
		for d in [20.0, 60.0, 100.0, 150.0, 220.0]:
			var x: float = D.sea_x(z) + d
			var fl: float = D.sea_floor(d, z)
			var q := PhysicsRayQueryParameters3D.create(Vector3(x, fl - 0.3, z), Vector3(x, -200.0, z), 0xFFFFFFFF)
			var hit := space.intersect_ray(q)
			print("[ocean] under seabed d=%d z=%d floor %.1f -> %s" % [d, z, fl, ("%s at %.1f" % [hit.collider.get_parent().name if hit.collider.get_parent() else hit.collider.name, hit.position.y]) if not hit.is_empty() else "nothing"])
	# long dives
	var spots := []
	for z in [-400.0, -74.0, 450.0]:
		for d in [90.0, 160.0, 205.0]:
			spots.append(Vector3(D.sea_x(z) + d, -1.0, z))
	spots.append(Vector3(20.0, -3.6, 225.0))      # park lake
	spots.append(Vector3(30.0, -3.6, 215.0))
	for p in spots:
		player.teleport(Vector3(-10.0, 0.0, 150.0), 0.0)
		await frames(3)
		player.global_position = p
		player.velocity = Vector3.ZERO
		player.pitch = -1.1
		player.yaw = randf() * TAU
		Input.action_press("dive")
		Input.action_press("move_forward")
		var lowest := 0.0
		var notswim := 0
		for i in 60 * 18:
			await get_tree().physics_frame
			lowest = minf(lowest, player.global_position.y)
			if not player.swimming:
				notswim += 1
			if i % 180 == 0:
				player.yaw += 1.3
		Input.action_release("dive")
		Input.action_release("move_forward")
		var pp: Vector3 = player.global_position
		var qf := PhysicsRayQueryParameters3D.create(pp + Vector3.UP * 80.0, pp + Vector3.DOWN * 0.1, 1)
		qf.hit_back_faces = false
		var above := space.intersect_ray(qf)
		var fl2: float = D.floor_at(pp.x, pp.z)
		var deep_ok: bool = main.water.underwater and main.water.under_depth > 20.0 if pp.y < -25.0 else true
		# then let go: do we float back up?
		for i in 60 * 14:
			await get_tree().physics_frame
		print("[ocean] dive at (%.0f,%.0f): lowest %.1f, end %s, floor there %.1f, frames not swimming %d, under floor %s, after letting go y=%.1f swimming=%s rescues=%d underwater-view-ok=%s" % [p.x, p.z, lowest, str(pp.snapped(Vector3.ONE * 0.1)), fl2, notswim, str(pp.y < fl2 - 0.5), player.global_position.y, player.swimming, main.water.rescues, str(deep_ok)])
	# walk off the end of the world at sea / fall below the seabed: brought back?
	player.global_position = Vector3(D.sea_x(0.0) + 150.0, -60.0, 0.0)
	player.velocity = Vector3.ZERO
	var r0: int = main.water.rescues
	for i in 60:
		await get_tree().physics_frame
	print("[ocean] put under the seabed: rescued %s, now at %s" % [str(main.water.rescues > r0), str(player.global_position.snapped(Vector3.ONE * 0.1))])
	player.global_position = Vector3(20.0, -14.0, 225.0)
	player.velocity = Vector3.ZERO
	r0 = main.water.rescues
	for i in 60:
		await get_tree().physics_frame
	print("[ocean] put under the park lake bed: rescued %s, now at %s" % [str(main.water.rescues > r0), str(player.global_position.snapped(Vector3.ONE * 0.1))])
	get_tree().quit()
