extends Node3D
## Chiloz World (app): sets up controls, sky, sun and moon, the day/night cycle, the HUD,
## and drops the player in the middle of KOPALA city.
##
## Test hooks from the command line (after `--`):
##   --shot=/tmp/a.png   save a screenshot after the world settles, then quit
##   --spot=beach        start at a named spot (see world/spots.json)
##   --hour=18.5         start at that time of day

const DAY_MINUTES := 24.0            # one game day = 24 real minutes (T speeds it up)

@onready var player: CharacterBody3D = $Player

var hour := 10.0
var time_scale := 1.0
var clock_local := false     # 2026-12-19: the TIME & WEATHER switcher took over the clock on this screen (scripts/ui/timepanel.gd)
var clock_speed := 1.0      # its speed (0 = paused)
var spots := {}
var sun: DirectionalLight3D
var moon: DirectionalLight3D
var env: Environment
var sky_mat: ShaderMaterial
var atmos: Node3D         # G11: sky, sun, moon, stars, clouds, environment (scripts/atmos/sky.gd)
var weather: Node3D       # G11: weather, wind, rain, lightning, wet ground (scripts/atmos/weather.gd)
var deep: Node3D          # G11: the deep sea floor, the park lake bowl, deep pools (scripts/atmos/deepwater.gd)
var day := 0              # offline: game days so far (moon phases, seasons); online the shared clock decides
var hud: CanvasLayer
var residents: Node3D
var tower: Node3D
var lifts: Node3D
var friends: Node         # 2026-12-24: join a friend anywhere, one ship for everybody (scripts/net/friends.gd, shipsync.gd)
var remote: Node3D        # G5: the other players online (scripts/net/remote.gd)
var netui: Control
var _pub := {"t": 0.0, "pos": Vector3(1e9, 0, 1e9), "yaw": 0.0, "a": -1}
var _went_online := ""
var _char_t := 0.0
var falls: Node3D         # play-test 1: flowing waterfall, foam ring, mist, spray (scripts/atmos/waterfall.gd)
var beach: Node3D         # play-test 1: wide sandy Samfya Beach, wet sand, footprints (scripts/atmos/beach.gd)
var sea: Node3D           # 2026-12-19: the open sea, Samfya Pier, the ship, floating islands, sea life (scripts/sea/)
var torch: Node           # 2026-12-19 (late): the torch, L (scripts/life/torch.gd)
var clouds: Node3D        # 2026-12-19 (night): 3D clouds in the sky and around the sky isles (scripts/atmos/cloudbanks.gd)
var swimfx: Node3D        # play-test 1: splashes, ripples, wake, drips (scripts/atmos/swimfx.gd)
var water: Node3D         # G6: water surfaces, swimming, the view under water (scripts/life/water.gd)
var sound: Node           # G6: ambience, footsteps, splashes, interface sounds (scripts/sound/sound.gd)
var lamps: Node3D         # G6: street lights at night (scripts/life/lamps.gd)
var life: Node3D          # G6: animals, birds, fish, fireflies, the Goldy statue (scripts/life/animals.gd, critters.gd)
var critters: Node3D
var night := 0.0          # 0 day .. 1 full night (lamps, crickets, fireflies)
var roadnet: Node3D      # N1 2026-12-20: the road network (scripts/world/roadnet.gd)
var homes: Node3D        # N1 2026-12-20: the town house doors work (scripts/world/homes.gd)
var vitals: Node         # N3 2026-12-20: health + hunger, shark bites, black out + respawn (scripts/game/vitals.gd)
var voices: Node         # N4 2026-12-20: babble voices (scripts/sound/voices.gd)
var social: Node         # N5 2026-12-20: residents date, kiss, play, buy coffee, argue, fight (scripts/life/social.gd)
var yards: Node3D        # 2026-12-22: the gardens of the mini houses (scripts/world/yards.gd)
var mall: Node3D         # 2026-12-26: Riverdale Mall, open for business (scripts/world/mall.gd)
var fleet: Node3D         # 2026-12-24: the six ships and the cruise terminal (scripts/sea/fleet.gd)
var oceanarium: Node3D   # 2026-12-24: the museum in the sea (scripts/world/oceanarium.gd)
var fin: Node3D          # 2026-12-22: FIN TOWER inside (scripts/world/fin_tower.gd)
var shelter: Node        # 2026-12-22: people run for cover when it pours (scripts/life/shelter.gd)
var traffic: Node3D      # N6 2026-12-20: moving cars (scripts/life/traffic.gd)
var xmas: Node3D         # 2026-12-25: Christmas in Kopala: snow, tree, lights (scripts/world/xmas.gd)
var story: Node3D        # N7 2026-12-20: The Broken Crown, chapter 1 (scripts/game/story.gd)
var challenges: Node3D   # N7 2026-12-20: daily races and tasks (scripts/game/challenges.gd)
var stadium: Node3D      # Kopala Stadium (scripts/world/stadium.gd), Sonnet + Claude 2026-12-22
var villas: Node3D       # N8 2026-12-20: Kopala Heights, six modern villas (scripts/world/villas.gd)
var sunken: Node3D       # 2026-12-20: Old Kopala, the city under the sea (scripts/sea/sunken.gd)
var blue_eye: Node3D      # 2026-12-29: something far out at sea (scripts/sea/blue_eye.gd)
var minimap: Control     # 2026-12-20: minimap + big map, N (scripts/ui/minimap.gd)
var crowd: Crowd          # N1 2026-12-20: nobody walks through anybody (scripts/life/crowd.gd)
var game: Node3D          # G4 gameplay: dialogue, kwacha, shops, quests, coins, fishing (scripts/game/)
var _offer := {}          # the "press E" offer on screen right now
var _args := {}
var _frames := 0
var _spawned := false


