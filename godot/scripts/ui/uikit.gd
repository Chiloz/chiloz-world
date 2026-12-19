class_name UIKit
extends RefCounted
## 2026-12-19 (UI update): the one look for every Chiloz World panel.
##
## * Navy "glass" panels with a gold accent, buttons with a little depth (they sink when pressed).
## * Kenney UI pack (godot/kenney/ui, CC0): yellow depth buttons for main actions (type variation "PrimaryButton"),
##   check boxes, the Kenney Future font for titles, click / switch sounds (scripts/sound/sound.gd).
## * Our own kit (godot/ui/kit, drawn by tools/godot/makeuikit.py): toggle switches (CheckButton), slider knob, icons.
## hud.gd puts theme() on its root, so every Control under the HUD gets this look unless it overrides it.

const GOLD := Color(0.98, 0.78, 0.25)
const GOLD_SOFT := Color(1.0, 0.86, 0.5)
const INK := Color(0.04, 0.07, 0.14, 0.82)
const PANEL := Color(0.05, 0.08, 0.16, 0.96)
const CARD := Color(1, 1, 1, 0.045)
const TEXT := Color(0.92, 0.95, 1.0)
const MUTED := Color(0.66, 0.74, 0.88)
const KIT := "res://ui/kit/"
const KUI := "res://kenney/ui/"

static var _theme: Theme
static var _title: Font


static func tex(name: String) -> Texture2D:
	var p := (KIT + name + ".png") if not name.contains("/") else (KUI + name + ".png")
	return load(p) as Texture2D


static func title_font() -> Font:
	if _title == null:
		_title = load(KUI + "Font/Kenney Future.ttf") as Font
	return _title


## A label in the Kenney title font (headings, panel titles)
static func title(text: String, size := 22, col := GOLD) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", title_font())
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	l.add_theme_constant_override("shadow_offset_y", 2)
	return l


static func small(text: String, col := MUTED, size := 13) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", col)
	l.add_theme_font_size_override("font_size", size)
	return l


## rounded flat box; `depth` = a darker bottom edge so it looks like a key you can press
static func box(c: Color, r := 10, depth := 0, border := Color(0, 0, 0, 0), bw := 0) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(r)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 6
	s.content_margin_bottom = 6 + depth
	if bw > 0:
		s.border_color = border
		s.set_border_width_all(bw)
	if depth > 0:
		s.border_width_bottom = depth
		s.border_color = Color(c.r * 0.45, c.g * 0.45, c.b * 0.45, minf(1.0, c.a + 0.1)) if bw == 0 else border
	s.anti_aliasing = true
	return s


static func panel_box() -> StyleBoxFlat:
	var s := box(PANEL, 18, 0, Color(GOLD, 0.35), 1)
	s.shadow_color = Color(0, 0, 0, 0.45)
	s.shadow_size = 18
	s.shadow_offset = Vector2(0, 6)
	s.content_margin_left = 18
	s.content_margin_right = 18
	s.content_margin_top = 14
	s.content_margin_bottom = 14
	return s


