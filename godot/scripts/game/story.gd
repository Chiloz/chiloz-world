extends Node3D
## N7 THE STORY (2026-12-20, Josaphat: "we need to build a story in the game now"). docs/ROADMAP.md has the plan:
##
##   THE BROKEN CROWN. The gold crown on the CHILOZ WORLD sign once kept Kopala's sky and sea in balance. On the night
##   of the great storm it shattered, and its five shards fell where nobody could easily follow: the mountain summit,
##   the deep sea past Samfya, the sky isles, the Crystal Throat, and the vault under the mall. Whoever brings the
##   five home puts the crown back together... and the crown keeps one last secret (the finale: a message from
##   Josaphat to Corin, which he writes himself).
##
## CHAPTER 1 "The Summit Shard" is in the game now:
##   1. Mama Bwalya, the old keeper of the crown, waits on the plaza in front of FIN TOWER, right where you arrive in Kopala (gold name tag, E to talk).
##   2. She sends you to Kalaba, the old fisherman on Samfya Pier, who saw gold light on the mountain the night of
##      the storm.
##   3. Climb to the summit: the shard glows there (E to pick it up).
##   4. Bring it back to Mama Bwalya: K150, the first shard on the crown (1 / 5), and a hint of Chapter 2.
## The current goal is a gold beam in the world and a line under the health bars (with the distance). Talk lines
## are spoken (babble voices). Progress is saved per player slot (GameData "story").
## CHAPTER 5 "The Vault" (scripts/world/crown_vault.gd: the old door behind the mall, four rooms) and CHAPTER 6 "The Crown" (the finale,
## scripts/game/finale.gd: the crown comes together, the balcony over Kopala, the message) came on 2026-12-24.
## Josaphat's message to Corin is NOT here: it lives in the database (private/finale), only the two owners can read it.
## 2026-12-24 also: the story follows the ACCOUNT now. It used to read the guest's save before you were signed in and never looked again,
## so a signed-in player started at chapter 1 after every restart.

signal progressed(chapter: int, step: int)

const KEEPER := {"id": "bunny-f-14", "name": "Mama Bwalya", "at": Vector3(25.0, 0.0, -123.5), "yaw": 1.2}
const FISHER := {"id": "penguin-m-12", "name": "Old Kalaba", "at": Vector3(255.5, 0.0, -31.5), "yaw": 1.57}
const SUMMIT := Vector3(-11.99, 0.0, -390.8)
const SHARDS := 5
const LAST_CHAPTER := 6         # 5 = the vault, 6 = the finale

## each step: who/where the goal is, the tracker line, and what is said when it is reached
const CH1 := [
	{"goal": "keeper", "track": "Talk to Mama Bwalya on the FIN TOWER plaza", "lines": [
		["Mama Bwalya", "Ah, a new face. Come closer, child. Do you see the gold crown on the CHILOZ WORLD sign?"],
		["Mama Bwalya", "It was real once. It kept our sky and our sea in balance. On the night of the great storm it broke into five shards."],
		["Mama Bwalya", "I am too old to look for them. But you... Go and see Old Kalaba on Samfya Pier. He was out fishing that night."]]},
	{"goal": "fisher", "track": "Find Old Kalaba on Samfya Pier", "lines": [
		["Old Kalaba", "Mama Bwalya sent you? Then it is time. Sit, sit."],
		["Old Kalaba", "That night the sky split open. I saw a light fall, gold like the sunrise, right onto the top of the mountain."],
		["Old Kalaba", "Nobody believed me. Climb up there and see for yourself. And watch out for the sharks on your way back!"]]},
	{"goal": "summit", "track": "Climb to the summit of the mountain and find the light", "lines": [
		["", "Something glows between the rocks... a shard of gold, warm in your hands. The first piece of the crown!"]]},
	{"goal": "keeper", "track": "Bring the shard back to Mama Bwalya", "lines": [
		["Mama Bwalya", "You found it! Oh, look how it shines. One shard home, four to go."],
		["Mama Bwalya", "Here, K150 for your trouble. And listen: Kalaba says that on still nights the sea past the pier glows from below."],
		["Mama Bwalya", "The second shard is down there, I am sure of it. Go and ask Kalaba about the glow when you are ready."]],
		"reward": 150, "shard": true},
]

