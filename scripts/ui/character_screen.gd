extends Control
## Tab screen: character sheet with skills, arsenal and inventory, mission
## log and the tactical map.

const T = preload("res://scripts/ui/ui_theme.gd")
const Data = preload("res://scripts/game/data.gd")
const MapView = preload("res://scripts/ui/map_view.gd")

signal closed

var world: Node
var director: Node
var _tabs: TabContainer
var _char: VBoxContainer
var _arms: VBoxContainer
var _quest_list: VBoxContainer
var _quest_detail: RichTextLabel
var _map: Control
var _sel_quest := ""


func setup(w: Node, d: Node) -> void:
	world = w
	director = d
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = T.get_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(T.dim_backdrop(0.62))
	var p := T.panel(Vector2(1240, 760))
	add_child(T.center(p))
	var v := T.vbox(8)
	p.add_child(v)
	var hdr := T.hbox(12)
	v.add_child(hdr)
	hdr.add_child(T.title("PASUKAN GARUDA", 26))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(sp)
	hdr.add_child(T.button(GS.key_hint("Tutup (Tab)", "Tutup"), close, 170, 16))
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_tabs)
	# character
	var sc1 := ScrollContainer.new()
	sc1.name = "Karakter"
	sc1.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_char = T.vbox(10)
	_char.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc1.add_child(_char)
	_tabs.add_child(sc1)
	# arsenal
	var sc2 := ScrollContainer.new()
	sc2.name = "Perlengkapan"
	sc2.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_arms = T.vbox(8)
	_arms.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc2.add_child(_arms)
	_tabs.add_child(sc2)
	# missions
	var qh := T.hbox(14)
	qh.name = "Misi"
	_tabs.add_child(qh)
	var ql := ScrollContainer.new()
	ql.custom_minimum_size = Vector2(380, 0)
	ql.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	qh.add_child(ql)
	_quest_list = T.vbox(6)
	_quest_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	ql.add_child(_quest_list)
	var dp := PanelContainer.new()
	dp.add_theme_stylebox_override("panel", T.box(Color(1, 1, 1, 0.03), Color(1, 1, 1, 0.06), 1, 3, 16))
	dp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	qh.add_child(dp)
	_quest_detail = RichTextLabel.new()
	_quest_detail.bbcode_enabled = true
	_quest_detail.add_theme_font_size_override("normal_font_size", 18)
	_quest_detail.add_theme_font_size_override("bold_font_size", 18)
	dp.add_child(_quest_detail)
	# map
	var mp := T.hbox(16)
	mp.name = "Peta"
	_tabs.add_child(mp)
	_map = MapView.new()
	_map.custom_minimum_size = Vector2(620, 620)
	_map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	mp.add_child(_map)
	_map.setup(world, director, true)
	var legend := T.vbox(8)
	legend.custom_minimum_size = Vector2(300, 0)
	mp.add_child(legend)
	legend.add_child(T.title("LEMBAH SENTOSA", 20))
	for item in [["◆", T.GOLD, "Sasaran misi"], ["▲", Color(1, 1, 1), "Posisimu"], ["●", Color(0.35, 0.9, 0.4), "Regu dan pasukan Garuda"],
			["●", Color(0.95, 0.22, 0.18), "Musuh yang terlihat"], ["■", Color(0.95, 0.22, 0.18), "Tank Raksasa"],
			["◯", Color(0.4, 0.85, 0.4), "Wilayah Garuda"], ["◯", Color(0.95, 0.3, 0.25), "Wilayah Legiun"]]:
		var h := T.hbox(8)
		var g := T.label(String(item[0]), 20, item[1], T.bold_font())
		g.custom_minimum_size = Vector2(24, 0)
		h.add_child(g)
		h.add_child(T.label(String(item[2]), 17, T.TEXT))
		legend.add_child(h)
	legend.add_child(T.sep_line())
	var info := T.label("Sungai bisa diseberangi lewat dua jembatan atau dengan mengarungi bagian yang dangkal (gerakan melambat).", 15, T.TEXT_DIM)
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(300, 0)
	legend.add_child(info)
	GS.stats_changed.connect(_refresh)
	GS.inventory_changed.connect(_refresh)
	GS.quests_changed.connect(_refresh)


func open(tab: int = 0) -> void:
	visible = true
	_tabs.current_tab = tab
	_refresh()


func _refresh() -> void:
	if not visible:
		return
	_fill_char()
	_fill_arms()
	_fill_quests()


func _stat_row(parent: Node, k: String, val: String) -> void:
	var h := T.hbox(8)
	var a := T.label(k, 17, T.TEXT_DIM)
	a.custom_minimum_size = Vector2(240, 0)
	h.add_child(a)
	h.add_child(T.label(val, 17, T.TEXT, T.bold_font()))
	parent.add_child(h)


