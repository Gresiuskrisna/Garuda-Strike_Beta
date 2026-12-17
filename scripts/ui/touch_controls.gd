extends Control
## On-screen controls for phones and tablets.
##
## Left thumb: a floating stick that appears where you touch; push it to the
## rim, forwards, to sprint. Right thumb: drag anywhere to look around. The
## fire button can be dragged too, so one thumb can shoot and steer the aim.
## Around the fire button sit aim (a toggle), reload, jump, crouch and
## grenade; the use button only appears when something is in reach. Top
## left: pause and the character screen. Tap the minimap for the big map,
## the weapon panel to change weapons and the heart for a medkit.
##
## Every touch is tracked by its index, so several fingers work at once.
## Buttons send InputEventAction press/release pairs, which the game reads
## exactly like keyboard input; the stick drives the movement actions with
## analog strength through Input.action_press.

const T = preload("res://scripts/ui/ui_theme.gd")

const STICK_R := 92.0
const LOOK_SENS := 2.0          ## radians of camera turn per drag over the full screen height
const USE_FONT := 18

var on_pause: Callable
var on_character: Callable
var on_map: Callable

var player: Node = null
var hud: Control = null

var _k := 1.0                   ## size of the controls: screen size x the "button size" setting
var _buttons: Dictionary = {}   ## id -> {"c": Vector2, "r": float, "action": String}
var _owner: Dictionary = {}     ## touch index -> "stick", "look", "respawn" or a button id
var _held: Dictionary = {}      ## button id -> touches holding it
var _stick_touch := -1
var _stick_origin := Vector2.ZERO
var _stick_home := Vector2.ZERO
var _stick_vec := Vector2.ZERO
var _move_sent := {"move_left": 0.0, "move_right": 0.0, "move_forward": 0.0, "move_back": 0.0}
var _sprint := false
var _sprint_wish_t := 0.0
var _aim_on := false
var _font: Font
var _use_text := ""
var _use_hold := -1.0           ## hold progress 0..1, or -1 for a simple tap
var _use_rect := Rect2()


func setup(p: Node, h: Control) -> void:
	player = p
	hud = h
	name = "TouchControls"
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = T.bold_font()
	resized.connect(_layout)
	GS.settings_changed.connect(_layout)
	player.player_died.connect(_release_all)
	_layout()


# ------------------------------------------------------------------ layout
func _layout() -> void:
	var s := size
	if s.x < 10.0 or s.y < 10.0:
		return
	var k := 1.0
	var mm := GS.short_side_mm()
	if mm > 0.0:
		# about 0.1 mm per unit keeps the phone layout's physical size on tablets
		k = clampf(0.1 / (mm / minf(s.x, s.y)), 0.7, 1.25)
	k *= clampf(float(GS.settings.get("touch_size", 1.0)), 0.6, 1.5)
	_k = k
	_buttons = {
		"fire": _b(s + Vector2(-196, -196) * k, 86.0 * k, "fire"),
		"aim": _b(s + Vector2(-372, -128) * k, 54.0 * k, "aim"),
		"reload": _b(s + Vector2(-362, -282) * k, 48.0 * k, "reload"),
		"jump": _b(s + Vector2(-66, -282) * k, 50.0 * k, "jump"),
		"crouch": _b(s + Vector2(-66, -100) * k, 48.0 * k, "crouch"),
		"grenade": _b(s + Vector2(-214, -362) * k, 44.0 * k, "grenade"),
		"pause": _b(Vector2(50, 48) * k, 34.0 * k, ""),
		"char": _b(Vector2(130, 48) * k, 34.0 * k, ""),
		# placed next to HUD panels every frame (see _place_dynamic)
		"medkit": _b(Vector2(-1000, -1000), 40.0 * k, "medkit"),
		"shoulder": _b(Vector2(-1000, -1000), 30.0 * k, "shoulder"),
	}
	_stick_home = Vector2(STICK_R * k + 70.0 * k, s.y - STICK_R * k - 70.0 * k)
	_place_dynamic()
	queue_redraw()


func _b(c: Vector2, r: float, action: String) -> Dictionary:
	return {"c": c, "r": r, "action": action}


func _place_dynamic() -> void:
	if hud == null or not hud.has_method("weapon_rect"):
		return
	var wr: Rect2 = hud.weapon_rect()
	var med: Dictionary = _buttons["medkit"]
	med["c"] = Vector2(wr.position.x - 18.0 * _k - float(med["r"]), wr.get_center().y)
	var mr: Rect2 = hud.minimap_rect()
	var sh: Dictionary = _buttons["shoulder"]
	sh["c"] = Vector2(mr.end.x - float(sh["r"]) - 2.0, mr.end.y + float(sh["r"]) + 16.0 * _k)


