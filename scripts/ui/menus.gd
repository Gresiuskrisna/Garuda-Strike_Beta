extends RefCounted
## Small full-screen menus: loading screen, main menu, pause menu and the
## victory screen. Each builder returns a Control and reports choices
## through the callables it is given.

const T = preload("res://scripts/ui/ui_theme.gd")
const Data = preload("res://scripts/game/data.gd")


# ------------------------------------------------------------------ loading
class Loading extends Control:
	var bar: ProgressBar
	var status: Label
	var tip: Label
	var _tip_t := 0.0
	var _tip_i := 0

	func _init() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		theme = T.get_theme()
		mouse_filter = Control.MOUSE_FILTER_STOP
		var bg := ColorRect.new()
		bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		bg.color = Color(0.04, 0.05, 0.04)
		add_child(bg)
		var v := T.vbox(12)
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		v.offset_left = 120
		v.offset_right = -120
		add_child(v)
		var em := T.emblem(150)
		em.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(em)
		var t := T.title(T.GAME_TITLE, 62, T.GOLD)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(t)
		var st := T.label(T.GAME_SUBTITLE, 21, T.TEXT, T.wide_font())
		st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(st)
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, 30)
		v.add_child(gap)
		bar = T.bar(T.GOLD, 8)
		bar.max_value = 1.0
		bar.custom_minimum_size = Vector2(620, 8)
		bar.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		v.add_child(bar)
		status = T.label("Menyiapkan...", 18, T.TEXT_DIM)
		status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(status)
		var gap2 := Control.new()
		gap2.custom_minimum_size = Vector2(0, 30)
		v.add_child(gap2)
		tip = T.label("", 18, T.TEXT)
		tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		tip.custom_minimum_size = Vector2(0, 50)
		v.add_child(tip)
		_tip_i = randi() % Data.TIPS.size()
		tip.text = "TIPS: " + Data.for_input(String(Data.TIPS[_tip_i]), GS.touch_mode)

	func set_progress(p: float, text: String) -> void:
		bar.value = p
		status.text = text

	func _process(delta: float) -> void:
		_tip_t += delta
		if _tip_t > 5.0:
			_tip_t = 0.0
			_tip_i = (_tip_i + 1) % Data.TIPS.size()
			tip.text = "TIPS: " + Data.for_input(String(Data.TIPS[_tip_i]), GS.touch_mode)


