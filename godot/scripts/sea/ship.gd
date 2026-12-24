extends AnimatableBody3D
## 2026-12-19 THE SHIP (Josaphat's pirate-ship.glb): moored at the end of Samfya Pier, sails the open sea.
##
## * Walk to the end of the pier and press E "Board the ship" (or swim up to it: "Climb aboard").
## * On deck: E "Take the helm" at the wheel. Then W / S raise and lower the sails (on phones: joystick up / down),
##   A / D turn, Space / B (phones: hold BRAKE) brakes hard, E lets go of the wheel.
## * 2026-12-19 (night): letting go of the wheel does NOT stop her. She keeps her heading and her speed (the rudder
##   centres itself) and only the wind changes that: a wind from behind adds a little, a head wind slows her and
##   pushes her back, a cross wind drifts her sideways. "Drop anchor" (on deck, or by leaving the ship) stops her.
##   Shift+E at the wheel: "Sail home" brings the ship back to its place at the pier.
## * It is an AnimatableBody3D, so people standing on deck ride along while it bobs on the waves.
## * It cannot sail into shallow water (it would run aground), past the land's end, or off the edge of the world.
## * 2026-12-24: online there is ONE Penguin and ONE Bunny for everybody (scripts/net/shipsync.gd): somebody else at the wheel = `follow`.

const SCALE := 12.0
const WATERLINE := -0.62        # model height (units) that sits on the water
const DECK := -0.393            # main deck height (units)
const HELM := Vector3(0.0, DECK, -0.36)        # where you stand at the wheel (units; the bow points to +Z)
const MAX_SPEED := 16.0         # m/s with full sails (~58 km/h, a game ship)
const TURN := 0.32              # rad/s at full rudder and speed
const SEA_Y := -0.323
const MIN_D := 38.0             # metres out from the shore it may come (draft ~2.4 m)
const EDGE_X := 4300.0
const EDGE_Z := 3000.0

var main: Node
var player: CharacterBody3D
var sea: Node
var model: Node3D
var heading := 0.0              # yaw; forward = (sin, 0, cos)
var speed := 0.0
var sails := 0.0                # 0 anchored .. 1 full sails
var piloting := false
var home_pos := Vector3.ZERO
var home_heading := 0.0
var _pos := Vector3.ZERO        # the ship's spot on the water (without the bobbing)
var _turn := 0.0
var _warn := 0.0
var _hud: Label
var _wheel: Node3D
var _spring_len := 6.0
var sailed := 0.0               # tests: metres sailed
var ship_name := "The ship"
var tint := Color.WHITE         # 2026-12-19 (late): the second ship is tinted so you can tell them apart
var anchored := true            # moored / at anchor: no sailing, no drift
var braking := false
var drift := Vector3.ZERO       # what the wind does to her (m/s, added to her own way)
var follow := {}                # somebody else sails her: their record from the database (shipsync.gd)
var turning := 0.0              # rad/s, for that record
const BRAKE := 7.0              # m/s² taken off while the brake is held (sails stay as they are)
const WIND_PUSH := 3.2          # m/s of sideways / backward drift in a full wind (weather.wind = 1)


func setup(m: Node, p: CharacterBody3D, s: Node, at: Vector3, face: float) -> void:
	main = m
	player = p
	sea = s
	name = "Ship"
	sync_to_physics = true
	collision_layer = 1
	collision_mask = 0
	home_pos = at
	home_heading = face
	_pos = at
	heading = face
	model = (load("res://world/sea/pirate_ship.glb") as PackedScene).instantiate()
	model.scale = Vector3.ONE * SCALE
	add_child(model)
	if tint != Color.WHITE:
		for mi in model.find_children("*", "MeshInstance3D", true, false):
			var m3 := mi as MeshInstance3D
			for si in m3.mesh.get_surface_count():
				var mat := m3.get_active_material(si)
				if mat is StandardMaterial3D:
					var d := (mat as StandardMaterial3D).duplicate() as StandardMaterial3D
					d.albedo_color = d.albedo_color * tint
					m3.set_surface_override_material(si, d)
	_build_name_board()
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var faces: PackedVector3Array = (mi as MeshInstance3D).mesh.get_faces()
		var xf: Transform3D = Transform3D(Basis.from_scale(Vector3.ONE * SCALE)) * (mi as MeshInstance3D).transform
		for i in faces.size():
			faces[i] = xf * faces[i]
		var shape := ConcavePolygonShape3D.new()
		shape.set_faces(faces)
		var cs := CollisionShape3D.new()
		cs.shape = shape
		add_child(cs)
	_build_wheel()
	player.spring.add_excluded_object(get_rid())      # the sails must not pull the camera in
	_place(0.0)
	_build_hud()


