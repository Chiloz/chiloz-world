extends Node3D
## One JOKACHI TOWER worker: a skinned model from tools/staff (Airie's sheets) and the nerves that move it (2026-12-24).
## Nothing here is a recorded clip. Every frame the pose is worked out from what the body is doing and feeling:
##   gait       walkers step (thigh, shin, foot, hips, shoulders), hoppers hop with squash and stretch, floaters LEVITATE
##              (Glitchi swims with his tentacles, Chungu and Tabomo beat their wings)
##   balance    the body leans into a start and back out of a stop; a push makes it stagger and find its feet again
##   look       eyes jump first, the head follows, the body turns last (the brain does that part)
##   loose bits ears, tails, feelers, hair, tentacles, scarf, clapper... hang on springs and lag behind
##   reflexes   blink, startle (jump, arms up, wide eyes), flinch, breathing, talking mouth, brows that show the mood
##   acts       wave, type, lift, drum, cook, bow, dance... as aims for the arms, so they fit every body shape
## The model faces +Z, the game's forward is -Z: this node is turned round in setup().

const DIR := "res://characters/staff/"
const HOP := ["tabbo", "bugzi", "dubbu", "smudja"]
const FLOAT := ["glitchi", "chungu", "tabomo"]
const TWO_HANDS := ["bwalli", "smoovi", "steemo", "tabomo"]                     # a tray or a book in both hands
const ONE_PIECE := ["bosso", "kwachi", "mwela", "bwalli", "chungu", "glitchi", "smoovi"]   # the face is on the body
const UPRIGHT := ["ear", "ant", "hai", "cro", "pet", "sta", "flo", "cap", "fin", "rib", "nec"]
const LOOSE := ["ear", "ant", "hai", "cro", "pet", "sta", "flo", "fin", "rib", "nec", "tai", "ten", "mos", "sca", "cla", "wat", "whi", "bow"]

static var info := {}
static var _ready_mats := {}

var id := ""
var height := 1.0
var hop := false
var fly := false
var hold := false
var both := false
var one := false
var skel: Skeleton3D
var bi := {}                        # bone name -> index
var rest_rot := {}
var tip := {}                       # side -> where the hand is from the shoulder, at rest
var loose: Array = []               # [index, up?, stiffness, ax, az, vax, vaz, phase, amount]
var lids := {}
var size := 1.0

var speed := 0.0                    # what the brain asks for: m/s along -Z of the owner
var look = null                     # Vector3 in the world, or null
var mood := "neutral"               # neutral happy angry sad scared sleepy love
var act := ""                       # a pose, see _act()
var act_t := 0.0
var act_len := 0.0
var talking := 0.0
var point_at = null                 # Vector3 for the act "point"
var frames := 0                     # tests

var _t := 0.0
var _ph := 0.0
var _gait := 0.0
var _m := 0.0                       # 0 standing .. 1 walking
var _run := 0.0
var _lean := Vector3.ZERO           # balance spring: x forward/back, z sideways, y = crouch
var _lean_v := Vector3.ZERO
var _was := Vector3.ZERO
var _vel := Vector3.ZERO
var _yaw_was := 0.0
var _yaw_v := 0.0
var _hy := 0.0
var _hp := 0.0
var _ey := Vector2.ZERO
var _sacc := Vector2.ZERO
var _sacc_t := 0.0
var _blink := 0.0
var _next_blink := 1.0
var _startle := 0.0
var _aim := {"L": Vector3.DOWN, "R": Vector3.DOWN}
var _aw := {"L": 0.0, "R": 0.0}
var _wag := {"L": 0.0, "R": 0.0}
var _hover := 0.0
var _q := {}                        # bone -> euler for this frame
var _set := false


func setup(who: String, seed_ := 0, scale_ := 1.0) -> void:
	if info.is_empty():
		info = JSON.parse_string(FileAccess.get_file_as_string(DIR + "staff_models.json"))
	id = who
	name = "Body"
	size = scale_
	height = float(info[who].height) * scale_
	hop = who in HOP
	fly = who in FLOAT
	both = who in TWO_HANDS
	one = who in ONE_PIECE
	_ph = float(seed_ % 97) * 0.37
	_t = _ph
	var m: Node3D = (load(DIR + who + ".glb") as PackedScene).instantiate()
	m.rotation.y = PI
	m.scale = Vector3.ONE * scale_
	add_child(m)
	skel = m.find_children("*", "Skeleton3D", true, false)[0]
	for i in skel.get_bone_count():
		var n := skel.get_bone_name(i)
		bi[n] = i
		rest_rot[n] = skel.get_bone_rest(i).basis.get_rotation_quaternion()
	hold = bi.has("prop") and _under("prop", "hand_R")
	for s in ["L", "R"]:
		if bi.has("arm_" + s):
			tip[s] = (skel.get_bone_global_rest(bi["hand_" + s]).origin - skel.get_bone_global_rest(bi["arm_" + s]).origin).normalized()
			_aim[s] = tip[s]
	lids = info[who].get("lids", {})
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_ + 7
	for n in bi:
		if String(n).substr(0, 3) in LOOSE and n != "bowl":
			var up: bool = String(n).substr(0, 3) in UPRIGHT
			var soft: float = {"ten": 0.35, "tai": 0.55, "ant": 0.5, "sca": 0.4, "mos": 0.35, "hai": 0.8, "pet": 1.8, "cro": 1.2, "nec": 1.6, "cla": 0.5, "fin": 1.4}.get(String(n).substr(0, 3), 0.8)
			loose.append([bi[n], up, 95.0 * soft + 14.0, 0.0, 0.0, 0.0, 0.0, rng.randf() * TAU, {"pet": 0.012, "cro": 0.02, "nec": 0.03, "ten": 0.16, "tai": 0.10}.get(String(n).substr(0, 3), 0.05), n])
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		mi.extra_cull_margin = 0.6
		mi.visibility_range_end = 60.0
		if not _ready_mats.has(who):
			_ready_mats[who] = true                       # the model's materials are shared: once is enough
			for k in mi.mesh.get_surface_count():
				_finish(mi.mesh.surface_get_material(k))
	_next_blink = 1.0 + rng.randf() * 3.0
	_was = global_position if is_inside_tree() else Vector3.ZERO


