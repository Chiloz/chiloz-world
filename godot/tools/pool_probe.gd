extends Node
## Dev tool: `godot --headless --path godot -- --poolprobe`
## Play-test bug 2: in every pool, swim to each edge and try to get out (push into the edge; push + jump);
## and swim along the edges (stuck?). Prints one line per try.

var main: Node
var player: Node

## [name, x0, x1, z0, z1, surface]
const POOLS := [
	["villa", 179.8, 192.6, 329.2, 333.4, 0.23],
	["hotel", 228.0, 240.0, -126.0, -96.0, 0.54],
]


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func run(m: Node) -> void:
	main = m
	player = m.player
	main.time_scale = 0.0
	await frames(10)
	var ok_n := 0
	var tries := 0
	for pool in POOLS:
		var cx: float = (pool[1] + pool[2]) * 0.5
		var cz: float = (pool[3] + pool[4]) * 0.5
		var s: float = main.water.surface_at(Vector3(cx, 0.0, cz))
		var sides := {"-x": Vector3(-1, 0, 0), "+x": Vector3(1, 0, 0), "-z": Vector3(0, 0, -1), "+z": Vector3(0, 0, 1)}
		for k in sides:
			for jump in [false, true]:
				var dir: Vector3 = sides[k]
				# start 1.2 m from that edge, in the middle of it
				var start := Vector3(cx, s - 0.9, cz)
				if dir.x != 0.0:
					start.x = (pool[2] - 1.2) if dir.x > 0.0 else (pool[1] + 1.2)
				else:
					start.z = (pool[4] - 1.2) if dir.z > 0.0 else (pool[3] + 1.2)
				player.teleport(Vector3(cx, 0, cz - 40), 0.0)
				await frames(3)
				player.global_position = start
				player.velocity = Vector3.ZERO
				await frames(20)
				player.yaw = atan2(-dir.x, -dir.z)
				player.pitch = -0.1
				Input.action_press("move_forward")
				var out := false
				for i in 60 * 5:
					if jump and i % 30 == 0:
						Input.action_press("jump")
					elif jump and i % 30 == 5:
						Input.action_release("jump")
					await get_tree().physics_frame
					var p: Vector3 = player.global_position
					var inside: bool = p.x > pool[1] and p.x < pool[2] and p.z > pool[3] and p.z < pool[4]
					if not inside and not player.swimming and player.is_on_floor():
						out = true
						break
				Input.action_release("move_forward")
				Input.action_release("jump")
				tries += 1
				ok_n += int(out)
				print("[pool] %s edge %s %s: %s at %s swimming=%s" % [pool[0], k, "push+jump" if jump else "push", "OUT" if out else "STILL IN", str(player.global_position.snapped(Vector3.ONE * 0.05)), player.swimming])
		# swim a lap along the inside of the walls: does anything hold us?
		var stuck := 0
		player.global_position = Vector3(pool[1] + 0.5, s - 0.9, pool[3] + 0.5)
		player.velocity = Vector3.ZERO
		await frames(10)
		var corners := [Vector3(pool[2] - 0.5, 0, pool[3] + 0.5), Vector3(pool[2] - 0.5, 0, pool[4] - 0.5), Vector3(pool[1] + 0.5, 0, pool[4] - 0.5), Vector3(pool[1] + 0.5, 0, pool[3] + 0.5)]
		for c in corners:
			var t := 0.0
			while t < 14.0:
				var p: Vector3 = player.global_position
				var to := Vector3(c.x - p.x, 0, c.z - p.z)
				if to.length() < 0.6:
					break
				player.yaw = atan2(-to.x, -to.z)
				Input.action_press("move_forward")
				await get_tree().physics_frame
				t += 1.0 / 60.0
			if t >= 14.0:
				stuck += 1
				print("[pool]   lap stuck going to %s at %s swim=%s wading=%s floor=%s" % [str(c), str(player.global_position.snapped(Vector3.ONE * 0.05)), player.swimming, player.wading, player.is_on_floor()])
			Input.action_release("move_forward")
		print("[pool] %s lap along the walls: %s (stuck at %d of 4 corners) swimming=%s" % [pool[0], "OK" if stuck == 0 else "STUCK", stuck, player.swimming])
	# walk in from the deck, then turn round and get out again the same side
	for pool in POOLS:
		var cx: float = (pool[1] + pool[2]) * 0.5
		var cz: float = (pool[3] + pool[4]) * 0.5
		var sides := {"-x": Vector3(-1, 0, 0), "+x": Vector3(1, 0, 0), "-z": Vector3(0, 0, -1), "+z": Vector3(0, 0, 1)}
		for k in sides:
			var dir: Vector3 = sides[k]
			var deck := Vector3(cx, 0, cz)
			if dir.x != 0.0:
				deck.x = (pool[2] + 1.0) if dir.x > 0.0 else (pool[1] - 1.0)
			else:
				deck.z = (pool[4] + 1.0) if dir.z > 0.0 else (pool[3] - 1.0)
			Input.action_release("move_forward")
			player.teleport(deck, 0.0)
			await frames(10)
			player.yaw = atan2(dir.x, dir.z)          # face INTO the pool
			Input.action_press("move_forward")
			await frames(60 * 2)
			Input.action_release("move_forward")
			await frames(60)
			var mid: Vector3 = player.global_position
			var st := "swimming=%s wading=%s on_floor=%s depth=%.2f" % [player.swimming, player.wading, player.is_on_floor(), player.water_y - mid.y if not is_nan(player.water_y) else -1.0]
			player.yaw = atan2(-dir.x, -dir.z)        # back out
			Input.action_press("move_forward")
			var out := false
			for i in 60 * 6:
				await get_tree().physics_frame
				if i % 45 == 0 and i < 200:
					var cols := []
					for c in player.get_slide_collision_count():
						var kc: KinematicCollision3D = player.get_slide_collision(c)
						cols.append("%s n%s @%s" % [kc.get_collider().get_parent().name if kc.get_collider() and kc.get_collider().get_parent() else "?", str(kc.get_normal().snapped(Vector3.ONE * 0.01)), str(kc.get_position().snapped(Vector3.ONE * 0.01))])
					print("[pool]     t%d pos %s vel %s swim=%s climb=%.2f wall=%s floor=%s ceil=%s water_y=%.2f cols %s" % [i, str(player.global_position.snapped(Vector3.ONE * 0.01)), str(player.velocity.snapped(Vector3.ONE * 0.01)), player.swimming, player._climb, player.is_on_wall(), player.is_on_floor(), player.is_on_ceiling(), player.water_y, str(cols)])
				var p: Vector3 = player.global_position
				var inside: bool = p.x > pool[1] and p.x < pool[2] and p.z > pool[3] and p.z < pool[4]
				if not inside and not player.swimming and player.is_on_floor():
					out = true
					break
			Input.action_release("move_forward")
			print("[pool] %s walk in from %s: in at %s (%s), back out: %s at %s" % [pool[0], k, str(mid.snapped(Vector3.ONE * 0.05)), st, "OUT" if out else "STUCK", str(player.global_position.snapped(Vector3.ONE * 0.05))])
	print("[pool] got out %d of %d tries" % [ok_n, tries])
	get_tree().quit()
