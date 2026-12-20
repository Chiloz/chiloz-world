extends Control
## MINIMAP (2026-12-20, Josaphat: "can I get a mini-map like I used to in the browser? The map is really needed, however
## it should not expose the hidden islands").
##
##  * A round, heading-up minimap top-right under TRAVEL: the land turns with you, your arrow always points up, N marks
##    north. Built from a real top-down photo of the world (godot/data/minimap.jpg, baked by tools/mapshot.gd +
##    tools/godot/mapfinish.py), drawn by one small shader, so it costs almost nothing.
##  * Click it, or press N, for the BIG MAP (north up, the whole land): place names (click one to travel there),
##    you, other players, today's race starts, and your story goal. Esc / N / click outside closes it.
##  * What it never shows: the sky isles (kilometres out at sea, outside the map), the Mweru Queen, Old Kopala and the
##    cave behind the falls (under water / inside rock, never in the photo, never marked). The story goal is only
##    drawn when it is a place on the land or the near sea, never a sky isle.
##  * Hidden inside homes, the cave and up on the sky isles (you are off the map there).
##  * Settings -> Player -> "Minimap".

const X0 := -460.0                 # tools/mapshot.gd bounds
const Z0 := -470.0
const SIZE := 1000.0
const SMALL := 176.0               # minimap diameter (px)
const RADIUS_M := 120.0            # metres from the centre to the edge of the minimap
const SEA := Color(0.04, 0.16, 0.3)

var main: Node
var player: Node3D
var tex: Texture2D
var _mat: ShaderMaterial
var _small: TextureRect
var _overlay: Control              # markers on the small map
var _big: Control                  # the big map (full screen)
var _big_img: TextureRect
var _big_overlay: Control
var _labels: Array = []            # big map place buttons
var big_open := false


const SHADER := """
shader_type canvas_item;
uniform sampler2D map : filter_linear_mipmap;
uniform vec2 center = vec2(0.5);     // player, in map uv
uniform float span = 0.24;           // map uv from the centre to the edge
uniform float angle = 0.0;           // heading: the map turns by this
uniform vec4 sea : source_color = vec4(0.04, 0.16, 0.3, 1.0);
void fragment() {
	vec2 p = UV - 0.5;
	float r = length(p);
	float c = cos(angle), s = sin(angle);
	vec2 q = vec2(c * p.x - s * p.y, s * p.x + c * p.y);
	vec2 uv = center + q * 2.0 * span;
	vec4 col = (uv.x < 0.0 || uv.y < 0.0 || uv.x > 1.0 || uv.y > 1.0) ? sea : texture(map, uv);
	float ring = smoothstep(0.455, 0.47, r);
	col.rgb = mix(col.rgb, vec3(0.97, 0.82, 0.35), ring * (1.0 - smoothstep(0.49, 0.5, r)));
	col.rgb *= 1.0 - smoothstep(0.30, 0.47, r) * 0.18;
	COLOR = vec4(col.rgb, 1.0 - smoothstep(0.49, 0.5, r));
}
"""


func setup(m: Node, hud_root: Node) -> void:
	main = m
	player = m.player
	name = "Minimap"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hud_root.add_child(self)
	tex = load("res://data/minimap.jpg")
	_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER
	_mat.shader = sh
	_mat.set_shader_parameter("map", tex)
	_mat.set_shader_parameter("sea", SEA)
	_mat.set_shader_parameter("span", RADIUS_M / SIZE)
	_small = TextureRect.new()
	_small.texture = _white()
	_small.material = _mat
	_small.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_small.custom_minimum_size = Vector2(SMALL, SMALL)
	_small.size = Vector2(SMALL, SMALL)
	_small.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	_small.position = Vector2(-SMALL - 14.0, 58.0)
	_small.anchor_left = 1.0
	_small.anchor_right = 1.0
	_small.offset_left = -SMALL - 14.0
	_small.offset_right = -14.0
	_small.offset_top = 58.0
	_small.offset_bottom = 58.0 + SMALL
	_small.mouse_filter = Control.MOUSE_FILTER_STOP
	_small.tooltip_text = "Map (N)"
	_small.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			toggle_big())
	add_child(_small)
	_overlay = Control.new()
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_overlay.draw.connect(_draw_small)
	_small.add_child(_overlay)
	_build_big()


func _white() -> Texture2D:
	var img := Image.create(4, 4, false, Image.FORMAT_RGBA8)
	img.fill(Color.WHITE)
	return ImageTexture.create_from_image(img)


