extends Control
## Everything G4 puts on screen (talk.js sheet, shops.js panels, questworld.js tabs and tracker), built in code like hud.gd:
##   top bar      wallet "K 120" (opens the bag) and Journal (Bag / Quests / Atlas)
##   tracker      the tracked quest, its next step, direction and distance (tap: open Quests)
##   talk sheet   a resident's name, hearts, the last lines, and the choices (Ask… Chat… Favour… Shop… Bye!)
##   sheet        a shop (buy / sell) or the journal (Bag: eat, drink, drop · Quests: track, drop · Atlas)
##   discovery    a card when the Atlas gets a new place
## Keys: Tab bag · Q (or J) quests · Esc closes. Everything is also a button, so phones need no keys.

const GOLD := Color(0.98, 0.78, 0.25)
const INK := Color(0.04, 0.07, 0.14, 0.94)
const ROW := Color(1, 1, 1, 0.06)
const GREEN := Color(0.42, 0.88, 0.54)
const KIND := {"meal": "Meal", "drink": "Drink", "snack": "Snack", "gift": "Gift", "fish": "Fish", "junk": "Junk"}

var game: Node
var hud: CanvasLayer
var touch := false
var wallet_b: Button
var journal_b: Button
var trk: Button
var _trk_t := 0.0
# talk
var talk: PanelContainer
var talk_name: Label
var talk_sub: Label
var talk_log: VBoxContainer
var talk_scroll: ScrollContainer
var talk_stat: Label
var talk_chips: HFlowContainer
var talk_view := "top"
# sheet
var sheet: PanelContainer
var sheet_title: Label
var sheet_sub: Label
var sheet_tabs: HBoxContainer
var sheet_body: VBoxContainer
var sheet_scroll: ScrollContainer
var mode := {}
# discovery card
var card: PanelContainer
var card_t: Label
var card_l: Label
var _card_time := 0.0


func setup(g: Node, h: CanvasLayer) -> void:
	game = g
	hud = h
	touch = DisplayServer.is_touchscreen_available()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	# top bar: wallet + journal
	wallet_b = _pill("K0", GOLD)
	wallet_b.tooltip_text = "Your bag (Tab)"
	wallet_b.pressed.connect(func(): toggle_journal("bag"))
	hud.top.add_child(wallet_b)
	journal_b = _pill("Journal", Color.WHITE)
	journal_b.tooltip_text = "Quests and Atlas (Q)"
	journal_b.pressed.connect(func(): toggle_journal("quests"))
	hud.top.add_child(journal_b)
	# tracker (top left, under the bar: never over the joystick half of a phone screen's bottom)
	trk = Button.new()
	trk.focus_mode = Control.FOCUS_NONE
	trk.alignment = HORIZONTAL_ALIGNMENT_LEFT
	trk.position = Vector2(14, 52)
	trk.custom_minimum_size = Vector2(250, 0)
	trk.add_theme_font_size_override("font_size", 13)
	trk.add_theme_stylebox_override("normal", hud._box(Color(0.04, 0.07, 0.14, 0.78), 12))
	trk.add_theme_stylebox_override("hover", hud._box(Color(0.12, 0.2, 0.38, 0.9), 12))
	trk.pressed.connect(func(): open_journal("quests"))
	trk.visible = false
	add_child(trk)
	_build_talk()
	_build_sheet()
	_build_card()
	hud.modals.append(talk)
	hud.modals.append(sheet)
	refresh()


# ================================================================== little builders
func _pill(t: String, col: Color) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.add_theme_color_override("font_color", col)
	b.add_theme_color_override("font_hover_color", col)
	b.add_theme_font_size_override("font_size", 15)
	b.add_theme_stylebox_override("normal", hud._box(Color(0.04, 0.07, 0.14, 0.78)))
	b.add_theme_stylebox_override("hover", hud._box(Color(0.12, 0.2, 0.38, 0.9)))
	b.add_theme_stylebox_override("pressed", hud._box(Color(0.35, 0.27, 0.06, 0.95)))
	return b


