extends Node
## KOPALA STADIUM test (2026-12-22): the stadium is there, the old pitch is gone, you can walk in, kick, and a match plays.
##   godot --headless --path godot -- --stadiumtest --noupdate
## Prints PASS / FAIL per check, quits with exit code 0 when everything passed.

const STADIUM := preload("res://scripts/world/stadium.gd")

var main: Node
var player: CharacterBody3D
var passed := 0
var failed := 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
		print("[stadiumtest] PASS ", what)
	else:
		failed += 1
		print("[stadiumtest] FAIL ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func secs(s: float) -> void:
	await frames(int(s * Engine.physics_ticks_per_second))


func run(m: Node) -> void:
	main = m
	player = m.player
	await frames(30)
	var st: Node = main.stadium
	ok(st != null, "the stadium is built")
	print("[stadiumtest]   base y ", st.global_position.y if st else 0.0)
	if st == null:
		_done()
		return

	# ---- 1. Sonnet's own checks (bounds, old pitch, 4 gates, floodlights by day/night, a kick moves the ball)
	var fails: Array = st.self_test()
	for f in fails:
		print("[stadiumtest]   self_test: ", f)
	ok(fails.is_empty(), "stadium.self_test() is clean (%d problems)" % fails.size())
	ok(st.seat_count >= 10000, "seats: %d" % st.seat_count)

	# ---- 2. the old baked pitch, stand and floodlight tower are cut out of the town at import
	var stray := 0
	var space := player.get_world_3d().direct_space_state
	for p in [Vector3(-200, 0, -145), Vector3(-151, 0, -143), Vector3(-185, 0, -130)]:
		# a ray from high up: the first thing it meets must be the stadium (or the ground), never an old town mesh
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 60.0, p + Vector3.DOWN * 5.0, 1)
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and not st.is_ancestor_of(hit.collider) and hit.position.y > 1.0:
			stray += 1
			print("[stadiumtest]   old geometry at ", p, ": ", hit.collider.get_path(), " y=", hit.position.y)
	ok(stray == 0, "no old pitch stand / floodlight tower left inside the stadium")
	var trees_in := 0
	for mmi in get_tree().root.find_children("*", "MultiMeshInstance3D", true, false):
		if mmi.get_parent() and String(mmi.get_parent().name) == "Trees":
			var mm: MultiMesh = mmi.multimesh
			for i in mm.instance_count:
				var o: Vector3 = mmi.global_transform * mm.get_instance_transform(i).origin
				if STADIUM.covers(o.x, o.z):
					trees_in += 1
	ok(trees_in == 0, "no trees inside the stadium (%d)" % trees_in)
	var lamps_in := 0
	if main.get("lamps") and main.lamps.get("lamps") != null:
		for b: Vector3 in main.lamps.lamps:
			if STADIUM.covers(b.x, b.z):
				lamps_in += 1
	ok(lamps_in == 0, "no street lights inside the stadium (%d)" % lamps_in)

	# ---- 3. walk in through the north gate onto the pitch
	ok(main.spots.has("stadium"), "Travel lists the stadium")
	var s: Dictionary = main.spots.get("stadium", {})
	player.teleport(Vector3(float(s.x), float(s.y) + 0.5, float(s.z)), float(s.get("yaw", 0.0)))     # the spot faces the gate
	await secs(1.0)
	var start: Vector3 = player.global_position
	Input.action_press("move_forward")
	await secs(17.0)
	Input.action_release("move_forward")
	var p: Vector3 = player.global_position
	var lp := Vector2(p.x - STADIUM.CENTER.x, p.z - STADIUM.CENTER.y)
	print("[stadiumtest]   walked from ", start, " to ", p)
	ok(absf(lp.x) < STADIUM.HL and absf(lp.y) < STADIUM.HW, "walked from the north gate onto the pitch (%.1f, %.1f from the centre spot)" % [lp.x, lp.y])
	ok(p.y > -0.5 and p.y < 1.5, "feet on the grass, not sunk or floating (y %.2f)" % p.y)

	# ---- 4. the E offer near the ball, and a kick
	st._put_ball(lp.x + 0.0, lp.y - 1.2)
	await frames(5)
	var offer: Dictionary = st.best(player.global_position)
	ok(not offer.is_empty(), "E offer next to the ball (%s)" % offer.get("name", "none"))
	var before: Vector3 = st.ball.global_position
	var fwd: Vector3 = -(player.body as Node3D).global_basis.z
	st._player_kick(14.0)
	await frames(6)
	var flew: Vector3 = st.ball.linear_velocity
	ok(Vector2(flew.x, flew.z).normalized().dot(Vector2(fwd.x, fwd.z).normalized()) > 0.95, "the ball goes where the penguin looks, not behind it")
	await secs(1.0)
	ok(st.ball.global_position.distance_to(before) > 3.0, "the ball flies when kicked (%.1f m)" % st.ball.global_position.distance_to(before))

	# ---- 5. match day: players run, the ball moves, the score board works
	st.force_match = true
	await secs(1.0)
	ok(st.match_on, "match day starts")
	var b0: Vector3 = st.ball.global_position
	var moved := 0.0
	for i in 20:
		await secs(1.0)
		moved += st.ball.global_position.distance_to(b0)
		b0 = st.ball.global_position
	ok(moved > 15.0, "the players play the ball (%.0f m in 20 s)" % moved)
	st._goal(1)
	await frames(3)
	ok(st.score_home + st.score_away >= 1, "a goal counts on the scoreboard (%d - %d)" % [st.score_home, st.score_away])
	st.force_match = false
	await secs(0.5)
	ok(not st.match_on, "match day ends")

	# ---- 6. Penalty King
	var found := false
	for c in main.challenges.POOL:
		found = found or String(c.id) == "penalty3"
	ok(found, "Penalty King is in the challenge pool")
	_done()


func _done() -> void:
	print("[stadiumtest] %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)