static func to_uv(p: Vector3) -> Vector2:
	return Vector2((p.x - X0) / SIZE, (p.z - Z0) / SIZE)


func _heading() -> float:
	return float(player.get("yaw")) if player.get("yaw") != null else 0.0


## somewhere you cannot see the land from: a room, the cave, a sky isle, far out at sea
func off_map() -> bool:
	var p := player.global_position
	var uv := to_uv(p)
	return p.y > 120.0 or p.y < -70.0 or uv.x < -0.05 or uv.y < -0.05 or uv.x > 1.05 or uv.y > 1.05


func _process(_dt: float) -> void:
	if player == null:
		return
	var on := bool(Settings.get("minimap")) if Settings.get("minimap") != null else true
	_small.visible = on and not off_map()
	if _small.visible:
		_mat.set_shader_parameter("center", to_uv(player.global_position))
		_mat.set_shader_parameter("angle", -_heading())
		_overlay.queue_redraw()
	if big_open:
		_big_overlay.queue_redraw()


## world -> small map pixels (same turn as the shader)
func _small_px(p: Vector3) -> Vector2:
	var d := Vector2(p.x - player.global_position.x, p.z - player.global_position.z) / (RADIUS_M * 2.0)
	var a := _heading()
	var c := cos(a)
	var s := sin(a)
	var q := Vector2(c * d.x - s * d.y, s * d.x + c * d.y)
	return (q + Vector2(0.5, 0.5)) * SMALL


func _markers() -> Array:
	var out: Array = []                                  # [Vector3, kind, label]
	if main.story and main.story.has_method("goal_pos"):
		var st: Array = main.story._steps()
		var step: int = main.story.step
		if step < st.size() and not (String(st[step].goal) in ["isle", "shard3"]):
			var g: Vector3 = main.story.goal_pos()
			if g != Vector3.INF and g.y < 120.0:
				var uv := to_uv(g)
				if uv.x >= 0.0 and uv.y >= 0.0 and uv.x <= 1.0 and uv.y <= 1.0:
					out.append([g, "goal", "Story"])
	if main.challenges and main.get("challenges"):
		for c in main.challenges.today:
			if c.kind == "race" and not main.challenges.is_paid(c):
				out.append([c.from, "race", String(c.title)])
	if main.remote and main.remote.get("R"):
		for uid in main.remote.R:
			var r: Dictionary = main.remote.R[uid]
			if r.get("node") and is_instance_valid(r.node) and (r.node as Node3D).visible:
				out.append([(r.node as Node3D).global_position, "friend", String(r.get("name", ""))])
	return out


func _draw_small() -> void:
	var c := Vector2(SMALL, SMALL) * 0.5
	for mk in _markers():
		var px := _small_px(mk[0])
		var r := px - c
		var edge := SMALL * 0.5 - 9.0
		if r.length() > edge:
			if mk[1] != "goal":
				continue
			px = c + r.normalized() * edge                  # the story goal sticks to the rim
		_mark(_overlay, px, mk[1], 1.0)
	# north
	var n := _small_px(player.global_position + Vector3(0, 0, -RADIUS_M * 0.9)) - c
	var np := c + n.normalized() * (SMALL * 0.5 - 11.0)
	_overlay.draw_circle(np, 8.0, Color(0.05, 0.07, 0.12, 0.85))
	_overlay.draw_string(ThemeDB.fallback_font, np + Vector2(-4.5, 4.5), "N", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 0.85, 0.4))
	# you: an arrow pointing up (the way you look)
	_arrow(_overlay, c, 0.0, 1.0)


func _arrow(cv: Control, at: Vector2, ang: float, k: float) -> void:
	var pts := PackedVector2Array([Vector2(0, -9), Vector2(6.5, 7), Vector2(0, 3.5), Vector2(-6.5, 7)])
	for i in pts.size():
		pts[i] = at + pts[i].rotated(ang) * k
	cv.draw_colored_polygon(pts, Color(1.0, 0.85, 0.3))
	var outline := pts.duplicate()
	outline.append(pts[0])
	cv.draw_polyline(outline, Color(0.1, 0.08, 0.05), 1.6, true)


