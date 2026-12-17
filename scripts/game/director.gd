extends Node
## Runs a play session on top of the built world: spawns the player, the
## squad, base NPCs, Legion garrisons, the colonel and the tank; tracks zone
## control, kill rewards, loot, reinforcements, music and ambience.

const Data = preload("res://scripts/game/data.gd")
const SoldierAI = preload("res://scripts/actors/soldier_ai.gd")
const NPC = preload("res://scripts/actors/npc.gd")
const Tank = preload("res://scripts/actors/tank.gd")
const Player = preload("res://scripts/actors/player.gd")
const Pickup = preload("res://scripts/game/pickup.gd")

const ENEMY_ZONES := ["village", "checkpoint", "radio", "depot", "hq"]
const SQUAD_NAMES := ["Pratu Joko", "Prada Wayan"]
const ACTIVE_RADIUS := 175.0
## Calm riflemen further than this cannot see the player anyway (their sight
## is at most about 110 m), so they sleep; snipers keep the long radius.
const ACTIVE_RADIUS_NEAR := 130.0

signal zone_captured(zone: String)
signal boss_spawned(node: Node)

var world: Node
var player: Node3D
var squad: Array = []
var npcs: Dictionary = {}
var enemies: Dictionary = {}       ## zone -> Array of soldiers
var friendly_guards: Array = []
var tank: Node3D = null
var colonel: Node3D = null
var running := false

var _act_t := 0.0
var _amb_t := 12.0
var _music_t := 0.0
var _combat_music := false
var _squad_respawn: Dictionary = {}
var _waves: Dictionary = {}
var _wave_cd := 0.0
var _boss_announced := false


func start(w: Node) -> void:
	world = w
	running = true
	_spawn_player()
	_spawn_npcs()
	_spawn_squad()
	_spawn_base_guards()
	for z in ENEMY_ZONES:
		if GS.has_flag("cleared_" + z):
			_capture_visuals(z)
			_spawn_holders(z)
		else:
			_spawn_garrison(z)
	_spawn_bosses()
	GS.flag_set.connect(_on_flag)
	GS.check_quests()
	Audio.start_ambience()
	Audio.play_music("")


func stop() -> void:
	running = false


# ------------------------------------------------------------------ spawning
func _spawn_player() -> void:
	player = Player.new()
	player.name = "Player"
	player.world = world
	world.actors.add_child(player)
	var pos: Vector3 = world.spawn_point
	var yaw: float = world.spawn_yaw
	if GS.has_saved_pos and _safe_load_spot(GS.saved_pos):
		pos = GS.saved_pos + Vector3.UP * 0.3
	elif GS.has_saved_pos:
		# deferred: the HUD that shows notifications is created after the director
		GS.call_deferred("emit_signal", "notify", "Posisi simpanan berada di wilayah musuh — kamu memulai dari posko.", "info")
	player.place(pos, yaw)
	player.player_died.connect(_on_player_died)


func _safe_load_spot(p: Vector3) -> bool:
	## A saved position inside a garrison that is still held by the enemy
	## would drop the player into a crossfire straight after loading.
	if p.y < world.terrain.height_at(p.x, p.z) - 2.0:
		return false
	for z in world.zones:
		var zd: Dictionary = world.zones[z]
		if int(zd.get("team", 0)) != 1 or GS.has_flag("cleared_" + String(z)):
			continue
		var c: Vector2 = zd["pos"]
		if Vector2(p.x, p.z).distance_to(c) < float(zd["r"]) + 25.0:
			return false
	return true


func respawn_player() -> void:
	var lost := int(GS.money * 0.1)
	if lost > 0:
		GS.spend(lost)
		GS.notify.emit("Biaya evakuasi medis: -%d Kredit" % lost, "warning")
	player.respawn(world.spawn_point, world.spawn_yaw)
	for a in squad:
		if is_instance_valid(a) and not a.dead:
			a.global_position = world.spawn_point + Vector3(randf_range(-3, 3), 0.3, randf_range(2, 5))
			a.velocity = Vector3.ZERO


