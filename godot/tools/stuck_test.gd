extends Node
## STUCK test (2026-12-23, Josaphat: "when I walk to the windows the character gets stuck, fix that on every part of the game").
## Runs, jumps and slides into the glass of both towers all the way round, then walks back. Not getting back = FAIL.
##   godot --headless --fixed-fps 60 --path godot -- --stucktest --noupdate      (over 20 minutes; --part=1 Chiloz Tower, --part=2 the rest)
var main: Node
var P: CharacterBody3D
var passed := 0
var failed := 0
var tries := 0
var stuck := 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
	else:
		failed += 1
	print("[stucktest] ", "PASS " if cond else "FAIL ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func push(dir: Vector2, n: int, jump := 0) -> void:
	Input.action_press("move_forward")
	Input.action_press("run")
	P.yaw = atan2(-dir.x, -dir.y)
	for i in n:
		if jump > 0:
			if i % jump == 0:
				Input.action_press("jump")
			elif i % jump == int(jump * 0.5):
				Input.action_release("jump")
		await get_tree().physics_frame
	for a in ["move_forward", "run", "jump"]:
		Input.action_release(a)


## from the middle c, out to the glass along each angle, then back
func around(what: String, c: Vector3, r: float, step: int, sign := 1.0, y_ok := 3.0) -> void:
	var bad := []
	for a in range(0, 360, step):
		if sign < 0.0 and (a > 60 and a < 300):
			continue
		var d := Vector2(sin(deg_to_rad(a)), cos(deg_to_rad(a)))
		for mode in 3:
			P.teleport(c + Vector3(d.x, 0, d.y) * r + Vector3(0, 0.2, 0), 0.0, true)
			await frames(4)
			var out := d * sign
			await push(out, 50, 26 if mode == 1 else 0)
			await push(out.rotated(1.1 if mode == 2 else -0.5), 40, 22 if mode == 1 else 0)
			await frames(20)
			var p0 := P.global_position
			var best := 0.0
			for turn in [0.0, 0.9, -0.9, 1.6, -1.6]:                           # back, or round whatever stands there
				await push((-out).rotated(turn), 40)
				best = maxf(best, Vector2(P.global_position.x - p0.x, P.global_position.z - p0.z).length())
				if best > 1.2:
					break
			tries += 1
			if best < 0.6 or absf(P.global_position.y - c.y) > y_ok:
				stuck += 1
				if bad.size() < 5 and main._args.has("why"):
					var free := 0
					for k in 8:
						if not P.test_move(P.global_transform, Vector3(0.2, 0, 0).rotated(Vector3.UP, k * PI / 4)):
							free += 1
					print("[stucktest]    why: vel %s floor %s wall %s swim %s free %d/8" % [P.velocity.snappedf(0.01), P.is_on_floor(), P.is_on_wall(), P.swimming, free])
					var q := PhysicsShapeQueryParameters3D.new()
					q.shape = P.get_node("Collision").shape
					q.transform = P.get_node("Collision").global_transform
					q.collision_mask = 1
					var sp := P.get_world_3d().direct_space_state
					for h in sp.intersect_shape(q, 6):
						print("[stucktest]      inside ", (h.collider as Node).get_path())
					for h in sp.collide_shape(q, 6):
						print("[stucktest]      pt ", (h - P.global_position).snappedf(0.01))
				bad.append([a, mode, snappedf(best, 0.01), p0.snappedf(0.01), P.global_position.snappedf(0.01)])
	for b in bad.slice(0, 8):
		print("[stucktest]    ", b)
	ok(bad.is_empty(), "%s: %d stuck" % [what, bad.size()])


func run(m: Node) -> void:
	main = m
	P = m.player
	Settings.residents = 0
	Settings.traffic = 0
	Settings.changed.emit()
	await frames(30)
	var F: Node = main.fin
	var part := String(main._args.get("part", ""))
	if main._args.has("spot3"):                       # --floor=1 --spot3=x,y,z [--jump=26]: how far do you get from here, each way?
		F.go(int(main._args.get("floor", 1)))
		await frames(30)
		var v := String(main._args.spot3).split(",")
		var at := Vector3(float(v[0]), float(v[1]), float(v[2]))
		for k in 12:
			P.global_position = at
			P.velocity = Vector3.ZERO
			await frames(10)
			var s0 := P.global_position
			await push(Vector2(sin(k * PI / 6), cos(k * PI / 6)), 90, int(main._args.get("jump", 0)))
			var by := []
			for c in P.get_slide_collision_count():
				by.append(String(P.get_slide_collision(c).get_collider().get_path()).get_file() + " " + str((P.get_slide_collision(c).get_position() - P.global_position).snappedf(0.01)))
			print("[stucktest]    %3d deg: %.2f m, from %s, against %s" % [k * 30, Vector2(P.global_position.x - s0.x, P.global_position.z - s0.z).length(), s0.snappedf(0.01), by])
		get_tree().quit()
		return
	for i in ([] if part == "2" else [1, 2]):
		F.go(i)
		await frames(20)
		await around("Chiloz Tower " + F.FLOORS[i].name, F.to_global(Vector3(0, F.FLOORS[i].y, 19)), 8.5, 24)
	F.go(0)
	await frames(10)
	var short: bool = main._args.has("short")                   # only the worst places
	for x in ([] if short or part == "2" else range(-24, 25, 4)):
		await around("Chiloz Tower front, outside x %d" % x, F.to_global(Vector3(x, 0, -2.0)), 0.5, 60, 1.0)
		await around("Chiloz Tower front, inside x %d" % x, F.to_global(Vector3(x, 0, 1.6)), 0.3, 60, 1.0)
	var T: Node = main.tower
	for n in ([] if part == "1" else [6, 16] if short else [0, 6, 12, 16, 19, 23, 25]):
		T.level = n
		T._want(n)
		await frames(12)
		var L: Dictionary = T.meta.levels[n]
		await around("JOKACHI TOWER floor %d" % n, T.at(n, [L.c[0], 0.0, L.c[1]]), float(L.r) - 3.2, 24)
	if part == "1":
		T.level = 0                                            # leave() needs to have been inside
		T._want(0)
	T.leave()                                                 # out of JOKACHI TOWER: on the ground, not on the entrance canopy
	await frames(240)
	ok(T.level == -1 and absf(P.global_position.y - T.base.y) < 0.6, "leaving JOKACHI TOWER puts you on the ground (%.2f, ground %.2f)" % [P.global_position.y, T.base.y])
	var S: Node = main.sea.life                                 # sharks keep away from the sand
	var bx: float = main.sea.sea_x(-40.0)
	ok(S.beach_safe(Vector3(bx + 30.0, -1, -40)) and not S.beach_safe(Vector3(bx + 120.0, -1, -40)), "no shark hunts within 60 m of Samfya Beach")
	print("[stucktest] %d tries, %d stuck, rescues %s; %d passed, %d failed" % [tries, stuck, P.get("rescues"), passed, failed])
	get_tree().quit(0 if failed == 0 else 1)