func _mark(cv: Control, at: Vector2, kind: String, k: float) -> void:
	match kind:
		"goal":
			var star := PackedVector2Array()
			for i in 10:
				var r := (8.0 if i % 2 == 0 else 3.6) * k
				var a := -PI / 2 + i * PI / 5
				star.append(at + Vector2(cos(a), sin(a)) * r)
			cv.draw_colored_polygon(star, Color(1.0, 0.78, 0.2))
		"race":
			cv.draw_line(at + Vector2(0, 6) * k, at + Vector2(0, -7) * k, Color(0.15, 0.12, 0.1), 1.6 * k)
			cv.draw_colored_polygon(PackedVector2Array([at + Vector2(0, -7) * k, at + Vector2(8, -4) * k, at + Vector2(0, -1) * k]), Color(1.0, 0.45, 0.2))
		"friend":
			cv.draw_circle(at, 5.0 * k, Color(0.35, 0.8, 1.0))
			cv.draw_arc(at, 5.0 * k, 0, TAU, 16, Color(0.05, 0.1, 0.2), 1.4)


# ------------------------------------------------------------------ the big map
func _build_big() -> void:
	_big = Control.new()
	_big.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_big.visible = false
	_big.mouse_filter = Control.MOUSE_FILTER_STOP
	_big.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT:
			toggle_big())
	add_child(_big)
	var dim := ColorRect.new()
	dim.color = Color(0.02, 0.03, 0.06, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_big.add_child(dim)
	_big_img = TextureRect.new()
	_big_img.texture = tex
	_big_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_big_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_big_img.mouse_filter = Control.MOUSE_FILTER_PASS
	_big.add_child(_big_img)
	_big_overlay = Control.new()
	_big_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_big_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_big_overlay.draw.connect(_draw_big)
	_big_img.add_child(_big_overlay)
	var title := Label.new()
	title.text = "KOPALA · MAP   (click a place to travel · N or Esc to close)"
	title.add_theme_font_size_override("font_size", 15)
	title.add_theme_color_override("font_color", Color(1, 0.85, 0.4))
	title.position = Vector2(18, 14)
	_big.add_child(title)


func _layout_big() -> void:
	var vs := get_viewport_rect().size
	var side := minf(vs.x, vs.y) - 70.0
	_big_img.size = Vector2(side, side)
	_big_img.position = (vs - Vector2(side, side)) * 0.5 + Vector2(0, 12)
	for b in _labels:
		b.queue_free()
	_labels.clear()
	if main.hud == null:
		return
	for pl in main.hud.PLACES:
		var id: String = pl[0]
		if String(pl[3]) == "sky" or not main.spots.has(id):
			continue                                  # sky isles are never on the map
		var sp: Dictionary = main.spots[id]
		var uv := to_uv(Vector3(float(sp.x), 0, float(sp.z)))
		if uv.x < 0.0 or uv.y < 0.0 or uv.x > 1.0 or uv.y > 1.0:
			continue
		var b := Button.new()
		b.text = String(pl[1])
		b.flat = false
		b.add_theme_font_size_override("font_size", 13)
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "Travel to " + String(pl[1])
		var nm := String(pl[1])
		b.pressed.connect(func():
			toggle_big()
			if main.hud.has_method("_travel_to"):
				main.hud._travel_to(id, nm))
		_big_img.add_child(b)
		b.reset_size()
		b.position = uv * side - Vector2(b.size.x * 0.5, b.size.y + 6.0)
		_labels.append(b)


func toggle_big() -> void:
	big_open = not big_open
	_big.visible = big_open
	if big_open:
		_layout_big()
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func _draw_big() -> void:
	var side := _big_img.size.x
	for mk in _markers():
		_mark(_big_overlay, to_uv(mk[0]) * side, mk[1], 1.4)
		if mk[1] != "friend":
			continue
		_big_overlay.draw_string(ThemeDB.fallback_font, to_uv(mk[0]) * side + Vector2(8, 4), String(mk[2]), HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)
	if not off_map():
		var a := _heading()
		_arrow(_big_overlay, to_uv(player.global_position) * side, -a, 1.6)
	# north arrow + scale bar
	_big_overlay.draw_string(ThemeDB.fallback_font, Vector2(side - 26, 26), "N ↑", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1, 0.85, 0.4))
	var px100 := 100.0 / SIZE * side
	_big_overlay.draw_line(Vector2(16, side - 18), Vector2(16 + px100, side - 18), Color.WHITE, 3.0)
	_big_overlay.draw_string(ThemeDB.fallback_font, Vector2(16, side - 26), "100 m", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color.WHITE)


func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		var k := (e as InputEventKey).keycode
		if k == KEY_N and not (get_viewport().gui_get_focus_owner() is LineEdit):
			toggle_big()
			get_viewport().set_input_as_handled()
		elif k == KEY_ESCAPE and big_open:
			toggle_big()
			get_viewport().set_input_as_handled()
