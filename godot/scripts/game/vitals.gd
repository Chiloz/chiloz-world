extends Node
## N3 (2026-12-20, Josaphat: "sharks need to attack and hurt the characters, you revive through eating, and if you are
## killed you respawn somewhere"). HEALTH and HUNGER for the player.
##
##  * Health 0..100. Sharks bite (scripts/sea/sealife.gd), a long fall hurts. At 0 you black out: the screen fades and
##    you wake up at the Mini Town clinic (or on Samfya Beach if it happened at sea), a little poorer (the clinic bill,
##    10% of your kwacha, K5 at least, K50 at most), with half your health back.
##  * Hunger 0..100 (100 = full). It runs down over about 45 minutes of play. Above 40 your health slowly comes back;
##    at 0 you start to lose health (slowly: eat something!).
##  * Eating and drinking (the Bag, Use) fill you up and heal: a meal +45 hunger +25 health, a snack +22/+10,
##    a drink +12/+6, fish you caught (cooked, we assume) +30/+15.
##  * Saved per player slot (GameData "vitals"). Two small bars under the top bar (hud.gd), red when low.

signal changed(health: float, hunger: float)
signal died(why: String)

const HUNGER_TIME := 45.0 * 60.0          # seconds from full to empty
const REGEN := 0.6                        # health per second when fed (above 40)
const STARVE := 0.25                      # health per second lost at 0 hunger
const CLINIC := Vector3(-145.0, 0.0, 97.5)
const FOOD := {"meal": [45.0, 25.0], "snack": [22.0, 10.0], "drink": [12.0, 6.0], "fish": [30.0, 15.0]}

var main: Node
var player: Node
var health := 100.0
var hunger := 100.0
var dead := false
var deaths := 0
var bites := 0
var _save_t := 0.0
var _hurt_cd := 0.0
var _fall_from := NAN
var _last := Vector3.ZERO
var _flash: ColorRect


func setup(m: Node, p: Node) -> void:
	main = m
	player = p
	name = "Vitals"
	var s = GameData.load_save("vitals")
	if s is Dictionary:
		health = clampf(float(s.get("health", 100.0)), 1.0, 100.0)
		hunger = clampf(float(s.get("hunger", 100.0)), 0.0, 100.0)
	if main.game and main.game.inv:
		main.game.inv.changed.connect(_on_inv)
	_flash = ColorRect.new()
	_flash.color = Color(0.75, 0.0, 0.0, 0.0)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if main.hud:
		main.hud.add_child(_flash)
	changed.emit(health, hunger)


func _on_inv(ev: String, data: Dictionary) -> void:
	if ev != "use":
		return
	var it := GameData.item(String(data.get("id", "")))
	var f: Array = FOOD.get(String(it.get("kind", "")), [])
	if f.is_empty():
		return
	eat(float(f[0]), float(f[1]))


func eat(fill: float, heal: float) -> void:
	hunger = minf(100.0, hunger + fill)
	health = minf(100.0, health + heal)
	changed.emit(health, hunger)
	_save()


func hurt(n: float, why := "") -> void:
	if dead or n <= 0.0:
		return
	health = maxf(0.0, health - n)
	_flash.color.a = clampf(0.25 + n / 60.0, 0.25, 0.6)
	if why == "shark":
		bites += 1
	if main.sound and main.sound.has_method("ui"):
		main.sound.ui("tap")
	changed.emit(health, hunger)
	if health <= 0.0:
		die(why)


func die(why := "") -> void:
	if dead:
		return
	dead = true
	deaths += 1
	died.emit(why)
	var at_sea: bool = why == "shark" or bool(player.get("swimming"))
	var bill := 0
	if main.game and main.game.inv:
		bill = clampi(int(round(main.game.inv.k * 0.1)), 5, 50)
		bill = mini(bill, int(main.game.inv.k))
		main.game.inv.spend(bill, "clinic")
	var wake := func():
		health = 50.0
		hunger = maxf(hunger, 35.0)
		if at_sea and main.spots.has("beach"):
			main.go("beach")
		else:
			player.teleport(CLINIC, PI)
		dead = false
		changed.emit(health, hunger)
		_save()
	var msg := ("A shark got you! " if why == "shark" else ("You fainted from hunger. " if why == "hunger" else "You blacked out. "))
	msg += ("You wake up on Samfya Beach." if at_sea else "You wake up at the Mini Town clinic.")
	if bill > 0:
		msg += " Clinic bill: K%d." % bill
	if main.hud and main.hud.has_method("fade"):
		main.hud.fade(wake, 1.2)
		main.hud.toast(msg, 5.0)
	else:
		wake.call()


func _physics_process(delta: float) -> void:
	if player == null:
		return
	_flash.color.a = maxf(0.0, _flash.color.a - delta * 1.2)
	if dead:
		return
	hunger = maxf(0.0, hunger - delta * 100.0 / HUNGER_TIME)
	if hunger > 40.0 and health < 100.0:
		health = minf(100.0, health + REGEN * delta)
	elif hunger <= 0.0:
		health = maxf(0.0, health - STARVE * delta)
		if health <= 0.0:
			die("hunger")
	# long falls hurt (not into water). A teleport (travel, doors, lifts) is not a fall.
	var pl := player as CharacterBody3D
	if pl and _last.distance_to(pl.global_position) > 12.0:
		_fall_from = NAN
	_last = pl.global_position if pl else _last
	if pl and not pl.is_on_floor() and not bool(pl.get("swimming")):
		if is_nan(_fall_from) or pl.global_position.y > _fall_from:
			_fall_from = pl.global_position.y
	elif pl and pl.is_on_floor():
		if not is_nan(_fall_from):
			var h := _fall_from - pl.global_position.y
			if h > 6.0 and not bool(pl.get("swimming")):
				hurt((h - 6.0) * 6.0, "fall")
		_fall_from = NAN
	else:
		_fall_from = NAN
	_save_t += delta
	if _save_t > 10.0:
		_save_t = 0.0
		_save()
		changed.emit(health, hunger)


func _save() -> void:
	GameData.write_save("vitals", {"health": snappedf(health, 0.1), "hunger": snappedf(hunger, 0.1)})