func _on_player_died() -> void:
	Audio.play_sting("sting_defeat")


func _spawn_npcs() -> void:
	for id in Data.NPCS:
		if not world.npc_points.has(id):
			continue
		var n := NPC.new()
		n.name = "NPC_" + id
		world.actors.add_child(n)
		n.setup_npc(id, world.npc_points[id], world)
		npcs[id] = n


func _make_soldier(kind: String, team_id: int, variant: String, pos: Vector3, yaw: float, zone: String) -> Node:
	var s := SoldierAI.new()
	world.actors.add_child(s)
	var gp: Vector3 = world.terrain.ground_point(pos.x, pos.z)
	if pos.y > gp.y + 0.5:
		gp = pos      # elevated spots (towers, roofs)
	s.global_position = gp + Vector3.UP * 0.1
	s.setup_ai(kind, team_id, variant, s.global_position, yaw, zone, world)
	return s


func _spawn_squad() -> void:
	for i in 2:
		_spawn_squad_member(i, player.global_position + Basis(Vector3.UP, player.facing) * Vector3(1.8 - i * 3.6, 0, 3.0))


func _spawn_squad_member(i: int, pos: Vector3) -> void:
	var a := _make_soldier("ally", 0, "ally", pos, player.facing, "")
	a.display_name = SQUAD_NAMES[i]
	a.leader = player
	a._follow_off = Vector3(2.4 if i == 0 else -2.4, 0, 2.8 + i * 0.8)
	a._set_state(SoldierAI.FOLLOW)
	a.leash = 30.0
	a.died.connect(func(who: Node, _k: Node) -> void:
		GS.notify.emit("%s gugur. Bala bantuan tiba dalam 60 detik." % who.display_name, "warning")
		squad.erase(who)
		_squad_respawn[i] = 60.0)
	if squad.size() <= i:
		squad.resize(i + 1)
	squad[i] = a


func _spawn_base_guards() -> void:
	var pts: Array = world.guard_points.get("base", [])
	var c: Vector3 = world.zone_center("base")
	for p in pts:
		var d: Vector3 = p - c
		var yaw := atan2(-d.x, -d.z)
		var g := _make_soldier("ally", 0, "guard_g", p, yaw, "base")
		g.display_name = "Penjaga Posko"
		g.leash = 12.0
		friendly_guards.append(g)


func _pick_kind(zone: String, i: int, n: int) -> String:
	match zone:
		"village", "depot":
			if i == 0:
				return "officer"
			return "heavy" if i % 4 == 2 else "rifleman"
		"hq":
			if i == 0 or i == n / 2:
				return "officer"
			return "heavy" if i % 3 == 1 else "rifleman"
		"checkpoint":
			return "heavy" if i == 1 else "rifleman"
	return "heavy" if i % 5 == 3 else "rifleman"


func _spawn_garrison(zone: String) -> void:
	var list: Array = []
	var pts: Array = world.guard_points.get(zone, [])
	var c: Vector3 = world.zone_center(zone)
	for i in pts.size():
		var p: Vector3 = pts[i]
		var out := p - c
		var yaw := atan2(-out.x, -out.z) + randf_range(-0.6, 0.6)
		if out.length() < 4.0:
			yaw = randf() * TAU
		var kind := _pick_kind(zone, i, pts.size())
		var s := _make_soldier(kind, 1, kind, p, yaw, zone)
		s.leash = 45.0 if zone != "hq" else 55.0
		# every third soldier walks a short beat between nearby posts
		if i % 3 == 1:
			var route: Array = [s.global_position]
			for q in pts:
				if q != p and (q as Vector3).distance_to(p) < 26.0:
					route.append(world.terrain.ground_point(q.x, q.z))
					break
			if route.size() > 1:
				s.patrol = route
		list.append(s)
	for p in world.sniper_points.get(zone, []):
		var out2: Vector3 = (p as Vector3) - c
		var s2 := _make_soldier("sniper", 1, "sniper", p, atan2(out2.x, out2.z), zone)
		s2.home_yaw = _yaw_toward(p, world.zone_center("base"))
		s2.facing = s2.home_yaw
		s2._look = s2.home_yaw
		list.append(s2)
	enemies[zone] = list
	for s in list:
		s.died.connect(_on_enemy_died)
	GS.counters["alive_" + zone] = list.size()
	GS.counters["total_" + zone] = list.size()


