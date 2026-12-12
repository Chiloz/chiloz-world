extends Node
## Dev tool: `godot --headless --path godot -- --villaprobe`
## Play-test bugs 2-4: walks through the Villa's doorways and reports what blocks them; lists water inside buildings.
## Villa local (lx, lz) -> world (190 - lx, 340 - lz) (public/config.js VILLA, rot = PI).

var main: Node
var player: Node


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func vw(lx: float, lz: float, y := 0.0) -> Vector3:
	return Vector3(190.0 - lx, y, 340.0 - lz)


## walk from a to b (straight, at walking speed); returns [reached?, blockers]
func walk(a: Vector3, b: Vector3, indoor := false, secs := 9.0) -> Array:
	Input.action_release("move_forward")
	player.teleport(a, 0.0, indoor)
	var t0: Vector3 = player.global_position
	await frames(6)
	print("[villa]   start: asked %s, teleported to %s, after 6 frames %s" % [str(a.snapped(Vector3.ONE * 0.01)), str(t0.snapped(Vector3.ONE * 0.01)), str(player.global_position.snapped(Vector3.ONE * 0.01))])
	var blockers := {}
	var t := 0.0
	while t < secs:
		var p: Vector3 = player.global_position
		var to := Vector3(b.x - p.x, 0.0, b.z - p.z)
		if to.length() < 0.4:
			Input.action_release("move_forward")
			return [true, blockers, p]
		player.yaw = atan2(-to.x, -to.z)
		Input.action_press("move_forward")
		await get_tree().physics_frame
		t += 1.0 / 60.0
		for i in player.get_slide_collision_count():
			var c: KinematicCollision3D = player.get_slide_collision(i)
			if absf(c.get_normal().y) < 0.5:
				var o: Node = c.get_collider()
				var nm := String(o.get_parent().name) if o and o.get_parent() else str(o)
				blockers[nm + " @" + str(c.get_position().snapped(Vector3.ONE * 0.05))] = true
	Input.action_release("move_forward")
	return [false, blockers, player.global_position]


func run(m: Node) -> void:
	main = m
	player = m.player
	main.time_scale = 0.0
	await frames(10)
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(190, 30, 336), Vector3(190, -10, 336), 1)
	var g: Dictionary = space.intersect_ray(q)
	print("[villa] ground floor top near (190,336): ", g.get("position", "none"), " ", (g.collider.get_parent().name if g.has("collider") else ""))
	var tests := [
		["back door, inside -> out", vw(0.2, -6.0, 1.0), vw(0.2, -10.0), true],
		["back door, outside -> in", vw(0.2, -10.0, 1.0), vw(0.2, -5.0), true],
		["front sliding door, living -> terrace", vw(5.1, -1.5, 1.0), vw(5.1, 2.5), true],
		["upstairs door x=2.2 z=2.05", vw(3.2, 2.05, 5.4), vw(1.0, 2.05), true],
		["upstairs door x=2.2 z=-5.5", vw(3.2, -5.5, 5.4), vw(1.0, -5.5), true],
		["upstairs door z=-3.4 x=8.3", vw(8.3, -2.4, 5.4), vw(8.3, -4.6), true],
		["upstairs door x=2.2 z=2.05 back", vw(1.0, 2.05, 5.4), vw(3.2, 2.05), true],
	]
	tests.append(["stairs up (ground -> first floor)", vw(-9.6, -6.75, 1.0), vw(-2.6, -6.75), true])
	tests.append(["stairs up, brushing the glass rail", vw(-9.6, -6.45, 1.0), vw(-2.6, -6.45), true])
	tests.append(["stairs down", vw(-3.0, -6.75, 5.0), vw(-9.9, -6.75), true])
	tests.append(["first floor hall -> guest bedroom door", vw(-2.6, -6.75, 5.0), vw(1.2, -5.5), true])
	tests.append(["guest bedroom door -> bed", vw(1.2, -5.5, 5.0), vw(4.2, -5.5), true])
	tests.append(["hall -> master suite door", vw(-1.0, -1.0, 5.0), vw(1.2, 2.05), true])
	tests.append(["master suite door -> bed side", vw(1.2, 2.05, 5.0), vw(4.5, 0.5), true])
	# why does the stair stop us? test the step-up at the foot of the flight
	player.teleport(vw(-9.6, -6.75, 1.0), 0.0, true)
	await frames(10)
	player.yaw = PI * 0.5
	for i in 40:
		Input.action_press("move_forward")
		await get_tree().physics_frame
	Input.action_release("move_forward")
	var xf: Transform3D = player.global_transform
	var h := Vector3(-0.12, 0, 0)
	for up in [0.0, 0.2, 0.3, 0.38, 0.5]:
		var col := KinematicCollision3D.new()
		var hit_up: bool = player.test_move(xf, Vector3.UP * up, col)
		var what := (str(col.get_collider().get_parent().name) + " " + str(col.get_position().snapped(Vector3.ONE * 0.01))) if hit_up else ""
		var col2 := KinematicCollision3D.new()
		var hit_fw: bool = player.test_move(xf.translated(Vector3.UP * up), h, col2)
		var what2 := (str(col2.get_collider().get_parent().name) + " " + str(col2.get_position().snapped(Vector3.ONE * 0.01)) + " n" + str(col2.get_normal().snapped(Vector3.ONE * 0.01))) if hit_fw else ""
		print("[villa] stair foot at %s: up %.2f blocked=%s %s | then forward blocked=%s %s" % [str(player.global_position.snapped(Vector3.ONE * 0.01)), up, hit_up, what, hit_fw, what2])
	for t in tests:
		var r: Array = await walk(t[1], t[2], t[3])
		print("[villa] %s: %s  end %s  blocked by %s" % [t[0], "OK" if r[0] else "BLOCKED", str((r[2] as Vector3).snapped(Vector3.ONE * 0.05)), str(r[1].keys())])
	# water bodies inside or near buildings: villa, hotel, houses...
	for n in get_tree().get_nodes_in_group("water_body"):
		var mi := n as MeshInstance3D
		var box: AABB = mi.global_transform * mi.mesh.get_aabb()
		var c := box.get_center()
		var up := PhysicsRayQueryParameters3D.create(c + Vector3.UP * 0.3, c + Vector3.UP * 12.0, 1)
		var roof: Dictionary = space.intersect_ray(up)
		print("[villa] water %s centre %s size %s %s" % [mi.name, str(c.snapped(Vector3.ONE * 0.1)), str(box.size.snapped(Vector3.ONE * 0.1)), ("ROOF ABOVE at %.1f (%s)" % [roof.position.y, roof.collider.get_parent().name]) if not roof.is_empty() else "open sky"])
	for mi in main.water._falls(main):
		var fb: AABB = (mi as MeshInstance3D).global_transform * (mi as MeshInstance3D).mesh.get_aabb()
		print("[villa] fall %s box %s + %s  tris %d" % [mi.name, str(fb.position.snapped(Vector3.ONE * 0.1)), str(fb.size.snapped(Vector3.ONE * 0.1)), (mi as MeshInstance3D).mesh.get_faces().size() / 3])
	get_tree().quit()
