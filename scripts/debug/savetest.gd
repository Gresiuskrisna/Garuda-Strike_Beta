extends Node
## Debug: save/load round trip through real scene reloads (-- --savetest,
## works headless). Phase 1 plays a little and saves; phase 2 checks the
## restored state, then saves inside an enemy-held zone; phase 3 checks that
## loading that save starts the player at the base instead.

var main: Node
var _fails := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_run()


func _run() -> void:
	var phase := int(GS.get_meta("savetest_phase", 1))
	print("[save] phase ", phase)
	if phase == 1:
		while main._menu == null:
			await get_tree().process_frame
		main._start_game()
	else:
		while main.director == null:
			await get_tree().process_frame
	await _frames(20)
	var d = main.director
	var pl = d.player
	var w = main.world
	match phase:
		1:
			GS.accept_quest("m1")
			for s in d.enemies.get("checkpoint", []):
				if is_instance_valid(s) and not s.dead:
					s.take_damage(9999.0, pl, s.global_position, "bullet")
			await _frames(10)
			GS.add_money(500)
			var p: Vector3 = w.terrain.ground_point(-60.0, 84.0) + Vector3.UP * 0.2
			pl.place(p, 0.0)
			await _frames(5)
			GS.set_meta("savetest_money", GS.money)
			GS.set_meta("savetest_pos", pl.global_position)
			_check("save written", GS.save_game(pl.global_position))
			_next(2)
		2:
			_check("quest m1 still active", GS.quest_state("m1") == "active")
			_check("checkpoint still captured", GS.has_flag("cleared_checkpoint"))
			var alive := 0
			for s in d.enemies.get("checkpoint", []):
				if is_instance_valid(s) and not s.dead:
					alive += 1
			_check("no Legion respawned at the checkpoint (%d)" % alive, alive == 0)
			_check("money restored (%d)" % GS.money, GS.money == int(GS.get_meta("savetest_money")))
			var sp: Vector3 = GS.get_meta("savetest_pos")
			_check("position restored (%.1f m off)" % pl.global_position.distance_to(sp), pl.global_position.distance_to(sp) < 2.0)
			_check("village still held by the Legion", not GS.has_flag("cleared_village"))
			var v: Vector3 = w.zone_center("village")
			_check("save written inside the village", GS.save_game(v + Vector3.UP * 0.5))
			_next(3)
		3:
			var dist: float = pl.global_position.distance_to(w.spawn_point)
			_check("load inside enemy zone starts at the base (%.1f m from spawn)" % dist, dist < 6.0)
			DirAccess.remove_absolute(ProjectSettings.globalize_path(GS.SAVE_PATH))
			print("[save] finished, %d failed" % _fails)
			get_tree().quit()


func _next(phase: int) -> void:
	print("[save] phase %d done, %d failed so far" % [int(GS.get_meta("savetest_phase", 1)), _fails])
	if _fails > 0:
		get_tree().quit()
		return
	GS.set_meta("savetest_phase", phase)
	get_tree().paused = false
	GS.pending_start = "load"
	get_tree().reload_current_scene()


func _check(what: String, ok: bool) -> void:
	print("[save] %s: %s" % ["ok  " if ok else "FAIL", what])
	if not ok:
		_fails += 1


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
