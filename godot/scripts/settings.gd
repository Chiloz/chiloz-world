extends Node
## Quality settings (autoload "Settings"). Saved to user://settings.cfg, so every device keeps its own.
##
## Presets: LOW for weak laptops and older phones, MEDIUM, HIGH for strong machines.
## The game starts on HIGH (Josaphat's call: it feels smooth at 13-23 fps on his laptop). LOW and
## MEDIUM stay available in Settings for weak phones; the automatic drop to LOW is switched off.

signal changed

const FILE := "user://settings.cfg"
const VERSION := 2      # bump to reset everyone's saved settings to the new defaults
const KEYS := ["preset", "character", "residents", "scale", "lod", "vertex", "shadows", "view", "props", "trees", "msaa", "density", "show_fps", "max_fps", "auto_checked",
	"vol_master", "vol_ambience", "vol_effects", "vol_ui", "mute", "voices", "traffic", "minimap",
	"clouds", "stars", "sky_reflect", "glow", "fog_fx", "moon_shadows", "weather", "rain_fx", "splashes", "wet", "lightning", "wind_fx",
	"water_q", "under_fx", "ssao", "volfog", "renderer", "falls_fx", "swim_fx", "footprints", "ssr", "beach_sand", "sea_life", "sea_decor", "isle_life", "cloud_banks", "stadium_lights", "stadium_crowd", "villa_lights", "gardens", "street_props", "ship_fx", "friends_join", "story_fx", "snow", "xmas", "mall_people"]
## G11 atmosphere switches, per preset. Keys missing from an older settings file take their preset's value.
const ATMOS := {
	"low":    {"clouds": 1, "stars": true, "sky_reflect": false, "glow": false, "fog_fx": true, "moon_shadows": false, "weather": true, "rain_fx": 1, "splashes": false, "wet": false, "lightning": true, "wind_fx": false, "water_q": 0, "under_fx": false, "ssao": false, "volfog": false, "falls_fx": false, "swim_fx": false, "footprints": false, "ssr": false, "beach_sand": false, "sea_life": true, "sea_decor": false, "isle_life": true, "cloud_banks": false, "stadium_lights": false, "stadium_crowd": false, "villa_lights": false, "gardens": true, "street_props": false, "ship_fx": false, "story_fx": true, "snow": 1, "xmas": true, "mall_people": true},
	"medium": {"clouds": 1, "stars": true, "sky_reflect": false, "glow": true, "fog_fx": true, "moon_shadows": false, "weather": true, "rain_fx": 1, "splashes": true, "wet": true, "lightning": true, "wind_fx": true, "water_q": 1, "under_fx": true, "ssao": false, "volfog": false, "falls_fx": true, "swim_fx": true, "footprints": true, "ssr": false, "beach_sand": true, "sea_life": true, "sea_decor": true, "isle_life": true, "cloud_banks": true, "stadium_lights": true, "stadium_crowd": true, "villa_lights": true, "gardens": true, "street_props": true, "ship_fx": true, "story_fx": true, "snow": 1, "xmas": true, "mall_people": true},
	"high":   {"clouds": 2, "stars": true, "sky_reflect": true, "glow": true, "fog_fx": true, "moon_shadows": true, "weather": true, "rain_fx": 2, "splashes": true, "wet": true, "lightning": true, "wind_fx": true, "water_q": 2, "under_fx": true, "ssao": true, "volfog": true, "falls_fx": true, "swim_fx": true, "footprints": true, "ssr": true, "beach_sand": true, "sea_life": true, "sea_decor": true, "isle_life": true, "cloud_banks": true, "stadium_lights": true, "stadium_crowd": true, "villa_lights": true, "gardens": true, "street_props": true, "ship_fx": true, "story_fx": true, "snow": 2, "xmas": true, "mall_people": true},
}
const PRESETS := {
	"low":    {"residents": 6,  "scale": 0.6,  "lod": 6.0, "vertex": true,  "shadows": 0, "view": 380.0,  "props": 110.0, "trees": 200.0, "msaa": 0, "density": 0.002},
	"medium": {"residents": 12, "scale": 0.8,  "lod": 2.5, "vertex": false, "shadows": 1, "view": 750.0,  "props": 200.0, "trees": 320.0, "msaa": 0, "density": 0.0015},
	"high":   {"residents": 20, "scale": 1.0,  "lod": 1.0, "vertex": false, "shadows": 2, "view": 1500.0, "props": 380.0, "trees": 520.0, "msaa": 2, "density": 0.0009},
}

