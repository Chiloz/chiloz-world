class_name QuestLog
extends RefCounted
## The quest log and the Explorer's Atlas (port of public/questengine.js, same rules and save shape).
##   active  accepted quests, each with a snapshot of its definition (so a generated favour needs no regeneration)
##   done    {questId: day}   favDay {npcId: day}   found {atlasId: day}   ranks   stats
## Step types: visit {id} · talk {n, job?, npc?, unique?, not?} · friends {n} · discover {n, kind?} · count {ev, n} · have {item|kind, n, consume}

signal changed(ev: String, data: Dictionary)

const FILE := "quests"
const MAX_ACTIVE := 6
const STEP_TYPES := ["visit", "talk", "friends", "discover", "count", "have"]
const EVENTS := ["fish", "coin", "swim", "dance", "sit", "wave", "buy", "sell", "gift", "use", "junk"]

var active: Array = []
var done := {}
var fav_day := {}
var found := {}
var ranks := 0
var stats := {"done": 0, "favours": 0}


func _init() -> void:
	load_slot()


static func clean_step(s) -> Dictionary:
	if typeof(s) != TYPE_DICTIONARY or not STEP_TYPES.has(s.get("t", "")):
		return {}
	var o := {"t": s.t, "n": GameData.clampi_safe(s.get("n", 1), 1, 99, 1), "text": String(s.get("text", "")).left(110)}
	match s.t:
		"visit":
			o.id = String(s.get("id", "")).left(40)
			o.n = 1
			if o.id == "":
				return {}
		"talk":
			for f in ["job", "npc", "not"]:
				if s.get(f, "") != "":
					o[f] = String(s[f]).left(40)
			if s.get("unique", 0):
				o.unique = 1
		"discover":
			if s.get("kind", "") in ["land", "cave"]:
				o.kind = s.kind
		"count":
			if not EVENTS.has(s.get("ev", "")):
				return {}
			o.ev = s.ev
		"have":
			if s.get("item", "") != "":
				o.item = String(s.item).left(30)
			elif s.get("kind", "") != "":
				o.kind = String(s.kind).left(12)
			else:
				return {}
			o.consume = 1 if s.get("consume", 0) else 0
	return o


static func clean_def(d) -> Dictionary:
	if typeof(d) != TYPE_DICTIONARY:
		return {}
	var id := String(d.get("id", "")).left(60)
	var title := String(d.get("title", "")).left(60)
	if id == "" or title == "":
		return {}
	var steps := []
	for s in (d.get("steps", []) as Array).slice(0, 6):
		var c := clean_step(s)
		if not c.is_empty():
			steps.append(c)
	if steps.is_empty():
		return {}
	var r: Dictionary = d.get("reward", {}) if typeof(d.get("reward")) == TYPE_DICTIONARY else {}
	var items := {}
	if typeof(r.get("items")) == TYPE_DICTIONARY:
		for k in r.items:
			if GameData.items.has(k) and items.size() < 6:
				items[k] = GameData.clampi_safe(r.items[k], 1, 20, 1)
	return {"id": id, "title": title, "giver": String(d.get("giver", "")).left(40), "giverName": String(d.get("giverName", "")).left(40),
		"kind": "favour" if d.get("kind", "") == "favour" else "story", "offer": String(d.get("offer", "")).left(260),
		"thanks": String(d.get("thanks", "")).left(220), "steps": steps,
		"reward": {"k": GameData.clampi_safe(r.get("k", 0), 0, 2000), "items": items, "rel": GameData.clampi_safe(r.get("rel", 0), 0, 8)}}


func load_slot() -> void:
	active = []
	done = {}
	fav_day = {}
	found = {}
	ranks = 0
	stats = {"done": 0, "favours": 0}
	var j = GameData.load_save(FILE)
	if typeof(j) != TYPE_DICTIONARY:
		return
	for a in (j.get("active", []) as Array).slice(0, MAX_ACTIVE):
		if typeof(a) != TYPE_DICTIONARY:
			continue
		var def := clean_def(a.get("def"))
		if def.is_empty() or rec(def.id) != null:
			continue
		var p := []
		for i in def.steps.size():
			var src: Array = a.get("p", []) if typeof(a.get("p")) == TYPE_ARRAY else []
			p.append(GameData.clampi_safe(src[i] if i < src.size() else 0, 0, int(def.steps[i].n)))
		var seen := {}
		if typeof(a.get("seen")) == TYPE_DICTIONARY:
			for k in a.seen:
				if typeof(a.seen[k]) == TYPE_ARRAY:
					seen[k] = (a.seen[k] as Array).slice(0, 40).map(func(x): return String(x).left(40))
		active.append({"def": def, "p": p, "seen": seen, "day": GameData.clampi_safe(a.get("day"), 0, 99999999), "tracked": 1 if a.get("tracked", 0) else 0})
	for pair in [["done", done], ["favDay", fav_day], ["found", found]]:
		var src = j.get(pair[0])
		if typeof(src) == TYPE_DICTIONARY:
			for id in src:
				if (pair[1] as Dictionary).size() < 400:
					pair[1][String(id).left(60)] = GameData.clampi_safe(src[id], 0, 99999999)
	ranks = GameData.clampi_safe(j.get("ranks"), 0, 20)
	if typeof(j.get("stats")) == TYPE_DICTIONARY:
		stats.done = GameData.clampi_safe(j.stats.get("done"), 0, 99999)
		stats.favours = GameData.clampi_safe(j.stats.get("favours"), 0, 99999)


