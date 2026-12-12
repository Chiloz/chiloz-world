extends Node
## The loading screen (G8 start). This is the first scene: it paints the Chiloz World artwork right away, loads the
## game (scenes/game.tscn: the whole world) on a background thread, shows REAL progress, keeps covering the game while
## it builds itself (water, lamps, animals, sound, residents), then fades away into KOPALA.
## Port of the web loader (public/loader/): drifting scenery, sun glow, sparkling sea, seagulls, the airship with its
## thruster, floating motes, the logo dropping in with a shine sweep and twinkles, "Play • Explore • Connect",
## the progress bar with its glow, rotating tips.
## Test hooks: --loadershot=/tmp/x.png saves a picture of the loading screen at --loaderat=0..100 (default 64) and quits.

const GAME := "res://scenes/game.tscn"
const ART := "res://ui/loader/"
const GOLD := Color(1.0, 0.784, 0.239)
const GLOW := Color(0.22, 0.78, 1.0)
const MSGS := [[0.0, "Loading World…"], [15.0, "Loading environments…"], [40.0, "Building KOPALA City…"], [60.0, "Waking up the residents…"], [80.0, "Setting up the sky…"], [92.0, "Almost ready…"]]
const TIPS := [
	"Make friends, explore together and enjoy the adventure!",
	"Press E near a resident to chat with them.",
	"Visit JOKACHI Tower and look out over KOPALA City.",
	"Every pool, lake and the sea is swimmable: Space swims up, C dives.",
	"Follow the river up to the great waterfall on the mountain.",
	"The street lights come on at dusk. KOPALA at night is something else.",
	"Dogs love a pat. Walk up to one and press E.",
	"Collect coins and finish errands in the Kopala Journal (Q).",
	"Sign in with Google to meet your friends online.",
	"Small updates download by themselves. Restart when it says Update ready.",
]

var layer: CanvasLayer
var root: Control
var bg: TextureRect
var sun: TextureRect
var sky: Control             # gulls + motes + sparkles (drawn)
var airship: TextureRect
var thrust: TextureRect
var logo: TextureRect
var logo_mat: ShaderMaterial
var tagline: HBoxContainer
var msg_l: Label
var pct_l: Label
var tip_l: Label
var bar: Control
var ver_l: Label

var target := 0.0            # real progress 0..100
var shown := 0.0             # what the bar shows (eases towards target, never passes it)
var finished := false
var t := 0.0
var _stage := "load"         # load -> build -> wake -> done -> out
var _game: Node
var _tip_i := 0
var _tip_t := 0.0
var _msg := ""
var _label_override := ""
var _out_t := -1.0
var _args := {}
var _wait := 0
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	_rng.seed = 7
	_app_icon()
	_build()
	_tip_i = randi() % TIPS.size()
	tip_l.text = TIPS[_tip_i]
	if _args.has("loadershot"):
		target = float(_args.get("loaderat", "64"))
		shown = target
		_render()
		for i in 40:
			await get_tree().process_frame
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(String(_args.loadershot))
		print("[loader] shot saved ", _args.loadershot)
		get_tree().quit()
		return
	# sub-threads speed loading up on a real screen; a headless run (tests, servers) loads on one thread, which is stable there
	ResourceLoader.load_threaded_request(GAME, "", DisplayServer.get_name() != "headless")


