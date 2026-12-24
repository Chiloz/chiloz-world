extends Node
## 2026-12-24 (speed): what stands behind a tower or a hill is not drawn. The occluders are the walls themselves (tools/world_import.gd
## collects the big flat faces of every chunk), so nothing you could see can disappear. It rests where the world's walls are not what
## you look at: inside the towers (their outer building is one-sided), under water, under the ground.
## Settings -> "Skip what is hidden" (occlusion), on in every preset.

var main: Node
var on := false


func setup(m: Node) -> void:
	main = m
	name = "Occlusion"
	Settings.changed.connect(func(): _t = 0.0)


var _t := 0.0
func _process(dt: float) -> void:
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.1
	var want: bool = Settings.occlusion and not _inside()
	if want != on:
		on = want
		get_viewport().use_occlusion_culling = on
	_short_shadows(_indoors())


## Inside the Oceanarium and the towers no shadow falls further than the room: one shadow layer over 45 m instead of two over 120 m
## (a fifth to a quarter of the picture's time in the main hall on the Lenovo).
var _short := false
func _short_shadows(want: bool) -> void:
	if Settings.shadows < 2:
		_short = false
		return
	if want == _short and (not want or main.sun.directional_shadow_max_distance < 50.0):
		return
	_short = want
	main.sun.directional_shadow_max_distance = 45.0 if want else 120.0
	main.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if want else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS


func _indoors() -> bool:
	if main.tower and main.tower.level >= 0:
		return true
	var o: Node3D = main.oceanarium
	var p: Vector3 = main.player.global_position
	return o != null and (o.at == 1 or Vector2(p.x - o.global_position.x, p.z - o.global_position.z).length() < 40.0)


func _inside() -> bool:
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.global_position.y < -4.0 or cam.global_position.y > 400.0:
		return true
	if main.water and main.water.underwater:
		return true
	if main.tower and main.tower.level >= 0:
		return true
	var c := cam.global_position                    # CHILOZ TOWER's rooms stand inside the baked building
	return c.x > -10.0 and c.x < 50.0 and c.z > -111.5 and c.z < -76.0
