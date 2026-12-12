extends Node
## G11 atmosphere test, run inside the real game (sky, weather, rain, wind, water, deep water, footsteps, settings):
##   godot --headless --path godot -- --g7atmos
## Prints PASS / FAIL per check and quits with exit code 0 when everything passed. Never goes online.

var main: Node
var player: Node
var passed := 0
var failed := 0


func ok(cond: bool, what: String) -> void:
	if cond:
		passed += 1
		print("[g7atmos] PASS ", what)
	else:
		failed += 1
		print("[g7atmos] FAIL ", what)


func frames(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


func secs(s: float) -> void:
	await frames(int(s * Engine.physics_ticks_per_second))


func at_hour(h: float) -> void:
	main.hour = h
	for i in 3:
		await get_tree().process_frame


func run(m: Node) -> void:
	main = m
	player = m.player
	main.time_scale = 0.0
	Settings.use("high")               # whatever the settings file says, test the full High look
	await frames(6)
	var A: Node = main.atmos
	var W: Node = main.weather
	var Wa: Node = main.water
	var D: Node = main.deep

	# ---- 1. sky and light
	ok(main.env.tonemap_mode == Environment.TONE_MAPPER_AGX, "AgX tonemapping")
	ok(main.env.sky.sky_material is ShaderMaterial and (main.env.sky.sky_material as ShaderMaterial).shader.resource_path.ends_with("sky.gdshader"), "the sky is the Chiloz sky shader")
	await at_hour(6.2)
	ok(A.sun_dir.x > 0.75 and absf(A.sun_dir.y) < 0.2, "06:12 the sun is low in the east (%s)" % str(A.sun_dir))
	await at_hour(12.0)
	ok(A.sun_dir.y > 0.8 and main.sun.light_energy > 0.8 and main.sun.visible, "noon: the sun is high and bright (elev %.2f, energy %.2f)" % [A.sun_dir.y, main.sun.light_energy])
	var shadow_dir: Vector3 = -main.sun.global_transform.basis.z
	ok(shadow_dir.dot(-A.sun_dir) > 0.98, "the sun light shines from the sun's place in the sky")
	await at_hour(17.9)
	ok(A.sun_dir.x < -0.75 and A.sun_dir.y < 0.2, "17:54 the sun is low in the west")
	ok(main.sun.light_color.b < 0.8, "and its light is orange (%s)" % str(main.sun.light_color))
	await at_hour(0.0)
	ok(not main.sun.visible and main.night > 0.95, "midnight: no sun, full night")
	# moon phases
	main._args["moonphase"] = "0.5"
	await frames(2)
	var full: float = main.moon.light_energy
	var full_up: bool = A.moon_dir.y > 0.5
	main._args["moonphase"] = "0.02"
	await frames(2)
	var new_e: float = main.moon.light_energy
	main._args.erase("moonphase")
	ok(full_up, "a full moon is high at midnight (opposite the sun)")
	ok(full > new_e + 0.2, "a full moon lights the night much more than a new moon (%.2f vs %.2f)" % [full, new_e])
	ok(main.moon.light_color.b > main.moon.light_color.r, "moonlight is soft blue")
	ok(Settings.stars and A.sky_mat.get_shader_parameter("stars") == true, "stars and the Milky Way are on (Settings)")
	await at_hour(12.0)

	# ---- 2. weather follows the shared clock
	var counts := {"clear": 0, "cloudy": 0, "rain": 0, "storm": 0}
	var stormy_after_clear := 0
	for i in 2000:
		var st: String = W.spell_state(i)
		counts[st] += 1
		if st == "storm" and W.spell_state(i - 1) == "clear":
			stormy_after_clear += 1
	print("[g7atmos]   2000 weather spells: ", counts)
	ok(counts.clear > 500 and counts.storm > 120 and counts.storm < 400 and counts.rain > 200, "all four kinds of weather come up, storms are rarer")
	ok(stormy_after_clear == 0, "a storm always builds up (never straight after a clear spell)")
	ok(W.spell_state(4242) == W.spell_state(4242) and str(W._params_at(1234.5)) == str(W._params_at(1234.5)), "the same clock gives the same weather (everyone online agrees)")
	ok(absf(fposmod(Net.world_game_hours(), 24.0) - Net.world_hour()) < 0.01, "the weather clock is the shared server clock (world_game_hours = world_hour + days)")
	ok(absf(main.game_hours() - (main.day * 24.0 + main.hour)) < 0.001, "offline: game hours = days x 24 + hour")

	# ---- 3. clouds, rain, wind, storms
	W.force("clear")
	await secs(1.0)
	var calm: float = W.strength
	var clear_cloud: float = W.cloud
	W.force("storm")
	await secs(2.0)
	ok(W.cloud > 0.95 and clear_cloud < 0.3, "clouds follow the weather (clear %.2f, storm %.2f)" % [clear_cloud, W.cloud])
	ok(W.rain > 0.9 and W.rain_fx.streaks.visible, "storm: rain falls (drops drawn)")
	ok(W.strength > calm + 0.25, "storm: the wind is much stronger (%.2f vs %.2f)" % [W.strength, calm])
	ok(absf(W.wind_dir.length() - 1.0) < 0.01, "one global wind direction")
	ok(W.rain_fx.made > 10, "rain splashes / ripples where drops land (%d)" % W.rain_fx.made)
	await secs(4.0)
	ok(W.strikes > 0, "lightning strikes in storms (%d)" % W.strikes)
	ok(main.env.fog_density > Settings.density, "storms thicken the fog")
	# wet ground
	var mats: Array = W._wet_mats
	ok(mats.size() > 20, "outdoor materials can get wet (%d)" % mats.size())
	var e: Array = mats[0] if mats.size() > 0 else []
	ok(e.size() > 0 and ((e[0] as StandardMaterial3D).roughness <= (e[2] as float) and (e[0] as StandardMaterial3D).albedo_color.v <= (e[1] as Color).v + 0.001) and W.wet > 0.5, "wet ground: darker and shinier while it rains (wet %.2f)" % W.wet)
	Settings.wet = false
	Settings.changed.emit()
	await frames(3)
	ok(e.size() > 0 and (e[0] as StandardMaterial3D).roughness == e[2], "Settings: wet ground off restores the materials")
	Settings.wet = true
	Settings.changed.emit()
	W.force("clear")
	await frames(3)

	# ---- 4. water: everything uses the new water, Settings switch quality
	var mats_w: Array = Wa._mats
	var full_ok := true
	for x in mats_w:
		if (x[0] as ShaderMaterial).shader.resource_path.ends_with("water.gdshader") == false:
			full_ok = false
	ok(mats_w.size() >= 8 and full_ok, "every water surface uses the new water shader on Best (%d)" % mats_w.size())
	Settings.water_q = 0
	Settings.changed.emit()
	await frames(2)
	ok((mats_w[0][0] as ShaderMaterial).shader.resource_path.ends_with("water_simple.gdshader"), "Settings: Water Simple switches to the light shader")
	Settings.water_q = 2
	Settings.changed.emit()
	await frames(2)

	# ---- 5. deep water
	var lake: float = D.floor_at(20.0, 225.0)
	ok(lake < -3.27 - 6.0, "the park lake is deep in the middle (floor %.1f, %.1f m deep)" % [lake, -3.27 - lake])
	var lake_edge: float = D.floor_at(20.0 + 35.0, 225.0)
	ok(lake_edge > lake + 3.0, "and slopes up toward its shore (%.1f)" % lake_edge)
	var hp_r: float = D.floor_at(229.0, -111.0)
	var hp_s: float = D.floor_at(232.5, -111.0)
	var hp_d: float = D.floor_at(239.0, -111.0)
	ok(0.54 - hp_r < 0.6 and 0.54 - hp_s > 1.0 and 0.54 - hp_s < 1.5 and 0.54 - hp_d > 2.8, "hotel pool: beach entry %.1f m, then %.1f m, deep end %.1f m" % [0.54 - hp_r, 0.54 - hp_s, 0.54 - hp_d])
	var vp_d: float = D.floor_at(191.5, 331.3)
	ok(0.25 - vp_d > 2.5, "Villa pool deep end %.1f m" % (0.25 - vp_d))
	var sx: float = D.sea_x(-74.0)
	var s20: float = D.floor_at(sx + 20.0, -74.0)
	var s65: float = D.floor_at(sx + 65.0, -74.0)
	var s150: float = D.floor_at(sx + 150.0, -74.0)
	ok(s20 > -4.5 and s20 < -1.0, "the sea is shallow near the beach (%.1f at 20 m out)" % s20)
	ok(s65 < -5.0 and s65 > -11.0, "reef depth further out (%.1f at 65 m)" % s65)
	ok(s150 < -38.0, "past the drop-off it is really deep (%.1f at 150 m)" % s150)
	ok(not (D.deep_meshes[0] as MeshInstance3D).visible, "the deep seabed is not drawn from the surface")
	# dive into the deep sea
	player.global_position = Vector3(sx + 140.0, -2.0, -74.0)
	player.velocity = Vector3.ZERO
	player.pitch = -1.1
	Input.action_press("dive")
	Input.action_press("move_forward")
	await secs(6.0)
	Input.action_release("dive")
	Input.action_release("move_forward")
	ok(player.swimming and player.global_position.y < -12.0, "you can dive deep in the sea (y %.1f)" % player.global_position.y)
	await frames(3)
	ok(Wa.underwater and (D.deep_meshes[0] as MeshInstance3D).visible, "under the sea: the deep seabed shows")
	ok(Wa._tint.visible and float(Wa._umat.get_shader_parameter("depth")) > 8.0, "the view under water knows how deep you are")
	ok(main.env.fog_density > 0.05, "fog closes in under water")
	# boundary
	player.global_position = Vector3(sx + 240.0, -1.0, -74.0)
	player.velocity = Vector3.ZERO
	await secs(2.0)
	ok(Wa.pushes > 0 and player.global_position.x < sx + 240.0, "far out at sea a current pushes you back (x %.1f)" % (player.global_position.x - sx))
	# stuck under the ground: brought back
	player.teleport(Vector3(-10.0, 0.0, 150.0), 0.0)
	await frames(10)
	player.global_position = Vector3(20.0, -16.0, 225.0)        # under the park lake's floor
	player.velocity = Vector3.ZERO
	await secs(2.5)
	ok(Wa.rescues > 0 and player.global_position.y > -8.0, "a player under the ground is brought back (y %.1f)" % player.global_position.y)

	# ---- 6. wind on trees and flags
	var tree_mm: MultiMesh = null
	for n in get_tree().get_nodes_in_group("trees"):
		tree_mm = (n as MultiMeshInstance3D).multimesh
		break
	var foliage := tree_mm != null and tree_mm.mesh.surface_get_material(0) is ShaderMaterial
	ok(foliage, "trees use the wind-sway shader")
	Settings.wind_fx = false
	Settings.changed.emit()
	ok(tree_mm != null and tree_mm.mesh.surface_get_material(0) is BaseMaterial3D, "Settings: wind sway off gives the still trees back")
	Settings.wind_fx = true
	Settings.changed.emit()
	var flags := main.get_node_or_null("Flags")
	ok(flags != null and flags.poles.size() == 2, "two lifeguard flags on Samfya Beach")

	# ---- 7. footsteps: by surface, synced to the walk, for everyone
	var S: Node = main.sound
	var beach := Vector3(262.0, D.floor_at(262.0, -74.0) + 0.05, -74.0)
	ok(S._surface_at(beach, null) == "sand", "Samfya Beach is sand underfoot (%s)" % S._surface_at(beach, null))
	player.teleport(Vector3(20.0, 0.0, -128.0), 0.0)
	await frames(5)
	var before: int = 0
	for k in S.played:
		if String(k).begins_with("step_"):
			before += S.played[k]
	Input.action_press("move_forward")
	await secs(2.0)
	Input.action_release("move_forward")
	var after: int = 0
	for k in S.played:
		if String(k).begins_with("step_"):
			after += S.played[k]
	ok(after - before >= 3 and after - before <= 12, "walking 2 s: footsteps follow the walk animation (%d)" % (after - before))
	ok(S.last_surface in ["concrete", "tar", "floor", "puddle"], "city street underfoot: %s" % S.last_surface)
	W.force("storm")
	W.wet = 1.0
	var puddles := 0
	for i in 30:
		if S._surface_at(player.global_position, player) == "puddle":
			puddles += 1
	ok(puddles > 5, "wet streets: puddle steps (%d of 30)" % puddles)
	W.force("clear")
	W.wet = 0.0
	var npc_before: int = S.npc_steps
	var r: Dictionary = main.residents.people[0] if main.residents.people.size() > 0 else {}
	if not r.is_empty():
		r.node.global_position = player.global_position + Vector3(2.0, 0.0, -3.0)
		var c: Node = r.get("char")
		for i in 60:
			if c:
				c.animate(1.0 / 30.0, 3.0)
			await frames(1)
	ok(S.npc_steps > npc_before, "residents' footsteps are heard too (%d)" % (S.npc_steps - npc_before))

	# ---- 8. sound and settings
	ok(W._rain_a.stream != null and W._rain_b.stream != null, "rain sounds loaded")
	ok(ResourceLoader.exists("res://audio/sfx/thunder_1.wav") and ResourceLoader.exists("res://audio/sfx/step_sand_1.wav"), "thunder and new footstep sounds exist")
	var keys := ["clouds", "stars", "sky_reflect", "glow", "fog_fx", "moon_shadows", "weather", "rain_fx", "splashes", "wet", "lightning", "wind_fx", "water_q", "under_fx", "ssao", "volfog"]
	var all_toggle := true
	for k in keys:
		if not (k in Settings.KEYS) or not Settings.ATMOS.low.has(k):
			all_toggle = false
	ok(all_toggle, "every new effect has a Settings switch, saved and per preset")
	Settings.use("low")
	await frames(2)
	ok(not main.env.glow_enabled and int(A.sky_mat.get_shader_parameter("cloud_octaves")) == 3 and (mats_w[0][0] as ShaderMaterial).shader.resource_path.ends_with("water_simple.gdshader"), "Low preset: no glow, simple clouds, simple water")
	Settings.use("high")
	await frames(2)
	ok(main.env.glow_enabled and int(A.sky_mat.get_shader_parameter("cloud_octaves")) == 5, "High preset: glow, detailed clouds")
	Settings.weather = false
	Settings.changed.emit()
	await secs(1.0)
	ok(W.state == "clear", "Settings: weather off = always clear")
	Settings.weather = true
	Settings.changed.emit()

	print("[g7atmos] %d passed, %d failed" % [passed, failed])
	get_tree().quit(0 if failed == 0 else 1)
