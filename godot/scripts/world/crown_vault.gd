extends Node3D
## THE OLD VAULT (2026-12-24, story chapter 5 "The Vault"; cloud Claude). A forgotten service door in the loading yard behind Riverdale Mall;
## behind it stairs down to a vault from before the city. Four rooms, each asks for something chapters 1 to 4 taught:
##   LIGHT  (the summit)          turn the mirrors until the beam reaches the eye
##   WATER  (the deep)            three wheels, three tanks, every wheel fills two: bring them to the gold rings
##   WIND   (the sky isles)       climb the floating stones; whoever falls is carried back, after three falls the stones grow
##   SONG   (the Crystal Throat)  the crystals sing, sing it back: 3, 4, then 6 notes (it is the theme of the finale)
## then THE VAULT with the fifth shard, and behind the round door THE CROWN CHAMBER (scripts/game/finale.gd).
## Nobody can get stuck: solved rooms stay solved (saved), coming back starts at the room you were in, every room has a way out (E).
## Like the Crystal Throat it is built when you go in, high above the world (POCKET), and freed when you leave.

const VILLAKIT := preload("res://scripts/world/villakit.gd")
const POCKET := Vector3(60.0, 960.0, 45.0)       # under 1000 m: the online rules take no higher place
const DOOR_Z := 40.0                       # on the back wall of the mall, between two loading bays
const F := 6.0                             # the floor behind the wind room (you climb up to it)
const ROOMS := [["THE OLD STAIRS", 0.0], ["THE ROOM OF LIGHT", -7.0], ["THE ROOM OF WATER", -23.0], ["THE ROOM OF WIND", -39.0], ["THE ROOM OF SONG", -65.0], ["THE VAULT", -81.0], ["THE CROWN CHAMBER", -97.0]]
const PEDESTAL := Vector3(0, F, -89.0)
const PLINTH := Vector3(0, F, -109.0)

var main: Node
var story: Node
var player: Node3D
var inside := false
var root: Node3D
var solved := {"light": false, "water": false, "song": false}
var door_at := Vector3.ZERO                # where you stand in front of the door
var env: Environment
var visits := 0
var _items: Array = []                     # {at, r, name, acts: Callable -> Array}
var _gates := {}
var _room := -1
var _mats := {}
var _hum: AudioStreamPlayer
var _sounds := {}
var _env_t := 0.0
var keeper: Node3D                         # Mama Bwalya waits in the chamber
var oculus: MeshInstance3D


func setup(m: Node, s: Node) -> void:
	main = m
	story = s
	player = m.player
	name = "OldVault"
	_door()


func at(p: Vector3) -> Vector3:
	return POCKET + p


# ------------------------------------------------------------------ the door behind the mall
func _door() -> void:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(66.0, 30.0, DOOR_Z), Vector3(66.0, -20.0, DOOR_Z), 1)
	var h := space.intersect_ray(q)
	var gy := float(h.position.y) if not h.is_empty() else 0.0
	var wall := 57.0
	for y in [0.6, 1.4, 2.2]:                                   # the outermost thing there (plinths and pilasters stand out)
		q = PhysicsRayQueryParameters3D.create(Vector3(68.0, gy + y, DOOR_Z), Vector3(40.0, gy + y, DOOR_Z), 1)
		h = space.intersect_ray(q)
		if not h.is_empty():
			wall = maxf(wall if y > 0.6 else -INF, float(h.position.x))
	door_at = Vector3(wall + 1.5, gy, DOOR_Z)
	var n := Node3D.new()
	n.name = "VaultDoor"
	add_child(n)
	n.global_position = Vector3(wall, gy, DOOR_Z)
	var k := VILLAKIT.new()
	k.box("vstone", Vector3(-0.3, -0.3, -1.45), Vector3(0.35, 3.0, -0.95))
	k.box("vstone", Vector3(-0.3, -0.3, 0.95), Vector3(0.35, 3.0, 1.45))
	k.box("vstone", Vector3(-0.3, 2.7, -1.6), Vector3(0.45, 3.25, 1.6))
	k.box("vstone", Vector3(-0.3, -0.3, -1.6), Vector3(0.75, 0.06, 1.6))
	k.box("bronze", Vector3(-0.2, 0.0, -0.95), Vector3(0.1, 2.7, -0.02))
	k.box("bronze", Vector3(-0.2, 0.0, 0.02), Vector3(0.1, 2.7, 0.95))
	for z in [-0.48, 0.48]:
		for y in [0.55, 1.35, 2.15]:
			k.box("bronze2", Vector3(0.1, y - 0.3, z - 0.34), Vector3(0.15, y + 0.3, z + 0.34), false)
	k.build(n, _materials())
	var c := GoldCrown.whole()                                     # the old sign: a small gold crown over the lintel
	n.add_child(c)
	c.scale = Vector3.ONE * 0.2
	c.position = Vector3(0.45, 2.83, 0.0)
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		(mi as MeshInstance3D).visibility_range_end = 160.0


func door_pos() -> Vector3:
	return door_at


# ------------------------------------------------------------------ interaction (story.gd best -> main)
func best(p: Vector3) -> Dictionary:
	if not inside:
		var d := p.distance_to(door_at)
		if d > 3.2:
			return {}
		return {"d": d, "name": "AN OLD BRONZE DOOR", "actions": story.door_actions()}
	var out := {}
	for it in _items:
		var d := p.distance_to(it.at)
		if d < float(it.r) and (out.is_empty() or d < float(out.d)):
			var acts: Array = (it.acts as Callable).call()
			if acts.size() > 0:
				out = {"d": d, "name": it.name, "actions": acts}
	return out


func _item(p: Vector3, r: float, nm: String, acts: Callable) -> void:
	_items.append({"at": at(p), "r": r, "name": nm, "acts": acts})


func _fade(go: Callable, hold: float) -> void:
	if main.hud and DisplayServer.get_name() != "headless":
		main.hud.fade(go, hold)
	else:
		go.call()


## to: "" = where you left off, "chamber" = straight to the Crown Chamber
func enter(to := "") -> void:
	_fade(func(): arrive(to), 0.7)


