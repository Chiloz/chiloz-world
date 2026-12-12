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


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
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
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			spring.spring_length = clampf(spring.spring_length - 0.4, 1.6, 12.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			spring.spring_length = clampf(spring.spring_length + 0.4, 1.6, 12.0)


func look(delta: Vector2) -> void:
	yaw -= delta.x
	pitch = clampf(pitch - delta.y, -1.2, 0.6)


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
	var dir := (Basis(Vector3.UP, yaw) * Vector3(input.x, 0.0, input.y))
	var fast := running or Input.is_action_pressed("run") or touch_move.length() > 0.92
	_water_state()
	if swimming and _climb <= 0.0:
		_swim(delta, input, fast, typing)
		return
	_climb = maxf(0.0, _climb - delta)
	var speed := run_speed if fast else walk_speed
	if dir.length() > 1.0:
		dir = dir.normalized()
	var target := dir * speed
	var accel := 12.0 if is_on_floor() else 3.0
	velocity.x = move_toward(velocity.x, target.x, accel * speed * delta)
	velocity.z = move_toward(velocity.z, target.z, accel * speed * delta)
	if not is_on_floor():
		velocity.y -= gravity * delta
	elif (Input.is_action_just_pressed("jump") and not typing) or touch_jump:
		velocity.y = jump_speed
	touch_jump = false
	_step_up(delta)
	move_and_slide()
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
	if global_position.y > floating + 0.05 and target.y > 0.0 and not rise:
		target.y = 0.0
	if global_position.y > floating + 0.35 and target.y > 0.0:
		target.y = 0.0                                                         # do not jump out of the water
	velocity = velocity.lerp(target, 1.0 - exp(-delta * 4.0))
	# haul out: pushing into a pool wall or a bank near the surface lifts you onto it
	if is_on_wall() and input.y < -0.3 and global_position.y > floating - 0.6:
		velocity.y = 5.2
		_climb = 0.45
	move_and_slide()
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
	if test_move(raised, h):
		return                                     # a wall, not a step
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
	yaw = face_yaw
	body.rotation.y = face_yaw
	pitch = -0.15


func _animate(delta: float, flat: Vector2) -> void:
	var sp := flat.length()
	if body.rotation.x != 0.0 or body.position.y != 0.0:
		_lie = 0.0
		body.rotation.x = lerpf(body.rotation.x, 0.0, 1.0 - exp(-10.0 * delta))
		body.position.y = lerpf(body.position.y, 0.0, 1.0 - exp(-10.0 * delta))
		if absf(body.rotation.x) < 0.01:
			body.rotation.x = 0.0
			body.position.y = 0.0
	if sp > 0.2:
		var face := atan2(-flat.x, -flat.y)
		body.rotation.y = lerp_angle(body.rotation.y, face, 1.0 - exp(-12.0 * delta))
	if character:
		character.animate(delta, sp, sp > walk_speed + 0.5, not is_on_floor())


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
	cam_pivot.position.y = h * 0.92 + 0.25