# ------------------------------------------------------------------ main menu
class MainMenu extends Control:
	var on_continue: Callable
	var on_new: Callable
	var on_settings: Callable
	var on_controls: Callable
	var on_quit: Callable
	var _buttons: VBoxContainer
	var _diff: Control

	func _init() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		theme = T.get_theme()
		mouse_filter = Control.MOUSE_FILTER_IGNORE

	func build() -> void:
		# darken the left side so the title reads over the moving scenery
		var grad := TextureRect.new()
		var g := Gradient.new()
		g.set_color(0, Color(0.02, 0.03, 0.02, 0.92))
		g.set_color(1, Color(0.02, 0.03, 0.02, 0.0))
		var gt := GradientTexture2D.new()
		gt.gradient = g
		gt.fill_from = Vector2(0, 0)
		gt.fill_to = Vector2(1, 0)
		gt.width = 256
		gt.height = 4
		grad.texture = gt
		grad.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		grad.stretch_mode = TextureRect.STRETCH_SCALE
		grad.anchor_bottom = 1.0
		grad.anchor_right = 0.62
		grad.mouse_filter = Control.MOUSE_FILTER_IGNORE
		add_child(grad)
		var v := T.vbox(8)
		v.anchor_top = 0.0
		v.anchor_bottom = 1.0
		v.offset_left = 100
		v.offset_right = 780
		v.alignment = BoxContainer.ALIGNMENT_CENTER
		add_child(v)
		var head := T.hbox(18)
		v.add_child(head)
		head.add_child(T.emblem(112))
		var tv := T.vbox(0)
		tv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		head.add_child(tv)
		var t := T.title(T.GAME_TITLE, 72, T.GOLD)
		t.add_theme_constant_override("outline_size", 10)
		tv.add_child(t)
		var st := T.label(T.GAME_SUBTITLE, 24, T.TEXT, T.wide_font())
		tv.add_child(st)
		var tag := T.label("Rebut kembali Lembah Sentosa dari cengkeraman Legiun Besi.", 19, T.TEXT_DIM)
		v.add_child(tag)
		var gap := Control.new()
		gap.custom_minimum_size = Vector2(0, 26)
		v.add_child(gap)
		_buttons = T.vbox(10)
		v.add_child(_buttons)
		if GS.has_save():
			var info := _save_info()
			_buttons.add_child(T.button("Lanjutkan" + info, func() -> void: on_continue.call(), 420, 21))
		_buttons.add_child(T.button("Kampanye Baru", _ask_difficulty, 420, 21))
		_buttons.add_child(T.button("Pengaturan", func() -> void: on_settings.call(), 420, 21))
		_buttons.add_child(T.button("Kontrol", func() -> void: on_controls.call(), 420, 21))
		_buttons.add_child(T.button("Keluar", func() -> void: on_quit.call(), 420, 21))
		for b in _buttons.get_children():
			(b as Button).alignment = HORIZONTAL_ALIGNMENT_LEFT
		var foot := T.label("Dibuat dengan Godot Engine. Semua model, tekstur, suara dan musik dibuat secara prosedural.", 14, Color(1, 1, 1, 0.45))
		foot.anchor_top = 1.0
		foot.anchor_bottom = 1.0
		foot.offset_left = 110
		foot.offset_top = -44
		foot.offset_right = 1200
		foot.offset_bottom = -20
		add_child(foot)
		_buttons.get_child(0).call_deferred("grab_focus")

	func _save_info() -> String:
		var f := FileAccess.open(GS.SAVE_PATH, FileAccess.READ)
		if f == null:
			return ""
		var d = JSON.parse_string(f.get_as_text())
		if typeof(d) != TYPE_DICTIONARY:
			return ""
		return "   (Level %d, %s)" % [int(d.get("level", 1)), GS.format_time(float(d.get("play_time", 0.0)))]

	func _ask_difficulty() -> void:
		if _diff:
			_diff.queue_free()
		var p := T.panel(Vector2(560, 0))
		var v := T.vbox(10)
		p.add_child(v)
		v.add_child(T.title("PILIH TINGKAT KESULITAN", 22))
		if GS.has_save():
			var w := T.label("Simpanan lama akan tertimpa begitu kamu menyimpan permainan baru.", 15, Color(1.0, 0.7, 0.5))
			w.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			v.add_child(w)
		var opts := [[0, "Mudah", "Musuh kurang akurat, damage diterima 60%."], [1, "Normal", "Pengalaman yang dirancang."], [2, "Sulit", "Musuh lebih tajam, damage diterima 140%."]]
		for o in opts:
			var b := T.button("%s  —  %s" % [o[1], o[2]], func() -> void:
				GS.settings["difficulty"] = int(o[0])
				GS.save_settings()
				p.queue_free()
				on_new.call(), 520, 18)
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			v.add_child(b)
			if int(o[0]) == 1:
				b.call_deferred("grab_focus")
		v.add_child(T.button("Batal", func() -> void: p.queue_free(), 520, 18))
		var cc := T.center(p)
		cc.mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(cc)
		_diff = cc