# ------------------------------------------------------------------ input
func _input(event: InputEvent) -> void:
	if not is_visible_in_tree() or player == null or not is_instance_valid(player):
		return
	if event is InputEventScreenTouch:
		var st := event as InputEventScreenTouch
		if st.pressed:
			_touch_down(st.index, st.position)
		else:
			_touch_up(st.index)
	elif event is InputEventScreenDrag:
		var sd := event as InputEventScreenDrag
		_touch_move(sd.index, sd.position, sd.relative)


func _touch_down(i: int, p: Vector2) -> void:
	if _owner.has(i):
		_touch_up(i)
	if player.dead:
		if _hit(p, "pause"):
			_owner[i] = "pause"
			_press("pause")
		elif float(player.respawn_t) <= 0.0:
			# any tap carries the fallen soldier back to the base
			_owner[i] = "respawn"
			_send("jump", true)
		return
	var id := _button_at(p)
	if id != "":
		_owner[i] = id
		_press(id)
		return
	if _stick_touch == -1 and p.x < size.x * 0.45 and p.y > size.y * 0.3:
		_stick_touch = i
		_owner[i] = "stick"
		var r := STICK_R * _k
		_stick_origin = Vector2(maxf(p.x, r + 8.0), minf(p.y, size.y - r - 8.0))
		_update_stick(p)
		return
	_owner[i] = "look"


func _touch_move(i: int, p: Vector2, rel: Vector2) -> void:
	var o: String = _owner.get(i, "")
	if o == "stick":
		_update_stick(p)
	elif o == "look" or o == "fire":
		if player.has_method("look_touch"):
			player.look_touch(rel / maxf(size.y, 1.0) * LOOK_SENS)


func _touch_up(i: int) -> void:
	var o: String = _owner.get(i, "")
	_owner.erase(i)
	match o:
		"", "look":
			pass
		"respawn":
			_send("jump", false)
		"stick":
			_stick_touch = -1
			_stick_vec = Vector2.ZERO
			_apply_move(false)
		_:
			_release(o)


func _button_at(p: Vector2) -> String:
	for id in _buttons:
		if id == "medkit" and not _medkit_visible():
			continue
		if _hit(p, id):
			return id
	if _use_text != "" and _use_rect.grow(10.0 * _k).has_point(p):
		return "interact"
	if hud and hud.has_method("weapon_rect") and (hud.weapon_rect() as Rect2).grow(6.0).has_point(p):
		return "weapon"
	if hud and hud.has_method("minimap_rect") and (hud.minimap_rect() as Rect2).grow(6.0).has_point(p):
		return "map"
	return ""


func _hit(p: Vector2, id: String) -> bool:
	var b: Dictionary = _buttons.get(id, {})
	if b.is_empty():
		return false
	# a little extra margin: fingers are not precise
	return p.distance_to(b["c"]) <= float(b["r"]) * 1.15 + 6.0


# ------------------------------------------------------------------ buttons
func _press(id: String) -> void:
	_held[id] = int(_held.get(id, 0)) + 1
	if int(_held[id]) > 1:
		return
	match id:
		"pause":
			if on_pause.is_valid():
				on_pause.call()
		"char":
			if on_character.is_valid():
				on_character.call()
		"map":
			if on_map.is_valid():
				on_map.call()
		"aim":
			_set_aim(not _aim_on)
		"weapon":
			_send("next_weapon", true)
		"interact":
			_send("interact", true)
		_:
			_send(String(_buttons[id]["action"]), true)
	queue_redraw()


func _release(id: String) -> void:
	var n := int(_held.get(id, 0)) - 1
	if n > 0:
		_held[id] = n
		return
	_held.erase(id)
	match id:
		"pause", "char", "map", "aim":
			pass
		"weapon":
			_send("next_weapon", false)
		"interact":
			_send("interact", false)
		_:
			if _buttons.has(id):
				_send(String(_buttons[id]["action"]), false)
	queue_redraw()


func _send(action: String, pressed: bool) -> void:
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = pressed
	ev.strength = 1.0 if pressed else 0.0
	Input.parse_input_event(ev)


func _set_aim(on: bool) -> void:
	if on == _aim_on:
		return
	_aim_on = on
	_send("aim", on)