func _btn(t: String, fn: Callable, primary := true, disabled := false) -> Button:
	var b := Button.new()
	b.text = t
	b.focus_mode = Control.FOCUS_NONE
	b.disabled = disabled
	b.custom_minimum_size = Vector2(64, 44 if touch else 34)
	b.add_theme_font_size_override("font_size", 14)
	var dark := Color(0.1, 0.07, 0.02)
	b.add_theme_color_override("font_color", dark if primary else Color.WHITE)
	b.add_theme_color_override("font_hover_color", dark if primary else Color.WHITE)
	b.add_theme_color_override("font_disabled_color", Color(0.3, 0.25, 0.2) if primary else Color(1, 1, 1, 0.4))
	b.add_theme_stylebox_override("normal", hud._box(Color(1.0, 0.7, 0.36, 0.95) if primary else Color(1, 1, 1, 0.1), 16))
	b.add_theme_stylebox_override("hover", hud._box(Color(1.0, 0.8, 0.5, 1.0) if primary else Color(1, 1, 1, 0.18), 16))
	b.add_theme_stylebox_override("pressed", hud._box(Color(0.9, 0.6, 0.3, 1.0) if primary else Color(1, 1, 1, 0.25), 16))
	b.add_theme_stylebox_override("disabled", hud._box(Color(1.0, 0.7, 0.36, 0.35) if primary else Color(1, 1, 1, 0.05), 16))
	if fn.is_valid():
		b.pressed.connect(fn)
	return b


func _label(t: String, size := 14, col := Color.WHITE, wrap := false) -> Label:
	var l := Label.new()
	l.text = t
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


func _panel(w: float) -> PanelContainer:
	var p := PanelContainer.new()
	var sb: StyleBoxFlat = hud._box(INK, 16)
	sb.content_margin_left = 16
	sb.content_margin_right = 16
	sb.content_margin_top = 12
	sb.content_margin_bottom = 14
	sb.border_color = Color(1, 1, 1, 0.12)
	sb.set_border_width_all(1)
	p.add_theme_stylebox_override("panel", sb)
	p.custom_minimum_size = Vector2(w, 0)
	p.visible = false
	return p


func _close_x(fn: Callable) -> Button:
	var x := Button.new()
	x.text = "✕"
	x.flat = true
	x.focus_mode = Control.FOCUS_NONE
	x.custom_minimum_size = Vector2(44, 40)
	x.add_theme_font_size_override("font_size", 18)
	x.pressed.connect(fn)
	return x


## one row of a list: icon, name + small line, buttons
func _row(icon: String, title: String, sub: String, buttons: Array, dim := false) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", hud._box(ROW, 10))
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 10)
	p.add_child(h)
	var ic := _label(icon, 22)
	ic.custom_minimum_size = Vector2(32, 0)
	ic.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	h.add_child(ic)
	var v := VBoxContainer.new()
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_theme_constant_override("separation", 0)
	v.add_child(_label(title, 14, Color(1, 1, 1, 0.5) if dim else Color.WHITE, true))
	if sub != "":
		v.add_child(_label(sub, 12, Color(1, 1, 1, 0.38 if dim else 0.62), true))
	h.add_child(v)
	for b in buttons:
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(b)
	return p