func _enter_tree() -> void:
	_bind("move_forward", [KEY_W, KEY_UP])
	_bind("move_back", [KEY_S, KEY_DOWN])
	_bind("move_left", [KEY_A, KEY_LEFT])
	_bind("move_right", [KEY_D, KEY_RIGHT])
	_bind("jump", [KEY_SPACE])
	_bind("dive", [KEY_C, KEY_CTRL])
	_bind("run", [KEY_SHIFT])
	_bind("run_toggle", [KEY_CAPSLOCK])
	_bind("interact", [KEY_E])
	_bind("fast_time", [KEY_T])
	_bind("brake", [KEY_B])
	_bind("eye_view", [KEY_V])
	_bind("torch", [KEY_L])
	_bind("time_panel", [KEY_F2])
	_bind("map", [KEY_M])
	_bind("toggle_hud", [KEY_F1])
	_bind("bag", [KEY_TAB])
	_bind("journal", [KEY_Q, KEY_J])
	_bind("join_friend", [KEY_Y])


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	if _args.has("hour"):
		hour = float(_args.hour)
	if _args.has("g7test"):                                         # G7 updater test: no world needed
		var t7: Node = load("res://tools/update_test.gd").new()
		add_child(t7)
		set_process(false)
		set_physics_process(false)
		set_process_input(false)
		set_process_unhandled_input(false)
		t7.run(self, String(_args.g7test))
		return
	get_tree().create_timer(15.0).timeout.connect(Boot.confirm)     # G7: this start went fine, keep the patch
	get_tree().create_timer(20.0).timeout.connect(Settings.renderer_ok)   # G11: and this renderer works here
	get_tree().create_timer(2.0).timeout.connect(func(): Settings.world_ready = true)   # the Forward+ watchdog can stop
	if _args.has("quality"):
		Settings.use(_args.quality)
	var f := FileAccess.open("res://world/spots.json", FileAccess.READ)
	if f:
		spots = JSON.parse_string(f.get_as_text())
	_build_sky()
	voices = preload("res://scripts/sound/voices.gd").new()
	add_child(voices)
	voices.setup(self)
	crowd = Crowd.new()
	add_child(crowd)
	crowd.setup(self, player)
	hud = preload("res://scripts/hud.gd").new()
	hud.name = "HUD"
	add_child(hud)
	hud.setup(self, player)
	var res := preload("res://scripts/residents.gd").new()
	res.name = "Residents"
	add_child(res)
	residents = res
	lifts = preload("res://scripts/lifts.gd").new()
	lifts.name = "Lifts"
	add_child(lifts)
	tower = preload("res://scripts/tower.gd").new()
	tower.name = "Tower"
	add_child(tower)
	game = preload("res://scripts/game/gameplay.gd").new()
	game.name = "Gameplay"
	add_child(game)
	Settings.changed.connect(apply_settings)
	apply_settings()


func apply_settings() -> void:
	Settings.apply(self, sun, env, player.camera)
	if hud:
		hud.fps_visible(Settings.show_fps)


func _bind(action: String, keys: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action)
	for k in keys:
		var ev := InputEventKey.new()
		ev.physical_keycode = k
		InputMap.action_add_event(action, ev)


## Closing the game. The story's fourth crystal waits outside the world until its cave is built; what is outside is nobody's to free, and the
## installed app then crashed at every close (since chapter 4, 2026-12-20; seen in 0.16.0).
func _exit_tree() -> void:
	var c = story.get("_shard4") if story and is_instance_valid(story) else null
	if c != null and is_instance_valid(c) and not (c as Node).is_inside_tree() and (c as Node).get_parent() == null:
		(c as Node).free()


## a normal start signs back in; the tests that must not touch an account do not
func _plays_online() -> bool:
	return not _args.has("g4test") and not _args.has("g4demo") and not _args.has("g6test") and not _args.has("g6demo") and not _args.has("offline") and not _args.has("bench") and not _args.has("tour") and not _args.has("g7atmos") and not _args.has("waterprobe") and not _args.has("oceanprobe") and not _args.has("g8play") and not _args.has("villaprobe") and not _args.has("poolprobe") and not _args.has("seatest") and not _args.has("seademo") and not _args.has("isletest") and not _args.has("isledemo") and not _args.has("skytest") and not _args.has("skydemo") and not _args.has("n1test") and not _args.has("n3test") and not _args.has("n5test") and not _args.has("n6test") and not _args.has("n7test") and not _args.has("finaletest") and not _args.has("xmastest") and not _args.has("xmasdemo") and not _args.has("xmasbake") and not _args.has("finaledemo") and not _args.has("n8test") and not _args.has("audit") and not _args.has("stadiumtest") and not _args.has("villatest") and not _args.has("roadstest") and not _args.has("lifetest2") and not _args.has("fintest") and not _args.has("towertest") and not _args.has("stafftest") and not _args.has("yardstest") and not _args.has("eyetest")


