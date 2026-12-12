extends Control
## G5 on screen (port of the account parts of public/accounts.js):
##   top bar   "Sign in" (offline) or "● Name" (online, green) -> the Account panel; "Chat" when online
##   Account   Continue with Google · Play as guest · Paste code (phones) · who you are, owner badge, who is online, Sign out
##   Who are you?   the first time an account comes online: a name (and the owner's main character / the Villa as home)
##   Chat      Enter (or the Chat button) opens a line at the top; the last lines stay at the left for 15 s
## The game behind keeps running: you can walk while the panel is open.

const GOLD := Color(0.98, 0.78, 0.25)
const GREEN := Color(0.45, 0.92, 0.6)
const INK := Color(0.04, 0.07, 0.14, 0.94)

var main: Node
var hud: CanvasLayer
var game_ui: Control
var acct_b: Button
var chat_b: Button
var panel: PanelContainer
var body: VBoxContainer
var stat: Label
var chat_bar: PanelContainer
var chat_in: LineEdit
var chat_log: VBoxContainer
var _first := false
var _online_t := 0.0


func setup(m: Node, h: CanvasLayer) -> void:
	main = m
	hud = h
	game_ui = m.game.ui
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	acct_b = game_ui._pill("Sign in", Color.WHITE)
	acct_b.pressed.connect(toggle)
	hud.top.add_child(acct_b)
	chat_b = game_ui._pill("Chat", Color.WHITE)
	chat_b.pressed.connect(open_chat)
	chat_b.visible = false
	hud.top.add_child(chat_b)
	panel = game_ui._panel(440)
	panel.set_anchors_preset(Control.PRESET_CENTER)
	panel.grow_horizontal = Control.GROW_DIRECTION_BOTH
	panel.grow_vertical = Control.GROW_DIRECTION_BOTH
	add_child(panel)
	body = VBoxContainer.new()
	body.add_theme_constant_override("separation", 8)
	panel.add_child(body)
	hud.modals.append(panel)
	# chat line (top centre, away from the joystick)
	chat_bar = game_ui._panel(520)
	chat_bar.set_anchors_preset(Control.PRESET_CENTER_TOP)
	chat_bar.grow_horizontal = Control.GROW_DIRECTION_BOTH
	chat_bar.offset_top = 56
	chat_bar.offset_bottom = 56
	add_child(chat_bar)
	var row := HBoxContainer.new()
	chat_bar.add_child(row)
	chat_in = LineEdit.new()
	chat_in.placeholder_text = "Say something to everyone online…"
	chat_in.max_length = 120
	chat_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	chat_in.text_submitted.connect(_send)
	row.add_child(chat_in)
	row.add_child(game_ui._btn("Send", func(): _send(chat_in.text)))
	row.add_child(game_ui._close_x(close_chat))
	hud.modals.append(chat_bar)
	chat_log = VBoxContainer.new()
	chat_log.position = Vector2(14, 104)
	chat_log.custom_minimum_size = Vector2(420, 0)
	chat_log.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chat_log.add_theme_constant_override("separation", 2)
	add_child(chat_log)
	Net.user_changed.connect(_refresh)
	Net.status_changed.connect(func(_t): _refresh())
	Net.profiles_changed.connect(_on_profiles)
	Net.chat_received.connect(_on_chat)


func toggle() -> void:
	if panel.visible:
		panel.visible = false
	else:
		open()


func open() -> void:
	game_ui.close_sheet()
	game_ui.close_talk()
	panel.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_paint()


func _on_profiles() -> void:
	if Net.signed_in() and Net.profile_loaded and not Net.profile_valid(Net.profile) and not _first:
		_first = true                       # a new account: who are you?
		open()
	elif panel.visible:
		_paint()
	_refresh()