func save() -> void:
	GameData.write_save(FILE, {"v": 1, "active": active, "done": done, "favDay": fav_day, "found": found, "ranks": ranks, "stats": stats})


func rec(id: String):
	for q in active:
		if q.def.id == id:
			return q
	return null


func step_done(q: Dictionary, i: int) -> bool:
	return int(q.p[i]) >= int(q.def.steps[i].n)


func ready(q: Dictionary) -> bool:
	for i in q.def.steps.size():
		if not step_done(q, i):
			return false
	return true


func first_open(q: Dictionary) -> int:
	for i in q.def.steps.size():
		if not step_done(q, i):
			return i
	return -1


func is_done(id: String) -> bool:
	return done.has(id)


func is_active(id: String) -> bool:
	return rec(id) != null


# ------------------------------------------------------------------ accepting
func can_accept(def: Dictionary) -> Dictionary:
	if def.is_empty():
		return {"ok": false, "reason": "No such quest."}
	if rec(def.id) != null:
		return {"ok": false, "reason": "You already have that one."}
	if def.kind == "story" and done.has(def.id):
		return {"ok": false, "reason": "You already finished that one."}
	if active.size() >= MAX_ACTIVE:
		return {"ok": false, "reason": "Your log is full (%d). Finish or drop one first." % MAX_ACTIVE}
	return {"ok": true}


func accept(raw: Dictionary) -> Dictionary:
	var def := clean_def(raw)
	var c := can_accept(def)
	if not c.ok:
		return c
	var any_tracked := false
	for x in active:
		any_tracked = any_tracked or x.tracked
	var q := {"def": def, "p": def.steps.map(func(_s): return 0), "seen": {}, "day": GameData.today(), "tracked": 0 if any_tracked else 1}
	active.append(q)
	save()
	changed.emit("accept", {"q": q})
	return {"ok": true, "q": q}


func abandon(id: String) -> bool:
	var q = rec(id)
	if q == null:
		return false
	active.erase(q)
	if q.tracked and active.size() > 0:
		active[0].tracked = 1
	save()
	changed.emit("abandon", {"q": q})
	return true


func track(id: String) -> bool:
	var q = rec(id)
	if q == null:
		return false
	for x in active:
		x.tracked = 1 if x == q else 0
	save()
	changed.emit("track", {"q": q})
	return true


func tracked():
	for q in active:
		if q.tracked:
			return q
	return active[0] if active.size() > 0 else null


# ------------------------------------------------------------------ events
func _set_p(q: Dictionary, i: int, v: int) -> bool:
	var before := int(q.p[i])
	q.p[i] = maxi(before, mini(int(q.def.steps[i].n), v))
	return q.p[i] != before


## type: visit | talk | friends | discover | count (+ data). Returns the quests whose steps moved.
func event(type: String, data := {}) -> Array:
	var moved := []
	for q in active:
		for i in q.def.steps.size():
			if step_done(q, i):
				continue
			var s: Dictionary = q.def.steps[i]
			var ch := false
			if s.t == "visit" and type == "visit" and data.get("id", "") == s.id:
				ch = _set_p(q, i, 1)
			elif s.t == "talk" and type == "talk":
				if (s.has("job") and data.get("job", "") != s.job) or (s.has("npc") and data.get("id", "") != s.npc) or (s.has("not") and data.get("id", "") == s.not):
					continue
				if s.get("unique", 0):
					var key := "s%d" % i
					if not q.seen.has(key):
						q.seen[key] = []
					if (q.seen[key] as Array).has(data.get("id", "")):
						continue
					q.seen[key].append(String(data.get("id", "")).left(40))
				ch = _set_p(q, i, int(q.p[i]) + 1)
			elif s.t == "friends" and type == "friends":
				ch = _set_p(q, i, int(data.get("count", 0)))
			elif s.t == "discover" and type == "discover":
				var n: int = int(data.counts.get(s.kind, 0)) if s.has("kind") else int(data.get("count", 0))
				ch = _set_p(q, i, n)
			elif s.t == "count" and type == "count" and data.get("ev", "") == s.ev:
				ch = _set_p(q, i, int(q.p[i]) + maxi(1, int(data.get("n", 1))))
			if ch:
				if not moved.has(q):
					moved.append(q)
				changed.emit("step", {"q": q, "i": i, "step": s, "done": step_done(q, i)})
	if moved.size() > 0:
		save()
		for q in moved:
			changed.emit("ready" if ready(q) else "progress", {"q": q})
	return moved