## CHAPTER 2 "The Deep Shard" (the wreck of the Mweru Queen, scripts/sea/wreck.gd)
const CH2 := [
	{"goal": "fisher", "track": "Ask Old Kalaba about the glow under the sea", "lines": [
		["Old Kalaba", "The glow? That is the Mweru Queen. She went down in the storm with a hold full of copper."],
		["Old Kalaba", "Swim out east, past the end of the pier, then down, down where the water turns dark. She lies on her side at the edge of the deep."],
		["Old Kalaba", "Take a deep breath. And the sharks... they guard her now. Be quick, and if one comes for you, swim for the pier!"]]},
	{"goal": "wreck", "track": "Swim out past the pier head and dive to the wreck", "lines": [
		["", "There she is: the Mweru Queen, lying on her side in the deep, green with weed. Something gold glows on her deck..."]]},
	{"goal": "shard2", "track": "Take the glowing shard from the wreck's deck", "lines": [
		["", "The second shard! It hums in the water like a bell. Now get back to the shore before the sharks notice."]]},
	{"goal": "keeper", "track": "Bring the second shard to Mama Bwalya", "lines": [
		["Mama Bwalya", "Two shards! The crown remembers the sea now. Can you feel it humming?"],
		["Mama Bwalya", "K250 for you, brave one. And listen well: the third shard fell into the clouds."],
		["Mama Bwalya", "Only those who sail far out to sea ever find the sky isles. Kalaba knows the way."]],
		"reward": 250, "shard": true},
]

## CHAPTER 3 "The Sky Shard" (the first sky isle, scripts/sea/skyisles.gd + isle_life.gd)
const CH3 := [
	{"goal": "fisher", "track": "Ask Old Kalaba how to reach the sky isles", "lines": [
		["Old Kalaba", "The sky isles... I saw them once, when I was young and foolish. Take one of the ships at the pier."],
		["Old Kalaba", "Sail east, far past where the water turns deep blue, until you see clouds hanging low on the sea. The island hides inside them."],
		["Old Kalaba", "There is a rope down to the water. Climb it. And mind the people up there: they do not get many visitors."]]},
	{"goal": "isle", "track": "Sail east to the sky isle and climb up", "lines": [
		["", "You made it: an island floating in the clouds, with houses, pets and people. Up on the Cloud Steps, past the chest, something gold is shining..."]]},
	{"goal": "shard3", "track": "Find the shard at the top of the Cloud Steps", "lines": [
		["", "The third shard! It is light as a feather and cold as the clouds. Three of five. Time to sail home."]]},
	{"goal": "keeper", "track": "Bring the third shard to Mama Bwalya", "lines": [
		["Mama Bwalya", "Three! I can hear the crown singing now, faintly. You have a gift, child."],
		["Mama Bwalya", "K400 for you. The fourth shard is in the Crystal Throat, the first cave on the mountain."],
		["Mama Bwalya", "Go to its mouth and listen. Something in there has been calling at night."]],
		"reward": 400, "shard": true},
]

## CHAPTER 4 "The Crystal Throat" (scripts/world/cave.gd)
const CH4 := [
	{"goal": "cave", "track": "Go to the mouth of the Crystal Throat on the mountain", "lines": [
		["", "A cold wind breathes out of the dark, and from somewhere deep inside comes a chime, like glass. Go in (E at the mouth)."]]},
	{"goal": "shard4", "track": "Find the fourth shard in the Heart of the Throat", "lines": [
		["", "In the Heart of the Throat, on a pedestal of rock ringed with crystals: the fourth shard. Four of five!"]]},
	{"goal": "keeper", "track": "Bring the fourth shard to Mama Bwalya", "lines": [
		["Mama Bwalya", "Four shards... I never thought I would live to see this day. Look at it glow!"],
		["Mama Bwalya", "K600, and my thanks. The last shard is locked in the old vault under Riverdale Mall."],
		["Mama Bwalya", "Come back to me when you have caught your breath. I know a way in."]],
		"reward": 600, "shard": true},
]

