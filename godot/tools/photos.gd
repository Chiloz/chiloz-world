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
		m.hour = float(s.get("hour", 11.0))
		cam.fov = float(s.get("fov", 70))
		cam.look_at_from_position(e, t, Vector3.UP)
		m.player.global_position = e + Vector3(0, 0.0 if s.has("level") else 3.0, 0)   # things stream in round the player
		m.player.velocity = Vector3.ZERO
		m.player.set_physics_process(false)
		cam.current = true
		for i in int(s.get("frames", 10)):
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(s.out)
		print("[photos] ", s.out)
	get_tree().quit()
