extends CanvasLayer
## Owns every in-game screen (HUD, dialog, shop, character sheet, pause,
## settings, victory) and decides when the game is paused and the mouse is
## free.

const T = preload("res://scripts/ui/ui_theme.gd")
const HUD = preload("res://scripts/ui/hud.gd")
const DialogUI = preload("res://scripts/ui/dialog_ui.gd")
const ShopUI = preload("res://scripts/ui/shop_ui.gd")
const CharScreen = preload("res://scripts/ui/character_screen.gd")
const Settings = preload("res://scripts/ui/settings_panel.gd")
const Menus = preload("res://scripts/ui/menus.gd")
const TouchControls = preload("res://scripts/ui/touch_controls.gd")

signal want_menu
signal want_load
signal want_quit

var world: Node
var director: Node
var player: Node
var hud: Control
var dialog: Control
var shop: Control
var chars: Control
var settings: Control
var pause_menu: Control
var victory: Control
var touch: Control
var _victory_shown := false


func setup(w: Node, d: Node) -> void:
	world = w
	director = d
	player = d.player
	layer = 5
	process_mode = Node.PROCESS_MODE_ALWAYS
	hud = HUD.new()
	hud.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(hud)
	hud.setup(w, d)
	if GS.touch_mode:
		touch = TouchControls.new()
		add_child(touch)
		touch.setup(player, hud)
		touch.on_pause = _open_pause
		touch.on_character = func() -> void: _open_chars(0)
		touch.on_map = func() -> void: _open_chars(3)
	dialog = DialogUI.new()
	dialog.visible = false
	add_child(dialog)
	dialog.closed.connect(_refresh_mode)
	dialog.open_shop.connect(_open_shop)
	dialog.victory.connect(_show_victory)
	shop = ShopUI.new()
	shop.visible = false
	add_child(shop)
	shop.closed.connect(_on_shop_closed)
	chars = CharScreen.new()
	chars.visible = false
	add_child(chars)
	chars.setup(w, d)
	chars.closed.connect(_refresh_mode)
	settings = Settings.new()
	settings.visible = false
	add_child(settings)
	settings.closed.connect(_on_settings_closed)
	GS.talk_requested.connect(_on_talk)
	_refresh_mode()


func any_open() -> bool:
	for c in [dialog, shop, chars, settings, pause_menu, victory]:
		if c != null and is_instance_valid(c) and c.visible:
			return true
	return false


func _refresh_mode() -> void:
	var open := any_open()
	get_tree().paused = open
	if player and is_instance_valid(player):
		player.input_enabled = not open
		if not open:
			player._fire_cd = maxf(player._fire_cd, 0.3)
	# touch screens never capture the pointer: every touch is also a click
	if not GS.touch_mode:
		Input.mouse_mode = Input.MOUSE_MODE_VISIBLE if open else Input.MOUSE_MODE_CAPTURED
	# full-screen panels and conversations hide the HUD; the pause menu keeps it
	hud.visible = not (chars.visible or dialog.visible or shop.visible or (victory != null and victory.visible))
	if touch:
		touch.visible = hud.visible and not open


func _unhandled_input(event: InputEvent) -> void:
	if player == null or not is_instance_valid(player):
		return
	if event.is_action_pressed("pause"):
		if not any_open():
			get_viewport().set_input_as_handled()
			_open_pause()
		return
	if any_open() or player.dead:
		return
	if event.is_action_pressed("inventory"):
		get_viewport().set_input_as_handled()
		_open_chars(0)
	elif event.is_action_pressed("map"):
		get_viewport().set_input_as_handled()
		_open_chars(3)


func _open_chars(tab: int) -> void:
	if any_open() or player == null or player.dead:
		return
	chars.open(tab)
	Audio.play_ui("ui_click")
	_refresh_mode()


func _notification(what: int) -> void:
	# alt-tab, a lost window or a phone call: drop into the pause menu instead of firing
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and player and not any_open() and GS.in_game:
		_open_pause()
	elif what == NOTIFICATION_APPLICATION_PAUSED and player and GS.in_game:
		# Android may close a backgrounded app without warning: keep the progress
		if not player.dead and GS.touch_mode:
			GS.save_game(player.global_position)
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST and GS.in_game:
		# the Android back button behaves like Esc: close the open panel or pause
		_send_action("pause")


func _send_action(action: String) -> void:
	for pressed in [true, false]:
		var ev := InputEventAction.new()
		ev.action = action
		ev.pressed = pressed
		Input.parse_input_event(ev)


func _on_talk(npc: Node) -> void:
	dialog.open(npc, player)
	_refresh_mode()


func _open_shop() -> void:
	dialog.visible = false
	shop.open()
	_refresh_mode()


func _on_shop_closed() -> void:
	if dialog.npc != null:
		dialog.visible = true
		dialog._root("Ada lagi yang kau perlukan?")
	_refresh_mode()


func _open_pause() -> void:
	if pause_menu and is_instance_valid(pause_menu):
		pause_menu.queue_free()
	var pm := Menus.PauseMenu.new()
	pm.on_resume = func() -> void: _close_pause()
	pm.on_save = func() -> void:
		if player.dead:
			pm.set_status("Tidak bisa menyimpan saat gugur.", false)
		elif GS.save_game(player.global_position):
			pm.set_status("Permainan tersimpan.")
		else:
			pm.set_status("Gagal menyimpan.", false)
	pm.on_load = func() -> void: want_load.emit()
	pm.on_settings = func() -> void:
		pm.visible = false
		settings.open(false)
	pm.on_controls = func() -> void:
		pm.visible = false
		settings.open(true)
	pm.on_menu = func() -> void: want_menu.emit()
	pm.on_quit = func() -> void: want_quit.emit()
	pm.build()
	add_child(pm)
	pause_menu = pm
	Audio.play_ui("ui_click")
	_refresh_mode()


func _close_pause() -> void:
	if pause_menu and is_instance_valid(pause_menu):
		pause_menu.queue_free()
		pause_menu.visible = false
	pause_menu = null
	_refresh_mode()


func _on_settings_closed() -> void:
	if pause_menu and is_instance_valid(pause_menu):
		pause_menu.visible = true
	_refresh_mode()


func _show_victory() -> void:
	if _victory_shown:
		return
	_victory_shown = true
	var v := Menus.Victory.new()
	v.on_continue = func() -> void:
		v.visible = false
		v.queue_free()
		victory = null
		_refresh_mode()
	v.on_menu = func() -> void: want_menu.emit()
	v.build()
	add_child(v)
	victory = v
	Audio.play_sting("sting_victory")
	_refresh_mode()


func _input(event: InputEvent) -> void:
	# the pause menu itself closes on Esc
	if pause_menu and is_instance_valid(pause_menu) and pause_menu.visible and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_close_pause()
