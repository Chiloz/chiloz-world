extends Node
## 2026-12-24 (speed): inside the Oceanarium and the towers no shadow falls further than the room, so High uses one shadow layer over 45 m
## there instead of two over 120 m. 5-11 ms of 187 in the main hall on the Lenovo N23, same picture (docs/perf).
## Not in the halls under the sea.

var main: Node
var _t := 0.0


func setup(m: Node) -> void:
	main = m
	name = "IndoorShadows"
	Settings.changed.connect(func(): _t = 0.0)


func _process(dt: float) -> void:
	_t -= dt
	if _t > 0.0:
		return
	_t = 0.1
	if Settings.shadows < 2 or main.sun == null:
		return
	var want := _indoors()
	if want == (main.sun.directional_shadow_max_distance < 50.0):
		return
	main.sun.directional_shadow_max_distance = 45.0 if want else 120.0
	main.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if want else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS


func _indoors() -> bool:
	if main.tower and main.tower.level >= 0:
		return true
	if main.get("mall") and main.mall and main.mall.inside:
		return true
	var o: Node3D = main.oceanarium
	var p: Vector3 = main.player.global_position
	return o != null and o.at == 0 and p.y > -20.0 and Vector2(p.x - o.global_position.x, p.z - o.global_position.z).length() < 40.0
