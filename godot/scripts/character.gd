class_name ChilozCharacter
extends Node3D
## One Chiloz World character (Penguin, Bunny or one of the 60 residents), baked from the web game.
## Animates the named parts with the same rhythm as the web version (characters.js / bodies.js):
## breathing, head sway, blinking, ear and arm wiggles when idle; waddle (penguins) or hop (bunnies)
## when walking, leaning into a run, and a wave.

static var _roster := {}

var id := "penguin"
var info := {}
var species := "penguin"
var height := 1.4
var bunny := false

var _parts := {}
var _rest := {}
var _gait := 0.0
var _m := 0.0
var _lean := 0.0
var _t := 0.0
var _ph := 0.0
var _wave := 0.0
var _model: Node3D
var _foot := 0                     # G11: which foot landed last (footsteps follow the walk animation)
var airborne_now := false

## G11: a foot touches the ground (sound.gd plays a footstep for the surface under it). power ~0.6 walk .. 1.2 run
signal stepped(power: float)


static func roster() -> Dictionary:
	if _roster.is_empty():
		var f := FileAccess.open("res://characters/roster.json", FileAccess.READ)
		if f:
			for r in JSON.parse_string(f.get_as_text()):
				_roster[r.id] = r
	return _roster


## near_only = the player (always full detail); residents switch to the merged FAR model beyond rig_range.
func setup(char_id: String, near_only := false, rig_range := 26.0, far_range := 110.0) -> void:
	var r := roster()
	id = char_id if r.has(char_id) else "penguin"
	info = r.get(id, {})
	species = info.get("species", "penguin")
	bunny = species == "bunny"
	height = float(info.get("height", 1.4))
	_ph = randf() * 6.0
	if _model:
		_model.queue_free()
	var scn: PackedScene = load("res://characters/%s.glb" % id)
	_model = scn.instantiate()
	_model.rotation.y = PI          # web characters face +Z, Godot's forward is -Z
	add_child(_model)
	_parts.clear()
	_rest.clear()
	for n in ["BODY", "HEAD", "ARM_L", "ARM_R", "FOOT_L", "FOOT_R", "EAR_L", "EAR_R", "EYE_L", "EYE_R"]:
		var p := _model.find_child(n, true, false) as Node3D
		if p:
			_parts[n] = p
			_rest[n] = p.transform
	for g in _model.find_children("rig", "MeshInstance3D", true, false):
		var mi := g as MeshInstance3D
		mi.visibility_range_end = 0.0 if near_only else rig_range
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	var far := _model.find_child("FAR", false, false) as MeshInstance3D
	if far:
		if near_only:
			far.visible = false
		else:
			far.visibility_range_begin = rig_range
			far.visibility_range_end = far_range
			far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func wave(seconds := 2.0) -> void:
	_wave = seconds


## N5 (2026-12-20): body language for the social life (scripts/life/social.gd): "hug", "kiss", "argue", "punch",
## "cheer", "drink", "hit" (staggering from a punch), "" = stop.
var gest := ""
var _gest_t := 0.0
func gesture(kind: String, seconds := 2.0) -> void:
	gest = kind
	_gest_t = seconds