# ------------------------------------------------------------------ stick
func _update_stick(p: Vector2) -> void:
	var r := STICK_R * _k
	var d := p - _stick_origin
	# the base follows a thumb that wanders far outside it
	if d.length() > r * 1.6:
		_stick_origin = p - d.normalized() * r * 1.6
		d = p - _stick_origin
	var raw := d / r
	_stick_vec = raw.limit_length(1.0)
	_apply_move(raw.length() >= 0.95 and _stick_vec.y < -0.72)


func _apply_move(want_sprint: bool) -> void:
	var v := _stick_vec
	_axis("move_right", maxf(v.x, 0.0))
	_axis("move_left", maxf(-v.x, 0.0))
	_axis("move_forward", maxf(-v.y, 0.0))
	_axis("move_back", maxf(v.y, 0.0))
	_sprint_wish_t = (_sprint_wish_t if want_sprint else 0.0)
	if want_sprint != _sprint:
		_sprint = want_sprint
		if want_sprint:
			Input.action_press("sprint")
		else:
			Input.action_release("sprint")


func _axis(action: String, v: float) -> void:
	if v > 0.001:
		Input.action_press(action, v)
	elif float(_move_sent[action]) > 0.0:
		Input.action_release(action)
	_move_sent[action] = v


func _release_all() -> void:
	for id in _held.keys():
		_held[id] = 1
		_release(String(id))
	_held.clear()
	for i in _owner.keys():
		if String(_owner[i]) == "respawn":
			_send("jump", false)
	_owner.clear()
	_stick_touch = -1
	_stick_vec = Vector2.ZERO
	_apply_move(false)
	_set_aim(false)
	queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		_release_all()


# ------------------------------------------------------------------ frame
func _process(delta: float) -> void:
	if not is_visible_in_tree() or player == null or not is_instance_valid(player):
		return
	_place_dynamic()
	# pushing the stick into a sprint drops the aim, as on most mobile shooters
	if _aim_on and _sprint:
		_sprint_wish_t += delta
		if _sprint_wish_t > 0.25:
			_set_aim(false)
	if player.dead and _aim_on:
		_set_aim(false)
	# the use button follows whatever the player can interact with
	_use_text = ""
	_use_hold = -1.0
	var it = player.interact_target
	if it != null and is_instance_valid(it) and not player.dead:
		_use_text = (it.get_prompt() if it.has_method("get_prompt") else "Gunakan").to_upper()
		var ht: float = float(it.get("hold_time")) if it.get("hold_time") != null else 0.0
		if ht > 0.0:
			_use_hold = clampf(float(player.interact_hold) / ht, 0.0, 1.0)
			_use_text = "TAHAN: " + _use_text
	elif _held.has("interact"):
		_held.erase("interact")
		_send("interact", false)
	if _use_text != "":
		var tw := _font.get_string_size(_use_text, HORIZONTAL_ALIGNMENT_LEFT, -1, USE_FONT).x
		var w := clampf(tw + 64.0 * _k, 150.0 * _k, 460.0 * _k)
		var h := 64.0 * _k
		_use_rect = Rect2(size.x - 440.0 * _k - w, size.y - 252.0 * _k - h * 0.5, w, h)
	queue_redraw()


func _medkit_visible() -> bool:
	return hud != null and hud.has_method("weapon_rect")


# ------------------------------------------------------------------ drawing
func _draw() -> void:
	if player == null or not is_instance_valid(player):
		return
	var dead: bool = player.dead
	if dead:
		_draw_button("pause")
		return
	_draw_stick()
	for id in _buttons:
		if id == "medkit" and not _medkit_visible():
			continue
		_draw_button(String(id))
	if _use_text != "":
		_draw_use()


func _draw_stick() -> void:
	var r := STICK_R * _k
	var active := _stick_touch >= 0
	var o := _stick_origin if active else _stick_home
	var a := 1.0 if active else 0.5
	draw_circle(o, r, Color(0.0, 0.02, 0.0, 0.26 * a))
	draw_arc(o, r, 0.0, TAU, 56, Color(1, 1, 1, 0.3 * a), 2.5 * _k, true)
	# rim marker for the sprint zone
	draw_arc(o, r, -PI * 0.5 - 0.75, -PI * 0.5 + 0.75, 16, Color(T.GOLD.r, T.GOLD.g, T.GOLD.b, (0.85 if _sprint else 0.35) * a), 4.0 * _k, true)
	var kp := o + _stick_vec * r
	var kc := T.GOLD if _sprint else Color(1, 1, 1)
	draw_circle(kp, r * 0.42, Color(kc.r, kc.g, kc.b, 0.42 * a))
	draw_arc(kp, r * 0.42, 0.0, TAU, 32, Color(kc.r, kc.g, kc.b, 0.75 * a), 2.0 * _k, true)
	if _sprint:
		_text(o + Vector2(0, -r - 14.0 * _k), "LARI", 18, T.GOLD)
	elif not active:
		_text(o + Vector2(0, 7.0 * _k), "GERAK", 15, Color(1, 1, 1, 0.45))


