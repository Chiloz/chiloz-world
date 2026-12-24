extends Node
## Net (autoload): the app online, in the SAME Firebase project and database as the web game (port of public/net.js).
## Godot has no Firebase SDK, so this speaks Firebase's REST APIs:
##   sign-in   Google: the browser opens <web>/applogin (public/applogin.html), you pick a Google account there, and the page
##             hands the session back to the app on 127.0.0.1 (desktop) or as a code you paste (phones).
##             Guest: an anonymous account. Either way the app keeps only a refresh token, in user://chiloz/account.json.
##   tokens    securetoken.googleapis.com turns the refresh token into a 1-hour ID token; renewed every 50 minutes.
##   database  live listeners = FbStream (Server-Sent Events) on /players, /presence, /world, /chat/town;
##             writes = FbWriter (one kept-alive connection). Same paths, units and limits as database.rules.json.
## What REST cannot do: onDisconnect. So the app removes its presence when it closes, says "still here" every 10 s,
## and everybody (web and app) hides a player silent for 90 s.

signal user_changed
signal profiles_changed
signal presence_changed(uid: String, st)
signal chat_received(m: Dictionary)
signal world_changed
signal status_changed(text: String)
signal ship_changed(id: String, r)              # 2026-12-24: /ships, who steers what where (shipsync.gd)
signal invited(uid: String, name: String, t: float)
signal closing                                  # the last moment to write something

const CHAT_ZONE := "town"
const CHAT_KEEP_MS := 90000
const STALE_MS := 90000.0
const CAST_RE := "^(penguin|bunny)-[mf]-(0[1-9]|1[0-5])$"

var cfg := {}
var base_id := "https://identitytoolkit.googleapis.com"
var base_st := "https://securetoken.googleapis.com"
var db := ""
var account_file := "account"
var user := {}                 # {uid, name, email, verified, anon, owner: "penguin" | "bunny" | ""}; empty = signed out
var id_token := ""
var refresh := ""
var profile := {}              # my /players/<uid> record
var profile_loaded := false
var profiles := {}             # everybody's /players
var presence := {}             # uid -> {x, z, y, yaw, a, t} in metres / radians (others only)
var world := {}
var ships := {}                # id -> record
var offset_ms := 0.0
var status_text := "Offline"
var online := false            # streams live
var writer := FbWriter.new()
var streams := {}
var _token_t := 0.0
var _hb := 0.0
var _last_presence := {}
var _presence_sent_at := 0.0
var _have_offset := false
var _last_save := 0.0
var _cast := RegEx.new()
var _login: TCPServer
var _login_state := ""
var _login_port := 0
var _login_t := 0.0
var _quitting := false
var remembered := {}           # the saved account {refresh, uid, email, name}: who we are signing back in as
var _retry_t := -1.0           # > 0: try the saved account again in this many seconds (no connection at start)
var _retry_n := 0
var _session := false


func _ready() -> void:
	_cast.compile(CAST_RE)
	var f := FileAccess.open("res://data/firebase.json", FileAccess.READ)
	if f:
		cfg = JSON.parse_string(f.get_as_text())
		db = String(cfg.databaseURL)
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--netbase="):        # test hook: a local stand-in for Firebase (tools/godot/mockfirebase.mjs)
			var b := a.trim_prefix("--netbase=")
			base_id = b
			base_st = b
			db = b
		elif a.begins_with("--account="):      # a second copy of the app on one computer signs in as someone else
			account_file = "account-" + a.trim_prefix("--account=").validate_filename()
	get_tree().set_auto_accept_quit(false)
	_set_status("Offline")


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		quit_cleanly()


## remove my presence before the window closes (REST has no onDisconnect), then quit
func quit_cleanly() -> void:
	if _quitting:
		return
	_quitting = true
	if not user.is_empty() and id_token != "":
		closing.emit()
		writer.send(HTTPClient.METHOD_DELETE, _url("presence/" + user.uid))
		var t0 := Time.get_ticks_msec()
		while writer.busy() and Time.get_ticks_msec() - t0 < 1500:
			writer.poll(0.016)
			OS.delay_msec(16)
	get_tree().quit()