var preset := "high"
var character := "penguin"   # who you play (characters/roster.json)
var residents := 20        # how many Kopala residents walk around
var scale := 1.0          # 3D render resolution (the HUD always stays sharp)
var lod := 1.0            # how early far objects switch to simpler models (higher = earlier = faster)
var vertex := false       # simple per-vertex lighting (much cheaper on weak GPUs, slightly flatter look)
var shadows := 2          # 0 off, 1 near and soft, 2 far and sharp
var view := 1500.0         # how far the camera sees (m)
var props := 380.0        # how far small props (benches, lamps, cars, signs) stay visible
var trees := 520.0        # how far trees are drawn
var msaa := 2
var density := 0.0009     # fog that hides where the view ends
var show_fps := true
var max_fps := 60
var vol_master := 0.9      # G6 sound (0..1)
var vol_ambience := 0.8
var vol_effects := 0.85
var vol_ui := 0.7
var mute := false
# G11 atmosphere (Settings -> Atmosphere). Each effect can be switched off on weaker machines.
var clouds := 2            # 0 off, 1 simple, 2 detailed with shading
var stars := true          # stars and the Milky Way at night
var sky_reflect := true    # shiny things reflect the sky (costs a small sky map now and then)
var glow := true           # bloom around the sun, lamps and lightning
var fog_fx := true         # thicker haze at dawn/dusk, morning mist, storm fog
var moon_shadows := true   # the moon casts shadows when the sun is down
var weather := true        # weather changes (off = always clear)
var rain_fx := 2           # 0 no drops, 1 light, 2 full
var splashes := true       # splashes and ripples where drops land
var wet := true            # wet, darker, shinier ground while it rains
var lightning := true      # lightning flashes in storms
var wind_fx := true        # trees and plants sway with the wind
var water_q := 2           # 0 simple, 1 waves + depth colour, 2 + refraction, foam and reflections of the sky
var snow := 2              # 2026-12-25 Christmas (24 December to 6 January): 0 none, 1 falling + ground, 2 + roofs and streets (scripts/world/xmas.gd)
var xmas := true           # the tree, lights, wreaths, snowmen and hats
var mall_people := true    # shoppers in Riverdale Mall (the staff is always there)
var story_fx := true       # 2026-12-24: fireworks and light beams of the story's ending (scripts/game/finale.gd)
var under_fx := true       # light rays, caustics and haze under water
var friends_join := true     # 2026-12-24: others online may press Join and come to me (scripts/net/friends.gd)
var ssao := true           # ambient occlusion (Forward+ renderer only)
var volfog := true         # volumetric fog (Forward+ renderer only)
var ssr := true            # screen-space reflections on wet ground and water (Forward+ renderer only)
var falls_fx := true       # play-test 1: waterfall mist, spray and the foam ring where it lands
var swim_fx := true        # play-test 1: splashes, ripples and a wake when you swim, drips when you climb out
var footprints := true     # play-test 1: footprints in the sand that fade
var sea_life := true       # 2026-12-19: fish, mantas, sharks, a whale, dolphins at sea (scripts/sea/sealife.gd)
var sea_decor := true      # 2026-12-19: seagrass, coral rubble, mud banks, sea arches on the seabed (scripts/sea/opensea.gd)
var cloud_banks := true   # 2026-12-19 (night): real 3D clouds in the sky and around the sky isles (scripts/atmos/cloudbanks.gd)
var traffic := 14          # N6 2026-12-20: moving cars on the roads (scripts/life/traffic.gd), 0 = none
var minimap := true        # 2026-12-20: the minimap top-right (scripts/ui/minimap.gd)
var stadium_lights := true   # Kopala Stadium floodlights at night
var stadium_crowd := true    # match day crowd
var street_props := true     # benches, signs, bus shelters, drains ... (scripts/world/streetprops.gd)
var ship_fx := true          # 2026-12-24: the ships' wake, foam and smoke (scripts/sea/liner.gd)
var gardens := true          # the fences and gardens round the mini houses (scripts/world/yards.gd)
var villa_lights := true     # lamps inside and round the kit villas at night (the LED strips always glow)
var voices := true         # N4 2026-12-20: characters talk in babble voices (scripts/sound/voices.gd)
var isle_life := true      # 2026-12-19 UI update: Kenney residents and pets walking on the sky isles (scripts/sea/isle_life.gd)
var beach_sand := true     # play-test 1: the wide sand layer on Samfya Beach (off on Low: ~2 fps at the beach on weak GPUs)
var renderer := "forward_plus"   # play-test 1, decision A: Forward+ by default (Godot falls back to Compatibility by
                                 # itself when there is no Vulkan/D3D12: rendering_device/fallback_to_opengl3); "gl_compatibility" can be chosen (restart)
var auto_checked := true   # High by default (Josaphat, 2026-12-11); Low stays in Settings for weak phones

var _fps_sum := 0.0
var _fps_n := 0
var _watch := 0.0