func _fill_char() -> void:
	for c in _char.get_children():
		c.queue_free()
	var top := T.hbox(30)
	_char.add_child(top)
	var left := T.vbox(6)
	left.custom_minimum_size = Vector2(520, 0)
	top.add_child(left)
	left.add_child(T.title("PRAJURIT  —  LEVEL %d" % GS.level, 22))
	var xb := T.bar(Color(0.55, 0.75, 1.0), 12)
	xb.max_value = GS.xp_to_next()
	xb.value = GS.xp
	left.add_child(xb)
	left.add_child(T.label("Pengalaman: %d / %d XP" % [GS.xp, GS.xp_to_next()], 15, T.TEXT_DIM))
	left.add_child(T.sep_line())
	_stat_row(left, "Nyawa maksimum", "%d" % int(GS.max_health()))
	_stat_row(left, "Pelindung tubuh", "%d / 100" % int(GS.armor))
	_stat_row(left, "Stamina", "%d" % int(GS.stamina_max()))
	_stat_row(left, "Pengali damage", "x%.2f" % GS.damage_mult())
	_stat_row(left, "Kecepatan isi ulang", "+%d%%" % int(round((1.0 / GS.reload_mult() - 1.0) * 100.0)))
	_stat_row(left, "Damage diterima", "x%.2f" % GS.damage_taken_mult())
	_stat_row(left, "Kredit", "%d" % GS.money)
	left.add_child(T.sep_line())
	var kills := int(GS.counters.get("kills", 0))
	_stat_row(left, "Musuh dilumpuhkan", "%d  (tembakan kepala: %d)" % [kills, int(GS.counters.get("headshots", 0))])
	_stat_row(left, "Gugur", "%d" % int(GS.counters.get("deaths", 0)))
	_stat_row(left, "Dokumen intel", "%d / 5" % int(GS.counters.get("intel", 0)))
	var zones := 0
	for z in ["village", "checkpoint", "radio", "depot", "hq"]:
		if GS.has_flag("cleared_" + z):
			zones += 1
	_stat_row(left, "Wilayah direbut", "%d / 5" % zones)
	_stat_row(left, "Waktu bermain", GS.format_time(GS.play_time))
	var right := T.vbox(8)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(right)
	right.add_child(T.title("KEAHLIAN", 22))
	var pts := T.label("Poin keahlian tersedia: %d" % GS.skill_points, 18, T.GOLD if GS.skill_points > 0 else T.TEXT_DIM, T.bold_font())
	right.add_child(pts)
	for sid in Data.SKILL_ORDER:
		var sd: Dictionary = Data.SKILLS[sid]
		var lvl := GS.skill(sid)
		var mx := int(sd["max"])
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", T.box(Color(1, 1, 1, 0.04), Color(1, 1, 1, 0.06), 1, 3, 10))
		var h := T.hbox(10)
		row.add_child(h)
		var tv := T.vbox(2)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(tv)
		tv.add_child(T.label("%s   %s" % [sd["name"], "■".repeat(lvl) + "□".repeat(mx - lvl)], 18, T.TEXT, T.bold_font()))
		tv.add_child(T.label(String(sd["desc"]), 15, T.TEXT_DIM))
		var b := T.button("+", func() -> void:
			if GS.raise_skill(sid):
				Audio.play_ui("ui_confirm")
				_refresh(), 54, 22)
		b.disabled = GS.skill_points <= 0 or lvl >= mx
		b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		h.add_child(b)
		right.add_child(row)


