extends Node3D
## KOPALA STADIUM FORECOURT (2026-12-22, Josaphat: "the road doesn't need to go round the stadium, just create a well designed
## entrance"). Stadium Avenue (master plan) runs past the north side; between it and the gates lies a paved square: a gateway
## arch on the avenue, a palm walk to the turnstiles, two big footballs on plinths, benches, and two rows of parking bays that
## the traffic uses. Built from the villa kit (villakit.gd), so it costs about a dozen draw calls.
## Local frame: origin = middle of the square on the ground, +Z = the avenue, -Z = the stadium.

const VillaKit := preload("res://scripts/world/villakit.gd")
const Plan := preload("res://scripts/world/worldplan.gd")

var main: Node
var kit: VillaKit
var bays: Array = []                       # {at: Vector3, yaw} world: where a car can park (traffic.gd)


func setup(m: Node, ball_mat: Material) -> void:
	main = m
	name = "StadiumForecourt"
	var f: Dictionary = Plan.data().forecourt
	global_position = Vector3(float(f.x), float(f.y), float(f.z))
	kit = VillaKit.new()
	var hx := float(f.hx)
	var hz := float(f.hz)
	kit.box("floor_tile", Vector3(-hx, -0.8, -hz), Vector3(hx, 0.1, hz - 5.6))
	kit.box("floor_tile", Vector3(-12, -0.8, hz - 5.6), Vector3(12, 0.1, hz + 0.6))
	kit.box("dark_concrete", Vector3(-3.2, 0.0, -hz), Vector3(3.2, 0.108, hz + 0.6), false)      # the walk to the turnstiles
	for s in [-1.0, 1.0]:
		var x0 := 12.0 if s > 0 else -hx
		kit.box("dark_concrete", Vector3(x0, -0.8, hz - 5.6), Vector3(x0 + hx - 12.0, 0.04, hz + 0.6))
		for k in 9:                                              # bay lines
			var x: float = s * (14.0 + k * 3.1)
			kit.box("white_plaster", Vector3(x - 0.06, 0.03, hz - 5.4), Vector3(x + 0.06, 0.05, hz - 0.3), false)
			if k < 8:
				bays.append({"at": to_global(Vector3(x + s * 1.55, 0.04, hz - 2.9)), "yaw": 0.0})
		for k in 5:                                              # palms along the walk
			kit.put("planter_palm", Vector3(s * 5.0, 0.1, -hz + 2.5 + k * 3.6), k * 71.0 + s * 20.0, Vector3.ONE * 1.7)
		for k in 3:                                              # benches and lights between the palms and the bays
			kit.put("bollard_light", Vector3(s * (9.0 + k * 9.0), 0.1, hz - 6.6))
			_bench(Vector3(s * (15.0 + k * 8.0), 0.1, -1.6))
			kit.put("planter_palm", Vector3(s * (19.0 + k * 8.0), 0.1, -1.6), k * 97.0, Vector3.ONE * 1.35)
		# the gateway: stone towers, an LED line up each, a deep beam across
		kit.put("column_stone", Vector3(s * 7.2, 0.1, hz - 1.2), 0, Vector3(1.6, 1.75, 3.2))
		kit.box("led_warm", Vector3(s * 7.2 - 0.06, 0.5, hz - 0.39), Vector3(s * 7.2 + 0.06, 5.9, hz - 0.36), false)
	kit.box("dark_concrete", Vector3(-9.0, 6.3, hz - 2.0), Vector3(9.0, 8.1, hz - 0.4))
	kit.box("led_warm", Vector3(-8.8, 6.22, hz - 1.9), Vector3(8.8, 6.3, hz - 0.5), false)
	kit.build(self)
	for p in [[hz - 0.38, 0.0], [hz - 2.02, PI]]:
		var l := Label3D.new()
		l.text = "KOPALA STADIUM"
		l.font_size = 160
		l.pixel_size = 0.0095
		l.outline_size = 0
		l.position = Vector3(0, 7.2, p[0])
		l.rotation.y = p[1]
		l.visibility_range_end = 260.0
		l.modulate = Color(1.0, 0.86, 0.45)
		add_child(l)
	for s in [-1.0, 1.0]:                                      # the footballs
		var b := MeshInstance3D.new()
		var sm := SphereMesh.new()
		sm.radius = 1.25
		sm.height = 2.5
		b.mesh = sm
		b.material_override = ball_mat
		b.position = Vector3(s * 10.0, 2.1, -hz + 5.0)
		b.rotation = Vector3(0.4, s, 0.2)
		add_child(b)
		var body := StaticBody3D.new()
		var cs := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = 1.3
		cy.height = 3.4
		cs.shape = cy
		body.add_child(cs)
		body.position = Vector3(s * 10.0, 1.7, -hz + 5.0)
		add_child(body)
		var pl := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 1.1
		cm.bottom_radius = 1.4
		cm.height = 0.9
		pl.mesh = cm
		var pm := StandardMaterial3D.new()
		pm.albedo_color = Color("3a3d42")
		pl.material_override = pm
		pl.position = Vector3(s * 10.0, 0.5, -hz + 5.0)
		add_child(pl)


func _bench(at: Vector3) -> void:
	kit.box("wood_ceiling", at + Vector3(-1.0, 0.42, -0.25), at + Vector3(1.0, 0.5, 0.25))
	for x in [-0.8, 0.8]:
		kit.box("black_metal", at + Vector3(x - 0.05, 0.0, -0.22), at + Vector3(x + 0.05, 0.42, 0.22))


func _process(_dt: float) -> void:
	kit.led.emission_energy_multiplier = 0.45 + float(main.night) * 1.0
