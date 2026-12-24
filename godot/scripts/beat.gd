extends RefCounted
## 2026-12-24 (speed): work that only has to be right once per PICTURE, not once per physics step. The physics runs 60 steps a second
## whatever happens; at 6 pictures a second that is 8 steps in a row before anything is drawn, and all of Kopala's people, cars and
## shops used to think 8 times in between. due() gives the time since the last picture on the first step of each picture, 0 on the others.
## At 60 pictures a second every step is due, so nothing changes on a fast machine.
##
##   const Beat := preload("res://scripts/beat.gd")
##   var _beat := Beat.new()
##   func _physics_process(dt):  dt = _beat.due(dt);  if dt <= 0.0: return

var _frame := -1
var _owed := 0.0


func due(dt: float) -> float:
	_owed += dt
	var f := Engine.get_process_frames()
	if f == _frame:
		return 0.0
	_frame = f
	var d := _owed
	_owed = 0.0
	return d