func go(spot: String) -> void:
	if not spots.has(spot):
		return
	var s: Dictionary = spots[spot]
	player.teleport(Vector3(s.x, s.get("y", 0.0), s.z), float(s.get("yaw", 0.0)))
	if hud:
		hud.toast(spot.capitalize())


func _physics_process(_delta: float) -> void:
	if _spawned:
		_interactions()
	if not _spawned:
		_frames += 1
		if _frames >= 3:            # physics bodies from the imported world are in the space now
			_spawned = true
			if _plays_online():                 # 2026-12-25: whose game this is, known before anything is loaded, also without a connection
				var who = Net._load_account()
				if who is Dictionary and String(who.get("uid", "")) != "":
					GameData.slot = String(who.uid)
			water = preload("res://scripts/life/water.gd").new()
			water.name = "Water"
			add_child(water)
			water.setup(self)
			roadnet = preload("res://scripts/world/roadnet.gd").new()     # N1: clean roads + bridges built on the ground
			add_child(roadnet)
			roadnet.build(self)
			homes = preload("res://scripts/world/homes.gd").new()
			add_child(homes)
			homes.setup(self, player)
			go(_args.get("spot", "city"))
			player.water = water
			deep = preload("res://scripts/atmos/deepwater.gd").new()
			deep.name = "DeepWater"
			add_child(deep)
			deep.setup(self)
			weather = preload("res://scripts/atmos/weather.gd").new()
			weather.name = "Weather"
			add_child(weather)
			lamps = preload("res://scripts/life/lamps.gd").new()
			lamps.name = "Lamps"
			add_child(lamps)
			lamps.setup(self, player)
			life = preload("res://scripts/life/animals.gd").new()
			life.name = "Animals"
			add_child(life)
			life.setup(self, player)
			critters = preload("res://scripts/life/critters.gd").new()
			critters.name = "Critters"
			add_child(critters)
			critters.setup(self, player)
			sound = preload("res://scripts/sound/sound.gd").new()
			sound.name = "Sound"
			add_child(sound)
			sound.setup(self, player)
			weather.setup(self)
			atmos.set_weather(weather)
			var flags: Node3D = preload("res://scripts/atmos/flags.gd").new()
			flags.name = "Flags"
			add_child(flags)
			flags.setup(self)
			var aq: Node3D = preload("res://scripts/life/aquarium.gd").new()
			aq.name = "Aquarium"
			add_child(aq)
			aq.setup(self)
			falls = preload("res://scripts/atmos/waterfall.gd").new()
			falls.name = "Waterfalls"
			add_child(falls)
			falls.setup(self)
			swimfx = preload("res://scripts/atmos/swimfx.gd").new()
			swimfx.name = "SwimFX"
			add_child(swimfx)
			swimfx.setup(self, player)
			beach = preload("res://scripts/atmos/beach.gd").new()
			beach.name = "Beach"
			add_child(beach)
			beach.setup(self, player)
			sea = preload("res://scripts/sea/opensea.gd").new()
			sea.name = "OpenSea"
			add_child(sea)
			sea.setup(self, player)
			torch = preload("res://scripts/life/torch.gd").new()
			add_child(torch)
			torch.setup(self, player)
			clouds = preload("res://scripts/atmos/cloudbanks.gd").new()
			add_child(clouds)
			clouds.setup(self)
			_villa_sign()
			residents.setup(self, player)
			social = preload("res://scripts/life/social.gd").new()
			add_child(social)
			social.setup(self)
			traffic = preload("res://scripts/life/traffic.gd").new()
			add_child(traffic)
			traffic.setup(self)
			villas = preload("res://scripts/world/villas.gd").new()
			add_child(villas)
			villas.setup(self)
			stadium = preload("res://scripts/world/stadium.gd").new()
			add_child(stadium)
			stadium.setup(self)
			fin = preload("res://scripts/world/fin_tower.gd").new()
			add_child(fin)
			fin.setup(self, player)
			oceanarium = preload("res://scripts/world/oceanarium.gd").new()
			add_child(oceanarium)
			oceanarium.setup(self, player)
			mall = preload("res://scripts/world/mall.gd").new()
			add_child(mall)
			mall.setup(self, player)
			fleet = preload("res://scripts/sea/fleet.gd").new()
			add_child(fleet)
			fleet.setup(self, player)
			yards = preload("res://scripts/world/yards.gd").new()
			add_child(yards)
			yards.setup(self)
			roadnet.props()                    # benches, signs, drains, islands (scripts/world/streetprops.gd)
			traffic.open_places()              # the drivers need the houses, villas and the stadium to go to
			shelter = preload("res://scripts/life/shelter.gd").new()
			add_child(shelter)
			shelter.setup(self)
			tower.setup(self, player)
			lifts.setup(self, player)
			game.setup(self, player, residents)
			vitals = preload("res://scripts/game/vitals.gd").new()
			add_child(vitals)
			vitals.setup(self, player)
			hud.vitals_bars(vitals)
			story = preload("res://scripts/game/story.gd").new()
			add_child(story)
			story.setup(self, player)
			if preload("res://scripts/world/xmas.gd").season(self):
				xmas = preload("res://scripts/world/xmas.gd").new()
				add_child(xmas)
				xmas.setup(self, player)
			sunken = preload("res://scripts/sea/sunken.gd").new()
			add_child(sunken)
			sunken.setup(self)
			blue_eye = preload("res://scripts/sea/blue_eye.gd").new()
			add_child(blue_eye)
			blue_eye.setup(self, player)
			challenges = preload("res://scripts/game/challenges.gd").new()
			add_child(challenges)
			challenges.setup(self, player)
			var ish: Node = preload("res://scripts/world/indoor_shadows.gd").new()
			add_child(ish)
			ish.setup(self)
			minimap = preload("res://scripts/ui/minimap.gd").new()
			minimap.setup(self, hud)
			remote = preload("res://scripts/net/remote.gd").new()
			remote.name = "Remote"
			add_child(remote)
			remote.setup(self, player)
			friends = preload("res://scripts/net/friends.gd").new()
			add_child(friends)
			friends.setup(self)
			netui = preload("res://scripts/net/netui.gd").new()
			netui.name = "NetUI"
			hud.add_child(netui)
			netui.setup(self, hud)
			Net.user_changed.connect(_on_user)
			Net.profiles_changed.connect(_on_profile)
			if _plays_online():
				Net.init_session()
			if _args.has("g5demo"):          # screenshot: signed in against the mock, a second account next to you, chatting
				var d5: Node = preload("res://tools/net_test.gd").new()
				add_child(d5)
				d5.demo(self, String(_args.g5demo))
			if _args.has("stranger"):
				var ts: Node = load("res://tools/stranger_test.gd").new()
				add_child(ts)
				ts.run(self)
			if _args.has("togethertest"):
				var tt: Node = load("res://tools/together_test.gd").new()
				add_child(tt)
				tt.run(self)
			if _args.has("g5test"):
				var t5: Node = preload("res://tools/net_test.gd").new()
				add_child(t5)
				t5.run(self)
			if _args.has("g4demo"):          # test hook: --g4demo=talk|shop|bag|quests|atlas sets up that screen for a screenshot
				var d: Node = preload("res://tools/gameplay_test.gd").new()
				add_child(d)
				d.demo(self, String(_args.g4demo))
			if _args.has("g6test") or _args.has("g6demo"):
				var t6: Node = preload("res://tools/life_test.gd").new()
				add_child(t6)
				if _args.has("g6demo"):
					t6.demo(self, String(_args.g6demo))
				else:
					t6.run(self)
			if _args.has("g7atmos"):           # G11 atmosphere test (tools/atmos_test.gd)
				var ta: Node = preload("res://tools/atmos_test.gd").new()
				add_child(ta)
				ta.run(self)
			if _args.has("seatest") or _args.has("seademo"):      # 2026-12-19 open sea test / screenshots (tools/sea_test.gd)
				var ts: Node = preload("res://tools/sea_test.gd").new()
				add_child(ts)
				if _args.has("seademo"):
					ts.demo(self, String(_args.seademo))
				else:
					ts.run(self)
			if _args.has("skytest") or _args.has("skydemo"):      # 2026-12-19 night: clouds, time switcher, isle water, sea life, ship (tools/sky_test.gd)
				var tk: Node = preload("res://tools/sky_test.gd").new()
				add_child(tk)
				if _args.has("skydemo"):
					tk.demo(self, String(_args.skydemo))
				else:
					tk.run(self)
			if _args.has("isletest") or _args.has("isledemo"):    # 2026-12-19 UI update: sky isle life + HUD (tools/isle_test.gd)
				var ti: Node = preload("res://tools/isle_test.gd").new()
				add_child(ti)
				if _args.has("isledemo"):
					ti.demo(self, String(_args.isledemo))
				else:
					ti.run(self)
			if _args.has("lifetest2"):         # 2026-12-22 rain shelter + traffic soak (tools/kopala_life_test.gd)
				var tkl: Node = preload("res://tools/kopala_life_test.gd").new()
				add_child(tkl)
				tkl.run(self)
			if _args.has("fintest"):           # 2026-12-22 FIN TOWER inside (tools/fin_test.gd)
				var tfn: Node = preload("res://tools/fin_test.gd").new()
				add_child(tfn)
				tfn.run(self)
			if _args.has("finlevel"):          # screenshots: --finlevel=1 (labs) or 2 (sky lounge), with --eye/--at
				fin.go.call_deferred(int(_args.finlevel))
			if _args.has("roadstest"):         # 2026-12-22 the master plan's roads (tools/roads_test.gd)
				var trd: Node = preload("res://tools/roads_test.gd").new()
				add_child(trd)
				trd.run(self)
			if _args.has("yardstest"):         # 2026-12-22 the gardens of the mini houses (tools/yards_test.gd)
				var tyd: Node = preload("res://tools/yards_test.gd").new()
				add_child(tyd)
				tyd.run(self)
			if _args.has("stafftest"):         # 2026-12-24 the species that work in JOKACHI TOWER (tools/staff_test.gd)
				var tst: Node = load("res://tools/staff_test.gd").new()
				add_child(tst)
				tst.run(self)
			if _args.has("towertest"):         # 2026-12-22 the furnished floors of JOKACHI TOWER (tools/tower_test.gd)
				var ttw: Node = preload("res://tools/tower_test.gd").new()
				add_child(ttw)
				ttw.run(self)
			if _args.has("photos"):            # 2026-12-22 many pictures in one run (tools/photos.gd)
				var tph: Node = preload("res://tools/photos.gd").new()
				add_child(tph)
				tph.run(self)
			if _args.has("villatest"):         # 2026-12-22 the white kit villa (tools/villa_test.gd)
				var tvw: Node = preload("res://tools/villa_test.gd").new()
				add_child(tvw)
				tvw.run(self)
			if _args.has("stadiumtest"):       # 2026-12-22 Kopala Stadium (tools/stadium_test.gd)
				var tst: Node = preload("res://tools/stadium_test.gd").new()
				add_child(tst)
				tst.run(self)
			if _args.has("eyetest"):           # 2026-12-29 the way down and back up (tools/eye_test.gd)
				load("res://tools/eye_test.gd").start(self)
			if _args.has("oceantest"):         # 2026-12-24 Kopala Oceanarium (tools/oceanarium_test.gd)
				var toc: Node = preload("res://tools/oceanarium_test.gd").new()
				add_child(toc)
				toc.run(self)
			if _args.has("malltest"):          # 2026-12-26 Riverdale Mall (tools/mall_test.gd)
				var tml: Node = load("res://tools/mall_test.gd").new()
				add_child(tml)
				tml.run(self)
			if _args.has("fleettest"):         # 2026-12-24 the ships and the cruise terminal (tools/fleet_test.gd)
				var tfl: Node = preload("res://tools/fleet_test.gd").new()
				add_child(tfl)
				tfl.run(self)
			if _args.has("lifttest"):          # 2026-12-24 the tower's front doors and both lifts (tools/lift_test.gd)
				var tli: Node = preload("res://tools/lift_test.gd").new()
				add_child(tli)
				tli.run(self)
			if _args.has("stucktest"):         # 2026-12-23 running and jumping into the windows (tools/stuck_test.gd)
				var tsk: Node = preload("res://tools/stuck_test.gd").new()
				add_child(tsk)
				tsk.run(self)
			if _args.has("n1test"):            # 2026-12-20 N1: roads, doors, crowd, feet (tools/n1_test.gd)
				var tn1: Node = preload("res://tools/n1_test.gd").new()
				add_child(tn1)
				tn1.run(self)
			if _args.has("weather") and weather:       # N2 screenshots: --weather=clear|cloudy|rain|storm
				weather.force(String(_args.weather))
			if _args.has("n3test"):            # 2026-12-20 N3: health, hunger, sharks, respawn (tools/n3_test.gd)
				var tn3: Node = preload("res://tools/n3_test.gd").new()
				add_child(tn3)
				tn3.run(self)
			if _args.has("n5test"):            # 2026-12-20 N5: Kopala social life (tools/n5_test.gd)
				var tn5: Node = preload("res://tools/n5_test.gd").new()
				add_child(tn5)
				tn5.run(self)
			if _args.has("n6test"):            # 2026-12-20 N6: moving cars (tools/n6_test.gd)
				var tn6: Node = preload("res://tools/n6_test.gd").new()
				add_child(tn6)
				tn6.run(self)
			if _args.has("n7test"):            # 2026-12-20 N7: story chapter 1 + challenges (tools/n7_test.gd)
				var tn7: Node = preload("res://tools/n7_test.gd").new()
				add_child(tn7)
				tn7.run(self)
			if _args.has("xmasbake") or _args.has("xmastest") or _args.has("xmasdemo"):      # tools/xmas_test.gd
				var tx: Node = preload("res://tools/xmas_test.gd").new()
				add_child(tx)
				tx.run(self)
			if _args.has("finaletest") or _args.has("finaledemo"):        # 2026-12-24 story chapter 5 + the finale (tools/finale_test.gd)
				var tff: Node = preload("res://tools/finale_test.gd").new()
				add_child(tff)
				if _args.has("finaledemo"):
					tff.demo(self, String(_args.finaledemo))
				else:
					tff.run(self)
			if _args.has("homedemo") and homes:      # screenshots: --homedemo=N walks into Mini Town home N
				homes._go_in(homes.homes[int(_args.homedemo) % homes.homes.size()])
				player.pitch = -0.25
			if _args.has("n8test"):            # 2026-12-20 N8: Kopala Heights (tools/n8_test.gd)
				var tn8: Node = preload("res://tools/n8_test.gd").new()
				add_child(tn8)
				tn8.run(self)
			if _args.has("cavedemo") and story:      # screenshots: --cavedemo=0.5 stands you that far into the Crystal Throat
				story.cave._build()
				story.cave.inside = true
				story.cave._dark(true)
				var ci: int = story.cave._at(float(_args.cavedemo))
				player.teleport(story.cave.path[ci] + Vector3(0, 0.6, 0), story.cave._yaw_along(ci), true)
			if _args.has("mapshot"):           # bakes data/minimap.png (tools/mapshot.gd)
				var ms: Node = load("res://tools/mapshot.gd").new()
				add_child(ms)
				ms.run(self)
			if _args.has("bigmap") and minimap:      # screenshots: the big map open
				minimap.toggle_big()
			if _args.has("audit"):             # 2026-12-20 N1: the World Auditor (tools/audit.gd, docs/ROADMAP.md)
				var au: Node = preload("res://tools/audit.gd").new()
				add_child(au)
				au.run(self)
			if _args.has("poolprobe"):         # dev: get out of every pool (tools/pool_probe.gd)
				var pp: Node = preload("res://tools/pool_probe.gd").new()
				add_child(pp)
				pp.run(self)
			if _args.has("villaprobe"):        # dev: Villa doors + water inside buildings (tools/villa_probe.gd)
				var vp: Node = preload("res://tools/villa_probe.gd").new()
				add_child(vp)
				vp.run(self)
			if _args.has("oceanprobe"):        # dev: long dives everywhere (tools/ocean_probe.gd)
				var op: Node = preload("res://tools/ocean_probe.gd").new()
				add_child(op)
				op.run(self)
			if _args.has("waterprobe"):        # dev: print every water body and its floor depth (tools/water_probe.gd)
				var wp: Node = preload("res://tools/water_probe.gd").new()
				add_child(wp)
				wp.run(self)
			if _args.has("bench") or _args.has("tour"):    # FPS at fixed spots / screenshot tour (tools/bench.gd)
				var b: Node = preload("res://tools/bench.gd").new()
				add_child(b)
				if _args.has("bench"):
					b.bench(self, String(_args.get("benchout", "")))
				else:
					b.tour(self, String(_args.tour), String(_args.get("tourshots", "")))
			if _args.has("g4test"):
				var t: Node = preload("res://tools/gameplay_test.gd").new()
				add_child(t)
				t.run(self)
			if _args.has("tower"):       # test hook: --tower=N walks into JOKACHI TOWER and rides to level N
				var n := int(_args.tower)
				tower.level = n
				tower._want(n)
				await get_tree().physics_frame
				await get_tree().physics_frame
				var spot: Array = tower.meta.elevator.exit_spawn_local if n > 0 else [0, 0.3, 22.9]
				player.teleport(tower.at(n, spot), PI if n > 0 else 0.0, true)
			if _args.has("at"):            # test hook: --at=x,y,z puts the player there (indoors)
				var a: PackedFloat64Array = str_to_var("PackedFloat64Array(" + _args.at + ")")
				player.teleport(Vector3(a[0], a[1], a[2]), float(_args.get("yaw", "0")), true)
			if _args.has("talktest") and residents.people.size() > 0:   # test hook: a resident walks up and says hi
				var r: Dictionary = residents.people[0]
				r.node.global_position = player.global_position + Vector3(0.4, 0.0, -2.4)
				r.ground = r.node.global_position.y
				residents.talk(r)
				r.talk = 9999.0
			if _args.has("zoom"):
				player.spring.spring_length = float(_args.zoom)
				player.spring.collision_mask = 0
			if _args.has("pitch"):
				player.pitch = float(_args.pitch)
			if _args.has("yaw"):
				player.yaw = float(_args.yaw)
			if _args.has("settings"):
				hud.toggle_settings()
				if _args.has("settingstab"):          # UI update screenshots: --settings --settingstab=atmos
					hud.show_tab(String(_args.settingstab))
			if _args.has("travel"):                   # UI update screenshots: the Travel popup
				hud.toggle_travel()
			if _args.has("eye"):            # test camera: --eye=x,y,z --at=x,y,z
				var e: PackedFloat64Array = str_to_var("PackedFloat64Array(" + _args.eye + ")")
				var t: PackedFloat64Array = str_to_var("PackedFloat64Array(" + _args.get("at", "20,0,-140") + ")")
				var cam := Camera3D.new()
				cam.far = 2000.0
				add_child(cam)
				cam.look_at_from_position(Vector3(e[0], e[1], e[2]), Vector3(t[0], t[1], t[2]), Vector3.UP)
				cam.current = true