## her name on the stern (only readable up close)
func _build_name_board() -> void:
	var l := Label3D.new()
	l.text = ship_name.to_upper()
	l.font_size = 64
	l.pixel_size = 0.012
	l.outline_size = 10
	l.modulate = Color(1.0, 0.88, 0.5)
	l.position = Vector3(0.0, DECK * SCALE + 1.4, HELM.z * SCALE - 2.6)
	l.rotation.y = PI
	l.visibility_range_end = 40.0
	add_child(l)


## a ship's wheel at the helm (the model has none)
func _build_wheel() -> void:
	_wheel = Node3D.new()
	_wheel.name = "Wheel"
	add_child(_wheel)
	_wheel.position = Vector3(0.0, DECK * SCALE + 1.25, HELM.z * SCALE + 0.9)
	var wood := StandardMaterial3D.new()
	wood.albedo_color = Color(0.42, 0.26, 0.13)
	wood.roughness = 0.6
	var brass := StandardMaterial3D.new()
	brass.albedo_color = Color(0.85, 0.66, 0.25)
	brass.metallic = 0.8
	brass.roughness = 0.35
	var ring := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = 0.48
	tm.outer_radius = 0.56
	tm.material = wood
	ring.mesh = tm
	ring.rotation.x = PI * 0.5
	_wheel.add_child(ring)
	for i in 8:
		var spoke := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.025
		cm.bottom_radius = 0.035
		cm.height = 1.35
		cm.material = wood
		spoke.mesh = cm
		spoke.rotation.z = i * PI / 4.0
		_wheel.add_child(spoke)
	var hub := MeshInstance3D.new()
	var hm := CylinderMesh.new()
	hm.top_radius = 0.09
	hm.bottom_radius = 0.09
	hm.height = 0.16
	hm.material = brass
	hub.mesh = hm
	hub.rotation.x = PI * 0.5
	_wheel.add_child(hub)
	var stand := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.22, 1.25, 0.22)
	bm.material = wood
	stand.mesh = bm
	stand.position = Vector3(0, -0.62, 0.18)
	_wheel.add_child(stand)


func _build_hud() -> void:
	_hud = Label.new()
	_hud.name = "ShipHUD"
	_hud.add_theme_font_size_override("font_size", 17)
	_hud.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
	_hud.add_theme_constant_override("outline_size", 8)
	_hud.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)        # above the "press E" pills, clear of the toasts
	_hud.offset_left = -300
	_hud.offset_right = 300
	_hud.offset_top = -150
	_hud.offset_bottom = -124
	_hud.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_hud.visible = false
	main.hud.add_child(_hud)


## lying at her place by Samfya Pier (within r metres)
func at_home(r := 3.0) -> bool:
	return Vector2(_pos.x - home_pos.x, _pos.z - home_pos.z).length() < r


func forward() -> Vector3:
	return Vector3(sin(heading), 0.0, cos(heading))


## a safe spot on the main deck (for boarding, climbing aboard, rescues)
func deck_spot() -> Vector3:
	return to_global(Vector3(1.4, DECK * SCALE + 0.4, -1.5))


func helm_spot() -> Vector3:
	return to_global(HELM * SCALE + Vector3(0, 0.05, 0))


## is p standing on this ship's deck?
func has_on_deck(p: Vector3) -> bool:
	var l := to_local(p)
	return absf(l.x) < 4.2 and l.z > -9.5 and l.z < 9.5 and l.y > DECK * SCALE - 1.2 and l.y < DECK * SCALE + 4.5


## who steers her, for everybody online (null in tools without a network part)
func _sync() -> Node:
	return main.friends.ships if main.get("friends") else null