## The app icon in the taskbar / dock (also for builds made before the icon existed), and on Linux an entry in the
## applications menu (~/.local/share/applications/chiloz-world.desktop) so Chiloz World can be found and pinned like
## any other app. Rewritten only when the game was moved or the icon changed.
func _app_icon() -> void:
	var img: Image = (load("res://ui/icon/app_icon.png") as Texture2D).get_image() if ResourceLoader.exists("res://ui/icon/app_icon.png") else null
	if img == null or DisplayServer.get_name() == "headless":
		return
	DisplayServer.set_icon(img)
	if OS.get_name() != "Linux" or OS.has_feature("editor"):
		return
	var home := OS.get_environment("HOME")
	if home == "":
		return
	var exe := OS.get_executable_path()
	if FileAccess.file_exists("/usr/share/applications/chiloz-world.desktop"):
		# installed from the .deb: the system menu entry is there; drop the one an earlier zip copy made (no doubles)
		var mine := home + "/.local/share/applications/chiloz-world.desktop"
		if FileAccess.file_exists(mine) and FileAccess.get_file_as_string(mine).contains("X-Chiloz-Icon"):
			DirAccess.remove_absolute(mine)
		return
	var icon_path := home + "/.local/share/icons/hicolor/256x256/apps/chiloz-world.png"
	var desk_path := home + "/.local/share/applications/chiloz-world.desktop"
	var desk := "[Desktop Entry]\nType=Application\nName=Chiloz World\nGenericName=Game\nComment=KOPALA City, Samfya Beach and everything in between\nExec=\"%s\"\nPath=%s\nIcon=chiloz-world\nTerminal=false\nCategories=Game;AdventureGame;\nStartupWMClass=Chiloz World\nX-Chiloz-Icon=2\n" % [exe, exe.get_base_dir()]
	if FileAccess.file_exists(desk_path) and FileAccess.get_file_as_string(desk_path) == desk:
		return
	DirAccess.make_dir_recursive_absolute(icon_path.get_base_dir())
	DirAccess.make_dir_recursive_absolute(desk_path.get_base_dir())
	var i256 := img.duplicate() as Image
	i256.resize(256, 256, Image.INTERPOLATE_LANCZOS)
	i256.save_png(icon_path)
	var f := FileAccess.open(desk_path, FileAccess.WRITE)
	if f:
		f.store_string(desk)
		print("[loader] added Chiloz World to the applications menu")


## ------------------------------------------------------------------ the scene
func _build() -> void:
	layer = CanvasLayer.new()
	layer.layer = 120                      # above the game's HUD while the game builds itself underneath
	add_child(layer)
	root = Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(root)
	var base := ColorRect.new()            # the web's sky gradient behind everything, in case the picture is slow
	base.set_anchors_preset(Control.PRESET_FULL_RECT)
	base.color = Color(0.043, 0.165, 0.357)
	root.add_child(base)

	bg = TextureRect.new()
	bg.texture = load(ART + "bg-1920.webp")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.set_anchors_preset(Control.PRESET_FULL_RECT)
	bg.modulate.a = 0.0
	root.add_child(bg)

	sun = TextureRect.new()                # warm glow over the painted sun, breathing
	sun.texture = _radial(Color(1.0, 0.93, 0.67, 0.5), Color(1.0, 0.78, 0.35, 0.16), 0.4)
	sun.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sun.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	sun.material = add
	root.add_child(sun)

	var shimmer := ColorRect.new()         # light running over the sea
	shimmer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = _shader("""
shader_type canvas_item;
render_mode blend_add;
void fragment() {
	float x = UV.x * 9.0 + UV.y * 2.0 - TIME * 0.35;
	float s = smoothstep(0.92, 1.0, fract(x)) * 0.09;
	float fade = smoothstep(0.0, 0.7, UV.y) * smoothstep(0.0, 0.25, UV.x);
	COLOR = vec4(vec3(s * fade), 1.0);
}""")
	shimmer.material = sm
	shimmer.anchor_left = 0.46
	shimmer.anchor_right = 1.0
	shimmer.anchor_top = 0.6
	shimmer.anchor_bottom = 0.86
	root.add_child(shimmer)

	sky = Control.new()                    # gulls, sparkles on the water, floating motes
	sky.set_anchors_preset(Control.PRESET_FULL_RECT)
	sky.mouse_filter = Control.MOUSE_FILTER_IGNORE
	sky.draw.connect(_draw_sky)
	root.add_child(sky)

	airship = TextureRect.new()
	airship.texture = load(ART + "airship.webp")
	airship.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	airship.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	airship.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(airship)
	thrust = TextureRect.new()
	thrust.texture = _radial(Color(0.47, 0.9, 1.0, 0.9), Color(0.16, 0.63, 1.0, 0.35), 0.5)
	thrust.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	thrust.material = add
	thrust.mouse_filter = Control.MOUSE_FILTER_IGNORE
	airship.add_child(thrust)

	var vig := ColorRect.new()             # darker at the bottom so the bar and text read well
	vig.set_anchors_preset(Control.PRESET_FULL_RECT)
	vig.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var vm := ShaderMaterial.new()
	vm.shader = _shader("""
shader_type canvas_item;
void fragment() {
	float b = smoothstep(0.58, 1.0, UV.y);
	float a = mix(0.0, 0.9, b * b * 0.7 + b * 0.3);
	a = max(a, (1.0 - smoothstep(0.0, 0.3, UV.y)) * 0.28);
	vec2 c = (UV - vec2(0.5, 0.4)) * vec2(1.0, 1.3);
	a = max(a, smoothstep(0.62, 1.1, length(c)) * 0.35);
	COLOR = vec4(0.016, 0.086, 0.22, a);
}""")
	vig.material = vm
	root.add_child(vig)

	logo = TextureRect.new()
	logo.texture = load(ART + "logo.webp")
	logo.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	logo.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo_mat = ShaderMaterial.new()
	logo_mat.shader = _shader("""
shader_type canvas_item;
uniform float sweep = -1.0;   // the shine band position, -0.4 .. 1.4
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	float d = (UV.x + (1.0 - UV.y) * 0.35) - sweep;
	float band = (1.0 - smoothstep(0.0, 0.09, abs(d))) * 0.55;
	COLOR = vec4(c.rgb + band * c.a, c.a);
}""")
	logo.material = logo_mat
	root.add_child(logo)

	tagline = HBoxContainer.new()
	tagline.alignment = BoxContainer.ALIGNMENT_CENTER
	tagline.add_theme_constant_override("separation", 18)
	tagline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for w in ["Play", "•", "Explore", "•", "Connect"]:
		var l := _label(w, 26, GOLD if w == "•" else Color.WHITE)
		tagline.add_child(l)
	root.add_child(tagline)

	msg_l = _label("Loading World…", 24, Color.WHITE)
	msg_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(msg_l)
	bar = Control.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.draw.connect(_draw_bar)
	root.add_child(bar)
	pct_l = _label("0%", 22, Color.WHITE)
	root.add_child(pct_l)
	tip_l = _label("", 17, Color(0.88, 0.94, 1.0))
	tip_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tip_l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(tip_l)
	ver_l = _label("v" + Boot.version + "  ·  JOKACHI", 13, Color(1, 1, 1, 0.55))
	ver_l.add_theme_constant_override("outline_size", 3)
	root.add_child(ver_l)
	root.resized.connect(_layout)
	_layout()


