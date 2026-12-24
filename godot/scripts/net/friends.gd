extends Node
## 2026-12-24 JOIN A FRIEND (job 2). `list()` is the "Online now" list of the Travel popup, `join(uid)` takes you there: first the place is
## loaded (a ship's deck, a sky isle, the halls under the sea, a floor of a tower, a house, the cave), then you are put on solid ground
## 1.5 m beside them, looking at them. `invite()` shows everybody else a small card with a Join button.
## Private places (the Villa for strangers, the owners' floor) can't be joined, and Settings has "Friends can join me".

const Places := preload("res://scripts/net/whereabouts.gd")
const Sync := preload("res://scripts/net/shipsync.gd")

var main: Node
var places: Places
var ships: Sync
var busy := false
var joined := 0                  # tests
var _invited := -99.0
var _seen := {}                  # uid -> the time of the last invitation I showed
var _card: PanelContainer
var _card_uid := ""


func setup(m: Node) -> void:
	main = m
	name = "Friends"
	places = Places.new(m)
	ships = Sync.new()
	add_child(ships)
	ships.setup(m)
	Net.invited.connect(_on_invite)


## everybody online: {uid, name, pos, place: {...}, can: "" or why not}
func list() -> Array:
	var out := []
	for o in main.remote.names_online():
		var pl := places.of(o.pos, o.s)
		var can := ""
		if pl.private and Net.user.get("owner", "") == "":
			can = "private"
		elif not o.j:
			can = "does not want visitors now"
		out.append({"uid": o.uid, "name": o.name, "pos": o.pos, "place": pl, "can": can})
	return out


func find(uid: String) -> Dictionary:
	for o in list():
		if o.uid == uid:
			return o
	return {}


func _lifts() -> Array:
	return [main.tower.lift, main.fin.lift if main.fin else null, main.oceanarium.lift if main.oceanarium else null].filter(func(l): return l != null)


func join(uid: String) -> bool:
	var o := find(uid)
	if o.is_empty():
		main.hud.toast("They are not online any more.", 3.0)
		return false
	if o.can != "":
		main.hud.toast("%s is %s." % [o.name, "in a private place" if o.can == "private" else "not taking visitors right now"], 3.0)
		return false
	if busy:
		return false
	if _lifts().any(func(l): return l.busy):
		main.hud.toast("First out of the lift, then to %s." % o.name, 3.0)
		return false
	busy = true
	main.hud._remember_back()
	var good := [false]
	var go := func(): good[0] = await _bring(uid)
	if DisplayServer.get_name() == "headless":
		await go.call()
	else:
		await main.hud.fade(go)
	busy = false
	main.hud.toast("You are with %s, %s." % [o.name, o.place.name] if good[0] else "Could not get to %s just now. Try again in a moment." % o.name, 3.5)
	if good[0]:
		joined += 1
	return good[0]