func _set_status(t: String) -> void:
	status_text = t
	status_changed.emit(t)


func signed_in() -> bool:
	return not user.is_empty()


func server_now() -> float:
	return Time.get_unix_time_from_system() * 1000.0 + offset_ms


func _url(path: String, query := "") -> String:
	return "%s/%s.json?auth=%s%s" % [db, path, id_token, ("&" + query) if query != "" else ""]


# ================================================================== sign-in
## Start of the game: sign back in with the saved account. It is NEVER forgotten because the network was down or slow:
## only Google saying the sign-in is really gone (revoked, expired, deleted) or the player pressing Sign out forgets it.
## Without a connection it keeps retrying (5 s, 10 s, 20 s ... every minute) and the Account button keeps the name.
func init_session() -> void:
	if _session:
		return
	_session = true
	var j = _load_account()
	if typeof(j) == TYPE_DICTIONARY and String(j.get("refresh", "")) != "":
		remembered = j
		_log("start: saved account %s (%s)" % [j.get("email", "guest"), String(j.get("uid", "")).left(6)])
		_try_saved()
	else:
		_log("start: no saved account")


func retry_now() -> void:
	_retry_t = -1.0
	_try_saved()


func _try_saved() -> void:
	if remembered.is_empty() or signed_in():
		return
	_set_status("Signing in as %s…" % String(remembered.get("name", remembered.get("email", "you"))) if String(remembered.get("name", remembered.get("email", ""))) != "" else "Signing in…")
	var ok: String = await _use_refresh(String(remembered.refresh))
	if ok == "retry":
		_retry_n += 1
		_retry_t = minf(5.0 * pow(2.0, _retry_n - 1), 60.0)
		_set_status("No connection to Google yet. Trying again in %d s…" % int(_retry_t))


## why a sign-in failed: "gone" = the saved sign-in is really dead (forget it), anything else = try again later
func _is_gone(j: Dictionary) -> bool:
	var m := String(j.get("error", {}).get("message", "")) if typeof(j.get("error")) == TYPE_DICTIONARY else String(j.get("error", ""))
	for k in ["TOKEN_EXPIRED", "INVALID_REFRESH_TOKEN", "USER_NOT_FOUND", "USER_DISABLED", "INVALID_ID_TOKEN"]:
		if m.contains(k):
			return true
	return false


func _log(line: String) -> void:
	print("[net] ", line)
	DirAccess.make_dir_recursive_absolute("user://chiloz")
	var path := "user://chiloz/net.log"
	var old := FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""
	var lines := old.split("\n", false)
	if lines.size() > 300:
		lines = lines.slice(lines.size() - 300)
	lines.append("%s  %s" % [Time.get_datetime_string_from_system(), line])
	var f := FileAccess.open(path, FileAccess.WRITE)
	if f:
		f.store_string("\n".join(lines) + "\n")


func _load_account():
	var f := FileAccess.open("user://chiloz/%s.json" % account_file, FileAccess.READ)
	return JSON.parse_string(f.get_as_text()) if f else null


func _save_account() -> void:
	DirAccess.make_dir_recursive_absolute("user://chiloz")
	var f := FileAccess.open("user://chiloz/%s.json" % account_file, FileAccess.WRITE)
	if f:
		var nm := String(profile.get("name", user.get("name", remembered.get("name", ""))))
		remembered = {"refresh": refresh, "uid": user.get("uid", ""), "email": user.get("email", ""), "name": nm}
		f.store_string(JSON.stringify(remembered))


func _http(url: String, body: String, form := false) -> Dictionary:
	var r := HTTPRequest.new()
	r.timeout = 20.0
	add_child(r)
	var h := ["Content-Type: " + ("application/x-www-form-urlencoded" if form else "application/json")]
	if r.request(url, h, HTTPClient.METHOD_POST, body) != OK:
		r.queue_free()
		return {"code": 0, "json": {}}
	var res: Array = await r.request_completed
	r.queue_free()
	var j = JSON.parse_string((res[3] as PackedByteArray).get_string_from_utf8())
	return {"code": int(res[1]), "json": j if typeof(j) == TYPE_DICTIONARY else {}}