## G11: the renderer is chosen before the game starts, so it lives in its own small file that Godot reads at start
## (project.godot application/config/project_settings_override). If a Forward+ start never got as far as playing
## (a driver that hangs or crashes), the next start goes back to Compatibility by itself.
const RENDER_FILE := "user://renderer.cfg"
const RENDER_PENDING := "user://renderer_pending"


func set_renderer(r: String) -> void:
	renderer = r
	save()
	var cf := ConfigFile.new()
	cf.set_value("rendering", "renderer/rendering_method", r)
	cf.save(RENDER_FILE)


## called once the game has run for a while (main.gd): this renderer works here
func renderer_ok() -> void:
	if FileAccess.file_exists(RENDER_PENDING):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(RENDER_PENDING))


## the way this game was started, without a forced renderer (what stands after "--" is not in get_cmdline_args)
func _same_start() -> PackedStringArray:
	var args := Array(OS.get_cmdline_args())
	var i := args.find("--rendering-method")
	if i >= 0:
		args = args.slice(0, i) + args.slice(i + 2)
	var user := Array(OS.get_cmdline_user_args())
	return PackedStringArray(args + (["--"] + user if not user.is_empty() else []))


## 2026-12-24: Intel graphics from before 2015 (Ivy Bridge, Bay Trail, Haswell, Broadwell, Braswell: HD 400 / 405, HD 2500 to 6000) have a
## Vulkan driver that is not finished; Forward+ hangs there. The watchdog below found that out too, but only after 90 seconds of a stuck
## first start. Whoever picks Forward+ in Settings still gets it.
static func too_old(gpu: String) -> bool:
	if not gpu.contains("Intel"):
		return false
	var r := RegEx.create_from_string("\\((IVB|BYT|HSW|BDW|BSW|CHV)\\b|Graphics (400|405|2500|4000|4200|4400|4600|5000|5300|5500|5600|6000)\\b|Iris(\\(TM\\))? (Pro )?(Graphics )?(5100|5200|6100|6200)\\b")
	return r.search(gpu) != null


func _renderer_guard() -> void:
	var now := RenderingServer.get_current_rendering_method()
	if now != "forward_plus" or DisplayServer.get_name() == "headless" or keep:
		return                     # test / bench / tour runs never judge (or change) the player's renderer
	if FileAccess.file_exists(RENDER_PENDING):
		push_warning("Forward+ did not start properly last time: back to Compatibility")
		renderer_ok()
		set_renderer("gl_compatibility")
		OS.set_restart_on_exit(true, _same_start())
		get_tree().quit.call_deferred()
		return
	if not FileAccess.file_exists(RENDER_FILE) and too_old(RenderingServer.get_video_adapter_name()):
		push_warning("%s can't run Forward+: Compatibility" % RenderingServer.get_video_adapter_name())
		set_renderer("gl_compatibility")
		OS.set_restart_on_exit(true, _same_start())
		get_tree().quit.call_deferred()
		return
	var f := FileAccess.open(RENDER_PENDING, FileAccess.WRITE)
	if f:
		f.store_string(Time.get_datetime_string_from_system())
	# play-test 1, decision A: Forward+ is the default now. Godot falls back to Compatibility by itself only when there
	# is no Vulkan / D3D12 at all; some old GPUs (this project's Intel HD 400 test laptop) have Vulkan but hang
	# compiling Forward+ shaders. A watchdog thread (it runs even if the main thread is stuck in the driver) relaunches
	# the game on Compatibility if the world has not started within WATCHDOG seconds.
	_wd = Thread.new()
	_wd.start(_watchdog)


const WATCHDOG := 90.0
var world_ready := false         # main.gd sets it once the world is up and has drawn a few frames
var _wd: Thread


func _watchdog() -> void:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < WATCHDOG * 1000.0:
		if world_ready:
			return
		OS.delay_msec(500)
	if world_ready:
		return
	var cf := ConfigFile.new()
	cf.set_value("rendering", "renderer/rendering_method", "gl_compatibility")
	cf.save(RENDER_FILE)
	if FileAccess.file_exists(RENDER_PENDING):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(RENDER_PENDING))
	OS.create_process(OS.get_executable_path(), _same_start())
	OS.kill(OS.get_process_id())


func _exit_tree() -> void:
	if _wd and _wd.is_started():
		world_ready = true
		_wd.wait_to_finish()


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		for n in NO_SAVE_ARGS:
			if a == n or a.begins_with(n + "="):
				keep = true
	_renderer_guard()
	var cf := ConfigFile.new()
	if cf.load(FILE) == OK and int(cf.get_value("q", "v", 1)) >= VERSION:
		for k in KEYS:
			if cf.has_section_key("q", k):
				set(k, cf.get_value("q", k))
			elif ATMOS.high.has(k) and ATMOS.has(preset):
				set(k, ATMOS[preset][k])
	# the renderer really used comes from user://renderer.cfg (if the player chose one) or project.godot (Forward+)
	var rc := ConfigFile.new()
	renderer = str(rc.get_value("rendering", "renderer/rendering_method", "forward_plus")) if rc.load(RENDER_FILE) == OK else "forward_plus"
	Engine.max_fps = max_fps