## One "press E" for everything (interact.js): each provider offers its nearest thing, the closest offer wins.
## An offer is {d, name, actions: [{label, run}]} (or the older {d, text, action}). E runs action 1, Shift+E action 2,
## and the prompt pills can be tapped.
func _interactions() -> void:
	var best := {}
	if not hud.panel_open() and not typing():
		for prov in [tower, lifts, residents, game, life, sea, homes, story, stadium, fin, oceanarium, mall, fleet, xmas]:
			if prov == null:
				continue
			var o: Dictionary = prov.best(player.global_position)
			if not o.is_empty() and (best.is_empty() or o.d < best.d):
				best = o
	if not best.is_empty() and not best.has("actions"):
		best = {"d": best.d, "name": "", "actions": [{"label": best.text, "run": best.action}]}
	var sig := ""
	if not best.is_empty():
		sig = String(best.name) + "|" + "|".join(best.actions.map(func(a): return String(a.label)))
	if sig != _offer.get("sig", ""):
		hud.prompt(best.get("name", ""), best.get("actions", []))
	_offer = best
	if not best.is_empty():
		_offer.sig = sig
		if Input.is_action_just_pressed("interact"):
			var k := 1 if Input.is_key_pressed(KEY_SHIFT) and best.actions.size() > 1 else 0
			best.actions[k].run.call()