## CHAPTER 5 "The Vault" (scripts/world/crown_vault.gd)
const CH5 := [
	{"goal": "keeper", "track": "Ask Mama Bwalya about the vault under the mall", "lines": [
		["Mama Bwalya", "Before there was a mall there was a hill, and in the hill a vault. My grandmother swept its floors."],
		["Mama Bwalya", "They built right over it and forgot the door. It is still there, in the loading yard behind Riverdale Mall. Old bronze, a little crown above it."],
		["Mama Bwalya", "The vault will not fight you. It will ask you what you have learnt: the light, the water, the wind and the song. Take your time."]]},
	{"goal": "door", "track": "Find the old bronze door behind Riverdale Mall", "lines": [
		["", "The four shards in your pocket grow warm. Something inside the door turns over, once, like a sleeper. It opens."]]},
	{"goal": "shard5", "track": "Find the fifth shard in the old vault", "lines": [
		["", "The fifth shard. The other four hum when it touches them, and far behind the round door something hums back."]]},
	{"goal": "keeper", "track": "Bring the fifth shard to Mama Bwalya", "lines": [
		["Mama Bwalya", "All five. All five! Forgive an old woman her tears, child."],
		["Mama Bwalya", "K1000, though no money pays for this. Now listen. The round door at the end of the vault is open."],
		["Mama Bwalya", "Go back there. I will meet you in the chamber. I am slow, but I know a shorter way."]],
		"reward": 1000, "shard": true},
]

## CHAPTER 6 "The Crown" (the finale, scripts/game/finale.gd)
const CH6 := [
	{"goal": "chamber", "track": "Meet Mama Bwalya in the Crown Chamber, behind the vault", "lines": [
		["Mama Bwalya", "Here it stood, before the storm. Nobody has walked on this floor since that night."],
		["Mama Bwalya", "Lay the shards on the plinth. They remember where they belong."],
		["Mama Bwalya", "And what comes after that is not for me. It is for you."]]},
	{"goal": "crown", "track": "Lay the five shards on the plinth", "lines": [
		["", "The crown is warm, and much lighter than it looks."]]},
	{"goal": "keeper", "track": "Show Mama Bwalya the crown", "lines": [
		["Mama Bwalya", "Look at you. Look at that sky! I saw it from down here, every colour there is."],
		["Mama Bwalya", "Keep it. It was never meant to lie in a vault. Wear it, or let somebody you love wear it."],
		["Mama Bwalya", "And when you want to see Kopala from up there again, the door behind the mall knows you now."]]},
]

var main: Node
var player: Node3D
var chapter := 1
var step := 0
var shards := 0
var vault: Node3D               # scripts/world/crown_vault.gd
var finale: Node3D              # scripts/game/finale.gd
var reached_wind := false       # past the room of wind (you come back behind it)
var crown := false              # the crown is yours
var wearing := false
var _worn: Node3D
var _wear_t := 0.0
var npcs := {}                  # "keeper"/"fisher" -> Node3D
var _beam: MeshInstance3D
var _shard: Node3D
var _track: Label
var _panel: PanelContainer
var _who: Label
var _text: Label
var _queue: Array = []
var _on_done: Callable
var talks := 0                  # tests
var wreck: Node3D               # scripts/sea/wreck.gd
var _shard2: Node3D
var _shard3: Node3D
var _shard4: Node3D
var _shard5: Node3D
var cave: Node3D                # scripts/world/cave.gd (the Crystal Throat inside)
const CAVE_MOUTH := Vector3(-80.912, 0.0, -316.839)


