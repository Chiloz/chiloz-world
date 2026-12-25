extends Node
## G6: what Chiloz World sounds like in the app (port of the web's ambience.js idea, built on Godot's audio buses).
##
## BEDS (everywhere, blended by where you stand; Josaphat's recordings from public/assets/audio, copied to audio/beds):
##   city      citywind.mp3   between the buildings of KOPALA City and Mini Town only (no more wind everywhere)
##   woods     forest.mp3     leaves, only near trees
##   birds     nature.mp3     by day, fullest in the low morning and evening sun, outdoors
##   crickets  (made)         at night, outdoors
##   under     (made)         the hush under water
## POINTS (3D, they sit on the nearest bit of shore and move with you, so a lake sounds like it is where the lake is):
##   surf (sea) · lap (lakes) · stream · pool · falls (the great waterfall) · frogs (lakes, at night)  — river.mp3 + frogs
## SHOTS  footsteps by surface (grass, sand, road, concrete, floor, wood, water, puddles while it is wet), synced to
##        the walk animation (ChilozCharacter.stepped) for you AND for residents and other players near you (3D),
##        splashes in and out, swim strokes,
##        interface clicks, coins, the lift ding.
## BUSES  Master > Ambience / Effects / UI. Indoors the outdoor beds are low-passed and quieter; under water everything is.
##        Volumes come from Settings (Sound card): master, ambience, effects, interface, mute.

const BEDS := "res://audio/beds/"
const SFX := "res://audio/sfx/"
const FALLS := Vector3(19.8, 6.0, -337.8)
## recordings: [file, gain] (gains from public/assets/audio/manifest.json, so the app and the web sound the same)
const REC := {"city": ["citywind.mp3", 1.58], "woods": ["forest.mp3", 2.02], "birds": ["nature.mp3", 0.76], "water": ["river.mp3", 2.0]}

signal stroked                 # a swim stroke at the surface (swimfx.gd makes the splash you see)
signal stepped(surf: String, at: Vector3, fwd: Vector3)   # a player footstep (beach.gd leaves a footprint)

var main: Node
var player: Node
var beds := {}            # id -> AudioStreamPlayer
var points := {}          # id -> {p: AudioStreamPlayer3D, kind, gain}
var indoor := 0.0
var _indoor_t := 0.0
var _indoor_want := 0.0
var _woods := 0.0
var _tree_grid := {}
var _tick := 0.0
var _stride := 0.0
var _was_swim := false
var _was_wade := false
var _stroke := 0.0
var _fall_v := 0.0
var _surf_cache := {}
var _lp_amb: AudioEffectLowPassFilter
var _lp_fx: AudioEffectLowPassFilter
var _coin_hooked := false
var _last_kw := -1
var _shots := []          # a small pool of players for one-shots
var _shot_i := 0
var _streams := {}
var played := {}          # name -> how many times (tests and the debug overlay read it)
var last_surface := ""
var _npc_shots: Array = []   # 3D players for other characters' footsteps
var _npc_i := 0
var npc_steps := 0           # tests read it
const STEP_VOL := {"grass": 0.44, "sand": 0.55, "wetsand": 0.6, "tar": 0.55, "concrete": 0.6, "floor": 0.6, "wood": 0.65,
		"water": 0.75, "puddle": 0.62, "wet": 0.58, "snow": 0.75}
## how many takes of each step (play-test 1: grass, sand, wet sand, puddles and wet pavement are real CC0 recordings,
## see REPORT_PLAYTEST1.md; the rest are the G9 generated ones)
const STEP_N := {"grass": 6, "sand": 6, "wetsand": 5, "puddle": 6, "wet": 6, "snow": 6}


