extends Node
## FPS benchmark + screenshot tour at fixed spots (G11 atmosphere work: "before" / "after" numbers).
##
##   godot --path godot -- --bench [--quality=high] [--benchout=/path/fps.txt]
##       stands at each spot of SPOTS with time frozen, waits for the world to settle, then measures the frame rate
##   godot --path godot -- --tour=/dir [--tourshots=sunrise,midday]
##       saves one screenshot per spot of SHOTS into /dir (used for the report)
##
## Not headless: it needs a real window and GPU to mean anything.

const SETTLE := 3.0
const MEASURE := 6.0

## name, player position, where the camera looks, hour, weather, how to get there ("" = teleport)
## 2026-12-24 (docs/CODE_JOBS.md job 1): the new places. Look at Vector3.ZERO = straight on as the place itself turns you.
const SPOTS := [
	["city_noon", Vector3(20, 0, -128), Vector3(20, 20, -172), 12.0, "clear", ""],
	["city_night", Vector3(20, 0, -128), Vector3(20, 20, -172), 22.0, "clear", ""],
	["beach_noon", Vector3(262, 0, -74), Vector3(330, 0, -74), 12.0, "clear", ""],
	["mountain_lake_noon", Vector3(28, 0, -298), Vector3(22, 6, -335), 12.0, "clear", ""],
	["roundabout_south", Vector3(-72, 0, -38), Vector3(-40, 14, -120), 12.0, "clear", ""],
	["mini_town", Vector3(-195, 0, 104), Vector3(-230, 4, 60), 12.0, "clear", ""],
	["kopala_heights", Vector3.ZERO, Vector3.ZERO, 12.0, "clear", "spot:heights"],
	["tower_lobby", Vector3.ZERO, Vector3.ZERO, 12.0, "clear", "tower:0"],
	["tower_office", Vector3.ZERO, Vector3.ZERO, 12.0, "clear", "tower:5"],
	["kopala_queen", Vector3.ZERO, Vector3.ZERO, 12.0, "clear", "ship:queen"],
	["oceanarium_hall", Vector3.ZERO, Vector3.ZERO, 12.0, "clear", "ocean:0"],
	["oceanarium_dome", Vector3.ZERO, Vector3.ZERO, 12.0, "clear", "ocean:1"],
]

