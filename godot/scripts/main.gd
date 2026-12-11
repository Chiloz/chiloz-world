extends Node3D
## Chiloz World (app): sets up controls, sky, sun and moon, the day/night cycle, the HUD,
## and drops the player in the middle of KOPALA city.
##
## Test hooks from the command line (after `--`):
##   --shot=/tmp/a.png   save a screenshot after the world settles, then quit
##   --spot=beach        start at a named spot (see world/spots.json)
##   --hour=18.5         start at that time of day

const DAY_MINUTES := 24.0            # one game day = 24 real minutes (T speeds it up)

@onready var player: CharacterBody3D = $Player

var hour := 10.0
var time_scale := 1.0
var spots := {}
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var hud: CanvasLayer
var residents: Node3D
var tower: Node3D
var lifts: Node3D
var game: Node3D          # G4 gameplay: dialogue, kwacha, shops, quests, coins, fishing (scripts/game/)
var _offer := {}          # the "press E" offer on screen right now
var _args := {}
var _frames := 0
var _spawned := false


func _enter_tree() -> void:
	_bind("move_forward", [KEY_W, KEY_UP])
	_bind("move_back", [KEY_S, KEY_DOWN])
	_bind("move_left", [KEY_A, KEY_LEFT])
	_bind("move_right", [KEY_D, KEY_RIGHT])
	_bind("jump", [KEY_SPACE])
	_bind("run", [KEY_SHIFT])
	_bind("run_toggle", [KEY_CAPSLOCK])
	_bind("interact", [KEY_E])
	_bind("fast_time", [KEY_T])
	_bind("map", [KEY_M])
	_bind("toggle_hud", [KEY_F1])
	_bind("bag", [KEY_TAB])
	_bind("journal", [KEY_Q, KEY_J])


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if _args.has("hour"):
		hour = float(_args.hour)
	if _args.has("quality"):
		Settings.use(_args.quality)
	var f := FileAccess.open("res://world/spots.json", FileAccess.READ)
	if f:
		spots = JSON.parse_string(f.get_as_text())
	_build_sky()
	hud = preload("res://scripts/hud.gd").new()
	hud.name = "HUD"
	add_child(hud)
	hud.setup(self, player)
	var res := preload("res://scripts/residents.gd").new()
	res.name = "Residents"
	add_child(res)
	residents = res
	lifts = preload("res://scripts/lifts.gd").new()
	lifts.name = "Lifts"
	add_child(lifts)
	tower = preload("res://scripts/tower.gd").new()
	tower.name = "Tower"
	add_child(tower)
	game = preload("res://scripts/game/gameplay.gd").new()
	game.name = "Gameplay"
	add_child(game)
	Settings.changed.connect(apply_settings)
	apply_settings()


func apply_settings() -> void:
	Settings.apply(self, sun, env, player.camera)
	if hud:
		hud.fps_visible(Settings.show_fps)