static func _finish(m: Material) -> void:
	var s := m as StandardMaterial3D
	if s == null:
		return
	if s.albedo_texture == null:
		s.vertex_color_use_as_albedo = true
		s.vertex_color_is_srgb = true
	match s.resource_name:
		"glow":
			s.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		"skin", "cloth":
			s.rim_enabled = true                             # soft light round the edge, like the vinyl on the sheets
			s.rim = 0.35 if s.resource_name == "cloth" else 0.22
			s.rim_tint = 0.7
		"glass":
			s.cull_mode = BaseMaterial3D.CULL_BACK


func _under(b: String, top: String) -> bool:
	var i: int = bi.get(b, -1)
	while i >= 0:
		if i == bi.get(top, -2):
			return true
		i = skel.get_bone_parent(i)
	return false


# ------------------------------------------------------------------ what the brain can ask for
func play(what: String, secs := 2.0) -> void:
	act = what
	act_t = 0.0
	act_len = secs


func stop() -> void:
	act = ""


func talk(secs: float) -> void:
	talking = maxf(talking, secs)


## A fright. from = where it came from (world), power 0..1.
func startle(from: Vector3, power := 1.0) -> void:
	if _startle > 0.25:
		return
	_startle = 0.55 + 0.35 * power
	push(global_position - from, 2.2 * power)


## A shove: the body tips over and the balance spring brings it back.
func push(dir: Vector3, power := 1.5) -> void:
	var l := global_transform.basis.inverse() * dir
	l.y = 0.0
	l = l.normalized()
	_lean_v += Vector3(-l.z, -0.7, -l.x) * power


func head_pos() -> Vector3:
	return global_position + Vector3.UP * (height * 0.72 + _hover)


# ------------------------------------------------------------------ the pose
func _r(b: String, e: Vector3) -> void:
	_q[b] = (_q[b] + e) if _q.has(b) else e