func setup(m: Node, p: Node3D) -> void:
	main = m
	player = p
	name = "Story"
	npcs.keeper = _npc(KEEPER)
	npcs.fisher = _npc(FISHER)
	_build_beam()
	wreck = preload("res://scripts/sea/wreck.gd").new()
	add_child(wreck)
	wreck.setup(main)
	_shard2 = _shard.duplicate()
	add_child(_shard2)
	_shard2.visible = false
	_shard3 = _shard.duplicate()
	add_child(_shard3)
	_shard3.visible = false
	cave = preload("res://scripts/world/cave.gd").new()
	add_child(cave)
	cave.setup(main, self)
	_shard4 = _shard.duplicate()
	_shard4.visible = false
	_shard5 = _shard.duplicate()
	add_child(_shard5)
	_shard5.visible = false
	vault = preload("res://scripts/world/crown_vault.gd").new()
	add_child(vault)
	vault.setup(main, self)
	finale = preload("res://scripts/game/finale.gd").new()
	add_child(finale)
	finale.setup(main, self)
	_build_ui()
	reload()


## read this account's story. Older saves that stand at the end of a chapter walk on into the new ones.
func reload() -> void:
	var s = GameData.load_save("story")
	if not (s is Dictionary):
		s = {}
	chapter = clampi(int(s.get("chapter", 1)), 1, LAST_CHAPTER)
	step = int(s.get("step", 0))
	shards = int(s.get("shards", 0))
	reached_wind = bool(s.get("wind", false))
	crown = bool(s.get("crown", false))
	wearing = crown and bool(s.get("wearing", false))
	for k in vault.solved:
		vault.solved[k] = bool((s.get("vault", {}) as Dictionary).get(k, false))
	while step >= _steps().size() and chapter < LAST_CHAPTER:
		chapter += 1
		step = 0
	_refresh()


## another player sits down (main.gd _swap_saves). `guest`: what was played without an account; an account without a story goes on from there
func take_over(guest: Dictionary) -> void:
	if vault.inside or finale.on:
		vault.drop()
		finale._leave_balcony()
		player.teleport(vault.door_at + Vector3(0.6, 0.2, 0), 0.0, true)
	if GameData.slot != "guest" and GameData.load_save("story") == null and (int(guest.get("chapter", 1)) > 1 or int(guest.get("step", 0)) > 0):
		GameData.write_save("story", guest)
	_panel.visible = false
	reload()


func pack() -> Dictionary:
	return {"chapter": chapter, "step": step, "shards": shards, "wind": reached_wind, "crown": crown, "wearing": wearing, "vault": vault.solved.duplicate()}


func _save() -> void:
	GameData.write_save("story", pack())


func _ground(at: Vector3, from_up := 200.0) -> Vector3:
	var q := PhysicsRayQueryParameters3D.create(at + Vector3.UP * from_up, at + Vector3.DOWN * 60.0, 1)
	var h := get_world_3d().direct_space_state.intersect_ray(q)
	return Vector3(at.x, float(h.position.y), at.z) if not h.is_empty() else at


func _npc(d: Dictionary) -> Node3D:
	var n := Node3D.new()
	n.name = "story_" + String(d.name).replace(" ", "_")
	add_child(n)
	var c := ChilozCharacter.new()
	n.add_child(c)
	c.setup(String(d.id), false)
	n.global_position = _ground(d.at, 8.0)          # low ray: never onto a ship's mast or a roof
	n.rotation.y = float(d.yaw)
	var tag := Label3D.new()
	tag.text = "★ " + String(d.name)
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.font_size = 44
	tag.pixel_size = 0.004
	tag.outline_size = 12
	tag.modulate = Color(1.0, 0.82, 0.3)
	tag.position.y = c.height + 0.4
	tag.visibility_range_end = 40.0
	n.add_child(tag)
	n.set_meta("char", c)
	if main.crowd:
		main.crowd.register(n, 0.3, c.height, true, false)
	return n


