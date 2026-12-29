extends CharacterBody3D
## You, down in the sea city: your own character, swimming. WASD + mouse, Space up, C down, Shift fast, wheel zooms.
## Phones: left half = joystick, right half = look, buttons UP / DOWN / FAST (hud.gd). A soft pull keeps you near the ground.
const SLOW := 8.0
const FAST := 21.0
const PULL := 0.9
var city: Node3D
var cam: Camera3D
var arm: SpringArm3D
var doll: Node3D
var who: ChilozCharacter
var yaw := 0.0
var pitch := -0.08
var touch_move := Vector2.ZERO
var touch_up := false
var touch_down := false
var touch_fast := false
var frozen := false
var _move_id := -1
var _look_id := -1
var _from := Vector2.ZERO


func setup(c: Node3D) -> void:
	city = c
	motion_mode = CharacterBody3D.MOTION_MODE_FLOATING
	var cs := CollisionShape3D.new()
	var ball := SphereShape3D.new()
	ball.radius = 0.8
	cs.shape = ball
	add_child(cs)
	doll = Node3D.new()
	add_child(doll)
	who = ChilozCharacter.new()
	doll.add_child(who)
	who.setup(Settings.character, true)
	arm = SpringArm3D.new()
	arm.spring_length = 5.0
	arm.margin = 0.3
	arm.add_excluded_object(get_rid())
	add_child(arm)
	cam = Camera3D.new()
	cam.near = 0.1
	cam.far = 1500.0
	cam.fov = 70.0
	arm.add_child(cam)
	arm.position.y = 0.9
	var lamp := OmniLight3D.new()              # a small glow, so you always see yourself
	lamp.light_color = Color(0.75, 0.95, 1.0)
	lamp.light_energy = 0.8
	lamp.omni_range = 9.0
	lamp.position = Vector3(0, 2.0, 1.0)
	arm.add_child(lamp)


func look(d: Vector2) -> void:
	yaw -= d.x
	pitch = clampf(pitch - d.y, -1.35, 1.2)


func _unhandled_input(ev: InputEvent) -> void:
	if frozen:
		return
	if ev is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		look(ev.relative * 0.0025)
	elif ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			arm.spring_length = maxf(arm.spring_length - 0.6, 2.2)
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			arm.spring_length = minf(arm.spring_length + 0.6, 16.0)
		elif not DisplayServer.is_touchscreen_available():
			Input.mouse_mode = Input.MOUSE_MODE_CAPTURED
	elif ev is InputEventScreenTouch:
		var half := get_viewport().get_visible_rect().size.x * 0.45
		if ev.pressed and ev.position.x < half and _move_id < 0:
			_move_id = ev.index
			_from = ev.position
		elif ev.pressed and _look_id < 0:
			_look_id = ev.index
		elif not ev.pressed and ev.index == _move_id:
			_move_id = -1
			touch_move = Vector2.ZERO
		elif not ev.pressed and ev.index == _look_id:
			_look_id = -1
	elif ev is InputEventScreenDrag:
		if ev.index == _move_id:
			touch_move = ((ev.position - _from) / 90.0).limit_length()
		elif ev.index == _look_id:
			look(ev.relative * 0.006)


func _key(a: Key) -> float:
	return float(Input.is_physical_key_pressed(a))


func _physics_process(dt: float) -> void:
	arm.basis = Basis.from_euler(Vector3(pitch, yaw, 0))
	var want := Vector3.ZERO
	var fast := false
	if not frozen:
		var m := Vector2(maxf(_key(KEY_D), _key(KEY_RIGHT)) - maxf(_key(KEY_A), _key(KEY_LEFT)), maxf(_key(KEY_S), _key(KEY_DOWN)) - maxf(_key(KEY_W), _key(KEY_UP))) + touch_move
		want = arm.basis * Vector3(m.x, 0, m.y)
		want.y += maxf(_key(KEY_SPACE), float(touch_up)) - maxf(_key(KEY_C), float(touch_down))
		fast = Input.is_physical_key_pressed(KEY_SHIFT) or touch_fast
	want = want.limit_length() * (FAST if fast else SLOW)
	var ground: float = city.height(position.x, position.z) + 1.0
	if want.length() < 0.1:
		want.y = -PULL if position.y > ground + 0.5 else 0.0
	velocity = velocity.lerp(want, 1.0 - exp(-dt * 2.6))
	move_and_slide()
	position = Vector3(clampf(position.x, -640, 640), clampf(position.y, ground, 236.0), clampf(position.z, -640, 660))
	var sp := velocity.length()
	var lie := clampf(sp / SLOW, 0.0, 1.0)
	var flat := Vector2(velocity.x, velocity.z)
	if flat.length() > 0.4:
		doll.rotation.y = lerp_angle(doll.rotation.y, atan2(-flat.x, -flat.y), 1.0 - exp(-7.0 * dt))
	var dip := clampf(-velocity.y / maxf(sp, 1.0), -1.0, 1.0)
	doll.rotation.x = lerpf(doll.rotation.x, -(1.25 * lie) - dip * 0.6 * lie, 1.0 - exp(-5.0 * dt))
	doll.position.y = -0.75 + sin(Time.get_ticks_msec() * 0.0014) * 0.07
	who.animate(dt, 1.0 + minf(sp, 9.0) * 0.7, fast, false)
