extends Control
## In-game HUD: vitals, XP, weapon and ammo, compass, minimap, mission
## tracker, crosshair, hit markers, damage indicators, interaction prompt,
## notifications, boss bars, scope and screen effects, death screen.

const T = preload("res://scripts/ui/ui_theme.gd")
const Data = preload("res://scripts/game/data.gd")
const MapView = preload("res://scripts/ui/map_view.gd")

var world: Node
var director: Node
var player: Node3D

var _hp_bar: ProgressBar
var _hp_lag: ProgressBar
var _armor_bar: ProgressBar
var _stam_bar: ProgressBar
var _xp_bar: ProgressBar
var _hp_text: Label
var _lvl_text: Label
var _money_text: Label
var _weapon_name: Label
var _ammo_mag: Label
var _ammo_res: Label
var _weapon_stars: Label
var _items_text: Label
var _quest_box: VBoxContainer
var _quest_title: Label
var _quest_lines: VBoxContainer
var _notes: VBoxContainer
var _prompt: Label
var _hold_bar: ProgressBar
var _boss_box: VBoxContainer
var _banner: Label
var _banner_sub: Label
var _banner_t := 0.0
var _death: Control
var _death_title: Label
var _death_sub: Label
var _scope: ColorRect
var _fx: ColorRect
var _fx_mat: ShaderMaterial
var _hint: Label
var _hint_t := 22.0
var _fps: Label
var _cross: Control
var _compass: Control
var _dmg: Control
var _minimap: Control
var _xp_pop: Label
var _xp_pop_t := 0.0
var _xp_accum := 0
var _vit: PanelContainer
var _wp: PanelContainer
var _mm_frame: Control

var _hit_t := 0.0
var _hit_kind := 0
var _damage_flash := 0.0
var _dmg_marks: Array = []        ## [screen_angle, strength, life]
var _lag_hp := 1.0
var _boss_bars: Dictionary = {}
var _quest_cache := ""


func setup(w: Node, d: Node) -> void:
	world = w
	director = d
	player = d.player
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = T.get_theme()
	_build()
	player.hit_marker.connect(_on_hit_marker)
	player.hurt.connect(_on_hurt)
	player.scope_changed.connect(func(on: bool) -> void: _scope.visible = on)
	player.player_respawned.connect(func() -> void: _death.visible = false)
	GS.notify.connect(_on_notify)
	GS.xp_gained.connect(_on_xp)
	GS.leveled_up.connect(_on_level)
	GS.quests_changed.connect(_refresh_quest)
	director.zone_captured.connect(func(z: String) -> void:
		show_banner("%s DIREBUT" % String(Data.ZONE_NAMES[z]).to_upper(), "Bendera Garuda berkibar kembali", T.GREEN))
	_refresh_quest()


# ------------------------------------------------------------------ layout
static func _at(c: Control, ax: float, ay: float, x: float, y: float, w: float, h: float) -> void:
	## Pin a control to an anchor point of its parent with fixed offsets.
	c.anchor_left = ax
	c.anchor_right = ax
	c.anchor_top = ay
	c.anchor_bottom = ay
	c.offset_left = x
	c.offset_top = y
	c.offset_right = x + w
	c.offset_bottom = y + h