func arrive(to := "") -> void:
	_build()
	inside = true
	visits += 1
	_eyes(true)
	var p := Vector3(0, 0, -2.0)
	if to == "chamber":
		p = Vector3(0, F, -99.5)
	elif solved.song:
		p = Vector3(0, F, -83.0)
	elif story.reached_wind:
		p = Vector3(0, F, -67.0)
	elif solved.water:
		p = Vector3(0, 0, -41.0)
	elif solved.light:
		p = Vector3(0, 0, -25.0)
	player.teleport(at(p) + Vector3(0, 0.3, 0), 0.0, true)


func leave() -> void:
	_fade(func():
		drop()
		player.teleport(door_at + Vector3(0.6, 0.2, 0), -PI * 0.5, true), 0.4)    # indoor: under the canopy, not on it


## out of the vault, whatever the way: free it, give the eyes back
func drop() -> void:
	if not inside:
		return
	inside = false
	_eyes(false)
	if story._shard5 and story._shard5.get_parent() != story:
		story._shard5.get_parent().remove_child(story._shard5)
		story.add_child(story._shard5)
		story._shard5.visible = false
	if root:
		root.queue_free()
	root = null
	keeper = null
	_items.clear()
	_gates.clear()
	_beam.clear()
	_mirrors.clear()
	_tanks.clear()
	_stones.clear()
	_cry.clear()


## in here the sky does not exist: an own dark environment on the camera, and no sun or moon through the walls
func _eyes(on: bool) -> void:
	if on:
		env = (main.env as Environment).duplicate()
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.012, 0.01, 0.018)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(0.56, 0.5, 0.62)
		env.ambient_light_energy = 0.55
		env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		env.fog_enabled = false
		env.volumetric_fog_enabled = false
		env.tonemap_exposure = 1.15
	player.camera.environment = env if on else null
	for l in [main.sun, main.get("moon")]:
		if l:
			(l as DirectionalLight3D).light_cull_mask = 0 if on else 0xFFFFFFFF
	if on:
		if _hum == null:
			_hum = AudioStreamPlayer.new()
			_hum.bus = "Ambience"
			add_child(_hum)
			var s: AudioStreamOggVorbis = load("res://audio/story/vault_hum.ogg")
			s.loop = true
			_hum.stream = s
			_hum.volume_db = -14.0
		_hum.play()
	elif _hum:
		_hum.stop()


func sfx(nm: String, vol := 0.0, pitch := 1.0) -> void:
	_sounds[nm] = int(_sounds.get(nm, 0)) + 1
	var a := AudioStreamPlayer.new()
	a.stream = load("res://audio/story/%s.wav" % nm)
	a.bus = "Effects" if AudioServer.get_bus_index("Effects") >= 0 else "Master"
	a.volume_db = vol
	a.pitch_scale = pitch
	add_child(a)
	a.finished.connect(a.queue_free)
	a.play()


func _physics_process(dt: float) -> void:
	if not inside:
		return
	var p: Vector3 = player.global_position - POCKET
	if p.length() > 400.0:                                         # left by Travel, a respawn, Join
		drop()
		return
	var r := 0
	for i in ROOMS.size():
		if p.z < float(ROOMS[i][1]):
			r = i
	if r != _room:
		_room = r
		if main.hud and r > 0:
			main.hud.toast(String(ROOMS[r][0]), 2.6)
		if r >= 4 and not story.reached_wind:
			story.reached_wind = true
			story._save()
		if r == 6:
			story.reach("chamber")
	_wind(p, dt)
	_song(dt)
	if keeper:
		(keeper.get_meta("char") as ChilozCharacter).animate(dt, 0.0)
		var d := player.global_position - keeper.global_position
		if d.length() < 9.0:
			keeper.rotation.y = lerp_angle(keeper.rotation.y, atan2(-d.x, -d.z), 1.0 - exp(-4.0 * dt))


# ------------------------------------------------------------------ building
func _materials() -> Dictionary:
	if not _mats.is_empty():
		return _mats
	var tx := func(f: String, tint: Color, rough: float, s: float) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.albedo_texture = load("res://world/oceankit/%s" % f)
		m.albedo_color = tint
		m.roughness = rough
		m.uv1_triplanar = true
		m.uv1_scale = Vector3.ONE * s
		return m
	var plain := func(c: Color, metal: float, rough: float) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.metallic = metal
		m.roughness = rough
		return m
	var glow := func(c: Color, e: float) -> StandardMaterial3D:
		var m := StandardMaterial3D.new()
		m.albedo_color = c
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = e
		return m
	_mats = {"vstone": tx.call("ocean_kit_stone_dark.jpg", Color(1.25, 1.1, 0.95), 0.92, 0.4), "vfloor": tx.call("ocean_kit_stone_dark.jpg", Color(0.95, 0.86, 0.8), 0.7, 0.55),
		"vlight": tx.call("ocean_kit_stone_white.jpg", Color(0.92, 0.82, 0.66), 0.8, 0.4), "bronze": plain.call(Color(0.42, 0.28, 0.13), 0.55, 0.42),
		"bronze2": plain.call(Color(0.58, 0.40, 0.18), 0.6, 0.35), "vgold": GoldCrown.gold(), "glowgold": glow.call(Color(1.0, 0.72, 0.25), 1.6),
		"glowblue": glow.call(Color(0.2, 0.65, 1.0), 1.1), "dark": plain.call(Color(0.03, 0.03, 0.04), 0.0, 1.0)}
	return _mats