func tick(dt: float) -> void:
	if skel == null or dt <= 0.0:
		return
	frames += 1
	dt = minf(dt, 0.1)
	_t += dt
	_q.clear()
	var root_y := 0.0
	var squash := 1.0
	# --- what the world does to us
	var gp := global_position
	var yaw := global_rotation.y
	if not _set:
		_was = gp
		_yaw_was = yaw
		_set = true
	var v := (gp - _was) / dt
	_was = gp
	if v.length() > 9.0:
		v = Vector3.ZERO                                  # teleported, not moved
	var nv := _vel.lerp(v, 1.0 - exp(-12.0 * dt))
	var acc := global_transform.basis.inverse() * ((nv - _vel) / dt)          # -Z is forward
	_vel = nv
	acc = acc.limit_length(14.0)
	var yv := wrapf(yaw - _yaw_was, -PI, PI) / dt
	_yaw_was = yaw
	_yaw_v = lerpf(_yaw_v, clampf(yv, -9.0, 9.0), 1.0 - exp(-14.0 * dt))
	var sp := Vector2(_vel.x, _vel.z).length()
	_m = lerpf(_m, clampf(sp / 0.75, 0.0, 1.0), 1.0 - exp(-9.0 * dt))
	_run = lerpf(_run, clampf((sp - 1.6) / 1.4, 0.0, 1.0), 1.0 - exp(-6.0 * dt))
	# --- balance: a spring for the whole body
	var want := Vector3(-acc.z * 0.022 + _run * 0.12, 0.0, -acc.x * 0.02 + _yaw_v * -0.02 * _m)
	_lean_v += ((want - _lean) * 95.0 - _lean_v * 9.5) * dt
	_lean += _lean_v * dt
	_lean = Vector3(clampf(_lean.x, -0.55, 0.55), clampf(_lean.y, -0.3, 0.3), clampf(_lean.z, -0.5, 0.5))
	_r("hips", Vector3(_lean.x * 0.55, 0.0, _lean.z * 0.55))
	_r("spine", Vector3(_lean.x * 0.45, 0.0, _lean.z * 0.45))
	_r("head", Vector3(-_lean.x * 0.6, 0.0, -_lean.z * 0.7))                 # the head tries to stay level
	var stagger := clampf(absf(_lean.x) + absf(_lean.z) - 0.16, 0.0, 0.4) * 2.5
	squash += _lean.y * 0.25
	# --- breathing and small shifts of weight
	var br := sin(_t * (2.1 if mood != "scared" else 6.0) + _ph)
	squash += br * 0.008
	_r("spine", Vector3(br * 0.012, 0, sin(_t * 0.43 + _ph) * 0.02 * (1.0 - _m)))
	_r("hips", Vector3(0, sin(_t * 0.31 + _ph * 2.0) * 0.03 * (1.0 - _m), sin(_t * 0.47 + _ph) * 0.02 * (1.0 - _m)))
	# --- getting about
	if fly:
		root_y = _fly(dt, sp)
	elif hop:
		root_y = _hop(dt, sp)
		squash += _sq
	else:
		root_y = _walk(dt, sp)
	# --- reflex
	if _startle > 0.0:
		_startle -= dt
		var k := clampf(_startle / 0.6, 0.0, 1.0)
		var up := sin(clampf((0.9 - _startle) / 0.45, 0.0, 1.0) * PI)
		root_y += up * 0.16 * height
		squash += up * 0.10 - (0.06 if k > 0.9 else 0.0)
		if both:                                              # whatever happens, the tray stays level
			_r("arm_L", Vector3(-0.25 * k, 0, 0))
			_r("arm_R", Vector3(-0.25 * k, 0, 0))
		else:
			_arm("L", Vector3(0.8, 0.75, 0.15), 16.0, k)
			_arm("R", Vector3(-0.8, 0.75, 0.15), 16.0, k * (0.45 if hold else 1.0))
		_r("head", Vector3(-0.18 * k, 0, 0))
	elif stagger > 0.05 and not both:                     # arms out to catch the balance
		_arm("L", Vector3(0.95, 0.15 + sin(_t * 21.0) * 0.4, 0.1), 14.0, stagger)
		if not hold:
			_arm("R", Vector3(-0.95, 0.15 - sin(_t * 21.0) * 0.4, 0.1), 14.0, stagger)
	elif act != "":
		act_t += dt
		if act_len > 0.0 and act_t > act_len:
			act = ""
		else:
			_act(dt)
	else:
		_arm("L", tip.get("L", Vector3.DOWN), 7.0, 0.0)
		_arm("R", tip.get("R", Vector3.DOWN), 7.0, 0.0)
	root_y += _act_y
	_act_y = 0.0
	_arms()
	_face(dt)
	_springs(dt, acc)
	_special()
	# --- write it down
	for b in _q:
		if bi.has(b):
			var e: Vector3 = _q[b]
			skel.set_bone_pose_rotation(bi[b], (rest_rot[b] as Quaternion) * Quaternion.from_euler(e))
	for s in ["L", "R"]:
		if tip.has(s) and _aq.has(s):
			skel.set_bone_pose_rotation(bi["arm_" + s], _aq[s] * Quaternion.from_euler(_q.get("arm_" + s, Vector3.ZERO)))
	skel.set_bone_pose_position(bi.root, Vector3(0, root_y / size, 0))
	squash = clampf(squash, 0.72, 1.25)
	skel.set_bone_pose_scale(bi.hips, Vector3(1.0 / sqrt(squash), squash, 1.0 / sqrt(squash)))


func _walk(dt: float, sp: float) -> float:
	var stride := height * lerpf(0.62, 0.95, _run)
	_gait += dt * sp / stride * TAU
	var y := 0.0
	for i in 2:
		var s: String = ["L", "R"][i]
		var w := _gait + i * PI
		var sw := sin(w)
		var lift := maxf(0.0, cos(w))
		var a := lerpf(0.5, 0.8, _run) * _m
		_r("leg_" + s, Vector3(-sw * a - lift * 0.35 * _m, 0, 0))
		_r("shin_" + s, Vector3(lift * 0.75 * _m, 0, 0))
		_r("foot_" + s, Vector3(sw * a * 0.8 - lift * 0.3 * _m + maxf(0.0, -sw) * 0.35 * _m, 0, 0))
		if act == "" or _aw[s] < 0.5:
			var free := 0.25 if (both or (hold and s == "R")) else 1.0
			_r("arm_" + s, Vector3(sw * (0.5 + 0.4 * _run) * _m * free, 0, (1.0 if s == "L" else -1.0) * (0.05 + 0.02 * sin(_t * 1.6 + _ph))))
			_r("fore_" + s, Vector3(-(0.15 + 0.35 * _run) * _m * free, 0, 0))
	y = absf(sin(_gait)) * 0.03 * height * _m
	_r("hips", Vector3(0, sin(_gait) * 0.10 * _m, sin(_gait) * 0.075 * _m))          # a real waddle: weight over the standing leg
	_r("spine", Vector3(0.05 * _m, -sin(_gait) * 0.16 * _m, -sin(_gait) * 0.05 * _m))
	_r("head", Vector3(0, sin(_gait) * 0.06 * _m, -sin(_gait) * 0.03 * _m))
	return y