func _bind(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


func go(spot: String) -> void:
	if not spots.has(spot):
		return
	var s: Dictionary = spots[spot]
	player.teleport(Vector3(s.x, s.get("y", 0.0), s.z), float(s.get("yaw", 0.0)))
	if hud:
		hud.toast(spot.capitalize())


func _physics_process(_delta: float) -> void:
	if _spawned:
		_interactions()
	if not _spawned:
		_frames += 1
		if _frames >= 3:            # physics bodies from the imported world are in the space now
			_spawned = true
			go(_args.get("spot", "city"))
			residents.setup(self, player)
			tower.setup(self, player)
			lifts.setup(self, player)
			game.setup(self, player, residents)
			if _args.has("g4demo"):          # test hook: --g4demo=talk|shop|bag|quests|atlas sets up that screen for a screenshot
				var d: Node = preload("res://tools/gameplay_test.gd").new()
				add_child(d)
				d.demo(self, String(_args.g4demo))
			if _args.has("g4test"):
				var t: Node = preload("res://tools/gameplay_test.gd").new()
				add_child(t)
				t.run(self)
			if _args.has("tower"):       # test hook: --tower=N walks into JOKACHI TOWER and rides to level N
				var n := int(_args.tower)
				tower.level = n
				tower._want(n)
				await get_tree().physics_frame
				await get_tree().physics_frame
				var spot: Array = tower.meta.elevator.exit_spawn_local if n > 0 else [0, 0.3, 22.9]
				player.teleport(tower.at(n, spot), PI if n > 0 else 0.0, true)
			if _args.has("at"):            # test hook: --at=x,y,z puts the player there (indoors)
				var a: PackedFloat64Array = str_to_var("PackedFloat64Array(" + _args.at + ")")
				player.teleport(Vector3(a[0], a[1], a[2]), float(_args.get("yaw", "0")), true)
			if _args.has("talktest") and residents.people.size() > 0:   # test hook: a resident walks up and says hi
				var r: Dictionary = residents.people[0]
				r.node.global_position = player.global_position + Vector3(0.4, 0.0, -2.4)
				r.ground = r.node.global_position.y
				residents.talk(r)
				r.talk = 9999.0
			if _args.has("zoom"):
				player.spring.spring_length = float(_args.zoom)
				player.spring.collision_mask = 0
			if _args.has("pitch"):
				player.pitch = float(_args.pitch)
			if _args.has("yaw"):
				player.yaw = float(_args.yaw)
			if _args.has("settings"):
				hud.toggle_settings()
			if _args.has("eye"):            # test camera: --eye=x,y,z --at=x,y,z
				var e: PackedFloat64Array = str_to_var("PackedFloat64Array(" + _args.eye + ")")
				var t: PackedFloat64Array = str_to_var("PackedFloat64Array(" + _args.get("at", "20,0,-140") + ")")
				var cam := Camera3D.new()
				cam.far = 2000.0
				add_child(cam)
				cam.look_at_from_position(Vector3(e[0], e[1], e[2]), Vector3(t[0], t[1], t[2]), Vector3.UP)
				cam.current = true


## One "press E" for everything (interact.js): each provider offers its nearest thing, the closest offer wins.
## An offer is {d, name, actions: [{label, run}]} (or the older {d, text, action}). E runs action 1, Shift+E action 2,
## and the prompt pills can be tapped.
func _interactions() -> void:
	var best := {}
	if not hud.panel_open():
		for prov in [tower, lifts, residents, game]:
			var o: Dictionary = prov.best(player.global_position)
			if not o.is_empty() and (best.is_empty() or o.d < best.d):
				best = o
	if not best.is_empty() and not best.has("actions"):
		best = {"d": best.d, "name": "", "actions": [{"label": best.text, "run": best.action}]}
	var sig := ""
	if not best.is_empty():
		sig = String(best.name) + "|" + "|".join(best.actions.map(func(a): return String(a.label)))
	if sig != _offer.get("sig", ""):
		hud.prompt(best.get("name", ""), best.get("actions", []))
	_offer = best
	if not best.is_empty():
		_offer.sig = sig
		if Input.is_action_just_pressed("interact"):
			var k := 1 if Input.is_key_pressed(KEY_SHIFT) and best.actions.size() > 1 else 0
			best.actions[k].run.call()


func interact_now() -> void:        # the TALK / USE button on phones
	if not _offer.is_empty():
		_offer.actions[0].run.call()


func _process(delta: float) -> void:
	if _spawned and not _args.has("shot"):
		var msg: String = Settings.watch(delta)
		if msg != "":
			hud.toast(msg, 5.0)
	var fast := Input.is_action_pressed("fast_time")
	hour = fmod(hour + delta * (24.0 / (DAY_MINUTES * 60.0)) * (40.0 if fast else time_scale), 24.0)
	_update_sky()
	if _args.has("shot") and _spawned:
		_frames += 1
		if _frames == int(_args.get("shotframes", "150")):
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.save_png(_args.shot)
			if _args.has("stats"):
				print("[stats] preset=%s scale=%.2f shadows=%d" % [Settings.preset, Settings.scale, Settings.shadows])
				print("[stats] draw_calls=%d objects=%d primitives=%d nodes=%d" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
			print("[shot] saved ", _args.shot)
			get_tree().quit()


func _build_sky() -> void:
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sun_angle_max = 25.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.55
	env.tonemap_exposure = 0.82
	env.tonemap_white = 6.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.7, 0.78, 0.86)
	env.fog_sky_affect = 0.4
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	add_child(sun)
	moon = DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Color(0.55, 0.65, 0.9)
	moon.shadow_enabled = false
	add_child(moon)
	_update_sky()


func _update_sky() -> void:
	# sun goes round once a day: up at 06:00, highest at 12:00, down at 18:00; it rises in the east (+X)
	var a := (hour - 6.0) / 12.0 * PI
	var elev := sin(a)
	sun.look_at_from_position(Vector3.ZERO, -Vector3(cos(a), sin(a), 0.25).normalized(), Vector3.UP)
	moon.look_at_from_position(Vector3.ZERO, -Vector3(-cos(a), -sin(a), -0.3).normalized(), Vector3.UP)
	var day := clampf(elev * 3.0 + 0.2, 0.0, 1.0)
	var dusk := clampf(1.0 - absf(elev) * 4.0, 0.0, 1.0)
	sun.light_energy = day * 0.95
	sun.visible = elev > -0.05
	sun.light_color = Color(1.0, 0.93, 0.82).lerp(Color(1.0, 0.55, 0.3), dusk)
	moon.light_energy = (1.0 - day) * 0.22
	moon.visible = day < 0.95
	var top_day := Color(0.24, 0.47, 0.82)
	var hor_day := Color(0.66, 0.8, 0.93)
	var top_night := Color(0.02, 0.03, 0.08)
	var hor_night := Color(0.06, 0.08, 0.16)
	var dusk_col := Color(0.98, 0.52, 0.32)
	sky_mat.sky_top_color = top_night.lerp(top_day, day)
	sky_mat.sky_horizon_color = hor_night.lerp(hor_day, day).lerp(dusk_col, dusk * 0.7)
	sky_mat.ground_horizon_color = sky_mat.sky_horizon_color
	sky_mat.ground_bottom_color = Color(0.1, 0.12, 0.1).lerp(Color(0.3, 0.32, 0.28), day)
	sky_mat.sun_curve = 0.08
	env.ambient_light_energy = lerpf(0.2, 0.62, day)
	env.fog_light_color = sky_mat.sky_horizon_color
	if hud:
		hud.set_clock(hour)