func setup(m: Node, p: Node) -> void:
	main = m
	player = p
	_buses()
	if player.has_signal("climbed_out"):
		player.climbed_out.connect(_drips)
	Settings.changed.connect(apply_volumes)
	apply_volumes()
	for id in ["city", "woods", "birds"]:
		_bed(id, _load_rec(REC[id][0]), "Ambience")
	_bed("crickets", _load_loop(SFX + "crickets_loop.wav"), "Ambience")
	_bed("under", _load_loop(SFX + "underwater_loop.wav"), "Effects")
	var water: AudioStream = _load_rec(REC.water[0])
	_point("surf", water, "sea", 0.95, 10.0, 110.0, 0.82)
	_point("lap", water, "lake", 0.45, 3.0, 45.0, 1.0)
	_point("stream", water, "stream", 0.5, 2.5, 50.0, 1.15)
	_point("pool", water, "pool", 0.28, 2.0, 18.0, 1.3)
	# the falls: a recorded waterfall roar (VKProduktion, freesound 215711, CC0), loud up close, a far rumble
	_point("falls", _load_loop(SFX + "falls_roar_loop.wav"), "", 1.25, 7.0, 170.0, 1.0)
	(points.falls.p as AudioStreamPlayer3D).global_position = FALLS
	_point("frogs", _load_loop(SFX + "frogs_loop.wav"), "lake", 0.6, 5.0, 60.0, 1.0)
	for i in 6:
		var s := AudioStreamPlayer.new()
		s.bus = "Effects"
		add_child(s)
		_shots.append(s)
	for i in 6:
		var s3 := AudioStreamPlayer3D.new()
		s3.bus = "Effects"
		s3.unit_size = 2.5
		s3.max_distance = 22.0
		s3.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		add_child(s3)
		_npc_shots.append(s3)
	for c in get_tree().root.find_children("*", "ChilozCharacter", true, false):
		_hook_char(c)
	# trees per 20 m cell, for "am I in the woods?"
	var f := FileAccess.open("res://world/trees.json", FileAccess.READ)
	if f:
		for t in JSON.parse_string(f.get_as_text()):
			var c := Vector2i(floori(float(t.x) / 20.0), floori(float(t.z) / 20.0))
			_tree_grid[c] = _tree_grid.get(c, 0) + 1
	# every button in the game clicks
	get_tree().node_added.connect(_on_node)
	_hook_buttons(main.hud)


## ------------------------------------------------------------------ buses and volumes
func _buses() -> void:
	for nm in ["Ambience", "Effects", "UI"]:
		if AudioServer.get_bus_index(nm) == -1:
			AudioServer.add_bus()
			var i := AudioServer.bus_count - 1
			AudioServer.set_bus_name(i, nm)
			AudioServer.set_bus_send(i, "Master")
	_lp_amb = AudioEffectLowPassFilter.new()
	_lp_amb.cutoff_hz = 20000.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Ambience"), _lp_amb)
	_lp_fx = AudioEffectLowPassFilter.new()
	_lp_fx.cutoff_hz = 20000.0
	AudioServer.add_bus_effect(AudioServer.get_bus_index("Effects"), _lp_fx)


func apply_volumes() -> void:
	var db := func(v: float) -> float: return linear_to_db(maxf(0.0001, v))
	AudioServer.set_bus_volume_db(0, db.call(Settings.vol_master))
	AudioServer.set_bus_mute(0, Settings.mute)
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Ambience"), db.call(Settings.vol_ambience))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("Effects"), db.call(Settings.vol_effects))
	AudioServer.set_bus_volume_db(AudioServer.get_bus_index("UI"), db.call(Settings.vol_ui))


## ------------------------------------------------------------------ building blocks
func _load_rec(file: String) -> AudioStream:
	var s: AudioStream = load(BEDS + file)
	if s is AudioStreamMP3:
		(s as AudioStreamMP3).loop = true
	return s


func _load_loop(path: String) -> AudioStream:
	var s: AudioStream = load(path)
	if s is AudioStreamWAV:
		var w := s as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * w.mix_rate)
	return s


func _bed(id: String, stream: AudioStream, bus: String) -> void:
	var a := AudioStreamPlayer.new()
	a.stream = stream
	a.bus = bus
	a.volume_db = -80.0
	add_child(a)
	a.play(randf() * maxf(0.0, stream.get_length() - 1.0))
	beds[id] = a