func _build() -> void:
	# full-screen post effects (vignette, damage, low health)
	_fx = ColorRect.new()
	_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_fx_mat = ShaderMaterial.new()
	_fx_mat.shader = preload("res://scripts/gen/mats.gd").lite_shader("screen_fx")
	_fx.material = _fx_mat
	add_child(_fx)
	# sniper scope
	_scope = ColorRect.new()
	_scope.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scope.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/scope.gdshader")
	_scope.material = sm
	_scope.visible = false
	add_child(_scope)
	# damage direction + crosshair + compass are custom drawn
	_dmg = Control.new()
	_dmg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_dmg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_dmg.draw.connect(_draw_damage)
	add_child(_dmg)
	_cross = Control.new()
	_cross.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_cross.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cross.draw.connect(_draw_cross)
	add_child(_cross)
	_compass = Control.new()
	_compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_at(_compass, 0.5, 0.0, -320, 14, 640, 46)
	_compass.draw.connect(_draw_compass)
	add_child(_compass)

	# ---- bottom-left: vitals
	var vit := T.panel()
	_vit = vit
	vit.add_theme_stylebox_override("panel", T.box(Color(0.03, 0.04, 0.03, 0.55), Color(1, 1, 1, 0.06), 1, 4, 12))
	vit.custom_minimum_size = Vector2(360, 0)
	_at(vit, 0.0, 1.0, 24, -24, 360, 0)
	vit.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(vit)
	var vb := T.vbox(5)
	vit.add_child(vb)
	var row := T.hbox(10)
	vb.add_child(row)
	_lvl_text = T.label("PRAJURIT  LV 1", 16, T.GOLD, T.wide_font())
	row.add_child(_lvl_text)
	var sp := Control.new()
	sp.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(sp)
	_money_text = T.label("0 Kr", 16, Color(0.95, 0.85, 0.5), T.bold_font())
	row.add_child(_money_text)
	var hp_row := Control.new()
	hp_row.custom_minimum_size = Vector2(0, 20)
	vb.add_child(hp_row)
	_hp_lag = T.bar(Color(0.95, 0.85, 0.75, 0.55), 20)
	_hp_lag.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hp_row.add_child(_hp_lag)
	_hp_bar = T.bar(Color(0.78, 0.2, 0.16), 20)
	_hp_bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hp_bar.add_theme_stylebox_override("background", StyleBoxEmpty.new())
	hp_row.add_child(_hp_bar)
	_hp_text = T.label("100 / 100", 14, Color(1, 1, 1), T.bold_font())
	_hp_text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_hp_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hp_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	hp_row.add_child(_hp_text)
	_armor_bar = T.bar(Color(0.45, 0.62, 0.8), 8)
	vb.add_child(_armor_bar)
	_stam_bar = T.bar(Color(0.9, 0.82, 0.45), 5)
	vb.add_child(_stam_bar)
	_xp_bar = T.bar(Color(0.55, 0.75, 1.0), 4)
	vb.add_child(_xp_bar)

	# ---- bottom-right: weapon
	var wp := T.panel()
	_wp = wp
	wp.add_theme_stylebox_override("panel", T.box(Color(0.03, 0.04, 0.03, 0.55), Color(1, 1, 1, 0.06), 1, 4, 12))
	wp.custom_minimum_size = Vector2(300, 0)
	_at(wp, 1.0, 1.0, -324, -24, 300, 0)
	wp.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	wp.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(wp)
	var wv := T.vbox(2)
	wp.add_child(wv)
	_weapon_name = T.label("AR-7", 17, T.TEXT, T.wide_font())
	_weapon_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	wv.add_child(_weapon_name)
	var ar := T.hbox(6)
	ar.alignment = BoxContainer.ALIGNMENT_END
	wv.add_child(ar)
	_ammo_mag = T.label("30", 44, Color(1, 1, 1), T.bold_font())
	ar.add_child(_ammo_mag)
	_ammo_res = T.label("/ 120", 22, T.TEXT_DIM, T.bold_font())
	_ammo_res.size_flags_vertical = Control.SIZE_SHRINK_END
	ar.add_child(_ammo_res)
	_weapon_stars = T.label("", 14, T.GOLD)
	_weapon_stars.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	wv.add_child(_weapon_stars)
	_items_text = T.label("", 15, T.TEXT)
	_items_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	wv.add_child(_items_text)

	# ---- top-right: minimap (smaller on phones; tap it for the big map)
	var ms := 190.0 if GS.touch_mode else 230.0
	var mm_frame := Control.new()
	_mm_frame = mm_frame
	mm_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if GS.touch_mode:
		_at(mm_frame, 1.0, 0.0, -ms - 16, 14, ms, ms)
	else:
		_at(mm_frame, 1.0, 0.0, -254, 20, 230, 230)
	add_child(mm_frame)
	var bg := ColorRect.new()
	bg.color = Color(0, 0, 0, 0.45)
	bg.position = Vector2(-4, -4)
	bg.size = Vector2(ms + 8, ms + 8)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mm_frame.add_child(bg)
	_minimap = MapView.new()
	_minimap.size = Vector2(ms, ms)
	mm_frame.add_child(_minimap)
	_minimap.setup(world, director, false)
	_fps = T.label("", 14, T.TEXT_DIM)
	_fps.position = Vector2(0, ms + 10)
	mm_frame.add_child(_fps)

	# ---- top-left: mission tracker
	_quest_box = T.vbox(4)
	_quest_box.custom_minimum_size = Vector2(420, 0)
	_at(_quest_box, 0.0, 0.0, 28, 24, 420, 0)
	add_child(_quest_box)
	_quest_title = T.label("", 19, T.GOLD, T.wide_font())
	_quest_box.add_child(_quest_title)
	_quest_lines = T.vbox(2)
	_quest_box.add_child(_quest_lines)

	# ---- right side: notifications
	_notes = T.vbox(4)
	_notes.custom_minimum_size = Vector2(460, 0)
	_at(_notes, 1.0, 0.5, -484, -40, 460, 0)
	_notes.alignment = BoxContainer.ALIGNMENT_END
	add_child(_notes)

	# ---- centre: interaction prompt, banner, xp popup
	_prompt = T.label("", 20, Color(1, 1, 1), T.bold_font())
	_at(_prompt, 0.5, 0.5, -300, 70, 600, 30)
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_constant_override("outline_size", 6)
	_prompt.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.75))
	add_child(_prompt)
	_hold_bar = T.bar(T.GOLD, 6)
	_at(_hold_bar, 0.5, 0.5, -90, 104, 180, 6)
	_hold_bar.max_value = 1.0
	_hold_bar.visible = false
	add_child(_hold_bar)
	_banner = T.title("", 44, T.GOLD)
	_at(_banner, 0.5, 0.0, -600, 150, 1200, 60)
	_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner.modulate.a = 0.0
	add_child(_banner)
	_banner_sub = T.label("", 20, T.TEXT, T.bold_font())
	_at(_banner_sub, 0.5, 0.0, -600, 212, 1200, 30)
	_banner_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_banner_sub.modulate.a = 0.0
	add_child(_banner_sub)
	_xp_pop = T.label("", 20, Color(0.6, 0.85, 1.0), T.bold_font())
	_at(_xp_pop, 0.5, 1.0, -300, -190, 600, 30)
	_xp_pop.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_xp_pop.modulate.a = 0.0
	add_child(_xp_pop)

	# ---- boss bars
	_boss_box = T.vbox(6)
	_boss_box.custom_minimum_size = Vector2(600, 0)
	_at(_boss_box, 0.5, 0.0, -300, 78, 600, 0)
	add_child(_boss_box)

	# ---- controls hint
	_hint = T.label("Tab: Karakter & Misi   M: Peta   E: Interaksi   Esc: Jeda", 16, T.TEXT_DIM)
	_at(_hint, 0.5, 1.0, -400, -40, 800, 24)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_hint)

	# ---- death screen
	_death = Control.new()
	_death.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_death.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death.visible = false
	add_child(_death)
	var dbg := ColorRect.new()
	dbg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dbg.color = Color(0.18, 0.0, 0.0, 0.45)
	dbg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_death.add_child(dbg)
	var dv := T.vbox(10)
	dv.alignment = BoxContainer.ALIGNMENT_CENTER
	dv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_death.add_child(dv)
	_death_title = T.title("KAMU GUGUR", 64, Color(0.95, 0.3, 0.25))
	_death_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dv.add_child(_death_title)
	_death_sub = T.label("", 22, T.TEXT, T.bold_font())
	_death_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dv.add_child(_death_sub)
	if GS.touch_mode:
		_touch_layout()


