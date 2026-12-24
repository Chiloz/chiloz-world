extends Node3D
## G6 water: where the water is, for swimming, sounds and the view under water.
##
## Every swimmable surface of the baked world (group "water_body": the sea, the park lake, the stream, the mountain lake,
## the hotel and Villa pools, the fountains) gets an invisible collision copy on its own physics layer, so a ray can ask
## "is there water above me, and at what height?" without the player ever bumping into it. The edges of each surface are
## kept as shore points, so the sounds of surf, lapping and babbling can sit on the nearest bit of shore.
## Under water the screen turns green-blue, the fog closes in and sound is muffled (sound.gd reads `underwater`).
##
## G11: every surface gets the new water (shaders/water.gdshader, or water_simple.gdshader on the Simple / Good
## settings) with its own colours per kind; the view under water is a full-screen shader (shaders/underwater.gdshader:
## darker, bluer and murkier with depth, light rays near the surface). Safety: a swimmer who ends up under the ground
## (a gap between seabed and beach) is brought back to the nearest shore, and far out at sea a soft current pushes you
## back toward Samfya Beach (BOUNDARY), so nobody swims off the map.

const LAYER := 16            # physics layer 5: water surfaces only (the player collides with layer 1)
const SHORE_STEP := 3.0      # keep a shore point every ~3 m

var main: Node
var bodies: Array = []       # {mi, kind, y, box}
var shore := {}              # kind -> PackedVector3Array
var underwater := false      # the camera is under a water surface
var under_depth := 0.0       # how deep the camera is (m)
var _glow: OmniLight3D = null
var _fading := false
var _tint: ColorRect
var _umat: ShaderMaterial
var _mats: Array = []        # [ShaderMaterial, kind] of every water surface (falls included)
var _stuck := 0.0
var _warned := 0.0
var rescues := 0             # tests read it
var pushes := 0

const FULL := preload("res://shaders/water.gdshader")
const SIMPLE := preload("res://shaders/water_simple.gdshader")
## per kind: scatter colour shallow / deep, absorption per metre (r, g, b), foam width
const LOOK := {
	"sea":    [Color(0.1, 0.5, 0.55), Color(0.01, 0.1, 0.2), Vector3(0.42, 0.075, 0.05), 1.2],
	"lake":   [Color(0.12, 0.38, 0.3), Color(0.02, 0.1, 0.09), Vector3(0.5, 0.14, 0.17), 0.6],
	"stream": [Color(0.16, 0.38, 0.3), Color(0.04, 0.14, 0.12), Vector3(0.55, 0.2, 0.25), 0.4],
	"pool":   [Color(0.2, 0.62, 0.78), Color(0.04, 0.32, 0.55), Vector3(0.28, 0.045, 0.03), 0.25],
}
const KIND_ID := {"sea": 0.0, "lake": 1.0, "pool": 2.0, "stream": 3.0}
## the soft edge of the world at sea: metres out from the shoreline, and the map's north/south ends
const BOUNDARY := 420.0       # 2026-12-19: was 210; divers can now reach the reef base (~300 m out)
const Z_LIMIT := 560.0


func setup(m: Node) -> void:
	main = m
	for n in get_tree().get_nodes_in_group("water_body"):
		add_body(n as MeshInstance3D)
	# (the falls have their own flowing shader since play-test 1: scripts/atmos/waterfall.gd)
	# the view under water
	var layer := CanvasLayer.new()
	layer.layer = -1                       # under the HUD
	add_child(layer)
	_tint = ColorRect.new()
	_tint.set_anchors_preset(Control.PRESET_FULL_RECT)
	_tint.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_umat = ShaderMaterial.new()
	_umat.shader = preload("res://shaders/underwater.gdshader")
	_tint.material = _umat
	_tint.visible = false
	layer.add_child(_tint)
	Settings.changed.connect(apply_quality)
	apply_quality()