func _steps(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## load the place, then stand beside them
func _bring(uid: String) -> bool:
	var P: CharacterBody3D = main.player
	var back := P.global_position
	main.fleet._leave_wheels()                                     # both kinds of ship
	P.set_physics_process(false)                                  # nobody falls while the floor is on its way
	P.velocity = Vector3.ZERO
	var o := find(uid)
	var good: bool = not o.is_empty() and o.can == ""
	if good:
		_leave_here(o.place.kind)
		P.global_position = o.pos + Vector3(0, 2, 0)                 # things load by how far the camera is
		good = await _load_place(o)
	if good:
		good = false
		for i in 3:                                             # they may have moved while it loaded
			o = find(uid)
			if o.is_empty():
				break
			if _stand(o):
				good = true
				break
			await _steps(20)
	P.set_physics_process(true)
	if not good:
		P.teleport(back, P.yaw, true)
	return good


## the rooms I am in now are closed behind me
func _leave_here(kind: String) -> void:
	if kind != "tower" and main.tower.level >= 0:
		main.tower.level = -1
		main.tower._release()
	if kind != "fin" and main.fin and main.fin.at != 0:
		main.fin.lift.arrive.call(0)
	if kind != "below" and main.oceanarium and main.oceanarium.at == 1:
		main.oceanarium._arrive(0)
	if kind != "home" and main.homes.inside != null:
		main.homes.inside = null
		main.homes._free_room()


func _load_place(o: Dictionary) -> bool:
	var pl: Dictionary = o.place
	var P: CharacterBody3D = main.player
	if pl.kind != "liner":                                        # I left the liner this way, I did not fall off her
		main.fleet.on = null
		if main.fleet.last and main.fleet._hull_dist(main.fleet.last, o.pos, 0.0).x > 250.0:
			main.fleet.last = null
	match pl.kind:
		"liner":
			var s := places.ship(pl.id)
			s.now()
			await _steps(3)
			main.fleet.on = s
			main.fleet.last = s
			main.fleet._off = 0.0
		"sail":
			main.sea.cur = places.ship(pl.id)
		"isle":
			for isle in main.sea.isles.isles:
				if isle.name == pl.id:
					var t := 0.0
					while int(isle.state) != 2 and t < 40.0:
						main.sea.isles.want(isle)
						await get_tree().create_timer(0.1).timeout
						t += 0.1
					await _steps(4)
					return int(isle.state) == 2
			return false
		"oceanarium", "below":
			await main.oceanarium.open_up()
			if pl.kind == "below":
				main.oceanarium._arrive(1)
			await _steps(4)
		"tower":
			var n := int(pl.id)
			if not main.tower.may_be(n):
				return false
			main.tower.level = n
			main.tower._want(n)
			await _steps(3)
		"fin":
			main.fin.lift.arrive.call(int(pl.id))
			await _steps(3)
		"home":
			for h in main.homes.homes:
				if h.id == pl.id:
					main.homes._go_in(h)
			await _steps(3)
		"cave":
			main.story.cave._build()
			main.story.cave.inside = true
			main.story.cave._dark(true)
			await _steps(3)
	return true


## 1.5 m beside them on solid ground (or in the water when they swim), facing them; never on the other side of a wall
func _stand(o: Dictionary) -> bool:
	var P: CharacterBody3D = main.player
	var at: Vector3 = main.remote.where_now(o.uid)
	var space := P.get_world_3d().direct_space_state
	var cap: CollisionShape3D = P.get_node("Collision")
	var swim: bool = int(main.remote.R[o.uid].a) == 6
	for r in [1.5, 1.2, 2.0, 2.8]:
		for k in 12:
			var d := Vector3(sin(TAU * k / 12.0 + 0.4), 0, cos(TAU * k / 12.0 + 0.4)) * float(r)
			var p := at + d
			var chest := Vector3.UP * 0.9
			if not space.intersect_ray(PhysicsRayQueryParameters3D.create(at + chest, p + chest, 1)).is_empty():
				continue
			if swim:
				var top: float = main.water.surface_at(p)
				if is_nan(top) or top < p.y - 0.5:
					continue
			else:
				var hit := space.intersect_ray(PhysicsRayQueryParameters3D.create(p + Vector3.UP * 1.2, p + Vector3.DOWN * 3.0, 1))
				if hit.is_empty() or (hit.normal as Vector3).y < 0.7:
					continue
				p = hit.position + Vector3.UP * 0.06
				var q := PhysicsShapeQueryParameters3D.new()
				q.shape = cap.shape
				q.transform = Transform3D(Basis(), p + cap.position + Vector3.UP * 0.05)
				q.collision_mask = 1
				q.exclude = [P.get_rid()]
				if not space.intersect_shape(q, 1).is_empty():
					continue
			P.global_position = p
			P.velocity = Vector3.ZERO
			P.swimming = swim
			P._climb = 0.0
			P._ledge_t = -1.0
			P._last_safe = p
			P.yaw = atan2(d.x, d.z)                                  # looking at them
			P.body.rotation.y = P.yaw
			P.pitch = -0.15
			return true
	return false


# ------------------------------------------------------------------ inviting
func invite() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if not ships.live():
		main.hud.toast("Sign in first, then you can invite people.", 3.0)
		return
	if now - _invited < 20.0:
		main.hud.toast("Your invitation is on its way. Give them a moment.", 2.5)
		return
	if places.private(main.player.global_position):
		main.hud.toast("This is a private place. Invite them somewhere everybody may go.", 3.5)
		return
	_invited = now
	Net.send_invite()
	main.hud.toast("Invitation sent to everybody online.", 3.0)


func _on_invite(uid: String, nm: String, t: float) -> void:
	if uid == Net.user.get("uid", "") or Net.server_now() - t > 45000.0 or float(_seen.get(uid, 0)) >= t:
		return
	_seen[uid] = t
	var o := find(uid)
	if o.is_empty() or o.can != "":
		return
	_show(uid, "%s invites you: %s" % [nm.left(20), o.place.name])


func _show(uid: String, text: String) -> void:
	if _card:
		_card.queue_free()
	_card_uid = uid
	var ui: Node = main.game.ui
	_card = ui._panel(460)
	_card.name = "Invitation"
	_card.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_card.offset_top = 110
	main.netui.add_child(_card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_card.add_child(v)
	v.add_child(ui._label(text, 16, Color.WHITE, true))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	v.add_child(row)
	row.add_child(ui._btn("Join  (Y)", accept))
	row.add_child(ui._btn("Not now", close_card, false))
	_card.visible = true
	var c := _card
	get_tree().create_timer(30.0).timeout.connect(func(): if is_instance_valid(c) and c == _card: close_card())


var _t := 0.0
func _process(dt: float) -> void:                                 # the open Travel popup keeps up with people coming and going
	_t -= dt
	if _t <= 0.0 and main.hud._travel.visible:
		_t = 1.5
		main.hud._fill_online()


func close_card() -> void:
	if _card:
		_card.queue_free()
	_card = null
	_card_uid = ""


func accept() -> void:
	var u := _card_uid
	close_card()
	if u != "":
		join(u)


func _unhandled_key_input(e: InputEvent) -> void:
	if _card and e.is_action_pressed("join_friend") and not main.typing():
		accept()
