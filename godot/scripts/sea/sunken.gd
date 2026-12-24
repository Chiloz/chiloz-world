extends Node3D
## OLD KOPALA, THE CITY UNDER THE SEA (2026-12-20, roadmap #12: "the ocean needs hidden cities: when you swim down you
## find it, and you can actually enter the lost buildings").
##
## Out past the drop-off, almost 50 m down (190 m from the shore, off the beach north of the pier), lie the ruins of
## the old town the sea took long before Kopala was built: a broken stone plaza, a ring of columns (some fallen), a dozen
## roofless buildings leaning in the sand that you can swim into (doorways, window holes, a floor half way up), and in
## the middle the old crown monument, green with age (the story's crown came from here). Jellyfish lights drift over
## it and the water glows blue-green round the plaza.
## The first time you reach the plaza: "You found Old Kopala!" and K100 (once; GameData "sunken").
## Built when you come within BUILD_R, freed when you leave. Nothing to load from disk: it is all built from shapes.

const BUILD_R := 380.0
const D_OUT := 190.0
const Z := 40.0

var main: Node
var built := false
var found := false
var root: Node3D
var spot := Vector3.ZERO
var _jelly: Array = []


func setup(m: Node) -> void:
	main = m
	name = "OldKopala"
	var x: float = main.sea.sea_x(Z) + D_OUT
	var fy := -48.0
	if main.deep:
		var f: float = main.deep.floor_below(Vector3(x, 0, Z))
		if not is_nan(f):
			fy = f
	spot = Vector3(x, fy, Z)
	var s = GameData.load_save("sunken")
	found = s is Dictionary and bool(s.get("found", false))


func _floor(x: float, z: float) -> float:
	if main.deep:
		var f: float = main.deep.floor_below(Vector3(x, 0, z))
		if not is_nan(f):
			return f
	return spot.y


func _process(delta: float) -> void:
	var p: Vector3 = main.player.global_position
	var d := Vector2(p.x - spot.x, p.z - spot.z).length()
	if not built and d < BUILD_R:
		_build()
	elif built and d > BUILD_R + 80.0:
		root.queue_free()
		_jelly.clear()
		built = false
	if not built:
		return
	root.visible = main.sea.under_sea()           # 48 m down: only a diver can see it (2026-12-24, it was 223 draw calls on the beach)
	if not root.visible:
		return
	var t := Time.get_ticks_msec() / 1000.0
	for j in _jelly:
		var n: Node3D = j.node
		n.position = j.home + Vector3(sin(t * 0.2 + j.ph) * 3.0, sin(t * 0.5 + j.ph) * 1.2, cos(t * 0.17 + j.ph) * 3.0)
		n.scale = Vector3.ONE * (1.0 + sin(t * 2.0 + j.ph) * 0.12)
	if not found and p.distance_to(spot) < 30.0:
		found = true
		GameData.write_save("sunken", {"found": true})
		if main.game and main.game.inv:
			main.game.inv.add_money(100, "discover")
		if main.hud:
			main.hud.toast("You found OLD KOPALA, the city under the sea! +K100", 5.0)


