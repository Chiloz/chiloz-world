extends Node
## FPS benchmark + screenshot tour at fixed spots (G11 atmosphere work: "before" / "after" numbers).
##
##   godot --path godot -- --bench [--quality=high] [--benchout=/path/fps.txt]
##       stands at each spot of SPOTS with time frozen, waits for the world to settle, then measures the frame rate
##   godot --path godot -- --tour=/dir [--tourshots=sunrise,midday]
##       saves one screenshot per spot of SHOTS into /dir (used for the report)
##
## Not headless: it needs a real window and GPU to mean anything.

const SETTLE := 3.0
const MEASURE := 6.0

## name, player position, where the camera looks, hour, weather (only used when the weather system exists)
const SPOTS := [
	["city_noon", Vector3(20, 0, -128), Vector3(20, 20, -172), 12.0, "clear"],
	["beach_noon", Vector3(262, 0, -74), Vector3(330, 0, -74), 12.0, "clear"],
	["mountain_lake_noon", Vector3(28, 0, -298), Vector3(22, 6, -335), 12.0, "clear"],
	["city_night", Vector3(20, 0, -128), Vector3(20, 20, -172), 22.0, "clear"],
]

var SHOTS := {
	"sunrise": [Vector3(268, 0, -74), Vector3(340, 8, -66), 6.15, "clear", ""],
	"midday": [Vector3(244, 0, -52), Vector3(150, 22, -150), 12.5, "clear", ""],
	"sunset": [Vector3(268, 0, -40), Vector3(150, 14, -52), 17.95, "cloudy", ""],
	"night_moon": [Vector3(268, 0, -74), Vector3(340, 30, -74), 21.0, "clear", ""],
	"storm": [Vector3(268, 0, -74), Vector3(340, 12, -90), 15.0, "storm", ""],
	"beach_rain": [Vector3(244, 0, -52), Vector3(200, 8, -110), 10.0, "rain", ""],
	"park_depth": [Vector3(0, 0, 0), Vector3(0, 0, 0), 12.0, "clear", "park"],
	"ocean_dropoff": [Vector3(0, 0, 0), Vector3(0, 0, 0), 12.0, "clear", "ocean"],
	"pool_depth": [Vector3(0, 0, 0), Vector3(0, 0, 0), 12.0, "clear", "pool"],
	# play-test 1 (REPORT_PLAYTEST1.md): [player, look at, hour, weather, "at", {indoor, spring, hold}]
	"pt_deep_ocean": [Vector3(427, -44, -74), Vector3(450, -49, -70), 12.0, "clear", "at", {"hold": true, "spring": 3.0}],
	"pt_waterfall": [Vector3(22, 0, -299), Vector3(19.8, 7, -337.8), 11.0, "clear", "at", {"spring": 4.5}],
	"pt_waterfall_base": [Vector3(27.5, 4.0, -327.0), Vector3(19.8, 0.6, -336.5), 11.0, "clear", "at", {"spring": 3.0, "hold": true}],
	"pt_waterfall_near": [Vector3(23.5, 0.75, -326.5), Vector3(19.8, 4, -338), 11.0, "clear", "at", {"spring": 3.5, "hold": true}],
	"pt_villa_pool": [Vector3(186, 0, 327.6), Vector3(186, 0, 331.5), 12.0, "clear", "at", {"spring": 3.5}],
	"pt_villa_aquarium": [Vector3(184.5, 1.0, 342.0), Vector3(187.8, 1.6, 344.2), 12.0, "clear", "at", {"indoor": true, "spring": 2.5}],
	"pt_villa_backdoor": [Vector3(189.8, 1.0, 344.6), Vector3(189.8, 1.4, 349.0), 12.0, "clear", "at", {"indoor": true, "spring": 2.5}],
	"pt_hotel_rain": [Vector3(214, 1.2, -118), Vector3(222, 1.6, -112), 10.0, "storm", "at", {"indoor": true, "spring": 3.0}],
	"pt_beach": [Vector3(258, 0, -96), Vector3(280, -1, -60), 11.0, "clear", "at", {"spring": 5.0}],
	"chk_water_a": [Vector3(180.0, 1.3, -112.0), Vector3(184.2, 1.3, -108.0), 12.0, "clear", "at", {"indoor": true, "spring": 3.0}],
	"chk_water_b": [Vector3(198.0, 1.3, -141.0), Vector3(202.4, 1.3, -137.0), 12.0, "clear", "at", {"indoor": true, "spring": 3.0}],
	"chk_water_c": [Vector3(210.5, 13.0, -87.0), Vector3(214.5, 12.9, -83.0), 12.0, "clear", "at", {"indoor": true, "spring": 3.0}],
	"chk_water_d": [Vector3(-140.0, 0.5, -64.0), Vector3(-135.0, 0.3, -60.0), 12.0, "clear", "at", {"indoor": true, "spring": 3.0}],
	"chk_water_e": [Vector3(13.0, 1.8, 38.0), Vector3(20.0, 1.8, 45.0), 12.0, "clear", "at", {"spring": 4.0}],
	"pt_swim": [Vector3(234, 0.0, -110), Vector3(234, 0, -100), 12.0, "clear", "at", {"spring": 4.0, "swim": true}],
	"pt_swim_wake": [Vector3(236, 0.0, -124), Vector3(236, 0, -96), 12.0, "clear", "at", {"spring": 4.5, "swim": true, "keep_moving": true}],
}

var main: Node
var lines: PackedStringArray = []