## "have" steps follow the bag: count_for(step) says how many the player carries
func sync_bag(count_for: Callable) -> bool:
	var ch := false
	for q in active:
		for i in q.def.steps.size():
			var s: Dictionary = q.def.steps[i]
			if s.t != "have":
				continue
			var have := clampi(int(count_for.call(s)), 0, int(s.n))
			if have != int(q.p[i]):
				var was_ready := ready(q)
				q.p[i] = have
				ch = true
				if not was_ready and ready(q):
					changed.emit("ready", {"q": q})
	if ch:
		save()
		changed.emit("bag", {})
	return ch


# ------------------------------------------------------------------ finishing
## inv: the Inventory. Nothing is taken when the reward cannot all be given.
func complete(id: String, inv: Inventory, count_for: Callable) -> Dictionary:
	var q = rec(id)
	if q == null:
		return {"ok": false, "reason": "You are not on that quest."}
	if not ready(q):
		return {"ok": false, "reason": "You are not finished yet."}
	var need := (q.def.steps as Array).filter(func(s): return s.t == "have" and s.get("consume", 0))
	for s in need:
		if int(count_for.call(s)) < int(s.n):
			return {"ok": false, "reason": "You no longer have what they asked for."}
	var freed := {}
	for s in need:
		if s.has("item"):
			freed[s.item] = int(freed.get(s.item, 0)) + int(s.n)
	var items: Dictionary = q.def.reward.items
	for it in items:
		if inv.room(it, int(items[it])) < int(items[it]) and int(freed.get(it, 0)) < int(items[it]):
			return {"ok": false, "reason": "Your bag is too full to carry the reward. Make some room first."}
	for s in need:
		_take(inv, s)
	if int(q.def.reward.k) > 0:
		inv.add_money(int(q.def.reward.k), "quest:" + String(q.def.id))
	var given := {}
	for it in items:
		var n := inv.add(it, int(items[it]))
		if n > 0:
			given[it] = n
	active.erase(q)
	var any := false
	for x in active:
		any = any or x.tracked
	if not any and active.size() > 0:
		active[0].tracked = 1
	done[q.def.id] = GameData.today()
	stats.done += 1
	if q.def.kind == "favour":
		stats.favours += 1
		if q.def.giver != "":
			fav_day[q.def.giver] = GameData.today()
	save()
	changed.emit("complete", {"q": q})
	return {"ok": true, "reward": {"k": int(q.def.reward.k), "items": given, "rel": int(q.def.reward.rel)}, "q": q}


func _take(inv: Inventory, s: Dictionary) -> void:
	if s.has("item"):
		inv.remove(s.item, int(s.n))
		return
	var left := int(s.n)
	for e in inv.list():
		if left > 0 and String(e.item.get("kind", "")) == s.kind:
			var t := mini(left, int(e.n))
			inv.remove(e.id, t)
			left -= t


# ------------------------------------------------------------------ the Atlas
func discover(id: String) -> bool:
	id = id.left(60)
	if id == "" or found.has(id):
		return false
	found[id] = GameData.today()
	save()
	return true


func has_found(id: String) -> bool:
	return found.has(id)


func counts() -> Dictionary:
	var land := 0
	var cave := 0
	for id in found:
		if String(id).begins_with("bonus:"):
			continue
		if String(id).begins_with("cave:"):
			cave += 1
		else:
			land += 1
	return {"land": land, "cave": cave}


func favour_done_today(npc_id: String) -> bool:
	return int(fav_day.get(npc_id, 0)) == GameData.today()


func done_count_for(npc_id: String) -> int:
	var n := 0
	for id in done:
		if String(id).begins_with("fav:" + npc_id + ":"):
			n += 1
	return n


func set_rank(n: int) -> void:
	ranks = clampi(n, 0, 20)
	save()