func _err(j: Dictionary) -> String:
	var m := String(j.get("error", {}).get("message", "")) if typeof(j.get("error")) == TYPE_DICTIONARY else String(j.get("error", ""))
	if m.contains("ADMIN_ONLY_OPERATION") or m.contains("OPERATION_NOT_ALLOWED"):
		return "That sign-in method is switched off in the Firebase console."
	if m.contains("TOKEN_EXPIRED") or m.contains("INVALID_REFRESH_TOKEN") or m.contains("USER_NOT_FOUND"):
		return "That sign-in has expired. Please sign in again."
	return m if m != "" else "No connection to Google right now."


## refresh token -> ID token -> who I am. Returns "ok", "retry" (no network, timeout, Google busy) or "gone".
func _use_refresh(rt: String) -> String:
	var r := await _http("%s/v1/token?key=%s" % [base_st, cfg.apiKey], "grant_type=refresh_token&refresh_token=" + rt.uri_encode(), true)
	if r.code != 200:
		var why := _err(r.json)
		_log("refresh failed: HTTP %d %s" % [r.code, JSON.stringify(r.json).left(300)])
		if r.code == 400 and _is_gone(r.json):
			_set_status(why)
			_log("the saved sign-in is gone: forgetting it")
			sign_out()
			return "gone"
		if not signed_in():
			_set_status(why)
		return "retry"
	id_token = String(r.json.id_token)
	refresh = String(r.json.refresh_token)
	_token_t = float(r.json.get("expires_in", 3600)) - 600.0
	if user.is_empty() or user.uid != String(r.json.user_id):
		var l := await _http("%s/v1/accounts:lookup?key=%s" % [base_id, cfg.apiKey], JSON.stringify({"idToken": id_token}))
		var u: Dictionary = (l.json.get("users", [{}]) as Array)[0] if l.code == 200 else {"localId": r.json.user_id}
		_become(u)
	_save_account()
	_retry_n = 0
	_retry_t = -1.0
	return "ok"


func _become(u: Dictionary) -> void:
	var email := String(u.get("email", ""))
	var verified := bool(u.get("emailVerified", false))
	var first := String(u.get("displayName", "")).strip_edges().split(" ")[0].left(20)
	var owner := ""
	if verified and email != "":
		if email.to_lower() == String(cfg.owners.penguin):
			owner = "penguin"
		elif email.to_lower() == String(cfg.owners.bunny):
			owner = "bunny"
	user = {"uid": String(u.get("localId", "")), "name": first, "email": email, "verified": verified, "anon": email == "", "owner": owner}
	profile = {}
	profile_loaded = false
	_have_offset = false
	_start()
	user_changed.emit()


func sign_in_guest() -> void:
	_set_status("Signing in as a guest…")
	var r := await _http("%s/v1/accounts:signUp?key=%s" % [base_id, cfg.apiKey], JSON.stringify({"returnSecureToken": true}))
	if r.code != 200:
		_set_status(_err(r.json))
		return
	id_token = String(r.json.idToken)
	refresh = String(r.json.refreshToken)
	_token_t = float(r.json.get("expiresIn", 3600)) - 600.0
	_become({"localId": r.json.localId})
	_save_account()
	_log("guest account created")


## Google: open the sign-in page in the browser; it comes back to 127.0.0.1:<port> (or as a code to paste)
func sign_in_google() -> void:
	_stop_login()
	_login = TCPServer.new()
	for p in range(47810, 47830):
		if _login.listen(p, "127.0.0.1") == OK:
			_login_port = p
			break
	var c := Crypto.new()
	_login_state = c.generate_random_bytes(18).hex_encode()
	_login_t = 300.0
	var url := "%s?port=%d&state=%s" % [cfg.loginPage, _login_port, _login_state] if _login.is_listening() else String(cfg.loginPage)
	OS.shell_open(url)
	_set_status("Finish signing in in your browser…")


func sign_in_code(code: String) -> void:
	code = code.strip_edges()
	if not code.begins_with("CW1.") or code.length() < 12:
		_set_status("That is not a Chiloz World sign-in code.")
		return
	_stop_login()
	_set_status("Signing in…")
	_log("sign-in code received")
	var ok: String = await _use_refresh(code.substr(4))
	_log("sign-in with code: " + ok)


