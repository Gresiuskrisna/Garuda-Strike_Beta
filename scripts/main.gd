extends Node3D
## Entry point: builds the battlefield behind a loading screen, shows the
## main menu over a slow cinematic flight, then starts a play session.
## Debug switches (after "--" on the command line): --test, --shots,
## --rigtest, --playtest, --gameshots, --uishots, --savetest, --touchtest,
## --perftest. --touch, --phone and --lite fake a phone on a PC.

const World = preload("res://scripts/world/world.gd")
const Director = preload("res://scripts/game/director.gd")
const GameUI = preload("res://scripts/ui/game_ui.gd")
const Menus = preload("res://scripts/ui/menus.gd")
const Settings = preload("res://scripts/ui/settings_panel.gd")

var world: World
var director: Node
var game_ui: CanvasLayer
var ui: CanvasLayer
var menu_cam: Camera3D
var _menu: Control
var _settings: Control
var _cam_t := 0.0


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if args.has("--rigtest"):
		add_child(load("res://scripts/debug/rigtest.gd").new())
		return
	if args.has("--test") or args.has("--shots") or args.has("--playtest") or args.has("--gameshots"):
		_debug_boot(args)
		return
	for flag in ["--uishots", "--savetest", "--touchtest", "--perftest"]:
		if args.has(flag):
			var u = load("res://scripts/debug/%s.gd" % flag.substr(2)).new()
			u.main = self
			add_child(u)
	_boot()


# ------------------------------------------------------------------ normal flow
func _boot() -> void:
	GS.in_game = false          # no play time is counted while loading
	ui = CanvasLayer.new()
	ui.layer = 10
	ui.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(ui)
	var loading := Menus.Loading.new()
	ui.add_child(loading)
	var mode := GS.pending_start
	GS.pending_start = ""
	if mode == "load" and GS.load_game():
		pass
	else:
		GS.new_game()
		if mode == "load":
			mode = "new"
	Audio.play_music("music_menu", 1.0, -6.0)
	world = World.new()
	add_child(world)
	await world.build(loading.set_progress)
	GS.settings_changed.connect(_on_settings_changed)
	# a short beat so shaders compile behind the loading screen
	menu_cam = Camera3D.new()
	menu_cam.far = 1600.0
	menu_cam.fov = 60.0
	add_child(menu_cam)
	menu_cam.current = true
	_update_menu_cam(0.0)
	for i in 3:
		await get_tree().process_frame
	loading.queue_free()
	if mode == "new" or mode == "load":
		_start_game()
	else:
		_show_menu()


func _show_menu() -> void:
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	_menu = Menus.MainMenu.new()
	_menu.on_continue = func() -> void:
		GS.pending_start = "load"
		get_tree().reload_current_scene()
	_menu.on_new = func() -> void: _start_game()
	_menu.on_settings = func() -> void: _open_settings(false)
	_menu.on_controls = func() -> void: _open_settings(true)
	_menu.on_quit = func() -> void: get_tree().quit()
	_menu.build()
	ui.add_child(_menu)
	var fade := ColorRect.new()
	fade.color = Color(0, 0, 0, 1)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(fade)
	fade.create_tween().tween_property(fade, "color:a", 0.0, 1.6)
	get_tree().create_timer(1.7).timeout.connect(fade.queue_free)


func _open_settings(controls: bool) -> void:
	if _settings == null:
		_settings = Settings.new()
		ui.add_child(_settings)
		_settings.closed.connect(func() -> void:
			if _menu:
				_menu.visible = true)
	if _menu:
		_menu.visible = false
	_settings.open(controls)