func _point(id: String, stream: AudioStream, kind: String, gain: float, unit: float, reach: float, pitch: float) -> void:
	var a := AudioStreamPlayer3D.new()
	a.stream = stream
	a.bus = "Ambience"
	a.unit_size = unit
	a.max_distance = reach
	a.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
	a.pitch_scale = pitch
	a.volume_db = -80.0
	a.panning_strength = 0.8
	add_child(a)
	a.global_position = Vector3(0, -500, 0)
	a.play(randf() * maxf(0.0, stream.get_length() - 1.0))
	points[id] = {"p": a, "kind": kind, "gain": gain}


func _stream(name: String) -> AudioStream:
	if not _streams.has(name):
		_streams[name] = load(SFX + name + ".wav")
	return _streams[name]


## a one-shot on the Effects bus (footsteps, splashes); vol is linear
func shot(name: String, vol := 1.0, pitch := 1.0) -> void:
	played[name] = played.get(name, 0) + 1
	var s: AudioStreamPlayer = _shots[_shot_i]
	_shot_i = (_shot_i + 1) % _shots.size()
	s.stream = _stream(name)
	s.volume_db = linear_to_db(maxf(0.0001, vol))
	s.pitch_scale = pitch
	s.play()


## Kenney UI pack sounds (CC0, godot/kenney/ui/Sounds): click = buttons, switch = toggles, open = a panel pops up
const KENNEY_UI := {"click": "res://kenney/ui/Sounds/click-a.ogg", "switch": "res://kenney/ui/Sounds/switch-a.ogg",
	"open": "res://kenney/ui/Sounds/tap-a.ogg", "tap": "res://kenney/ui/Sounds/tap-b.ogg"}


## an interface sound on the UI bus: "click", "switch", "open", "tap", "coin", "ding"
func ui(name: String) -> void:
	var s := AudioStreamPlayer.new()
	s.bus = "UI"
	if KENNEY_UI.has(name):
		if not _streams.has("k_" + name):
			_streams["k_" + name] = load(KENNEY_UI[name])
		s.stream = _streams["k_" + name]
	else:
		s.stream = _stream(name)
	s.volume_db = -6.0 if name == "click" else -3.0
	add_child(s)
	s.finished.connect(s.queue_free)
	s.play()


func _on_node(n: Node) -> void:
	if n is BaseButton and n.is_inside_tree():
		_hook_button(n as BaseButton)
	elif n is ChilozCharacter:
		_hook_char.call_deferred(n)


## every character's feet: the player's go to _player_step, everybody else's to _npc_step (3D, near you only)
func _hook_char(c: Node) -> void:
	if not is_instance_valid(c) or c.has_meta("steps"):
		return
	c.set_meta("steps", true)
	c.stepped.connect(func(power: float): _char_step(c, power))


func _char_step(c: Node, power: float) -> void:
	if not is_instance_valid(c) or main == null:
		return
	if c == player.get("character"):
		_player_step(power)
		return
	var cp: Vector3 = (c as Node3D).global_position
	var cam := get_viewport().get_camera_3d()
	if main.xmas and cam and cam.global_position.distance_to(cp) < 45.0 and (c as Node3D).is_visible_in_tree():
		main.xmas.step(cp, -(c as Node3D).global_transform.basis.z, c)        # everybody leaves footprints in the snow
	if cam == null or cam.global_position.distance_to(cp) > 20.0 or not (c as Node3D).is_visible_in_tree():
		return
	var surf := _surface_at(cp, null)
	if main.water and not is_nan(main.water.surface_at(cp + Vector3.UP * 0.1, 1.5)):
		surf = "water"
	elif main.xmas and main.xmas.snowy(cp):
		surf = "snow"
	var a: AudioStreamPlayer3D = _npc_shots[_npc_i]
	_npc_i = (_npc_i + 1) % _npc_shots.size()
	a.stream = _stream("step_%s_%d" % [surf, randi() % int(STEP_N.get(surf, 3)) + 1])
	a.global_position = cp
	a.volume_db = linear_to_db(maxf(0.0001, STEP_VOL[surf] * power * 0.75))
	a.pitch_scale = randf_range(0.92, 1.12)
	a.play()
	npc_steps += 1


