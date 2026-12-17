extends Control
## Quartermaster shop: weapons, weapon upgrades, ammunition and gear.

const T = preload("res://scripts/ui/ui_theme.gd")
const Data = preload("res://scripts/game/data.gd")

signal closed

var _money: Label
var _tabs: TabContainer
var _lists: Dictionary = {}
var _status: Label


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = T.get_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(T.dim_backdrop(0.55))
	var p := T.panel(Vector2(980, 640))
	var cc := T.center(p)
	add_child(cc)
	var v := T.vbox(10)
	p.add_child(v)
	var hdr := T.hbox(12)
	v.add_child(hdr)
	hdr.add_child(T.title("GUDANG LOGISTIK", 28))
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hdr.add_child(sp)
	_money = T.label("", 22, Color(0.98, 0.85, 0.45), T.bold_font())
	hdr.add_child(_money)
	v.add_child(T.label("Kopral Dewi — “Pilih yang kau perlukan. Semua bayar di muka.”", 16, T.TEXT_DIM))
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_tabs)
	for tab in [["weapon", "Senjata"], ["upgrade", "Peningkatan"], ["ammo", "Amunisi"], ["item", "Perlengkapan"]]:
		var sc := ScrollContainer.new()
		sc.name = String(tab[1])
		sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		var lv := T.vbox(8)
		lv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sc.add_child(lv)
		_tabs.add_child(sc)
		_lists[tab[0]] = lv
	var foot := T.hbox(12)
	v.add_child(foot)
	_status = T.label("", 17, T.GREEN, T.bold_font())
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(_status)
	foot.add_child(T.button(GS.key_hint("Tutup (Esc)", "Tutup"), close, 200))
	GS.inventory_changed.connect(_refresh)
	GS.money_changed.connect(_on_money)


func open() -> void:
	visible = true
	_status.text = ""
	_refresh()


func _refresh() -> void:
	if not visible:
		return
	_money.text = "%d Kredit" % GS.money
	for k in _lists:
		for c in (_lists[k] as Node).get_children():
			c.queue_free()
	for w in Data.WEAPON_ORDER:
		var wd: Dictionary = Data.WEAPONS[w]
		if int(wd["price"]) > 0:
			var owned := GS.owned.has(w)
			_row("weapon", w, String(wd["name"]), String(wd["desc"]) + "\n" + _wstats(w),
				int(wd["price"]), "Dimiliki" if owned else "")
		if GS.owned.has(w):
			var lvl := int(GS.upgrades.get(w, 0))
			var desc := "Tingkat %d/3. Setiap tingkat: +12%% damage, +20%% isi magasin, isi ulang 8%% lebih cepat.\n%s" % [lvl, _wstats(w)]
			_row("upgrade", w, "%s  %s" % [wd["name"], "★".repeat(lvl) + "☆".repeat(3 - lvl)], desc,
				GS.price_of("upgrade", w), "Maksimal" if lvl >= 3 else "")
	for a in Data.AMMO:
		var ad: Dictionary = Data.AMMO[a]
		var usable := false
		for w2 in GS.owned:
			if Data.WEAPONS[w2]["ammo"] == a:
				usable = true
		var have := int(GS.reserve.get(a, 0))
		var desc2 := "Isi %d butir. Persediaan: %d/%d.%s" % [int(ad["pack"]), have, GS.ammo_max(a), "" if usable else " (Belum punya senjatanya)"]
		_row("ammo", a, String(ad["name"]), desc2, int(ad["price"]), "Penuh" if have >= GS.ammo_max(a) else "")
	for it in Data.ITEMS:
		var idd: Dictionary = Data.ITEMS[it]
		var have2 := ""
		var full := ""
		match it:
			"medkit":
				have2 = "Dimiliki: %d/9" % GS.medkits
				full = "Penuh" if GS.medkits >= 9 else ""
			"grenade":
				have2 = "Dimiliki: %d/%d" % [GS.grenades, GS.max_grenades()]
				full = "Penuh" if GS.grenades >= GS.max_grenades() else ""
			"armor":
				have2 = "Pelindung saat ini: %d" % int(GS.armor)
				full = "Penuh" if GS.armor >= 100.0 else ""
		_row("item", it, String(idd["name"]), String(idd["desc"]) + "  " + have2, int(idd["price"]), full)


func _wstats(w: String) -> String:
	var wd: Dictionary = Data.WEAPONS[w]
	var dmg := String.num(GS.weapon_damage(w), 0)
	if int(wd["pellets"]) > 1:
		dmg += " x%d" % int(wd["pellets"])
	return "Damage %s  |  %d RPM  |  Magasin %d  |  Jangkauan %d m" % [dmg, int(wd["rpm"]), GS.mag_size(w), int(wd["range"])]


func _row(kind: String, id: String, name_: String, desc: String, price: int, blocked: String) -> void:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", T.box(Color(1, 1, 1, 0.04), Color(1, 1, 1, 0.06), 1, 3, 12))
	var h := T.hbox(14)
	p.add_child(h)
	var tv := T.vbox(2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(tv)
	tv.add_child(T.label(name_, 19, T.TEXT, T.bold_font()))
	var d := T.label(Data.for_input(desc, GS.touch_mode), 15, T.TEXT_DIM)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	d.custom_minimum_size = Vector2(620, 0)
	tv.add_child(d)
	var pr := T.label("%d Kr" % price, 19, Color(0.98, 0.85, 0.45), T.bold_font())
	pr.custom_minimum_size = Vector2(90, 0)
	pr.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	pr.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(pr)
	var b := T.button(blocked if blocked != "" else "Beli", func() -> void: _buy(kind, id, name_), 130, 17)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.disabled = blocked != "" or GS.money < price
	if blocked == "" and GS.money < price:
		b.text = "Kurang"
	h.add_child(b)
	(_lists[kind] as Node).add_child(p)


func _buy(kind: String, id: String, name_: String) -> void:
	if GS.buy(kind, id):
		Audio.play_ui("money", -3.0)
		_status.add_theme_color_override("font_color", T.GREEN)
		_status.text = "Dibeli: " + name_
		if kind == "weapon":
			GS.notify.emit(GS.key_hint("Senjata baru: %s (tombol %d)" % [Data.WEAPONS[id]["name"], Data.WEAPON_ORDER.find(id) + 1],
					"Senjata baru: %s (ketuk panel senjata untuk ganti)" % Data.WEAPONS[id]["name"]), "quest")
	else:
		Audio.play_ui("ui_error")
		_status.add_theme_color_override("font_color", T.RED)
		_status.text = "Tidak bisa membeli itu."
	_refresh()


func close() -> void:
	visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		close()


func _on_money(_total: int, _delta: int) -> void:
	if visible:
		_refresh()