func _start_game() -> void:
	if _menu:
		_menu.queue_free()
		_menu = null
	GS.in_game = true
	director = Director.new()
	director.name = "Director"
	add_child(director)
	director.start(world)
	if menu_cam:
		menu_cam.queue_free()
		menu_cam = null
	game_ui = GameUI.new()
	add_child(game_ui)
	game_ui.setup(world, director)
	game_ui.want_menu.connect(_to_menu)
	game_ui.want_load.connect(func() -> void:
		get_tree().paused = false
		GS.pending_start = "load"
		get_tree().reload_current_scene())
	game_ui.want_quit.connect(func() -> void: get_tree().quit())
	# fade in from black
	var fade := ColorRect.new()
	fade.color = Color(0, 0, 0, 1)
	fade.set_anchors_preset(Control.PRESET_FULL_RECT)
	fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(fade)
	fade.create_tween().tween_property(fade, "color:a", 0.0, 1.2)
	get_tree().create_timer(1.3).timeout.connect(fade.queue_free)
	if not GS.has_saved_pos:
		GS.notify.emit("Temui Mayor Hendra (tanda !) di pos komando untuk menerima misi.", "quest")


func _to_menu() -> void:
	get_tree().paused = false
	GS.in_game = false
	GS.pending_start = ""
	get_tree().reload_current_scene()


func _notification(what: int) -> void:
	# Android back button on the main menu closes the settings panel
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not GS.in_game and _settings and _settings.visible:
		_settings.close()


func _on_settings_changed() -> void:
	if world:
		world.apply_quality(int(GS.settings.get("quality", 2)))


func _process(delta: float) -> void:
	if menu_cam and is_instance_valid(menu_cam):
		_cam_t += delta
		_update_menu_cam(delta)


func _update_menu_cam(_delta: float) -> void:
	## Slow aerial drift over the valley, looking toward the village and
	## the fortress beyond the river.
	var a := 2.3 + _cam_t * 0.018
	var r := 150.0
	var p := Vector3(cos(a) * r, 0.0, sin(a) * r)
	var g: float = world.terrain.height_at(p.x, p.z)
	p.y = maxf(g, 6.0) + 34.0 + sin(_cam_t * 0.07) * 6.0
	var look := Vector3(sin(_cam_t * 0.05) * 30.0, 8.0, 20.0 + cos(_cam_t * 0.04) * 30.0)
	menu_cam.global_position = p
	menu_cam.look_at(look, Vector3.UP)


# ------------------------------------------------------------------ debug harnesses
func _debug_boot(args: PackedStringArray) -> void:
	var t0 := Time.get_ticks_msec()
	world = World.new()
	add_child(world)
	await world.build(func(p: float, s: String) -> void: print("[load] %d%% %s (%d ms)" % [int(p * 100), s, Time.get_ticks_msec() - t0]))
	print("world built in ", Time.get_ticks_msec() - t0, " ms")
	if args.has("--test"):
		_report()
		get_tree().quit()
		return
	if args.has("--playtest") or args.has("--gameshots"):
		var pt = load("res://scripts/debug/playtest.gd").new()
		add_child(pt)
		pt.run(world, args.has("--gameshots"))
		return
	if args.has("--shots"):
		var s = load("res://scripts/debug/autoshot.gd").new()
		add_child(s)
		s.run(world)


func _report() -> void:
	var counts := {}
	_count(world, counts)
	print("nodes: ", counts)
	print("guards: ", world.guard_points.keys().map(func(k): return "%s=%d" % [k, world.guard_points[k].size()]))
	print("snipers: ", world.sniper_points.keys().map(func(k): return "%s=%d" % [k, world.sniper_points[k].size()]))
	print("npcs: ", world.npc_points.keys())
	for target in ["village", "checkpoint", "radio", "depot", "hq"]:
		var to: Vector3 = world.zone_center(target)
		var path: PackedVector3Array = world.find_path(world.spawn_point, to)
		var L := 0.0
		for i in range(1, path.size()):
			L += path[i - 1].distance_to(path[i])
		var end_err := path[path.size() - 1].distance_to(to) if path.size() > 0 else -1.0
		print("nav base->%s: %d pts, length %.0f m, end error %.1f m" % [target, path.size(), L, end_err])
	if OS.get_cmdline_user_args().has("--navimg"):
		load("res://scripts/debug/navdebug.gd").run(world, "/tmp/nav.png")


func _count(n: Node, counts: Dictionary) -> void:
	var c := n.get_class()
	counts[c] = int(counts.get(c, 0)) + 1
	for ch in n.get_children():
		_count(ch, counts)