func _label(text: String, size: int, col: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_outline_color", Color(0.008, 0.075, 0.21, 0.9))
	l.add_theme_constant_override("outline_size", 8)
	l.add_theme_color_override("font_shadow_color", Color(0.008, 0.075, 0.21, 0.6))
	l.add_theme_constant_override("shadow_offset_y", 3)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _shader(code: String) -> Shader:
	var s := Shader.new()
	s.code = code
	return s


func _radial(inner: Color, mid: Color, at: float) -> GradientTexture2D:
	var g := Gradient.new()
	g.set_color(0, inner)
	g.set_color(1, Color(mid.r, mid.g, mid.b, 0.0))
	g.add_point(at, mid)
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 256
	tex.height = 256
	return tex


## everything sized from the screen, like the web's vw/vh/vmin rules
func _layout() -> void:
	var s := root.size
	if s.x < 10:
		return
	var vmin := minf(s.x, s.y)
	var big := maxf(s.x, s.y)
	sun.size = Vector2.ONE * big * 0.46
	sun.position = Vector2(s.x - sun.size.x * 0.48, s.y * 0.28 - sun.size.y * 0.5)
	var aw := clampf(s.x * 0.17, 96.0, 400.0)
	airship.size = Vector2(aw, aw * 362.0 / 564.0)
	thrust.size = Vector2(aw * 0.16, aw * 0.16)
	thrust.position = Vector2(aw * 0.93, airship.size.y * 0.3)
	var lw := minf(minf(s.x * 0.4, s.y * 0.6), 780.0)
	logo.size = Vector2(lw, lw * 650.0 / 1140.0)
	logo.pivot_offset = logo.size * 0.5
	logo.position = Vector2((s.x - lw) * 0.5, maxf(s.y * 0.022, 8.0))
	var fs := int(clampf(vmin * 0.025 + 2.0, 13.0, 28.0))
	for c in tagline.get_children():
		(c as Label).add_theme_font_size_override("font_size", fs)
	tagline.size = Vector2(s.x, fs + 10)
	tagline.position = Vector2(0, logo.position.y + logo.size.y + s.y * 0.012)
	var bw := minf(s.x * 0.62, 760.0)
	var bh := clampf(vmin * 0.032, 16.0, 26.0)
	bar.size = Vector2(bw, bh)
	bar.position = Vector2((s.x - bw) * 0.5 - 30.0, s.y - s.y * 0.12 - bh)
	msg_l.add_theme_font_size_override("font_size", int(clampf(vmin * 0.036, 16.0, 30.0)))
	msg_l.size = Vector2(s.x, 40)
	msg_l.position = Vector2(0, bar.position.y - 46)
	pct_l.add_theme_font_size_override("font_size", int(clampf(vmin * 0.03, 15.0, 26.0)))
	pct_l.position = Vector2(bar.position.x + bw + 14, bar.position.y + bh * 0.5 - 17)
	tip_l.add_theme_font_size_override("font_size", int(clampf(vmin * 0.022, 13.0, 19.0)))
	tip_l.size = Vector2(minf(s.x * 0.8, 900.0), 30)
	tip_l.position = Vector2((s.x - tip_l.size.x) * 0.5, bar.position.y + bh + 14)
	ver_l.position = Vector2(s.x - 190, s.y - 26)


## ------------------------------------------------------------------ every frame
func _process(delta: float) -> void:
	t += delta
	var s := root.size
	# scenery moves
	bg.modulate.a = minf(1.0, bg.modulate.a + delta * 1.2)
	var drift := 0.5 - 0.5 * cos(t / 28.0 * PI)          # 28 s there, 28 s back, like the web
	bg.pivot_offset = s * Vector2(0.35, 0.55)
	bg.scale = Vector2.ONE * lerpf(1.02, 1.08, drift)
	bg.position = Vector2(-0.008 * s.x, 0.004 * s.y) * drift
	sun.modulate.a = 0.78 + 0.22 * sin(t * TAU / 6.0)
	var cruise := 0.5 - 0.5 * cos(t / 16.0 * PI)
	airship.position = Vector2(s.x * (1.0 - 0.032) - airship.size.x + lerpf(-0.026, 0.018, cruise) * s.x,
		s.y * 0.065 - cruise * s.y * 0.01 + sin(t * TAU / 10.0) * airship.size.y * 0.013)
	airship.rotation = deg_to_rad(sin(t * TAU / 10.0) * 1.15)
	thrust.modulate.a = 0.55 + 0.45 * (0.5 + 0.5 * sin(t * TAU / 2.4))
	thrust.scale = Vector2.ONE * (0.85 + 0.3 * (0.5 + 0.5 * sin(t * TAU / 2.4)))
	# logo drops in with a bounce, then floats; a shine runs over it every 4.5 s
	var li := clampf((t - 0.15) / 1.1, 0.0, 1.0)
	var back := 1.0 + 2.2 * pow(li - 1.0, 3) + 1.2 * pow(li - 1.0, 2)     # overshoot ease
	logo.modulate.a = clampf(li * 2.0, 0.0, 1.0)
	logo.scale = Vector2.ONE * lerpf(0.55, 1.0, back)
	logo.position.y = maxf(s.y * 0.022, 8.0) + (1.0 - back) * -s.y * 0.08 + sin(t * TAU / 12.0) * logo.size.y * 0.009
	logo.rotation = deg_to_rad(sin(t * TAU / 12.0) * 0.4) if li >= 1.0 else 0.0
	var sh := fmod(maxf(t - 2.0, 0.0), 4.5) / 4.5
	logo_mat.set_shader_parameter("sweep", lerpf(-0.4, 1.4, clampf(sh / 0.45, 0.0, 1.0)) if t > 2.0 else -1.0)
	tagline.modulate.a = clampf((t - 1.0) / 0.9, 0.0, 1.0)
	sky.queue_redraw()
	# tips rotate every 5 s
	_tip_t += delta
	if _tip_t > 5.0 and not finished:
		_tip_t = 0.0
		_tip_i = (_tip_i + 1) % TIPS.size()
		var tw := create_tween()
		tw.tween_property(tip_l, "modulate:a", 0.0, 0.3)
		tw.tween_callback(func(): tip_l.text = TIPS[_tip_i])
		tw.tween_property(tip_l, "modulate:a", 1.0, 0.3)
	if _args.has("loadershot"):
		return
	_progress()
	# the bar eases towards the real value, never passes it, and never shows 100 before the game is really ready
	var cap := 100.0 if finished else minf(target, 99.0)
	if shown < cap:
		shown = minf(cap, shown + maxf(0.15 * delta * 60.0, (cap - shown) * 0.12 * delta * 60.0))
	_render()
	if finished and shown >= 99.95 and _out_t < 0.0:
		_out_t = 0.0
		_set_msg("Welcome to Chiloz World!")
	if _out_t >= 0.0:
		_out_t += delta
		var k := clampf((_out_t - 0.7) / 0.9, 0.0, 1.0)            # hold "Welcome" for 0.7 s, then fade out
		root.modulate.a = 1.0 - k
		root.pivot_offset = s * 0.5
		root.scale = Vector2.ONE * (1.0 + 0.04 * k)
		if k >= 1.0:
			queue_free()


## real progress: background load (0-75), building the world (75-85), the game setting itself up (85-100)
func _progress() -> void:
	match _stage:
		"load":
			var p := []
			var st := ResourceLoader.load_threaded_get_status(GAME, p)
			if st == ResourceLoader.THREAD_LOAD_IN_PROGRESS:
				target = maxf(target, float(p[0]) * 75.0)
			elif st == ResourceLoader.THREAD_LOAD_LOADED:
				target = 75.0
				_label_override = "Building KOPALA City…"
				_stage = "build"
				_wait = 2                         # let this frame paint before the long instantiate
			else:
				_label_override = "Chiloz World could not start. Please reinstall it."
				_stage = "failed"
		"build":
			_wait -= 1
			if _wait > 0:
				return
			var packed: PackedScene = ResourceLoader.load_threaded_get(GAME)
			_game = packed.instantiate()
			get_tree().root.add_child(_game)
			get_tree().current_scene = _game
			get_tree().root.move_child(self, -1)
			target = 85.0
			_label_override = "Waking up the residents…"
			_stage = "wake"
		"wake":
			if _game.get("_spawned"):
				target = 96.0
				_label_override = "Setting up the sky…"
				_stage = "settle"
				_wait = 20                        # a few frames so the first real picture is ready underneath
			else:
				target = minf(target + 0.05, 92.0)
		"settle":
			_wait -= 1
			if _wait <= 0 or _args.has("shot"):
				finished = true
				target = 100.0
				_stage = "done"
				if _args.has("shot") or DisplayServer.get_name() == "headless":
					queue_free()                  # screenshots and tests: no fade


func _render() -> void:
	var v := int(floor(shown))
	pct_l.text = "%d%%" % v
	if _label_override != "" and not finished:
		_set_msg(_label_override if shown >= 70.0 or _stage == "failed" else _msg_for(shown))
	elif not finished:
		_set_msg(_msg_for(shown))
	bar.queue_redraw()


func _msg_for(p: float) -> String:
	var m: String = MSGS[0][1]
	for e in MSGS:
		if p >= e[0]:
			m = e[1]
	return m


func _set_msg(text: String) -> void:
	if text == _msg:
		return
	_msg = text
	var tw := create_tween()
	tw.tween_property(msg_l, "modulate:a", 0.0, 0.15)
	tw.tween_callback(func(): msg_l.text = text)
	tw.tween_property(msg_l, "modulate:a", 1.0, 0.15)


## ------------------------------------------------------------------ drawing
func _draw_bar() -> void:
	var sz := bar.size
	var r := sz.y * 0.5
	var track := StyleBoxFlat.new()
	track.bg_color = Color(0.016, 0.086, 0.22, 0.62)
	track.border_color = Color(1, 1, 1, 0.35)
	track.set_border_width_all(2)
	track.set_corner_radius_all(int(r))
	track.shadow_color = Color(0, 0, 0, 0.35)
	track.shadow_size = 8
	bar.draw_style_box(track, Rect2(Vector2.ZERO, sz))
	var w := (sz.x - 6.0) * shown / 100.0
	if w < 2.0:
		return
	var fr := Rect2(3, 3, maxf(w, sz.y - 6.0), sz.y - 6.0)
	var fill := StyleBoxFlat.new()
	fill.bg_color = GLOW
	fill.set_corner_radius_all(int(r - 3))
	fill.shadow_color = Color(GLOW.r, GLOW.g, GLOW.b, 0.55)
	fill.shadow_size = 10
	bar.draw_style_box(fill, fr)
	# a lighter top half and a gold tip
	var hi := StyleBoxFlat.new()
	hi.bg_color = Color(0.75, 0.95, 1.0, 0.35)
	hi.set_corner_radius_all(int(r - 4))
	bar.draw_style_box(hi, Rect2(fr.position + Vector2(4, 2), Vector2(maxf(fr.size.x - 8, 2), fr.size.y * 0.38)))
	# a highlight running along the fill
	var run := fmod(t * 0.6, 1.0)
	var gx := fr.position.x + fr.size.x * run
	for i in 12:
		var a := (1.0 - absf(i - 6.0) / 6.0) * 0.22
		bar.draw_rect(Rect2(gx + (i - 6) * 3.0, fr.position.y + 2, 3, fr.size.y - 4), Color(1, 1, 1, a))
	var tip := fr.position + Vector2(fr.size.x - fr.size.y * 0.5, fr.size.y * 0.5)
	bar.draw_circle(tip, fr.size.y * 0.42, Color(1.0, 0.9, 0.55, 0.9))
	bar.draw_circle(tip, fr.size.y * 0.9, Color(1.0, 0.85, 0.35, 0.18))


func _draw_sky() -> void:
	var s := root.size
	# seagulls crossing the sky (3, like the web), flapping
	for g in [[0.19, 26.0, -4.0, 34.0], [0.11, 34.0, -17.0, 26.0], [0.27, 41.0, -29.0, 20.0]]:
		var p := fmod(t - float(g[2]) + 1000.0, float(g[1])) / float(g[1])
		var x := -60.0 + p * (s.x + 140.0)
		var y: float = s.y * float(g[0]) - p * 40.0
		var w: float = float(g[3]) * clampf(s.x / 1280.0, 0.7, 1.6)
		var flap := 0.5 + 0.5 * sin(t * TAU * 1.0)
		_gull(Vector2(x, y), w, lerpf(1.0, 0.5, flap))
	# sparkles on the water (right side, lower part)
	_rng.seed = 11
	for i in 22:
		var px := s.x * _rng.randf_range(0.52, 1.0)
		var py := s.y * _rng.randf_range(0.64, 0.86)
		var per := _rng.randf_range(1.6, 3.4)
		var ph := _rng.randf() * per
		var k := sin(fmod(t + ph, per) / per * PI)
		var sz := _rng.randf_range(2.0, 5.0) * k
		if k > 0.05:
			sky.draw_circle(Vector2(px, py), sz * 2.2, Color(1, 1, 1, 0.12 * k))
			sky.draw_circle(Vector2(px, py), sz * 0.6, Color(1, 1, 1, 0.9 * k))
	# warm motes floating up
	_rng.seed = 23
	for i in 34:
		var sp := _rng.randf_range(14.0, 40.0)
		var x0 := _rng.randf() * s.x
		var y0 := _rng.randf() * s.y
		var y := fmod(y0 - t * sp + s.y * 10.0, s.y + 40.0) - 20.0
		var x := x0 + sin(t * _rng.randf_range(0.3, 0.8) + i) * 18.0
		var r := _rng.randf_range(1.0, 2.6)
		var a := (0.25 + 0.35 * (0.5 + 0.5 * sin(t * 1.7 + i))) * clampf(y / s.y * 1.4, 0.0, 1.0)
		sky.draw_circle(Vector2(x, y), r * 2.5, Color(1.0, 0.92, 0.7, a * 0.18))
		sky.draw_circle(Vector2(x, y), r, Color(1.0, 0.95, 0.8, a))


func _gull(c: Vector2, w: float, lift: float) -> void:
	# two wing arcs that meet at the body; "lift" flattens them as the wings beat
	var h := w * 0.32 * lift
	for side in [-1.0, 1.0]:
		var pts := PackedVector2Array()
		for i in 7:
			var u := float(i) / 6.0
			pts.append(c + Vector2(side * u * w * 0.5, -sin(u * PI) * h + u * u * h * 0.6))
		sky.draw_polyline(pts, Color(1, 1, 1, 0.92), maxf(1.6, w * 0.07), true)