## adds one water surface (a swimmable body) - setup() calls it for every imported "water_body", and the open sea
## (scripts/sea/opensea.gd) for the far ocean it lays past the old sea's edge.
func add_body(mi: MeshInstance3D, with_shore := true) -> void:
	if mi == null or mi.mesh == null:
		return
	var nm := String(mi.name)
	var kind := "sea" if nm.contains("sea") else ("stream" if nm.contains("stream") else ("lake" if nm.contains("lake") else "pool"))
	var shape := mi.mesh.create_trimesh_shape() as ConcavePolygonShape3D
	if shape == null:
		return
	shape.backface_collision = true
	var body := StaticBody3D.new()
	body.name = "swim_" + nm
	body.collision_layer = LAYER
	body.collision_mask = 0
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.add_child(cs)
	mi.add_child(body)
	var box: AABB = mi.global_transform * mi.mesh.get_aabb()
	bodies.append({"mi": mi, "kind": kind, "y": box.position.y + box.size.y * 0.5, "box": box})
	if with_shore:                 # the open sea's far ocean has no shore (its edges are out in the middle of the sea)
		var pts: PackedVector3Array = shore.get(kind, PackedVector3Array())
		pts.append_array(_edges(mi))
		shore[kind] = pts
	var mat := mi.material_override as ShaderMaterial
	if mat:
		mat = mat.duplicate()
		mi.material_override = mat
		var look: Array = LOOK[kind]
		mat.set_shader_parameter("kind", KIND_ID[kind])
		mat.set_shader_parameter("shallow", look[0])
		mat.set_shader_parameter("deep", look[1])
		mat.set_shader_parameter("absorb", look[2])
		mat.set_shader_parameter("foam_width", look[3])
		if kind == "pool" and box.size.x * box.size.z < 60.0:
			mat.set_shader_parameter("foam_width", 0.08)     # fountains: no foam ring
		_mats.append([mat, kind])


func _falls(root: Node) -> Array:
	var out: Array = []
	for n in root.find_children("WATER_fall*", "MeshInstance3D", true, false):
		if (n as MeshInstance3D).material_override is ShaderMaterial:
			out.append(n)
	return out


## Settings -> Water: 0 Simple (light shader, small waves), 1 Good (light shader, full waves), 2 Best (refraction,
## depth colour, foam, sky reflections)
func apply_quality() -> void:
	var q := int(Settings.water_q)
	for e in _mats:
		var mat: ShaderMaterial = e[0]
		mat.shader = FULL if q >= 2 else SIMPLE
		mat.set_shader_parameter("waves", 1.0 if q >= 1 else 0.35)
		mat.set_shader_parameter("ripples", 1.0 if Settings.splashes else 0.0)
	if _umat:
		_umat.set_shader_parameter("fx", 1.0 if Settings.under_fx else 0.0)


## the colour of the water you are in (the fog under water takes it)
func under_color() -> Color:
	var k := "lake"
	var cam := get_viewport().get_camera_3d()
	if cam:
		k = kind_at(cam.global_position)
	return {"sea": Color(0.03, 0.2, 0.3), "lake": Color(0.04, 0.2, 0.17), "stream": Color(0.05, 0.2, 0.17), "pool": Color(0.06, 0.32, 0.42)}.get(k, Color(0.04, 0.22, 0.26))


## which kind of water is at p (the nearest body whose box holds it)
func kind_at(p: Vector3) -> String:
	for b in bodies:
		var box: AABB = b.box
		if p.x >= box.position.x and p.x <= box.end.x and p.z >= box.position.z and p.z <= box.end.z and p.y < box.position.y + 1.0:
			if b.kind != "sea" or p.x > 250.0:
				return b.kind
	return "lake"


