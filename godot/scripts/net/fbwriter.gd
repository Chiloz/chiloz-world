class_name FbWriter
extends RefCounted
## Writes to the Realtime Database over ONE kept-alive HTTPS connection (a fresh TLS handshake per presence update
## would be far too slow from Zambia to the US). Requests go out one by one; a request with a `key` replaces a waiting
## one with the same key, so only the newest position is ever sent.
##   send(method, url, body, key, cb)   cb(code: int, body: String)

var _http := HTTPClient.new()
var _host := ""
var _port := 443
var _tls := true
var _queue: Array = []
var _cur := {}
var _buf := PackedByteArray()
var _idle := 0.0
var sent := 0                      # messages so far (tests)
var sent_bytes := 0


func send(method: int, url: String, body = null, key := "", cb := Callable()) -> void:
	var r := {"method": method, "url": url, "body": "" if body == null else JSON.stringify(body), "key": key, "cb": cb}
	if key != "":
		for i in _queue.size():
			if _queue[i].key == key:
				_queue[i] = r
				return
	_queue.append(r)


func busy() -> bool:
	return not _cur.is_empty() or _queue.size() > 0


func _split(url: String) -> Array:
	var tls := url.begins_with("https://")
	var rest := url.substr(8 if tls else 7)
	var slash := rest.find("/")
	var hp := rest.substr(0, slash)
	var port := 443 if tls else 80
	if hp.contains(":"):
		port = int(hp.get_slice(":", 1))
		hp = hp.get_slice(":", 0)
	return [tls, hp, port, rest.substr(slash)]


func poll(dt: float) -> void:
	_http.poll()
	var st := _http.get_status()
	if _cur.is_empty():
		if _queue.is_empty():
			_idle += dt
			if _idle > 50.0 and st == HTTPClient.STATUS_CONNECTED:
				_http.close()                       # the server drops idle connections anyway
			return
		_idle = 0.0
		_cur = _queue.pop_front()
		_buf = PackedByteArray()
		_cur.sent = false
		var u := _split(_cur.url)
		if u[1] != _host or u[2] != _port or u[0] != _tls or st != HTTPClient.STATUS_CONNECTED:
			_http.close()
			_host = u[1]
			_port = u[2]
			_tls = u[0]
			if _http.connect_to_host(_host, _port, TLSOptions.client() if _tls else null) != OK:
				_finish(0, "")
			return
		st = _http.get_status()
	match st:
		HTTPClient.STATUS_CONNECTED:
			if not _cur.sent:
				_cur.sent = true
				sent += 1
				sent_bytes += _cur.body.length()
				var path: String = _split(_cur.url)[3]
				var h := ["Content-Type: application/json", "Connection: keep-alive"]
				if _http.request(_cur.method, path, h, _cur.body) != OK:
					_finish(0, "")
			else:                                   # response without a body
				_finish(_http.get_response_code(), "")
		HTTPClient.STATUS_BODY:
			var c := _http.read_response_body_chunk()
			_buf.append_array(c)
			_http.poll()
			if _http.get_status() != HTTPClient.STATUS_BODY:
				_finish(_http.get_response_code(), _buf.get_string_from_utf8())
		HTTPClient.STATUS_CANT_RESOLVE, HTTPClient.STATUS_CANT_CONNECT, HTTPClient.STATUS_CONNECTION_ERROR, HTTPClient.STATUS_TLS_HANDSHAKE_ERROR:
			_http.close()
			_finish(0, "")
		HTTPClient.STATUS_DISCONNECTED:
			if _cur.sent:
				_finish(0, "")
			elif _http.connect_to_host(_host, _port, TLSOptions.client() if _tls else null) != OK:
				_finish(0, "")


func _finish(code: int, body: String) -> void:
	var cb: Callable = _cur.get("cb", Callable())
	_cur = {}
	if cb.is_valid():
		cb.call(code, body)