var SHOTS := {
	"sunrise": [Vector3(268, 0, -74), Vector3(340, 8, -66), 6.15, "clear", ""],
	"midday": [Vector3(244, 0, -52), Vector3(150, 22, -150), 12.5, "clear", ""],
	"sunset": [Vector3(268, 0, -40), Vector3(150, 14, -52), 17.95, "cloudy", ""],
	"night_moon": [Vector3(268, 0, -74), Vector3(340, 30, -74), 21.0, "clear", ""],
	"storm": [Vector3(268, 0, -74), Vector3(340, 12, -90), 15.0, "storm", ""],
	"beach_rain": [Vector3(244, 0, -52), Vector3(200, 8, -110), 10.0, "rain", ""],
	"park_depth": [Vector3(0, 0, 0), Vector3(0, 0, 0), 12.0, "clear", "park"],
	"ocean_dropoff": [Vector3(0, 0, 0), Vector3(0, 0, 0), 12.0, "clear", "ocean"],
	"pool_depth": [Vector3(0, 0, 0), Vector3(0, 0, 0), 12.0, "clear", "pool"],
	# play-test 1 (REPORT_PLAYTEST1.md): [player, look at, hour, weather, "at", {indoor, spring, hold}]
	"pt_deep_ocean": [Vector3(427, -44, -74), Vector3(450, -49, -70), 12.0, "clear", "at", {"hold": true, "spring": 3.0}],
	"pt_waterfall": [Vector3(22, 0, -299), Vector3(19.8, 7, -337.8), 11.0, "clear", "at", {"spring": 4.5}],
	"pt_waterfall_base": [Vector3(27.5, 4.0, -327.0), Vector3(19.8, 0.6, -336.5), 11.0, "clear", "at", {"spring": 3.0, "hold": true}],
	"pt_waterfall_near": [Vector3(23.5, 0.75, -326.5), Vector3(19.8, 4, -338), 11.0, "clear", "at", {"spring": 3.5, "hold": true}],
	"pt_villa_pool": [Vector3(186, 0, 327.6), Vector3(186, 0, 331.5), 12.0, "clear", "at", {"spring": 3.5}],
	"pt_villa_aquarium": [Vector3(184.5, 1.0, 342.0), Vector3(187.8, 1.6, 344.2), 12.0, "clear", "at", {"indoor": true, "spring": 2.5}],
	"pt_villa_backdoor": [Vector3(189.8, 1.0, 344.6), Vector3(189.8, 1.4, 349.0), 12.0, "clear", "at", {"indoor": true, "spring": 2.5}],
	"pt_hotel_rain": [Vector3(214, 1.2, -118), Vector3(222, 1.6, -112), 10.0, "storm", "at", {"indoor": true, "spring": 3.0}],
	"pt_beach": [Vector3(258, 0, -96), Vector3(280, -1, -60), 11.0, "clear", "at", {"spring": 5.0}],
	"chk_water_a": [Vector3(180.0, 1.3, -112.0), Vector3(184.2, 1.3, -108.0), 12.0, "clear", "at", {"indoor": true, "spring": 3.0}],
	"chk_water_b": [Vector3(198.0, 1.3, -141.0), Vector3(202.4, 1.3, -137.0), 12.0, "clear", "at", {"indoor": true, "spring": 3.0}],
	"chk_water_c": [Vector3(210.5, 13.0, -87.0), Vector3(214.5, 12.9, -83.0), 12.0, "clear", "at", {"indoor": true, "spring": 3.0}],
	"chk_water_d": [Vector3(-140.0, 0.5, -64.0), Vector3(-135.0, 0.3, -60.0), 12.0, "clear", "at", {"indoor": true, "spring": 3.0}],
	"chk_water_e": [Vector3(13.0, 1.8, 38.0), Vector3(20.0, 1.8, 45.0), 12.0, "clear", "at", {"spring": 4.0}],
	"pt_swim": [Vector3(234, 0.0, -110), Vector3(234, 0, -100), 12.0, "clear", "at", {"spring": 4.0, "swim": true}],
	"pt_swim_wake": [Vector3(236, 0.0, -124), Vector3(236, 0, -96), 12.0, "clear", "at", {"spring": 4.5, "swim": true, "keep_moving": true}],
}

var main: Node
var lines: PackedStringArray = []


