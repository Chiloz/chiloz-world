extends Node
## N4 VOICES v1 (2026-12-20, Josaphat: "the characters don't speak now so we need voices ... if the Gemini API key is
## expensive we can work around that"). The work-around: BABBLE, like Animal Crossing or The Sims. Every line a
## character says is spoken as a quick run of syllables (70 of them, synthesised by tools/godot/makevoice.py, 716 KB,
## no download, no API, works offline). What makes each voice its own:
##   * species + sex: penguins squeak (high), bunnies are soft (mid-high), mini humans lower; women higher than men
##   * a fixed per-character offset (from the id), so the same resident always sounds the same
##   * mood: angry = fast, loud and low; happy = bright and bouncy; sad = slow and low; shout = loud
## Heard in 3D from the speaker (AudioStreamPlayer3D on the "Effects" bus), within 28 m, at most 5 at a time.
## Settings -> Sound -> "Character voices". The day shift (D4, docs/ROADMAP.md) adds pre-recorded Piper TTS lines for
## the story; those play instead of babble when a line has a recording.

const DIR := "res://audio/voice/"
const StaffData := preload("res://scripts/staff/staff_data.gd")
const HEAR := 28.0
const MAX_ON := 5
const BASE := {"penguin": 1.42, "bunny": 1.18, "human": 0.92, "pet": 1.7}
const MOODS := {   # [pitch x, speed x, volume dB, pitch wobble]
	"neutral": [1.0, 1.0, 0.0, 0.06], "happy": [1.1, 1.1, 1.0, 0.12], "angry": [0.9, 1.4, 6.0, 0.05],
	"sad": [0.88, 0.78, -3.0, 0.03], "shout": [1.05, 1.25, 8.0, 0.08], "shy": [1.08, 0.9, -5.0, 0.05],
	"love": [1.12, 0.92, -1.0, 0.1],
}

var main: Node
var syl: Array = []                # AudioStream
var active: Array = []             # {pl: AudioStreamPlayer3D, left: int, gap: float, pitch, wob, speed}
var spoken := 0                    # tests


func setup(m: Node) -> void:
	main = m
	name = "Voices"
	var d := DirAccess.open(DIR)
	if d:
		for f in d.get_files():
			if f.ends_with(".wav") or f.ends_with(".wav.import"):
				var p := DIR + f.trim_suffix(".import")
				if not syl.has(p):
					syl.append(p)
	for i in syl.size():
		syl[i] = load(syl[i])
	syl = syl.filter(func(x): return x != null)


## who: the character's node (Node3D); kind: "penguin" | "bunny" | "human" | "pet"; sex "m"/"f"; id keeps the voice
## the same every time. text: what they say (its length sets how long they babble).
func speak(who: Node3D, text: String, kind := "human", sex := "m", id := "", mood := "neutral") -> void:
	if not Settings.voices or syl.is_empty() or who == null or not is_instance_valid(who):
		return
	var cam := get_viewport().get_camera_3d()
	if cam and cam.global_position.distance_to(who.global_position) > HEAR:
		return
	for a in active:                      # one line at a time per speaker
		if a.who == who:
			a.left = 0
	active = active.filter(func(a): return a.left > 0 and is_instance_valid(a.pl))
	if active.size() >= MAX_ON:
		return
	# D4 (day shift): a line that has a recording (tools/godot/makelines.py -> res://audio/lines/<md5 of the text>.ogg,
	# Piper TTS made offline) is played as it is instead of babble
	var rec := "res://audio/lines/%s.ogg" % text.strip_edges().md5_text()
	if ResourceLoader.exists(rec):
		var lp := AudioStreamPlayer3D.new()
		lp.bus = "Effects"
		lp.unit_size = 5.0
		lp.max_distance = HEAR
		lp.stream = load(rec)
		lp.position = Vector3(0, 1.3, 0)
		who.add_child(lp)
		lp.play()
		lp.finished.connect(lp.queue_free)
		spoken += 1
		return
	var md: Array = MOODS.get(mood, MOODS.neutral)
	var h := float(hash(id if id != "" else str(who.get_instance_id())) % 1000) / 1000.0
	var pitch := float(BASE.get(kind, float(StaffData.WHO[kind].pitch) if StaffData.WHO.has(kind) else 1.0)) * (1.12 if sex == "f" else 0.94) * (0.92 + h * 0.16) * float(md[0])
	var pl := AudioStreamPlayer3D.new()
	pl.bus = "Effects"
	pl.unit_size = 4.0
	pl.max_distance = HEAR
	pl.volume_db = -4.0 + float(md[2])
	pl.position = Vector3(0, 1.3, 0)
	who.add_child(pl)
	var words := maxi(1, text.split(" ", false).size())
	active.append({"who": who, "pl": pl, "left": clampi(int(words * 1.4), 2, 16), "gap": 0.0, "pitch": pitch,
		"wob": float(md[3]), "speed": float(md[1]), "end": text.ends_with("?") and mood != "angry"})
	spoken += 1


func _process(delta: float) -> void:
	for a in active.duplicate():
		if not is_instance_valid(a.pl):
			active.erase(a)
			continue
		a.gap -= delta
		if a.gap > 0.0:
			continue
		if a.left <= 0:
			if not a.pl.playing:
				a.pl.queue_free()
				active.erase(a)
			continue
		a.left -= 1
		var p: float = a.pitch * (1.0 + randf_range(-a.wob, a.wob))
		if a.left == 0 and a.end:
			p *= 1.18                    # a question goes up at the end
		a.pl.stream = syl[randi() % syl.size()]
		a.pl.pitch_scale = clampf(p, 0.4, 3.0)
		a.pl.play()
		a.gap = (0.115 + randf() * 0.05) / float(a.speed) / clampf(p, 0.8, 1.6) * 1.15
		if randf() < 0.12:
			a.gap += 0.12 / float(a.speed)          # a little pause between "words"


## the voice kind of a roster character (res://characters/roster.json)
static func kind_of(info: Dictionary) -> String:
	return String(info.get("species", "human"))