func _mesh(m: Mesh, mat, p: Vector3, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _materials()[mat] if mat is String else mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	(parent if parent else root).add_child(mi)
	mi.position = p
	return mi


func _cyl(r0: float, r1: float, h: float, seg := 20) -> CylinderMesh:
	var c := CylinderMesh.new()
	c.top_radius = r1
	c.bottom_radius = r0
	c.height = h
	c.radial_segments = seg
	c.rings = 1
	return c


func _lamp(p: Vector3, col: Color, e: float, r: float) -> OmniLight3D:
	var o := OmniLight3D.new()
	o.light_color = col
	o.light_energy = e
	o.omni_range = r
	o.shadow_enabled = false
	root.add_child(o)
	o.position = p
	return o


func _text(t: String, p: Vector3, yaw := 0.0, size := 0.0052) -> Label3D:
	var l := Label3D.new()
	l.text = t
	l.font_size = 64
	l.pixel_size = size
	l.outline_size = 10
	l.modulate = Color(1.0, 0.84, 0.45)
	l.outline_modulate = Color(0.12, 0.07, 0.02)
	l.width = 1700
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.rotation.y = yaw
	root.add_child(l)
	l.position = p
	return l


## a wall across the way, with a doorway (2.8 wide, 3.4 high, its sill at dy) and a stone frame round it
func _across(k, z: float, x: float, y0: float, y1: float, dy: float) -> void:
	k.box("vstone", Vector3(-x, y0, z - 0.4), Vector3(-1.4, y1, z + 0.4))
	k.box("vstone", Vector3(1.4, y0, z - 0.4), Vector3(x, y1, z + 0.4))
	k.box("vstone", Vector3(-1.4, dy + 3.4, z - 0.4), Vector3(1.4, y1, z + 0.4))
	if dy > y0:
		k.box("vstone", Vector3(-1.4, y0, z - 0.4), Vector3(1.4, dy, z + 0.4))
	for s in [-1.0, 1.0]:
		k.box("vlight", Vector3(s * 1.6 - 0.22, dy, z - 0.52), Vector3(s * 1.6 + 0.22, dy + 3.4, z + 0.52))
	k.box("vlight", Vector3(-1.95, dy + 3.4, z - 0.55), Vector3(1.95, dy + 3.85, z + 0.55))


## floor, ceiling and the two long walls of a room, a ledge of light stone at the foot of the walls, pillars every 4 m
func _shell(k, z0: float, z1: float, x: float, y0: float, y1: float, pillars := true) -> void:
	k.box("vfloor", Vector3(-x, y0 - 0.5, z1), Vector3(x, y0, z0))
	k.box("vstone", Vector3(-x, y1, z1), Vector3(x, y1 + 0.5, z0))
	for s in [-1.0, 1.0]:
		k.box("vstone", Vector3(minf(s * x, s * (x + 0.5)), y0 - 0.5, z1), Vector3(maxf(s * x, s * (x + 0.5)), y1 + 0.5, z0))
		k.box("vlight", Vector3(minf(s * x, s * (x - 0.18)), y0, z1), Vector3(maxf(s * x, s * (x - 0.18)), y0 + 0.35, z0), false)
		if pillars:
			var z := z0 - 2.0
			while z > z1 + 1.0:
				k.box("vlight", Vector3(minf(s * x, s * (x - 0.45)), y0, z - 0.35), Vector3(maxf(s * x, s * (x - 0.45)), y1, z + 0.35))
				z -= 4.0


func _part(nm: String) -> Node3D:
	var n := Node3D.new()
	n.name = nm
	root.add_child(n)
	return n


func _gate(id: String, z: float, dy: float, open: bool) -> void:
	var b := AnimatableBody3D.new()
	b.sync_to_physics = false
	b.collision_layer = 1
	root.add_child(b)
	b.position = Vector3(0, dy + 1.7, z)
	var bm := BoxMesh.new()
	bm.size = Vector3(2.8, 3.4, 0.36)
	_mesh(bm, "bronze", Vector3.ZERO, b)
	for s in [-1.0, 1.0]:
		var c := GoldCrown.whole()
		b.add_child(c)
		c.scale = Vector3.ONE * 0.34
		c.position = Vector3(0, -0.1, s * 0.12)
		for y in [-1.35, 1.35]:
			var tr := BoxMesh.new()
			tr.size = Vector3(2.5, 0.09, 0.05)
			_mesh(tr, "vgold", Vector3(0, y, s * 0.2), b)
	var cs := CollisionShape3D.new()
	var sh := BoxShape3D.new()
	sh.size = bm.size
	cs.shape = sh
	b.add_child(cs)
	_gates[id] = {"node": b, "y": dy + 1.7, "open": open}
	if open:
		b.position.y += 3.3


func open_gate(id: String) -> void:
	var g: Dictionary = _gates.get(id, {})
	if g.is_empty() or g.open:
		return
	g.open = true
	sfx("stone_slide", -2.0)
	var tw := create_tween()
	tw.tween_property(g.node, "position:y", float(g.y) + 3.3, 2.0).set_trans(Tween.TRANS_SINE)


func _build() -> void:
	if root:
		root.queue_free()
	_items.clear()
	_gates.clear()
	_room = -1
	root = Node3D.new()
	root.name = "Vault"
	add_child(root)
	root.global_position = POCKET
	var ex := _materials()
	# ---- the old stairs
	var k := VILLAKIT.new()
	_shell(k, 0.0, -7.0, 3.5, 0.0, 4.6)
	k.box("vstone", Vector3(-3.5, 0, 0.0), Vector3(3.5, 4.6, 0.5))
	k.box("bronze", Vector3(-1.1, 0, -0.12), Vector3(1.1, 2.7, 0.0))
	k.box("vlight", Vector3(-1.4, 0, -0.2), Vector3(-1.1, 3.0, 0.0))
	k.box("vlight", Vector3(1.1, 0, -0.2), Vector3(1.4, 3.0, 0.0))
	k.box("vlight", Vector3(-1.4, 2.7, -0.2), Vector3(1.4, 3.0, 0.0))
	k.build(_part("Stairs"), ex)
	_lamp(Vector3(0, 3.4, -3.0), Color(1.0, 0.72, 0.42), 1.8, 10.0)
	_text("What the crown taught you, the vault will ask.", Vector3(0, 4.15, -6.5))
	_item(Vector3(0, 0, -0.8), 2.2, "The way out", func(): return [{"label": "Go up into the daylight", "run": leave}])
	_light_room(ex)
	_water_room(ex)
	_wind_room(ex)
	_song_room(ex)
	_vault_room(ex)
	_chamber(ex)


# ------------------------------------------------------------------ 1. LIGHT: the beam, four mirrors, the eye
const BEAM_Y := 1.4
const LANTERN := Vector3(-7.4, BEAM_Y, -11.0)
const EYE := Vector3(-5.8, BEAM_Y, -22.55)
const MIRRORS := [[Vector3(-4, 0, -11), 1], [Vector3(4, 0, -11), 0], [Vector3(4, 0, -19), 2], [Vector3(-5.8, 0, -19), 0]]     # place, how it stands at first
var _mirrors: Array = []       # {node, k}
var _beam: Array = []
var _eye: MeshInstance3D
var _hint_t := 0.0


func _light_room(ex: Dictionary) -> void:
	var k := VILLAKIT.new()
	_across(k, -7.0, 8.5, 0.0, 6.5, 0.0)
	_shell(k, -7.0, -23.0, 8.0, 0.0, 6.5)
	for m in MIRRORS:
		k.shape("vlight", _cyl(0.55, 0.42, 0.7), Transform3D(Basis(), m[0] + Vector3(0, 0.35, 0)), false, true)
	k.box("bronze2", Vector3(-8.0, 0.9, -11.4), Vector3(-7.45, 1.9, -10.6))
	k.shape("bronze2", _cyl(0.75, 0.75, 0.2, 28), Transform3D(Basis(Vector3.RIGHT, PI * 0.5), EYE + Vector3(0, 0, -0.03)))
	k.build(_part("Light"), ex)
	_lamp(Vector3(0, 5.2, -11.5), Color(1.0, 0.8, 0.5), 1.5, 13.0)
	_lamp(Vector3(0, 5.2, -19.0), Color(1.0, 0.8, 0.5), 1.2, 13.0)
	_text("LIGHT climbed the mountain first.\nTurn its path until the eye can see it.", Vector3(0, 5.2, -22.5))
	_eye = _mesh(_cyl(0.5, 0.5, 0.12, 28), StandardMaterial3D.new(), EYE + Vector3(0, 0, 0.12))
	_eye.rotation.x = PI * 0.5
	(_eye.material_override as StandardMaterial3D).emission_enabled = true
	_mirrors.clear()
	var glassm := StandardMaterial3D.new()
	glassm.albedo_color = Color(0.82, 0.92, 1.0)
	glassm.metallic = 0.35
	glassm.roughness = 0.08
	glassm.emission_enabled = true
	glassm.emission = Color(0.35, 0.5, 0.65)
	glassm.emission_energy_multiplier = 0.35
	for i in MIRRORS.size():
		var n := Node3D.new()
		root.add_child(n)
		n.position = MIRRORS[i][0] + Vector3(0, BEAM_Y, 0)
		var disc := _mesh(_cyl(0.6, 0.6, 0.05, 28), glassm, Vector3.ZERO, n)
		disc.rotation.x = PI * 0.5
		var rim := TorusMesh.new()
		rim.inner_radius = 0.58
		rim.outer_radius = 0.7
		rim.rings = 28
		rim.ring_segments = 8
		_mesh(rim, "vgold", Vector3.ZERO, n).rotation.x = PI * 0.5
		_mesh(_cyl(0.05, 0.05, 0.2), "bronze2", Vector3(0, -0.66, 0), n)
		var kk: int = [0, 1, 3, 3][i] if solved.light else int(MIRRORS[i][1])
		if solved.light and i == 0:
			kk = 2                                                     # edge on: the beam passes
		_mirrors.append({"node": n, "k": kk})
		n.rotation.y = _mirror_yaw(kk)
		_item(MIRRORS[i][0], 2.0, "A mirror", _mirror_acts.bind(i))
	_beam.clear()
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.albedo_color = Color(1.0, 0.85, 0.45, 0.85)
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	for i in 10:
		var b := BoxMesh.new()
		b.size = Vector3(0.07, 0.07, 1.0)
		_beam.append(_mesh(b, bm, Vector3.ZERO))
	_gate("light", -23.0, 0.0, solved.light)
	_trace()


## the mirror's face points along k x 45 degrees in the floor plane (0 = +X); four different ways to stand
static func _normal(k: int) -> Vector2:
	return Vector2.from_angle(k * PI * 0.25)


func _mirror_yaw(k: int) -> float:
	var n := _normal(k)
	return atan2(n.x, n.y)


func _mirror_acts(i: int) -> Array:
	if solved.light:
		return []
	return [{"label": "Turn the mirror", "run": turn_mirror.bind(i)}]


func turn_mirror(i: int) -> void:
	var m: Dictionary = _mirrors[i]
	m.k = (int(m.k) + 1) % 4
	sfx("clunk", -8.0, 1.2)
	var n: Node3D = m.node
	var tw := create_tween()
	tw.tween_property(n, "rotation:y", n.rotation.y + angle_difference(n.rotation.y, _mirror_yaw(m.k)), 0.22)
	_trace()


## follow the light from the lantern: mirrors bend it, walls stop it
func _trace() -> bool:
	var p := Vector2(LANTERN.x, LANTERN.z)
	var d := Vector2(1, 0)
	var hit := false
	var used := 0
	for b in _beam:
		(b as Node3D).visible = false
	while used < _beam.size():
		var near := INF
		var which := -1
		for i in _mirrors.size():
			var q := Vector2(MIRRORS[i][0].x, MIRRORS[i][0].z) - p
			var along := q.dot(d)
			if along > 0.2 and absf(q.cross(d)) < 0.2 and along < near:
				near = along
				which = i
		var wall := (7.6 - p.x if d.x > 0.5 else (p.x + 7.6 if d.x < -0.5 else (p.y + 22.45 if d.y < -0.5 else -7.55 - p.y)))
		var l := minf(near, wall)
		var s: MeshInstance3D = _beam[used]
		used += 1
		var a := Vector3(p.x, BEAM_Y, p.y)
		var e := a + Vector3(d.x, 0, d.y) * l
		s.visible = true
		s.position = (a + e) * 0.5
		s.scale = Vector3(1, 1, maxf(0.05, l))
		s.rotation.y = 0.0 if absf(d.x) < 0.5 else PI * 0.5
		p += d * l
		if which < 0 or near > wall:
			hit = absf(p.x - EYE.x) < 0.3 and d.y < -0.5
			break
		var n := _normal(_mirrors[which].k)
		d = (d - 2.0 * d.dot(n) * n)
		d = Vector2(roundf(d.x), roundf(d.y))
	var em := _eye.material_override as StandardMaterial3D
	em.albedo_color = Color(1.0, 0.85, 0.4) if hit else Color(0.16, 0.14, 0.16)
	em.emission = Color(1.0, 0.75, 0.3)
	em.emission_energy_multiplier = 2.4 if hit else 0.0
	if hit and not solved.light:
		_solve("light", "The eye opens. The stone moves.")
	return hit


func _solve(id: String, say: String) -> void:
	solved[id] = true
	story._save()
	sfx("crystal", -4.0, 1.0)
	if main.hud:
		main.hud.toast(say, 3.5)
	open_gate(id)


# ------------------------------------------------------------------ 2. WATER: three wheels, three tanks, every wheel fills two
const WHEELS := [[0, 1], [1, 2], [0, 2]]
const GOAL := [2, 3, 1]
const TANK_X := [-4.6, 0.0, 4.6]
var level := [1, 0, 1]
var _tanks: Array = []
var _wheels: Array = []


func _water_h(l: int) -> float:
	return 0.35 + 0.95 * l


func _water_room(ex: Dictionary) -> void:
	var k := VILLAKIT.new()
	_across(k, -23.0, 8.5, 0.0, 6.5, 0.0)
	_shell(k, -23.0, -39.0, 8.0, 0.0, 6.5)
	var cols := ["glowgold", "vgold", "glowblue"]
	for i in 3:                                                        # the pipes on the floor show which wheel feeds which tank
		var wx: float = TANK_X[i]
		k.shape("vlight", _cyl(0.5, 0.4, 0.8), Transform3D(Basis(), Vector3(wx, 0.4, -28.5)), false, true)
		k.shape("vlight", _cyl(1.25, 1.15, 0.6, 28), Transform3D(Basis(), Vector3(wx, 0.3, -35.0)), false, true)
		k.shape("bronze2", _cyl(1.05, 1.15, 0.3, 28), Transform3D(Basis(), Vector3(wx, 4.75, -35.0)))
		var z := -30.0 - i * 0.8
		var ox := (i - 1) * 0.3
		k.box(cols[i], Vector3(wx + ox - 0.06, 0.0, z - 0.06), Vector3(wx + ox + 0.06, 0.07, -28.5), false)
		var xs := [TANK_X[WHEELS[i][0]] + ox, TANK_X[WHEELS[i][1]] + ox, wx + ox]
		k.box(cols[i], Vector3(xs.min() - 0.06, 0.0, z - 0.06), Vector3(xs.max() + 0.06, 0.07, z + 0.06), false)
		for q in WHEELS[i]:
			k.box(cols[i], Vector3(TANK_X[q] + ox - 0.06, 0.0, -35.0), Vector3(TANK_X[q] + ox + 0.06, 0.07, z), false)
	k.build(_part("Water"), ex)
	_lamp(Vector3(0, 5.4, -28.0), Color(1.0, 0.8, 0.55), 1.4, 13.0)
	for x in [-3.0, 3.0]:
		_lamp(Vector3(x, 3.0, -33.0), Color(0.35, 0.7, 1.0), 1.3, 9.0)
	_text("WATER remembers its level. Every wheel fills two.\nBring all three to their gold rings.\nA full one starts again from empty.", Vector3(0, 5.75, -33.4))
	var gl := StandardMaterial3D.new()
	gl.albedo_color = Color(0.75, 0.9, 1.0, 0.14)
	gl.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	gl.roughness = 0.05
	var wa := StandardMaterial3D.new()
	wa.albedo_color = Color(0.12, 0.5, 0.85, 0.8)
	wa.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	wa.emission_enabled = true
	wa.emission = Color(0.05, 0.35, 0.7)
	wa.emission_energy_multiplier = 0.7
	if solved.water:
		level = GOAL.duplicate()
	_tanks.clear()
	_wheels.clear()
	for i in 3:
		var w := _mesh(_cyl(0.86, 0.86, 1.0, 28), wa, Vector3.ZERO)
		_mesh(_cyl(0.95, 0.95, 4.0, 28), gl, Vector3(TANK_X[i], 2.6, -35.0))
		var ring := TorusMesh.new()
		ring.inner_radius = 0.96
		ring.outer_radius = 1.08
		ring.rings = 32
		ring.ring_segments = 8
		_mesh(ring, "glowgold", Vector3(TANK_X[i], 0.6 + _water_h(GOAL[i]), -35.0))
		_tanks.append(w)
		_set_tank(i, _water_h(level[i]))
		var wh := Node3D.new()
		root.add_child(wh)
		wh.position = Vector3(TANK_X[i], 1.05, -28.5)
		wh.rotation.x = 0.5
		var tr := TorusMesh.new()
		tr.inner_radius = 0.34
		tr.outer_radius = 0.42
		tr.rings = 24
		tr.ring_segments = 8
		_mesh(tr, "bronze2", Vector3.ZERO, wh)
		for a in 3:
			var sp := BoxMesh.new()
			sp.size = Vector3(0.74, 0.05, 0.06)
			_mesh(sp, "bronze2", Vector3.ZERO, wh).rotation.y = a * PI / 3.0
		_wheels.append(wh)
		_item(Vector3(TANK_X[i], 0, -28.5), 2.0, ["The left wheel", "The middle wheel", "The right wheel"][i], func(): return [] if solved.water else [{"label": "Turn the wheel", "run": turn_wheel.bind(i)}])
	_gate("water", -39.0, 0.0, solved.water)


func _set_tank(i: int, h: float) -> void:
	var w: MeshInstance3D = _tanks[i]
	w.scale.y = h
	w.position = Vector3(TANK_X[i], 0.6 + h * 0.5, -35.0)


func turn_wheel(i: int) -> void:
	sfx("clunk", -8.0, 0.8)
	if main.sound:
		main.sound.shot("splash_small", 0.5, 0.8)
	var tw := create_tween().set_parallel()
	tw.tween_property(_wheels[i], "rotation:y", (_wheels[i] as Node3D).rotation.y + PI * 0.5, 0.6)
	for q in WHEELS[i]:
		var from := _water_h(level[q])
		level[q] = (int(level[q]) + 1) % 4
		tw.tween_method((func(h: float): if q < _tanks.size(): _set_tank(q, h)), from, _water_h(level[q]), 0.8).set_trans(Tween.TRANS_SINE)
	if level == GOAL:
		_solve("water", "Three waters, three rings. The stone moves.")


# ------------------------------------------------------------------ 3. WIND: floating stones, nobody falls for long
const STONES := [Vector3(0.0, 0.6, -46.0), Vector3(2.3, 1.3, -48.3), Vector3(0.4, 2.0, -50.6), Vector3(-2.4, 2.7, -52.6), Vector3(-0.6, 3.5, -55.0), Vector3(2.0, 4.3, -56.9), Vector3(0.3, 5.1, -59.2)]
const REST := 3                            # the big stone in the middle: falls from above it bring you back here
var _stones: Array = []
var falls := 0
var _rest_ok := false


func _wind_room(ex: Dictionary) -> void:
	var k := VILLAKIT.new()
	_across(k, -39.0, 8.5, -9.0, 13.0, 0.0)
	for s in [-1.0, 1.0]:
		k.box("vstone", Vector3(minf(s * 7.0, s * 7.5), -9.0, -65.0), Vector3(maxf(s * 7.0, s * 7.5), 13.0, -39.0))
		for z in [-41.0, -47.0, -53.0, -59.0, -64.0]:
			k.box("vlight", Vector3(minf(s * 7.0, s * 6.5), -9.0, z - 0.4), Vector3(maxf(s * 7.0, s * 6.5), 13.0, z + 0.4))
	k.box("vstone", Vector3(-7, 13.0, -65.0), Vector3(7, 13.5, -39.0))
	k.box("dark", Vector3(-7, -9.5, -65.0), Vector3(7, -9.0, -39.0))
	k.box("vfloor", Vector3(-7, -9.0, -44.2), Vector3(7, 0.0, -39.0))
	k.box("vfloor", Vector3(-7, -9.0, -65.0), Vector3(7, F, -61.0))
	k.box("vlight", Vector3(-7, -0.02, -44.35), Vector3(7, 0.06, -44.0), false)
	k.box("vlight", Vector3(-7, F - 0.02, -61.2), Vector3(7, F + 0.06, -60.85), false)
	k.build(_part("Wind"), ex)
	_lamp(Vector3(0, 4.5, -41.5), Color(1.0, 0.82, 0.55), 1.4, 11.0)
	_lamp(Vector3(0, 9.5, -52.0), Color(0.75, 0.9, 1.0), 2.0, 17.0)
	_lamp(Vector3(0, -5.0, -52.0), Color(0.35, 0.7, 1.0), 1.8, 14.0)
	_lamp(Vector3(0, F + 4.0, -62.5), Color(1.0, 0.82, 0.55), 1.4, 10.0)
	_text("WIND taught you to climb the sky.\nIt will not let you fall.", Vector3(-4.3, 2.9, -39.55), PI)
	_text("WIND taught you to climb the sky.\nIt will not let you fall.", Vector3(0, 11.2, -64.5), 0.0, 0.008)
	_stones.clear()
	for i in STONES.size():
		_stone(i, 1.0)
	if Settings.story_fx:                                              # the wind you can see
		var c := CPUParticles3D.new()
		c.amount = 70
		c.lifetime = 3.2
		c.preprocess = 3.0
		c.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
		c.emission_box_extents = Vector3(6.0, 0.5, 8.0)
		c.direction = Vector3.UP
		c.spread = 4.0
		c.gravity = Vector3.ZERO
		c.initial_velocity_min = 4.0
		c.initial_velocity_max = 7.0
		var q := QuadMesh.new()
		q.size = Vector2(0.03, 0.9)
		c.mesh = q
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		m.albedo_color = Color(0.75, 0.92, 1.0, 0.22)
		c.material_override = m
		c.visibility_aabb = AABB(Vector3(-8, -2, -10), Vector3(16, 26, 20))
		root.add_child(c)
		c.position = Vector3(0, -8.0, -52.5)


func _stone(i: int, grow: float) -> void:
	var r := (1.55 if i == REST else 1.1) * grow
	var b := StaticBody3D.new()
	b.collision_layer = 1
	root.add_child(b)
	b.position = STONES[i] - Vector3(0, 0.25, 0)
	_mesh(_cyl(r * 0.72, r, 0.5, 9), "vlight", Vector3.ZERO, b)
	_mesh(_cyl(0.05, r * 0.7, 0.7, 9), "vstone", Vector3(0, -0.6, 0), b)
	var ring := TorusMesh.new()
	ring.inner_radius = r * 0.97
	ring.outer_radius = r * 1.03
	ring.rings = 27
	ring.ring_segments = 6
	_mesh(ring, "glowgold" if i == REST else "glowblue", Vector3(0, 0.2, 0), b)
	var cs := CollisionShape3D.new()
	var sh := CylinderShape3D.new()
	sh.radius = r
	sh.height = 0.5
	cs.shape = sh
	b.add_child(cs)
	if i < _stones.size():
		(_stones[i] as Node).queue_free()
		_stones[i] = b
	else:
		_stones.append(b)


func _wind(p: Vector3, _dt: float) -> void:
	if p.z > -44.0 or p.z < -61.0:
		if p.z > -44.0:
			_rest_ok = false
		return
	if player.is_on_floor() and Vector2(p.x - STONES[REST].x, p.z - STONES[REST].z).length() < 1.8 and p.y > 2.4:
		_rest_ok = true
	if p.y > -4.0:
		return
	falls += 1
	sfx("whoosh", -2.0)
	var back: Vector3 = STONES[REST] if _rest_ok else Vector3(0, 0, -42.5)
	player.teleport(at(back) + Vector3(0, 0.3, 0), 0.0, true)
	if falls == 3:
		for i in STONES.size():
			_stone(i, 1.45)
	if main.hud:
		main.hud.toast("The wind makes the stones wider for you." if falls == 3 else "The wind catches you and carries you back.", 3.0)


# ------------------------------------------------------------------ 4. SONG: five crystals, three rounds
const TUNE := [2, 3, 4, 3, 2, 1]                                    # E G A G E D on C D E G A: the crown's own theme
const STEPS := [0, 2, 4, 7, 9]
const LENS := [3, 4, 6]
const SONG_AT := Vector3(0, F, -72.5)
const CCOL := [Color(1.0, 0.35, 0.4), Color(1.0, 0.65, 0.2), Color(0.5, 1.0, 0.45), Color(0.3, 0.75, 1.0), Color(0.8, 0.45, 1.0)]
var _cry: Array = []            # {mat, light}
var _lit := [0.0, 0.0, 0.0, 0.0, 0.0]
var song := {"round": 0, "mode": "wait", "i": 0, "t": 0.0}          # mode: wait, play, listen, done


func crystal_pos(i: int) -> Vector3:
	var a := deg_to_rad(-64.0 + 32.0 * i)
	return SONG_AT + Vector3(sin(a) * 4.6, 0, -cos(a) * 4.6)


func _song_room(ex: Dictionary) -> void:
	var k := VILLAKIT.new()
	_across(k, -65.0, 8.5, -9.0, 13.0, F)
	_shell(k, -65.0, -81.0, 8.0, F, F + 6.5)
	for i in 5:
		k.shape("vlight", _cyl(0.55, 0.45, 0.6), Transform3D(Basis(), crystal_pos(i) + Vector3(0, 0.3, 0)), false, true)
	k.shape("vlight", _cyl(0.6, 0.5, 0.9), Transform3D(Basis(), SONG_AT + Vector3(0, 0.45, 2.6)), false, true)
	k.build(_part("Song"), ex)
	_lamp(Vector3(0, F + 5.3, -69.0), Color(0.75, 0.65, 1.0), 1.3, 13.0)
	_text("The Crystal Throat gave you its SONG.\nListen. Then sing it back.", Vector3(0, F + 5.3, -80.5))
	var bell := SphereMesh.new()
	bell.radius = 0.3
	bell.height = 0.6
	_mesh(bell, "vgold", SONG_AT + Vector3(0, 1.15, 2.6))
	_cry.clear()
	for i in 5:
		var m := StandardMaterial3D.new()
		m.albedo_color = CCOL[i]
		m.roughness = 0.12
		m.emission_enabled = true
		m.emission = CCOL[i]
		m.emission_energy_multiplier = 0.4
		var h := 1.9 - 0.18 * i                                       # deep notes are tall crystals
		for q in [[Vector3.ZERO, 1.0, 0.0], [Vector3(0.24, -0.15, 0.1), 0.62, -0.28], [Vector3(-0.22, -0.18, 0.08), 0.55, 0.3]]:
			var c := _mesh(_cyl(0.2 * q[1] + 0.05, 0.15 * q[1], h * q[1], 6), m, crystal_pos(i) + Vector3(0, 0.6 + h * 0.5 * q[1], 0) + q[0] * Vector3(1, 0, 1))
			c.rotation.z = q[2]
			var tip := _mesh(_cyl(0.15 * q[1], 0.0, 0.32 * q[1], 6), m, Vector3(0, h * q[1] * 0.5 + 0.16 * q[1], 0), c)
			tip.name = "tip"
		var l := _lamp(crystal_pos(i) + Vector3(0, 1.6, 0.6), CCOL[i], 0.0, 5.0)
		_cry.append({"mat": m, "light": l})
		_item(crystal_pos(i), 1.75, ["The red crystal", "The orange crystal", "The green crystal", "The blue crystal", "The violet crystal"][i], func(): return [{"label": "Sing", "run": sing.bind(i)}])
	_item(SONG_AT + Vector3(0, 0, 2.6), 1.8, "The golden bell", func(): return [{"label": "Listen to the song", "run": hear}])
	song = {"round": 0, "mode": "done" if solved.song else "wait", "i": 0, "t": 0.0}
	_gate("song", -81.0, F, solved.song)


func _ring(i: int, vol := -3.0) -> void:
	_lit[i] = 1.0
	sfx("crystal", vol, pow(2.0, STEPS[i] / 12.0))


## the crystals play the song (as far as this round goes)
func hear() -> void:
	song.mode = "play"
	song.i = 0
	song.t = 0.5


func sing(i: int) -> void:
	if song.mode == "play":
		return
	_ring(i)
	if song.mode in ["done", "wait"]:
		return
	if i != int(TUNE[song.i]):
		song.i = 0
		song.mode = "again"
		song.t = 1.4
		if main.hud:
			main.hud.toast("Not quite. Listen once more...", 2.2)
		return
	song.i += 1
	if song.i < int(LENS[song.round]):
		return
	song.round += 1
	if song.round >= LENS.size():
		song.mode = "done"
		_solve("song", "The whole vault hums along. The stone moves.")
	else:
		song.mode = "again"
		song.t = 1.6
		if main.hud:
			main.hud.toast("Yes! And now a little more of it...", 2.2)


func _song(dt: float) -> void:
	if _cry.is_empty():
		return
	for i in 5:
		_lit[i] = maxf(0.0, _lit[i] - dt * 1.5)
		(_cry[i].mat as StandardMaterial3D).emission_energy_multiplier = 0.4 + 3.0 * _lit[i]
		(_cry[i].light as OmniLight3D).light_energy = 3.0 * _lit[i]
	match String(song.mode):
		"wait":
			if player.global_position.distance_to(at(SONG_AT)) < 6.0:
				hear()
				song.t = 1.6
		"again":
			song.t -= dt
			if song.t <= 0.0:
				hear()
		"play":
			song.t -= dt
			if song.t <= 0.0:
				if song.i >= int(LENS[song.round]):
					song.mode = "listen"
					song.i = 0
					if main.hud:
						main.hud.toast("Your turn: %d notes." % int(LENS[song.round]), 2.4)
				else:
					_ring(TUNE[song.i], -1.0)
					song.i += 1
					song.t = 0.72


# ------------------------------------------------------------------ 5. THE VAULT: the fifth shard
func _vault_room(ex: Dictionary) -> void:
	var k := VILLAKIT.new()
	_across(k, -81.0, 8.5, F, F + 9.0, F)
	_shell(k, -81.0, -97.0, 8.0, F, F + 9.0)
	k.shape("vlight", _cyl(2.6, 2.4, 0.25, 40), Transform3D(Basis(), PEDESTAL + Vector3(0, 0.12, 0)), false, true)
	k.shape("vlight", _cyl(0.55, 0.42, 1.1, 20), Transform3D(Basis(), PEDESTAL + Vector3(0, 0.75, 0)), false, true)
	for i in 5:                                                        # five niches, one for each place
		var z := -84.2 - i * 2.6
		for s in [-1.0, 1.0]:
			k.box("bronze", Vector3(minf(s * 8.0, s * 7.9), F + 1.3, z - 0.55), Vector3(maxf(s * 8.0, s * 7.9), F + 3.5, z + 0.55), false)
			for q in [[1.2, 1.3, -0.65, 0.65], [3.5, 3.6, -0.65, 0.65], [1.3, 3.5, -0.65, -0.55], [1.3, 3.5, 0.55, 0.65]]:
				k.box("vgold", Vector3(minf(s * 8.0, s * 7.82), F + q[0], z + q[2]), Vector3(maxf(s * 8.0, s * 7.82), F + q[1], z + q[3]), false)
			var gm := StandardMaterial3D.new()                         # its stone, in the colour it has on the crown
			gm.albedo_color = GoldCrown.GEMS[i]
			gm.emission_enabled = true
			gm.emission = GoldCrown.GEMS[i]
			gm.emission_energy_multiplier = 0.9
			var pr := _cyl(0.24, 0.0, 0.62, 4)
			_mesh(pr, gm, Vector3(s * 7.82, F + 2.72, z))
			_mesh(pr, gm, Vector3(s * 7.82, F + 2.1, z)).rotation.x = PI
	k.build(_part("Vault"), ex)
	_lamp(PEDESTAL + Vector3(0, 6.5, 0), Color(1.0, 0.8, 0.45), 2.6, 14.0)
	_lamp(PEDESTAL + Vector3(0, 1.8, 0), Color(1.0, 0.78, 0.35), 1.0, 5.0)
	_text("Five fell. Five came home.\nThe crown does not belong to the one who wears it.\nIt belongs to the ones it brings together.", Vector3(0, F + 5.6, -96.5), 0.0, 0.0066)
	var s5: Node3D = story._shard5
	if s5.get_parent():
		s5.get_parent().remove_child(s5)
	root.add_child(s5)
	s5.position = PEDESTAL + Vector3(0, 2.1, 0)
	s5.visible = story.goal() == "shard5"
	_item(PEDESTAL, 3.0, "The fifth shard", func(): return [{"label": "Take it", "run": story.reach.bind("shard5")}] if s5.visible else [])
	_item(Vector3(6.2, F, -83.5), 2.4, "The old stairs", func(): return [{"label": "Go up into the daylight", "run": leave}])
	var st := VILLAKIT.new()
	for i in 6:
		st.box("vlight", Vector3(6.0 + i * 0.33, F, -84.4), Vector3(8.0, F + 0.22 * (i + 1), -82.4))
	st.build(_part("Steps"), ex)
	_text("up", Vector3(7.8, F + 2.6, -83.4), -PI * 0.5, 0.006)
	_gate("chamber", -97.0, F, story.chapter >= 6)


# ------------------------------------------------------------------ 6. THE CROWN CHAMBER
func _chamber(ex: Dictionary) -> void:
	var k := VILLAKIT.new()
	_across(k, -97.0, 12.5, F, F + 14.0, F)
	k.box("vfloor", Vector3(-12, F - 0.5, -121.0), Vector3(12, F, -97.0))
	for s in [-1.0, 1.0]:
		k.box("vstone", Vector3(minf(s * 12.0, s * 12.5), F - 0.5, -121.0), Vector3(maxf(s * 12.0, s * 12.5), F + 14.0, -97.0))
	k.box("vstone", Vector3(-12, F, -121.5), Vector3(12, F + 14.0, -121.0))
	k.box("vstone", Vector3(-12, F + 14.0, -106.0), Vector3(12, F + 14.5, -97.0))      # the ceiling, open over the plinth
	k.box("vstone", Vector3(-12, F + 14.0, -121.0), Vector3(12, F + 14.5, -112.0))
	k.box("vstone", Vector3(-12, F + 14.0, -112.0), Vector3(-3, F + 14.5, -106.0))
	k.box("vstone", Vector3(3, F + 14.0, -112.0), Vector3(12, F + 14.5, -106.0))
	for r in [[3.4, 0.2], [2.5, 0.4], [1.6, 0.6]]:
		k.shape("vlight", _cyl(r[0], r[0] - 0.08, 0.2, 44), Transform3D(Basis(), PLINTH + Vector3(0, r[1] - 0.1, 0)), false, true)
	k.shape("vlight", _cyl(0.7, 0.55, 0.7, 24), Transform3D(Basis(), PLINTH + Vector3(0, 0.95, 0)), false, true)
	k.shape("vgold", _cyl(0.72, 0.72, 0.06, 24), Transform3D(Basis(), PLINTH + Vector3(0, 1.32, 0)))
	for i in 5:                                                        # five columns, a line of gold from each to the plinth
		var a := TAU * i / 5.0 + PI
		var c := PLINTH + Vector3(sin(a) * 8.4, 0, cos(a) * 8.4)
		k.shape("vlight", _cyl(0.85, 0.75, 0.5, 24), Transform3D(Basis(), c + Vector3(0, 0.25, 0)), false, true)
		k.shape("vlight", _cyl(0.55, 0.48, 9.0, 20), Transform3D(Basis(), c + Vector3(0, 5.0, 0)), false, true)
		k.shape("vgold", _cyl(0.55, 0.8, 0.5, 20), Transform3D(Basis(), c + Vector3(0, 9.7, 0)))
		k.shape("vlight", _cyl(0.85, 0.85, 4.1, 20), Transform3D(Basis(), c + Vector3(0, 12.0, 0)))
		var b := BoxMesh.new()
		b.size = Vector3(0.14, 0.03, 4.6)
		k.shape("glowgold", b, Transform3D(Basis(Vector3.UP, a), PLINTH + Vector3(sin(a) * 5.7, 0.015, cos(a) * 5.7)))
	k.build(_part("Chamber"), ex)
	_lamp(PLINTH + Vector3(0, 7.5, 0), Color(1.0, 0.82, 0.5), 3.0, 17.0)
	_lamp(PLINTH + Vector3(0, 2.6, 9.0), Color(1.0, 0.7, 0.4), 1.0, 9.0)
	var om := StandardMaterial3D.new()                                 # a shaft of light through the opening
	om.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	om.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	om.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	om.cull_mode = BaseMaterial3D.CULL_DISABLED
	om.albedo_color = Color(1.0, 0.85, 0.55, 0.06)
	oculus = _mesh(_cyl(2.6, 3.0, 14.0, 32), om, PLINTH + Vector3(0, 7.2, 0))
	_mesh(_cyl(4.4, 4.4, 0.1, 32), "glowgold", PLINTH + Vector3(0, 14.9, 0))
	keeper = Node3D.new()
	root.add_child(keeper)
	keeper.position = PLINTH + Vector3(-3.6, 0, 5.6)
	var ch := ChilozCharacter.new()
	keeper.add_child(ch)
	ch.setup("bunny-f-14", true)
	keeper.set_meta("char", ch)
	_item(PLINTH, 3.6, "The plinth of the crown", story.plinth_actions)
	_item(PLINTH + Vector3(-3.6, 0, 5.6), 2.2, "Mama Bwalya", func(): return [{"label": "Talk", "run": story.chamber_talk}])
	_item(Vector3(0, F, -98.6), 2.0, "The way out", func(): return [{"label": "Go up into the daylight", "run": leave}])