# ================================================================== the conversation sheet (talk.js + dialogue.js chips)
func _build_talk() -> void:
	talk = _panel(640)
	talk.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	talk.grow_horizontal = Control.GROW_DIRECTION_BOTH
	talk.grow_vertical = Control.GROW_DIRECTION_BEGIN
	talk.offset_left = -320
	talk.offset_right = 320
	talk.offset_top = -16
	talk.offset_bottom = -16
	add_child(talk)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	talk.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var hv := VBoxContainer.new()
	hv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hv.add_theme_constant_override("separation", 0)
	head.add_child(hv)
	talk_name = _label("", 19, GOLD)
	hv.add_child(talk_name)
	talk_sub = _label("", 12, Color(1, 1, 1, 0.7))
	hv.add_child(talk_sub)
	head.add_child(_close_x(close_talk))
	talk_scroll = ScrollContainer.new()
	talk_scroll.custom_minimum_size = Vector2(0, 150)
	talk_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(talk_scroll)
	talk_log = VBoxContainer.new()
	talk_log.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	talk_log.add_theme_constant_override("separation", 4)
	talk_scroll.add_child(talk_log)
	talk_stat = _label("", 12, Color(1.0, 0.75, 0.85), true)
	talk_stat.visible = false
	v.add_child(talk_stat)
	talk_chips = HFlowContainer.new()
	talk_chips.add_theme_constant_override("h_separation", 6)
	talk_chips.add_theme_constant_override("v_separation", 6)
	v.add_child(talk_chips)


func open_talk(person: Dictionary, opening: String) -> void:
	close_sheet()
	for c in talk_log.get_children():
		c.queue_free()
	talk_stat.visible = false
	talk.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	talk_head()
	_npc_line(String(person.npc.name), opening)
	game.residents.speak(person, opening)
	(person.char as ChilozCharacter).wave(1.2)
	show_view("top")


func talk_head() -> void:
	if game.cur.is_empty():
		return
	var npc: Dictionary = game.cur.npc
	var l: Dictionary = game.rel.level(npc.id)
	talk_name.text = String(npc.name) + ((" · " + String(npc.job)) if npc.job != "" else "")
	var who := ("Rabbit" if npc.species == "bunny" else "Penguin") + (" · she" if npc.sex == "f" else " · he")
	talk_sub.text = who + ((" · " + String(l.hearts) + " " + String(l.name)) if String(l.hearts) != "" else " · New face")


func _npc_line(who: String, text: String) -> void:
	var l := _label("", 14, Color.WHITE, true)
	l.text = who + ": " + text
	talk_log.add_child(l)
	_scroll_down()


func talk_line(player_text: String, say: String, _mood: String) -> void:
	var me := _label("You: " + player_text, 13, Color(0.7, 0.85, 1.0), true)
	talk_log.add_child(me)
	_npc_line(String(game.cur.npc.name), say)
	while talk_log.get_child_count() > 14:
		talk_log.get_child(0).free()
	if talk_view == "where":
		show_view("ask")
	else:
		show_view(talk_view)


func _scroll_down() -> void:
	await get_tree().process_frame
	talk_scroll.scroll_vertical = int(talk_scroll.get_v_scroll_bar().max_value)


func talk_status(t: String) -> void:
	talk_stat.text = t
	talk_stat.visible = t != ""


func show_view(view: String) -> void:
	talk_view = view
	for c in talk_chips.get_children():
		c.queue_free()
	if game.cur.is_empty():
		return
	var c: Dictionary = game.ctx_for(game.cur.person)
	if view == "top":
		talk_chips.add_child(_btn("Ask…", show_view.bind("ask")))
		talk_chips.add_child(_btn("Chat…", show_view.bind("chat")))
		if game.topics_for("favour", c).size() > 0:
			talk_chips.add_child(_btn("Favour…", show_view.bind("favour")))
		if game.topics_for("shop", c).size() > 0:
			talk_chips.add_child(_btn("Shop…", show_view.bind("shop")))
		talk_chips.add_child(_btn("Bye!", _bye, false))
		return
	talk_chips.add_child(_btn("‹ Back", show_view.bind("ask" if view == "where" else "top"), false))
	if view == "where":
		for p in GameData.D.places:
			var place: Dictionary = p
			talk_chips.add_child(_btn(String(p.name).trim_prefix("the "), _where.bind(place), false))
		return
	for t in game.topics_for(view, c):
		var locked: bool = game.topic_min(t, c) > int(c.level.id)
		var b := _btn(("🔒 " if locked else "") + String(t.label), game.run_topic.bind(t), not locked)
		if locked:
			b.tooltip_text = String(t.get("hint", "Not yet"))
		talk_chips.add_child(b)