##   --benchspots=city_noon,mini_town   only these
##   --benchshots=/dir                  a picture of every spot (same camera each time: before / after)
##   --benchtry=groups|scripts|draw|a,b what is the limit here: one change at a time, each measured against its own "as it is"
##   --xmas                             Christmas snow Off / Light / Full at every spot
##   --benchwalk                        runs through the city and lists every frame over 100 ms
func bench(m: Node, out_path: String) -> void:
	main = m
	main.time_scale = 0.0
	process_mode = Node.PROCESS_MODE_ALWAYS
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)      # real numbers, not steps of 60 Hz
	Engine.max_fps = 0
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	await get_tree().create_timer(2.0).timeout
	var A: Dictionary = main._args
	_say("code=%s patch=%s" % [Boot.version, Boot.patch_mounted if Boot.patch_mounted != "" else "none"])
	_say("%s   renderer=%s preset=%s scale=%.2f shadows=%d msaa=%d view=%d gpu=%s window=%s" % [Time.get_datetime_string_from_system(), RenderingServer.get_current_rendering_method(), Settings.preset, Settings.scale, Settings.shadows, Settings.msaa, int(Settings.view), RenderingServer.get_video_adapter_name(), get_window().size])
	_say(_memory())
	_say("%-20s %6s %8s %8s %7s %9s %8s %9s %9s %8s" % ["spot", "fps", "median", "worst ms", "draws", "triangles", "video MB", "script ms", "physics ms", "gpu ms"])
	for s in SPOTS:
		if A.has("benchspots") and not (s[0] in String(A.benchspots).split(",")):
			continue
		await _go_to(s)
		await get_tree().create_timer(SETTLE).timeout
		if A.has("xmas"):                                      # --bench --xmas: Christmas snow Off / Light / Full, one after the other, then Off again
			for q in [0, 1, 2, 0]:
				Settings.snow = q
				Settings.changed.emit()
				await get_tree().create_timer(SETTLE).timeout
				var x := await _measure(MEASURE)
				_say("%-20s snow %-5s %6.1f fps, median %6.1f ms, draws %d, gpu %.1f ms" % [s[0], ["Off", "Light", "Full"][q], x.fps, x.median, x.draws, x.gpu])
			continue
		var r := await _measure(3.0 if A.has("benchquick") else MEASURE)            # --benchquick: while working on it
		_say("%-20s %6.1f %8.1f %8.1f %7d %9d %8.0f %9.1f %9.1f %8.1f" % [s[0], r.fps, r.median, r.worst, r.draws, r.tris, r.video, r.script, r.physics, r.gpu])
		if A.has("benchshots"):
			DirAccess.make_dir_recursive_absolute(String(A.benchshots))
			await RenderingServer.frame_post_draw
			get_viewport().get_texture().get_image().save_jpg(String(A.benchshots).path_join(String(s[0]) + ".jpg"), 0.9)
		if A.has("benchtry"):
			await _tries(String(A.benchtry))
	if A.has("benchwalk"):
		await _walk()
	_say(_memory())
	if out_path != "":
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		f.store_string("\n".join(lines) + "\n")
		f.close()
	OS.kill(OS.get_process_id())              # taking the whole world apart in good order costs minutes here


## what the whole app holds: RSS + swap from the system, and Godot's own books
func _memory() -> String:
	var kb := {}
	var f := FileAccess.open("/proc/self/status", FileAccess.READ)
	while f and not f.eof_reached():
		var w := f.get_line().replace("\t", " ").split(" ", false)
		if w.size() > 1:
			kb[w[0]] = int(w[1])
	return "memory: app %d MB (in RAM %d, swapped %d, highest %d), Godot objects %d MB, textures %d MB, meshes %d MB, nodes %d" % [(kb.get("VmRSS:", 0) + kb.get("VmSwap:", 0)) / 1024, kb.get("VmRSS:", 0) / 1024, kb.get("VmSwap:", 0) / 1024, kb.get("VmHWM:", 0) / 1024,
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0, Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.RENDER_BUFFER_MEM_USED) / 1048576.0, Performance.get_monitor(Performance.OBJECT_NODE_COUNT)]


func _say(l: String) -> void:
	lines.append(l)
	print("[bench] ", l)


func _measure(secs: float) -> Dictionary:
	var ms := PackedFloat32Array()
	var t := 0.0
	var script := 0.0
	var phys := 0.0
	var gpu := PackedFloat32Array()
	var vp := get_viewport().get_viewport_rid()
	await get_tree().process_frame
	var last := Time.get_ticks_usec()
	while t < secs:
		await get_tree().process_frame
		var now := Time.get_ticks_usec()
		var d := (now - last) / 1000.0
		last = now
		t += d / 1000.0
		ms.append(d)
		script += Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		phys += Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		gpu.append(RenderingServer.viewport_get_measured_render_time_gpu(vp))
	var n := ms.size()
	ms.sort()
	gpu.sort()                          # the first reading after a change can be garbage: the middle one counts
	return {"fps": n / t, "median": ms[n / 2], "worst": ms[n - 1], "script": script / n, "physics": phys / n, "gpu": gpu[n / 2],
		"draws": Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), "tris": Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		"video": Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0}


