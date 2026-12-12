extends Node
## Dev tool: `godot --headless --path godot res://tools/parse_check.tscn`
## Loads every script of the game (with the autoloads present, unlike --check-only) so parse errors show in seconds.

func _ready() -> void:
	var bad := 0
	var n := 0
	for dir in ["res://scripts", "res://tools"]:
		for f in _files(dir):
			n += 1
			var s: Script = load(f)
			if s == null or not s.can_instantiate():
				bad += 1
				print("[parse] FAIL ", f)
	print("[parse] %d scripts, %d failed" % [n, bad])
	get_tree().quit(1 if bad > 0 else 0)


func _files(dir: String) -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd") and not f.begins_with("parse_check") and not f.ends_with("_import.gd"):
			out.append(dir.path_join(f))
	for d in DirAccess.get_directories_at(dir):
		out.append_array(_files(dir.path_join(d)))
	return out