## a Kenney texture as a 9-slice box
static func kbox(name: String, m: Vector4, pad := Vector4(16, 8, 16, 12)) -> StyleBoxTexture:
	var s := StyleBoxTexture.new()
	s.texture = tex(name)
	s.texture_margin_left = m.x
	s.texture_margin_top = m.y
	s.texture_margin_right = m.z
	s.texture_margin_bottom = m.w
	s.content_margin_left = pad.x
	s.content_margin_top = pad.y
	s.content_margin_right = pad.z
	s.content_margin_bottom = pad.w
	return s


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	# ---- buttons: navy with a key-like bottom edge; pressed sinks (no bottom edge, text lower)
	var n := box(Color(0.10, 0.16, 0.30, 0.92), 10, 3)
	var h := box(Color(0.15, 0.24, 0.44, 0.96), 10, 3)
	var p := box(Color(0.30, 0.23, 0.07, 0.98), 10, 0, Color(GOLD, 0.8), 1)
	p.content_margin_top = 8
	p.content_margin_bottom = 7
	var dis := box(Color(0.10, 0.14, 0.22, 0.55), 10, 0)
	for ty in ["Button", "OptionButton", "MenuButton"]:
		t.set_stylebox("normal", ty, n)
		t.set_stylebox("hover", ty, h)
		t.set_stylebox("pressed", ty, p)
		t.set_stylebox("hover_pressed", ty, p)
		t.set_stylebox("disabled", ty, dis)
		t.set_stylebox("focus", ty, StyleBoxEmpty.new())
		t.set_color("font_color", ty, TEXT)
		t.set_color("font_hover_color", ty, Color.WHITE)
		t.set_color("font_pressed_color", ty, GOLD_SOFT)
		t.set_color("font_hover_pressed_color", ty, GOLD_SOFT)
		t.set_color("font_disabled_color", ty, Color(TEXT, 0.4))
		t.set_constant("icon_max_width", ty, 22)
		t.set_constant("h_separation", ty, 8)
	var chev: Image = tex("ic_chevron").get_image()
	chev.resize(18, 18, Image.INTERPOLATE_LANCZOS)
	t.set_icon("arrow", "OptionButton", ImageTexture.create_from_image(chev))
	t.set_color("modulate_arrow", "OptionButton", Color(1, 1, 1, 0.8))
	# ---- the Kenney yellow key for the main action of a panel
	t.set_type_variation("PrimaryButton", "Button")
	var m := Vector4(14, 10, 14, 16)
	t.set_stylebox("normal", "PrimaryButton", kbox("Yellow/button_rectangle_depth_gradient", m, Vector4(18, 8, 18, 14)))
	t.set_stylebox("hover", "PrimaryButton", kbox("Yellow/button_rectangle_depth_flat", m, Vector4(18, 8, 18, 14)))
	var pp := kbox("Yellow/button_rectangle_gradient", Vector4(14, 10, 14, 10), Vector4(18, 12, 18, 10))
	t.set_stylebox("pressed", "PrimaryButton", pp)
	t.set_stylebox("hover_pressed", "PrimaryButton", pp)
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color"]:
		t.set_color(k, "PrimaryButton", Color(0.25, 0.15, 0.02))
	t.set_font("font", "PrimaryButton", title_font())
	# ---- tab rail (Settings): flat until chosen, chosen = gold edge + lighter
	t.set_type_variation("TabButton", "Button")
	var tn := box(Color(0, 0, 0, 0), 10)
	tn.content_margin_left = 14
	var th := box(Color(1, 1, 1, 0.06), 10)
	th.content_margin_left = 14
	var tp := box(Color(GOLD, 0.16), 10, 0)
	tp.border_width_left = 4
	tp.border_color = GOLD
	tp.content_margin_left = 14
	t.set_stylebox("normal", "TabButton", tn)
	t.set_stylebox("hover", "TabButton", th)
	t.set_stylebox("pressed", "TabButton", tp)
	t.set_stylebox("hover_pressed", "TabButton", tp)
	t.set_color("font_color", "TabButton", MUTED)
	t.set_color("font_pressed_color", "TabButton", GOLD_SOFT)
	t.set_color("font_hover_pressed_color", "TabButton", GOLD_SOFT)
	t.set_constant("h_separation", "TabButton", 10)
	# ---- segmented control (quality Low / Medium / High)
	t.set_type_variation("SegButton", "Button")
	var sn := box(Color(1, 1, 1, 0.06), 8)
	var sh := box(Color(1, 1, 1, 0.12), 8)
	var sp := box(GOLD, 8)
	t.set_stylebox("normal", "SegButton", sn)
	t.set_stylebox("hover", "SegButton", sh)
	t.set_stylebox("pressed", "SegButton", sp)
	t.set_stylebox("hover_pressed", "SegButton", sp)
	t.set_color("font_pressed_color", "SegButton", Color(0.2, 0.12, 0.0))
	t.set_color("font_hover_pressed_color", "SegButton", Color(0.2, 0.12, 0.0))
	# ---- round icon buttons in the top bar / panel corners
	t.set_type_variation("IconButton", "Button")
	t.set_stylebox("normal", "IconButton", box(INK, 20))
	t.set_stylebox("hover", "IconButton", box(Color(0.15, 0.24, 0.44, 0.96), 20))
	t.set_stylebox("pressed", "IconButton", box(Color(0.30, 0.23, 0.07, 0.98), 20))
	t.set_constant("icon_max_width", "IconButton", 20)
	# ---- check boxes (Kenney) and switches (our kit)
	t.set_icon("checked", "CheckBox", tex("Yellow/check_square_color_checkmark"))
	t.set_icon("unchecked", "CheckBox", tex("Grey/check_square_grey"))
	t.set_icon("checked_disabled", "CheckBox", tex("Grey/check_square_grey_checkmark"))
	t.set_icon("unchecked_disabled", "CheckBox", tex("Grey/check_square_grey"))
	for ty in ["CheckBox", "CheckButton"]:
		t.set_constant("icon_max_width", ty, 0)       # not squeezed like button icons
		t.set_stylebox("normal", ty, StyleBoxEmpty.new())
		t.set_stylebox("hover", ty, StyleBoxEmpty.new())
		t.set_stylebox("pressed", ty, StyleBoxEmpty.new())
		t.set_stylebox("hover_pressed", ty, StyleBoxEmpty.new())
		t.set_stylebox("focus", ty, StyleBoxEmpty.new())
		t.set_color("font_color", ty, TEXT)
		t.set_color("font_hover_color", ty, Color.WHITE)
		t.set_color("font_pressed_color", ty, TEXT)
		t.set_color("font_hover_pressed_color", ty, Color.WHITE)
	var half := func(nm: String) -> Texture2D:
		var img: Image = tex(nm).get_image()
		img.resize(img.get_width() / 2, img.get_height() / 2, Image.INTERPOLATE_LANCZOS)
		return ImageTexture.create_from_image(img)
	t.set_icon("checked", "CheckButton", half.call("switch_on"))
	t.set_icon("unchecked", "CheckButton", half.call("switch_off"))
	t.set_icon("checked_disabled", "CheckButton", half.call("switch_on_disabled"))
	t.set_icon("unchecked_disabled", "CheckButton", half.call("switch_off_disabled"))
	# ---- sliders: soft track, gold fill, gold knob
	var tr := box(Color(1, 1, 1, 0.12), 4)
	tr.content_margin_top = 3
	tr.content_margin_bottom = 3
	var fill := box(GOLD, 4)
	fill.content_margin_top = 3
	fill.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", tr)
	t.set_stylebox("grabber_area", "HSlider", fill)
	t.set_stylebox("grabber_area_highlight", "HSlider", fill)
	t.set_icon("grabber", "HSlider", half.call("knob"))
	t.set_icon("grabber_highlight", "HSlider", half.call("knob_hl"))
	# ---- drop-down lists, tooltips
	var pm := box(Color(0.06, 0.10, 0.20, 0.98), 10, 0, Color(GOLD, 0.35), 1)
	pm.content_margin_top = 6
	pm.content_margin_bottom = 6
	t.set_stylebox("panel", "PopupMenu", pm)
	t.set_stylebox("hover", "PopupMenu", box(Color(GOLD, 0.22), 6))
	t.set_color("font_color", "PopupMenu", TEXT)
	t.set_color("font_hover_color", "PopupMenu", Color.WHITE)
	t.set_constant("v_separation", "PopupMenu", 8)
	t.set_icon("radio_checked", "PopupMenu", tex("Yellow/check_round_color"))
	t.set_icon("radio_unchecked", "PopupMenu", tex("Grey/check_round_grey"))
	t.set_stylebox("panel", "TooltipPanel", box(Color(0.04, 0.07, 0.14, 0.96), 8, 0, Color(GOLD, 0.4), 1))
	# ---- scroll bars: thin, gold handle
	var sb := box(Color(1, 1, 1, 0.05), 4)
	sb.content_margin_left = 3
	sb.content_margin_right = 3
	t.set_stylebox("scroll", "VScrollBar", sb)
	t.set_stylebox("grabber", "VScrollBar", box(Color(GOLD, 0.55), 4))
	t.set_stylebox("grabber_highlight", "VScrollBar", box(Color(GOLD, 0.85), 4))
	t.set_stylebox("grabber_pressed", "VScrollBar", box(GOLD, 4))
	t.set_stylebox("panel", "PanelContainer", panel_box())
	t.set_color("font_color", "Label", TEXT)
	_theme = t
	return t


## a button with an icon from the kit (or a Kenney path) and optional text
static func icon_button(icon_name: String, text := "", variation := "IconButton") -> Button:
	var b := Button.new()
	b.icon = tex(icon_name)
	b.text = text
	b.theme_type_variation = variation
	b.focus_mode = Control.FOCUS_NONE
	b.expand_icon = false
	b.add_theme_constant_override("icon_max_width", 20)
	return b
