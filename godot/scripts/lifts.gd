extends Node3D
## Lifts and stairs of buildings whose floors are part of the baked world (JOKACHI TOWER has its own
## script, tower.gd, because its floors stream). Each building: a box (who is inside), its floor heights,
## where the lift doors and the stair landing are. Stand there, press E, pick a floor.
## Numbers come from the web game (hotel.js / config.js HOTEL_B: x = 194 + v, z = -140 + u, floor k at 0.75 + 3.8 k).

const BUILDINGS := [
	{
		"name": "JOKACHI GRAND SAMFYA",
		"box": [194.0, 218.0, -140.0, -80.0],
		"floors": [0.75, 4.55, 8.35, 12.15],
		"labels": ["G", "1", "2", "3"],
		"names": ["Ground floor · Lobby", "Floor 1 · Rooms", "Floor 2 · Rooms", "Floor 3 · Suites"],
		"lift": [203.0, -118.4], "lift_yaw": -1.5708,
		"stairs": [202.0, -124.0], "stairs_yaw": -1.5708,
	},
]

var main: Node
var player: CharacterBody3D


func setup(m: Node, p: CharacterBody3D) -> void:
	main = m
	player = p


func _floor_of(b: Dictionary, y: float) -> int:
	var best := -1
	var bd := 1.6
	for k in b.floors.size():
		var d := absf(y - float(b.floors[k]))
		if d < bd:
			bd = d
			best = k
	return best


func best(p: Vector3) -> Dictionary:
	for b in BUILDINGS:
		if p.x < b.box[0] or p.x > b.box[1] or p.z < b.box[2] or p.z > b.box[3]:
			continue
		var k := _floor_of(b, p.y)
		if k < 0:
			continue
		var dl := Vector2(p.x, p.z).distance_to(Vector2(b.lift[0], b.lift[1]))
		var ds := Vector2(p.x, p.z).distance_to(Vector2(b.stairs[0], b.stairs[1]))
		if dl < 2.4 and dl <= ds:
			return {"d": dl, "text": "Call the lift", "action": _lift_panel.bind(b, k)}
		if ds < 2.2:
			return {"d": ds, "text": "Take the stairs", "action": _stairs_panel.bind(b, k)}
	return {}


func _lift_panel(b: Dictionary, k: int) -> void:
	var items := []
	for n in range(b.floors.size() - 1, -1, -1):
		items.append({"label": b.labels[n], "tip": b.names[n], "current": n == k, "action": _go.bind(b, n, "lift")})
	main.hud.open_panel(b.name + " · Lift", items, 4)


func _stairs_panel(b: Dictionary, k: int) -> void:
	var items := []
	if k < b.floors.size() - 1:
		items.append({"label": "Up", "tip": b.names[k + 1], "action": _go.bind(b, k + 1, "stairs")})
	if k > 0:
		items.append({"label": "Down", "tip": b.names[k - 1], "action": _go.bind(b, k - 1, "stairs")})
	main.hud.open_panel("Stairs · " + String(b.names[k]), items, 2)


func _go(b: Dictionary, n: int, via: String) -> void:
	main.hud.close_panel()
	var spot: Array = b.lift if via == "lift" else b.stairs
	var yaw: float = b.lift_yaw if via == "lift" else b.stairs_yaw
	main.hud.fade(func():
		player.teleport(Vector3(spot[0], float(b.floors[n]) + 0.3, spot[1]), yaw, true)
		main.hud.toast(("Ding · " if via == "lift" else "") + String(b.names[n]))
		if via == "lift" and main.sound:
			main.sound.ui("ding"), 0.9 if via == "lift" else 0.6)
