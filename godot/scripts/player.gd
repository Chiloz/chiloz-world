extends CharacterBody3D
## The player: third-person walker for keyboard + mouse, gamepad-style touch on phones.
## Builds a simple low-poly Kopala resident (until the real characters come over) and animates
## arms and legs from the walking speed, so it already feels alive.

signal moved(pos: Vector3)

@export var walk_speed := 4.2
@export var run_speed := 8.5
@export var jump_speed := 5.2
@export var mouse_sensitivity := 0.0025
@export var touch_sensitivity := 0.006

@onready var cam_pivot: Node3D = $CamPivot
@onready var spring: SpringArm3D = $CamPivot/SpringArm
@onready var camera: Camera3D = $CamPivot/SpringArm/Camera
@onready var body: Node3D = $Body

var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity", 9.8)
var yaw := 0.0
var pitch := -0.15
var running := false
var touch_move := Vector2.ZERO        # set by the on-screen joystick (hud.gd)
var touch_jump := false
var _phase := 0.0
var character: ChilozCharacter
var _last_safe := Vector3.ZERO

# G6 swimming (water.gd tells us where the water is)
@export var swim_speed := 2.6
@export var swim_fast := 4.4
var water: Node = null
var swimming := false          # in water deeper than about chest height
var submerged := false         # the head is under the surface
var wading := false            # feet in water, still standing
var water_y := NAN             # the surface above / around us
var touch_rise := false        # held on phones (the UP button while swimming)
var touch_dive := false        # held on phones (DIVE)
var _climb := 0.0              # a moment of hauling out at a pool edge or bank
var _lie := 0.0                # 0 upright (treading water) .. 1 lying flat, swimming
var _height := 1.6
var _ledge_t := -1.0           # play-test 1: climbing out onto a pool edge / bank (seconds into the climb, -1 = not)
var _ledge_from := Vector3.ZERO
var _ledge_to := Vector3.ZERO
# 2026-12-19 (late, Josaphat: "jumping to those boxes is hard, make jumping feel natural"): platformer-style jump.
# A real arc: quick rise, a short hang at the top, a faster fall (not floaty), full control in the air, coyote time
# (you can still jump a moment after running off an edge), a jump pressed just before landing still happens, and on
# the keyboard a short tap = a small hop, holding Space = the full jump. Phones (JUMP button) always do the full jump.
const JUMP_HEIGHT := 1.5        # metres at the top of a full jump
const TIME_TO_APEX := 0.40      # seconds up
const FALL_MULT := 1.45         # falling is faster than rising (weight)
const SHORT_HOP_MULT := 2.4     # let go of Space early: you stop rising sooner
const COYOTE := 0.13
const BUFFER := 0.14
const AIR_ACCEL := 8.0          # how much you can steer in the air (was 3: you could hardly correct a jump)
const TERMINAL := 52.0
var g_up := 2.0 * JUMP_HEIGHT / (TIME_TO_APEX * TIME_TO_APEX)
var jump_v := g_up * TIME_TO_APEX
var _coyote := 0.0
var _buffer := 0.0
var _kb_jump := false           # this jump came from the keyboard (variable height)
var jumps := 0                  # tests
var piloting := false          # 2026-12-19: at the ship's helm (scripts/sea/ship.gd moves us with the ship and reads the keys)
const LEDGE_TIME := 0.45
signal climbed_out(at: Vector3)


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1 | Crowd.LAYER      # N1: bump into people (scripts/life/crowd.gd)
	spring.collision_mask = 1
	spring.add_excluded_object(get_rid())
	set_character(Settings.character)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and Input.mouse_mode != Input.MOUSE_MODE_CAPTURED and not DisplayServer.is_touchscreen_available():
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif event.is_action_pressed("ui_cancel"):
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	elif event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(event.relative * mouse_sensitivity)
	elif event is InputEventMouseButton and event.pressed and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP and not first_person:
			if spring.spring_length <= 1.65 and not piloting:
				set_first_person(true)                 # zoom all the way in = through your own eyes
			else:
				spring.spring_length = clampf(spring.spring_length - 0.4, 1.6, 12.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if first_person:
				set_first_person(false)
			else:
				spring.spring_length = clampf(spring.spring_length + 0.4, 1.6, 12.0)
	if event.is_action_pressed("eye_view") and not get_viewport().gui_get_focus_owner() is LineEdit:
		set_first_person(not first_person)


## 2026-12-19 (late, Josaphat: "the character needs the eye view as well instead of the follow only"):
## first person. V (or the eye button in the top bar, or zoom all the way in with the wheel) switches between
## through-your-eyes and the follow camera. Your body still casts its shadow; you can look further up and down.
var first_person := false
var _tp_len := 6.0
signal view_changed(first: bool)
func set_first_person(on: bool) -> void:
	if on == first_person:
		return
	first_person = on
	if on:
		_tp_len = maxf(spring.spring_length, 1.6)
		spring.spring_length = 0.0
		cam_pivot.position.y = _height * 0.9
	else:
		spring.spring_length = _tp_len
		cam_pivot.position.y = _height * 0.92 + 0.25
	_apply_view()
	view_changed.emit(on)


func _apply_view() -> void:
	for g in body.find_children("*", "GeometryInstance3D", true, false):
		(g as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY if first_person else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


func look(delta: Vector2) -> void:
	yaw -= delta.x
	pitch = clampf(pitch - delta.y, -1.45 if first_person else -1.2, 1.2 if first_person else 0.6)


var carry := Vector3.ZERO      # 2026-12-25: an escalator lane under your feet (mall.gd): m/s added to your walk


func _physics_process(delta: float) -> void:
	cam_pivot.rotation = Vector3(pitch, yaw, 0.0)
	if Input.is_action_just_pressed("run_toggle") and not get_viewport().gui_get_focus_owner() is LineEdit:
		running = not running
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var typing: bool = get_viewport().gui_get_focus_owner() is LineEdit     # chatting or typing a name: the keys are letters
	if typing:
		input = Vector2.ZERO
	if touch_move.length() > 0.05:
		input = touch_move
	if piloting:                   # the ship steers with these keys and carries us; we just stand at the wheel
		velocity = Vector3.ZERO
		swimming = false
		wading = false
		_animate(delta, Vector2.ZERO)
		moved.emit(global_position)
		return
	var dir := (Basis(Vector3.UP, yaw) * Vector3(input.x, 0.0, input.y))
	var fast := running or Input.is_action_pressed("run") or touch_move.length() > 0.92
	if _ledge_t >= 0.0:
		_ledge_step(delta)
		return
	_water_state()
	if (swimming or wading) and dir.length() > 0.3:
		var jumped := (Input.is_action_pressed("jump") and not typing) or touch_jump or touch_rise
		var fwd := Vector3(dir.x, 0.0, dir.z).normalized()
		var into_wall := is_on_wall() and fwd.dot(-get_wall_normal()) > 0.6     # pushing INTO it, not swimming along it
		if (into_wall or jumped) and _try_ledge(fwd):
			return
	if swimming and _climb <= 0.0:
		_swim(delta, input, fast, typing)
		return
	_climb = maxf(0.0, _climb - delta)
	var speed := run_speed if fast else walk_speed
	if dir.length() > 1.0:
		dir = dir.normalized()
	var target := dir * speed + carry
	var grounded := is_on_floor()
	if not grounded and dir.length() < 0.1:
		target = Vector3(velocity.x, 0, velocity.z)          # no stick in the air: keep your momentum
	var accel := 12.0 if grounded else AIR_ACCEL
	velocity.x = move_toward(velocity.x, target.x, accel * speed * delta)
	velocity.z = move_toward(velocity.z, target.z, accel * speed * delta)
	_coyote = COYOTE if grounded else maxf(0.0, _coyote - delta)
	var kb_press := Input.is_action_just_pressed("jump") and not typing
	if kb_press or touch_jump:
		_buffer = BUFFER
		_kb_jump = kb_press and not touch_jump
	else:
		_buffer = maxf(0.0, _buffer - delta)
	if _buffer > 0.0 and _coyote > 0.0 and velocity.y <= 0.5:
		velocity.y = jump_v
		_buffer = 0.0
		_coyote = 0.0
		jumps += 1
		grounded = false
	elif not grounded:
		var g := g_up
		if velocity.y < 0.0:
			g *= FALL_MULT
		elif _kb_jump and not Input.is_action_pressed("jump"):
			g *= SHORT_HOP_MULT                                # tapped: a small hop
		velocity.y = maxf(velocity.y - g * delta, -TERMINAL)
	touch_jump = false
	_step_up(delta)
	var before := global_position
	move_and_slide()
	_not_launched(before, delta)
	_unwedge(delta, before, dir)
	if is_on_floor():
		_last_safe = global_position
	if global_position.y < -90.0 and not swimming:          # G11: the sea is ~55 m deep now
		teleport(_last_safe if _last_safe != Vector3.ZERO else Vector3(20, 0, -128), yaw)
	_animate(delta, Vector2(velocity.x, velocity.z))
	moved.emit(global_position)


## G6: am I swimming? Floating = the feet about 0.78 of my height under the surface (head and shoulders out).
## Goes in deeper than 0.72 x height, comes out when it is shallower than 0.55 x height and there is ground.
func _water_state() -> void:
	water_y = water.surface_at(global_position) if water else NAN
	var depth := (water_y - global_position.y) if not is_nan(water_y) else -1.0
	if swimming:
		if is_nan(water_y) or (depth < _height * 0.55 and is_on_floor()):
			swimming = false
	elif depth > _height * 0.72:
		swimming = true
		_climb = 0.0
	wading = not swimming and depth > 0.05
	submerged = swimming and depth > _height * 0.98


## Free swimming in every direction: WASD along the view (look down and swim forward to dive, look up to come up),
## Space rises, C / Ctrl dives. Let go and you float back up to the surface. Shift swims faster.
func _swim(delta: float, input: Vector2, fast: bool, typing: bool) -> void:
	var rise := (Input.is_action_pressed("jump") and not typing) or touch_rise
	var dive := (Input.is_action_pressed("dive") and not typing) or touch_dive
	var floating := water_y - _height * 0.78          # where the feet sit when floating
	var under := global_position.y < floating - 0.4
	var b := Basis(Vector3.UP, yaw)
	if under or dive:
		b = b * Basis(Vector3.RIGHT, clampf(pitch, -1.2, 0.9))    # under water you swim where you look
	var dir := b * Vector3(input.x, 0.0, input.y)
	if dir.length() > 1.0:
		dir = dir.normalized()
	var target := dir * (swim_fast if fast else swim_speed)
	if rise:
		target.y = 2.6
	elif dive:
		target.y = -2.6
	elif input.length() < 0.1 or not under:
		target.y = clampf((floating - global_position.y) * 2.2, -2.0, 1.4)   # buoyancy: back to the surface
	elif pitch > -0.2:
		target.y = maxf(target.y, 0.9)     # play-test 1: swimming on with a level view drifts you up to the surface
	if global_position.y > floating + 0.05 and target.y > 0.0 and not rise:
		target.y = 0.0
	if global_position.y > floating + 0.35 and target.y > 0.0:
		target.y = 0.0                                                         # do not jump out of the water
	velocity = velocity.lerp(target, 1.0 - exp(-delta * 4.0))
	move_and_slide()
	# swimming into a low step under the water (the Villa pool's corner steps): float up over it
	if is_on_wall() and Vector2(dir.x, dir.z).length() > 0.3:
		var h := Vector3(dir.x, 0.0, dir.z).normalized() * 0.15
		var up := Vector3.UP * 0.45
		if not test_move(global_transform, up) and not test_move(global_transform.translated(up), h):
			global_position.y += 0.15
	_last_safe = global_position if global_position.y > -0.8 and not submerged else _last_safe
	var flat := Vector2(velocity.x, velocity.z)
	var sp := Vector3(velocity).length()
	if flat.length() > 0.2:
		body.rotation.y = lerp_angle(body.rotation.y, atan2(-flat.x, -flat.y), 1.0 - exp(-8.0 * delta))
	_lie = lerpf(_lie, clampf(sp / swim_speed, 0.0, 1.0), 1.0 - exp(-4.0 * delta))
	var dip := clampf(-velocity.y / 2.6, -1.0, 1.0) if under else 0.0
	body.rotation.x = -(0.25 + 1.05 * _lie) - dip * 0.35 * _lie
	body.position.y = _height * 0.5 * _lie + 0.18
	if character:
		character.animate(delta, 1.2 + sp * 1.3, fast, false)
	moved.emit(global_position)


## Play-test 1, bug 2: getting out of the water. Swimming or standing in water and pushing into an edge (or pressing
## jump at it): if the top of the edge is within reach (up to 1.15 m above the surface) and there is room to stand
## there, you pull yourself up onto it. Works at every pool edge, ladder, step and river bank.
func _try_ledge(fwd: Vector3) -> bool:
	if fwd.length() < 0.5:
		return false
	var cap := $Collision.shape as CapsuleShape3D
	var ref: float = water_y if not is_nan(water_y) else global_position.y
	var space := get_world_3d().direct_space_state
	for reach in [0.45, 0.75]:
		var ahead: Vector3 = global_position + fwd * (cap.radius + float(reach))
		var q := PhysicsRayQueryParameters3D.create(Vector3(ahead.x, ref + 1.4, ahead.z), Vector3(ahead.x, ref - 0.6, ahead.z), 1, [get_rid()])
		var hit := space.intersect_ray(q)
		if hit.is_empty() or (hit.normal as Vector3).y < 0.7:
			continue
		var top: float = hit.position.y
		if top < global_position.y + 0.25 or top > ref + 1.15:
			continue
		# (a step under the water counts too: you get up onto it and stand there)
		var to := Vector3(ahead.x, top + 0.05, ahead.z)
		var xf := Transform3D(global_transform.basis, to)
		if test_move(xf, Vector3.UP * 0.05):
			continue                                             # no room to stand there
		_ledge_from = global_position
		_ledge_to = to
		_ledge_t = 0.0
		velocity = Vector3.ZERO
		swimming = false
		return true
	return false


func _ledge_step(delta: float) -> void:
	_ledge_t += delta
	var k := clampf(_ledge_t / LEDGE_TIME, 0.0, 1.0)
	var up := smoothstep(0.0, 0.65, k)                       # first up the wall ...
	var over := smoothstep(0.35, 1.0, k)                     # ... then over the edge
	var p := Vector3(lerpf(_ledge_from.x, _ledge_to.x, over), lerpf(_ledge_from.y, _ledge_to.y + 0.12, up) - 0.12 * over, lerpf(_ledge_from.z, _ledge_to.z, over))
	global_position = p
	velocity = Vector3.ZERO
	_lie = 0.0
	body.rotation.x = lerpf(body.rotation.x, 0.0, 1.0 - exp(-12.0 * delta))
	body.position.y = lerpf(body.position.y, 0.0, 1.0 - exp(-12.0 * delta))
	if character:
		character.animate(delta, 2.0, false, true)
	moved.emit(global_position)
	if k >= 1.0:
		_ledge_t = -1.0
		swimming = false
		_climb = 0.3
		_last_safe = global_position
		climbed_out.emit(global_position)


## 2026-12-23 (Josaphat: "I don't want stuck characters in my game"). Pushed or jumped hard into thin double walls (glass in a
## frame, a room inside a baked building) the physics engine can wedge the capsule: every move in every direction is refused.
## So: while you can move, remember where (every 0.05 s); if you want to move (or hang in the air) and nothing at all happens
## for 5 steps and every side is blocked, go back to the last of those places, a step or so behind you.
var rescues := 0                # tests
var _free: Array = []           # the last places with room round them, newest at the end
var _free_t := 0.0
var _held := 0
var _open := Vector3.INF          # the last place on a floor with nothing at all round you
var _trap_at := Vector3.INF
var _trap_n := 0
func _sides_free() -> int:
	var n := 0
	for k in 8:
		if not test_move(global_transform, Vector3(0.12, 0.0, 0.0).rotated(Vector3.UP, k * PI / 4)):
			n += 1
	return n


func _unwedge(delta: float, before: Vector3, dir: Vector3) -> void:
	if global_position.distance_squared_to(before) > 0.000001:
		_held = 0
		_free_t += delta
		if _free_t > 0.05:
			_free_t = 0.0
			if not _free.is_empty() and global_position.distance_to(_free[-1]) > 6.0:
				_free.clear()                                  # teleported
				_open = Vector3.INF
			if (_free.is_empty() or global_position.distance_to(_free[-1]) > 0.06) and _sides_free() >= 4:
				_free.append(global_position)
				if is_on_floor() and _sides_free() == 8:
					_open = global_position
				if _free.size() > 24:
					_free.pop_front()
		return
	if dir.length() < 0.1 and is_on_floor():
		return
	_held += 1
	if _held < 5:
		return
	_held = 0
	var want := dir.normalized() * 0.12
	if dir.length() > 0.1 and not test_move(global_transform, want):
		global_position += want                                # the way is free, only the slide got stuck: take the step
		velocity = Vector3(dir.x, 0.0, dir.z) * walk_speed
		return
	var sides := _sides_free()
	if sides <= 1 or not is_on_floor():                        # again and again in the same corner: all the way back to open floor
		_trap_n = _trap_n + 1 if global_position.distance_to(_trap_at) < 1.0 else 0
		if _trap_n == 0:
			_trap_at = global_position
		elif _trap_n >= 8 and _open != Vector3.INF and _open.distance_to(global_position) < 12.0:
			global_position = _open
			velocity = Vector3.ZERO
			_trap_n = 0
			rescues += 1
			return
	if sides > 1:
		if not is_on_floor():
			velocity.y = minf(velocity.y, 0.0) * 0.1           # hanging in a corner: start the fall again, gently
		return                                                 # just walking against a wall
	while not _free.is_empty():
		var p: Vector3 = _free.pop_back()
		if p.distance_to(global_position) > 6.0:
			break
		global_position = p
		if _sides_free() >= 4:
			velocity = Vector3.ZERO
			rescues += 1
			return
	velocity = Vector3.ZERO
	if _last_safe != Vector3.ZERO and _last_safe.distance_to(before) > 0.3 and _last_safe.distance_to(before) < 12.0:
		global_position = _last_safe
		rescues += 1


## 2026-12-24: a floor that is put somewhere else in one step (a ship going back to her pier, a lift, a hall that has just loaded) counts
## as a very fast floor for the physics engine, and it can fling you hundreds of metres up (seen once: 316 m). Nothing in the game throws
## you up faster than this, so: stay where you were.
const LAUNCH := 30.0            # m/s
var launch_guard := true        # tests
func _not_launched(before: Vector3, delta: float) -> void:
	if launch_guard and (velocity.y > LAUNCH or global_position.y - before.y > LAUNCH * delta + 0.6):
		global_position = before
		velocity = Vector3.ZERO


## Climbs stairs and kerbs: if walking into something no taller than STEP, lift the body onto it.
const STEP := 0.38
func _step_up(delta: float) -> void:
	if not is_on_floor():
		return
	var h := Vector3(velocity.x, 0.0, velocity.z) * delta
	if h.length() < 0.0005:
		return
	h = h.normalized() * maxf(h.length(), 0.12)
	if not test_move(global_transform, h):
		return                                     # nothing in the way
	if test_move(global_transform, Vector3.UP * STEP):
		return                                     # no head room
	var raised := global_transform.translated(Vector3.UP * STEP)
	var hit := KinematicCollision3D.new()
	if test_move(raised, h, hit):
		# play-test 1: a wall or glass rail running ALONG the way you walk (the Villa's narrow stair) is not in the way
		var n := hit.get_normal()
		if absf(Vector2(n.x, n.z).normalized().dot(Vector2(h.x, h.z).normalized())) > 0.45 or absf(n.y) > 0.5:
			return                                 # a wall, not a step
	global_position.y += STEP * 0.5 + 0.02         # half now; floor snap and gravity settle the rest smoothly


## Puts the player on the ground at (x, z), looking along yaw. With a y (inside buildings) it looks for the
## floor just below that height instead of the first thing under the sky (which would be the roof).
func teleport(p: Vector3, face_yaw: float, indoor := false) -> void:
	var space := get_world_3d().direct_space_state
	var top := (p.y + 1.6) if indoor else 400.0
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, top, p.z), Vector3(p.x, p.y - 6.0 if indoor else -50.0, p.z), 1)
	var hit := space.intersect_ray(q)
	global_position = (hit.position + Vector3.UP * 0.1) if hit else Vector3(p.x, p.y + 2.0, p.z)
	velocity = Vector3.ZERO
	swimming = false
	_climb = 0.0
	_ledge_t = -1.0
	yaw = face_yaw
	body.rotation.y = face_yaw
	pitch = -0.15


