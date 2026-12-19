extends Node3D
## G11 sky: the real day/night sky of Chiloz World.
##
## * The SUN crosses the sky like it does over Zambia (about 13 degrees south): up in the east (+X) around 06:00,
##   high and slightly to the north at noon, down in the west around 18:00, a little earlier or later with the season.
##   It drives the main light, its colour (white at noon, orange and red low down) and the shadows.
## * The MOON follows its phase (new -> full -> new every 29.5 game days): a full moon rises at sunset and lights
##   the night with soft blue moonlight (it takes over the shadows when the sun is down), a thin one barely lights it.
## * STARS and the MILKY WAY turn slowly through the night; CLOUDS drift with the wind and their amount follows the
##   weather (weather.gd). Sunrise and sunset paint the sky orange, red and violet.
## * Everything reads one clock: the game's hour and day (main.game_hours()), which online is the shared server clock,
##   so everybody online sees the same sun, moon and stars.
## * The water reflects this sky: the same colours go to the shaders through global shader parameters
##   (shaders/atmos.gdshaderinc), the sky shader is shaders/sky.gdshader.
## * Lighting: AgX tonemapping, glow, fog that thickens at dawn, dusk and in storms (volumetric fog and SSAO only on
##   the Forward+ renderer). Every piece has a switch in Settings (Atmosphere card).

const LAT := -13.0                  # degrees (Kopala sits on the Copperbelt)
const SKY_SHADER := preload("res://shaders/sky.gdshader")

var open_sea := 0.0          # 2026-12-19: 0 near the coast .. 1 out on the open sea (scripts/sea/opensea.gd sets it)
var main: Node
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var env: Environment
var sky: Sky
var sky_mat: ShaderMaterial
var we: WorldEnvironment
var night := 0.0
var day_amount := 1.0
var sun_dir := Vector3.UP
var moon_dir := Vector3.DOWN
var moon_phase := 0.5
var moon_light := 0.0              # 0 .. 1 how bright the moon is right now (phase x height x night)
var forward_plus := false
var _refl_t := 0.0
var _weather: Node = null


func build(m: Node) -> void:
	main = m
	forward_plus = RenderingServer.get_current_rendering_method() == "forward_plus"
	sky_mat = ShaderMaterial.new()
	sky_mat.shader = SKY_SHADER
	sky = Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	sky.process_mode = Sky.PROCESS_MODE_QUALITY
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_EXPONENTIAL
	env.fog_sky_affect = 0.35
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.04
	we = WorldEnvironment.new()
	we.name = "WorldEnvironment"
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.shadow_blur = 1.5
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(sun)
	moon = DirectionalLight3D.new()
	moon.name = "Moon"
	moon.light_color = Color(0.58, 0.68, 0.95)
	moon.shadow_enabled = false
	moon.shadow_blur = 2.5
	moon.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	add_child(moon)
	Settings.changed.connect(apply_settings)
	apply_settings()
	update(0.0)


func set_weather(w: Node) -> void:
	_weather = w


func apply_settings() -> void:
	var q := int(Settings.clouds)
	sky_mat.set_shader_parameter("cloud_octaves", [0, 3, 5][clampi(q, 0, 2)])
	sky_mat.set_shader_parameter("cloud_shading", q >= 2)
	sky_mat.set_shader_parameter("stars", Settings.stars)
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY if Settings.sky_reflect else Environment.REFLECTION_SOURCE_DISABLED
	env.glow_enabled = Settings.glow
	env.glow_intensity = 0.55
	env.glow_strength = 0.9
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.ssao_enabled = forward_plus and Settings.ssao
	env.ssao_radius = 1.4
	env.ssao_intensity = 1.6
	env.ssil_enabled = false
	env.ssr_enabled = forward_plus and Settings.ssr          # wet streets, glass and polished floors (Forward+ only)
	env.ssr_max_steps = 48
	env.ssr_fade_in = 0.2
	env.ssr_fade_out = 2.5
	env.volumetric_fog_enabled = forward_plus and Settings.volfog
	env.volumetric_fog_density = 0.0
	env.volumetric_fog_length = 96.0
	env.volumetric_fog_anisotropy = 0.6
	env.volumetric_fog_sky_affect = 0.0


## the game's clock in hours since its beginning (online: the shared server clock)
func _hours() -> float:
	if main.has_method("game_hours"):
		return main.game_hours()
	return float(main.hour)