func _physics_process(delta: float) -> void:
	for k in npcs:
		var n: Node3D = npcs[k]
		var c: ChilozCharacter = n.get_meta("char")
		c.animate(delta, 0.0)
		var d := player.global_position - n.global_position
		if d.length() < 6.0:                                      # they look at you when you come close
			n.rotation.y = lerp_angle(n.rotation.y, atan2(-d.x, -d.z), 1.0 - exp(-4.0 * delta))
	if _beam and _beam.visible:
		_beam.rotate_y(delta * 0.6)
	_wear(delta)
	if _panel.visible and player.global_position.distance_to(_said_at) > 25.0:      # travelled away in the middle of a talk: it can be heard again
		_panel.visible = false
		_queue.clear()
		_on_done = Callable()
	var st0 := _steps()
	if step < st0.size():
		var gk := String(st0[step].goal)
		if gk == "wreck" and wreck.built and player.global_position.distance_to(wreck.spot + Vector3(0, 4, 0)) < 18.0 and not _panel.visible:
			reach("wreck")
		if gk == "shard2" and wreck.built and wreck.deck_spot != Vector3.ZERO:
			if not _shard2.visible:
				_shard2.visible = true
				_shard2.global_position = wreck.deck_spot
				_shard2.set_meta("y0", _shard2.position.y)
			_shard2.rotate_y(delta * 1.5)
		if gk == "cave" and player.global_position.distance_to(cave.mouth_pos()) < 9.0 and not _panel.visible:
			reach("cave")
		if gk == "isle":
			var isle := _isle()
			if not isle.is_empty() and isle.get("landing", Vector3.INF) != Vector3.INF and player.global_position.distance_to(isle.landing) < 45.0 and not _panel.visible:
				reach("isle")
		if gk == "shard3":
			var sp := _isle_spot()
			if sp != Vector3.INF:
				_shard3.visible = true
				_shard3.global_position = sp
				_shard3.rotate_y(delta * 1.5)
		if gk in ["shard4"] and _shard4.is_inside_tree():
			_shard4.visible = true
			_shard4.rotate_y(delta * 1.5)
		if gk in ["wreck", "shard2", "isle", "shard3"] and _beam.visible:
			_beam.global_position = goal_pos() + Vector3(0, 30.0, 0)
	if _shard and _shard.visible:
		_shard.rotate_y(delta * 1.5)
		_shard.position.y = _shard.get_meta("y0") + sin(Time.get_ticks_msec() / 400.0) * 0.12
	if _track and _track.visible:
		var g := goal_pos()
		if g != Vector3.INF:
			var cur := _steps()[step] as Dictionary
			_track.text = "  ★ THE BROKEN CROWN · %s  (%d m)   Shards %d/%d  " % [cur.track, int(player.global_position.distance_to(g)), shards, SHARDS]


func _steps() -> Array:
	match chapter:
		1:
			return CH1
		2:
			return CH2
		3:
			return CH3
		4:
			return CH4
		5:
			return CH5
		6:
			return CH6
	return []


## what the story waits for right now ("" = it is told)
func goal() -> String:
	var st := _steps()
	return String(st[step].goal) if step < st.size() else ""


func finished() -> bool:
	return chapter == LAST_CHAPTER and goal() == ""


func _chapter_done() -> void:
	if chapter < LAST_CHAPTER:      # the next chapter starts right away (Mama Bwalya's last line points to it)
		chapter += 1
		step = 0
		_save()
		_refresh()


func goal_pos() -> Vector3:
	var st := _steps()
	if step >= st.size():
		return Vector3.INF
	match String(st[step].goal):
		"keeper":
			return npcs.keeper.global_position
		"fisher":
			return npcs.fisher.global_position
		"summit":
			return _shard.global_position if _shard else SUMMIT
		"wreck":
			return wreck.spot + Vector3(0, 4, 0)
		"shard2":
			return _shard2.global_position if wreck.built else wreck.spot + Vector3(0, 4, 0)
		"isle":
			var isle := _isle()
			return (isle.landing if isle.landing != Vector3.INF else isle.pos) if not isle.is_empty() else Vector3.INF
		"shard3":
			return _shard3.global_position if _shard3.visible else _isle_spot()
		"cave":
			return cave.mouth_pos()
		"shard4":
			return _shard4.global_position if _shard4.is_inside_tree() and cave.inside else cave.mouth_pos()
		"door":
			return vault.door_pos()
		"shard5":
			return vault.at(vault.PEDESTAL) if vault.inside else vault.door_pos()
		"chamber", "crown":
			return vault.at(vault.PLINTH) if vault.inside else vault.door_pos()
	return Vector3.INF