## the wave height of the sea at p, the same waves as the shader (vertical part), so a swimmer rides them
func wave_at(p: Vector3) -> float:
	var wx: Node = main.weather if main else null
	var w := Vector4(1, 0, 0.2, 0) if wx == null else Vector4(wx.wind_dir.x, wx.wind_dir.y, wx.strength, wx.gust)
	var storm: float = 0.0 if wx == null else wx.storm
	var t := fmod(Time.get_ticks_msec() / 1000.0, 3600.0) * 0.6 * 1.6
	var d := Vector2(w.x, w.y).normalized() if Vector2(w.x, w.y).length() > 0.01 else Vector2(1, 0)
	var amp := 0.18 * (0.7 + w.z * 1.4 + storm * 3.2)
	var sx := 276.0 + 7.0 * sin(p.z * 0.028) + 3.0 * sin(p.z * 0.071 + 1.0)
	amp *= smoothstep(2.0, 30.0, p.x - sx)
	if Settings.water_q < 1:
		return 0.0
	var L := 1.0 / 0.06
	var y := 0.0
	var waves := [[d, L * 1.9, 0.5, 1.0], [(d + Vector2(0.6, -0.4)).normalized(), L * 1.1, 0.28, 1.1],
		[(d + Vector2(-0.7, 0.5)).normalized(), L * 0.7, 0.16, 0.9], [(Vector2(-d.y, d.x) + d).normalized(), L * 0.42, 0.08, 1.3]]
	for wv in waves:
		var k: float = TAU / float(wv[1])
		var c := sqrt(9.8 / k)
		y += amp * float(wv[2]) * sin(k * ((wv[0] as Vector2).dot(Vector2(p.x, p.z)) - c * t * float(wv[3])))
	return y


## tour / screenshots: a good spot under water for "park", "ocean" or "pool" ([eye, look-at])
func view_spot(which: String, fallback: Array) -> Array:
	match which:
		"park":
			return [Vector3(-2.0, -5.2, 205.0), Vector3(22.0, -8.5, 224.0)]
		"ocean":
			return [Vector3(352.0, -7.5, -60.0), Vector3(392.0, -32.0, -80.0)]
		"pool":
			return [Vector3(231.5, -0.6, -123.0), Vector3(235.0, -2.6, -99.0)]
	return fallback


## The height of the water surface at p if p is in (or just above) water, else NAN.
## A floor or roof between the surface and p means p is not in that water (a pool upstairs, a fountain on a roof).
## reach: how far above p to look. The default looks all the way up (play-test bug 9: it used to stop 30 m up, so a
## diver deeper than 30 m in the sea was suddenly "not in water", sank, walked on the seabed and lost the underwater view).
func surface_at(p: Vector3, reach := 400.0) -> float:
	if main and main.oceanarium and main.oceanarium.dry(p):      # 2026-12-24: the halls under the sea
		return NAN
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, minf(p.y + reach, 300.0), p.z), Vector3(p.x, p.y - 0.6, p.z), LAYER)
	q.hit_from_inside = true
	var hit := space.intersect_ray(q)
	if hit.is_empty():
		return NAN
	var s: float = hit.position.y
	if hit.collider and String((hit.collider as Node).name).contains("sea"):
		s += wave_at(p)
	if s > p.y + 0.3:
		var q2 := PhysicsRayQueryParameters3D.create(Vector3(p.x, s - 0.02, p.z), Vector3(p.x, p.y + 0.25, p.z), 1)
		if not space.intersect_ray(q2).is_empty():
			return NAN
	return s


## The nearest shore point of a kind of water ("sea", "lake", "stream", "pool"), or Vector3.INF if there is none.
func nearest(kind: String, p: Vector3) -> Vector3:
	var pts: PackedVector3Array = shore.get(kind, PackedVector3Array())
	var best := Vector3.INF
	var bd := INF
	for v in pts:
		var d := (v.x - p.x) * (v.x - p.x) + (v.z - p.z) * (v.z - p.z)
		if d < bd:
			bd = d
			best = v
	return best