## puts her somewhere else with everybody who stands on her deck
func put(p: Vector3, face: float) -> void:
	var with: bool = player_aboard()
	var local := to_local(player.global_position)
	var dy := angle_difference(heading, face)
	_pos = p
	heading = face
	_place(0.0)
	force_update_transform()
	if with:
		player.global_position = global_transform * local + Vector3(0, 0.1, 0)
		player.velocity = Vector3.ZERO
		player.yaw += dy
		player.body.rotation.y += dy


## the state in a record, exactly (my own ship after a restart)
func adopt(r: Dictionary) -> void:
	sails = float(r.get("sl", 0)) / 100.0
	anchored = int(r.get("an", 0)) == 1
	speed = 0.0
	put(Vector3(float(r.x) / 100.0, 0.0, float(r.z) / 100.0), float(r.h) / 1000.0)


## somebody else sails her: from their last word on, straight ahead by her speed and turn, and gently toward where that says she is
func _follow(dt: float) -> void:
	var r := follow
	var a := clampf((Net.server_now() - float(r.t)) / 1000.0, 0.0, 4.0)
	var v := float(r.v) / 100.0
	var w := float(r.get("w", 0)) / 1000.0
	var h0 := float(r.h) / 1000.0
	var hm := h0 + w * a * 0.5
	var goal := Vector3(float(r.x) / 100.0, 0.0, float(r.z) / 100.0) + Vector3(sin(hm), 0.0, cos(hm)) * v * a
	sails = float(r.get("sl", 0)) / 100.0
	anchored = int(r.get("an", 0)) == 1
	drift = Vector3.ZERO
	if Vector2(goal.x - _pos.x, goal.z - _pos.z).length() > 60.0:
		speed = v
		put(goal, h0 + w * a)
		return
	speed = move_toward(speed, v, 4.0 * dt)
	turning = w
	_turn = lerpf(_turn, clampf(w / TURN, -1.0, 1.0), 1.0 - exp(-3.0 * dt))
	var k := 1.0 - exp(-2.0 * dt)
	var going := a < 4.0
	heading = lerp_angle(heading + (w * dt if going else 0.0), h0 + w * a, k)
	_pos = (_pos + (forward() * speed * dt if going else Vector3.ZERO)).lerp(goal, k)


func take_helm() -> void:
	if _sync() and not _sync().may_take(self):
		return
	anchored = false
	piloting = true
	player.piloting = true
	_spring_len = player.spring.spring_length
	player.spring.spring_length = 20.0
	player.pitch = -0.28
	player.yaw = heading + PI
	_hud.visible = true
	main.hud.toast("At the helm: W / S sails · A / D turn · Space brake · E let go (she keeps going)", 4.5)
	_brake_label(true)
	if _sync():
		_sync().took(self)


func leave_helm(quiet := false) -> void:
	if not piloting:
		return
	piloting = false
	player.piloting = false
	player.spring.spring_length = _spring_len
	_brake_label(false)
	player.teleport(helm_spot() + Vector3(0, 0.3, 0), player.yaw, true)
	if quiet:
		return
	if _sync():
		_sync().let_go(self)
	if speed > 0.5 or sails > 0.02:
		main.hud.toast("You let go of the wheel. She holds her course at %d km/h. \"Drop anchor\" on deck stops her." % int(round(speed * 3.6)), 3.5)
	else:
		main.hud.toast("You let go of the wheel.", 2.0)


## stop her where she is (on deck, or when you leave the ship)
func drop_anchor() -> void:
	if not moor():
		return
	if main and main.hud:
		main.hud.toast("⚓ Anchor down. She'll stop in a few metres.", 2.5)


## anchor down, if nobody else is sailing her
func moor() -> bool:
	if _sync() and not _sync().may_take(self):
		return false
	sails = 0.0
	anchored = true
	if _sync():
		_sync().let_go(self)
	return true


## you step off: she waits for you, unless friends of yours are still on board
func left_behind() -> void:
	var y := _sync()
	if y and (y.captain(y.id_of(self)) != "" or main.remote.names_online().any(func(o): return o.s == y.id_of(self))):
		return
	moor()


## the phone JUMP button turns into BRAKE at the wheel
func _brake_label(on: bool) -> void:
	var b = main.hud.get("_jump_b") if main and main.hud else null
	if b is Button:
		(b as Button).text = "BRAKE" if on else "JUMP"


