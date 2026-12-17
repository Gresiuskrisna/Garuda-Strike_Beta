extends Control
## Settings and controls reference, shared by the main menu and pause menu.

const T = preload("res://scripts/ui/ui_theme.gd")

signal closed

var _box: VBoxContainer
var _ctrl: VBoxContainer
var _tabs: TabContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = T.get_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(T.dim_backdrop(0.6))
	var p := T.panel(Vector2(820, 640))
	add_child(T.center(p))
	var v := T.vbox(10)
	p.add_child(v)
	v.add_child(T.title("PENGATURAN", 26))
	_tabs = TabContainer.new()
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_tabs)
	var sc := ScrollContainer.new()
	sc.name = "Permainan"
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_box = T.vbox(10)
	_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_box)
	_tabs.add_child(sc)
	var sc2 := ScrollContainer.new()
	sc2.name = "Kontrol"
	sc2.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_ctrl = T.vbox(4)
	_ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc2.add_child(_ctrl)
	_tabs.add_child(sc2)
	var foot := T.hbox(10)
	foot.alignment = BoxContainer.ALIGNMENT_END
	v.add_child(foot)
	foot.add_child(T.button(GS.key_hint("Kembali (Esc)", "Kembali"), close, 220))
	_build()


func open(controls_tab := false) -> void:
	visible = true
	_tabs.current_tab = 1 if controls_tab else 0


func _row(label: String, ctrl: Control) -> void:
	var h := T.hbox(16)
	var l := T.label(label, 18, T.TEXT)
	l.custom_minimum_size = Vector2(300, 0)
	h.add_child(l)
	ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(ctrl)
	_box.add_child(h)


func _option(label: String, key: String, items: Array) -> void:
	var ob := OptionButton.new()
	for it in items:
		ob.add_item(String(it))
	ob.selected = int(GS.settings.get(key, 0))
	ob.add_theme_font_size_override("font_size", 17)
	ob.item_selected.connect(func(i: int) -> void:
		GS.settings[key] = i
		_apply())
	_row(label, ob)


func _slider(label: String, key: String, mn: float, mx: float, step: float, fmt: String) -> void:
	var h := T.hbox(10)
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = step
	s.value = float(GS.settings.get(key, mn))
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var val := T.label(fmt % s.value, 17, T.GOLD, T.bold_font())
	val.custom_minimum_size = Vector2(70, 0)
	s.value_changed.connect(func(x: float) -> void:
		GS.settings[key] = x
		val.text = fmt % x
		_apply())
	h.add_child(s)
	h.add_child(val)
	_row(label, h)


func _check(label: String, key: String) -> void:
	# a plain toggle button that spells out its state; clearer than a tick box
	var b := Button.new()
	b.toggle_mode = true
	b.custom_minimum_size = Vector2(150, 36)
	b.add_theme_font_size_override("font_size", 16)
	b.add_theme_font_override("font", T.bold_font())
	b.button_pressed = bool(GS.settings.get(key, false))
	_paint_toggle(b, b.button_pressed)
	b.toggled.connect(func(on: bool) -> void:
		Audio.play_ui("ui_click")
		_paint_toggle(b, on)
		GS.settings[key] = on
		_apply())
	var h := T.hbox(0)
	h.add_child(b)
	_row(label, h)