func _where(place: Dictionary) -> void:
	var p: Vector3 = game.player.global_position
	game.say("Where is %s?" % place.name, {"say": GameData.directions(place, p.x, p.z), "mood": "happy"}, {})


func _bye() -> void:
	for t in game.topics:
		if t.id == "stay":
			game.run_topic(t)


func close_talk() -> void:
	if talk.visible:
		talk.visible = false
		game.close_talk()


# ================================================================== the sheet: shops and the journal
func _build_sheet() -> void:
	sheet = _panel(500)
	sheet.set_anchors_preset(Control.PRESET_CENTER)
	sheet.grow_horizontal = Control.GROW_DIRECTION_BOTH
	sheet.grow_vertical = Control.GROW_DIRECTION_BOTH
	sheet.offset_left = 0
	sheet.offset_right = 0
	sheet.offset_top = 0
	sheet.offset_bottom = 0
	add_child(sheet)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	sheet.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	sheet_title = _label("", 20, GOLD)
	sheet_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(sheet_title)
	head.add_child(_close_x(close_sheet))
	sheet_tabs = HBoxContainer.new()
	sheet_tabs.add_theme_constant_override("separation", 6)
	v.add_child(sheet_tabs)
	sheet_sub = _label("", 12, Color(1, 1, 1, 0.72), true)
	v.add_child(sheet_sub)
	sheet_scroll = ScrollContainer.new()
	sheet_scroll.custom_minimum_size = Vector2(0, 380)
	sheet_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sheet_scroll)
	sheet_body = VBoxContainer.new()
	sheet_body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sheet_body.add_theme_constant_override("separation", 6)
	sheet_scroll.add_child(sheet_body)


func _clear_sheet(title: String, sub: String) -> void:
	sheet_title.text = title
	sheet_sub.text = sub
	for c in sheet_body.get_children():
		c.queue_free()
	for c in sheet_tabs.get_children():
		c.queue_free()


func close_sheet() -> void:
	sheet.visible = false
	mode = {}


func open_shop(shop_id: String, title: String, eat := false) -> void:
	var shop: Dictionary = GameData.shops.get(shop_id, {})
	if shop.is_empty():
		return
	close_talk()
	mode = {"type": "shop", "shop": shop, "title": title, "eat": eat}
	_paint()
	sheet.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


## a shop that is not in gameplay.json (the mall's): {name, stock}
func open_shop_def(shop: Dictionary, title: String, eat := false) -> void:
	close_talk()
	mode = {"type": "shop", "shop": shop, "title": title, "eat": eat}
	_paint()
	sheet.visible = true
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func open_journal(tab := "quests") -> void:
	close_talk()
	mode = {"type": "journal", "tab": tab}
	_paint()
	sheet.visible = true
	sheet_scroll.scroll_vertical = 0
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func toggle_journal(tab: String) -> void:
	if sheet.visible and mode.get("type", "") == "journal" and mode.tab == tab:
		close_sheet()
	else:
		open_journal(tab)


func _paint() -> void:
	if mode.is_empty():
		return
	var inv: Inventory = game.inv
	if mode.type == "shop":
		_paint_shop(inv)
		return
	_clear_sheet("Kopala Journal", "")
	for t in [["bag", "Bag"], ["quests", "Quests"], ["atlas", "Atlas"]]:
		var tab: String = t[0]
		var b := _btn(t[1] + _badge(tab), _tab.bind(tab), mode.tab == tab)
		sheet_tabs.add_child(b)
	match mode.tab:
		"bag":
			_paint_bag(inv)
		"quests":
			_paint_quests()
		"atlas":
			_paint_atlas()


func _badge(tab: String) -> String:
	match tab:
		"bag":
			return "  K%d" % game.inv.balance()
		"quests":
			return ("  %d" % game.quests.active.size()) if game.quests.active.size() > 0 else ""
		"atlas":
			var n: Dictionary = game.quests.counts()
			return "  %d/%d" % [n.land + n.cave, game.atlas_total()]
	return ""


