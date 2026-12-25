extends Node3D
## G11 weather: clear, cloudy, light rain and storms that come and go, plus one global WIND.
##
## SHARED: the weather is not random per player. It is worked out from the game clock (main.game_hours(), which online
## is the server's shared clock): the day is cut into 3-hour spells and each spell's weather comes from a fixed hash of
## its number, with the last 45 game minutes blending into the next spell. So two players online see the same weather
## without the database knowing anything about it (no new rules). Lightning strikes are local (each player gets their
## own flashes during the same storm).
##
## WIND: one value for the whole world (direction + strength + gusts), stronger in storms. It goes to every shader as
## the global `atm_wind` (trees, plants, rain, water ripples, waves) and `atm_wind_off` (how far the clouds have moved).
## Its sound stays quiet on purpose (Josaphat: the wind used to be everywhere and too loud): only a soft gust bed in
## storms, outdoors.
##
## RAIN: rain.gd draws the drops, splashes and ripples; this node plays the rain sound and the thunder, and makes the
## ground wet (darker and shinier) while it rains, drying slowly afterwards.

const SPELL := 3.0                  # game hours per weather spell
const BLEND := 0.75                 # game hours of change-over at the end of each spell
const STATES := ["clear", "cloudy", "rain", "storm"]
## cloud cover, rain, wind strength, storm darkness
const PARAMS := {
	"clear":  [0.12, 0.0, 0.18, 0.0],
	"cloudy": [0.62, 0.0, 0.32, 0.05],
	"rain":   [0.86, 0.42, 0.42, 0.25],
	"storm":  [1.0, 1.0, 0.95, 1.0],
}

var main: Node
var state := "clear"            # the spell we are in (its main state)
var cloud := 0.12
var rain := 0.0
var wind := 0.18
var storm := 0.0
var wind_dir := Vector2(1, 0)
var gust := 0.0
var wet := 0.0
var snowing := false             # Christmas (scripts/world/xmas.gd): what would be rain falls as snow, nothing gets wet, no thunder
var flakes := 0.0                # how much snow falls, 0..1
var strength := 0.0              # the wind as the shaders get it (0 when Settings wind is off)
var flash := 0.0
var forced := ""                 # tests and screenshots: hold one weather
var rain_fx: Node3D              # rain.gd
var strikes := 0                 # lightning so far (tests read it)

var _wind_off := Vector2.ZERO
var _last_gh := -1.0
var _next_strike := 8.0
var _flash_seq: Array = []       # [time, power] pulses still to show
var _thunder: Array = []         # [delay, volume]
var _rain_a: AudioStreamPlayer
var _rain_b: AudioStreamPlayer
var _gusts: AudioStreamPlayer
var _thunder_p: Array = []
var _bolt: MeshInstance3D
var _bolt_t := 0.0
var _wet_mats: Array = []        # [material, albedo, roughness]
var _wet_shown := -1.0
var _t := 0.0


func setup(m: Node) -> void:
	main = m
	_rain_a = _loop("res://audio/sfx/rain_light_loop.wav")
	_rain_b = _loop("res://audio/sfx/rain_heavy_loop.wav")
	_gusts = _loop("res://audio/beds/citywind.mp3")
	for i in 2:
		var p := AudioStreamPlayer.new()
		p.bus = "Ambience"
		add_child(p)
		_thunder_p.append(p)
	rain_fx = preload("res://scripts/atmos/rain.gd").new()
	rain_fx.name = "Rain"
	add_child(rain_fx)
	rain_fx.setup(main, self)
	_bolt = MeshInstance3D.new()
	_bolt.name = "Lightning"
	_bolt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bolt.visible = false
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color = Color(0.85, 0.9, 1.0)
	bm.emission_enabled = true
	bm.emission = Color(0.8, 0.85, 1.0)
	bm.emission_energy_multiplier = 6.0
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	_bolt.material_override = bm
	add_child(_bolt)
	_collect_wet_materials()
	# start already as wet as the last hours of weather made it
	var gh := _hours()
	for i in 48:
		var p: Array = _params_at(gh - 4.0 + i * 4.0 / 48.0)
		_dry_or_wet(p[1], 4.0 / 48.0)
	_last_gh = gh
	Settings.changed.connect(_on_settings)
	_on_settings()