func _process(delta: float) -> void:
	if main == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var cp := cam.global_position
	var s := surface_at(cp)
	underwater = not is_nan(s) and cp.y < s - 0.05
	under_depth = (s - cp.y) if underwater else 0.0
	var k := 1.0 - exp(-delta * 8.0)
	var amt: float = _umat.get_shader_parameter("amount") if _umat.get_shader_parameter("amount") != null else 0.0
	amt = lerpf(amt, 1.0 if underwater else 0.0, k)
	if not underwater and amt < 0.02:
		amt = 0.0
	_tint.visible = amt > 0.0
	_umat.set_shader_parameter("amount", amt)
	var lit: float = main.sea.reef_glow() if main.sea else 0.0
	for z in [main.get("sunken"), main.story.wreck if main.get("story") and main.story else null]:
		if z and z.has_method("lit_at"):
			lit = maxf(lit, z.lit_at(cp))           # 2026-12-20: the glowing ruins and the wreck light up the deep round them
	_umat.set_shader_parameter("depth", under_depth * (1.0 - 0.75 * lit))
	_umat.set_shader_parameter("tint", under_color())
	_deep_light(delta)
	_safety(delta)


## play-test bug 9: deep down it gets dark, but never so dark you lose yourself: a soft light travels with you
func _deep_light(delta: float) -> void:
	var pl: Node3D = main.player
	if pl == null:
		return
	if _glow == null:
		_glow = OmniLight3D.new()
		_glow.name = "DeepGlow"
		_glow.omni_range = 11.0
		_glow.omni_attenuation = 1.2
		_glow.light_color = Color(0.75, 0.9, 1.0)
		_glow.shadow_enabled = false
		_glow.position = Vector3(0, 1.6, 0)
		pl.add_child(_glow)
	var want := clampf((under_depth - 5.0) / 20.0, 0.0, 1.0) * 1.6 if underwater else 0.0
	_glow.light_energy = lerpf(_glow.light_energy, want, 1.0 - exp(-delta * 3.0))
	_glow.visible = _glow.light_energy > 0.01


## keeps swimmers safe: out of the ground, and inside the world at sea
func _safety(delta: float) -> void:
	var pl: Node = main.player
	if pl == null or _fading:
		return
	var p: Vector3 = pl.global_position
	var swimming: bool = pl.get("swimming")
	var falling: bool = not pl.is_on_floor() and pl.velocity.y < -1.0
	# 1) below the floor of the sea, a lake or a pool, or below the world: back to the shore at once
	var below := p.y < -70.0
	if main.deep:
		var fl: float = main.deep.floor_below(p)
		if not is_nan(fl) and p.y < fl - 1.0:
			below = true
	# 2) under the ground anywhere else (swimming or falling): ground above you and nothing at all below you
	var buried := false
	if (swimming or falling) and not below:
		var space := get_world_3d().direct_space_state
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 0.2, p + Vector3.UP * 60.0, 1, [pl.get_rid()])
		q.hit_back_faces = true
		if not space.intersect_ray(q).is_empty():
			var qd := PhysicsRayQueryParameters3D.create(p, p + Vector3.DOWN * 30.0, 1, [pl.get_rid()])
			qd.hit_back_faces = true
			buried = space.intersect_ray(qd).is_empty()
	_stuck = (_stuck + delta) if buried or below else 0.0
	if _stuck > (0.25 if below else 1.2):
		_stuck = 0.0
		rescue("You slipped under the ground. Back to safe ground!")
		return
	# the soft edge at sea: a current pushes you back toward the beach (swimming or walking on the seabed).
	# 2026-12-19 open sea: out past the edge with your ship near (you jumped off it, or dived from it), there is no
	# current; stray too far from the ship out there and the current carries you back to the SHIP, not the beach.
	if main.get("fleet") and main.fleet.free_to_swim(p):          # 2026-12-24: in the pool of a liner, or next to one
		return
	if main.sea and main.sea.current_free(p):
		return
	if main.oceanarium and (main.oceanarium.down() or main.oceanarium.dry(p)):   # 2026-12-24: dry feet, 46 m down
		return
	var sx := 276.0 + 7.0 * sin(p.z * 0.028) + 3.0 * sin(p.z * 0.071 + 1.0)
	var out := p.x - sx - BOUNDARY
	var zout := absf(p.z) - Z_LIMIT
	if (out > 0.0 or zout > 0.0) and p.x > 250.0 and (swimming or p.y < -0.5):
		var push := Vector3(-clampf(out, 0.0, 20.0), 0.0, -signf(p.z) * clampf(zout, 0.0, 20.0)) * 0.6
		var home := "Samfya Beach"
		if main.sea and main.sea.ship_far_out():
			var to: Vector3 = main.sea.ship.global_position - p
			to.y = 0.0
			push = to.normalized() * clampf(to.length() - 150.0, 2.0, 20.0) * 0.6
			home = "your ship"
		pl.velocity += push * delta * 4.0
		pl.global_position += push * delta
		pushes += 1
		_warned -= delta
		if _warned <= 0.0 and main.hud:
			_warned = 12.0
			main.hud.toast("A strong current pushes you back toward %s." % home, 3.0)