## the same way a player gets there, so everything that belongs to the place is loaded
func _go_to(s: Array) -> void:
	var how: String = s[5]
	if main.tower.level >= 0 and not how.begins_with("tower"):
		main.tower.level = -1
		main.tower._release()
	if how == "":
		await _stand(s[1], s[2], s[3], s[4])
		return
	main.hour = s[3]
	main.weather.force(s[4])
	main.player.set_physics_process(true)
	main.player.spring.spring_length = 4.0
	var w := how.split(":")
	match w[0]:
		"spot":
			main.go(w[1])
		"tower":
			var n := int(w[1])
			main.tower.level = n
			main.tower._want(n)
			await _steps(3)
			main.player.teleport(main.tower.at(n, main.tower.meta.elevator.exit_spawn_local if n > 0 else [0, 0.3, 18.0]), PI if n > 0 else 0.0, true)
		"ship":
			main.fleet.shift = 400.0 - main.fleet._clock           # the same minute of the round every time
			await main.fleet.board(main.fleet.ships[w[1]])
		"ocean":
			var O: Node3D = main.oceanarium
			main.fleet.on = null
			if not O.ready_:
				await O.travel_to()
			await get_tree().create_timer(1.0).timeout
			main.player.teleport(O.to_global(O._at(12.0, 0.0, 0.3)), O.rotation.y + PI, true)
			await get_tree().create_timer(1.5).timeout                # the hall is furnished when you are near
			if int(w[1]) == 1:
				O._arrive(1)
				await _steps(3)
				main.player.teleport(O.below.to_global(O.below.LIFT_AT + Vector3(0, 0.3, -2.5)), O.rotation.y, true)
	await _steps(4)
	main.player.pitch = -0.12