var _sq := 0.0
func _hop(dt: float, sp: float) -> float:
	var len_ := height * lerpf(0.55, 0.9, _run)
	_gait = fmod(_gait + dt * maxf(sp / len_, 0.0), 1.0) if _m > 0.08 else 0.0
	var p := _gait
	var air := clampf((p - 0.22) / 0.62, 0.0, 1.0)                 # crouch, fly, land
	var h := sin(air * PI)
	var crouch := (1.0 - smoothstep(0.0, 0.22, p)) + smoothstep(0.84, 1.0, p)
	_sq = (h * 0.10 - crouch * 0.13 * sin(clampf(crouch, 0, 1) * PI * 0.5)) * _m
	for s in ["L", "R"]:
		var x := 1.0 if s == "L" else -1.0
		_r("leg_" + s, Vector3((-0.55 * cos(air * PI) - 0.15) * h * _m * 1.2, 0, 0))
		_r("shin_" + s, Vector3(0.8 * h * _m, 0, 0))
		_r("foot_" + s, Vector3((0.5 - air) * h * 1.2 * _m, 0, 0))
		var free := 0.3 if (hold and s == "R") else 1.0
		_r("arm_" + s, Vector3(0.35 * h * _m * free, 0, x * (0.05 + h * 0.75 * _m) * free))
	_r("spine", Vector3((0.13 - 0.2 * air) * _m, 0, 0))
	_r("head", Vector3((-0.1 + 0.16 * air) * _m, 0, 0))
	return h * (0.13 + 0.07 * _run) * height * _m


## No legs: they never touch the floor. The height breathes, moving tilts them, and what they have instead of legs works.
func _fly(dt: float, sp: float) -> float:
	var base: float = {"glitchi": 0.30, "chungu": 0.42, "tabomo": 0.45}[id]
	_gait += dt * (1.0 + sp * 1.3)
	var y := base + sin(_t * 1.35 + _ph) * 0.055 + sin(_t * 0.57 + _ph * 2.0) * 0.035
	_r("hips", Vector3(0.16 * _m + 0.12 * _run, 0, sin(_t * 0.9 + _ph) * 0.045))
	if id == "glitchi":                                  # a jellyfish: squeeze, glide, squeeze
		var pulse := pow(0.5 + 0.5 * sin(_gait * 2.6), 3.0)
		y += pulse * 0.04
		for i in 5:
			for j in 3:
				var w := sin(_gait * 2.6 - j * 0.85 + i * 0.6)
				var a := i * TAU / 5.0
				var r := 0.10 + 0.05 * j + pulse * 0.10
				_r("ten%d_%d" % [i, j], Vector3(cos(a) * w * r + 0.22 * _m, 0, sin(a) * w * r))
	else:
		var fast := id == "tabomo"
		var f := sin(_t * (34.0 if fast else 9.5) + _ph)
		var g := sin(_t * (34.0 if fast else 9.5) + _ph - 0.9)
		y += f * (0.004 if fast else -0.022)
		for s in ["L", "R"]:
			var x := 1.0 if s == "L" else -1.0
			if fast:
				_r("wing1_" + s, Vector3(0, x * (0.25 + f * 0.42), x * 0.08 * g))
				_r("wing1b_" + s, Vector3(0, x * g * 0.16, 0))
				_r("wing2_" + s, Vector3(0, x * (0.2 - f * 0.34), 0))
				_r("wing2b_" + s, Vector3(0, x * -g * 0.12, 0))
			else:
				_r("wing1_" + s, Vector3(0, x * 0.12, x * (0.08 + f * 0.55)))
				_r("wing2_" + s, Vector3(0, 0, x * (g * 0.5 - 0.1)))
	for s in ["L", "R"]:
		_r("arm_" + s, Vector3(0, 0, (1.0 if s == "L" else -1.0) * 0.05 * sin(_t * 1.3)))
	_hover = y
	return y


# ------------------------------------------------------------------ arms
var _aq := {}
func _arm(s: String, dir: Vector3, quick := 9.0, weight := 1.0) -> void:
	if not tip.has(s):
		return
	var k := 1.0 - exp(-quick * get_process_delta_time())
	_aw[s] = lerpf(_aw[s], clampf(weight, 0.0, 1.0), k)
	if weight > 0.01:
		_aim[s] = ((_aim[s] as Vector3).lerp(dir.normalized(), k)).normalized()


func _arms() -> void:
	for s in ["L", "R"]:
		if tip.has(s):
			var q := Quaternion.IDENTITY
			if _aw[s] > 0.01 and (tip[s] as Vector3).dot(_aim[s]) > -0.995:
				q = Quaternion.IDENTITY.slerp(Quaternion(tip[s], _aim[s]), _aw[s])
			_aq[s] = q