func _stop_login() -> void:
	if _login:
		_login.stop()
	_login = null


var _peer: StreamPeerTCP
var _peer_buf := ""
var _peer_t := 0.0


## the browser comes back to http://127.0.0.1:<port>/done?state=..&code=.. (read without blocking the game)
func _poll_login(dt: float) -> void:
	if _login == null:
		return
	_login_t -= dt
	if _login_t <= 0.0:
		_stop_login()
		return
	if _peer == null:
		if not _login.is_connection_available():
			return
		_peer = _login.take_connection()
		_peer_buf = ""
		_peer_t = 3.0
	_peer.poll()
	var n := _peer.get_available_bytes()
	if n > 0:
		_peer_buf += _peer.get_utf8_string(n)
	_peer_t -= dt
	if not _peer_buf.contains("\r\n\r\n") and _peer_t > 0.0 and _peer.get_status() == StreamPeerTCP.STATUS_CONNECTED:
		return
	var target := _peer_buf.get_slice("\r\n", 0).get_slice(" ", 1)
	var q := {}
	if target.contains("?"):
		for kv in target.get_slice("?", 1).split("&"):
			q[kv.get_slice("=", 0)] = kv.get_slice("=", 1).uri_decode()
	var good: bool = target.begins_with("/done") and q.get("state", "") == _login_state and String(q.get("code", "")).begins_with("CW1.")
	var words: Array = ["You are signed in!", "Go back to Chiloz World. You can close this tab."] if good else ["Hmm, that did not work.", "Go back to the app and press Sign in again."]
	var html := "<!doctype html><meta charset=utf-8><meta name=viewport content='width=device-width'><title>Chiloz World</title><body style='font:18px system-ui;background:#0a1224;color:#eaf0ff;display:grid;place-items:center;height:100vh;margin:0'><div style='text-align:center'><h2>%s</h2><p>%s</p></div>" % words
	var body := html.to_utf8_buffer()
	_peer.put_data(("HTTP/1.1 200 OK\r\nContent-Type: text/html; charset=utf-8\r\nContent-Length: %d\r\nConnection: close\r\n\r\n" % body.size()).to_utf8_buffer())
	_peer.put_data(body)
	_peer.disconnect_from_host()
	_peer = null
	if good:                                # a wrong state (another page, an old tab) is ignored, the real one can still arrive
		_stop_login()
		DisplayServer.window_move_to_foreground()
		sign_in_code(String(q.code))


func sign_out() -> void:
	if not user.is_empty() and id_token != "":
		closing.emit()
		writer.send(HTTPClient.METHOD_DELETE, _url("presence/" + user.uid))
	_stop_streams()
	user = {}
	id_token = ""
	refresh = ""
	profile = {}
	profiles = {}
	presence = {}
	ships = {}
	_last_presence = {}
	online = false
	DirAccess.remove_absolute("user://chiloz/%s.json" % account_file)
	remembered = {}
	_retry_t = -1.0
	_log("signed out")
	_set_status("Offline")
	user_changed.emit()


# ================================================================== live listeners
func _start() -> void:
	_stop_streams()
	_set_status("Connecting…")
	var defs := {
		"players": ["players", ""],
		"presence": ["presence", ""],
		"world": ["world", ""],
		"ships": ["ships", ""],
		"invites": ["invites", ""],
		"chat": ["chat/" + CHAT_ZONE, "orderBy=%22t%22&limitToLast=30"],
	}
	for k in defs:
		var p: String = defs[k][0]
		var qy: String = defs[k][1]
		var s := FbStream.new(func(): return _url(p, qy) if id_token != "" else "")
		s.changed.connect(_on_stream.bind(k, s))
		s.state.connect(_on_stream_state.bind(k))
		streams[k] = s
		s.start()


func _stop_streams() -> void:
	for k in streams:
		streams[k].stop()
	streams = {}