static func _yaw_toward(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(-d.x, -d.z)


func _spawn_bosses() -> void:
	if not GS.has_flag("colonel_dead") and not GS.has_flag("cleared_hq"):
		colonel = _make_soldier("colonel", 1, "colonel", world.boss_point, _yaw_toward(world.boss_point, world.zone_center("base")), "hq")
		colonel.leash = 16.0
		colonel.died.connect(_on_enemy_died)
		colonel.died.connect(func(_w: Node, _k: Node) -> void:
			GS.set_flag("colonel_dead")
			GS.notify.emit("KOLONEL DRAVEN TUMBANG!", "quest")
			Audio.play_ui("objective"))
		(enemies.get("hq", []) as Array).append(colonel)
		GS.counters["alive_hq"] = int(GS.counters.get("alive_hq", 0)) + 1
		GS.counters["total_hq"] = int(GS.counters.get("total_hq", 0)) + 1
	if not GS.has_flag("tank_destroyed"):
		tank = Tank.new()
		tank.name = "Raksasa"
		world.actors.add_child(tank)
		tank.setup_tank(world.tank_point, world)
		tank.died.connect(func(_w: Node, killer: Node) -> void:
			GS.set_flag("tank_destroyed")
			GS.notify.emit("TANK RAKSASA HANCUR!", "quest")
			if killer == player:
				GS.add_xp(500, "Tank Raksasa dihancurkan"))


# ------------------------------------------------------------------ kills & zones
func _on_enemy_died(who: Node, killer: Node) -> void:
	var zone: String = who.zone
	var ed: Dictionary = Data.ENEMIES[who.kind]
	var by_player: bool = killer == player
	var by_friend: bool = by_player or (killer != null and is_instance_valid(killer) and "team" in killer and int(killer.team) == 0)
	if killer != null and is_instance_valid(killer) and not ("team" in killer):
		by_friend = true     # barrels, collapsing towers...
		by_player = true
	if by_player:
		GS.count("kills")
		GS.add_xp(int(ed["xp"]), "Musuh dilumpuhkan")
	elif by_friend:
		GS.count("kills_squad")
		GS.add_xp(int(int(ed["xp"]) * 0.3), "Bantuan regu")
	_drop_loot(who as Node3D, ed)
	if zone != "":
		var alive := int(GS.counters.get("alive_" + zone, 1)) - 1
		GS.counters["alive_" + zone] = maxi(alive, 0)
		GS.quests_changed.emit()
		if alive <= 0 and not GS.has_flag("cleared_" + zone):
			_capture(zone)
	# the corpse sinks away much later to keep the scene light
	get_tree().create_timer(120.0, false).timeout.connect(func() -> void:
		if is_instance_valid(who):
			who.queue_free())


func _drop_loot(who: Node3D, ed: Dictionary) -> void:
	var base := who.global_position
	var drops: Array = []
	var m: Array = ed["money"]
	if int(m[1]) > 0:
		drops.append(["money", randi_range(int(m[0]), int(m[1]))])
	if randf() < 0.5:
		drops.append(["ammo", 1])
	if randf() < 0.14:
		drops.append(["medkit", 1])
	if randf() < 0.16:
		drops.append(["grenade", 1])
	for i in drops.size():
		var pk := Pickup.new()
		pk.setup(String(drops[i][0]), int(drops[i][1]))
		var a := TAU * float(i) / maxf(drops.size(), 1.0) + randf() * 0.5
		var p := base + Vector3(cos(a), 0, sin(a)) * 0.7
		world.props.add_child(pk)
		var gp: Vector3 = world.terrain.ground_point(p.x, p.z)
		if base.y > gp.y + 0.6:
			gp.y = base.y        # dropped on a floor or roof
		pk.global_position = gp + Vector3.UP * 0.05


func _capture(zone: String) -> void:
	GS.set_flag("cleared_" + zone)
	_capture_visuals(zone)
	GS.notify.emit("%s DIREBUT!" % String(Data.ZONE_NAMES[zone]).to_upper(), "zone")
	GS.add_xp(150, "Wilayah direbut")
	GS.add_money(150)
	Audio.play_sting("sting_victory")
	zone_captured.emit(zone)
	get_tree().create_timer(4.0, false).timeout.connect(func() -> void:
		if running:
			_spawn_holders(zone))


func _capture_visuals(zone: String) -> void:
	var f = world.flag_points.get(zone)
	if f != null and is_instance_valid(f) and f.has_method("set_team"):
		f.set_team(0)
	if zone == "hq":
		for e in world.extra_flags:
			if is_instance_valid(e) and e.has_method("set_team"):
				e.set_team(0)


func _spawn_holders(zone: String) -> void:
	## A few Garuda soldiers move in to hold captured ground.
	var pts: Array = world.guard_points.get(zone, [])
	var c: Vector3 = world.zone_center(zone)
	var n := mini(3, pts.size())
	for i in n:
		var p: Vector3 = pts[(i * 3) % pts.size()]
		var g := _make_soldier("ally", 0, "guard_g", p, _yaw_toward(c, p), zone)
		g.display_name = "Prajurit Garuda"
		g.leash = 20.0
		friendly_guards.append(g)


func _on_flag(key: String) -> void:
	if key == "radio_destroyed":
		GS.notify.emit("Komunikasi Legiun terputus. Tidak ada lagi bala bantuan.", "info")


# ------------------------------------------------------------------ reinforcements
func _check_reinforcements(delta: float) -> void:
	_wave_cd -= delta
	if _wave_cd > 0.0 or GS.has_flag("radio_destroyed"):
		return
	for zone in enemies:
		if GS.has_flag("cleared_" + zone):
			continue
		var total := int(GS.counters.get("total_" + zone, 0))
		var alive := int(GS.counters.get("alive_" + zone, 0))
		var used := int(_waves.get(zone, 0))
		var max_w := 2 if zone == "hq" else 1
		if used >= max_w or total == 0 or alive > total / 2 or alive == 0:
			continue
		var c: Vector3 = world.zone_center(zone)
		if player.global_position.distance_to(c) > float(world.zones[zone]["r"]) + 60.0:
			continue
		_waves[zone] = used + 1
		_wave_cd = 40.0
		_send_wave(zone)
		return


func _send_wave(zone: String) -> void:
	var c: Vector3 = world.zone_center(zone)
	var away := c - player.global_position
	away.y = 0.0
	away = away.normalized() if away.length() > 0.1 else Vector3.FORWARD
	var r := float(world.zones[zone]["r"]) + 35.0
	var map: RID = player.get_world_3d().navigation_map
	var count := 4 if zone == "hq" else 3
	var list: Array = enemies[zone]
	for i in count:
		var side := away.cross(Vector3.UP) * (float(i) - 1.0) * 3.0
		var want: Vector3 = c + away * r + side
		var p: Vector3 = NavigationServer3D.map_get_closest_point(map, want)
		if Vector2(p.x - want.x, p.z - want.z).length() > 12.0:
			p = world.terrain.ground_point(want.x, want.z)
		var kind := "heavy" if i == 2 else "rifleman"
		var s := _make_soldier(kind, 1, kind, p, _yaw_toward(p, c), zone)
		s.home = c + (p - c).normalized() * 6.0
		s.leash = 70.0
		s.died.connect(_on_enemy_died)
		s.hear(player.global_position, player)
		list.append(s)
	GS.counters["alive_" + zone] = int(GS.counters.get("alive_" + zone, 0)) + count
	GS.counters["total_" + zone] = int(GS.counters.get("total_" + zone, 0)) + count
	GS.quests_changed.emit()
	Audio.play_2d("radio", -4.0)
	var msg := "Legiun memanggil bala bantuan lewat radio!"
	if GS.quest_state("m2") != "done":
		msg += " Menara radio di Bukit Elang harus dihancurkan."
	GS.notify.emit(msg, "warning")


# ------------------------------------------------------------------ frame
func _physics_process(delta: float) -> void:
	if not running or player == null:
		return
	_act_t -= delta
	if _act_t <= 0.0:
		_act_t = 0.5
		_update_activation()
	var bz: Dictionary = world.zones["base"]
	var bc: Vector2 = bz["pos"]
	player.in_base = Vector2(player.global_position.x, player.global_position.z).distance_to(bc) < float(bz["r"]) + 4.0
	_check_reinforcements(delta)
	for i in _squad_respawn.keys():
		_squad_respawn[i] = float(_squad_respawn[i]) - delta
		if float(_squad_respawn[i]) <= 0.0:
			_squad_respawn.erase(i)
			var behind: Vector3 = player.global_position + Basis(Vector3.UP, player.facing) * Vector3(3.0 - 6.0 * float(i), 0.0, 12.0)
			var p: Vector3 = NavigationServer3D.map_get_closest_point(player.get_world_3d().navigation_map, behind)
			if Vector2(p.x - behind.x, p.z - behind.z).length() > 12.0:
				p = world.terrain.ground_point(behind.x, behind.z)
			_spawn_squad_member(i, p)
			GS.notify.emit("%s bergabung kembali dengan regu." % SQUAD_NAMES[i], "info")
	_ambient(delta)


func _update_activation() -> void:
	var pp := player.global_position
	var fighting := false
	for zone in enemies:
		for s in enemies[zone]:
			if not is_instance_valid(s) or s.dead:
				continue
			var d: float = (s as Node3D).global_position.distance_to(pp)
			var radius := ACTIVE_RADIUS if bool(s.is_sniper) else ACTIVE_RADIUS_NEAR
			s.active = d < radius or s.state != SoldierAI.IDLE
			if s.state == SoldierAI.COMBAT and d < 120.0:
				fighting = true
	if colonel != null and is_instance_valid(colonel) and not colonel.dead and not _boss_announced:
		if colonel.global_position.distance_to(pp) < 45.0:
			_boss_announced = true
			boss_spawned.emit(colonel)
			GS.notify.emit("Kolonel Draven ada di dekatmu!", "warning")
	if tank != null and is_instance_valid(tank) and not tank.dead and tank.active and tank.global_position.distance_to(pp) < 100.0:
		fighting = true
	var want := fighting or float(player.get("_combat_t")) > 0.0
	if want:
		_music_t = 12.0
	else:
		_music_t -= 0.5
	var on := _music_t > 0.0
	if on != _combat_music:
		_combat_music = on
		Audio.play_music("music_combat" if on else "", 3.0, -8.0)
	Audio.set_battle_ambience(-10.0 if on else -24.0)


func _ambient(delta: float) -> void:
	_amb_t -= delta
	if _amb_t > 0.0:
		return
	_amb_t = randf_range(14.0, 34.0)
	if GS.all_main_done():
		return
	# distant artillery somewhere far off in the hills
	var a := randf() * TAU
	var p := player.global_position + Vector3(cos(a), 0, sin(a)) * randf_range(260.0, 420.0)
	Audio.play_3d("distant_boom" if randf() < 0.5 else "distant_boom2", p, 6.0, 0.15, 200.0, 2000.0)
	if randf() < 0.35:
		get_tree().create_timer(randf_range(0.8, 2.0), false).timeout.connect(func() -> void:
			Audio.play_3d("distant_boom2", p + Vector3(randf_range(-40, 40), 0, randf_range(-40, 40)), 4.0, 0.15, 200.0, 2000.0))


func boss_targets() -> Array:
	## For the HUD: bosses the player is engaging.
	var out: Array = []
	if colonel != null and is_instance_valid(colonel) and not colonel.dead and _boss_announced:
		out.append(colonel)
	if tank != null and is_instance_valid(tank) and not tank.dead and tank.active and tank.global_position.distance_to(player.global_position) < 110.0:
		out.append(tank)
	return out