## back to the pier (a fade): Shift+E at the wheel
func sail_home() -> void:
	var go := func():
		var steering := piloting
		go_home()
		anchored = not steering
		if piloting:
			player.global_position = helm_spot()
		main.hud.toast("%s is home again at Samfya Pier." % ship_name, 2.5)
	if main.hud.has_method("fade") and DisplayServer.get_name() != "headless":
		main.hud.fade(go)
	else:
		go.call()


func go_home() -> void:
	speed = 0.0
	sails = 0.0
	drift = Vector3.ZERO
	anchored = true
	follow = {}
	put(home_pos, home_heading)


const Beat := preload("res://scripts/beat.gd")
var _beat := Beat.new()
func _physics_process(delta: float) -> void:
	if main == null:
		return
	if not piloting and absf(player.global_position.x - _pos.x) + absf(player.global_position.z - _pos.z) > 45.0:
		delta = _beat.due(delta)                       # nobody near her: once per picture
		if delta <= 0.0:
			return
	if not follow.is_empty() and not piloting:
		braking = false
		_follow(delta)
		_place(delta)
		_show_state(0.0, 0.0)
		return
	var steer := 0.0
	braking = false
	if piloting:
		var typing: bool = main.typing() or get_viewport().gui_get_focus_owner() is LineEdit
		var up: bool = Input.is_action_pressed("move_forward") or player.touch_move.y < -0.45
		var down: bool = Input.is_action_pressed("move_back") or player.touch_move.y > 0.45
		if not typing:
			sails = clampf(sails + (0.45 if up else 0.0) * delta - (0.6 if down else 0.0) * delta, 0.0, 1.0)
			steer = Input.get_axis("move_right", "move_left")
			if absf(player.touch_move.x) > 0.2:
				steer = -player.touch_move.x
			braking = Input.is_action_pressed("jump") or Input.is_action_pressed("brake") or player.touch_rise
	# the wind (weather.gd): wind_dir is (x, z), wind 0..1
	var wv := Vector3.ZERO
	var w_amt := 0.0
	if main.get("weather") and main.weather:
		var wd: Vector2 = main.weather.wind_dir
		w_amt = clampf(float(main.weather.wind), 0.0, 1.0)
		wv = Vector3(wd.x, 0.0, wd.y)
	var with_wind := forward().dot(wv)          # +1 wind from behind, -1 head wind
	if anchored:
		sails = 0.0
	# her own way through the water: the sails, a bit more with the wind behind, less into it
	var want := sails * MAX_SPEED * (1.0 + 0.18 * with_wind * w_amt)
	if braking:
		speed = move_toward(speed, 0.0, BRAKE * delta)
	elif anchored:
		speed = move_toward(speed, 0.0, 5.0 * delta)
	else:
		# momentum: she only gains way slowly and loses it even more slowly (water drag)
		speed = move_toward(speed, want, (2.0 if want > speed else 0.9) * delta)
	# the wind drift: across her and against her, never at anchor; brakes fight it too
	var drift_want := Vector3.ZERO
	if not anchored:
		var across := wv - forward() * with_wind          # the part of the wind across the hull
		drift_want = (across * 0.8 + forward() * minf(with_wind, 0.0) * 0.7) * WIND_PUSH * w_amt * (0.35 if braking else 1.0)
		drift_want *= 0.5 + 0.5 * sails                   # more canvas up, more for the wind to push
	drift = drift.lerp(drift_want, 1.0 - exp(-0.6 * delta))
	_turn = lerpf(_turn, steer, 1.0 - exp(-3.0 * delta))
	turning = _turn * TURN * clampf(speed / 6.0, 0.25, 1.0) * (1.0 if speed > 0.3 or piloting else 0.0)
	heading += turning * delta
	var next := _pos + (forward() * speed + drift) * delta
	var why := _blocked(next)
	if why != "":
		var no_drift := _pos + forward() * speed * delta      # the wind pushes her toward something: hold her off, keep her way
		if _blocked(no_drift) == "":
			next = no_drift
			drift = Vector3.ZERO
			why = ""
	if why != "":
		speed = 0.0
		drift = Vector3.ZERO
		if not piloting:
			sails = 0.0
		_warn -= delta
		if _warn <= 0.0 and main.hud and (piloting or player_aboard()):
			_warn = 4.0
			main.hud.toast(why, 3.0)
	else:
		sailed += _pos.distance_to(next)
		_pos = next
	_place(delta)
	if piloting:
		player.global_position = helm_spot()
		player.body.rotation.y = heading + PI
		player.velocity = Vector3.ZERO
	_show_state(w_amt, with_wind)