func _draw_button(id: String) -> void:
	var b: Dictionary = _buttons[id]
	var c: Vector2 = b["c"]
	var r: float = b["r"]
	var on := _held.has(id) or (id == "aim" and _aim_on)
	var fill := Color(0.02, 0.03, 0.02, 0.36)
	var ring := Color(1, 1, 1, 0.34)
	if id == "fire":
		ring = Color(1.0, 0.55, 0.42, 0.6)
	if on:
		fill = Color(T.GOLD.r, T.GOLD.g, T.GOLD.b, 0.42)
		ring = T.GOLD
	var icon := Color(1, 1, 1, 0.92)
	var empty := (id == "grenade" and GS.grenades <= 0) or (id == "medkit" and GS.medkits <= 0)
	if empty:
		icon.a = 0.35
		ring.a *= 0.6
	draw_circle(c, r, fill)
	draw_arc(c, r, 0.0, TAU, 48, ring, 2.5 * _k, true)
	_icon(id, c, r, icon)
	if id == "grenade":
		_badge(c, r, str(GS.grenades))
	elif id == "medkit":
		_badge(c, r, str(GS.medkits))


func _draw_use() -> void:
	var fs := USE_FONT
	var h := _use_rect.size.y
	var on := _held.has("interact")
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(T.GOLD.r * 0.35, T.GOLD.g * 0.32, T.GOLD.b * 0.2, 0.78) if not on else Color(T.GOLD.r, T.GOLD.g, T.GOLD.b, 0.55)
	bg.border_color = T.GOLD
	bg.set_border_width_all(int(maxf(2.0 * _k, 2.0)))
	bg.set_corner_radius_all(int(h * 0.5))
	bg.anti_aliasing = true
	draw_style_box(bg, _use_rect)
	if _use_hold > 0.0:
		var pr := Rect2(_use_rect.position, Vector2(_use_rect.size.x * _use_hold, _use_rect.size.y))
		var fill := StyleBoxFlat.new()
		fill.bg_color = Color(T.GOLD.r, T.GOLD.g, T.GOLD.b, 0.55)
		fill.set_corner_radius_all(int(h * 0.5))
		draw_style_box(fill, pr)
	# hand-ish marker: a filled diamond
	var mc := Vector2(_use_rect.position.x + 26.0 * _k, _use_rect.get_center().y)
	var d := 9.0 * _k
	draw_colored_polygon(PackedVector2Array([mc + Vector2(0, -d), mc + Vector2(d, 0), mc + Vector2(0, d), mc + Vector2(-d, 0)]), T.GOLD if not on else Color(1, 1, 1))
	var avail := _use_rect.size.x - 52.0 * _k
	draw_string(_font, Vector2(_use_rect.position.x + 44.0 * _k, _use_rect.get_center().y + fs * 0.36), _use_text,
			HORIZONTAL_ALIGNMENT_CENTER, avail, fs, Color(1, 1, 1), TextServer.JUSTIFICATION_NONE)


func _badge(c: Vector2, r: float, txt: String) -> void:
	var bc := c + Vector2(r * 0.7, r * 0.66)
	var br := maxf(r * 0.36, 12.0)
	draw_circle(bc, br, Color(0.08, 0.08, 0.07, 0.92))
	draw_arc(bc, br, 0.0, TAU, 24, Color(T.GOLD.r, T.GOLD.g, T.GOLD.b, 0.8), 1.5, true)
	_text(bc + Vector2(0, br * 0.42), txt, int(br * 1.15), Color(1, 1, 1))