func _touch_layout() -> void:
	## Phones: the thumbs own the bottom corners and the touch buttons sit
	## around them, so the vitals and the weapon move to the bottom centre and
	## the mission tracker and notifications go under the top-left buttons.
	## Labels that name keyboard keys are hidden.
	_wp.custom_minimum_size = Vector2(260, 0)
	_at(_wp, 0.5, 1.0, -130, -10, 260, 0)
	_wp.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_wp.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_wp.add_theme_stylebox_override("panel", T.box(Color(0.03, 0.04, 0.03, 0.6), Color(T.GOLD.r, T.GOLD.g, T.GOLD.b, 0.35), 1, 6, 10))
	_weapon_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	(_ammo_mag.get_parent() as BoxContainer).alignment = BoxContainer.ALIGNMENT_CENTER
	_ammo_mag.add_theme_font_size_override("font_size", 36)
	_weapon_stars.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_items_text.visible = false
	_vit.custom_minimum_size = Vector2(340, 0)
	_at(_vit, 0.5, 1.0, -170, -112, 340, 0)
	_vit.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_vit.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_at(_compass, 0.5, 0.0, -230, 12, 460, 46)
	_at(_boss_box, 0.5, 0.0, -230, 66, 460, 0)
	_boss_box.custom_minimum_size = Vector2(460, 0)
	# The mission tracker and the notifications share one column under the
	# top-left buttons, so the centre stays clear for the crosshair and the
	# banners, and the notes always start below however long the tracker is.
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.add_theme_constant_override("separation", 12)
	_at(col, 0.0, 0.0, 22, 96, 400, 0)
	add_child(col)
	_quest_box.custom_minimum_size = Vector2(400, 0)
	_quest_box.reparent(col, false)
	_notes.custom_minimum_size = Vector2(400, 0)
	_notes.alignment = BoxContainer.ALIGNMENT_BEGIN
	_notes.reparent(col, false)
	_prompt.visible = false      # the touch "use" button shows the prompt instead
	_at(_xp_pop, 0.5, 0.5, -300, -80, 600, 30)    # between the banner and the crosshair
	_hint.text = "Geser kiri: bergerak   Geser kanan: kamera   Ketuk peta mini: peta   Ketuk panel senjata: ganti senjata"
	_at(_hint, 0.5, 0.0, -320, 70, 640, 24)
	_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.add_theme_constant_override("outline_size", 4)
	_hint.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))