func _paint_shop(inv: Inventory) -> void:
	var shop: Dictionary = mode.shop
	_clear_sheet(String(mode.title), "K%d in your pocket · bag %d/%d%s" % [inv.balance(), inv.kinds(), int(GameData.D.bag_slots), " · enjoy it right here" if mode.eat else ""])
	for id in shop.get("stock", []):
		var it := GameData.item(id)
		if it.is_empty():
			continue
		var item_id: String = id
		var sub: String = ("Gift · +%d with a resident" % int(it.gift)) if int(it.get("gift", 0)) > 0 else KIND.get(it.kind, "")
		sheet_body.add_child(_row(it.icon, it.name, sub, [_btn("K%d" % int(it.buy), _buy.bind(item_id), true, not inv.can(int(it.buy)))]))
	var sellable := inv.list().filter(func(e): return Inventory.shop_buys(shop, e.id))
	if sellable.size() > 0:
		sheet_body.add_child(_label("SELL", 12, Color(1, 1, 1, 0.6)))
		for e in sellable:
			var sid: String = e.id
			var n: int = int(e.n)
			var bs := [_btn("Sell 1", _sell.bind(sid, 1), false)]
			if n > 1:
				bs.append(_btn("Sell all", _sell.bind(sid, n), false))
			sheet_body.add_child(_row(e.item.icon, "%s  ×%d" % [e.item.name, n], "K%d each" % Inventory.sell_price(sid), bs))
	elif shop.has("buys"):
		sheet_body.add_child(_label("They buy fish, mangoes and corn. Go fishing!", 12, Color(1, 1, 1, 0.6), true))


func _buy(id: String) -> void:
	var r: Dictionary = game.inv.buy(mode.shop, id, 1)
	if not r.ok:
		hud.toast(r.reason, 2.8)
		_paint()
		return
	if mode.eat and GameData.item(id).has("use"):
		close_sheet()
		game.use_item(id)
		return
	hud.toast("Bought %s for K%d. It is in your bag." % [GameData.item(id).name, int(r.cost)], 2.8)
	_paint()


func _sell(id: String, n: int) -> void:
	var r: Dictionary = game.inv.sell(mode.shop, id, n, float(mode.shop.get("bonus", 1.0)))
	if not r.ok:
		hud.toast(r.reason, 2.8)
	else:
		hud.toast("Sold %s%s for K%d." % [("%d × " % int(r.n)) if int(r.n) > 1 else "", GameData.item(id).name, int(r.gain)], 2.8)
	_paint()


func _paint_bag(inv: Inventory) -> void:
	sheet_sub.text = "K%d · %d of %d slots used. Eat and drink here; gifts go to residents (Talk → Chat… → Give a gift)." % [inv.balance(), inv.kinds(), int(GameData.D.bag_slots)]
	var list := inv.list()
	if list.is_empty():
		sheet_body.add_child(_label("Empty. Pick up gold coins, go fishing (face the lake or the sea and press E), or buy something at a shop.", 13, Color(1, 1, 1, 0.6), true))
	for e in list:
		var it: Dictionary = e.item
		var id: String = e.id
		var sub: String = KIND.get(it.kind, "") + ((" · gift +%d" % int(it.gift)) if int(it.get("gift", 0)) > 0 else "") + ((" · sells for K%d" % int(it.sell)) if int(it.get("sell", 0)) > 0 else "")
		var bs := []
		if it.has("use"):
			bs.append(_btn("Drink" if it.use.pose == "drink" else "Eat", _use.bind(id)))
		bs.append(_btn("Drop", game.inv.remove.bind(id, 1), false))
		sheet_body.add_child(_row(it.icon, String(it.name) + (("  ×%d" % int(e.n)) if int(e.n) > 1 else ""), sub, bs))
	sheet_body.add_child(_label("Earned K%d · spent K%d" % [int(inv.stats.earned), int(inv.stats.spent)], 12, Color(1, 1, 1, 0.55)))