func _on_settings() -> void:
	if not Settings.wet:
		_apply_wet(0.0)


func _loop(path: String) -> AudioStreamPlayer:
	var a := AudioStreamPlayer.new()
	var s: AudioStream = load(path)
	if s is AudioStreamWAV:
		var w := s as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * w.mix_rate)
	elif s is AudioStreamMP3:
		(s as AudioStreamMP3).loop = true
	a.stream = s
	a.bus = "Ambience"
	a.volume_db = -80.0
	add_child(a)
	a.play(randf() * maxf(0.0, s.get_length() - 1.0))
	return a


func _hours() -> float:
	return main.game_hours() if main.has_method("game_hours") else float(main.hour)


## the main weather of spell number i (fixed for everybody: a hash of i)
func spell_state(i: int) -> String:
	var s := _pick(i)
	if s == "clear" and _pick(i + 1) == "storm":
		s = "cloudy"                         # storms build up: the spell before one is never clear
	return s


func _pick(i: int) -> String:
	var r := _hash(i) / 4294967295.0
	if r < 0.42:
		return "clear"
	if r < 0.70:
		return "cloudy"
	if r < 0.88:
		return "rain"
	return "storm"


func _hash(i: int) -> int:
	var x := (i * 747796405 + 2891336453) & 0xFFFFFFFF
	x = ((((x >> ((x >> 28) + 4)) ^ x) & 0xFFFFFFFF) * 277803737) & 0xFFFFFFFF
	return ((x >> 22) ^ x) & 0xFFFFFFFF


func _params_at(gh: float) -> Array:
	if forced != "":
		return PARAMS[forced]
	if not Settings.weather:
		return PARAMS.clear
	var i := floori(gh / SPELL)
	var f := gh / SPELL - i
	var a: Array = PARAMS[spell_state(i)]
	var b: Array = PARAMS[spell_state(i + 1)]
	var k := smoothstep(1.0 - BLEND / SPELL, 1.0, f)
	var out: Array = []
	for j in 4:
		out.append(lerpf(a[j], b[j], k))
	return out


## hold a weather (tests, screenshots, the owner's debug); "" = back to the clock
func force(s: String) -> void:
	forced = s if s in STATES else ""
	if forced != "":
		var p: Array = PARAMS[forced]
		cloud = p[0]
		rain = p[1]
		wind = p[2]
		storm = p[3]
		if forced in ["rain", "storm"]:
			wet = maxf(wet, 0.8)
			_apply_wet(wet)
		_next_strike = 2.0


func _dry_or_wet(r: float, dh: float) -> void:
	if r > 0.05:
		wet = minf(1.0, wet + dh * (0.6 + r * 2.0))
	else:
		wet = maxf(0.0, wet - dh * 0.55)


