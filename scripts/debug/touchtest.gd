extends Node
## Debug: plays through the on-screen touch controls by injecting real touch
## events (InputEventScreenTouch / ScreenDrag, several fingers at once) and
## checks that each control reaches the game.
## Run: godot --headless --fixed-fps 60 --path . -- --touch --phone --touchtest

var main: Node
var _fails := 0
var _checks := 0
var _xf := Transform2D.IDENTITY


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run()


func _run() -> void:
	while main._menu == null:
		await get_tree().process_frame
	await _frames(5)
	main._start_game()
	await _frames(8)
	var gui = main.game_ui
	var pl = main.director.player
	var tc = gui.touch
	var hud = gui.hud
	_check(GS.touch_mode, "touch mode is on")
	_check(tc != null and tc.visible, "touch overlay is shown")
	_check(not InputMap.action_has_event("fire", _mouse_left()), "no mouse button bound to fire")
	_xf = get_viewport().get_final_transform()
	var cs: Vector2 = get_viewport().get_visible_rect().size
	print("[touch] window %s, canvas %s, ui scale %.2f, controls x%.2f" % [get_tree().root.size, cs, get_tree().root.content_scale_factor, tc._k])
	pl.invulnerable = true
	pl.place(pl.global_position, pl.cam_yaw)
	await _frames(10)

	# ---- look: drag on the right half
	var yaw0: float = pl.cam_yaw
	var pitch0: float = pl.cam_pitch
	await _drag(4, Vector2(cs.x * 0.68, cs.y * 0.42), Vector2(-150, 40), 6)
	_check(absf(pl.cam_yaw - yaw0) > 0.2, "dragging on the right turns the camera (%.2f rad)" % (pl.cam_yaw - yaw0))
	_check(pl.cam_pitch < pitch0, "dragging down pitches the camera down")

	# ---- move with the floating stick, then sprint at the rim
	var p0: Vector3 = pl.global_position
	var sp := Vector2(cs.x * 0.16, cs.y * 0.72)
	_touch(1, sp, true)
	await _frames(2)
	_drag_ev(1, sp + Vector2(0, -60) * tc._k, Vector2(0, -60) * tc._k)
	for i in 45:    # physics ticks, so the distance does not depend on the frame rate
		await get_tree().physics_frame
	var walked: float = pl.global_position.distance_to(p0)
	_check(walked > 1.2, "the stick walks the player (%.1f m)" % walked)
	_check(not pl.sprinting, "a half push does not sprint")
	_drag_ev(1, sp + Vector2(0, -150) * tc._k, Vector2(0, -90) * tc._k)
	await _frames(20)
	_check(pl.sprinting, "pushing the stick to the rim sprints")
	# a second finger looks around while the first keeps running
	yaw0 = pl.cam_yaw
	await _drag(2, Vector2(cs.x * 0.75, cs.y * 0.5), Vector2(80, 0), 4)
	_check(absf(pl.cam_yaw - yaw0) > 0.1 and pl.sprinting, "look with a second finger while running")
	_touch(1, sp + Vector2(0, -150) * tc._k, false)
	await _frames(25)
	_check(not pl.sprinting and Input.get_vector("move_left", "move_right", "move_forward", "move_back") == Vector2.ZERO, "lifting the thumb stops")

	# ---- fire (hold) and fire-drag aiming
	var mag0 := int(GS.mags[pl.current])
	await _hold("fire", 24, tc)
	_check(int(GS.mags[pl.current]) < mag0, "fire button shoots (%d -> %d)" % [mag0, int(GS.mags[pl.current])])
	yaw0 = pl.cam_yaw
	var fc: Vector2 = tc._buttons["fire"]["c"]
	_touch(3, fc, true)
	await _frames(2)
	for i in 4:
		_drag_ev(3, fc + Vector2(-12.0 * (i + 1), 0), Vector2(-12, 0))
		await _frames(1)
	_touch(3, fc + Vector2(-48, 0), false)
	await _frames(3)
	_check(absf(pl.cam_yaw - yaw0) > 0.02, "dragging the fire button also aims")

	# ---- aim toggle
	await _tap("aim", tc)
	await _frames(20)
	_check(pl.ads, "aim button turns ADS on")
	await _tap("aim", tc)
	await _frames(8)
	_check(not pl.ads, "aim button again turns ADS off")

	# ---- reload
	await _frames(30)
	if int(GS.mags[pl.current]) >= GS.mag_size(pl.current):
		GS.mags[pl.current] = 3
	await _tap("reload", tc)
	await _frames(2)
	_check(pl.reload_t >= 0.0, "reload button starts a reload")
	await _frames(int(GS.reload_time(pl.current) * 60.0) + 20)

	# ---- jump and crouch
	await _frames(10)
	_touch(5, tc._buttons["jump"]["c"], true)
	await _frames(3)
	var jumped: bool = pl.velocity.y > 1.0 or not pl.is_on_floor()
	_touch(5, tc._buttons["jump"]["c"], false)
	_check(jumped, "jump button jumps")
	await _frames(70)
	await _tap("crouch", tc)
	await _frames(4)
	_check(pl.crouching, "crouch button crouches")
	await _tap("crouch", tc)
	await _frames(4)
	_check(not pl.crouching, "crouch button stands up again")

	# ---- grenade and medkit
	var g0 := GS.grenades
	await _tap("grenade", tc)
	await _frames(70)
	_check(GS.grenades == g0 - 1, "grenade button throws (%d -> %d)" % [g0, GS.grenades])
	await _frames(150)
	pl.hp = pl.max_hp * 0.5
	var m0 := GS.medkits
	var hp0: float = pl.hp
	await _tap("medkit", tc)
	await _frames(3)
	_check(GS.medkits == m0 - 1 and pl.hp > hp0, "heart button uses a medkit")

	# ---- weapon panel, shoulder
	var w0: String = pl.current
	await _tap_at((hud.weapon_rect() as Rect2).get_center())
	await _frames(30)
	_check(pl.current != w0, "tapping the weapon panel changes weapon (%s -> %s)" % [w0, pl.current])
	var s0: float = pl.shoulder
	await _tap("shoulder", tc)
	await _frames(2)
	_check(pl.shoulder == -s0, "shoulder button swaps the camera side")

	# ---- screens: map, character, pause and the Android back button
	await _tap_at((hud.minimap_rect() as Rect2).get_center())
	await _frames(3)
	_check(gui.chars.visible and gui.chars._tabs.current_tab == 3 and get_tree().paused, "minimap opens the map and pauses")
	_check(not tc.visible, "touch controls hide behind the map")
	await _back()
	_check(not gui.chars.visible and not get_tree().paused and tc.visible, "back button closes the map")
	await _tap("char", tc)
	await _frames(3)
	_check(gui.chars.visible and gui.chars._tabs.current_tab == 0, "character button opens the character screen")
	await _back()
	await _tap("pause", tc)
	await _frames(3)
	_check(gui.pause_menu != null and is_instance_valid(gui.pause_menu) and gui.pause_menu.visible, "pause button opens the pause menu")
	await _back()
	_check(gui.pause_menu == null and not get_tree().paused, "back button resumes from pause")
	await _back()
	_check(gui.pause_menu != null and is_instance_valid(gui.pause_menu), "back button in play opens the pause menu")
	await _back()

	# ---- talk to the commander with the use button
	var w = main.world
	var hx: Transform3D = w.npc_points["hendra"]
	var p1: Vector3 = hx.origin - hx.basis.z * 1.8
	var g: Vector3 = w.terrain.ground_point(p1.x, p1.z)
	var dd := hx.origin - p1
	pl.place(g + Vector3.UP * 0.2, atan2(-dd.x, -dd.z))
	await _frames(20)
	_check(tc._use_text != "", "use button appears near Mayor Hendra (%s)" % tc._use_text)
	await _tap_at(tc._use_rect.get_center())
	await _frames(4)
	_check(gui.dialog.visible, "use button opens the conversation")
	gui.dialog.close()
	await _frames(3)
	_check(tc.visible, "controls return after the conversation")

	# ---- fall, then tap to return to base
	pl.invulnerable = false
	pl.take_damage(99999.0, null, pl.global_position, "bullet")
	await _frames(10)
	_check(pl.dead, "player can fall")
	while float(pl.respawn_t) > 0.0:
		await get_tree().process_frame
	await _frames(2)
	await _tap_at(Vector2(cs.x * 0.5, cs.y * 0.5))
	await _frames(6)
	_check(not pl.dead, "a tap after falling returns to base")

	print("[touch] %d checks, %d failed" % [_checks, _fails])
	get_tree().paused = false
	get_tree().quit(1 if _fails > 0 else 0)