var _act_y := 0.0
## x > 0 is the worker's left, z > 0 in front of them
func _act(_dt: float) -> void:
	var t := act_t
	var one_r := both                                       # hands full: only small moves
	match act:
		"wave":
			if both:
				_r("spine", Vector3(0.22 * sin(minf(t * 3.0, PI)), 0, 0))
				_r("head", Vector3(0, 0, sin(t * 5.0) * 0.15))
			else:
				_arm("L", Vector3(0.62, 0.95, 0.25), 11.0)
				_r("fore_L", Vector3(0, 0, sin(t * 10.0) * 0.45))
				_r("hand_L", Vector3(0, 0, sin(t * 10.0 - 0.7) * 0.35))
				_r("head", Vector3(0, 0, sin(t * 5.0) * 0.07))
		"type":                                             # ten quick fingers, eyes on the screen
			for s in ["L", "R"]:
				var x := 1.0 if s == "L" else -1.0
				if s == "R" and hold:
					continue
				_arm(s, Vector3(0.25 * x, -0.25 + 0.07 * sin(t * 17.0 + x * 2.0), 0.9), 9.0)
				_r("hand_" + s, Vector3(0.25 * sin(t * 23.0 + x), 0, 0))
			_r("spine", Vector3(0.10, 0, 0))
			_r("head", Vector3(0.08 + 0.03 * sin(t * 3.0), 0.12 * signf(sin(t * 0.9)) * absf(sin(t * 0.45)), 0))
		"lift":                                             # one real repetition every 1.6 s
			var k := 0.5 - 0.5 * cos(t * TAU / 1.6)
			_arm("R", Vector3(-0.5, lerpf(-0.75, 0.95, k), 0.45), 12.0)
			_r("fore_R", Vector3(-0.5 * (1.0 - absf(k * 2.0 - 1.0)), 0, 0))
			_arm("L", Vector3(0.75, -0.35, 0.3), 6.0, 0.8)
			_r("hips", Vector3(0, 0.12 * k, 0))
			_r("spine", Vector3(-0.10 * k, 0, 0.09 * k))
			_lean_v.y -= 0.5 * (1.0 - k) * _dt * 8.0
		"flex":
			_arm("L", Vector3(0.9, 0.55, 0.1), 8.0)
			_arm("R", Vector3(-0.9, 0.55, 0.1), 8.0)
			_r("fore_L", Vector3(0, 0, 0.9 + 0.12 * sin(t * 9.0)))
			_r("fore_R", Vector3(0, 0, -0.4))
			_r("spine", Vector3(-0.12, sin(t * 2.0) * 0.18, 0))
		"drum":                                             # a rhythm with the left hand answering the right
			for s in ["L", "R"]:
				var x := 1.0 if s == "L" else -1.0
				var beat := t * 7.4 + (0.0 if s == "L" else PI * 0.75)
				var hit := pow(maxf(0.0, sin(beat)), 0.6)
				_r("arm_" + s, Vector3(-0.42 * hit, 0, x * 0.10 * hit))
				_r("fore_" + s, Vector3(-0.35 * hit, 0, 0))
				_r("hand_" + s, Vector3(-0.3 * hit, 0, 0))
				_r("foot_" + s, Vector3(-0.35 * maxf(0.0, sin(t * 3.7 + x)), 0, 0))
			_r("spine", Vector3(0.06 * sin(t * 7.4), 0.1 * sin(t * 3.7), 0))
			_r("head", Vector3(0.12 * sin(t * 7.4), 0, 0.12 * sin(t * 3.7)))
			_act_y = absf(sin(t * 3.7)) * 0.02
		"bow":
			var k := sin(clampf(t / 1.3, 0.0, 1.0) * PI)
			_r("hips", Vector3(0.18 * k, 0, 0))
			_r("spine", Vector3(0.42 * k, 0, 0))
			_r("head", Vector3(0.22 * k, 0, 0))
			if not both:
				_arm("L", Vector3(-0.1, -0.35, 0.9), 9.0, k)
		"ring":                                             # Mwaisi shakes the bell he has for a head
			_r("head", Vector3(0, sin(t * 15.0) * 0.10, sin(t * 15.0) * 0.30 * exp(-t * 0.9)))
			_r("clapper", Vector3(0, 0, -sin(t * 15.0 - 0.6) * 0.7 * exp(-t * 0.9)))
			_r("spine", Vector3(0, 0, sin(t * 15.0) * -0.05))
		"nod":
			_r("head", Vector3(0.20 * maxf(0.0, sin(t * 6.5)), 0, 0))
			_r("neck", Vector3(0.12 * sin(t * 6.5), 0, 0))
		"shake":
			_r("head", Vector3(0, 0.36 * sin(t * 9.0) * (0.45 if one else 1.0), 0))
		"think":
			if not both:
				_arm("L", Vector3(0.05, 0.55, 0.85), 6.0)
				_r("fore_L", Vector3(-0.5, 0, 0.35))
			_r("head", Vector3(-0.12, 0.16, 0.13 + 0.03 * sin(t * 2.0)))
			_sacc = Vector2(0.35, 0.45)
		"point":
			if not both:
				var d := Vector3(0.8, 0.2, 0.6)
				if point_at != null:
					d = (skel.global_transform.basis.inverse() * ((point_at as Vector3) - (skel.global_transform * skel.get_bone_global_pose(bi["arm_L"]).origin))).normalized()
				_arm("L", d, 10.0)
		"serve":
			var k := sin(clampf(t / 1.8, 0.0, 1.0) * PI)
			_r("spine", Vector3(0.20 * k, 0, 0))
			if both:
				for s in ["L", "R"]:
					_r("arm_" + s, Vector3(-0.22 * k, 0, 0))
			else:
				_arm("R", Vector3(-0.15, 0.05, 1.0), 8.0, k)
				_arm("L", Vector3(0.7, -0.1, 0.6), 7.0, k * 0.8)
		"cook":
			_arm("L", Vector3(0.28 + 0.16 * cos(t * 6.0), -0.35, 0.85 + 0.14 * sin(t * 6.0)), 14.0)
			_r("spine", Vector3(0.10, 0.05 * sin(t * 6.0), 0))
			_r("head", Vector3(0.18, 0.05, 0))
		"water":
			_r("arm_R", Vector3(-0.25, 0, -0.15))
			_r("hand_R", Vector3(0, 0, 0.55 * (0.6 + 0.4 * sin(t * 1.4))))
			_r("prop", Vector3(0, 0, 0.35))
			_r("spine", Vector3(0.16, 0, 0))
			_r("head", Vector3(0.14, 0.2, 0))
		"paint":
			_arm("R", Vector3(-0.35 + 0.35 * sin(t * 1.9), 0.25 + 0.3 * sin(t * 2.7), 0.85), 8.0)
			_r("hand_R", Vector3(0.3 * sin(t * 5.4), 0, 0.2 * sin(t * 3.0)))
			_r("head", Vector3(-0.05, 0.1 * sin(t * 1.9), 0.12 * sin(t * 0.8)))
		"read":
			_r("head", Vector3(0.24, 0.10 * sin(t * 1.7), 0))
			_sacc = Vector2(0.35 * (fmod(t * 0.7, 1.0) * 2.0 - 1.0), -0.35)       # line after line
			for s in ["L", "R"]:
				_r("arm_" + s, Vector3(-0.12, 0, 0))
		"inspect":
			_r("spine", Vector3(0.26, 0.10 * sin(t * 1.3), 0))
			_r("head", Vector3(0.10, 0.22 * sin(t * 1.3), 0.10 * sin(t * 0.9)))
			if not both:
				_arm("L", Vector3(0.2, -0.05, 0.95), 6.0, 0.5)
		"dance":
			var b := t * 7.4
			_r("hips", Vector3(0, 0.22 * sin(b * 0.5), 0.16 * sin(b * 0.5)))
			_r("spine", Vector3(0.05 * sin(b), -0.25 * sin(b * 0.5), -0.20 * sin(b * 0.5)))
			_r("head", Vector3(0.10 * sin(b), 0, 0.12 * sin(b * 0.5)))
			_act_y = absf(sin(b * 0.5)) * 0.07 * height
			for s in ["L", "R"]:
				var x := 1.0 if s == "L" else -1.0
				_r("leg_" + s, Vector3(-0.35 * maxf(0.0, sin(b * 0.5) * x), 0, 0))
				_r("shin_" + s, Vector3(0.55 * maxf(0.0, sin(b * 0.5) * x), 0, 0))
				if not one_r and not (hold and s == "R"):
					_arm(s, Vector3(0.8 * x, 0.35 + 0.5 * sin(b * 0.5 + (0.0 if s == "L" else PI)), 0.35), 11.0)
		"cheer":
			_act_y = absf(sin(t * 6.5)) * 0.12 * height
			if both:
				_r("head", Vector3(-0.1, 0, 0.12 * sin(t * 6.5)))
			else:
				_arm("L", Vector3(0.45, 1.0, 0.1), 12.0)
				_arm("R", Vector3(-0.45, 1.0, 0.1), 12.0, 0.6 if hold else 1.0)
		"shrug":
			var k := sin(clampf(t / 1.1, 0.0, 1.0) * PI)
			_lean.y = 0.04 * k
			_r("head", Vector3(0, 0, 0.20 * k))
			if not both:
				_arm("L", Vector3(0.95, -0.15, 0.45), 9.0, k)
				if not hold:
					_arm("R", Vector3(-0.95, -0.15, 0.45), 9.0, k)
		"angry":
			_r("spine", Vector3(0.12, 0.10 * sin(t * 13.0), 0))
			_r("head", Vector3(0.10, 0.08 * sin(t * 17.0), 0))
			if not both:
				_arm("L", Vector3(0.45, 0.45 + 0.35 * sin(t * 11.0), 0.7), 12.0)
			_r("foot_L", Vector3(-0.4 * maxf(0.0, sin(t * 8.0)), 0, 0))
		"measure":                                          # the Nonos: everybody has an opinion
			_r("spine", Vector3(0, 0.30 * sin(t * 2.3), 0.10 * sin(t * 3.1)))
			_r("head", Vector3(0, -0.45 * sin(t * 1.9), -0.12 * sin(t * 2.6)))
			_arm("R", Vector3(-0.7, 0.8, 0.4), 8.0)
		"massage":
			for s in ["L", "R"]:
				_r("arm_" + s, Vector3(-0.15 + 0.12 * sin(t * 4.0 + (0.0 if s == "L" else PI)), 0, 0))
			_r("spine", Vector3(0.08 + 0.05 * sin(t * 4.0), 0, 0))
		"sleep":
			_r("head", Vector3(0.26 + 0.04 * sin(t * 1.4), 0, 0.10))
			_r("spine", Vector3(0.10, 0, 0))
		"listen":
			_r("head", Vector3(0.03 + 0.07 * maxf(0.0, sin(t * 3.0)) * float(fmod(t, 4.0) < 2.0), 0, 0.12 * sin(t * 0.8)))


