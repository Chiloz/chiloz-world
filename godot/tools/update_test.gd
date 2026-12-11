extends Node
## G7 updater test, run on an EXPORTED build against a local feed (tools/godot/updatetest.sh does all of it):
##   --g7test=download  : the feed offers a patch -> it is downloaded, checked and staged (READY)
##   --g7test=patched   : on the next start Boot mounted it (version, files and scripts come from the patch)
##   --g7test=crash     : quit at once without confirming (a start that "crashed")
##   --g7test=dropped   : after two unconfirmed starts the patch was switched off and the base build runs
##   --g7test=full      : the feed has a newer full build -> "Download" offered, nothing downloaded
## Prints PASS / FAIL and quits with 0 when all passed.

var failed := 0


func ok(c: bool, what: String) -> void:
	print("[g7test] ", "PASS " if c else "FAIL ", what)
	if not c:
		failed += 1


func run(_main: Node, stage: String) -> void:
	print("[g7test] stage ", stage, " · base ", Boot.base_version, " · running ", Boot.version, " · mounted '", Boot.patch_mounted, "'")
	match stage:
		"download":
			Updater.check()
			var t := 0.0
			while Updater.state in [Updater.CHECKING, Updater.DOWNLOADING, Updater.IDLE] and t < 60.0:
				await get_tree().create_timer(0.25).timeout
				t += 0.25
			ok(Updater.state == Updater.READY, "patch downloaded, size and sha256 checked, staged (%s)" % Updater.text)
			ok(FileAccess.file_exists(Boot.DIR + Updater.patch_ver + ".pck"), "patch file kept in user://patches/")
			ok(String(Boot.state.get("current", "")) == Updater.patch_ver, "Boot will mount %s next start" % Updater.patch_ver)
		"patched":
			ok(Boot.patch_mounted != "" and Boot.version != Boot.base_version, "Boot mounted the patch: running %s on %s" % [Boot.version, Boot.base_version])
			ok(FileAccess.file_exists("res://data/patchtest.json"), "a file that only the patch has is there")
			ok(Updater.get("patch_probe") != null, "a script changed by the patch runs the new code")
			Boot.confirm()
			ok(int(Boot.state.get("unconfirmed", 9)) == 0, "a good start confirms the patch")
		"crash":
			print("[g7test] quitting without confirming (simulated crash), unconfirmed = ", Boot.state.get("unconfirmed"))
			get_tree().quit(0)
			return
		"dropped":
			ok(Boot.dropped != "" and Boot.patch_mounted == "" and Boot.version == Boot.base_version, "after two bad starts the patch is switched off (%s)" % Boot.dropped)
			ok(Boot.is_bad(Boot.dropped), "and never offered again")
		"full":
			Updater.check()
			var t2 := 0.0
			while Updater.state in [Updater.CHECKING, Updater.IDLE] and t2 < 30.0:
				await get_tree().create_timer(0.25).timeout
				t2 += 0.25
			ok(Updater.state == Updater.FULL and Updater.full_ver != "", "a newer full build is offered as a Download (%s)" % Updater.text)
	print("[g7test] %s" % ("all passed" if failed == 0 else "%d failed" % failed))
	get_tree().quit(0 if failed == 0 else 1)