func _steps(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


# ------------------------------------------------------------------ what is the limit?
func _tries(which: String) -> void:
	var list: Array = []
	var kids: Array = main.get_children().filter(func(c): return c != self and c != main.player and c.name != "World")     # stopping World takes the floor away
	if "count" in which.split(","):
		await _count()
	if "scripts" in which.split(","):
		await _scripts(kids)
	for w in which.split(","):
		match w:
			"draw":
				list.append_array(["quarter", "msaa0", "noshadow", "water0", "notrees", "nosmall", "noglow", "noclouds", "nofog", "nohud", "no3d"])
			"count", "scripts":
				pass
			"groups":
				for c in kids:
					if c is Node3D and (c as Node3D).visible:
						list.append("hide:" + String(c.name))
				for c in main.find_children("world_*", "Node3D", true, false):
					if c.get_parent().name == "World" or String(c.scene_file_path).contains("world_"):
						list.append("hidepath:" + String(main.get_path_to(c)))
			_:
				list.append(w)
	if list.is_empty():
		return
	var base := await _measure(3.0)
	_say("    %-44s %6.1f ms" % ["as it is", base.median])
	for i in list.size():
		var undo := _change(list[i])
		if not undo.is_valid():
			continue
		await get_tree().create_timer(0.5, true).timeout
		var r := await _measure(2.5)
		undo.call()
		await get_tree().create_timer(0.3, true).timeout
		var again := await _measure(2.5)                           # before and after: this laptop is never equally fast twice
		var before: float = base.median
		base = again
		again = {"median": (before + again.median) * 0.5}
		if not String(list[i]).contains(":"):
			_say("    %-30s %6.1f ms against %6.1f and %6.1f   gives %+6.1f ms   draws %5d  tris %8d  script %5.1f  gpu %5.1f" % [list[i], r.median, before, base.median, again.median - r.median, r.draws, r.tris, r.script, r.gpu])
			continue
		if absf(base.median - r.median) > base.median * 0.02 or not String(list[i]).contains(":"):
			_say("    %-44s %6.1f ms   gives %+6.1f ms   draws %5d  tris %8d  script %5.1f  gpu %5.1f" % [list[i], r.median, base.median - r.median, r.draws, r.tris, r.script, r.gpu])
		if i % 8 == 7:
			base = await _measure(2.5)
			_say("    %-44s %6.1f ms" % ["as it is", base.median])


## who draws the triangles: exact counts, the game stands still. Each line: draw calls and triangles that go when this is hidden.
func _count() -> void:
	get_tree().paused = true
	var now := func() -> Array:
		await get_tree().process_frame
		await get_tree().process_frame
		await get_tree().process_frame
		return [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)]
	var all: Array = await now.call()
	var rows: Array = []
	var list: Array = []
	for c in main.get_children():
		if c is Node3D and c.name != "World" and c != main.player:
			list.append(c)
	list.append(main.player)
	list.append_array(main.get_node("World").get_children())
	if main._args.has("benchdeep"):                                  # --benchdeep=OpenSea,World/Hotel: look inside these too
		for q in String(main._args.benchdeep).split(","):
			var dn := main.get_node_or_null(NodePath(q))
			if dn:
				for c in dn.get_children():
					list.append(c)
					if c.name == "Merged" or c.get_child_count() > 0 and c.get_child_count() < 40:
						list.append_array(c.get_children())
	for big in [main.fleet, main.oceanarium, main.tower, main.get_node("Atmosphere"), main.residents]:
		if big:
			list.append_array(big.get_children())
	for n in list:
		if not n is Node3D or not n.visible:
			continue
		n.visible = false
		var w: Array = await now.call()
		n.visible = true
		if all[1] - w[1] > all[1] * 0.01 or all[0] - w[0] > 9:
			rows.append([all[1] - w[1], all[0] - w[0], String(main.get_path_to(n))])
	var sh: int = Settings.shadows
	main.sun.shadow_enabled = false
	main.moon.shadow_enabled = false
	var ns: Array = await now.call()
	rows.append([all[1] - ns[1], all[0] - ns[0], "(all of it in the shadow pass)"])
	main.sun.shadow_enabled = sh > 0
	var vp := get_viewport()
	for l in [2.0, 4.0, 8.0]:
		vp.mesh_lod_threshold = l
		var w: Array = await now.call()
		rows.append([all[1] - w[1], all[0] - w[0], "(simpler far models, lod %d px)" % l])
	vp.mesh_lod_threshold = Settings.lod
	for n in list:                                                   # whose shadows
		if not n is Node3D or not n.visible or String(n.name) in ["Sun", "Moon", "Atmosphere"]:
			continue
		var off: Array = n.find_children("*", "GeometryInstance3D", true, false).filter(func(g): return g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_ON or g.cast_shadow == GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY)
		if off.is_empty():
			continue
		var was: Array = off.map(func(g): return g.cast_shadow)
		for g in off:
			g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var w: Array = await now.call()
		for q in off.size():
			off[q].cast_shadow = was[q]
		if all[1] - w[1] > all[1] * 0.015 or all[0] - w[0] > 9:
			rows.append([all[1] - w[1], all[0] - w[0], "shadows of " + String(main.get_path_to(n))])
	get_tree().paused = false
	Settings.changed.emit()
	rows.sort_custom(func(a, b): return a[0] > b[0])
	_say("    counts: %d draws, %d triangles" % all)
	for r in rows.slice(0, int(main._args.get("benchrows", "26"))):
		_say("      %8d tris %5d draws  %s" % r)


## what the scripts cost: 3D off, so a frame is only scripts, physics and the HUD, and small things can be seen
func _scripts(kids: Array) -> void:
	get_viewport().disable_3d = true
	var base: Dictionary = await _measure(2.5)
	_say("    scripts only: %.1f ms a frame" % base.median)
	for w in ["paused", "nophysics", "nohud"]:
		var undo := _change(w)
		var r: Dictionary = await _measure(1.5)
		undo.call()
		_say("      %-22s gives %+6.1f ms" % [w, base.median - r.median])
	var rows: Array = []
	for c in kids:
		if main.player.is_on_floor() and c in [main.fleet, main.oceanarium, main.tower] and c.is_ancestor_of(main.player):
			continue
		var undo := _change("stop:" + String(c.name))
		var r: Dictionary = await _measure(1.2)
		undo.call()
		rows.append([base.median - r.median, String(c.name)])
	rows.sort_custom(func(a, b): return a[0] > b[0])
	for r in rows.slice(0, 12):
		_say("      stop %-22s gives %+6.1f ms" % [r[1], r[0]])
	get_viewport().disable_3d = false