# ------------------------------------------------------------------ face
func _face(dt: float) -> void:
	var yaw := 0.0
	var pit := 0.0
	var seen := false
	if look != null:
		var hp: Vector3 = skel.global_transform * skel.get_bone_global_pose(bi.head).origin
		var d: Vector3 = skel.global_transform.basis.inverse() * ((look as Vector3) - hp - Vector3.UP * height * 0.06)
		if d.length() > 0.05:
			yaw = atan2(d.x, d.z)
			pit = -atan2(d.y, Vector2(d.x, d.z).length())
			seen = absf(yaw) < 2.2
	if not seen:
		yaw = 0.0
		pit = 0.0
	# little jumps of the eyes: alive people never hold still
	_sacc_t -= dt
	if _sacc_t <= 0.0:
		_sacc_t = randf_range(0.5, 2.4)
		_sacc = Vector2(randf_range(-0.30, 0.30), randf_range(-0.16, 0.14)) * (0.25 if seen else 1.0)
	var top := 0.42 if one else 1.05
	var hy := clampf(yaw, -top, top) * 0.85
	var hp2 := clampf(pit, -0.45, 0.45) * (0.45 if one else 0.8)
	_hy = lerpf(_hy, hy, 1.0 - exp(-5.5 * dt))
	_hp = lerpf(_hp, hp2, 1.0 - exp(-5.5 * dt))
	_r("head", Vector3(_hp, _hy, _hy * -0.08))
	if bi.has("neck2"):
		_r("neck", Vector3(_hp * 0.3, _hy * 0.25, 0))
		_r("neck2", Vector3(_hp * 0.2, _hy * 0.25, 0))
	var e := Vector2(clampf(yaw - _hy, -0.55, 0.55) + _sacc.x * 0.7, clampf(-(pit - _hp), -0.35, 0.35) + _sacc.y * 0.7)
	_ey = _ey.lerp(e.clamp(Vector2(-0.55, -0.35), Vector2(0.55, 0.35)), 1.0 - exp(-26.0 * dt))
	# blink, twice sometimes, and at once when frightened
	_next_blink -= dt
	if _next_blink <= 0.0:
		_blink = 0.17
		_next_blink = 0.28 if randf() < 0.14 else randf_range(1.8, 5.0) * (1.6 if talking > 0.0 else 1.0)
	_blink = maxf(0.0, _blink - dt)
	var shut := sin(clampf(_blink / 0.17, 0.0, 1.0) * PI)
	var scared := clampf(_startle * 2.0, 0.0, 1.0) if _startle > 0.0 else (0.5 if mood == "scared" else 0.0)
	var droop: float = {"sleepy": 0.75, "angry": 0.35, "sad": 0.3, "love": 0.25}.get(mood, 0.0)
	if act == "sleep":
		shut = 1.0
	for n in lids:
		var rest := float(lids[n])
		var open := deg_to_rad(maxf(droop - rest, 0.0) * 90.0 - scared * rest * 80.0)
		var full := deg_to_rad(130.0 - rest * 90.0)
		_r("lid_" + n, Vector3(lerpf(open, full, shut), 0, 0))
	for n in bi:
		if String(n).begins_with("eye_"):
			var s := 1.0 + 0.13 * scared
			_r(n, Vector3(-_ey.y, _ey.x, 0))
			skel.set_bone_pose_scale(bi[n], Vector3(s, s * (1.0 if not lids.is_empty() else 1.0 - 0.9 * shut), s))
	var b: Vector2 = {"happy": Vector2(0.12, 0.7), "angry": Vector2(-0.42, -0.9), "sad": Vector2(0.40, 0.3), "scared": Vector2(0.30, 1.4), "love": Vector2(0.2, 0.8), "sleepy": Vector2(0.12, -0.3)}.get(mood, Vector2.ZERO)
	if _startle > 0.0:
		b = Vector2(0.28, 1.6)
	b.y += sin(_t * 7.0) * 0.3 if talking > 0.0 else 0.0
	for s in ["L", "R"]:
		if bi.has("brow_" + s):
			_brow[s] = (_brow.get(s, Vector2.ZERO) as Vector2).lerp(b, 1.0 - exp(-11.0 * dt))
			_r("brow_" + s, Vector3(0, 0, (_brow[s] as Vector2).x * (-1.0 if s == "L" else 1.0)))
			skel.set_bone_pose_position(bi["brow_" + s], skel.get_bone_rest(bi["brow_" + s]).origin + Vector3(0, (_brow[s] as Vector2).y * 0.016 * height, 0))
	if bi.has("mouth"):
		var m := 1.0
		if talking > 0.0:
			talking -= dt
			m = 0.55 + 0.75 * absf(sin(_t * 13.0 + sin(_t * 5.3) * 2.0)) * (0.7 + 0.3 * sin(_t * 3.1))
		elif _startle > 0.0:
			m = 1.5
		elif mood == "sad" or mood == "sleepy":
			m = 0.7
		_mo = lerpf(_mo, m, 1.0 - exp(-24.0 * dt))
		if id in ["chikando", "nshimi"]:                    # a beak opens, it does not stretch
			_r("mouth", Vector3(maxf(0.0, (_mo - 0.9)) * 0.55, 0, 0))
		else:
			skel.set_bone_pose_scale(bi.mouth, Vector3(1.0 + (1.0 - _mo) * 0.12, _mo, 1.0))