func _refresh_bar() -> void:
	if not is_instance_valid(acct_b):
		return
	var on: bool = Net.signed_in()
	var nm := String(Net.profile.get("name", Net.user.get("name", ""))) if on else ""
	var back := String(Net.remembered.get("name", "")) if not on else ""       # signing back in: keep showing who you are
	if back == "" and not on and not Net.remembered.is_empty():
		back = "You"
	acct_b.text = ("● " + (nm if nm != "" else "Online")) if on and Net.online else ("◌ Connecting" if on else ("◌ " + back if back != "" else "Sign in"))
	acct_b.add_theme_color_override("font_color", GREEN if on and Net.online else Color.WHITE)
	acct_b.add_theme_color_override("font_hover_color", GREEN if on and Net.online else Color.WHITE)
	chat_b.visible = on and not Net.profile.is_empty()


func _refresh() -> void:
	_refresh_bar()
	if panel.visible:
		_paint()


func _clear() -> void:
	for c in body.get_children():
		c.queue_free()


func _paint() -> void:
	var f := get_viewport().gui_get_focus_owner()
	if f is LineEdit and body.is_ancestor_of(f):
		return                                 # never rebuild under someone typing their name
	_clear()
	var head := HBoxContainer.new()
	body.add_child(head)
	var t: Label = game_ui._label("Account", 20, GOLD)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	head.add_child(game_ui._close_x(func(): panel.visible = false))
	stat = game_ui._label(Net.status_text, 13, Color(1, 1, 1, 0.75), true)
	body.add_child(stat)
	if not Net.signed_in() and not Net.remembered.is_empty():
		body.add_child(game_ui._label("Signing you back in as %s. Nothing to do: it happens by itself as soon as Google answers." % String(Net.remembered.get("email", "")) if String(Net.remembered.get("email", "")) != "" else "Signing your guest account back in…", 13, Color.WHITE, true))
		body.add_child(game_ui._btn("Try again now", Net.retry_now, false))
		return
	if not Net.signed_in():
		body.add_child(game_ui._label("Sign in with the same Google account you use on chiloz-world.web.app, and everyone online sees you here, on the web and in the app. Two different Google accounts on two devices = you can meet yourself.", 13, Color.WHITE, true))
		body.add_child(game_ui._btn("Continue with Google", Net.sign_in_google))
		body.add_child(game_ui._btn("Play as guest", Net.sign_in_guest, false))
		body.add_child(game_ui._btn("Paste sign-in code", func(): Net.sign_in_code(DisplayServer.clipboard_get()), false))
		body.add_child(game_ui._label("On a phone: after Google, tap \"Copy sign-in code\" on the page, come back and tap Paste.", 12, Color(1, 1, 1, 0.55), true))
		return
	var u: Dictionary = Net.user
	var who := (String(u.email) if u.email != "" else "Guest account") + ((" · owner (%s)" % u.owner.capitalize()) if u.owner != "" else "")
	body.add_child(game_ui._label(who, 14, GOLD if u.owner != "" else Color.WHITE, true))
	if not Net.profile_loaded:
		body.add_child(game_ui._label("Loading your profile…", 13, Color(1, 1, 1, 0.6)))
	else:
		_paint_profile()
	if not Net.profile.is_empty():
		var names: Array = main.remote.names_online()
		body.add_child(game_ui._label("Online now (%d other%s)" % [names.size(), "" if names.size() == 1 else "s"], 13, Color(1, 1, 1, 0.8)))
		var p: Vector3 = main.player.global_position
		for o in names.slice(0, 8):
			body.add_child(game_ui._label("  • %s · %s" % [o.name, GameData.where(p.x, p.z, o.pos.x, o.pos.z)], 13, Color(0.55, 0.95, 1.0)))
		if names.is_empty():
			body.add_child(game_ui._label("  Nobody else right now. Open the web game with another Google account to meet yourself.", 12, Color(1, 1, 1, 0.55), true))
	body.add_child(game_ui._btn("Sign out", _sign_out, false))