# ------------------------------------------------------------------ helpers
func _check(ok: bool, what: String) -> void:
	_checks += 1
	if not ok:
		_fails += 1
	print("[touch] %s  %s" % ["OK  " if ok else "FAIL", what])


func _mouse_left() -> InputEventMouseButton:
	var mb := InputEventMouseButton.new()
	mb.button_index = MOUSE_BUTTON_LEFT
	return mb


func _touch(idx: int, canvas_pos: Vector2, pressed: bool) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = idx
	ev.position = _xf * canvas_pos
	ev.pressed = pressed
	Input.parse_input_event(ev)


func _drag_ev(idx: int, canvas_pos: Vector2, canvas_rel: Vector2) -> void:
	var ev := InputEventScreenDrag.new()
	ev.index = idx
	ev.position = _xf * canvas_pos
	ev.relative = _xf.basis_xform(canvas_rel)
	Input.parse_input_event(ev)


func _drag(idx: int, from: Vector2, total: Vector2, steps: int) -> void:
	_touch(idx, from, true)
	await _frames(2)
	for i in steps:
		_drag_ev(idx, from + total * float(i + 1) / float(steps), total / float(steps))
		await _frames(1)
	_touch(idx, from + total, false)
	await _frames(2)


func _tap_at(p: Vector2) -> void:
	_touch(7, p, true)
	await _frames(3)
	_touch(7, p, false)
	await _frames(2)


func _tap(id: String, tc: Node) -> void:
	await _tap_at(tc._buttons[id]["c"])


func _hold(id: String, frames: int, tc: Node) -> void:
	var c: Vector2 = tc._buttons[id]["c"]
	_touch(6, c, true)
	await _frames(frames)
	_touch(6, c, false)
	await _frames(2)


func _back() -> void:
	get_tree().root.propagate_notification(NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(4)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
