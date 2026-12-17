extends Node
## Debug: walks through the menus and every in-game screen, saving a
## screenshot of each (run with a window: -- --uishots). Headless it only
## exercises the code paths and prints what it did.

const Data = preload("res://scripts/game/data.gd")

var main: Node
var out_dir := ProjectSettings.globalize_path("res://").path_join("../shots/")
var _headless := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_headless = DisplayServer.get_name() == "headless"
	DirAccess.make_dir_recursive_absolute(out_dir)
	_run()


func _run() -> void:
	await _frames(14)
	await _shot("ui_loading")
	while main._menu == null:
		await get_tree().process_frame
	await _frames(10)
	await _shot("ui_menu")
	main._menu._ask_difficulty()
	await _frames(3)
	await _shot("ui_difficulty")
	main._menu._diff.queue_free()
	main._open_settings(false)
	await _frames(3)
	await _shot("ui_settings")
	main._settings.close()
	await _frames(2)
	main._start_game()
	await _frames(4)
	var gui = main.game_ui
	var d = main.director
	var pl = d.player
	var w = main.world
	# in front of the base commander
	var hx: Transform3D = w.npc_points["hendra"]
	var p1: Vector3 = hx.origin - hx.basis.z * 2.4 + hx.basis.x * 0.7
	var g: Vector3 = w.terrain.ground_point(p1.x, p1.z)
	var yaw := _yaw(p1, hx.origin)
	pl.place(g + Vector3.UP * 0.2, yaw)
	pl.cam_yaw = yaw + 0.12
	pl.cam_pitch = -0.06
	await _frames(10)
	await _shot("ui_hud")
	# commander dialog → briefing → accept
	GS.talk_requested.emit(d.npcs["hendra"])
	await _frames(3)
	await _shot("ui_dialog")
	_press_option(gui.dialog, 0)
	await _frames(3)
	await _shot("ui_brief")
	_press_option(gui.dialog, 0)
	await _frames(2)
	gui.dialog.close()
	await _frames(2)
	# quartermaster shop
	GS.add_money(2400)
	GS.talk_requested.emit(d.npcs["dewi"])
	await _frames(2)
	gui._open_shop()
	await _frames(3)
	await _shot("ui_shop")
	gui.shop._tabs.current_tab = 1
	await _frames(3)
	await _shot("ui_shop_upgrades")
	gui.shop.close()
	await _frames(2)
	gui.dialog.close()
	await _frames(2)
	# character sheet tabs
	GS.add_xp(900, "uji")
	await _frames(2)
	for t in [[0, "ui_char"], [1, "ui_arms"], [2, "ui_quests"], [3, "ui_map"]]:
		gui.chars.open(int(t[0]))
		gui._refresh_mode()
		await _frames(3)
		await _shot(String(t[1]))
	gui.chars.close()
	await _frames(2)
	# pause
	gui._open_pause()
	await _frames(3)
	await _shot("ui_pause")
	gui._close_pause()
	await _frames(2)
	# HUD on the road with the compass on an objective, after some time passes
	var p2 := Vector3(-60, 0, 84)
	var g2: Vector3 = w.terrain.ground_point(p2.x, p2.z)
	var yaw2 := _yaw(p2, Vector3(8, 0, 44))
	pl.place(g2 + Vector3.UP * 0.2, yaw2)
	pl.cam_yaw = yaw2
	pl.cam_pitch = -0.04
	await _frames(12)
	await _shot("ui_hud_road")
	# death screen
	pl.take_damage(9999.0, null, pl.global_position, "bullet")
	await _frames(12)
	await _shot("ui_death")
	d.respawn_player()
	await _frames(6)
	# victory
	gui._show_victory()
	await _frames(3)
	await _shot("ui_victory")
	print("[ui] done")
	get_tree().paused = false
	get_tree().quit()


func _press_option(dlg: Node, i: int) -> void:
	var opts: Node = dlg._opts
	if opts.get_child_count() > i:
		var b := opts.get_child(i) as Button
		print("[ui] option: ", b.text)
		b.pressed.emit()


static func _yaw(a: Vector3, b: Vector3) -> float:
	var dd := b - a
	return atan2(-dd.x, -dd.z)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name_: String) -> void:
	if _headless:
		print("[ui] (headless) would save ", name_)
		return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir + name_ + ".png")
	print("[ui] saved ", name_)