func _paint_profile() -> void:
	var p: Dictionary = Net.profile
	var first := not Net.profile_valid(p)
	body.add_child(game_ui._label("Who are you?" if first else "Your profile", 16, Color.WHITE))
	var row := HBoxContainer.new()
	row.add_child(game_ui._label("Name ", 14))
	var name_in := LineEdit.new()
	name_in.max_length = 20
	name_in.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_in.text = String(p.get("name", Net.user.get("name", "")))
	if name_in.text == "":
		name_in.text = String(ChilozCharacter.roster().get(Settings.character, {}).get("name", "Friend"))
	row.add_child(name_in)
	body.add_child(row)
	var ch := _char_for_profile()
	body.add_child(game_ui._label("Character: %s%s. Change it in Settings → Character; everyone sees the change." % [ChilozCharacter.roster()[ch].name, " (your main character)" if ch in ["penguin", "bunny"] else ""], 12, Color(1, 1, 1, 0.65), true))
	var house := String(p.get("house", "main" if Net.user.owner != "" else "home-0"))
	body.add_child(game_ui._label("Home: " + ("The Villa" if house == "main" else house.replace("-", " ").capitalize()) + " (pick another on the web game's profile).", 12, Color(1, 1, 1, 0.65), true))
	body.add_child(game_ui._btn("Go online" if first else "Save", _save.bind(name_in, ch, house, first)))


func _save(name_in: LineEdit, ch: String, house: String, first: bool) -> void:
	name_in.release_focus()
	var p: Vector3 = main.player.global_position
	Net.save_profile({"name": name_in.text, "char": ch, "house": house, "lastX": p.x, "lastZ": p.z}, _saved.bind(first))


func _saved(ok: bool, first: bool) -> void:
	if ok and first:
		panel.visible = false
		hud.toast("You are online. Everyone in Kopala can see you now.", 4.0)


## the character this account may wear online: what you play now if allowed, else your main one, else a resident
func _char_for_profile() -> String:
	if Net.char_ok(Settings.character):
		return Settings.character
	if Net.user.owner != "":
		return Net.user.owner
	var p: Dictionary = Net.profile
	var c := Net.local_id(String(p.get("char", "")))
	return c if Net.char_ok(c) else "penguin-m-01"


func _sign_out() -> void:
	Net.sign_out()
	_first = false
	_paint()


# ------------------------------------------------------------------ chat
func open_chat() -> void:
	if not Net.signed_in() or Net.profile.is_empty():
		open()
		return
	chat_bar.visible = true
	chat_in.text = ""
	chat_in.grab_focus()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func close_chat() -> void:
	chat_bar.visible = false
	chat_in.release_focus()


func _send(t: String) -> void:
	if Net.send_chat(t):
		chat_in.text = ""
	close_chat()


func _on_chat(m: Dictionary) -> void:
	var mine: bool = m.uid == Net.user.get("uid", "")
	var l: Label = game_ui._label("%s: %s" % [m.name, m.text], 14, GOLD if mine else Color.WHITE, true)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	l.add_theme_constant_override("outline_size", 5)
	chat_log.add_child(l)
	while chat_log.get_child_count() > 6:
		chat_log.get_child(0).free()
	get_tree().create_timer(15.0).timeout.connect(_fade_line.bind(l))
	if not mine:
		main.remote.say(m.uid, m.text)


func _fade_line(l: Label) -> void:
	if is_instance_valid(l):
		l.queue_free()


func typing() -> bool:
	return chat_bar.visible and chat_in.has_focus()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_ENTER or event.keycode == KEY_KP_ENTER) and not chat_bar.visible:
		open_chat()
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") and panel.visible:
		panel.visible = false
		get_viewport().set_input_as_handled()


func _process(dt: float) -> void:
	_online_t -= dt
	if _online_t <= 0.0:
		_online_t = 1.0
		_refresh_bar()
