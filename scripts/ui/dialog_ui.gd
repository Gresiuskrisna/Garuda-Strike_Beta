extends Control
## Conversation window for the base staff: mission briefings and reports,
## lore topics, medical care and the way into the shop.

const T = preload("res://scripts/ui/ui_theme.gd")
const Data = preload("res://scripts/game/data.gd")

signal closed
signal open_shop
signal victory

var npc: Node = null
var player: Node = null
var _name: Label
var _role: Label
var _text: RichTextLabel
var _opts: VBoxContainer
var _greet_i := {}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = T.get_theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.color = Color(0, 0, 0, 0.25)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	var p := T.panel(Vector2(900, 0))
	p.anchor_left = 0.5
	p.anchor_right = 0.5
	p.anchor_top = 1.0
	p.anchor_bottom = 1.0
	p.offset_left = -450
	p.offset_right = 450
	p.offset_top = -60
	p.offset_bottom = -60
	p.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(p)
	var v := T.vbox(10)
	p.add_child(v)
	var hdr := T.hbox(14)
	v.add_child(hdr)
	_name = T.title("", 26, T.GOLD)
	hdr.add_child(_name)
	_role = T.label("", 17, T.TEXT_DIM, T.bold_font())
	_role.size_flags_vertical = Control.SIZE_SHRINK_END
	hdr.add_child(_role)
	v.add_child(T.sep_line())
	_text = RichTextLabel.new()
	_text.bbcode_enabled = true
	_text.fit_content = true
	_text.scroll_active = false
	_text.custom_minimum_size = Vector2(860, 60)
	_text.add_theme_font_size_override("normal_font_size", 20)
	_text.add_theme_font_size_override("bold_font_size", 20)
	v.add_child(_text)
	_opts = T.vbox(6)
	v.add_child(_opts)


func open(n: Node, pl: Node) -> void:
	npc = n
	player = pl
	_name.text = String(n.display_name).to_upper()
	_role.text = String(n.role)
	var greets: Array = Data.TALK.get(n.npc_id, {}).get("greet", ["..."])
	var gi := int(_greet_i.get(n.npc_id, 0))
	_greet_i[n.npc_id] = gi + 1
	_root(String(greets[gi % greets.size()]))
	visible = true


func _say(text: String) -> void:
	_text.text = "[i]“" + Data.for_input(text, GS.touch_mode) + "”[/i]"


func _clear() -> void:
	for c in _opts.get_children():
		c.queue_free()


func _opt(label: String, cb: Callable, accent := false) -> void:
	var b := T.button(label, cb, 860, 18)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	if accent:
		b.add_theme_color_override("font_color", T.GOLD)
	_opts.add_child(b)
	if _opts.get_child_count() == 1:
		b.call_deferred("grab_focus")


func _root(text: String) -> void:
	_say(text)
	_clear()
	var id: String = npc.npc_id
	for q in Data.QUESTS:
		if q["giver"] != id:
			continue
		var st := GS.quest_state(q["id"])
		var tag := "MISI UTAMA" if q["main"] else "MISI SAMPINGAN"
		match st:
			"available":
				_opt("▸ [%s] %s" % [tag, q["title"]], _brief.bind(q), true)
			"active":
				_opt("▸ %s (sedang berjalan)" % q["title"], _active.bind(q))
			"ready":
				_opt("✔ Laporkan: %s" % q["title"], _report.bind(q), true)
	match String(npc.npc_kind):
		"shop":
			_opt("▸ Lihat barang dagangan", func() -> void: open_shop.emit(), true)
		"medic":
			_opt("▸ Rawat lukaku", _heal, true)
	var topics: Array = Data.TALK.get(id, {}).get("topics", [])
	for tp in topics:
		_opt("▸ " + String(tp[0]), _topic.bind(tp))
	_opt("Sampai jumpa.", close)


func _back_only() -> void:
	_clear()
	_opt("Kembali", func() -> void: _root("Ada lagi?"))
	_opt("Sampai jumpa.", close)


func _topic(tp: Array) -> void:
	_say(String(tp[1]))
	_back_only()


func _brief(q: Dictionary) -> void:
	_say(String(q["brief"]))
	_clear()
	var rew := "Hadiah: %d XP, %d Kredit" % [int(q["xp"]), int(q["money"])]
	_text.append_text("\n\n[color=#%s][b]%s[/b][/color]" % [T.GOLD.to_html(false), rew])
	_opt("Siap, laksanakan! (Terima misi)", func() -> void:
		GS.accept_quest(q["id"])
		_say(String(q["active"]))
		_back_only(), true)
	_opt("Nanti dulu.", func() -> void: _root("Jangan terlalu lama, prajurit."))


func _active(q: Dictionary) -> void:
	_say(String(q["active"]))
	var objs := ""
	for o in q["objectives"]:
		var pr: Array = GS.objective_progress(q["id"], o)
		objs += "\n%s %s (%d/%d)" % ["✔" if pr[2] else "▸", o["text"], pr[0], pr[1]]
	_text.append_text("\n[color=#%s]%s[/color]" % [T.TEXT_DIM.to_html(false), objs])
	_back_only()


func _report(q: Dictionary) -> void:
	GS.turn_in(q["id"])
	_say(String(q["done"]))
	_text.append_text("\n\n[color=#%s][b]+%d XP   +%d Kredit[/b][/color]" % [T.GREEN.to_html(false), int(q["xp"]), int(q["money"])])
	Audio.play_ui("money", -4.0)
	if player:
		GS.save_game(player.global_position)
	_clear()
	if q["id"] == "m4":
		_opt("Terima kasih, Mayor.", func() -> void:
			close()
			victory.emit(), true)
		return
	_opt("Kembali", func() -> void: _root("Ada lagi?"))
	_opt("Sampai jumpa.", close)


func _heal() -> void:
	if player == null:
		return
	var hurt: bool = player.hp < player.max_hp - 1.0 or GS.armor < 50.0
	if hurt:
		player.hp = player.max_hp
		GS.health = player.hp
		GS.armor = maxf(GS.armor, 50.0)
		GS.stats_changed.emit()
		Audio.play_ui("medkit", -2.0)
		_say("Sudah. Lukamu kujahit dan rompimu kutambal. Untuk pelat baru, minta ke Kopral Dewi.")
	else:
		_say("Kau sehat walafiat. Pergilah, masih banyak yang membutuhkanmu di luar sana.")
	_back_only()


func close() -> void:
	visible = false
	if npc and is_instance_valid(npc):
		npc.end_talk()
	npc = null
	closed.emit()


func _unhandled_input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		close()