func _on_stream_state(st: String, k: String) -> void:
	if k == "players":
		online = st == "live"
		_set_status("Online" if st == "live" else ("Reconnecting…" if st == "retry" else ("The database said no (rules)." if st == "denied" else "Connecting…")))


func _who() -> String:
	if user.is_empty():
		return ""
	return String(user.email) if user.email != "" else "guest"


func _on_stream(kind: String, path: String, data, k: String, s: FbStream) -> void:
	match k:
		"players":
			profiles = s.mirror if typeof(s.mirror) == TYPE_DICTIONARY else {}
			profile = profiles.get(user.get("uid", ""), {})
			profile_loaded = true
			if String(profile.get("name", "")) != "" and String(profile.get("name", "")) != String(remembered.get("name", "")):
				_save_account()              # remember the profile name, so the next start can say "Signing in as <name>"
			profiles_changed.emit()
		"world":
			world = s.mirror if typeof(s.mirror) == TYPE_DICTIONARY else {}
			world_changed.emit()
		"presence":
			_on_presence(path, s.mirror if typeof(s.mirror) == TYPE_DICTIONARY else {})
		"chat":
			_on_chat(kind, path, data)
		"ships":
			var all: Dictionary = s.mirror if typeof(s.mirror) == TYPE_DICTIONARY else {}
			ships = all
			for id in (all.keys() if path == "/" else [path.split("/", false)[0]]):
				ship_changed.emit(id, all.get(id))
		"invites":
			var inv: Dictionary = s.mirror if typeof(s.mirror) == TYPE_DICTIONARY else {}
			for uid in (inv.keys() if path == "/" else [path.split("/", false)[0]]):
				if typeof(inv.get(uid)) == TYPE_DICTIONARY:
					invited.emit(uid, String(inv[uid].get("name", "Friend")), float(inv[uid].get("t", 0)))


func _on_presence(path: String, all: Dictionary) -> void:
	var uids: Array = all.keys() if path == "/" else [path.split("/", false)[0]]
	if path == "/":
		for uid in presence.keys():
			if not all.has(uid):
				presence.erase(uid)
				presence_changed.emit(uid, null)
	for uid in uids:
		var v = all.get(uid)
		if uid == user.get("uid", ""):
			if typeof(v) == TYPE_DICTIONARY and not _have_offset and _presence_sent_at > 0.0 and v.has("t"):
				var local_mid := (_presence_sent_at + Time.get_unix_time_from_system() * 1000.0) * 0.5
				offset_ms = float(v.t) - local_mid    # the server's clock, from the echo of my own timestamp
				_have_offset = true
			continue
		if typeof(v) != TYPE_DICTIONARY:
			presence.erase(uid)
			presence_changed.emit(uid, null)
			continue
		var st := {"x": float(v.get("x", 0)) / 10.0, "z": float(v.get("z", 0)) / 10.0, "y": float(v.get("y", 0)) / 10.0,
			"yaw": float(v.get("yaw", 0)) / 100.0, "a": int(v.get("a", 0)), "t": float(v.get("t", 0)),
			"s": String(v.get("s", "")), "l": Vector3(float(v.get("sx", 0)), float(v.get("sy", 0)), float(v.get("sz", 0))) / 100.0, "j": int(v.get("j", 1)) == 1}
		presence[uid] = st
		presence_changed.emit(uid, st)


func _on_chat(kind: String, path: String, data) -> void:
	var msgs := {}
	if path == "/":
		if typeof(data) == TYPE_DICTIONARY:
			msgs = data
	elif kind == "put" and path.count("/") == 1:
		msgs[path.trim_prefix("/")] = data
	for id in msgs:
		var m = msgs[id]
		if typeof(m) != TYPE_DICTIONARY or typeof(m.get("text")) != TYPE_STRING:
			continue
		var age := server_now() - float(m.get("t", 0))
		if m.get("uid", "") == user.get("uid", "") and age > CHAT_KEEP_MS + 30000:
			writer.send(HTTPClient.METHOD_DELETE, _url("chat/%s/%s" % [CHAT_ZONE, id]))     # tidy up my own old lines
			continue
		if age > 60000:
			continue
		chat_received.emit({"id": id, "uid": String(m.get("uid", "")), "name": String(m.get("name", "Friend")), "text": String(m.text), "t": m.get("t", 0)})


