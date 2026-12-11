extends Node
## Quality settings (autoload "Settings"). Saved to user://settings.cfg, so every device keeps its own.
##
## Presets: LOW for weak laptops and older phones, MEDIUM, HIGH for strong machines.
## On the very first launch the game starts on MEDIUM, measures the frame rate for a few seconds
## and drops to LOW by itself if it struggles (Auto), then remembers the choice.

signal changed

const FILE := "user://settings.cfg"
const PRESETS := {
	"low":    {"scale": 0.6,  "shadows": 0, "view": 380.0,  "props": 110.0, "trees": 200.0, "msaa": 0, "density": 0.002},
	"medium": {"scale": 0.8,  "shadows": 1, "view": 750.0,  "props": 200.0, "trees": 320.0, "msaa": 0, "density": 0.0015},
	"high":   {"scale": 1.0,  "shadows": 2, "view": 1500.0, "props": 380.0, "trees": 520.0, "msaa": 2, "density": 0.0009},
}

var preset := "medium"
var scale := 0.8          # 3D render resolution (the HUD always stays sharp)
var shadows := 1          # 0 off, 1 near and soft, 2 far and sharp
var view := 750.0         # how far the camera sees (m)
var props := 200.0        # how far small props (benches, lamps, cars, signs) stay visible
var trees := 320.0        # how far trees are drawn
var msaa := 0
var density := 0.0015     # fog that hides where the view ends
var show_fps := true
var max_fps := 60
var auto_checked := false

var _fps_sum := 0.0
var _fps_n := 0
var _watch := 0.0


func _ready() -> void:
	var cf := ConfigFile.new()
	if cf.load(FILE) == OK:
		for k in ["preset", "scale", "shadows", "view", "props", "trees", "msaa", "density", "show_fps", "max_fps", "auto_checked"]:
			if cf.has_section_key("q", k):
				set(k, cf.get_value("q", k))
	Engine.max_fps = max_fps


func use(name: String) -> void:
	var p: Dictionary = PRESETS[name]
	preset = name
	for k in p:
		set(k, p[k])
	save()
	changed.emit()


func set_value(k: String, v) -> void:
	set(k, v)
	preset = "custom"
	save()
	changed.emit()


func save() -> void:
	var cf := ConfigFile.new()
	for k in ["preset", "scale", "shadows", "view", "props", "trees", "msaa", "density", "show_fps", "max_fps", "auto_checked"]:
		cf.set_value("q", k, get(k))
	cf.save(FILE)
	Engine.max_fps = max_fps


## Applies everything to the running world. main.gd calls this at start and whenever settings change.
func apply(world: Node, sun: DirectionalLight3D, env: Environment, camera: Camera3D) -> void:
	var vp := world.get_viewport()
	vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	vp.scaling_3d_scale = scale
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