func _refresh() -> void:
	var g := goal_pos()
	_beam.visible = g != Vector3.INF and not vault.inside and not finale.on
	if _beam.visible:
		_beam.global_position = g + Vector3(0, 30.0, 0)
	var st := _steps()
	_shard.visible = step < st.size() and String(st[step].goal) == "summit"
	_shard2.visible = step < st.size() and String(st[step].goal) == "shard2" and wreck.built
	_shard3.visible = false
	_shard4.visible = step < st.size() and String(st[step].goal) == "shard4"
	if vault.inside:
		_shard5.visible = goal() == "shard5"
	_track.visible = step < st.size() and not finale.on                    # told to the end: no goal line any more


## Interaction provider (main.gd): talk to the keeper / fisherman, pick up the shard
func best(p: Vector3) -> Dictionary:
	if _panel.visible:
		return {}
	for q in [cave, vault, finale]:
		var co: Dictionary = q.best(p) if q else {}
		if not co.is_empty():
			return co
	var st := _steps()
	for k in npcs:
		var d: float = p.distance_to((npcs[k] as Node3D).global_position)
		if d < 3.0:
			var nm: String = (KEEPER if k == "keeper" else FISHER).name
			var is_goal: bool = step < st.size() and String(st[step].goal) == k
			var acts := [{"label": "Talk", "run": func(): talk(k, is_goal)}]
			if k == "keeper" and crown:
				acts.append({"label": "Take off the crown" if wearing else "Wear the crown", "run": func():
					wearing = not wearing
					_wear_t = 0.0
					_save()})
			return {"d": d, "name": nm, "actions": acts}
	if _shard3.visible and p.distance_to(_shard3.global_position) < 3.0:
		return {"d": p.distance_to(_shard3.global_position), "name": "The third shard", "actions": [{"label": "Take it", "run": func(): reach("shard3")}]}
	if _shard4.is_inside_tree() and _shard4.visible and p.distance_to(_shard4.global_position) < 3.0:
		return {"d": p.distance_to(_shard4.global_position), "name": "The fourth shard", "actions": [{"label": "Take it", "run": func(): reach("shard4")}]}
	if _shard2.visible and p.distance_to(_shard2.global_position) < 3.5:
		return {"d": p.distance_to(_shard2.global_position), "name": "The second shard", "actions": [{"label": "Take it", "run": func(): reach("shard2")}]}
	if _shard.visible and p.distance_to(_shard.global_position) < 3.0:
		return {"d": p.distance_to(_shard.global_position), "name": "A golden light", "actions": [{"label": "Pick it up", "run": func(): reach("summit")}]}
	return {}


func talk(who: String, is_goal: bool) -> void:
	talks += 1
	if is_goal:
		reach(who)
		return
	var nm: String = (KEEPER if who == "keeper" else FISHER).name
	var line := "The crown will not mend itself, child." if who == "keeper" else "The sea is calm today. Good for fishing."
	if finished():
		line = "The door behind the mall is always open for you. The view is better with two, you know." if who == "keeper" else "I saw the sky that night. Best fishing of my life, and I did not catch a thing."
	_say([[nm, line]], Callable())


## the player reached the current goal: play its lines, then move on
func reach(goal: String) -> void:
	var st := _steps()
	if step >= st.size() or String(st[step].goal) != goal:
		return
	var cur: Dictionary = st[step]
	_say(cur.lines, func():
		if cur.get("shard", false):
			shards += 1
		if int(cur.get("reward", 0)) > 0 and main.game and main.game.inv:
			main.game.inv.add_money(int(cur.reward), "story")
		step += 1
		_save()
		_refresh()
		progressed.emit(chapter, step)
		if main.hud:
			main.hud.toast("Story: " + (String(st[step].track) if step < st.size() else ("The Broken Crown is told. Thank you for playing!" if chapter == LAST_CHAPTER
				else "Chapter %d complete! +K%d" % [chapter, int(cur.get("reward", 0))])), 3.5)
		if goal == "door":
			vault.enter()
		if step >= st.size():
			_chapter_done())