# ------------------------------------------------------------------ pause
class PauseMenu extends Control:
	var on_resume: Callable
	var on_save: Callable
	var on_load: Callable
	var on_settings: Callable
	var on_controls: Callable
	var on_menu: Callable
	var on_quit: Callable
	var _status: Label

	func _init() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		theme = T.get_theme()
		mouse_filter = Control.MOUSE_FILTER_STOP

	func build() -> void:
		add_child(T.dim_backdrop(0.6))
		var p := T.panel(Vector2(460, 0))
		add_child(T.center(p))
		var v := T.vbox(10)
		p.add_child(v)
		var t := T.title("JEDA", 34)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(t)
		var q: Dictionary = GS.tracked_quest()
		var sub := T.label("Misi: " + (String(q["title"]) if not q.is_empty() else "—"), 16, T.TEXT_DIM)
		sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(sub)
		v.add_child(T.sep_line())
		v.add_child(T.button("Lanjutkan", func() -> void: on_resume.call(), 420))
		v.add_child(T.button("Simpan Permainan", func() -> void: on_save.call(), 420))
		var lb := T.button("Muat Simpanan Terakhir", func() -> void: on_load.call(), 420)
		lb.disabled = not GS.has_save()
		v.add_child(lb)
		v.add_child(T.button("Pengaturan", func() -> void: on_settings.call(), 420))
		v.add_child(T.button("Kontrol", func() -> void: on_controls.call(), 420))
		v.add_child(T.button("Kembali ke Menu Utama", func() -> void: on_menu.call(), 420))
		v.add_child(T.button("Keluar dari Permainan", func() -> void: on_quit.call(), 420))
		_status = T.label("", 16, T.GREEN, T.bold_font())
		_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(_status)
		v.get_child(3).call_deferred("grab_focus")

	func set_status(text: String, ok := true) -> void:
		_status.text = text
		_status.add_theme_color_override("font_color", T.GREEN if ok else T.RED)


# ------------------------------------------------------------------ victory
class Victory extends Control:
	var on_continue: Callable
	var on_menu: Callable

	func _init() -> void:
		set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		theme = T.get_theme()
		mouse_filter = Control.MOUSE_FILTER_STOP

	func build() -> void:
		add_child(T.dim_backdrop(0.72))
		var p := T.panel(Vector2(860, 0))
		add_child(T.center(p))
		var v := T.vbox(12)
		p.add_child(v)
		var t := T.title("KEMENANGAN", 60, T.GOLD)
		t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(t)
		var s := T.label("LEMBAH SENTOSA TELAH BEBAS", 22, T.GREEN, T.wide_font())
		s.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(s)
		v.add_child(T.sep_line())
		var txt := T.label(Data.VICTORY_TEXT, 19, T.TEXT)
		txt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		txt.custom_minimum_size = Vector2(800, 0)
		v.add_child(txt)
		v.add_child(T.sep_line())
		var g := GridContainer.new()
		g.columns = 4
		g.add_theme_constant_override("h_separation", 30)
		g.add_theme_constant_override("v_separation", 6)
		v.add_child(g)
		var stats := [
			["Waktu", GS.format_time(GS.play_time)], ["Level", str(GS.level)],
			["Musuh dilumpuhkan", str(int(GS.counters.get("kills", 0)))], ["Tembakan kepala", str(int(GS.counters.get("headshots", 0)))],
			["Gugur", str(int(GS.counters.get("deaths", 0)))], ["Dokumen intel", "%d/5" % int(GS.counters.get("intel", 0))],
			["Kredit", str(GS.money)], ["Kesulitan", ["Mudah", "Normal", "Sulit"][clampi(int(GS.settings.get("difficulty", 1)), 0, 2)]],
		]
		for st in stats:
			g.add_child(T.label(String(st[0]), 17, T.TEXT_DIM))
			g.add_child(T.label(String(st[1]), 17, T.GOLD, T.bold_font()))
		var h := T.hbox(14)
		h.alignment = BoxContainer.ALIGNMENT_CENTER
		v.add_child(h)
		var b1 := T.button("Lanjutkan Menjelajah", func() -> void: on_continue.call(), 300)
		h.add_child(b1)
		h.add_child(T.button("Menu Utama", func() -> void: on_menu.call(), 300))
		b1.call_deferred("grab_focus")