func _hook_buttons(root: Node) -> void:
	for c in root.find_children("*", "BaseButton", true, false):
		_hook_button(c as BaseButton)


func _hook_button(b: BaseButton) -> void:
	if not b.has_meta("snd"):
		b.set_meta("snd", true)
		if b is CheckButton or b is CheckBox:
			b.toggled.connect(func(_on): ui("switch"))
		else:
			b.pressed.connect(ui.bind("click"))


## ------------------------------------------------------------------ every frame
func _process(delta: float) -> void:
	if main == null:
		return
	var p: Vector3 = player.global_position
	if not _coin_hooked and main.game and main.game.get("inv"):
		_coin_hooked = true
		main.game.inv.changed.connect(func(ev: String, e: Dictionary):
			if ev == "money" and int(e.get("delta", 0)) > 0:
				ui("coin"))
	_tick -= delta
	if _tick <= 0.0:
		_tick = 0.25
		_place_points(p)
		_indoor_want = 1.0 if _is_indoors(p) else 0.0
		var c := Vector2i(floori(p.x / 20.0), floori(p.z / 20.0))
		var n := 0
		for dx in range(-2, 3):
			for dz in range(-2, 3):
				n += _tree_grid.get(c + Vector2i(dx, dz), 0)
		_woods = clampf((n - 2.0) / 9.0, 0.0, 1.0)
	indoor = lerpf(indoor, _indoor_want, 1.0 - exp(-delta * 3.0))
	var under: bool = main.water.underwater
	# muffling: inside a building the outside world is filtered, under water everything is
	var cut_amb := 600.0 if under else lerpf(20000.0, 1400.0, indoor)
	_lp_amb.cutoff_hz = lerpf(_lp_amb.cutoff_hz, cut_amb, 1.0 - exp(-delta * 6.0))
	_lp_fx.cutoff_hz = lerpf(_lp_fx.cutoff_hz, 900.0 if under else 20000.0, 1.0 - exp(-delta * 6.0))

	var sun_e: float = main.sun.light_energy if main.sun.visible else 0.0
	var day := clampf(sun_e / 0.6, 0.0, 1.0)
	var night: float = main.night
	var low_sun := 1.0 - clampf(absf(12.5 - float(main.hour)) / 6.0, 0.0, 1.0)     # 0 at noon .. 1 at dawn/dusk
	var out := 1.0 - indoor
	var city := _city_amount(p)
	_set_bed("birds", REC.birds[1] * 0.42 * day * (0.6 + 0.4 * low_sun) * (0.45 + 0.55 * maxf(_woods, 1.0 - city)) * out, delta)
	_set_bed("woods", REC.woods[1] * 0.22 * _woods * out, delta)
	_set_bed("city", REC.city[1] * 0.3 * city * out, delta)
	_set_bed("crickets", 0.32 * night * (1.0 - 0.7 * city) * (1.0 - 0.85 * indoor), delta)
	_set_bed("under", 0.7 if under else 0.0, delta * 2.0)
	var night_frogs := night * (1.0 - indoor)
	(points.frogs.p as AudioStreamPlayer3D).volume_db = linear_to_db(maxf(0.0001, points.frogs.gain * night_frogs))
	_steps(delta)


func _set_bed(id: String, v: float, delta: float) -> void:
	var a: AudioStreamPlayer = beds[id]
	var cur := db_to_linear(a.volume_db)
	cur = lerpf(cur, clampf(v, 0.0, 2.0), 1.0 - exp(-delta * 1.6))
	a.volume_db = linear_to_db(maxf(0.0001, cur))


## KOPALA City or Mini Town, fading out over 50 m (same boxes as the web)
func _city_amount(p: Vector3) -> float:
	var box := func(x0: float, x1: float, z0: float, z1: float) -> float:
		return Vector2(maxf(maxf(x0 - p.x, 0.0), p.x - x1), maxf(maxf(z0 - p.z, 0.0), p.z - z1)).length()
	var d := minf(box.call(-56.0, 76.0, -206.0, -114.0), box.call(-282.0, -120.0, 10.0, 210.0))
	return 1.0 - smoothstep(5.0, 55.0, d)