func _use(id: String) -> void:
	if game.use_item(id):
		close_sheet()


func _tab(tab: String) -> void:
	mode.tab = tab
	_paint()


func _paint_quests() -> void:
	var q_log: QuestLog = game.quests
	game.sync_bag()
	var n := q_log.counts()
	var rk: Dictionary = GameData.D.ranks[q_log.ranks]
	sheet_sub.text = "Explorer rank: %s · %d/%d places found · %d quests done · %d/%d active" % [rk.name, n.land + n.cave, game.atlas_total(), int(q_log.stats.done), q_log.active.size(), QuestLog.MAX_ACTIVE]
	if q_log.active.is_empty():
		sheet_body.add_child(_label("No quests yet. Talk to a resident, choose Favour… and ask \"Anything I can help with?\". The hotel staff have longer stories once you know them better.", 13, Color(1, 1, 1, 0.7), true))
	for q in q_log.active:
		var ready := q_log.ready(q)
		var p := PanelContainer.new()
		var sb: StyleBoxFlat = hud._box(Color(0.42, 0.88, 0.54, 0.1) if ready else ROW, 12)
		sb.border_color = GREEN if ready else (GOLD if q.tracked else Color(0, 0, 0, 0))
		sb.set_border_width_all(1)
		p.add_theme_stylebox_override("panel", sb)
		var v := VBoxContainer.new()
		v.add_theme_constant_override("separation", 2)
		p.add_child(v)
		v.add_child(_label(String(q.def.title), 15, Color.WHITE))
		v.add_child(_label("from " + String(game.giver_text(q.def)), 12, Color(1, 1, 1, 0.6)))
		for i in q.def.steps.size():
			var ok := q_log.step_done(q, i)
			v.add_child(_label(("✓ " if ok else "• ") + game.step_line(q, i), 13, Color(1, 1, 1, 0.5 if ok else 0.95), true))
		if ready:
			v.add_child(_label("✔ Return to %s and choose Favour… → Anything I can help with?" % game.giver_text(q.def), 12, GREEN, true))
		v.add_child(_label("Reward: " + GameData.reward_text(q.def.reward), 12, Color(1.0, 0.91, 0.68), true))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		var qid: String = q.def.id
		row.add_child(_btn("Tracking" if q.tracked else "Track", _track.bind(qid), not q.tracked))
		var drop := Button.new()
		drop = _btn("Drop", Callable(), false)
		drop.pressed.connect(_drop.bind(drop, qid))
		row.add_child(drop)
		v.add_child(row)
		sheet_body.add_child(p)


func _track(qid: String) -> void:
	game.quests.track(qid)
	_paint()


func _drop(b: Button, qid: String) -> void:
	if b.text == "Really drop?":
		game.quests.abandon(qid)
		_paint()
	else:
		b.text = "Really drop?"


func _paint_atlas() -> void:
	var q_log: QuestLog = game.quests
	var n := q_log.counts()
	var total: int = n.land + n.cave
	var rk: int = game.rank_for(total)
	var ranks: Array = GameData.D.ranks
	sheet_sub.text = "Explorer rank: %s · %d/%d%s" % [ranks[rk].name, total, game.atlas_total(), (" · next rank \"%s\" at %d" % [ranks[rk + 1].name, int(ranks[rk + 1].at)]) if rk + 1 < ranks.size() else " · every rank earned"]
	var bar := ProgressBar.new()
	bar.max_value = game.atlas_total()
	bar.value = total
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(0, 8)
	var fill: StyleBoxFlat = hud._box(GOLD, 4)
	bar.add_theme_stylebox_override("fill", fill)
	bar.add_theme_stylebox_override("background", hud._box(Color(1, 1, 1, 0.15), 4))
	sheet_body.add_child(bar)
	var region := ""
	for l in GameData.D.landmarks:
		if l.region != region:
			region = l.region
			sheet_body.add_child(_label(region, 13, Color(1, 1, 1, 0.8)))
		var f := q_log.has_found(l.id)
		sheet_body.add_child(_row("✓" if f else "?", String(l.name) if f else "???", String(l.lore) if f else "Not found yet. Ask residents: \"Anything worth seeing?\"", [] if f else [_label("K%d" % int(l.k), 13, GOLD)], not f))
	sheet_body.add_child(_label("The caves (%d/%d)" % [n.cave, GameData.D.cave_rooms.size()], 13, Color(1, 1, 1, 0.8)))
	sheet_body.add_child(_label("The cave rooms come to the app with the caves themselves. Explore the mountain in the meantime.", 12, Color(1, 1, 1, 0.5), true))


