extends Node
## tools/mapshot.gd — bakes the minimap image (2026-12-20, scripts/ui/minimap.gd). A straight-down orthographic photo
## of the whole land at noon, no clouds, no fog, nobody on the streets, saved raw to --mapout (default
## /tmp/chiloz_minimap.png); tools/godot/mapfinish.py softens it and writes godot/data/minimap.jpg. X0/Z0/SIZE are the
## bounds the minimap reads (scripts/ui/minimap.gd). Hidden places are never on it: the sky isles are kilometres out (outside the
## bounds), the Mweru Queen and Old Kopala are under the sea and only built when you swim near.
## Re-run after the world changes:
##   xvfb-run -a -s "-screen 0 2048x2048x24" godot --path godot --rendering-driver opengl3 --resolution 2048x2048 -- --mapshot --noupdate --offline
##   python3 tools/godot/mapfinish.py
const X0 := -460.0
const Z0 := -470.0
const SIZE := 1000.0


func run(m: Node) -> void:
	for i in 40:
		await get_tree().process_frame
	m.hour = 12.0
	for n in [m.clouds, m.residents, m.traffic, m.life, m.critters, m.swimfx]:
		if n:
			(n as Node3D).visible = false
			n.process_mode = Node.PROCESS_MODE_DISABLED
	if m.weather and m.weather.has_method("force"):
		m.weather.force("clear")
	if m.env:
		m.env.fog_enabled = false
		m.env.volumetric_fog_enabled = false
	m.player.visible = false
	for n in [m.story, m.challenges]:          # their beams and rings move; drawn live by the minimap instead
		if n:
			(n as Node3D).visible = false
	if m.hud:
		m.hud.visible = false
	for c in m.find_children("*", "CanvasLayer", true, false):
		(c as CanvasLayer).visible = false
	if m.sun:
		m.sun.shadow_enabled = false            # no long shadows of the towers across the map
	get_viewport().mesh_lod_threshold = 0.0
	for gi in m.find_children("*", "GeometryInstance3D", true, false):
		(gi as GeometryInstance3D).visibility_range_end = 0.0      # trees and props far from the camera too
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.size = SIZE
	cam.near = 1.0
	cam.far = 1200.0
	m.add_child(cam)
	cam.global_position = Vector3(X0 + SIZE * 0.5, 500.0, Z0 + SIZE * 0.5)
	cam.rotation_degrees = Vector3(-90, 0, 0)
	cam.make_current()
	for i in 60:
		await get_tree().process_frame
	var img := get_viewport().get_texture().get_image()
	img.resize(2048, 2048, Image.INTERPOLATE_LANCZOS)
	img.convert(Image.FORMAT_RGB8)
	var out := String(m._args.get("mapout", "/tmp/chiloz_minimap.png"))
	var err := img.save_png(out)
	print("[mapshot] saved ", out, " ", img.get_size(), " err ", err)
	get_tree().quit()