# ------------------------------------------------------------------ chapters 5 and 6: what the vault and the finale offer
func door_actions() -> Array:
	var acts: Array = []
	if chapter >= 6:
		acts.append({"label": "Go down to the Crown Chamber", "run": func(): vault.enter("chamber")})
	elif goal() == "door":
		acts.append({"label": "Open the old door", "run": func(): reach("door")})
	elif chapter == 5 and step > 1:
		acts.append({"label": "Go down into the vault", "run": func(): vault.enter()})
	else:
		acts.append({"label": "Listen at the door", "run": func(): _say([["", "Locked. But if you hold your breath, something behind it hums."]], Callable())})
	acts.append_array(_author())
	return acts


func plinth_actions() -> Array:
	if _panel.visible or finale._busy:
		return []
	var acts: Array = []
	if goal() == "crown":
		acts.append({"label": "Lay down the five shards", "run": func(): finale.play(true)})
	elif finished() or crown:
		acts.append({"label": "Go up to the Crown Balcony", "run": func(): finale.play(false)})
	acts.append_array(_author())
	return acts


## only on Josaphat's own account: write the message, see the ending as she will see it (his story does not move)
func _author() -> Array:
	if not finale.owner_is("penguin"):
		return []
	return [{"label": "Write the message", "run": finale.open_editor}, {"label": "Preview the ending", "run": func(): finale.play(false)}]


func chamber_talk() -> void:
	_say([["Mama Bwalya", "Go on, child. The plinth has waited long enough." if goal() == "crown" else "I like to sit down here sometimes. It is quiet, and the floor remembers me."]], Callable())


## the crown is taken from the balcony
func crown_won() -> void:
	crown = true
	wearing = true
	_wear_t = 0.0
	reach("crown")
	_save()


## a small crown on the player's head (between the ears of a bunny); it follows a change of character
func _wear(delta: float) -> void:
	_wear_t -= delta
	if _wear_t > 0.0:
		return
	_wear_t = 0.5
	var ch: ChilozCharacter = player.get("character")
	var head: Node3D = ch._parts.get("HEAD") if ch else null
	if is_instance_valid(_worn) and (not wearing or _worn.get_parent() != head):
		_worn.queue_free()
		_worn = null
	if wearing and head and not is_instance_valid(_worn):
		_worn = GoldCrown.whole()
		head.add_child(_worn)
		_worn.scale = Vector3.ONE * 0.2
		_worn.position = Vector3(0, 0.2, -0.01)
		_worn.rotation.x = -0.08


# ------------------------------------------------------------------ dialogue panel
func _say(lines: Array, done: Callable) -> void:
	_queue = lines.duplicate()
	_on_done = done
	_said_at = player.global_position
	_panel.visible = true
	_next()


var _said_at := Vector3.ZERO


func _next() -> void:
	if _queue.is_empty():
		if not _panel.visible:
			return                                  # already closed: an extra E press must not run the ending twice
		_panel.visible = false
		var done := _on_done
		_on_done = Callable()
		if done.is_valid():
			done.call()
		return
	var l: Array = _queue.pop_front()
	_who.text = String(l[0])
	_who.visible = l[0] != ""
	_text.text = String(l[1])
	var speaker: Node3D = (vault.keeper if vault.inside and vault.keeper else npcs.keeper) if l[0] == KEEPER.name else (npcs.fisher if l[0] == FISHER.name else null)
	if speaker and main.voices:
		main.voices.speak(speaker, String(l[1]), "penguin" if speaker == npcs.fisher else "bunny", "m" if speaker == npcs.fisher else "f", String(l[0]), "neutral")


func _unhandled_input(e: InputEvent) -> void:
	if _panel and _panel.visible and (e.is_action_pressed("interact") or e.is_action_pressed("jump") or e.is_action_pressed("ui_accept")):
		get_viewport().set_input_as_handled()
		_next()
	elif _panel and _panel.visible and e.is_action_pressed("ui_cancel"):        # Esc: straight to the end of the talk
		get_viewport().set_input_as_handled()
		_queue.clear()
		_next()