func typing() -> bool:
	return netui != null and netui.typing()


# ================================================================== G5: online
## signed in, signed out or switched account: saves follow the account, owners get their floor and the Villa
func _on_user() -> void:
	var uid: String = Net.user.get("uid", "")
	var slot := uid if uid != "" else "guest"
	if slot != GameData.slot:
		_swap_saves(slot)
	tower.owner_access = Net.user.get("owner", "") != ""
	if _villa_lock:
		_villa_lock.visible = uid != "" and Net.user.get("owner", "") == ""
	_went_online = ""
	_pub.a = -1
	if uid == "":
		hud.toast("Signed out. Playing on your own.", 3.0)


## Another player sits down in the middle of a game. Everything saved per player is put away and taken out, not only wallet, friends, quests
## and coins: until 2026-12-25 story, health, challenges and social life were loaded from the guest and written into the account, so a
## signed-in player began the story again at every start.
func _swap_saves(slot: String) -> void:
	for n in [vitals, challenges, story]:
		if n:
			n._save()
	if social:
		GameData.write_save("social", {"rel": social.rel})
	var told: Dictionary = story.pack() if story and GameData.slot == "guest" else {}
	GameData.slot = slot
	game.switch_slot()
	var d := func(nm: String) -> Dictionary:
		var s = GameData.load_save(nm)
		return s if s is Dictionary else {}
	if vitals:
		var v: Dictionary = d.call("vitals")
		vitals.health = clampf(float(v.get("health", 100.0)), 1.0, 100.0)
		vitals.hunger = clampf(float(v.get("hunger", 100.0)), 0.0, 100.0)
		vitals.changed.emit(vitals.health, vitals.hunger)
	if challenges:
		var c: Dictionary = d.call("challenges")
		challenges.prog = c.get("prog", {})
		challenges.paid = c.get("paid", {})
		challenges.best = c.get("best", {})
		challenges.tried = c.get("tried", {})
		challenges.day = String(c.get("day", ""))
		challenges._roll()
	if social:
		social.rel = d.call("social").get("rel", {})
	if story:
		story.take_over(told)
	if oceanarium:
		oceanarium.found = d.call("oceanarium").get("found", false) == true
	if sunken:
		sunken.found = d.call("sunken").get("found", false) == true
	if tower.fit and is_instance_valid(tower.fit) and tower.fit.staff:
		tower.fit.staff._mem = d.call(tower.fit.staff.SAVE)


