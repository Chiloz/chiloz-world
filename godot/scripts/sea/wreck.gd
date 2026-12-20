extends Node3D
## THE MWERU QUEEN (2026-12-20, roadmap #12 "the ocean needs hidden things: the lost ship, ..." and story chapter 2).
## An old trading ship that went down in the great storm, lying on her side on the sea floor out past the end of
## Samfya Pier, at the top of the drop-off (about 15 m down). Built from the pirate ship model, darkened, green with
## weed, half sunk into the sand, with coral rubble round her and a warm glow coming from her deck (on still nights
## you can see it from the pier). Two sharks patrol her (scripts/sea/sealife.gd). Swim round her, through the gap
## under her rail, stand on her tilted deck.
## Built only when you come within BUILD_R (like the sky isles), freed when you go far away.

const BUILD_R := 420.0
const SCALE := 11.0
const D_OUT := 92.0                    # metres out from the shoreline (deepwater.gd: ~ -15 m here)
const Z := -58.0

var main: Node
var built := false
var root: Node3D
var spot := Vector3.ZERO               # where she lies (the middle of her deck, roughly)
var deck_spot := Vector3.ZERO          # a point on her deck (the shard sits here)
var glow: OmniLight3D


func setup(m: Node) -> void:
	main = m
	name = "Wreck"
	var x: float = main.sea.sea_x(Z) + D_OUT
	var fy := -15.0
	if main.deep:
		var f: float = main.deep.floor_below(Vector3(x, 0, Z))
		if not is_nan(f):
			fy = f
	spot = Vector3(x, fy, Z)


func _process(_dt: float) -> void:
	var p: Vector3 = main.player.global_position
	var d := Vector2(p.x - spot.x, p.z - spot.z).length()
	if not built and d < BUILD_R:
		_build()
	elif built and d > BUILD_R + 80.0:
		root.queue_free()
		built = false
	if built and glow:
		var night: float = float(main.get("night")) if main.get("night") != null else 0.0
		glow.light_energy = 2.0 + night * 3.0 + sin(Time.get_ticks_msec() / 700.0) * 0.4


func _build() -> void:
	built = true
	root = Node3D.new()
	root.name = "MweruQueen"
	add_child(root)
	var model: Node3D = (load("res://world/sea/pirate_ship.glb") as PackedScene).instantiate()
	model.scale = Vector3.ONE * SCALE
	var hull := Node3D.new()
	hull.add_child(model)
	root.add_child(hull)
	hull.rotation = Vector3(0.12, 0.9, 0.42)               # heading, a little bow-down, lying on her side
	hull.global_position = spot + Vector3(0, 2.2, 0)       # keel in the sand
	# weed and rot: every material darker and greener, rougher
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m3 := mi as MeshInstance3D
		for si in m3.mesh.get_surface_count():
			var mat := m3.get_active_material(si)
			if mat is StandardMaterial3D:
				var d := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
				d.albedo_color = d.albedo_color * Color(0.42, 0.55, 0.45)
				d.roughness = 1.0
				d.metallic = 0.0
				m3.set_surface_override_material(si, d)
		m3.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# solid (you can stand on her and swim round her, not through her)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	hull.add_child(body)
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var faces: PackedVector3Array = (mi as MeshInstance3D).mesh.get_faces()
		var xf: Transform3D = Transform3D(Basis.from_scale(Vector3.ONE * SCALE)) * (mi as MeshInstance3D).transform
		for i in faces.size():
			faces[i] = xf * faces[i]
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		shape.backface_collision = true
		var cs := CollisionShape3D.new()
		cs.shape = shape
		body.add_child(cs)
	# coral rubble and sea arch round her
	var props := [["coral_rubble_bank", Vector3(9, 0, 6), 2.2], ["coral_rubble_bank", Vector3(-11, 0, -4), 1.6], ["sea_arch", Vector3(4, 0, -16), 1.4]]
	for pr in props:
		var ps := load("res://world/sea/%s.glb" % pr[0]) as PackedScene
		if ps:
			var inst: Node3D = ps.instantiate()
			inst.scale = Vector3.ONE * float(pr[2])
			root.add_child(inst)
			var at: Vector3 = spot + pr[1]
			if main.deep:
				var f: float = main.deep.floor_below(at)
				if not is_nan(f):
					at.y = f
			inst.global_position = at
	# where her deck is under the middle of the ship: the shard and the glow go there
	await get_tree().physics_frame
	await get_tree().physics_frame
	var q := PhysicsRayQueryParameters3D.create(spot + Vector3(0, 40, 0), spot + Vector3(0, -8, 0), 1)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	deck_spot = (hit.position as Vector3) + Vector3(0, 1.0, 0) if not hit.is_empty() else spot + Vector3(0, 4, 0)
	glow = OmniLight3D.new()
	glow.light_color = Color(1.0, 0.75, 0.35)
	glow.omni_range = 16.0
	glow.light_energy = 3.0
	root.add_child(glow)
	glow.global_position = deck_spot + Vector3(0, 1.5, 0)
	var sign := Label3D.new()
	sign.text = "MWERU QUEEN"
	sign.font_size = 64
	sign.pixel_size = 0.014
	sign.modulate = Color(0.75, 0.85, 0.7, 0.8)
	sign.visibility_range_end = 30.0
	hull.add_child(sign)
	sign.position = Vector3(0, 3.0, -20.0)
	# her guards
	if main.sea and main.sea.get("life") and main.sea.life:
		var groups: Array = main.sea.life.groups
		var has := false
		for g in groups:
			if g.get("wreck", false):
				has = true
		if not has:
			groups.append({"kind": "shark", "n": 2, "center": spot + Vector3(0, 6.0, 0), "radius": 20.0, "speed": 3.0, "near": 200.0, "wreck": true, "items": []})



## how much this place lights the water round it (water.gd): 1 near, 0 far
func lit_at(p: Vector3) -> float:
	if not built:
		return 0.0
	return 1.0 - smoothstep(30.0, 54.0, p.distance_to(spot))