# ================================================================== profile, presence, chat, clock
static func wire_id(id: String) -> String:
	return "main_penguin" if id == "penguin" else ("main_bunny" if id == "bunny" else id)


static func local_id(id: String) -> String:
	return "penguin" if id == "main_penguin" else ("bunny" if id == "main_bunny" else id)


## may this account wear this character online? (the rules: main_penguin / main_bunny belong to the two owners)
func char_ok(local: String) -> bool:
	var w := wire_id(local)
	if w == "main_penguin":
		return user.get("owner", "") == "penguin"
	if w == "main_bunny":
		return user.get("owner", "") == "bunny"
	return _cast.search(w) != null


func profile_valid(p: Dictionary) -> bool:
	return typeof(p.get("name")) == TYPE_STRING and String(p.name) != "" and char_ok(local_id(String(p.get("char", "")))) and typeof(p.get("house")) == TYPE_STRING


func save_profile(p: Dictionary, cb := Callable()) -> void:
	if user.is_empty():
		return
	var v := {"name": String(p.get("name", "Friend")).strip_edges().left(20), "char": wire_id(String(p.char)), "house": String(p.get("house", "home-0")),
		"lastX": clampf(float(p.get("lastX", 0)), -500, 500), "lastZ": clampf(float(p.get("lastZ", 0)), -500, 500), "updatedAt": {".sv": "timestamp"}}
	if v.name == "":
		v.name = "Friend"
	writer.send(HTTPClient.METHOD_PUT, _url("players/" + user.uid), v, "", _profile_saved.bind(v, cb))


func _profile_saved(code: int, body: String, v: Dictionary, cb: Callable) -> void:
	if code == 200:
		var j = JSON.parse_string(body) if body != "" else null
		profile = j if typeof(j) == TYPE_DICTIONARY else v
		profile_loaded = true
		profiles[user.uid] = profile
		profiles_changed.emit()
	else:
		_set_status("Could not save your profile (%d)." % code)
	if cb.is_valid():
		cb.call(code == 200)


## remember where I stood (every 20 s at most)
func save_position(x: float, z: float, force := false) -> void:
	if user.is_empty() or profile.is_empty() or not online:
		return
	var now := Time.get_ticks_msec() / 1000.0
	if not force and now - _last_save < 20.0:
		return
	_last_save = now
	writer.send(HTTPClient.METHOD_PATCH, _url("players/" + user.uid), {"lastX": snappedf(clampf(x, -500, 500), 0.1), "lastZ": snappedf(clampf(z, -500, 500), 0.1), "updatedAt": {".sv": "timestamp"}}, "pos")


## my position for everybody: metres + radians in, decimetres + 1/100 rad on the wire (database.rules.json).
## 2026-12-24: the whole world (sea, sky isles, 100 m down). Aboard a ship also which one and where on her (cm, her own frame): everybody
## sees her a little earlier or later than you do, and would otherwise see you walk beside her. Older versions use x, y, z as before.
func publish(x: float, z: float, y: float, yaw: float, a: int, ship := "", local := Vector3.ZERO, join := true) -> void:
	if user.is_empty() or profile.is_empty() or not online:
		return
	var w := wrapf(yaw, -PI, PI)
	_last_presence = {"x": int(round(clampf(x, -4600, 4600) * 10)), "z": int(round(clampf(z, -4600, 4600) * 10)), "y": int(round(clampf(y, -119, 999) * 10)),
		"yaw": int(round(clampf(w, -3.2, 3.2) * 100)), "a": clampi(a, 0, 31)}
	if ship != "":
		_last_presence.merge({"s": ship, "sx": int(round(clampf(local.x, -120, 120) * 100)), "sy": int(round(clampf(local.y, -30, 90) * 100)), "sz": int(round(clampf(local.z, -120, 120) * 100))})
	if not join:
		_last_presence.j = 0
	_send_presence()