## a roof overhead and walls on at least two sides (within 32 m) = inside a building
func _is_indoors(p: Vector3) -> bool:
	var space: PhysicsDirectSpaceState3D = player.get_world_3d().direct_space_state
	var head := p + Vector3.UP * 1.5
	var ex := [player.get_rid()]
	var q := PhysicsRayQueryParameters3D.create(head, head + Vector3.UP * 25.0, 1, ex)
	if space.intersect_ray(q).is_empty():
		return false
	var walls := 0
	for d in [Vector3.FORWARD, Vector3.BACK, Vector3.LEFT, Vector3.RIGHT]:
		var q2 := PhysicsRayQueryParameters3D.create(head, head + d * 32.0, 1, ex)
		if not space.intersect_ray(q2).is_empty():
			walls += 1
	return walls >= 2


func _place_points(p: Vector3) -> void:
	for id in points:
		var e: Dictionary = points[id]
		var a: AudioStreamPlayer3D = e.p
		if e.kind == "":
			a.volume_db = linear_to_db(e.gain)        # the falls stay where they are
			continue
		var at: Vector3 = main.water.nearest(e.kind, p)
		if at == Vector3.INF:
			a.volume_db = -80.0
			continue
		# do not jump: glide toward the new nearest point (a shore point can switch sides of a narrow stream)
		var now := a.global_position
		a.global_position = at if now.y < -400.0 or now.distance_to(at) > 25.0 else now.lerp(at, 0.5)
		if id != "frogs":
			a.volume_db = linear_to_db(e.gain)


## ------------------------------------------------------------------ footsteps, splashes, strokes
func _steps(delta: float) -> void:
	var swim: bool = player.swimming
	var v: Vector3 = player.velocity
	if swim and not _was_swim:
		if _fall_v < -6.0:                   # a real jump in: a recorded splash, plus the old body splash under it
			shot("splash_big_%d" % (randi() % 2 + 1), clampf(0.55 + absf(_fall_v) * 0.05, 0.6, 1.0), randf_range(0.94, 1.06))
			shot("splash_in", 0.45, randf_range(0.92, 1.08))
		else:
			shot("splash_in" if _fall_v < -3.5 else "splash_small", clampf(0.5 + absf(_fall_v) * 0.1, 0.5, 1.0), randf_range(0.92, 1.08))
	elif _was_swim and not swim:
		shot("splash_out", 0.7)
	_was_swim = swim
	if not player.is_on_floor():
		_fall_v = v.y
	if swim:
		var sp := v.length()
		_stroke -= delta * clampf(sp / 2.0, 0.0, 1.6)
		if sp > 0.6 and _stroke <= 0.0:
			_stroke = 1.0
			if not player.submerged:
				shot("swim_stroke_%d" % (randi() % 4 + 1), 0.5, randf_range(0.92, 1.08))
				stroked.emit()
		return
	if not player.is_on_floor():
		return
	if _fall_v < -6.0:                       # a hard landing
		_play_step(1.4)
		_fall_v = 0.0
	_fall_v = 0.0
	_stride = 0.0


## water running off you after you climb out: a few drops over a second and a half (Zwecker / eqavox, CC0)
func _drips(_at: Vector3) -> void:
	for i in 5:
		get_tree().create_timer(0.25 + i * 0.28 + randf() * 0.15).timeout.connect(
			func(): shot("drip_%d" % (randi() % 5 + 1), 0.35 - i * 0.05, randf_range(0.9, 1.15)))


## the player's feet (from the walk animation): not while swimming or in the air
func _player_step(power: float) -> void:
	if player.swimming or not player.is_on_floor():
		return
	if Vector2(player.velocity.x, player.velocity.z).length() < 0.4:
		return
	_play_step(power * 1.1)


