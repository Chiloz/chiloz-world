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
var _limbs := {}
var _last_safe := Vector3.ZERO


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	spring.collision_mask = 1
	spring.add_excluded_object(get_rid())
	_build_body()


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
	if Input.is_action_just_pressed("run_toggle"):
		running = not running
	var input := Input.get_vector("move_left", "move_right", "move_forward", "move_back")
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
	elif Input.is_action_just_pressed("jump") or touch_jump:
		velocity.y = jump_speed
	touch_jump = false
	move_and_slide()
	if is_on_floor():
		_last_safe = global_position
	if global_position.y < -30.0:
		teleport(_last_safe if _last_safe != Vector3.ZERO else Vector3(20, 0, -128), yaw)
	_animate(delta, Vector2(velocity.x, velocity.z))
	moved.emit(global_position)


## Puts the player on the ground at (x, z), looking along yaw.
func teleport(p: Vector3, face_yaw: float) -> void:
	var space := get_world_3d().direct_space_state
	var q := PhysicsRayQueryParameters3D.create(Vector3(p.x, 400.0, p.z), Vector3(p.x, -50.0, p.z), 1)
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
	_phase += delta * sp * 1.9
	var swing := clampf(sp / run_speed, 0.0, 1.0) * 0.9
	var s := sin(_phase) * swing
	_limbs.legL.rotation.x = s
	_limbs.legR.rotation.x = -s
	_limbs.armL.rotation.x = -s * 0.8
	_limbs.armR.rotation.x = s * 0.8
	_limbs.hips.position.y = 0.95 + absf(sin(_phase)) * 0.05 * swing
	_limbs.hips.rotation.x = -0.08 * swing if is_on_floor() else -0.15


func _build_body() -> void:
	var skin := _mat(Color(0.42, 0.27, 0.18))
	var shirt := _mat(Color(0.11, 0.3, 0.62))
	var trousers := _mat(Color(0.12, 0.12, 0.15))
	var shoes := _mat(Color(0.95, 0.95, 0.95))
	var gold := _mat(Color(0.95, 0.74, 0.22))
	var hips := Node3D.new()
	hips.position.y = 0.95
	body.add_child(hips)
	_limbs.hips = hips
	_part(hips, _capsule(0.23, 0.62), shirt, Vector3(0, 0.33, 0))                      # torso
	_part(hips, _box(Vector3(0.36, 0.05, 0.02)), gold, Vector3(0, 0.45, -0.2))          # chest stripe (front is -Z)
	var head := _part(hips, _sphere(0.16), skin, Vector3(0, 0.82, 0))
	_part(head, _sphere(0.165, 0.6), trousers, Vector3(0, 0.05, 0.01))                  # short hair
	for side in [-1.0, 1.0]:
		var arm := Node3D.new()
		arm.position = Vector3(0.3 * side, 0.58, 0)
		hips.add_child(arm)
		_part(arm, _capsule(0.07, 0.56), shirt, Vector3(0, -0.24, 0))
		_part(arm, _sphere(0.07), skin, Vector3(0, -0.55, 0))
		var leg := Node3D.new()
		leg.position = Vector3(0.12 * side, 0.0, 0)
		hips.add_child(leg)
		_part(leg, _capsule(0.09, 0.86), trousers, Vector3(0, -0.43, 0))
		_part(leg, _box(Vector3(0.14, 0.08, 0.26)), shoes, Vector3(0, -0.9, -0.05))
		_limbs["arm" + ("L" if side < 0 else "R")] = arm
		_limbs["leg" + ("L" if side < 0 else "R")] = leg


func _part(parent: Node3D, mesh: Mesh, mat: Material, pos: Vector3) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.8
	return m


func _capsule(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = h
	m.radial_segments = 12
	m.rings = 4
	return m


func _sphere(r: float, hf := 1.0) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0 * hf
	m.radial_segments = 14
	m.rings = 8
	m.is_hemisphere = hf < 1.0
	return m


func _box(s: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = s
	return m