## the first time this account's profile is there: wear its character, start where you left off
func _on_profile() -> void:
	var uid: String = Net.user.get("uid", "")
	if uid == "" or _went_online == uid or not Net.profile_valid(Net.profile):
		return
	_went_online = uid
	var p: Dictionary = Net.profile
	var ch := Net.local_id(String(p.char))
	if ch != Settings.character:
		Settings.character = ch
		Settings.save()
		player.set_character(ch)
	var MAP_MOVED := 1796428800000.0          # 2026-12-05: spots saved before the map was rearranged may be inside a building
	var x := float(p.get("lastX", 0))
	var z := float(p.get("lastZ", 0))
	if float(p.get("updatedAt", 0)) > MAP_MOVED and absf(x) <= 499 and absf(z) <= 499 and (Net.user.owner != "" or not _in_villa(x, z)) and Vector2(x, z).length() > 1.0:
		player.teleport(Vector3(x, 0, z), player.yaw)
	hud.toast("Welcome back, %s! You are online." % p.name, 3.5)


## play-test 1, bug 4: online, only the Villa's two owners may go onto its plot (database rules). Instead of an
## invisible push, a visibly locked gate sign says so (shown only to signed-in players who are not an owner).
var _villa_lock: Node3D
func _villa_sign() -> void:
	_villa_lock = Node3D.new()
	_villa_lock.name = "VillaPrivate"
	add_child(_villa_lock)
	for at in [Vector3(204.0, 0.0, 320.4), Vector3(187.0, 0.0, 320.4)]:
		var post := MeshInstance3D.new()
		var pm := BoxMesh.new()
		pm.size = Vector3(1.9, 0.75, 0.06)
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.55, 0.08, 0.06)
		pm.material = mat
		post.mesh = pm
		post.position = at + Vector3(0, 2.0, 0)
		_villa_lock.add_child(post)
		var l := Label3D.new()
		l.text = "🔒 PRIVATE\nOwners only"
		l.font_size = 64
		l.pixel_size = 0.0045
		l.outline_size = 10
		l.modulate = Color(1, 0.95, 0.85)
		l.position = at + Vector3(0, 2.0, -0.05)
		l.rotation.y = PI
		_villa_lock.add_child(l)
		var l2 := l.duplicate() as Label3D
		l2.position = at + Vector3(0, 2.0, 0.05)
		l2.rotation.y = 0.0
		_villa_lock.add_child(l2)
	_villa_lock.visible = false