func weapon_rect() -> Rect2:
	## Screen rectangle of the weapon panel (tapping it changes weapons).
	return _wp.get_global_rect()


func minimap_rect() -> Rect2:
	## Screen rectangle of the minimap (tapping it opens the big map).
	return _mm_frame.get_global_rect()


# ------------------------------------------------------------------ updates
func _process(delta: float) -> void:
	if player == null or not is_instance_valid(player):
		return
	var p := player
	var max_hp: float = p.max_hp
	_hp_bar.max_value = max_hp
	_hp_bar.value = p.hp
	_lag_hp = maxf(_lag_hp - delta * max_hp * 0.35, p.hp) if _lag_hp > p.hp else p.hp
	_hp_lag.max_value = max_hp
	_hp_lag.value = _lag_hp
	_hp_text.text = "%d / %d" % [int(ceil(p.hp)), int(max_hp)]
	_armor_bar.value = GS.armor
	_stam_bar.max_value = GS.stamina_max()
	_stam_bar.value = p.stamina
	_xp_bar.max_value = GS.xp_to_next()
	_xp_bar.value = GS.xp
	_lvl_text.text = "LV %d%s" % [GS.level, ("   +%d POIN" % GS.skill_points) if GS.skill_points > 0 else ""]
	_money_text.text = "%d Kr" % GS.money
	var wid: String = p.current
	var wd: Dictionary = Data.WEAPONS[wid]
	_weapon_name.text = String(wd["name"]).to_upper()
	var mag := int(GS.mags.get(wid, 0))
	var res := int(GS.reserve.get(wd["ammo"], 0))
	_ammo_mag.text = str(mag)
	_ammo_res.text = "/ %d" % res
	var low := mag <= int(GS.mag_size(wid) * 0.25)
	_ammo_mag.add_theme_color_override("font_color", Color(1.0, 0.45, 0.35) if low else Color(1, 1, 1))
	var up := int(GS.upgrades.get(wid, 0))
	_weapon_stars.text = ("Peningkatan " + "★".repeat(up) + "☆".repeat(3 - up)) if up > 0 else ""
	if p.reload_t >= 0.0:
		_weapon_stars.text = "MENGISI ULANG..."
	_items_text.text = "[G] Granat x%d    [Q] P3K x%d" % [GS.grenades, GS.medkits]
	# interaction
	var it = p.interact_target
	if GS.touch_mode:
		_hold_bar.visible = false
	elif it != null and is_instance_valid(it) and not p.dead:
		var pr: String = it.get_prompt() if it.has_method("get_prompt") else "Gunakan"
		var ht: float = float(it.get("hold_time")) if it.get("hold_time") != null else 0.0
		_prompt.text = ("[Tahan E] " if ht > 0.0 else "[E] ") + pr
		_hold_bar.visible = ht > 0.0
		_hold_bar.value = p.interact_hold / maxf(ht, 0.01)
	else:
		_prompt.text = ""
		_hold_bar.visible = false
	# screen effects
	_damage_flash = maxf(_damage_flash - delta * 2.2, 0.0)
	var frac: float = p.hp / maxf(max_hp, 1.0)
	var lowh := clampf((0.35 - frac) / 0.3, 0.0, 1.0) if not p.dead else 0.0
	_fx_mat.set_shader_parameter("damage", _damage_flash)
	_fx_mat.set_shader_parameter("low_health", lowh)
	Audio.set_heartbeat(lowh > 0.3)
	(_scope.material as ShaderMaterial).set_shader_parameter("aspect", size.x / maxf(size.y, 1.0))
	_cross.visible = not p.scoped and not p.dead
	# timers
	_hit_t = maxf(_hit_t - delta, 0.0)
	for m in _dmg_marks:
		m[2] -= delta
	_dmg_marks = _dmg_marks.filter(func(m): return m[2] > 0.0)
	if _banner_t > 0.0:
		_banner_t -= delta
		var a := clampf(_banner_t / 0.6, 0.0, 1.0) if _banner_t < 0.6 else clampf((4.0 - _banner_t) / 0.3, 0.0, 1.0)
		_banner.modulate.a = a
		_banner_sub.modulate.a = a
	if _xp_pop_t > 0.0:
		_xp_pop_t -= delta
		_xp_pop.modulate.a = clampf(_xp_pop_t / 0.5, 0.0, 1.0)
		if _xp_pop_t <= 0.0:
			_xp_accum = 0
	if _hint_t > 0.0:
		_hint_t -= delta
		_hint.modulate.a = clampf(_hint_t / 2.0, 0.0, 1.0)
	_fps.visible = bool(GS.settings.get("show_fps", false))
	if _fps.visible:
		_fps.text = "%d FPS" % Engine.get_frames_per_second()
	_update_bosses()
	_update_death()
	_cross.queue_redraw()
	_compass.queue_redraw()
	_dmg.queue_redraw()


