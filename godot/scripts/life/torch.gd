extends Node
## 2026-12-19 (late, Josaphat: "the night is too dark ... or give us a torch mwe please"): a torch.
## L (or the torch button in the top bar) switches it on and off. A warm beam points wherever you look (it hangs on the
## camera pivot, so in first person it is in your hand and in the follow view it shines where you face), plus a soft
## glow around your feet. The first time night falls in a session you are reminded once that you have it.
## It casts shadows only when Settings shadows are on (costly on weak machines).

var main: Node
var player: Node3D
var beam: SpotLight3D
var glow: OmniLight3D
var on := false
var _told := false


func setup(m: Node, p: Node3D) -> void:
	main = m
	player = p
	beam = SpotLight3D.new()
	beam.name = "Torch"
	beam.light_color = Color(1.0, 0.92, 0.78)
	beam.light_energy = 4.0
	beam.spot_range = 34.0
	beam.spot_angle = 26.0
	beam.spot_angle_attenuation = 0.9
	beam.spot_attenuation = 0.8
	beam.light_volumetric_fog_energy = 0.6
	beam.position = Vector3(0.25, -0.15, -0.3)
	beam.visible = false
	player.cam_pivot.add_child(beam)
	glow = OmniLight3D.new()
	glow.name = "TorchGlow"
	glow.light_color = Color(1.0, 0.9, 0.75)
	glow.light_energy = 0.6
	glow.omni_range = 5.0
	glow.position = Vector3(0, 1.2, 0)
	glow.shadow_enabled = false
	glow.visible = false
	player.add_child(glow)


func toggle() -> void:
	set_on(not on)


func set_on(v: bool) -> void:
	on = v
	beam.visible = on
	glow.visible = on
	beam.shadow_enabled = on and Settings.shadows > 0
	if main.hud and main.hud.get("torch_b"):
		main.hud.torch_b.modulate = Color(1, 0.85, 0.35) if on else Color.WHITE
	if main.sound and main.sound.has_method("ui"):
		main.sound.ui("switch")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("torch") and not (main.has_method("typing") and main.typing()):
		toggle()
		get_viewport().set_input_as_handled()


func _process(_d: float) -> void:
	if not _told and float(main.night) > 0.8 and Settings.world_ready:
		_told = true
		if main.hud and not on:
			main.hud.toast("It's dark: press L (or the torch button at the top) for your torch.", 5.0)