## speed in m/s on the ground, run true when sprinting, airborne when jumping/falling.
func animate(dt: float, speed: float, run := false, airborne := false) -> void:
	_t += dt
	var tt := _t + _ph
	var goal := clampf(speed / 2.4, 0.0, 1.3)
	if airborne:
		goal = 0.3
	_m += (goal - _m) * minf(1.0, dt * 9.0)
	_lean += ((1.0 if run else 0.0) * _m - _lean) * minf(1.0, dt * 6.0)
	_gait += dt * speed * (3.0 if bunny else 3.5) / maxf(0.7, height / (1.9 if bunny else 1.4))
	var w := _gait
	var m := _m
	# a foot lands when its lift (cos) crosses to the ground: every half turn of the gait
	var f := floori((w - PI * 0.5) / PI)
	if f != _foot:
		_foot = f
		if m > 0.25 and not airborne:
			stepped.emit(clampf(0.55 + _lean * 0.6 + speed * 0.04, 0.4, 1.3))
	# body: breathe, waddle or hop, lean into a run
	var body_rot := Vector3.ZERO
	var body_pos := Vector3.ZERO
	if bunny:
		body_pos.y = absf(sin(w * 0.5)) * 0.11 * m
		body_rot.x = 0.07 * m + 0.14 * _lean
	else:
		body_rot.z = sin(w * 0.5) * 0.14 * m
		body_pos.y = absf(sin(w * 0.5)) * 0.035 * m
		body_rot.x = 0.06 * m + 0.2 * _lean
	_pose("BODY", body_rot, body_pos, Vector3(1.0, 1.0 + sin(tt * 2.0) * 0.012, 1.0))
	_pose("HEAD", Vector3(0.0, sin(tt * 0.7) * 0.12 * (1.0 - m * 0.7), sin(tt * 0.9) * 0.03))
	# blink
	var blink := 0.1 if fmod(tt, 4.2) > 4.08 else 1.0
	_pose("EYE_L", Vector3.ZERO, Vector3.ZERO, Vector3(1.0, blink, 1.0))
	_pose("EYE_R", Vector3.ZERO, Vector3.ZERO, Vector3(1.0, blink, 1.0))
	# legs and arms
	for i in 2:
		var side := "L" if i == 0 else "R"
		var sw := sin(w + i * PI)
		_pose("FOOT_" + side, Vector3.ZERO, Vector3(0.0, maxf(0.0, cos(w + i * PI)) * 0.09 * m, sw * (0.17 if bunny else 0.11) * m))
		var az := (1.0 if i == 0 else -1.0) * sin(tt * 1.6) * 0.05 * (1.0 - m)
		if not bunny:
			az += (-1.0 if i == 0 else 1.0) * (0.35 * m * (0.5 + 0.5 * sin(w * 2.0 + i)) + 0.25 * _lean) * 0.5
		_pose("ARM_" + side, Vector3(-sw * (0.75 if bunny else 0.4) * m, 0.0, az))
	if _wave > 0.0:
		_wave -= dt
		_pose("ARM_R", Vector3(0.0, 0.0, 2.25 + sin(tt * 9.0) * 0.3))
	if _gest_t > 0.0:
		_gest_t -= dt
		match gest:
			"hug":
				_pose("ARM_L", Vector3(-1.35, 0.0, -0.35))
				_pose("ARM_R", Vector3(-1.35, 0.0, 0.35))
				_pose("BODY", Vector3(0.12, 0.0, 0.0))
			"kiss":
				_pose("BODY", Vector3(0.22 + sin(tt * 3.0) * 0.02, 0.0, 0.0))
				_pose("HEAD", Vector3(0.18, 0.0, 0.12))
				_pose("ARM_L", Vector3(-0.9, 0.0, -0.2))
				_pose("ARM_R", Vector3(-0.9, 0.0, 0.2))
			"argue":
				_pose("ARM_L", Vector3(-0.6 - absf(sin(tt * 7.0)) * 0.9, 0.0, -0.5))
				_pose("ARM_R", Vector3(-0.4 - absf(sin(tt * 7.0 + 1.3)) * 1.1, 0.0, 0.5))
				_pose("HEAD", Vector3(0.1 + sin(tt * 8.0) * 0.08, 0.0, 0.0))
			"punch":
				var k := fmod(tt * 2.6, 2.0)
				_pose("ARM_L", Vector3(-1.55 if k < 0.5 else -0.4, 0.0, -0.15))
				_pose("ARM_R", Vector3(-1.55 if k > 1.0 and k < 1.5 else -0.4, 0.0, 0.15))
				_pose("BODY", Vector3(0.15, sin(tt * 5.2) * 0.25, 0.0))
			"hit":
				_pose("BODY", Vector3(-0.3, 0.0, sin(tt * 14.0) * 0.12))
				_pose("HEAD", Vector3(-0.25, 0.0, 0.0))
			"cheer":
				_pose("ARM_L", Vector3(0.0, 0.0, -2.5 - sin(tt * 10.0) * 0.2))
				_pose("ARM_R", Vector3(0.0, 0.0, 2.5 + sin(tt * 10.0) * 0.2))
				_pose("BODY", Vector3.ZERO, Vector3(0.0, absf(sin(tt * 7.0)) * 0.12, 0.0))
			"sit":
				_pose("FOOT_L", Vector3.ZERO, Vector3(0.0, 0.06, 0.34))
				_pose("FOOT_R", Vector3.ZERO, Vector3(0.0, 0.06, 0.34))
				_pose("ARM_L", Vector3(-0.35, 0.0, -0.1))
				_pose("ARM_R", Vector3(-0.35, 0.0, 0.1))
			"helm":
				_pose("ARM_L", Vector3(-1.25 + sin(tt * 0.8) * 0.12, 0.0, -0.22))
				_pose("ARM_R", Vector3(-1.25 - sin(tt * 0.8) * 0.12, 0.0, 0.22))
			"drink":
				_pose("ARM_R", Vector3(-1.9 if fmod(tt, 3.0) < 1.2 else -0.8, 0.0, 0.45))
				_pose("HEAD", Vector3(-0.15 if fmod(tt, 3.0) < 1.2 else 0.0, 0.0, 0.0))
	# ears (bunnies)
	if bunny:
		var ex := -(0.2 * m + 0.35 * _lean) - absf(sin(w * 0.5)) * 0.15 * m
		_pose("EAR_L", Vector3(ex + sin(tt * 1.1) * 0.04, 0.0, sin(tt * 1.7) * 0.05 + sin(w) * 0.07 * m))
		_pose("EAR_R", Vector3(ex, 0.0, -sin(tt * 1.7 + 1.0) * 0.05 - sin(w) * 0.07 * m))


func _pose(n: String, rot: Vector3, pos := Vector3.ZERO, scl := Vector3.ONE) -> void:
	if not _parts.has(n):
		return
	var r: Transform3D = _rest[n]
	var b := r.basis * Basis.from_euler(rot, EULER_ORDER_XYZ)
	b = b.scaled_local(scl) if scl != Vector3.ONE else b
	(_parts[n] as Node3D).transform = Transform3D(b, r.origin + pos)