func _paint_toggle(b: Button, on: bool) -> void:
	b.text = "AKTIF" if on else "MATI"
	for st in ["font_color", "font_hover_color", "font_pressed_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(st, T.GOLD if on else T.TEXT_DIM)


func _build() -> void:
	var touch := GS.touch_mode
	_box.add_child(T.label("GRAFIS", 16, T.GOLD, T.wide_font()))
	_option("Kualitas grafis", "quality", ["Rendah", "Sedang", "Tinggi", "Ultra"])
	if touch:
		_option("Batas FPS", "fps_cap", ["30 (stabil, hemat baterai)", "60 (halus, untuk HP kuat)"])
	else:
		_option("Batas FPS", "fps_cap", ["30", "60", "Ikuti layar"])
	if not touch:
		_check("Layar penuh", "fullscreen")
	_check("Tampilkan FPS", "show_fps")
	_slider("Bidang pandang (FOV)", "fov", 60.0, 95.0, 1.0, "%.0f°")
	_option("Skala antarmuka", "ui_scale", ["Otomatis", "100%", "115%", "130%", "145%", "160%"])
	_box.add_child(T.sep_line())
	_box.add_child(T.label("KONTROL", 16, T.GOLD, T.wide_font()))
	if touch:
		_slider("Sensitivitas geser kamera", "touch_sens", 0.3, 2.5, 0.05, "%.2f")
		_slider("Ukuran tombol", "touch_size", 0.7, 1.4, 0.05, "%.2f")
		_check("Bantuan bidik", "aim_assist")
	else:
		_slider("Sensitivitas mouse", "mouse_sens", 0.2, 3.0, 0.05, "%.2f")
	_check("Balik sumbu Y", "invert_y")
	_box.add_child(T.sep_line())
	_box.add_child(T.label("SUARA", 16, T.GOLD, T.wide_font()))
	_slider("Volume utama", "vol_master", 0.0, 1.0, 0.05, "%.2f")
	_slider("Musik", "vol_music", 0.0, 1.0, 0.05, "%.2f")
	_slider("Efek suara", "vol_sfx", 0.0, 1.0, 0.05, "%.2f")
	_box.add_child(T.sep_line())
	_box.add_child(T.label("PERMAINAN", 16, T.GOLD, T.wide_font()))
	_option("Tingkat kesulitan", "difficulty", ["Mudah", "Normal", "Sulit"])
	var note := T.label(GS.key_hint("Kualitas Ultra memakai pencahayaan global (SDFGI) dan butuh GPU kuat.",
			"Di HP mulailah dari Rendah atau Sedang; Tinggi dan Ultra hanya untuk HP kelas atas. Batas FPS 30 membuat gerakan stabil di HP biasa; pilih 60 bila HP-mu sanggup. Bantuan bidik sedikit menarik bidikan ke musuh terdekat saat membidik atau menembak."), 14, T.TEXT_DIM)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_box.add_child(note)
	# controls reference
	var rows := [
		["W A S D", "Bergerak"], ["Mouse", "Melihat / membidik"], ["Klik kiri", "Menembak"],
		["Klik kanan", "Membidik (ADS) / teropong"], ["Shift", "Berlari"], ["Spasi", "Melompat"],
		["C / Ctrl", "Jongkok"], ["R", "Isi ulang"], ["1 – 5 / roda mouse", "Ganti senjata"],
		["G", "Lempar granat"], ["Q / H", "Pakai kotak P3K"], ["E", "Bicara / gunakan / ambil (tahan bila perlu)"],
		["V", "Pindah bahu kamera"], ["Tab / I", "Karakter, perlengkapan, misi"], ["M", "Peta taktis"],
		["Esc", "Jeda / kembali"],
	]
	if touch:
		rows = [
			["Stik kiri", "Bergerak; dorong penuh ke depan untuk berlari"],
			["Geser sisi kanan", "Melihat / membidik"],
			["Tombol peluru", "Menembak; bisa sambil digeser untuk membidik"],
			["Tombol berkas silang", "Membidik (ADS) / teropong; ketuk lagi untuk berhenti"],
			["Tombol panah putar", "Isi ulang"], ["Panah ke atas", "Melompat"], ["Panah ke bawah", "Jongkok"],
			["Tombol granat", "Lempar granat"], ["Tombol hati", "Pakai kotak P3K"],
			["Tombol emas", "Bicara / gunakan / ambil (tahan bila perlu)"],
			["Panel senjata", "Ganti senjata"], ["Panah ganda", "Pindah bahu kamera"],
			["Peta mini", "Peta taktis"], ["Kiri atas", "Jeda dan layar Karakter"],
			["Tombol Kembali", "Jeda / tutup panel"],
		]
	for r in rows:
		var h := T.hbox(20)
		var k := T.label(String(r[0]), 18, T.GOLD, T.bold_font())
		k.custom_minimum_size = Vector2(240, 0)
		h.add_child(k)
		var d := T.label(String(r[1]), 18, T.TEXT)
		d.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		d.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(d)
		_ctrl.add_child(h)


func _apply() -> void:
	GS.apply_settings()
	GS.save_settings()


func close() -> void:
	visible = false
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		close()
