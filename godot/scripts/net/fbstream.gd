class_name FbStream
extends RefCounted
## A live Firebase Realtime Database listener over REST (Server-Sent Events), the app's onValue():
##   GET <db>/<path>.json?auth=<token>  with  Accept: text/event-stream
## The server sends `put` / `patch` events ({path, data}); this keeps `mirror` (the value at `path`) up to date and emits
## `changed(kind, path, data)` after each one. It reconnects by itself (backoff) and follows the 307 redirect the
## database uses to send a client to its own server. `url_fn` is asked for the URL on every (re)connect, so a fresh
## sign-in token is used after `auth_revoked`.

signal changed(kind: String, path: String, data)
signal state(s: String)               # connecting | live | retry | denied

var url_fn: Callable
var mirror = null
var live := false
var _http := HTTPClient.new()
var _host := ""
var _port := 443
var _tls := true
var _path := ""
var _redirect := ""
var _asked := false
var _want := false
var _wait := 0.0
var _backoff := 1.0
var _bytes := PackedByteArray()
var _evt := ""


func _init(fn: Callable) -> void:
	url_fn = fn


func start() -> void:
	_want = true
	_connect()


func stop() -> void:
	_want = false
	live = false
	_http.close()


func _connect() -> void:
	var url: String = _redirect if _redirect != "" else String(url_fn.call())
	_redirect = ""
	if url == "":
		_retry()
		return
	var tls := url.begins_with("https://")
	var rest := url.substr(8 if tls else 7)
	var slash := rest.find("/")
	var hostport := rest.substr(0, slash)
	_path = rest.substr(slash)
	_tls = tls
	_port = 443 if tls else 80
	if hostport.contains(":"):
		_port = int(hostport.get_slice(":", 1))
		hostport = hostport.get_slice(":", 0)
	_host = hostport
	_http.close()
	_bytes = PackedByteArray()
	_asked = false
	var err := _http.connect_to_host(_host, _port, TLSOptions.client() if _tls else null)
	if err != OK:
		_retry()
		return
	state.emit("connecting")


func _retry() -> void:
	live = false
	_http.close()
	_wait = _backoff
	_backoff = minf(_backoff * 2.0, 30.0)
	state.emit("retry")


## call every frame
func poll(dt: float) -> void:
	if not _want:
		return
	if _wait > 0.0:
		_wait -= dt
		if _wait <= 0.0:
			_connect()
		return
	_http.poll()
	match _http.get_status():
		HTTPClient.STATUS_CONNECTED:
			if not _asked:
				_asked = true
				_http.request(HTTPClient.METHOD_GET, _path, ["Accept: text/event-stream", "Cache-Control: no-cache"])
			else:                                   # a response without a body: the stream ended
				_retry()
		HTTPClient.STATUS_BODY:
			var code := _http.get_response_code()
			if code == 307 or code == 302:
				var loc: String = _http.get_response_headers_as_dictionary().get("Location", _http.get_response_headers_as_dictionary().get("location", ""))
				_redirect = loc
				_http.close()
				_connect()
				return
			if code != 200:
				state.emit("denied" if code == 401 or code == 403 else "retry")
				_retry()
				return
			var chunk := _http.read_response_body_chunk()
			if chunk.size() > 0:
				_bytes.append_array(chunk)
				_parse()
		HTTPClient.STATUS_DISCONNECTED, HTTPClient.STATUS_CANT_RESOLVE, HTTPClient.STATUS_CANT_CONNECT, HTTPClient.STATUS_CONNECTION_ERROR, HTTPClient.STATUS_TLS_HANDSHAKE_ERROR:
			_retry()


## split on newlines (a newline byte is never inside a UTF-8 character, so names with emoji survive chunk borders)
func _parse() -> void:
	var last := -1
	for i in range(_bytes.size() - 1, -1, -1):
		if _bytes[i] == 10:
			last = i
			break
	if last < 0:
		return
	var text := _bytes.slice(0, last + 1).get_string_from_utf8()
	_bytes = _bytes.slice(last + 1)
	for line in text.split("\n"):
		line = line.strip_edges(false, true)
		if line.begins_with("event:"):
			_evt = line.substr(6).strip_edges()
		elif line.begins_with("data:"):
			_on_event(_evt, line.substr(5).strip_edges())


func _on_event(kind: String, raw: String) -> void:
	match kind:
		"put", "patch":
			var j = JSON.parse_string(raw)
			if typeof(j) != TYPE_DICTIONARY:
				return
			if not live:
				live = true
				_backoff = 1.0
				state.emit("live")
			var path: String = j.get("path", "/")
			if kind == "put":
				mirror = set_at(mirror, path, j.get("data"))
			else:
				var d = j.get("data")
				if typeof(d) == TYPE_DICTIONARY:
					for k in d:
						mirror = set_at(mirror, path.trim_suffix("/") + "/" + String(k), d[k])
			changed.emit(kind, path, j.get("data"))
		"keep-alive":
			pass
		"cancel":
			state.emit("denied")
			_retry()
		"auth_revoked":
			_retry()               # the token expired: reconnect, url_fn gives a fresh one


## put `v` at a "/a/b" path inside `root` (null removes), returns the new root
static func set_at(root, path: String, v):
	var parts := Array(path.split("/", false))
	if parts.is_empty():
		return v
	if typeof(root) != TYPE_DICTIONARY:
		root = {}
	var node: Dictionary = root
	for i in parts.size() - 1:
		var k: String = parts[i]
		if typeof(node.get(k)) != TYPE_DICTIONARY:
			node[k] = {}
		node = node[k]
	if v == null:
		node.erase(parts[-1])
	else:
		node[parts[-1]] = v
	return root