func _process(delta: float) -> void:
	if main == null:
		return
	_t += delta
	var gh := _hours()
	var dh := clampf(gh - _last_gh, 0.0, 0.5)
	_last_gh = gh
	var i := floori(gh / SPELL)
	state = forced if forced != "" else (spell_state(i) if Settings.weather else "clear")
	var p: Array = _params_at(gh)
	flakes = move_toward(flakes, maxf(0.4, p[1]) if snowing else 0.0, delta * 0.4)
	if snowing:
		p = [clampf(float(p[0]), 0.25, 0.8), 0.0, float(p[2]) * 0.6, 0.0]
		wet = 0.0
		if state in ["rain", "storm"]:
			state = "cloudy"
	var k := 1.0 - exp(-delta * 0.8)
	cloud = lerpf(cloud, p[0], k)
	rain = lerpf(rain, p[1], k)
	wind = lerpf(wind, p[2], k)
	storm = lerpf(storm, p[3], k)
	_dry_or_wet(rain, dh)
	# ---- wind: slowly turning, gusty, stronger in storms
	var ang := 0.6 + 1.1 * sin(gh * 0.047) + 0.45 * sin(gh * 0.131 + 1.3)
	wind_dir = Vector2(cos(ang), sin(ang))
	gust = clampf(0.5 + 0.35 * sin(_t * 0.9) * sin(_t * 0.37 + 1.0) + 0.25 * sin(_t * 2.3), 0.0, 1.0) * (0.4 + wind * 0.6)
	strength = clampf(wind * (0.75 + 0.5 * gust), 0.0, 1.0) if Settings.wind_fx else 0.0
	_wind_off += wind_dir * (2.0 + wind * 16.0) * delta
	# ---- lightning in storms
	_lightning(delta)
	RenderingServer.global_shader_parameter_set("atm_cloud", cloud)
	RenderingServer.global_shader_parameter_set("atm_storm", storm)
	RenderingServer.global_shader_parameter_set("atm_rain", rain)
	RenderingServer.global_shader_parameter_set("atm_wind", Vector4(wind_dir.x, wind_dir.y, strength, gust))
	RenderingServer.global_shader_parameter_set("atm_wind_off", _wind_off)
	RenderingServer.global_shader_parameter_set("atm_flash", flash)
	# ---- wet ground (only shown outdoors: indoors the floors stay dry)
	var indoor: float = main.sound.indoor if main.sound else 0.0
	var show_wet := wet * (1.0 - indoor) if Settings.wet else 0.0
	RenderingServer.global_shader_parameter_set("atm_wet", show_wet)
	if absf(show_wet - _wet_shown) > 0.03 or (show_wet == 0.0 and _wet_shown > 0.0):
		_apply_wet(show_wet)
	# ---- sounds: rain (muffled indoors by the Ambience bus), soft gusts only in storms, thunder
	var under: bool = main.water != null and main.water.underwater
	var out := 1.0 - indoor * 0.72                 # under a roof: quieter, and the Ambience bus low-pass muffles it
	var vol := 0.0 if under else 1.0
	_set_vol(_rain_a, clampf(rain * 2.2, 0.0, 1.0) * (1.0 - storm * 0.5) * 0.55 * out * vol, delta)
	_set_vol(_rain_b, clampf((rain - 0.35) * 1.6, 0.0, 1.0) * 0.7 * out * vol, delta)
	_set_vol(_gusts, storm * 0.12 * (0.4 + 0.6 * gust) * (1.0 - indoor) * vol, delta)
	for th in _thunder.duplicate():
		th[0] -= delta
		if th[0] <= 0.0:
			_thunder.erase(th)
			var pl: AudioStreamPlayer = _thunder_p[0] if not _thunder_p[0].playing else _thunder_p[1]
			pl.stream = load("res://audio/sfx/thunder_%d.wav" % (randi() % 3 + 1))
			pl.volume_db = linear_to_db(maxf(0.0001, th[1] * (1.0 - indoor * 0.4)))
			pl.pitch_scale = randf_range(0.85, 1.05)
			pl.play()


func _set_vol(a: AudioStreamPlayer, v: float, delta: float) -> void:
	var cur := db_to_linear(a.volume_db)
	cur = lerpf(cur, v, 1.0 - exp(-delta * 1.2))
	a.volume_db = linear_to_db(maxf(0.0001, cur))


func _lightning(delta: float) -> void:
	flash = 0.0
	if storm > 0.6 and Settings.lightning:
		_next_strike -= delta
		if _next_strike <= 0.0:
			_next_strike = randf_range(7.0, 22.0)
			_strike()
	for f in _flash_seq.duplicate():
		f[0] -= delta
		if f[0] <= 0.0:
			flash = maxf(flash, f[1] * clampf(1.0 + f[0] * 12.0, 0.0, 1.0))
			if f[0] < -0.09:
				_flash_seq.erase(f)
	_bolt_t -= delta
	_bolt.visible = _bolt_t > 0.0 and flash > 0.05


