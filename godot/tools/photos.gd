extends Node
## Many pictures in one run (2026-12-22), for checking looks without starting the game for each one.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --path godot --rendering-driver opengl3 --rendering-method gl_compatibility
##     --resolution 1280x720 -- --photos=/tmp/list.json --noupdate --offline
##   ship: "queen" (scripts/sea/fleet.gd): in that liner's frame, clock: seconds into the fleet's 20 minute round.
## list.json: [{"out": "/tmp/a.png", "hour": 18.4, "eye": [x,y,z], "at": [x,y,z], "house": 2, "level": 3, "fov": 70}]
##   house: eye/at are in that Kopala Heights villa's design frame (front -Z);  level: in JOKACHI TOWER on that floor.


func run(m: Node) -> void:
	for i in 30:
		await get_tree().process_frame
	if m.hud:
		m.hud.visible = false
	for c in m.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	m.player.visible = false
	if m.weather and not m._args.has("weather"):
		m.weather.force("clear")
	var cam := Camera3D.new()
	cam.far = 2000.0
	m.add_child(cam)
	cam.current = true
	if m._args.has("mallphotos") and m.mall:                    # Riverdale Mall furnished and busy: give its people two minutes first
		m.player.set_physics_process(false)
		m.player.global_position = m.mall.W(0, 18, 0)
		m.mall.now()
		RenderingServer.render_loop_enabled = false
		for i in 900:
			m.mall.people._process(0.1)
		if m._args.has("sitters"):                              # six of them at the two nearest tables
			var near: Array = m.mall.seats.filter(func(e): return e.kind == "food")
			near.sort_custom(func(a, b): return a.pos.distance_to(m.mall.W(-11, -27, 0)) < b.pos.distance_to(m.mall.W(-11, -27, 0)))
			for i in 7:
				var w: Dictionary = m.mall.people.shoppers[i]
				m.mall.people._leave_seat(w)
				near[i].by = w.node
				w.merge({"seat": near[i], "path": [], "do": "sit", "wait": 99.0, "lv": 0}, true)
				w.node.position = near[i].pos
		RenderingServer.render_loop_enabled = true
	for s in JSON.parse_string(FileAccess.get_file_as_string(m._args.photos)):
		var e := Vector3(s.eye[0], s.eye[1], s.eye[2])
		var t := Vector3(s.at[0], s.at[1], s.at[2])
		if s.has("house"):
			var v: Node3D = m.villas.houses[int(s.house)]
			e = v.to_global(v.P(e))
			t = v.to_global(v.P(t))
		if s.has("level"):
			m.tower.owner_access = true
			if m.tower.level != int(s.level):
				m.tower.level = int(s.level)
				m.tower._want(int(s.level))
			var off: Vector3 = m.tower.base + Vector3(0, m.tower.elev_of(int(s.level)), 0)
			e += off
			t += off
		if s.has("ocean"):                                      # eye and at in the Oceanarium: "hall" or "sea" (the halls under it)
			var O: Node3D = m.oceanarium
			if not O.ready_:
				ResourceLoader.load_threaded_request(O.FILE)
				O._load()
			if O.inside == null:
				O._furnish()
			if O.at != (1 if s.ocean == "sea" else 0):
				O._arrive(1 if s.ocean == "sea" else 0)
			O.set_process(false)
			cam.environment = O.below.env if s.ocean == "sea" else null
			if s.has("feed") and O.below:
				O.below.feeding = 20.0
			var F: Node3D = O.below if s.ocean == "sea" else O
			e = F.to_global(e)
			t = F.to_global(t)
		if s.has("clock"):                                      # the fleet at this second of its 20 minute round
			m.fleet.frozen = float(s.clock)
			m.fleet._physics_process(0.016)
		if s.has("ship"):                                       # eye and at in this liner's own frame
			var L: Node3D = m.fleet.ships[s.ship]
			L.now()
			e = L.to_global(e)
			t = L.to_global(t)
		if s.has("film"):                                       # Riverdale Mall's cinema: [film, second]
			m.mall.cinema.film.start(int(s.film[0]))
			m.mall.cinema.film.t = float(s.film[1])
		if s.has("arcade"):
			m.game.inv.k = 50
			m.mall.arcade.play()
			for i in 260:
				m.mall.arcade.tick(0.04, 0.0)
		m.hour = float(s.get("hour", 11.0))
		cam.fov = float(s.get("fov", 70))
		cam.look_at_from_position(e, t, Vector3.UP)
		m.player.global_position = e + Vector3(0, 0.0 if s.has("level") else (-1.2 if s.has("here") else 3.0), 0)   # things stream in round the player
		m.player.velocity = Vector3.ZERO
		m.player.set_physics_process(false)
		if s.has("me"):                                         # "me": [x, z]: the player really stands there
			var q := PhysicsRayQueryParameters3D.create(Vector3(s.me[0], 60, s.me[1]), Vector3(s.me[0], -20, s.me[1]), 1)
			var hit: Dictionary = m.get_world_3d().direct_space_state.intersect_ray(q)
			m.player.global_position = hit.position
			print("[photos]    stands on ", hit.collider.get_path(), " ", hit.position)
		cam.current = true
		for i in int(s.get("frames", 10)):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(s.out)
		print("[photos] ", s.out, "  draw calls ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), "  triangles ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))
		if s.has("lamps"):                                      # "lamps": [x, z]: every lamp and post near there
			var L: Node = m.get_node("Lamps")
			var q := Vector2(s.lamps[0], s.lamps[1])
			for i in L.lamps.size():
				if Vector2(L.lamps[i].x, L.lamps[i].z).distance_to(q) < 14.0:
					print("[photos]    bulb ", L.lamps[i], " ground ", L.grounds[i])
			for b in L.bases:
				if Vector2(b.x, b.z).distance_to(q) < 14.0:
					print("[photos]    base ", b)
			for g in L.get_children():
				if g is MultiMeshInstance3D and String(g.name).begins_with("Posts"):
					for i in g.multimesh.instance_count:
						var o: Vector3 = g.multimesh.get_instance_transform(i).origin
						if Vector2(o.x, o.z).distance_to(q) < 14.0:
							print("[photos]    post ", g.name, " ", o, " visible ", g.is_visible_in_tree(), " mesh ", g.multimesh.mesh.get_aabb())
		if s.has("probe"):                                      # "probe": [x, z]: what is solid along a cross through this spot
			for axis in 2:
				for i in 25:
					var d := (i - 12) * 0.25
					var x: float = s.probe[0] + (d if axis == 0 else 0.0)
					var z: float = s.probe[1] + (d if axis == 1 else 0.0)
					var pq := PhysicsRayQueryParameters3D.create(Vector3(x, 60, z), Vector3(x, -20, z), 1)
					var h: Dictionary = m.get_world_3d().direct_space_state.intersect_ray(pq)
					if not h.is_empty():
						print("[photos]    %.2f %.2f: %.3f %s" % [x, z, h.position.y, String(h.collider.get_path()).trim_prefix("/root/Main/")])
		if s.has("ask"):                                        # "ask": [x, y] in the picture: what is that thing?
			_ask(m, cam, Vector2(s.ask[0], s.ask[1]))
	get_tree().quit()


## everything small whose middle is drawn within 25 pixels of q, nearest first
func _ask(m: Node, cam: Camera3D, q: Vector2) -> void:
	var out := []
	for g in m.get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		if not (g as Node3D).is_visible_in_tree():
			continue
		var at := []
		if g is MultiMeshInstance3D and g.multimesh:
			for i in mini(g.multimesh.instance_count, 4000):
				at.append(g.global_transform * g.multimesh.get_instance_transform(i).origin)
		else:
			var box: AABB = g.get_aabb()
			if box.size.length() > float(m._args.get("askmax", 40.0)):
				continue
			at.append(g.global_transform * box.get_center())
		for p in at:
			if not cam.is_position_behind(p):
				var d := cam.unproject_position(p).distance_to(q)
				if d < 25.0:
					out.append([d, g.get_path(), (p as Vector3).snappedf(0.1), snappedf(cam.global_position.distance_to(p), 0.1)])
	out.sort_custom(func(a, b): return a[0] < b[0])
	for o in out.slice(0, 8):
		print("[photos]    %.0f px: %s at %s, %s m away" % o)
