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
	if global_position.y < -30.0:
		teleport(_last_safe if _last_safe != Vector3.ZERO else Vector3(20, 0, -128), yaw)
	_animate(delta, Vector2(velocity.x, velocity.z))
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
	yaw = face_yaw
	body.rotation.y = face_yaw
	pitch = -0.15


func _animate(delta: float, flat: Vector2) -> void:
	var sp := flat.length()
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
	var cap := $Collision.shape as CapsuleShape3D
	cap.height = h
	cap.radius = 0.3 if h < 1.6 else 0.34
	$Collision.position.y = h * 0.5
	cam_pivot.position.y = h * 0.92 + 0.25