var _brow := {}
var _mo := 1.0


# ------------------------------------------------------------------ loose bits
func _springs(dt: float, acc: Vector3) -> void:
	var h := minf(dt, 0.034)
	var push_x := acc.z * 0.055                             # -Z is forward: slowing down swings things forward
	var push_z := acc.x * 0.05
	for l in loose:
		var sg := 1.0 if l[1] else -1.0
		var idle: float = float(l[8]) * sin(_t * (1.5 if not l[1] else 1.9) + float(l[7]))
		var tx := push_x * sg - _lean_v.x * 0.10 * sg
		var tz := push_z * sg - _yaw_v * 0.05 * sg - _lean_v.z * 0.10 * sg
		var k: float = l[2]
		var c := 2.0 * sqrt(k) * 0.32                        # under-damped on purpose: it swings a few times
		l[5] = float(l[5]) + ((tx - float(l[3])) * k - float(l[5]) * c) * h
		l[6] = float(l[6]) + ((tz - float(l[4])) * k - float(l[6]) * c) * h
		l[3] = clampf(float(l[3]) + float(l[5]) * h, -0.7, 0.7)
		l[4] = clampf(float(l[4]) + float(l[6]) * h, -0.7, 0.7)
		_r(l[9], Vector3(float(l[3]) + idle * 0.6, 0, float(l[4]) + idle))


