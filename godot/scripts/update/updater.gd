extends Node
## G7: checks for updates and brings small ones in by itself (autoload "Updater").
##
## The feed is one small file, version.json, in the public releases repo (raw.githubusercontent.com is quick, free and
## allows any app or page to read it). It says what the newest full build is and, if there is one, the newest PATCH:
##   { "version": "0.9.0", "date", "notes": [...], "page": "https://chiloz-world.web.app/download",
##     "builds": { "linux": {url, size, sha256}, "windows": {...}, "android": {...} },
##     "patch": { "version": "0.9.1", "base": "0.9.0", "notes": [...],
##                "files": { "linux": {url, size, sha256}, "windows": {...}, "android": {...} } } }
## - patch.base == this build and patch.version is newer than what runs -> download the .pck in the background,
##   check its size and sha256, hand it to Boot (mounted on the next start), offer "Restart now".
## - version is newer than this build (and no patch fits) -> "A new Chiloz World is out" with a Download button
##   (opens the download page; on Android it opens the APK link).
## Checks 5 s after the game starts, then every 2 hours, and when the player presses "Check for updates".
## Test hooks: --updatefeed=<url> (a local feed), --noupdate.

signal changed                           # state / text changed (the HUD listens)

const FEED := "https://raw.githubusercontent.com/Chiloz/chiloz-world-releases/main/version.json"
const EVERY := 2.0 * 3600.0

enum { IDLE, CHECKING, DOWNLOADING, READY, FULL, UPTODATE, FAILED }
var state := IDLE
var text := ""
var feed := FEED
var latest := {}                          # the parsed version.json
var patch_ver := ""
var full_ver := ""
var full_url := ""
var progress := 0.0                       # 0..1 while downloading
var _req: HTTPRequest
var _dl: HTTPRequest
var _dl_info := {}
var _timer := 5.0
var _off := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var given := false
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--updatefeed="):
			feed = a.substr(13)
			given = true
		elif a == "--noupdate" or a.begins_with("--g4") or a.begins_with("--g5") or a.begins_with("--g6"):
			_off = true                  # tests stay offline unless they bring their own feed
	if given:
		_off = false
	_req = HTTPRequest.new()
	_req.timeout = 20.0
	_req.max_redirects = 8
	add_child(_req)
	_req.request_completed.connect(_on_feed)
	_dl = HTTPRequest.new()
	_dl.max_redirects = 8
	_dl.use_threads = true
	_dl.download_chunk_size = 262144
	add_child(_dl)
	_dl.request_completed.connect(_on_download)
	if Boot.dropped != "":
		_say(FAILED, "Update %s kept stopping the game, so it was switched off. You are on %s." % [Boot.dropped, Boot.version])


func platform() -> String:
	match OS.get_name():
		"Windows":
			return "windows"
		"Linux", "FreeBSD":
			return "linux"
		"Android":
			return "android"
		"macOS":
			return "macos"
	return ""


func _process(delta: float) -> void:
	if _off:
		return
	if state == DOWNLOADING:
		var total := _dl.get_body_size()
		if total > 0:
			progress = clampf(float(_dl.get_downloaded_bytes()) / total, 0.0, 1.0)
	_timer -= delta
	if _timer <= 0.0:
		_timer = EVERY
		check()


func check() -> void:
	if state == CHECKING or state == DOWNLOADING:
		return
	_off = false
	_say(CHECKING, "Checking for updates…")
	var sep := "&" if feed.contains("?") else "?"
	var err := _req.request(feed + sep + "t=%d" % Time.get_unix_time_from_system(), ["Cache-Control: no-cache"])
	if err != OK:
		_say(FAILED, "Could not check for updates (offline?)")


func _on_feed(result: int, code: int, _h: PackedStringArray, body: PackedByteArray) -> void:
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		_say(FAILED, "Could not check for updates (offline?)")
		return
	var j = JSON.parse_string(body.get_string_from_utf8())
	if not j is Dictionary:
		_say(FAILED, "The update list could not be read")
		return
	latest = j
	var plat := platform()
	var p: Dictionary = j.get("patch", {}) if j.get("patch") is Dictionary else {}
	var pf: Dictionary = (p.get("files", {}) as Dictionary).get(plat, {}) if p.has("files") else {}
	if not p.is_empty() and String(p.get("base", "")) == Boot.base_version and Boot.newer(String(p.version), Boot.version) \
			and not pf.is_empty() and not Boot.is_bad(String(p.version)):
		patch_ver = String(p.version)
		if String(Boot.state.get("current", "")) == patch_ver and FileAccess.file_exists(Boot.DIR + patch_ver + ".pck"):
			_say(READY, "Update %s is ready. Restart to use it." % patch_ver)
			return
		_dl_info = pf
		_dl.download_file = Boot.DIR + "download.part"
		progress = 0.0
		_say(DOWNLOADING, "Downloading update %s…" % patch_ver)
		if _dl.request(String(pf.url)) != OK:
			_say(FAILED, "The update could not be downloaded")
		return
	var b: Dictionary = (j.get("builds", {}) as Dictionary).get(plat, {}) if j.get("builds") is Dictionary else {}
	if Boot.newer(String(j.get("version", "0")), Boot.base_version):
		full_ver = String(j.version)
		full_url = String(b.get("url", "")) if plat == "android" and not b.is_empty() else String(j.get("page", Net.cfg.get("web", "") + "/download"))
		_say(FULL, "Chiloz World %s is out. Download it to get everything new." % full_ver)
		return
	_say(UPTODATE, "You have the newest Chiloz World (%s)." % Boot.version)


func _on_download(result: int, code: int, _h: PackedStringArray, _body: PackedByteArray) -> void:
	var part := Boot.DIR + "download.part"
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(part))
		_say(FAILED, "The update download stopped. It will try again later.")
		return
	var fa := FileAccess.open(part, FileAccess.READ)
	var size := fa.get_length() if fa and int(_dl_info.get("size", 0)) > 0 else -1
	fa = null
	var sha := FileAccess.get_sha256(part)
	if (size >= 0 and size != int(_dl_info.size)) or (String(_dl_info.get("sha256", "")) != "" and sha != String(_dl_info.sha256)):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(part))
		_say(FAILED, "The update arrived damaged. It will try again later.")
		return
	var final := Boot.DIR + patch_ver + ".pck"
	DirAccess.rename_absolute(ProjectSettings.globalize_path(part), ProjectSettings.globalize_path(final))
	Boot.stage(patch_ver, Boot.base_version)
	progress = 1.0
	_say(READY, "Update %s is ready. Restart to use it." % patch_ver)


func can_restart() -> bool:
	return OS.get_name() != "Android" and OS.get_name() != "Web"


## READY: restart into the patch (desktop); on phones the player closes and reopens the app
func restart() -> void:
	if not can_restart():
		_say(READY, "Close Chiloz World and open it again to finish the update.")
		return
	var args := OS.get_cmdline_args()
	var user := OS.get_cmdline_user_args()
	if user.size() > 0:
		args.append("--")
		args.append_array(user)
	OS.set_restart_on_exit(true, args)
	Net.quit_cleanly()


## FULL: open the download page (or the APK on Android)
func get_full() -> void:
	if full_url != "":
		OS.shell_open(full_url)


func _say(s: int, t: String) -> void:
	state = s
	text = t
	print("[update] ", t)
	changed.emit()