func _update_death() -> void:
	if not player.dead:
		_death.visible = false
		return
	_death.visible = true
	if player.respawn_t > 0.0:
		_death_sub.text = "Tim medis menjemputmu... %d" % int(ceil(player.respawn_t))
	else:
		_death_sub.text = GS.key_hint("Tekan [Spasi] untuk kembali ke Posko Garuda", "Ketuk layar untuk kembali ke Posko Garuda")
		if Input.is_action_just_pressed("jump"):
			director.respawn_player()


func _update_bosses() -> void:
	var list: Array = director.boss_targets()
	for b in _boss_bars.keys():
		if not list.has(b):
			(_boss_bars[b] as Control).queue_free()
			_boss_bars.erase(b)
	for b in list:
		if not _boss_bars.has(b):
			var v := T.vbox(2)
			var l := T.label(String(b.display_name).to_upper(), 17, Color(1.0, 0.55, 0.45), T.wide_font())
			l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			v.add_child(l)
			var bar := T.bar(Color(0.8, 0.18, 0.12), 10)
			bar.name = "Bar"
			v.add_child(bar)
			_boss_box.add_child(v)
			_boss_bars[b] = v
		var pb: ProgressBar = (_boss_bars[b] as Control).get_node("Bar")
		pb.max_value = b.max_hp
		pb.value = b.hp


func _refresh_quest() -> void:
	var q: Dictionary = GS.tracked_quest()
	for c in _quest_lines.get_children():
		c.queue_free()
	if q.is_empty():
		var any_avail := false
		for qq in Data.QUESTS:
			if GS.quest_state(qq["id"]) == "available":
				any_avail = true
		_quest_title.text = "TIDAK ADA MISI AKTIF" if not GS.all_main_done() else "LEMBAH SENTOSA BEBAS"
		if any_avail:
			_quest_lines.add_child(T.label("Temui perwira bertanda ! di Posko Garuda", 16, T.TEXT_DIM))
		return
	var st := GS.quest_state(q["id"])
	_quest_title.text = String(q["title"]).to_upper()
	if st == "ready":
		_quest_lines.add_child(T.label("✔ Selesai — lapor ke %s" % String(Data.NPCS[q["giver"]]["name"]), 17, T.GREEN, T.bold_font()))
		return
	for o in q["objectives"]:
		var pr: Array = GS.objective_progress(q["id"], o)
		var txt := String(o["text"])
		if int(pr[1]) > 1:
			txt += "  (%d/%d)" % [pr[0], pr[1]]
		var l := T.label(("✔ " if pr[2] else "▸ ") + txt, 17, T.GREEN if pr[2] else T.TEXT, T.bold_font())
		_quest_lines.add_child(l)