# ================================================================== discovery card, tracker, wallet
func _build_card() -> void:
	card = _panel(460)
	card.set_anchors_preset(Control.PRESET_CENTER_TOP)
	card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	card.offset_left = 0
	card.offset_right = 0
	card.offset_top = 104
	card.offset_bottom = 104
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(card)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 2)
	card.add_child(v)
	card_t = _label("", 16, GOLD, true)
	card_t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(card_t)
	card_l = _label("", 13, Color(1, 1, 1, 0.85), true)
	card_l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(card_l)


func discovered(label: String, k: int, got: Array, lore: String, total: int, all: int) -> void:
	card_t.text = "Discovered: %s   +K%d%s   (%d/%d)" % [label, k, (" + " + ", ".join(got)) if got.size() else "", total, all]
	card_l.text = lore
	card.visible = true
	card.modulate.a = 1.0
	_card_time = 6.0
	refresh()


func refresh() -> void:
	if game == null or game.inv == null:
		return
	wallet_b.text = "K%d" % game.inv.balance()
	var na: int = game.quests.active.size()
	journal_b.text = "Journal" + (("  %d" % na) if na > 0 else "")
	if sheet.visible:
		_paint()
	if talk.visible:
		talk_head()
	_trk_t = 0.0


func _process(dt: float) -> void:
	if game == null or game.inv == null:
		return
	if _card_time > 0.0:
		_card_time -= dt
		if _card_time < 0.6:
			card.modulate.a = maxf(0.0, _card_time / 0.6)
		if _card_time <= 0.0:
			card.visible = false
	_trk_t -= dt
	if _trk_t <= 0.0:
		_trk_t = 0.5
		_paint_tracker()
	if game.cur.is_empty() and talk.visible:
		talk.visible = false
	elif talk.visible and (game.cur.person.node as Node3D).global_position.distance_to(game.player.global_position) > 6.0:
		close_talk()                 # walked away (interact.js moveCancel)


func _paint_tracker() -> void:
	var q = game.quests.tracked()
	if q == null:
		trk.visible = false
		return
	var ready: bool = game.quests.ready(q)
	var i: int = game.quests.first_open(q)
	var line: String = ("Return to " + game.giver_text(q.def)) if ready else (game.step_line(q, i) if i >= 0 else "")
	var t = game.target_of(q)
	var p: Vector3 = game.player.global_position
	if t != null:
		line += "  ·  " + GameData.where(p.x, p.z, t.x, t.z)
	trk.text = ("✔ " if ready else "📜 ") + String(q.def.title) + "\n" + line
	trk.add_theme_color_override("font_color", GREEN if ready else Color.WHITE)
	trk.visible = not (sheet.visible or talk.visible)


func _unhandled_input(event: InputEvent) -> void:
	if get_viewport().gui_get_focus_owner() is LineEdit:
		return
	if event.is_action_pressed("bag"):
		toggle_journal("bag")
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("journal"):
		toggle_journal("quests")
		get_viewport().set_input_as_handled()
	elif event.is_action_pressed("ui_cancel") and (sheet.visible or talk.visible):
		if sheet.visible:
			close_sheet()
		else:
			close_talk()
		get_viewport().set_input_as_handled()