func bench(m: Node, out_path: String) -> void:
	main = m
	main.time_scale = 0.0
	await get_tree().create_timer(2.0).timeout
	lines.append("renderer=%s preset=%s scale=%.2f shadows=%d gpu=%s" % [RenderingServer.get_current_rendering_method(), Settings.preset, Settings.scale, Settings.shadows, RenderingServer.get_video_adapter_name()])
	for s in SPOTS:
		await _stand(s[1], s[2], s[3], s[4])
		await get_tree().create_timer(SETTLE).timeout
		var n := 0
		var t := 0.0
		var worst := 0.0
		while t < MEASURE:
			await get_tree().process_frame
			var dt := get_process_delta_time()
			t += dt
			n += 1
			worst = maxf(worst, dt)
		var line := "%-20s avg %5.1f fps   worst frame %5.1f ms   draw calls %d" % [s[0], n / t, worst * 1000.0, Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)]
		lines.append(line)
		print("[bench] ", line)
	if out_path != "":
		var f := FileAccess.open(out_path, FileAccess.WRITE)
		f.store_string("\n".join(lines) + "\n")
	get_tree().quit()


func tour(m: Node, dir: String, only: String) -> void:
	main = m
	main.time_scale = 0.0
	DirAccess.make_dir_recursive_absolute(dir)
	if main.hud:
		main.hud.visible = false
	await get_tree().create_timer(2.0).timeout
	for k in SHOTS:
		if only != "" and not (k in only.split(",")):
			continue
		var s: Array = SHOTS[k]
		if s[4] == "at":
			await _at(s)
		elif s[4] != "":
			await _underwater(s[4])
		else:
			await _stand(s[0], s[1], s[2], s[3])
		await get_tree().create_timer(4.0).timeout
		await RenderingServer.frame_post_draw
		var img := get_viewport().get_texture().get_image()
		img.save_png(dir.path_join(k + ".png"))
		Input.action_release("move_forward")
		print("[tour] saved ", dir.path_join(k + ".png"), "  weather=", main.weather.state if main.weather else "-", " cloud=", main.weather.cloud if main.weather else -1.0, " hour=", main.hour)
		if k.begins_with("pt_waterfall") and main.falls:
			var fb: Node3D = main.falls.bases[0].fx
			print("[tour]   falls ", main.falls.state(), " fx visible_in_tree=", fb.is_visible_in_tree(), " mist emitting=", main.falls.bases[0].mist.emitting, " cam=", get_viewport().get_camera_3d().global_position, " base=", main.falls.bases[0].at)
	get_tree().quit()


func _stand(p: Vector3, look: Vector3, hour: float, weather: String) -> void:
	main.hour = hour
	if main.get("weather") != null and main.weather != null:
		main.weather.force(weather)
	var pl: CharacterBody3D = main.player
	pl.set_physics_process(true)
	pl.spring.spring_length = 4.0
	pl.teleport(p, 0.0)
	await get_tree().physics_frame
	await get_tree().physics_frame
	_face(look)


func _at(s: Array) -> void:
	var o: Dictionary = s[5]
	main.hour = s[2]
	if main.weather != null:
		main.weather.force(s[3])
		if s[3] == "storm" or s[3] == "rain":
			main.weather.wet = 1.0
	var pl: CharacterBody3D = main.player
	pl.set_physics_process(true)
	pl.spring.spring_length = o.get("spring", 4.0)
	if o.get("hold", false):
		pl.global_position = s[0]
		pl.velocity = Vector3.ZERO
		pl.set_physics_process(false)
	else:
		pl.teleport(s[0], 0.0, o.get("indoor", false))
	if o.get("swim", false):
		pl.global_position = Vector3(s[0].x, main.water.surface_at(s[0]) - 1.2, s[0].z)
		Input.action_press("move_forward")
	await get_tree().physics_frame
	await get_tree().physics_frame
	_face(s[1])
	if o.get("keep_moving", false):
		pl.pitch = -0.08                   # swim along the surface (forward follows the view in the water)
	pl.cam_pivot.rotation = Vector3(pl.pitch, pl.yaw, 0.0)
	if o.get("swim", false) and not o.get("keep_moving", false):
		await get_tree().create_timer(2.5).timeout
		Input.action_release("move_forward")


func _face(look: Vector3) -> void:
	var pl: CharacterBody3D = main.player
	var cam: Vector3 = pl.camera.global_position
	var d: Vector3 = look - cam
	pl.yaw = atan2(-d.x, -d.z)
	pl.body.rotation.y = pl.yaw
	pl.pitch = clampf(atan2(d.y, Vector2(d.x, d.z).length()), -1.2, 0.6)


## Underwater views: the player is put into deep water and held there (the swim code would float them up).
func _underwater(which: String) -> void:
	main.hour = 12.0
	if main.get("weather") != null and main.weather != null:
		main.weather.force("clear")
	var pl: CharacterBody3D = main.player
	var spots := {
		"park": [Vector3(-5, -2.2, 180), Vector3(10, -4.0, 196)],
		"ocean": [Vector3(300, -3.0, -74), Vector3(360, -14.0, -74)],
		"pool": [Vector3(231, -0.9, -122), Vector3(234, -2.6, -100)],
	}
	var s: Array = spots[which]
	if main.get("water") != null and main.water != null and main.water.has_method("view_spot"):
		s = main.water.view_spot(which, s)
	pl.global_position = s[0]
	pl.velocity = Vector3.ZERO
	pl.set_physics_process(false)
	pl.spring.spring_length = 1.8
	await get_tree().physics_frame
	_face(s[1])
	pl.cam_pivot.rotation = Vector3(pl.pitch, pl.yaw, 0.0)
	await get_tree().create_timer(0.5).timeout
	pl.set_physics_process(false)