func _set_all(d: Dictionary) -> Callable:
	var old := {}
	for k in d:
		old[k] = Settings.get(k)
		Settings.set(k, d[k])
	Settings.changed.emit()
	return func():
		for k in old:
			Settings.set(k, old[k])
		Settings.changed.emit()


func _change(what: String) -> Callable:
	var vp := get_viewport()
	match what:
		"quarter":
			vp.scaling_3d_scale = 0.25
			return func(): vp.scaling_3d_scale = Settings.scale
		"msaa0":
			var m := vp.msaa_3d
			vp.msaa_3d = Viewport.MSAA_DISABLED
			return func(): vp.msaa_3d = m
		"noshadow": return _set_all({"shadows": 0, "moon_shadows": false})
		"water0": return _set_all({"water_q": 0})
		"noglow": return _set_all({"glow": false})
		"noclouds": return _set_all({"clouds": 0, "cloud_banks": false})
		"nofog": return _set_all({"fog_fx": false})
		"notrees", "nosmall":
			var g := get_tree().get_nodes_in_group("trees" if what == "notrees" else "world_small").filter(func(n): return n.visible)
			for n in g:
				n.visible = false
			return func():
				for n in g:
					n.visible = true
		"lod2", "lod4":
			vp.mesh_lod_threshold = float(what.trim_prefix("lod"))
			return func(): vp.mesh_lod_threshold = Settings.lod
		"scale1":
			vp.scaling_3d_scale = 1.0
			return func(): vp.scaling_3d_scale = Settings.scale
		"nohud":
			var l := main.find_children("*", "CanvasLayer", true, false).filter(func(n): return n.visible)
			for n in l:
				n.visible = false
			return func():
				for n in l:
					n.visible = true
		"no3d":
			vp.disable_3d = true
			return func(): vp.disable_3d = false
		"paused":
			get_tree().paused = true
			return func(): get_tree().paused = false
		"nophysics":
			PhysicsServer3D.set_active(false)
			return func(): PhysicsServer3D.set_active(true)
		"unshaded":
			vp.debug_draw = Viewport.DEBUG_DRAW_UNSHADED
			return func(): vp.debug_draw = Viewport.DEBUG_DRAW_DISABLED
		"atlas2048", "atlas1024":
			RenderingServer.directional_shadow_atlas_set_size(int(what.trim_prefix("atlas")), true)
			return func(): RenderingServer.directional_shadow_atlas_set_size(4096, true)
		"split1":
			main.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
			return func(): main.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		"noreflect": return _set_all({"sky_reflect": false})
		"stillsky":
			var sk: Sky = main.env.sky
			var pm := sk.process_mode
			sk.process_mode = Sky.PROCESS_MODE_QUALITY
			main.atmos.process_mode = Node.PROCESS_MODE_DISABLED
			return func():
				sk.process_mode = pm
				main.atmos.process_mode = Node.PROCESS_MODE_INHERIT
		"nosky":
			var bg: int = main.env.background_mode
			main.env.background_mode = Environment.BG_COLOR
			return func(): main.env.background_mode = bg
		"nolamps":
			var ls := main.find_children("*", "OmniLight3D", true, false) + main.find_children("*", "SpotLight3D", true, false)
			ls = ls.filter(func(l): return l.visible)
			for l in ls:
				l.visible = false
			print("[bench]     (", ls.size(), " lamps)")
			return func():
				for l in ls:
					l.visible = true
		"longshadows":
			main.get_node("IndoorShadows").process_mode = Node.PROCESS_MODE_DISABLED
			main.sun.directional_shadow_max_distance = 120.0
			main.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
			return func(): main.get_node("IndoorShadows").process_mode = Node.PROCESS_MODE_INHERIT
		"ticks30":
			Engine.physics_ticks_per_second = 30
			return func(): Engine.physics_ticks_per_second = 60
		"nominimap":
			main.minimap.process_mode = Node.PROCESS_MODE_DISABLED
			main.minimap.visible = false
			return func():
				main.minimap.process_mode = Node.PROCESS_MODE_INHERIT
				main.minimap.visible = true
		"nopeople": return _set_all({"residents": 0, "traffic": 0})
	var w := what.split(":", true, 1)
	if w.size() < 2:
		return Callable()
	var n: Node = main.get_node_or_null(NodePath(w[1]))
	if n == null:
		return Callable()
	if w[0] == "stop":
		var p := n.process_mode
		n.process_mode = Node.PROCESS_MODE_DISABLED
		return func(): n.process_mode = p
	if not n.visible:
		return Callable()
	n.visible = false
	return func(): n.visible = true