func _fill_arms() -> void:
	for c in _arms.get_children():
		c.queue_free()
	_arms.add_child(T.title("SENJATA", 22))
	for w in Data.WEAPON_ORDER:
		var wd: Dictionary = Data.WEAPONS[w]
		var owned := GS.owned.has(w)
		var row := PanelContainer.new()
		row.add_theme_stylebox_override("panel", T.box(Color(1, 1, 1, 0.05 if owned else 0.02), Color(1, 1, 1, 0.06), 1, 3, 12))
		var h := T.hbox(16)
		row.add_child(h)
		var key := T.label(str(Data.WEAPON_ORDER.find(w) + 1), 26, T.GOLD if owned else T.TEXT_DIM, T.wide_font())
		key.custom_minimum_size = Vector2(30, 0)
		h.add_child(key)
		var tv := T.vbox(2)
		tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(tv)
		var up := int(GS.upgrades.get(w, 0))
		tv.add_child(T.label("%s  %s" % [wd["name"], ("★".repeat(up) + "☆".repeat(3 - up)) if owned else ""], 19, T.TEXT if owned else T.TEXT_DIM, T.bold_font()))
		if owned:
			var a: String = wd["ammo"]
			tv.add_child(T.label("Damage %d%s  |  %d RPM  |  Magasin %d  |  Isi ulang %.1f dtk  |  Amunisi %d + %d" % [
				int(GS.weapon_damage(w)), (" x%d" % int(wd["pellets"])) if int(wd["pellets"]) > 1 else "", int(wd["rpm"]),
				GS.mag_size(w), GS.reload_time(w), int(GS.mags.get(w, 0)), int(GS.reserve.get(a, 0))], 15, T.TEXT_DIM))
		else:
			tv.add_child(T.label("Belum dimiliki — tersedia di Kopral Dewi seharga %d Kr" % int(wd["price"]), 15, T.TEXT_DIM))
		_arms.add_child(row)
	_arms.add_child(T.sep_line())
	_arms.add_child(T.title("PERLENGKAPAN", 22))
	_stat_row(_arms, GS.key_hint("Kotak P3K  [Q]", "Kotak P3K"), "%d / 9" % GS.medkits)
	_stat_row(_arms, GS.key_hint("Granat  [G]", "Granat"), "%d / %d" % [GS.grenades, GS.max_grenades()])
	_stat_row(_arms, "Pelindung tubuh", "%d / 100" % int(GS.armor))


func _fill_quests() -> void:
	for c in _quest_list.get_children():
		c.queue_free()
	var first := ""
	for q in Data.QUESTS:
		var st := GS.quest_state(q["id"])
		if st == "locked":
			continue
		if first == "":
			first = q["id"]
		var mark: String = {"available": "!", "active": "▸", "ready": "?", "done": "✔"}.get(st, "·")
		var b := T.button("%s  %s" % [mark, q["title"]], _select_quest.bind(String(q["id"])), 360, 17)
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		if st == "done":
			b.add_theme_color_override("font_color", T.TEXT_DIM)
		elif q["id"] == GS.tracked:
			b.add_theme_color_override("font_color", T.GOLD)
		_quest_list.add_child(b)
	if _sel_quest == "" or GS.quest_state(_sel_quest) == "locked":
		_sel_quest = GS.tracked if GS.tracked != "" else first
	_show_quest(_sel_quest)


func _select_quest(id: String) -> void:
	_sel_quest = id
	_show_quest(id)


func _show_quest(id: String) -> void:
	if id == "":
		_quest_detail.text = "Belum ada misi."
		return
	var q: Dictionary = Data.quest(id)
	var st := GS.quest_state(id)
	var gold := T.GOLD.to_html(false)
	var dim := T.TEXT_DIM.to_html(false)
	var t := "[font_size=26][color=#%s][b]%s[/b][/color][/font_size]\n" % [gold, String(q["title"]).to_upper()]
	t += "[color=#%s]%s  —  dari %s[/color]\n\n" % [dim, "Misi utama" if q["main"] else "Misi sampingan", Data.NPCS[q["giver"]]["name"]]
	t += String(q["brief"]) + "\n\n"
	t += "[b]Sasaran[/b]\n"
	for o in q["objectives"]:
		var pr: Array = GS.objective_progress(id, o)
		var done: bool = pr[2] or st == "done"
		t += "[color=#%s]%s %s (%d/%d)[/color]\n" % [T.GREEN.to_html(false) if done else "ffffff", "✔" if done else "▸", o["text"], pr[1] if st == "done" else pr[0], pr[1]]
	t += "\n[color=#%s]%s[/color]\n" % [dim, q["active"]]
	t += "\n[b]Hadiah:[/b] %d XP, %d Kredit\n" % [int(q["xp"]), int(q["money"])]
	match st:
		"available":
			t += "\n[color=#%s]Temui %s di Posko Garuda untuk menerima misi ini.[/color]" % [gold, Data.NPCS[q["giver"]]["name"]]
		"ready":
			t += "\n[color=#%s]Selesai! Laporkan ke %s.[/color]" % [T.GREEN.to_html(false), Data.NPCS[q["giver"]]["name"]]
		"done":
			t += "\n[color=#%s]Misi selesai.[/color]" % T.GREEN.to_html(false)
		"active":
			if GS.tracked != id:
				GS.tracked = id
				GS.quests_changed.emit()
	_quest_detail.text = t


func close() -> void:
	visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("pause") or event.is_action_pressed("inventory"):
		get_viewport().set_input_as_handled()
		close()
	elif event.is_action_pressed("map"):
		get_viewport().set_input_as_handled()
		if _tabs.current_tab == 3:
			close()
		else:
			_tabs.current_tab = 3