func _build_ui() -> void:
	_track = Label.new()
	_track.add_theme_font_size_override("font_size", 13)
	_track.add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	var bx := StyleBoxFlat.new()
	bx.bg_color = Color(0.04, 0.06, 0.1, 0.7)
	bx.set_corner_radius_all(8)
	bx.content_margin_left = 6
	bx.content_margin_right = 6
	bx.content_margin_top = 3
	bx.content_margin_bottom = 3
	_track.add_theme_stylebox_override("normal", bx)
	_track.position = Vector2(16, 80)
	_track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	main.hud.add_child(_track)
	_panel = PanelContainer.new()
	_panel.theme = UIKit.theme()
	_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	_panel.offset_left = -330
	_panel.offset_right = 330
	_panel.offset_top = -210
	_panel.offset_bottom = -70
	_panel.visible = false
	main.hud.add_child(_panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 8)
	_panel.add_child(v)
	_who = Label.new()
	_who.add_theme_font_size_override("font_size", 18)
	_who.add_theme_color_override("font_color", Color(1.0, 0.82, 0.3))
	v.add_child(_who)
	_text = Label.new()
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.custom_minimum_size = Vector2(620, 54)
	_text.add_theme_font_size_override("font_size", 16)
	v.add_child(_text)
	var b := Button.new()
	b.text = "Next  (E)"
	b.size_flags_horizontal = Control.SIZE_SHRINK_END
	b.pressed.connect(_next)
	v.add_child(b)


func _build_beam() -> void:
	_beam = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.35
	cm.bottom_radius = 0.6
	cm.height = 60.0
	_beam.mesh = cm
	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(1.0, 0.8, 0.25, 0.28)
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.cull_mode = BaseMaterial3D.CULL_DISABLED
	bm.emission_enabled = true
	bm.emission = Color(1.0, 0.75, 0.2)
	_beam.material_override = bm
	_beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_beam)
	(_beam.mesh as CylinderMesh).height = 60.0
	_beam.position.y = 30.0
	# the shard: a golden crystal that floats and turns, with a warm light
	_shard = Node3D.new()
	add_child(_shard)
	var g := _ground(SUMMIT)
	_shard.global_position = g + Vector3(0, 1.1, 0)
	_shard.set_meta("y0", _shard.position.y)
	var mi := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.35, 0.7, 0.18)
	mi.mesh = pm
	var sm := StandardMaterial3D.new()
	sm.albedo_color = Color(1.0, 0.78, 0.2)
	sm.metallic = 1.0
	sm.roughness = 0.2
	sm.emission_enabled = true
	sm.emission = Color(1.0, 0.7, 0.15)
	sm.emission_energy_multiplier = 2.0
	mi.material_override = sm
	_shard.add_child(mi)
	var mi2 := MeshInstance3D.new()
	mi2.mesh = pm
	mi2.material_override = sm
	mi2.rotation.x = PI
	mi2.position.y = -0.55
	_shard.add_child(mi2)
	var lt := OmniLight3D.new()
	lt.light_color = Color(1.0, 0.8, 0.4)
	lt.light_energy = 2.0
	lt.omni_range = 6.0
	_shard.add_child(lt)



# ------------------------------------------------------------------ chapter 3 helpers: the first sky isle
func _isle() -> Dictionary:
	if main.sea and main.sea.get("isles") and main.sea.isles and main.sea.isles.isles.size() > 0:
		return main.sea.isles.isles[0]
	return {}


## the shard waits on top of the Cloud Steps arena, by the sky chest (only once the island's life is built)
func _isle_spot() -> Vector3:
	var isle := _isle()
	if isle.is_empty() or isle.get("life") == null or not is_instance_valid(isle.life):
		return Vector3.INF
	var ch = isle.life.get("chest")
	if ch == null or not is_instance_valid(ch):
		return Vector3.INF
	return (ch as Node3D).global_position + Vector3(-1.6, 1.2, 0)