func _text(pos: Vector2, txt: String, fs: int, col: Color) -> void:
	var w := _font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	draw_string_outline(_font, Vector2(pos.x - w * 0.5, pos.y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.55))
	draw_string(_font, Vector2(pos.x - w * 0.5, pos.y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _icon(id: String, c: Vector2, r: float, col: Color) -> void:
	var lw := maxf(r * 0.075, 2.5)
	match id:
		"fire":
			# a cartridge pointing up
			var w := r * 0.2
			var top := c.y - r * 0.56
			var base := c.y + r * 0.44
			draw_rect(Rect2(c.x - w, c.y - r * 0.08, w * 2.0, base - (c.y - r * 0.08) - r * 0.08), col)
			draw_rect(Rect2(c.x - w * 1.2, base - r * 0.1, w * 2.4, r * 0.12), col)
			draw_colored_polygon(PackedVector2Array([
				Vector2(c.x - w, c.y - r * 0.12), Vector2(c.x - w * 0.82, c.y - r * 0.36),
				Vector2(c.x - w * 0.4, top + r * 0.04), Vector2(c.x, top), Vector2(c.x + w * 0.4, top + r * 0.04),
				Vector2(c.x + w * 0.82, c.y - r * 0.36), Vector2(c.x + w, c.y - r * 0.12)]), col)
		"aim":
			draw_arc(c, r * 0.4, 0.0, TAU, 32, col, lw, true)
			for d in [Vector2.RIGHT, Vector2.LEFT, Vector2.UP, Vector2.DOWN]:
				draw_line(c + d * r * 0.2, c + d * r * 0.58, col, lw, true)
			draw_circle(c, lw * 0.7, col)
		"reload":
			var a0 := deg_to_rad(-40.0)
			var a1 := deg_to_rad(230.0)
			draw_arc(c, r * 0.4, a0, a1, 28, col, lw * 1.2, true)
			var tip := c + Vector2(cos(a0), sin(a0)) * r * 0.4
			var tang := Vector2(-sin(a0), cos(a0))      # direction of travel at the arc start, reversed
			var nrm := Vector2(cos(a0), sin(a0))
			draw_colored_polygon(PackedVector2Array([tip - tang * r * 0.2, tip + nrm * r * 0.16, tip - nrm * r * 0.16]), col)
		"jump":
			for dy in [0.08, -0.22]:
				draw_polyline(PackedVector2Array([c + Vector2(-0.32, dy + 0.16) * r, c + Vector2(0.0, dy - 0.12) * r, c + Vector2(0.32, dy + 0.16) * r]), col, lw * 1.2, true)
		"crouch":
			draw_polyline(PackedVector2Array([c + Vector2(-0.32, -0.24) * r, c + Vector2(0.0, 0.04) * r, c + Vector2(0.32, -0.24) * r]), col, lw * 1.2, true)
			draw_line(c + Vector2(-0.36, 0.28) * r, c + Vector2(0.36, 0.28) * r, col, lw * 1.2, true)
		"grenade":
			draw_circle(c + Vector2(0, 0.1) * r, r * 0.32, col)
			draw_rect(Rect2(c + Vector2(-0.12, -0.42) * r, Vector2(0.24, 0.2) * r), col)
			draw_line(c + Vector2(0.1, -0.36) * r, c + Vector2(0.34, -0.12) * r, col, lw, true)
			draw_arc(c + Vector2(-0.26, -0.36) * r, r * 0.11, 0.0, TAU, 16, col, lw * 0.8, true)
		"medkit":
			var hc := Color(1.0, 0.42, 0.4, col.a)
			draw_circle(c + Vector2(-0.16, -0.08) * r, r * 0.2, hc)
			draw_circle(c + Vector2(0.16, -0.08) * r, r * 0.2, hc)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-0.345, 0.0) * r, c + Vector2(0.345, 0.0) * r, c + Vector2(0.0, 0.38) * r]), hc)
		"shoulder":
			draw_line(c + Vector2(-0.34, -0.13) * r, c + Vector2(0.3, -0.13) * r, col, lw, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(0.42, -0.13) * r, c + Vector2(0.22, -0.28) * r, c + Vector2(0.22, 0.02) * r]), col)
			draw_line(c + Vector2(0.34, 0.15) * r, c + Vector2(-0.3, 0.15) * r, col, lw, true)
			draw_colored_polygon(PackedVector2Array([c + Vector2(-0.42, 0.15) * r, c + Vector2(-0.22, 0.0) * r, c + Vector2(-0.22, 0.3) * r]), col)
		"pause":
			draw_rect(Rect2(c + Vector2(-0.24, -0.3) * r, Vector2(0.16, 0.6) * r), col)
			draw_rect(Rect2(c + Vector2(0.08, -0.3) * r, Vector2(0.16, 0.6) * r), col)
		"char":
			draw_circle(c + Vector2(0, -0.18) * r, r * 0.17, col)
			var pts := PackedVector2Array()
			for i in 13:
				var a := PI + PI * float(i) / 12.0
				pts.append(c + Vector2(0, 0.36) * r + Vector2(cos(a), sin(a)) * r * 0.34)
			draw_colored_polygon(pts, col)