func _show_state(w_amt: float, with_wind: float) -> void:
	var aboard := player_aboard()
	_hud.visible = piloting or (aboard and (speed > 0.3 or drift.length() > 0.3))
	if _hud.visible:
		var dist: float = _pos.x - sea.sea_x(_pos.z)
		var compass: String = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][int(round(fposmod(heading, TAU) / (TAU / 8.0))) % 8]     # +Z is north, +X east
		var wind_txt := ""
		if w_amt > 0.15:
			wind_txt = "  ·  wind %s" % ("behind" if with_wind > 0.5 else ("ahead" if with_wind < -0.5 else "across"))
		var state := "⚓ at anchor" if anchored else ("🛑 BRAKING" if braking else ("⛵ sails %d%%" % int(round(sails * 100.0)) if sails > 0.02 else "sails down, drifting"))
		_hud.text = "%s  ·  %d km/h  ·  heading %s%s  ·  %s%s" % [
			state, int(round((forward() * speed + drift).length() * 3.6)), compass, wind_txt,
			("%.1f km from shore" % (dist / 1000.0)) if dist > 0.0 else "at the shore",
			"" if piloting else ("  ·  %s at the wheel" % _sync().captain_name(_sync().id_of(self)) if _sync() and _sync().captain(_sync().id_of(self)) != "" else "  ·  nobody at the wheel")]


func player_aboard() -> bool:
	return player != null and has_on_deck(player.global_position)


## why the ship can't go to p ("" = it can)
func _blocked(p: Vector3) -> String:
	var d: float = p.x - sea.sea_x(p.z)
	if d < MIN_D and absf(p.z) < 640.0:
		return "Too shallow here: the ship would run aground. Turn her around."
	if d < 440.0 and absf(p.z) > 600.0:
		return "Rocks and reefs off the land's end. Steer back out to sea."
	if p.x > EDGE_X or absf(p.z) > EDGE_Z:
		return "Beyond here the sea is wild and endless. Turn back, captain."
	if sea.pier_hit(p, 9.0):
		return "Careful, the pier!"
	if main.get("oceanarium") and main.oceanarium.blocks(p):
		return "Careful, the Oceanarium! Press E at its pier to go ashore."
	if main.get("fleet"):                                     # 2026-12-24: the cruise terminal and the big ships
		var big: String = main.fleet.blocks(p)
		if big != "" and main.fleet.blocks(_pos) == "":
			return big
	for o in sea.get("ships") if sea.get("ships") else []:
		if o != self and Vector2(p.x - o._pos.x, p.z - o._pos.z).length() < 13.0 and Vector2(p.x - o._pos.x, p.z - o._pos.z).length() < Vector2(_pos.x - o._pos.x, _pos.z - o._pos.z).length():
			return "Careful, %s is right there!" % o.ship_name
	return ""


## puts the ship on the water: on the waves, pitching and rolling with them, leaning into turns
func _place(_delta: float) -> void:
	var f := forward()
	var bow := _pos + f * 8.0
	var stern := _pos - f * 8.0
	var side := Vector3(f.z, 0, -f.x) * 3.0
	var w: Node = main.water
	var hb: float = w.wave_at(bow) if w else 0.0
	var hs: float = w.wave_at(stern) if w else 0.0
	var hl: float = w.wave_at(_pos + side) if w else 0.0
	var hr: float = w.wave_at(_pos - side) if w else 0.0
	var y := SEA_Y - WATERLINE * SCALE + (hb + hs + hl + hr) * 0.25 * 0.7
	var t := Time.get_ticks_msec() / 1000.0
	var pitch := atan2(hs - hb, 16.0) * 0.8 + sin(t * 0.7) * 0.006
	var roll := atan2(hl - hr, 6.0) * 0.8 + sin(t * 0.53 + 1.0) * 0.012 - _turn * clampf(speed / MAX_SPEED, 0.0, 1.0) * 0.06
	var b := Basis(Vector3.UP, heading) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.FORWARD, roll)
	global_transform = Transform3D(b, Vector3(_pos.x, y, _pos.z))
	if _wheel:
		_wheel.rotation.z = -_turn * 2.4