func use(name: String) -> void:
	var p: Dictionary = PRESETS[name]
	preset = name
	for k in p:
		set(k, p[k])
	for k in ATMOS[name]:
		set(k, ATMOS[name][k])
	save()
	changed.emit()


func set_value(k: String, v) -> void:
	set(k, v)
	preset = "custom"
	save()
	changed.emit()


## sound volumes: saved, applied, but not a graphics change (the preset stays)
func set_sound(k: String, v) -> void:
	set(k, v)
	save()
	changed.emit()


## test and bench runs (--g4test, --bench, --quality=... and friends) never write the player's settings file
var keep := false
const NO_SAVE_ARGS := ["--villatest", "--stadiumtest", "--roadstest", "--lifetest2", "--fintest", "--n8test", "--g4test", "--g5test", "--togethertest", "--g6test", "--g7test", "--g7atmos", "--bench", "--tour", "--waterprobe", "--quality", "--g6demo", "--shot", "--oceanprobe", "--g8play", "--villaprobe", "--poolprobe", "--seatest", "--seademo", "--isletest", "--isledemo", "--fleettest", "--photos", "--eyetest"]


func save() -> void:
	Engine.max_fps = max_fps
	if keep:
		return
	var cf := ConfigFile.new()
	for k in KEYS:
		cf.set_value("q", k, get(k))
	cf.set_value("q", "v", VERSION)
	cf.save(FILE)
	Engine.max_fps = max_fps


## Applies everything to the running world. main.gd calls this at start and whenever settings change.
func apply(world: Node, sun: DirectionalLight3D, env: Environment, camera: Camera3D) -> void:
	var vp := world.get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = scale
	vp.mesh_lod_threshold = lod
	_set_shading(world, BaseMaterial3D.SHADING_MODE_PER_VERTEX if vertex else BaseMaterial3D.SHADING_MODE_PER_PIXEL)
	vp.msaa_3d = Viewport.MSAA_4X if msaa >= 4 else (Viewport.MSAA_2X if msaa >= 2 else Viewport.MSAA_DISABLED)
	sun.shadow_enabled = shadows > 0
	sun.directional_shadow_max_distance = 45.0 if shadows == 1 else 120.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if shadows == 1 else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	RenderingServer.directional_shadow_atlas_set_size(2048 if shadows == 1 else 4096, true)
	env.fog_density = density
	camera.far = view
	for n in world.get_tree().get_nodes_in_group("world_small"):
		(n as GeometryInstance3D).visibility_range_end = props
	for n in world.get_tree().get_nodes_in_group("trees"):
		(n as GeometryInstance3D).visibility_range_end = trees


var _shading := -1
func _set_shading(world: Node, mode: int) -> void:
	if mode == _shading:
		return
	_shading = mode
	var seen := {}
	var stack: Array = [world]
	while stack.size() > 0:
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		var mats: Array = []
		if n is MeshInstance3D and (n as MeshInstance3D).mesh:
			var m: Mesh = (n as MeshInstance3D).mesh
			for i in m.get_surface_count():
				mats.append(m.surface_get_material(i))
		elif n is MultiMeshInstance3D and (n as MultiMeshInstance3D).multimesh and (n as MultiMeshInstance3D).multimesh.mesh:
			var m2: Mesh = (n as MultiMeshInstance3D).multimesh.mesh
			for i in m2.get_surface_count():
				mats.append(m2.surface_get_material(i))
		for mat in mats:
			if mat is BaseMaterial3D and not seen.has(mat) and (mat as BaseMaterial3D).shading_mode != BaseMaterial3D.SHADING_MODE_UNSHADED:
				seen[mat] = true
				(mat as BaseMaterial3D).shading_mode = mode


## Auto quality: first launch only. Watches 6 seconds of play; if it runs under 24 fps it drops to LOW.
func watch(delta: float) -> String:
	if auto_checked:
		return ""
	_watch += delta
	if _watch < 3.0:
		return ""                      # let the world settle first
	_fps_sum += Engine.get_frames_per_second()
	_fps_n += 1
	if _watch < 9.0:
		return ""
	auto_checked = true
	var avg := _fps_sum / maxf(1.0, _fps_n)
	if avg < 24.0 and preset != "low":
		use("low")
		return "Auto quality: switched to LOW for smoother play (%d fps). Change it in Settings." % int(avg)
	save()
	return ""