func _play_step(power: float) -> void:
	var surf := "water" if player.wading else _surface()
	if main.xmas and not player.wading and main.xmas.step(player.global_position, Vector3(player.velocity.x, 0, player.velocity.z), player.get("character")):
		surf = "snow"
	last_surface = surf
	var vol: float = STEP_VOL[surf] * power
	shot("step_%s_%d" % [surf, randi() % int(STEP_N.get(surf, 3)) + 1], vol, randf_range(0.9, 1.1))
	var v: Vector3 = player.velocity
	stepped.emit(surf, player.global_position, Vector3(v.x, 0.0, v.z) if Vector2(v.x, v.z).length() > 0.2 else -player.global_transform.basis.z)


## what is underfoot: indoors = floor (or wood if it looks like wood); outdoors from the colour of what we stand on
func _surface() -> String:
	return _surface_at(player.global_position, player, indoor > 0.5)


## what is underfoot at p: grass, sand, tar (roads), concrete (pavements, plazas), floor (indoors), wood,
## or puddle (a hard surface outdoors while the ground is wet)
func _surface_at(p: Vector3, who: Node, inside := false) -> String:
	var space: PhysicsDirectSpaceState3D = get_viewport().get_world_3d().direct_space_state
	var ex: Array = [who.get_rid()] if who is CollisionObject3D else []
	var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.3, p + Vector3.DOWN * 0.6, 1, ex)
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return "grass"
	var col: Object = hit.collider
	var key := col.get_instance_id()
	var kind: String = _surf_cache.get(key, "")
	if kind == "":
		kind = _classify(col)
		_surf_cache[key] = kind
	# Samfya Beach: the sand along the sea (play-test 1: widened to ~40 m, scripts/atmos/beach.gd; its patchy inland
	# edge starts at about -33 m)
	var sd := p.x - (276.0 + 7.0 * sin(p.z * 0.028) + 3.0 * sin(p.z * 0.071 + 1.0))
	if not inside and sd > (-35.0 if Settings.beach_sand else -27.0) and kind in ["grass", "floor"]:
		kind = "sand"
	if inside and kind in ["grass", "sand"]:
		kind = "floor"
	if not inside and kind == "floor":
		kind = "concrete"
	var wet: float = main.weather.wet if main.weather else 0.0
	if not inside and wet > 0.35 and kind in ["tar", "concrete"]:
		kind = "puddle" if randf() < 0.2 + wet * 0.35 else "wet"      # mostly wet pavement, now and then a puddle
	if kind == "sand" and (sd > -9.0 or wet > 0.5):
		kind = "wetsand"                                              # the dark wet strip at the waterline
	return kind


func _classify(col: Object) -> String:
	if col is Node and String((col as Node).name) == "Trunks":
		return "wood"
	var mi := (col as Node).get_parent() as MeshInstance3D if col is Node else null
	if mi == null or mi.mesh == null:
		return "floor"
	var mat := mi.mesh.surface_get_material(0) as BaseMaterial3D
	if mat == null:
		return "floor"
	var c := mat.albedo_color
	if mat.albedo_texture:
		var img := mat.albedo_texture.get_image()
		if img:
			if img.is_compressed():
				img.decompress()
			if not img.is_compressed() and not img.is_empty():
				img.resize(4, 4, Image.INTERPOLATE_BILINEAR)
				var acc := Color(0, 0, 0)
				for y in 4:
					for x in 4:
						acc += img.get_pixel(x, y)
				c = c * (acc / 16.0)
	var lum := c.r * 0.3 + c.g * 0.59 + c.b * 0.11
	var sat := maxf(c.r, maxf(c.g, c.b)) - minf(c.r, minf(c.g, c.b))
	if c.g > c.r * 1.04 and c.g > c.b * 1.08:
		return "grass"                         # green
	if sat > 0.12 and c.r > c.g and c.g > c.b and lum < 0.5:
		return "wood" if c.r - c.b > 0.22 else "grass"   # warm brown: timber decks; earthy: paths
	if sat < 0.1 and lum < 0.3:
		return "tar"                           # dark grey: roads
	return "floor"                             # light, stone, tiles, paving