# ------------------------------------------------------------------ events
func _on_hit_marker(kind: int) -> void:
	_hit_t = 0.28 if kind != 2 else 0.5
	_hit_kind = kind


func _on_hurt(angle: float, amount: float) -> void:
	_damage_flash = minf(_damage_flash + amount / 40.0, 0.9)
	_dmg_marks.append([angle, clampf(amount / 25.0, 0.35, 1.0), 1.4])


func _on_notify(text: String, kind: String) -> void:
	if kind == "zone":
		return       # shown as a banner instead
	var col := T.TEXT
	var sz := 17
	match kind:
		"money":
			col = Color(0.98, 0.85, 0.45)
		"quest":
			col = T.GOLD
			sz = 20
		"quest_ready":
			col = T.GREEN
			sz = 20
		"warning":
			col = Color(1.0, 0.55, 0.4)
		"info":
			col = T.BLUE
		"loot":
			col = Color(0.85, 0.9, 0.85)
	var l := T.label(text, sz, col, T.bold_font())
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT if GS.touch_mode else HORIZONTAL_ALIGNMENT_RIGHT
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(400 if GS.touch_mode else 460, 0)
	l.add_theme_constant_override("outline_size", 5)
	l.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	_notes.add_child(l)
	while _notes.get_child_count() > (3 if GS.touch_mode else 6):
		_notes.get_child(0).queue_free()
		_notes.remove_child(_notes.get_child(0))
	var tw := l.create_tween()
	l.modulate.a = 0.0
	tw.tween_property(l, "modulate:a", 1.0, 0.2)
	tw.tween_interval(4.5 if kind != "warning" else 6.5)
	tw.tween_property(l, "modulate:a", 0.0, 0.8)
	tw.tween_callback(l.queue_free)
	if kind == "quest" or kind == "quest_ready":
		Audio.play_ui("objective", -6.0)


func _on_xp(amount: int, reason: String) -> void:
	_xp_accum += amount
	_xp_pop.text = "+%d XP   %s" % [_xp_accum, reason]
	_xp_pop_t = 2.2
	_xp_pop.modulate.a = 1.0


func _on_level(lv: int) -> void:
	show_banner("NAIK TINGKAT — LEVEL %d" % lv, GS.key_hint("+1 Poin Keahlian. Buka Tab untuk meningkatkan kemampuan.",
			"+1 Poin Keahlian. Buka menu Karakter (kiri atas) untuk meningkatkan kemampuan."), Color(0.6, 0.85, 1.0))
	Audio.play_ui("levelup", -2.0)


func show_banner(text: String, sub: String, color: Color) -> void:
	_banner.text = text
	_banner.add_theme_color_override("font_color", color)
	_banner_sub.text = sub
	_banner_t = 4.0


