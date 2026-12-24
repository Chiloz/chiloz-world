extends Node
## G7: the FIRST autoload. Before anything else of the game is loaded it mounts the newest downloaded content patch
## (user://patches/<version>.pck), so every script, scene, model and sound after it comes from the patch where the patch
## has a newer copy. Full builds (a new .exe / AppImage / APK) are installed by the player; patches arrive by themselves.
##
## Safety: a patch that makes the game crash on start is dropped. Each start counts as "unconfirmed" until main.gd calls
## Boot.confirm() (after ~15 s of running). Two unconfirmed starts in a row with the same patch = that patch is marked bad
## and the game starts without it (the base build still works).
##
## Files: user://patches/state.json {current, base, bad: [], unconfirmed}; user://patches/<version>.pck

const DIR := "user://patches/"
const STATE := DIR + "state.json"

var base_version := ""        # the installed build (from the .exe / APK, cannot be patched)
var version := ""             # what is running: the patch version if one is mounted, else the base
var patch_mounted := ""       # file name of the mounted patch, "" if none
var dropped := ""             # a patch that was dropped this start because it kept crashing
var state := {}


func _init() -> void:
	base_version = String(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	version = base_version
	DirAccess.make_dir_recursive_absolute(DIR)
	state = _read()
	# 2026-12-24: run from the source folder (editor, F5, every test) = the code in the folder. An installed patch used to be laid
	# over it, so tests on Josaphat's laptop ran half old, half new code. --withpatch brings it back.
	var user := OS.get_cmdline_user_args()
	if user.has("--nopatch") or (OS.has_feature("editor") and not user.has("--withpatch")):
		return
	var cur: String = state.get("current", "")
	if cur == "":
		return
	# a patch only fits the build it was made for
	if String(state.get("base", "")) != base_version or (state.get("bad", []) as Array).has(cur):
		state.current = ""
		_write()
		return
	if int(state.get("unconfirmed", 0)) >= 2:
		(state.bad as Array).append(cur)
		dropped = cur
		state.current = ""
		state.unconfirmed = 0
		_write()
		return
	var path := DIR + cur + ".pck"
	if FileAccess.file_exists(path) and ProjectSettings.load_resource_pack(path, true):
		patch_mounted = cur + ".pck"
		version = cur
		state.unconfirmed = int(state.get("unconfirmed", 0)) + 1
		_write()


## the game started fine with this patch: stop counting it as suspicious
func confirm() -> void:
	if patch_mounted != "" and int(state.get("unconfirmed", 0)) != 0:
		state.unconfirmed = 0
		_write()


## the updater calls this when a new patch is downloaded and checked: it is mounted on the next start
func stage(ver: String, base: String) -> void:
	state.current = ver
	state.base = base
	state.unconfirmed = 0
	if not state.has("bad"):
		state.bad = []
	_write()
	# keep only the staged patch (and the running one) on disk
	var d := DirAccess.open(DIR)
	if d:
		for f in d.get_files():
			if f.ends_with(".pck") and f != ver + ".pck" and f != patch_mounted:
				d.remove(f)


func is_bad(ver: String) -> bool:
	return (state.get("bad", []) as Array).has(ver)


func _read() -> Dictionary:
	var f := FileAccess.open(STATE, FileAccess.READ)
	if f == null:
		return {"current": "", "base": "", "bad": [], "unconfirmed": 0}
	var j = JSON.parse_string(f.get_as_text())
	return j if j is Dictionary else {"current": "", "base": "", "bad": [], "unconfirmed": 0}


func _write() -> void:
	var f := FileAccess.open(STATE, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(state))


## "1.2.10" > "1.2.9"
static func newer(a: String, b: String) -> bool:
	var pa := a.split(".")
	var pb := b.split(".")
	for i in maxi(pa.size(), pb.size()):
		var x := int(pa[i]) if i < pa.size() else 0
		var y := int(pb[i]) if i < pb.size() else 0
		if x != y:
			return x > y
	return false