func _mat(c: Color, emit := 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 1.0
	if emit > 0.0:
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = emit
	return m


func _box(parent: Node3D, m: Material, at: Vector3, size: Vector3, rot := Vector3.ZERO, solid := true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = m
	mi.position = at
	mi.rotation = rot
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	if solid:
		var b := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = size
		cs.shape = bs
		b.add_child(cs)
		mi.add_child(b)
	return mi


func _build() -> void:
	built = true
	root = Node3D.new()
	add_child(root)
	root.global_position = spot
	var rng := RandomNumberGenerator.new()
	rng.seed = 1958
	var stone := _mat(Color(0.42, 0.48, 0.44), 0.22)       # a faint glow so the ruins read in the deep blue
	var stone2 := _mat(Color(0.36, 0.42, 0.4), 0.22)
	var moss := _mat(Color(0.24, 0.38, 0.3), 0.22)
	var bronze := _mat(Color(0.32, 0.52, 0.42), 0.15)
	# the plaza: broken paving slabs
	for k in 40:
		var a := rng.randf() * TAU
		var r := sqrt(rng.randf()) * 22.0
		var at := Vector3(cos(a) * r, 0.0, sin(a) * r)
		at.y = _floor(spot.x + at.x, spot.z + at.z) - spot.y + 0.15
		_box(root, stone2 if k % 3 else moss, at, Vector3(rng.randf_range(2.5, 4.5), 0.3, rng.randf_range(2.5, 4.5)), Vector3(rng.randf_range(-0.08, 0.08), rng.randf() * TAU, rng.randf_range(-0.08, 0.08)))
	# a ring of columns, some standing, some fallen
	for k in 14:
		var a := TAU * k / 14.0
		var at := Vector3(cos(a) * 19.0, 0.0, sin(a) * 19.0)
		at.y = _floor(spot.x + at.x, spot.z + at.z) - spot.y
		if rng.randf() < 0.65:
			var h := rng.randf_range(4.0, 8.5)
			_box(root, stone, at + Vector3(0, h * 0.5, 0), Vector3(1.0, h, 1.0), Vector3(rng.randf_range(-0.12, 0.12), 0, rng.randf_range(-0.12, 0.12)))
			_box(root, stone2, at + Vector3(0, h + 0.2, 0), Vector3(1.5, 0.4, 1.5), Vector3.ZERO, false)
		else:
			_box(root, moss, at + Vector3(0, 0.5, 0), Vector3(1.0, 1.0, rng.randf_range(5.0, 7.0)), Vector3(0, a + rng.randf_range(-0.5, 0.5), 0.05))
	# the old crown monument in the middle
	var ped := _box(root, stone, Vector3(0, _floor(spot.x, spot.z) - spot.y + 1.5, 0), Vector3(5, 3, 5))
	var crown := Node3D.new()
	root.add_child(crown)
	crown.position = ped.position + Vector3(0, 2.8, 0)
	crown.rotation = Vector3(0.18, 0.4, 0.1)                 # tipped over a little
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 1.6
	tm.outer_radius = 2.1
	ring.mesh = tm
	ring.material_override = bronze
	crown.add_child(ring)
	for k in 7:
		var sp := MeshInstance3D.new()
		var pm := PrismMesh.new()
		pm.size = Vector3(0.6, 1.6 if k % 2 == 0 else 1.0, 0.3)
		sp.mesh = pm
		sp.material_override = bronze
		var a := TAU * k / 7.0
		sp.position = Vector3(cos(a) * 1.85, 0.8, sin(a) * 1.85)
		sp.rotation.y = -a + PI * 0.5
		crown.add_child(sp)
	# a dozen ruined buildings round the plaza: four walls with a doorway and window holes, no roof, some leaning,
	# some with a floor half way up. You can swim in through the doorways.
	for k in 12:
		var a := TAU * k / 12.0 + rng.randf_range(-0.15, 0.15)
		var r := rng.randf_range(30.0, 46.0)
		var c := Vector3(cos(a) * r, 0, sin(a) * r)
		c.y = _floor(spot.x + c.x, spot.z + c.z) - spot.y - 0.5
		var w := rng.randf_range(7.0, 12.0)
		var d := rng.randf_range(7.0, 11.0)
		var h := rng.randf_range(6.0, 15.0)
		var b := Node3D.new()
		root.add_child(b)
		b.position = c
		b.rotation = Vector3(rng.randf_range(-0.1, 0.1), -a + PI * 0.5, rng.randf_range(-0.12, 0.12))
		var m: Material = [stone, stone2, moss][k % 3]
		var T := 0.6
		_box(b, m, Vector3(0, h * 0.5, -d * 0.5), Vector3(w, h, T))
		_box(b, m, Vector3(-w * 0.5, h * 0.5, 0), Vector3(T, h * rng.randf_range(0.6, 1.0), d))
		_box(b, m, Vector3(w * 0.5, h * 0.5, 0), Vector3(T, h * rng.randf_range(0.5, 1.0), d))
		var gap := 2.4
		_box(b, m, Vector3(-(w + gap) * 0.25, h * 0.5, d * 0.5), Vector3((w - gap) * 0.5, h, T))
		_box(b, m, Vector3((w + gap) * 0.25, h * 0.5, d * 0.5), Vector3((w - gap) * 0.5, h, T))
		_box(b, m, Vector3(0, (h + 3.4) * 0.5, d * 0.5), Vector3(gap, h - 3.4, T))
		if h > 9.0:
			_box(b, stone2, Vector3(0, h * 0.5, -d * 0.15), Vector3(w - 0.6, 0.4, d * 0.65))     # a floor half way up
		var dark := _mat(Color(0.03, 0.05, 0.06))
		for wy in [3.0, 6.5, 10.0]:
			if wy < h - 1.0:
				for wx in [-w * 0.25, w * 0.25]:
					_box(b, dark, Vector3(wx, wy, -d * 0.5 - 0.31), Vector3(1.2, 1.4, 0.05), Vector3.ZERO, false)
	# light: a blue-green glow over the plaza, and jellyfish lights drifting
	for k in 4:
		var o := OmniLight3D.new()
		o.light_color = Color(0.35, 0.9, 0.8)
		o.light_energy = 6.0
		o.omni_range = 34.0
		o.position = Vector3(cos(k * 1.57) * 14.0, 10.0, sin(k * 1.57) * 14.0)
		root.add_child(o)
	var jm := _mat(Color(0.85, 0.5, 1.0), 3.0)
	jm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	jm.albedo_color.a = 0.6
	for k in 14:
		var n := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 0.5
		sm.height = 0.7
		sm.is_hemisphere = true
		n.mesh = sm
		n.material_override = jm
		root.add_child(n)
		var home := Vector3(rng.randf_range(-35, 35), rng.randf_range(6, 22), rng.randf_range(-35, 35))
		n.position = home
		_jelly.append({"node": n, "home": home, "ph": rng.randf() * TAU})
	var sign := Label3D.new()
	sign.text = "OLD KOPALA"
	sign.font_size = 96
	sign.pixel_size = 0.03
	sign.modulate = Color(0.7, 1.0, 0.9, 0.7)
	sign.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	sign.position = Vector3(0, 14.0, 0)
	sign.visibility_range_end = 70.0
	root.add_child(sign)



## how much this place lights the water round it (water.gd): 1 near, 0 far
func lit_at(p: Vector3) -> float:
	if not built:
		return 0.0
	return 1.0 - smoothstep(55.0, 99.0, p.distance_to(spot))