# ------------------------------------------------------------------ drawing
func _draw_cross() -> void:
	var c := _cross.size * 0.5
	var p := player
	if p.dead:
		return
	var spread: float = p.spread_now
	var gap := 6.0 + spread * 9.0
	var len_ := 9.0
	var col := Color(1, 1, 1, 0.9)
	var sh := Color(0, 0, 0, 0.6)
	if p.aim_node is Node and (p.aim_node as Node).is_in_group("soldier") and int((p.aim_node as Node).get("team")) == 1:
		col = Color(1.0, 0.35, 0.3, 0.95)
	var wd: Dictionary = Data.WEAPONS[p.current]
	if String(p.current) == "shotgun":
		draw_arc_cross(c, gap + 6.0, col, sh)
	else:
		for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
			_cross.draw_line(c + d * gap + Vector2(1, 1), c + d * (gap + len_) + Vector2(1, 1), sh, 2.0)
			_cross.draw_line(c + d * gap, c + d * (gap + len_), col, 2.0)
	_cross.draw_circle(c, 1.6, col)
	if wd.get("explosive", false):
		_cross.draw_arc(c, gap + 14.0, 0.0, TAU, 32, Color(col.r, col.g, col.b, 0.5), 1.5)
	# reload ring
	if p.reload_t >= 0.0:
		var f: float = clampf(p.reload_t / maxf(p.reload_len, 0.01), 0.0, 1.0)
		_cross.draw_arc(c, 22.0, -PI * 0.5, -PI * 0.5 + TAU * f, 32, Color(T.GOLD.r, T.GOLD.g, T.GOLD.b, 0.9), 3.0)
	# hit marker
	if _hit_t > 0.0:
		var hc := Color(1, 1, 1, 0.95)
		if _hit_kind == 1:
			hc = Color(1.0, 0.85, 0.3)
		elif _hit_kind == 2:
			hc = Color(1.0, 0.25, 0.2)
		elif _hit_kind == 3:
			hc = Color(0.7, 0.75, 0.8)
		var a := clampf(_hit_t / 0.15, 0.0, 1.0)
		hc.a *= a
		var s := 7.0 if _hit_kind != 2 else 10.0
		for d in [Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
			_cross.draw_line(c + d * s, c + d * (s + 8.0), hc, 2.5)


func draw_arc_cross(c: Vector2, r: float, col: Color, sh: Color) -> void:
	_cross.draw_arc(c + Vector2(1, 1), r, 0.0, TAU, 40, sh, 2.0)
	_cross.draw_arc(c, r, 0.0, TAU, 40, col, 2.0)


func _draw_damage() -> void:
	var c := _dmg.size * 0.5
	for m in _dmg_marks:
		var ang: float = m[0]
		var st: float = m[1]
		var life: float = m[2]
		var a := clampf(life / 0.8, 0.0, 1.0) * st
		var dir := Vector2(sin(ang), -cos(ang))
		var r := 150.0
		var pts := PackedVector2Array()
		for i in 9:
			var t := -0.32 + 0.64 * float(i) / 8.0
			pts.append(c + dir.rotated(t) * r)
		for i in range(8, -1, -1):
			var t2 := -0.32 + 0.64 * float(i) / 8.0
			pts.append(c + dir.rotated(t2) * (r + 14.0))
		_dmg.draw_colored_polygon(pts, Color(0.95, 0.12, 0.08, 0.75 * a))


func _draw_compass() -> void:
	var w := _compass.size.x
	var h := _compass.size.y
	_compass.draw_rect(Rect2(0, 0, w, h - 16), Color(0, 0, 0, 0.35))
	var heading := wrapf(-float(player.cam_yaw), 0.0, TAU)
	var f := T.bold_font()
	var half := w * 0.5
	var span := PI * 0.5        # ±90 degrees visible
	for deg in range(0, 360, 15):
		var a := deg_to_rad(float(deg))
		var off := wrapf(a - heading, -PI, PI)
		if absf(off) > span:
			continue
		var x := half + off / span * half
		var alpha := 1.0 - absf(off) / span * 0.7
		if deg % 45 == 0:
			var names := {0: "U", 45: "TL", 90: "T", 135: "TG", 180: "S", 225: "BD", 270: "B", 315: "BL"}
			var txt: String = names[deg]
			var big := deg % 90 == 0
			var fs := 18 if big else 14
			var tw := f.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var col := T.GOLD if deg == 0 else Color(1, 1, 1)
			col.a = alpha
			_compass.draw_string(f, Vector2(x - tw * 0.5, 21), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
		else:
			_compass.draw_line(Vector2(x, 4), Vector2(x, 12), Color(1, 1, 1, alpha * 0.6), 1.5)
	_compass.draw_line(Vector2(half, 0), Vector2(half, h - 16), Color(T.GOLD.r, T.GOLD.g, T.GOLD.b, 0.9), 2.0)
	# objective bearing(s)
	for p in _minimap.objective_points():
		var v: Vector3 = p - player.global_position
		var b := atan2(v.x, -v.z)
		var off2 := wrapf(b - heading, -PI, PI)
		var x2 := half + clampf(off2 / span, -1.0, 1.0) * half
		var dist := Vector2(v.x, v.z).length()
		var pts := PackedVector2Array([Vector2(x2, h - 15), Vector2(x2 - 7, h - 25), Vector2(x2 + 7, h - 25)])
		_compass.draw_colored_polygon(pts, T.GOLD)
		var dt := "%d m" % int(dist)
		var dw := f.get_string_size(dt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13).x
		_compass.draw_string(f, Vector2(x2 - dw * 0.5, h - 1), dt, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(T.GOLD.r, T.GOLD.g, T.GOLD.b, 0.95))