## a run through the city and out at the south: the hitches a player feels
func _walk() -> void:
	var P: CharacterBody3D = main.player
	if main._args.has("benchticks"):
		Engine.physics_ticks_per_second = int(main._args.benchticks)
	main.hour = 12.0
	main.weather.force("clear")
	main.go("city")
	await get_tree().create_timer(3.0).timeout
	var way := [Vector3(-15, 0, -132), Vector3(-60, 0, -118), Vector3(-72, 0, -38), Vector3(-120, 0, -45), Vector3(-170, 0, -20), Vector3(-170, 0, 60), Vector3(-195, 0, 104)]
	var ms := PackedFloat32Array()
	var bad := []
	Input.action_press("move_forward")
	Input.action_press("run")
	var last := Time.get_ticks_usec()
	var had := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
	var many := 0
	for q in way:
		var t := 0.0
		var still := 0.0
		var from := P.global_position
		while t < 25.0:
			if t - still > 3.0:                                    # against a wall: on to the next corner
				if P.global_position.distance_to(from) < 2.0:
					break
				still = t
				from = P.global_position
			var d: Vector3 = q - P.global_position
			if Vector2(d.x, d.z).length() < 4.0:
				break
			P.yaw = lerp_angle(P.yaw, atan2(-d.x, -d.z), 0.2)
			await get_tree().process_frame
			var now := Time.get_ticks_usec()
			ms.append((now - last) / 1000.0)
			t += (now - last) / 1e6
			if ms[-1] > 100.0:
				var n := int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))
				if ms[-1] > 300.0:
					many += 1
				bad.append("%d ms at %s  nodes %+d  resources %d  textures %d MB  script %d ms physics %d ms" % [ms[-1], P.global_position.snapped(Vector3.ONE), n - had, Performance.get_monitor(Performance.OBJECT_RESOURCE_COUNT), Performance.get_monitor(Performance.RENDER_TEXTURE_MEM_USED) / 1e6, Performance.get_monitor(Performance.TIME_PROCESS) * 1000, Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000])
				had = n
			last = now
	Input.action_release("move_forward")
	Input.action_release("run")
	var total := 0.0
	for v in ms:
		total += v
	var srt := ms.duplicate()
	srt.sort()
	_say("walk: %.1f fps, median %.1f ms, 99%% %.1f ms, worst %.1f ms, %d of %d frames over 100 ms" % [ms.size() * 1000.0 / total, srt[srt.size() / 2], srt[int(srt.size() * 0.99)], srt[-1], bad.size(), ms.size()])
	_say("walk: %d frames over 300 ms" % many)
	bad.sort_custom(func(a, b): return int(a) > int(b))
	for b in bad.slice(0, 14):
		_say("    " + b)