func _in_villa(x: float, z: float) -> bool:        # database.rules.json: only the two owners may stand on the Villa plot
	return x >= 160.0 and x <= 214.0 and z >= 321.0 and z <= 355.0


func _online_tick(delta: float) -> void:
	if not Net.online or Net.profile.is_empty() or not Net.profile_valid(Net.profile):
		return
	var pos := player.global_position
	if _villa_lock:
		_villa_lock.visible = Net.user.owner == ""
	if Net.user.owner == "" and _in_villa(pos.x, pos.z):
		player.teleport(Vector3(187.0, 0.0, 316.0), PI)
		hud.toast("🔒 Private — owner only. The Villa belongs to its two owners.", 4.0)
		return
	# my position for everybody: often while moving, every 2 s standing still (web main.js rhythm)
	_pub.t += delta
	var a := _action()
	var yaw: float = player.body.rotation.y - PI
	var ship: Array = friends.places.ship_at(pos)
	var at: Vector3 = ship[1].to_local(pos) if ship[1] else pos       # on a ship only my own steps count, not her way
	var face: float = yaw - (ship[1].heading if ship[1] else 0.0)
	# 2026-12-24: often only for somebody who can see it; far from everybody once in 1.5 s, still or alone every 10 s ("still here")
	_near_t -= delta
	if _near_t <= 0.0:
		_near_t = 0.5
		_nearest = 1e9
		_crowd = 0
		for o in remote.names_online():
			_crowd += 1
			_nearest = minf(_nearest, (o.pos as Vector3).distance_to(pos))
	var wait: float = (0.1 if _crowd < 4 else 0.2) if _nearest < 60.0 else (0.2 if _nearest < 250.0 else (1.5 if _nearest < 1e8 else 5.0))
	var changed: bool = at.distance_to(_pub.pos) > 0.12 or absf(angle_difference(face, _pub.yaw)) > 0.06 or a != _pub.a or ship[0] != _pub.get("s", "") or Settings.friends_join != _pub.get("j", true)
	var jumped: bool = pos.distance_to(_pub.get("w", pos)) > 25.0 and ship[1] == null
	if (changed and (_pub.t > wait or jumped or ship[0] != _pub.get("s", ""))) or _pub.t > (2.0 if ship[1] and absf(ship[1].speed) > 0.3 and _nearest < 1e8 else 10.0):
		_pub = {"t": 0.0, "pos": at, "w": pos, "yaw": face, "a": a, "s": ship[0], "j": Settings.friends_join}
		Net.publish(pos.x, pos.z, pos.y, yaw, a, ship[0], ship[1].to_local(pos) if ship[1] else Vector3.ZERO, Settings.friends_join)
	Net.save_position(pos.x, pos.z)
	# a character change in Settings goes to everybody (if this account may wear it)
	_char_t -= delta
	if _char_t <= 0.0:
		_char_t = 1.0
		if Net.wire_id(Settings.character) != String(Net.profile.char):
			if Net.char_ok(Settings.character):
				var np: Dictionary = Net.profile.duplicate()
				np.char = Settings.character
				np.lastX = pos.x
				np.lastZ = pos.z
				Net.save_profile(np)
			else:
				hud.toast("Online, only its owner can be %s." % ChilozCharacter.roster()[Settings.character].name, 3.5)
				Settings.character = Net.local_id(String(Net.profile.char))
				Settings.save()
				player.set_character(Settings.character)