## brings the player back to the nearest shore (a quick fade on screen), or the last safe spot
func rescue(msg: String) -> void:
	var pl: Node = main.player
	var p: Vector3 = pl.global_position
	rescues += 1
	var best := Vector3.INF
	for kind in shore:
		var at := nearest(kind, p)
		if at != Vector3.INF and (best == Vector3.INF or Vector2(at.x - p.x, at.z - p.z).length() < Vector2(best.x - p.x, best.z - p.z).length()):
			best = at
	var safe: Vector3 = pl.get("_last_safe")
	if best == Vector3.INF or (Vector2(best.x - p.x, best.z - p.z).length() > 80.0 and safe != Vector3.ZERO):
		best = safe
	var sx := 276.0 + 7.0 * sin(p.z * 0.028) + 3.0 * sin(p.z * 0.071 + 1.0)
	if p.x > sx - 3.0 and absf(p.z) < 600.0:
		best = Vector3(sx - 8.0, 0.0, clampf(p.z, -480.0, 480.0))   # at sea: the beach straight in from where you were
	if main.sea and main.sea.ship_far_out():
		best = main.sea.ship.deck_spot()                             # far out on the open sea: back on board your ship
	if best == Vector3.INF or best == Vector3.ZERO:
		best = Vector3(20.0, 0.0, -128.0)
	pl.velocity = Vector3.ZERO
	var go := func():
		pl.teleport(best, pl.yaw)
		_fading = false
	if main.hud and main.hud.has_method("fade") and DisplayServer.get_name() != "headless":
		_fading = true
		pl.set_physics_process(false)
		main.hud.fade(func():
			go.call()
			pl.set_physics_process(true))
	else:
		go.call()
	if main.hud:
		main.hud.toast(msg, 3.0)


## Shore points of one water mesh: the edges that belong to only one triangle are its outline.
func _edges(mi: MeshInstance3D) -> PackedVector3Array:
	var out := PackedVector3Array()
	var a := mi.mesh.surface_get_arrays(0)
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var idx: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
	if idx.is_empty():
		for i in v.size():
			idx.append(i)
	var key := func(p: Vector3) -> Vector3i: return Vector3i(roundi(p.x * 50.0), roundi(p.y * 50.0), roundi(p.z * 50.0))
	var count := {}
	var ends := {}
	for t in range(0, idx.size() - 2, 3):
		for e in 3:
			var p0: Vector3 = v[idx[t + e]]
			var p1: Vector3 = v[idx[t + (e + 1) % 3]]
			var k0: Vector3i = key.call(p0)
			var k1: Vector3i = key.call(p1)
			var ek := [k0, k1] if str(k0) < str(k1) else [k1, k0]
			var s := str(ek)
			count[s] = count.get(s, 0) + 1
			ends[s] = [p0, p1]
	var xf := mi.global_transform
	var seen := {}
	for s in count:
		if count[s] != 1:
			continue
		var pe: Array = ends[s]
		var p0w: Vector3 = xf * (pe[0] as Vector3)
		var p1w: Vector3 = xf * (pe[1] as Vector3)
		var n := maxi(1, ceili(p0w.distance_to(p1w) / SHORE_STEP))
		for i in n + 1:
			var p := p0w.lerp(p1w, float(i) / n)
			var cell := Vector2i(floori(p.x / SHORE_STEP), floori(p.z / SHORE_STEP))
			if seen.has(cell):
				continue
			seen[cell] = true
			out.append(p)
	return out