func _dir(hour_angle: float, decl: float) -> Vector3:
	var phi := deg_to_rad(LAT)
	var east := -cos(decl) * sin(hour_angle)
	var north := cos(phi) * sin(decl) - sin(phi) * cos(decl) * cos(hour_angle)
	var up := sin(phi) * sin(decl) + cos(phi) * cos(decl) * cos(hour_angle)
	return Vector3(east, up, north).normalized()      # world: +X east, +Z north (the web map's directions)


func update(delta: float) -> void:
	var gh := _hours()
	var hour: float = main.hour
	var dayn := floorf(gh / 24.0)
	var decl := deg_to_rad(-23.44) * cos(TAU * (fposmod(dayn, 365.0) + 10.0) / 365.0)
	var h_ang := (hour - 12.0) / 24.0 * TAU
	sun_dir = _dir(h_ang, decl)
	moon_phase = fposmod(gh / 24.0 / 29.53 + 0.37, 1.0)
	if main._args.has("moonphase"):                 # test hook: --moonphase=0.5 (full)
		moon_phase = float(main._args.moonphase)
	moon_dir = _dir(h_ang - moon_phase * TAU, decl * cos(moon_phase * TAU) + deg_to_rad(5.0) * sin(dayn * 0.23))
	var elev := sun_dir.y
	var cloud := 0.2
	var storm := 0.0
	var rain := 0.0
	if _weather:
		cloud = _weather.cloud
		storm = _weather.storm
		rain = _weather.rain
	day_amount = smoothstep(-0.12, 0.25, elev)
	night = clampf((0.12 - elev) / 0.2, 0.0, 1.0)          # lamps come on as the sun touches the horizon
	# ---- sun light
	var low := clampf(1.0 - elev * 3.2, 0.0, 1.0)
	var scol := Color(1.0, 0.96, 0.9).lerp(Color(1.0, 0.62, 0.34), low * low).lerp(Color(1.0, 0.42, 0.2), clampf(1.0 - elev * 12.0, 0.0, 1.0) * 0.7)
	var overcast := clampf(cloud * 0.6 + storm * 0.35, 0.0, 0.9)
	sun.light_color = scol
	sun.light_energy = smoothstep(-0.03, 0.12, elev) * 1.25 * (1.0 - overcast)
	sun.visible = elev > -0.04
	sun.shadow_opacity = clampf(1.0 - cloud * 0.75 - storm * 0.2, 0.15, 1.0)
	if sun.visible and elev > -0.04:
		var sd := sun_dir if elev > 0.02 else Vector3(sun_dir.x, 0.02, sun_dir.z).normalized()
		sun.look_at_from_position(Vector3.ZERO, -sd, Vector3.UP if absf(sd.y) < 0.99 else Vector3.FORWARD)
	# ---- moon light: brightness = phase x height x darkness; it casts the shadows when the sun is down
	var illum := 0.5 - 0.5 * cos(moon_phase * TAU)              # 0 new .. 1 full
	moon_light = illum * smoothstep(-0.02, 0.2, moon_dir.y) * night * (1.0 - overcast * 0.85)
	moon.light_energy = 0.18 + 0.6 * moon_light
	moon.visible = night > 0.02 and moon_dir.y > -0.05
	if moon.visible:
		var md := moon_dir if moon_dir.y > 0.05 else Vector3(moon_dir.x, 0.05, moon_dir.z).normalized()
		moon.look_at_from_position(Vector3.ZERO, -md, Vector3.UP if absf(md.y) < 0.99 else Vector3.FORWARD)
	moon.shadow_enabled = Settings.shadows > 0 and Settings.moon_shadows and not sun.visible and moon_light > 0.25
	if moon.shadow_enabled:
		moon.directional_shadow_max_distance = sun.directional_shadow_max_distance
		moon.directional_shadow_mode = sun.directional_shadow_mode
	# ---- global shader parameters (sky, water, everything that reflects the sky)
	var flash: float = _weather.flash if _weather else 0.0
	RenderingServer.global_shader_parameter_set("atm_sun_dir", sun_dir)
	RenderingServer.global_shader_parameter_set("atm_moon_dir", moon_dir)
	RenderingServer.global_shader_parameter_set("atm_sun_col", Vector4(scol.r, scol.g, scol.b, day_amount))
	RenderingServer.global_shader_parameter_set("atm_moon_phase", moon_phase)
	# the stars turn once a day around the pole; this also refreshes the sky's reflection now and then
	_refl_t -= delta
	if _refl_t <= 0.0:
		_refl_t = 1.0
		sky_mat.set_shader_parameter("star_turn", fposmod(hour / 24.0 * TAU, TAU))
	# ---- ambient light (what lights the shady side): sky blue by day, warm at dusk, moonlit blue at night
	var amb_day := Color(0.62, 0.7, 0.82)
	var amb_dusk := Color(0.75, 0.55, 0.5)
	var amb_night := Color(0.27, 0.32, 0.5)          # 2026-12-19 (late): a bit lighter (was 0.2, 0.25, 0.42; Josaphat: nights too dark)
	var dusk := exp(-absf(elev) * 7.0) * smoothstep(-0.3, -0.02, elev)
	var amb := amb_night.lerp(amb_day, day_amount).lerp(amb_dusk, dusk * 0.5)
	amb = amb.lerp(Color(0.5, 0.53, 0.58), overcast * 0.6 * day_amount)
	env.ambient_light_color = amb
	env.ambient_light_energy = lerpf(0.5 + 0.3 * moon_light, 0.55, day_amount) * (1.0 - storm * 0.3) + flash * 1.5
	# ---- fog: the haze that hides where the view ends, thicker at dawn and dusk, in rain and in storms
	var under: bool = main.water != null and main.water.underwater
	if under:
		var dd: float = clampf(main.water.under_depth / 30.0, 0.0, 1.0)
		var tint: Color = main.water.under_color() if main.water.has_method("under_color") else Color(0.04, 0.26, 0.3)
		env.fog_density = 0.045 + dd * 0.035                       # capped so ~15 m stays visible at the bottom
		env.fog_light_color = tint * (0.25 + 0.75 * day_amount) * (1.0 - dd * 0.6)
		# 2026-12-19: the reef base's floodlights light up the water around it (scripts/sea/opensea.gd reef_glow)
		var rg: float = main.sea.reef_glow() if main.get("sea") != null and main.sea != null else 0.0
		if rg > 0.0:
			env.fog_density = lerpf(env.fog_density, 0.022, rg)
			env.fog_light_color = env.fog_light_color.lerp(Color(0.08, 0.36, 0.44), rg * 0.85)
			env.ambient_light_energy += rg * 0.9
		env.fog_light_energy = 1.0
		env.fog_sun_scatter = 0.0
		env.fog_height_density = 0.0
		env.volumetric_fog_density = 0.0
	else:
		var hor := _horizon_color(elev, dusk)
		hor = hor.lerp(Color(0.42, 0.45, 0.5) * (0.2 + 0.8 * day_amount), clampf(overcast + rain * 0.3, 0.0, 1.0))
		var fog_on := Settings.fog_fx
		var extra := 0.0
		if fog_on:
			extra = dusk * 0.0018 + rain * 0.004 + storm * 0.006
		env.fog_density = lerpf(Settings.density, minf(Settings.density, 0.00055), open_sea) + extra      # thinner out at sea (opensea.gd)
		env.fog_light_color = hor
		env.fog_light_energy = 1.0 + flash * 2.0
		env.fog_sun_scatter = (0.25 * dusk + 0.05) if fog_on else 0.0
		# low mist in the morning (and in storms): fog that hugs the ground
		var mist := (smoothstep(5.0, 6.3, hour) * (1.0 - smoothstep(7.0, 9.5, hour)) * 0.8 + storm * 0.6) if fog_on else 0.0
		env.fog_height = 3.0
		env.fog_height_density = mist * 0.08
		if env.volumetric_fog_enabled:
			env.volumetric_fog_density = 0.004 + dusk * 0.012 + storm * 0.02 + mist * 0.01
			env.volumetric_fog_albedo = hor
	env.tonemap_exposure = lerpf(1.7, 0.95, day_amount) * (1.0 + storm * 0.15)


func _horizon_color(elev: float, dusk: float) -> Color:
	var day := smoothstep(-0.12, 0.25, elev)
	var c := Color(0.035, 0.05, 0.09).lerp(Color(0.66, 0.76, 0.88), day)
	return c.lerp(Color(0.95, 0.55, 0.35), dusk * 0.65)