## N1 (2026-12-20, Josaphat: "some parts of the land the penguin gets under as if the feet got swallowed"): the
## capsule rests on a slope with the side of its round bottom, so the body's origin (where the feet are drawn) is
## not where the ground is under the middle of the character: 12 cm off on a 43 deg slope, more on the mountain,
## and the feet looked half in the hill on one side and floating on the other. The visible body is moved by exactly
## the gap to the ground under its centre, smoothly, only while standing on ground.
var foot_lift := 0.0
func _ground_lift() -> float:
	if not is_on_floor() or swimming:
		return 0.0
	var q := PhysicsRayQueryParameters3D.create(global_position + Vector3.UP * 0.6, global_position + Vector3.DOWN * 0.3, 1, [get_rid()])
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		return 0.0
	return clampf(float(hit.position.y) - global_position.y, -0.2, 0.35)


const Beat := preload("res://scripts/beat.gd")
var _beat := Beat.new()
func _animate(delta: float, flat: Vector2) -> void:
	var sp := flat.length()
	foot_lift = lerpf(foot_lift, _ground_lift(), 1.0 - exp(-14.0 * delta))
	if body.rotation.x != 0.0 or absf(body.position.y - foot_lift) > 0.001:
		_lie = 0.0
		body.rotation.x = lerpf(body.rotation.x, 0.0, 1.0 - exp(-10.0 * delta))
		body.position.y = lerpf(body.position.y, foot_lift, 1.0 - exp(-10.0 * delta))
		if absf(body.rotation.x) < 0.01:
			body.rotation.x = 0.0
		if absf(body.position.y - foot_lift) < 0.004:
			body.position.y = foot_lift
	if first_person and not piloting:
		body.rotation.y = yaw
	elif sp > 0.2:
		var face := atan2(-flat.x, -flat.y)
		body.rotation.y = lerp_angle(body.rotation.y, face, 1.0 - exp(-12.0 * delta))
	var due: float = _beat.due(delta)                 # arms and legs move once per picture
	if character and due > 0.0:
		character.animate(due, sp, sp > walk_speed + 0.5, not is_on_floor())


## Wears a character from characters/roster.json ("penguin", "bunny", "penguin-m-01" …) and fits
## the collision capsule and camera to its height.
func set_character(char_id: String) -> void:
	if character == null:
		character = ChilozCharacter.new()
		character.name = "Character"
		body.add_child(character)
	character.setup(char_id, true)
	var h := clampf(character.height, 1.1, 2.0)
	_height = h
	var cap := $Collision.shape as CapsuleShape3D
	cap.height = h
	cap.radius = 0.3 if h < 1.6 else 0.34
	$Collision.position.y = h * 0.5
	cam_pivot.position.y = (h * 0.9) if first_person else (h * 0.92 + 0.25)
	_apply_view()
