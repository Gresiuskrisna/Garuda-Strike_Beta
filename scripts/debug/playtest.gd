extends Node
## Debug harness: starts a session with the director and drives a few
## scripted situations, printing what the AI does. Used headless (--playtest)
## and with a window for gameplay screenshots (--gameshots).

const Director = preload("res://scripts/game/director.gd")
const SoldierAI = preload("res://scripts/actors/soldier_ai.gd")

var world: Node
var director: Node
var out_dir := ProjectSettings.globalize_path("res://").path_join("../shots/")


func run(w: Node, with_shots: bool) -> void:
	world = w
	GS.new_game()
	GS.in_game = true
	director = Director.new()
	add_child(director)
	director.start(world)
	var pl: Node3D = director.player
	if with_shots:
		DirAccess.make_dir_recursive_absolute(out_dir)
		var gui = load("res://scripts/ui/game_ui.gd").new()
		add_child(gui)
		gui.setup(world, director)
	pl.input_enabled = false
	await _frames(30)
	_report_counts()
	if with_shots:
		await _run_shots(pl)
	else:
		await _run_sim(pl)
	print("[pt] done")
	get_tree().quit()


func _run_sim(pl: Node3D) -> void:
	_teleport(pl, Vector3(-30, 0, 62), _yaw(Vector3(-30, 0, 62), Vector3(8, 0, 44)))
	await _frames(20)
	var t0 := Time.get_ticks_msec()
	for i in 900:
		await get_tree().physics_frame
		if i % 150 == 0:
			_report_ai(pl)
		if i == 300:
			_teleport(pl, Vector3(-8, 0, 52), _yaw(Vector3(-8, 0, 52), Vector3(8, 0, 44)))
	print("[pt] 900 physics frames in %d ms" % (Time.get_ticks_msec() - t0))
	print("[pt] player hp %.0f dead=%s kills=%d" % [pl.hp, pl.dead, int(GS.counters.get("kills", 0))])
	for s in director.enemies.get("checkpoint", []):
		if is_instance_valid(s) and not s.dead:
			s.take_damage(9999.0, pl, s.global_position, "bullet")
	await _frames(10)
	print("[pt] checkpoint cleared=%s alive=%d" % [GS.has_flag("cleared_checkpoint"), int(GS.counters.get("alive_checkpoint", -1))])
	print("[pt] money=%d xp=%d level=%d pickups=%d" % [GS.money, GS.xp, GS.level, get_tree().get_nodes_in_group("pickup").size()])
	# tank and colonel against a living player
	var tk = director.tank
	if tk:
		var tp: Vector3 = tk.global_position
		var at := tp + Vector3(-45, 0, 6)
		pl.respawn(world.terrain.ground_point(at.x, at.z) + Vector3.UP * 0.2, _yaw(at, tp))
		var shells := 0
		for i in 600:
			await get_tree().physics_frame
			for r in FX.root.get_children():
				if r.get("shell") == true and not r.has_meta("seen"):
					r.set_meta("seen", true)
					shells += 1
		print("[pt] tank active=%s target=%s shells=%d player hp=%.0f dead=%s" % [tk.active, tk._target, shells, pl.hp, pl.dead])
		tk.take_damage(5000.0, pl, tk.global_position, "explosion")
		await _frames(5)
		print("[pt] tank dead=%s flag=%s" % [tk.dead, GS.has_flag("tank_destroyed")])
	var col = director.colonel
	if col:
		print("[pt] colonel state=%d hp=%.0f" % [col.state, col.hp])
		col.take_damage(5000.0, pl, col.global_position, "bullet")
		await _frames(5)
		print("[pt] colonel dead=%s flag=%s quest m4 objectives: %s" % [col.dead, GS.has_flag("colonel_dead"), GS.objective_progress("m4", Data.quest("m4")["objectives"][1])])