## what my body is doing, as a number for the others (public/pose.js POSE; 30 = at a ship's wheel)
var _near_t := 0.0
var _nearest := 1e9
var _crowd := 0
func _action() -> int:
	if mall and not mall.sitting.is_empty():
		return 4
	if player.piloting:
		return 30
	if player.swimming:
		return 6
	var flat := Vector2(player.velocity.x, player.velocity.z).length()
	if flat >= 0.3:
		return 2 if flat > player.walk_speed + 0.5 else 1
	if player.character and player.character._gest_t > 0.0:
		return {"cheer": 10, "drink": 19, "hug": 26}.get(player.character.gest, 0)
	return 0


func interact_now() -> void:        # the TALK / USE button on phones
	if not _offer.is_empty():
		_offer.actions[0].run.call()


func _process(delta: float) -> void:
	if _spawned and not _args.has("shot"):
		var msg: String = Settings.watch(delta)
		if msg != "":
			hud.toast(msg, 5.0)
	if _spawned:
		_online_tick(delta)
	if Net.online and not Net.profile.is_empty() and not clock_local:
		hour = Net.world_hour()             # online: one clock for everybody (the server's time, /world)
	else:
		var fast := Input.is_action_pressed("fast_time") and not typing()
		var h := hour + delta * (24.0 / (DAY_MINUTES * 60.0)) * (40.0 if fast else time_scale * (clock_speed if clock_local else 1.0))
		if h >= 24.0:
			day += 1
		hour = fmod(h, 24.0)
	_update_sky(delta)
	if _args.has("shot") and _spawned:
		_frames += 1
		if _frames == int(_args.get("shotframes", "150")):
			await RenderingServer.frame_post_draw
			var img := get_viewport().get_texture().get_image()
			img.save_png(_args.shot)
			if _args.has("stats"):
				print("[stats] preset=%s scale=%.2f shadows=%d" % [Settings.preset, Settings.scale, Settings.shadows])
				print("[stats] draw_calls=%d objects=%d primitives=%d nodes=%d" % [Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME), Performance.get_monitor(Performance.OBJECT_NODE_COUNT)])
			print("[shot] saved ", _args.shot)
			get_tree().quit()


func _build_sky() -> void:
	atmos = preload("res://scripts/atmos/sky.gd").new()
	atmos.name = "Atmosphere"
	add_child(atmos)
	atmos.build(self)
	env = atmos.env
	sun = atmos.sun
	moon = atmos.moon
	sky_mat = atmos.sky_mat
	day = int(Time.get_unix_time_from_system() / 86400.0) % 3000     # a different moon each real day until online


## the game clock in hours since its beginning (moon phases, seasons and the weather follow it)
func game_hours() -> float:
	if Net.online and not Net.profile.is_empty() and not clock_local:
		return Net.world_game_hours()
	return day * 24.0 + hour


func _update_sky(delta := 0.0) -> void:
	atmos.update(delta)
	night = atmos.night
	if hud:
		hud.set_clock(hour)
