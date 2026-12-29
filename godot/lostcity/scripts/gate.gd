extends CanvasLayer
## The way down and the way up. Lives on the tree's root while it works: covers the screen with fog, lets go of the world you leave,
## loads the other one piece by piece behind the fog, then clears. Kopala and the sea city are never in memory together.
const D := "res://lostcity/"
const DOWN := ["Going in fast...", "The light is getting smaller.", "Deeper.", "Something very big just moved.", "It moved again.", "Clearing the fog...", "There are lights down here."]
static var busy := false
var fog: ColorRect
var line: Label
var mat: ShaderMaterial
var t := 0.0
var said := 0


static func down(tree: SceneTree) -> void:
	if busy:
		return
	busy = true
	var g: CanvasLayer = load(D + "scripts/gate.gd").new()
	tree.root.add_child(g)
	g._go_down()


static func up(tree: SceneTree) -> void:
	if busy:
		return
	busy = true
	var g: CanvasLayer = load(D + "scripts/gate.gd").new()
	tree.root.add_child(g)
	g._go_up()


func _init() -> void:
	layer = 120
	process_mode = Node.PROCESS_MODE_ALWAYS
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
uniform float amount = 0.0; uniform float deep = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float n(vec2 p) { vec2 i = floor(p), f = fract(p); f = f * f * (3.0 - 2.0 * f); return mix(mix(h(i), h(i + vec2(1.0, 0.0)), f.x), mix(h(i + vec2(0.0, 1.0)), h(i + vec2(1.0, 1.0)), f.x), f.y); }
void fragment() {
	vec2 p = UV * vec2(3.2, 1.8); float a = 0.0, k = 0.5;
	for (int i = 0; i < 5; i++) { a += n(p + vec2(TIME * 0.05, TIME * (0.12 + 0.05 * float(i)))) * k; p *= 2.03; k *= 0.5; }
	vec3 c = mix(vec3(0.30, 0.62, 0.72), vec3(0.004, 0.045, 0.085), deep) * (0.55 + a * 0.75);
	c += vec3(0.10, 0.42, 0.52) * smoothstep(0.75, 0.0, distance(UV, vec2(0.5, -0.15))) * (1.0 - deep * 0.75);
	COLOR = vec4(c, clamp(amount * 1.6 - (1.0 - a) * 0.6 * (1.0 - amount), 0.0, 1.0));
}"""
	mat = ShaderMaterial.new()
	mat.shader = sh
	fog = ColorRect.new()
	fog.material = mat
	fog.set_anchors_preset(Control.PRESET_FULL_RECT)
	fog.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(fog)
	line = Label.new()
	line.set_anchors_preset(Control.PRESET_FULL_RECT)
	line.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	line.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	line.add_theme_font_size_override("font_size", 26)
	line.add_theme_color_override("font_color", Color(0.85, 0.97, 1.0))
	line.modulate.a = 0.0
	add_child(line)


func _fade(to: float, s: float) -> void:
	var tw := create_tween()
	tw.tween_method(func(v): mat.set_shader_parameter("amount", v), 1.0 - to, to, s)
	await tw.finished


func _say(s: String) -> void:
	line.text = s
	var tw := create_tween()
	tw.tween_property(line, "modulate:a", 1.0, 0.4)


## everything the sea city needs, loaded on another thread so the fog keeps moving; `held` keeps it until the city has taken it
static func files() -> PackedStringArray:
	var out := PackedStringArray()
	for d in ["tex", "shaders", "kit", "sound"]:
		for f in ResourceLoader.list_directory(D + d):
			if f.get_extension() in ["png", "gdshader", "glb", "mp3"] and not f.begins_with("kraken"):
				if f.get_extension() == "png" and d == "kit":
					continue
				out.append(D + d + "/" + f)
	return out


func _go_down() -> void:
	var tree := get_tree()
	_say(DOWN[0])
	await _fade(1.0, 1.1)
	_let_go(tree)
	for i in 3:
		await tree.process_frame
	_collect("res://")
	var held: Array = []
	var all := files()
	var head := DisplayServer.get_name() == "headless"
	for i in all.size():
		if head:
			held.append(load(all[i]))
		else:
			ResourceLoader.load_threaded_request(all[i])
			while ResourceLoader.load_threaded_get_status(all[i]) == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				await tree.process_frame
			held.append(ResourceLoader.load_threaded_get(all[i]))
		_progress(float(i + 1) / all.size() * 0.7)
	var city: Node3D = (load(D + "lostcity.tscn") as PackedScene).instantiate()
	city.played = true
	city.step_done.connect(_on_step)
	tree.root.add_child(city)
	tree.current_scene = city
	if not city.built:
		await city.finished
	_say("NEW PLACE DISCOVERED")
	await tree.create_timer(1.4).timeout
	busy = false
	var tw := create_tween()
	tw.tween_property(line, "modulate:a", 0.0, 1.6)
	await _fade(0.0, 2.2)
	queue_free()


func _on_step(k: float) -> void:
	_progress(0.7 + 0.3 * k)


func _progress(k: float) -> void:
	mat.set_shader_parameter("deep", k)
	var i := mini(int(k * DOWN.size()), DOWN.size() - 1)
	if i != said:
		said = i
		_say(DOWN[i])


func _go_up() -> void:
	var tree := get_tree()
	mat.set_shader_parameter("deep", 0.8)
	_say("Up. Do not look down.")
	var tw := create_tween()
	tw.tween_method(func(v): mat.set_shader_parameter("deep", v), 0.8, 0.0, 2.0)
	await _fade(1.0, 1.4)
	tree.root.set_meta("from_eye", true)          # Kopala then wakes you up on the pier (scripts/sea/blue_eye.gd)
	_let_go(tree)
	for i in 3:
		await tree.process_frame
	_collect("res://")
	var l: Node = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	tree.root.add_child(l)
	tree.current_scene = l
	busy = false
	line.modulate.a = 0.0
	await _fade(0.0, 0.6)
	queue_free()


## models the old world had asked for in the background (sky isle, ships, reef) and never picked up: take and drop them. Left alone they
## stay in memory and the released app crashes when it closes (found 2026-12-29 on the real Linux app, never in the editor)
func _collect(dir: String) -> void:
	for f in ResourceLoader.list_directory(dir):
		if f.ends_with("/"):
			if not f in ["lostcity/", "addons/", "tools/", ".godot/"]:
				_collect(dir + f)
		elif f.get_extension() in ["glb", "gltf", "tscn", "scn"]:
			if ResourceLoader.load_threaded_get_status(dir + f) != ResourceLoader.THREAD_LOAD_INVALID_RESOURCE:
				print("gate: picked up ", dir + f)
				ResourceLoader.load_threaded_get(dir + f)


func _let_go(tree: SceneTree) -> void:
	var old := tree.current_scene
	tree.current_scene = null
	if old:
		old.queue_free()
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if DisplayServer.is_touchscreen_available() else Input.MOUSE_MODE_CAPTURED