func _strike() -> void:
	strikes += 1
	var cam := get_viewport().get_camera_3d()
	var c: Vector3 = cam.global_position if cam else Vector3.ZERO
	var dist := randf_range(150.0, 900.0)
	var ang := randf() * TAU
	var at := c + Vector3(cos(ang), 0.0, sin(ang)) * dist
	var power := clampf(1.3 - dist / 900.0, 0.25, 1.0)
	_flash_seq = [[0.0, power], [0.12, power * 0.5], [0.22, power * 0.9]]
	if randf() < 0.4:
		_flash_seq.append([0.4, power * 0.6])
	_thunder.append([dist / 343.0, clampf(1.25 - dist / 1100.0, 0.25, 1.0)])
	if dist < 650.0 and cam:
		_bolt.mesh = _bolt_mesh(at, cam)
		_bolt_t = 0.35


## a jagged bolt from the cloud base down to the ground, as a thin ribbon turned toward the camera
func _bolt_mesh(at: Vector3, cam: Camera3D) -> ArrayMesh:
	var top := Vector3(at.x, 220.0, at.z)
	var pts: Array = [top]
	var p := top
	var n := 18
	for i in n:
		p = p + Vector3(randf_range(-9.0, 9.0), -(top.y - at.y) / n, randf_range(-9.0, 9.0))
		pts.append(p)
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var w := 1.1
	for i in pts.size() - 1:
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[i + 1]
		var side := (b - a).cross(cam.global_position - a).normalized() * w
		st.add_vertex(a - side)
		st.add_vertex(a + side)
		st.add_vertex(b + side)
		st.add_vertex(a - side)
		st.add_vertex(b + side)
		st.add_vertex(b - side)
	return st.commit()


## ---------------------------------------------------------------- wet surfaces
## The outside of the world (ground, roads, pavements, walls) gets darker and shinier while it is wet.
## Materials of the merged world are shared, so this touches each once; the originals are kept.
func _collect_wet_materials() -> void:
	var seen := {}
	for n in get_tree().get_nodes_in_group("world_big") + get_tree().get_nodes_in_group("world_small"):
		var mi := n as MeshInstance3D
		if mi == null or mi.mesh == null:
			continue
		var chunk := _chunk_of(mi)
		if chunk.contains("hotel") or chunk.contains("mall"):
			continue                       # mostly interiors
		for s in mi.mesh.get_surface_count():
			var mat := mi.mesh.surface_get_material(s) as StandardMaterial3D
			if mat == null or seen.has(mat) or mat.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
				continue
			if mat.shading_mode == BaseMaterial3D.SHADING_MODE_UNSHADED or mat.emission_enabled:
				continue
			seen[mat] = true
			_wet_mats.append([mat, mat.albedo_color, mat.roughness, mat.metallic_specular])


func _chunk_of(n: Node) -> String:
	var p := n.get_parent()
	while p != null:
		if String(p.name).begins_with("world_"):
			return String(p.name)
		p = p.get_parent()
	return ""


func _apply_wet(w: float) -> void:
	_wet_shown = w
	for e in _wet_mats:
		var mat: StandardMaterial3D = e[0]
		var a: Color = e[1]
		var r: float = e[2]
		var porous := clampf((r - 0.3) / 0.6, 0.0, 1.0)          # rough things soak and darken, smooth ones just shine
		mat.albedo_color = Color(a.r * (1.0 - 0.38 * w * porous), a.g * (1.0 - 0.38 * w * porous), a.b * (1.0 - 0.34 * w * porous), a.a)
		mat.roughness = lerpf(r, minf(r, 0.22), w * 0.85)
		mat.metallic_specular = lerpf(e[3], 0.75, w)


func wet_count() -> int:
	return _wet_mats.size()