func _send_presence() -> void:
	var v := _last_presence.duplicate()
	v.t = {".sv": "timestamp"}
	_presence_sent_at = Time.get_unix_time_from_system() * 1000.0
	_hb = 10.0
	writer.send(HTTPClient.METHOD_PUT, _url("presence/" + user.uid, "print=silent"), v, "presence")


## one ship's record (shipsync.gd); cb(code, body): 401 = the rules say somebody else has the wheel
func send_ship(id: String, v: Dictionary, cb: Callable) -> void:
	writer.send(HTTPClient.METHOD_PUT, _url("ships/" + id, "print=silent"), v, "ship-" + id, cb)


func send_invite() -> void:
	writer.send(HTTPClient.METHOD_PUT, _url("invites/" + user.uid, "print=silent"), {"name": String(profile.get("name", "Friend")).left(20), "t": {".sv": "timestamp"}}, "invite")


func send_chat(text: String) -> bool:
	if user.is_empty() or profile.is_empty():
		return false
	var clean := text.replace("\n", " ").replace("\t", " ").strip_edges().left(120)
	if clean == "":
		return false
	var m := {"uid": user.uid, "name": String(profile.get("name", "Friend")).left(20), "text": clean, "t": {".sv": "timestamp"}}
	writer.send(HTTPClient.METHOD_POST, _url("chat/" + CHAT_ZONE), m, "", _chat_sent)
	return true


func _chat_sent(code: int, body: String) -> void:
	var j = JSON.parse_string(body) if code == 200 else null
	if typeof(j) == TYPE_DICTIONARY and j.has("name"):
		get_tree().create_timer(CHAT_KEEP_MS / 1000.0).timeout.connect(_drop_chat.bind(String(j.name)))


func _drop_chat(id: String) -> void:            # my lines vanish after 90 s, like on the web
	if not user.is_empty():
		writer.send(HTTPClient.METHOD_DELETE, _url("chat/%s/%s" % [CHAT_ZONE, id]))


## the shared clock (sharedsky.js worldTime): the same hour for everybody online
func world_hour() -> float:
	var w := world
	var ok: bool = [5, 12, 24, 48].has(int(w.get("dayMinutes", 0))) and float(w.get("anchorMs", 0)) > 0.0
	var dm: float = float(w.dayMinutes) if ok else 24.0
	var am: float = float(w.anchorMs) if ok else 1795392000000.0       # DEFAULT_WORLD: 2026-11-22 00:00 UTC, 06:00 in the game
	var ah: float = float(w.anchorHour) if ok else 6.0
	var gh := ah + (server_now() - am) / 1000.0 / (dm * 60.0) * 24.0
	return fposmod(gh, 24.0)


## G11: the shared clock as game hours since its anchor (not wrapped at 24): days for the moon's phases and the weather
func world_game_hours() -> float:
	var w := world
	var ok: bool = [5, 12, 24, 48].has(int(w.get("dayMinutes", 0))) and float(w.get("anchorMs", 0)) > 0.0
	var dm: float = float(w.dayMinutes) if ok else 24.0
	var am: float = float(w.anchorMs) if ok else 1795392000000.0
	var ah: float = float(w.anchorHour) if ok else 6.0
	return ah + (server_now() - am) / 1000.0 / (dm * 60.0) * 24.0


func world_day_minutes() -> float:
	return float(world.get("dayMinutes", 24)) if [5, 12, 24, 48].has(int(world.get("dayMinutes", 0))) else 24.0


func is_fresh(st: Dictionary) -> bool:
	return server_now() - float(st.get("t", 0)) < STALE_MS


# ================================================================== per frame
func _process(dt: float) -> void:
	_poll_login(dt)
	writer.poll(dt)
	for k in streams:
		streams[k].poll(dt)
	if _retry_t > 0.0:
		_retry_t -= dt
		if _retry_t <= 0.0:
			_try_saved()
	if user.is_empty():
		return
	if refresh != "":
		_token_t -= dt
		if _token_t <= 0.0:
			_token_t = 300.0                   # retry in 5 minutes if this one fails
			_use_refresh(refresh)
	if not _last_presence.is_empty() and online:
		_hb -= dt
		if _hb <= 0.0:
			_send_presence()                   # "still here" (a paused window stops publishing)