func _run_shots(pl: Node3D) -> void:
	pl.invulnerable = true
	# 1) talking distance to the base commander
	var hx: Transform3D = world.npc_points["hendra"]
	var hf := -hx.basis.z
	var p1 := hx.origin + hf * 2.3 + hx.basis.x * 0.7
	await _shot("g_npc", pl, p1, _yaw(p1, hx.origin) + 0.2, -0.05, 60)
	# 2) squad on the road out of the base, the two allies just ahead
	var p2 := Vector3(-82, 0, 90)
	var y2 := _yaw(p2, Vector3(-45, 0, 74))
	_teleport(pl, p2, y2)
	var fwd := -Basis(Vector3.UP, y2).z
	var rgt := Basis(Vector3.UP, y2).x
	var k := 0
	for a in director.squad:
		if is_instance_valid(a) and not a.dead:
			var ap: Vector3 = p2 + fwd * (5.0 + 2.0 * k) + rgt * (2.2 if k == 0 else -2.4)
			a.global_position = world.terrain.ground_point(ap.x, ap.z) + Vector3.UP * 0.2
			a.velocity = Vector3.ZERO
			k += 1
	await _shot("g_squad", pl, p2, y2, -0.08, 12, false)
	# 3) engaging the village
	var p3 := Vector3(-26, 0, 60)
	_teleport(pl, p3, _yaw(p3, Vector3(8, 0, 44)))
	await _frames(150)
	pl.ads = true
	await _shot("g_village", pl, p3, _yaw(p3, Vector3(8, 0, 44)), -0.03, 30, false)
	pl.ads = false
	# 4) the tank in the fortress courtyard
	var tk = director.tank
	if tk:
		var tp: Vector3 = tk.global_position
		var p4 := tp + Vector3(-34, 0, 10)
		await _shot("g_tank", pl, p4, _yaw(p4, tp), -0.02, 60)
	# 5) depot from the bridge side
	var p5 := Vector3(92, 0, 66)
	await _shot("g_depot", pl, p5, _yaw(p5, Vector3(128, 0, 64)), -0.05, 60)


func _report_counts() -> void:
	var tot := 0
	for z in director.enemies:
		print("[pt] zone %s: %d enemies" % [z, director.enemies[z].size()])
		tot += director.enemies[z].size()
	print("[pt] total enemies %d, squad %d, guards %d, npcs %d" % [tot, director.squad.size(), director.friendly_guards.size(), director.npcs.size()])


func _report_ai(pl: Node3D) -> void:
	var states := {}
	var names := ["IDLE", "ALERT", "COMBAT", "SEARCH", "RETURN", "FOLLOW"]
	for n in get_tree().get_nodes_in_group("ai"):
		if n.dead:
			continue
		var k: String = ("T%d_" % n.team) + names[n.state]
		states[k] = int(states.get(k, 0)) + 1
	var sq := []
	for a in director.squad:
		if is_instance_valid(a):
			sq.append("%.1fm/%s" % [a.global_position.distance_to(pl.global_position), names[a.state]])
	print("[pt] states %s | player hp %.0f | squad %s | kills %d" % [states, pl.hp, sq, int(GS.counters.get("kills", 0)) + int(GS.counters.get("kills_squad", 0))])


func _teleport(pl: Node3D, p: Vector3, yaw: float) -> void:
	var g: Vector3 = world.terrain.ground_point(p.x, p.z)
	pl.place(g + Vector3.UP * 0.2, yaw)


static func _yaw(a: Vector3, b: Vector3) -> float:
	var d := b - a
	return atan2(-d.x, -d.z)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _shot(name_: String, pl: Node3D, at: Vector3, yaw: float, pitch: float, wait: int, move := true) -> void:
	if move:
		_teleport(pl, at, yaw)
	pl.cam_yaw = yaw
	pl.cam_pitch = pitch
	var t0 := Time.get_ticks_msec()
	await _frames(wait)
	var fps := float(wait) / maxf((Time.get_ticks_msec() - t0) / 1000.0, 0.001)
	var img := get_viewport().get_texture().get_image()
	img.save_png(out_dir + name_ + ".png")
	print("[pt] saved %s (%.1f fps)" % [name_, fps])


const Data = preload("res://scripts/game/data.gd")