func tour(m: Node, dir: String, only: String) -> void:
	main = m
	main.time_scale = 0.0
	DirAccess.make_dir_recursive_absolute(dir)
	if main.hud:
		main.hud.visible = false
	await get_tree().create_timer(2.0).timeout
	for k in SHOTS:
		if only != "" and not (k in only.split(",")):
			continue
		var s: Array = SHOTS[k]
		if s[4] == "at":
			await _at(s)
		elif s[4] != "":
			await _underwater(s[4])
		else:
			await _stand(s[0], s[1], s[2], s[3])
		await get_tree().create_timer(4.0).timeout
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(dir.path_join(k + ".png"))
		Input.action_release("move_forward")
		print("[tour] saved ", dir.path_join(k + ".png"), "  weather=", main.weather.state if main.weather else "-", " cloud=", main.weather.cloud if main.weather else -1.0, " hour=", main.hour)
		if k.begins_with("pt_waterfall") and main.falls:
			var fb: Node3D = main.falls.bases[0].fx
			print("[tour]   falls ", main.falls.state(), " fx visible_in_tree=", fb.is_visible_in_tree(), " mist emitting=", main.falls.bases[0].mist.emitting, " cam=", get_viewport().get_camera_3d().global_position, " base=", main.falls.bases[0].at)
	get_tree().quit()


func _stand(p: Vector3, look: Vector3, hour: float, weather: String) -> void:
	main.hour = hour
	if main.get("weather") != null and main.weather != null:
		main.weather.force(weather)
	var pl: CharacterBody3D = main.player
	pl.set_physics_process(true)
	pl.spring.spring_length = 4.0
	pl.teleport(p, 0.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_face(look)


func _at(s: Array) -> void:
	var o: Dictionary = s[5]
	main.hour = s[2]
	if main.weather != null:
		main.weather.force(s[3])
		if s[3] == "storm" or s[3] == "rain":
			main.weather.wet = 1.0
	var pl: CharacterBody3D = main.player
	pl.set_physics_process(true)
	pl.spring.spring_length = o.get("spring", 4.0)
	if o.get("hold", false):
		pl.global_position = s[0]
		pl.velocity = Vector3.ZERO
		pl.set_physics_process(false)
	else:
		pl.teleport(s[0], 0.0, o.get("indoor", false))
	if o.get("swim", false):
		pl.global_position = Vector3(s[0].x, main.water.surface_at(s[0]) - 1.2, s[0].z)
		Input.action_press("move_forward")
	await get_tree().physics_frame
	await get_tree().physics_frame
	_face(s[1])
	if o.get("keep_moving", false):
		pl.pitch = -0.08                   # swim along the surface (forward follows the view in the water)
	pl.cam_pivot.rotation = Vector3(pl.pitch, pl.yaw, 0.0)
	if o.get("swim", false) and not o.get("keep_moving", false):
		await get_tree().create_timer(2.5).timeout
		Input.action_release("move_forward")


func _face(look: Vector3) -> void:
	var pl: CharacterBody3D = main.player
	var cam: Vector3 = pl.camera.global_position
	var d: Vector3 = look - cam
	pl.yaw = atan2(-d.x, -d.z)
	pl.body.rotation.y = pl.yaw
	pl.pitch = clampf(atan2(d.y, Vector2(d.x, d.z).length()), -1.2, 0.6)


## Underwater views: the player is put into deep water and held there (the swim code would float them up).
func _underwater(which: String) -> void:
	main.hour = 12.0
	if main.get("weather") != null and main.weather != null:
		main.weather.force("clear")
	var pl: CharacterBody3D = main.player
	var spots := {
		"park": [Vector3(-5, -2.2, 180), Vector3(10, -4.0, 196)],
		"ocean": [Vector3(300, -3.0, -74), Vector3(360, -14.0, -74)],
		"pool": [Vector3(231, -0.9, -122), Vector3(234, -2.6, -100)],
	}
	var s: Array = spots[which]
	if main.get("water") != null and main.water != null and main.water.has_method("view_spot"):
		s = main.water.view_spot(which, s)
	pl.global_position = s[0]
	pl.velocity = Vector3.ZERO
	pl.set_physics_process(false)
	pl.spring.spring_length = 1.8
	await get_tree().physics_frame
	_face(s[1])
	pl.cam_pivot.rotation = Vector3(pl.pitch, pl.yaw, 0.0)
	await get_tree().create_timer(0.5).timeout
	pl.set_physics_process(false)