## The one thing only they can do
var bloom := 0.35                   # Mutiko's flower: opens when somebody is near
var spin := 0.0                     # Swatcha's fan of colours
func _special() -> void:
	match id:
		"mutiko":
			for n in bi:
				if String(n).begins_with("petal"):
					var k := int(String(n).substr(7))
					var ring := int(String(n).substr(5, 1))
					var a := (k + ring * 0.5) * TAU / (5.0 if ring == 2 else 6.0)
					var shut := (1.0 - bloom) * (1.15 - ring * 0.22)
					_r(n, Vector3(-cos(a) * shut, 0, sin(a) * shut))
			var d := fmod(_t * 0.7, 1.0)
			skel.set_bone_pose_scale(bi.drop, Vector3.ONE * clampf(d * 3.0, 0.05, 1.0) * (1.0 if d < 0.97 else 0.05))
			skel.set_bone_pose_position(bi.drop, skel.get_bone_rest(bi.drop).origin + Vector3(0, -pow(maxf(0.0, d - 0.45), 2.0) * 1.6, 0))
		"swatcha":
			_r("frill", Vector3(0, 0, spin))
		"bugzi":
			_r("gear0", Vector3(0, 0, _t * (0.8 + 3.0 * float(act != ""))))
			_r("gear1", Vector3(0, 0, -_t * 1.4 * (1.0 + 2.0 * float(act != ""))))
			_r("gear2", Vector3(0, 0, -_t * 1.4 - 0.4))
		"nodi":
			if act == "" and _m < 0.2:
				_r("head", Vector3(0.10 * maxf(0.0, sin(_t * 2.6 + _ph)), 0, 0))       # never quite stops nodding
		"sabu":
			_r("water", Vector3(clampf(_lean.x * -1.2 + sin(_t * 2.2) * 0.02, -0.25, 0.25), 0, clampf(_lean.z * -1.2 + sin(_t * 1.7) * 0.02, -0.25, 0.25)))
		"polyko":
			_r("prop", Vector3(0, _t * 0.9, 0))
