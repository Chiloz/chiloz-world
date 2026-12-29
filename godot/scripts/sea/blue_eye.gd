extends Node3D
## Far out on the open sea there is a round patch of light blue water with something dark in the middle. Nothing in the game explains it, and it
## must never be explained in update notes. Swim into the middle and dive: the way down (lostcity/scripts/gate.gd).
const AT := Vector2(1650.0, 150.0)
const R := 62.0
const SEEN := 900.0
var main: Node
var player: CharacterBody3D
var disc: MeshInstance3D
var beam: MeshInstance3D
var _told := 0
var gone := false


static func near(p: Vector3) -> bool:
	return Vector2(p.x - AT.x, p.z - AT.y).length() < 150.0


func setup(m: Node, p: CharacterBody3D) -> void:
	main = m
	player = p
	name = "BlueEye"
	position = Vector3(AT.x, -0.05, AT.y)
	var sh := Shader.new()
	sh.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
void fragment() {
	vec2 q = (UV - 0.5) * 2.0; float r = length(q), a = atan(q.y, q.x);
	float w = sin(a * 9.0 + TIME * 0.35 + r * 14.0) * 0.5 + 0.5;
	vec3 c = mix(vec3(0.10, 0.52, 0.86), vec3(0.42, 0.93, 1.0), smoothstep(0.30, 0.95, r) * (0.65 + 0.35 * w));
	c = mix(vec3(0.0, 0.03, 0.10), c, smoothstep(0.20, 0.36, r + 0.015 * sin(a * 7.0 - TIME * 0.6)));
	c += vec3(0.2, 0.7, 0.9) * smoothstep(0.03, 0.0, abs(r - 0.36 - 0.02 * sin(TIME * 0.8))) * 0.6;
	ALBEDO = c; ALPHA = smoothstep(1.0, 0.72, r) * 0.86;
}"""
	var mat := ShaderMaterial.new()
	mat.shader = sh
	mat.render_priority = 5
	var pm := PlaneMesh.new()
	pm.size = Vector2.ONE * R * 2.0
	pm.material = mat
	disc = MeshInstance3D.new()
	disc.mesh = pm
	disc.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	disc.visibility_range_end = SEEN
	add_child(disc)
	# the light under it, for a diver
	var bs := Shader.new()
	bs.code = """shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, shadows_disabled, blend_add, fog_disabled;
void fragment() { float e = pow(abs(dot(normalize(NORMAL), VIEW)), 1.6); ALBEDO = vec3(0.16, 0.62, 0.95); ALPHA = e * (1.0 - UV.y * 1.7) * (0.22 + 0.05 * sin(TIME * 0.9)); }"""
	var bm := ShaderMaterial.new()
	bm.shader = bs
	var cy := CylinderMesh.new()
	cy.top_radius = 14.0
	cy.bottom_radius = 26.0
	cy.height = 60.0
	cy.cap_top = false
	cy.cap_bottom = false
	cy.material = bm
	beam = MeshInstance3D.new()
	beam.mesh = cy
	beam.position.y = -31.0
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(beam)
	if get_tree().root.has_meta("from_eye"):        # you have just come up out of it
		get_tree().root.remove_meta("from_eye")
		_come_up.call_deferred()


## Up again: you surface in the eye, your ship is where ships wait (the pier), so you are put ashore on the pier after a look round
func _come_up() -> void:
	if main.spots.has("pier"):
		main.go("pier")
	main.hud.toast("You wake up on the pier, soaking wet. Nobody will believe you.", 6.0)


func dive() -> void:
	if gone:
		return
	gone = true
	if main.sea:
		main.sea.leave_helm()
	load("res://lostcity/scripts/gate.gd").down(get_tree())


func _physics_process(_dt: float) -> void:
	if gone or main == null:
		return
	var p := player.global_position
	var d := Vector2(p.x - AT.x, p.z - AT.y).length()
	beam.visible = main.water != null and main.water.underwater
	if d > 420.0:
		if d > 700.0:
			_told = 0
		return
	if _told == 0:
		_told = 1
		main.hud.toast("The sea is the wrong colour here.", 5.0)
	elif _told == 1 and d < R + 20.0:
		_told = 2
		main.hud.toast("It looks like an eye. It is looking at you. Jump in the middle.", 6.0)
	if d < 24.0 and p.y < -5.0:
		dive()
