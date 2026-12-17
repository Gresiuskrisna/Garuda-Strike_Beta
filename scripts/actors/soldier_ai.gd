extends "res://scripts/actors/soldier_base.gd"
## Combat AI for Legion soldiers and Garuda allies: perception with line of
## sight, alertness, burst fire with an accuracy model (cover still blocks
## shots), strafing, crouching, grenades, searching, patrols and (for allies)
## following the player.

const Data = preload("res://scripts/game/data.gd")
const Ballistics = preload("res://scripts/combat/ballistics.gd")
const Grenade = preload("res://scripts/combat/grenade.gd")

enum { IDLE, ALERT, COMBAT, SEARCH, RETURN, FOLLOW }

var kind := "rifleman"
var zone := ""
var home := Vector3.ZERO
var home_yaw := 0.0
var patrol: Array = []
var _patrol_i := 0
var is_sniper := false
var is_boss := false
var leash := 60.0
var state := IDLE
var target: Node3D = null
var last_seen := Vector3.ZERO
var last_seen_t := 99.0
var awareness := 0.0
var alert_pos := Vector3.ZERO
var agent: NavigationAgent3D
var leader: Node3D = null
var nw: Dictionary = {}
var active := true:
	set(v):
		if v == active:
			return
		active = v
		if not dead:
			set_physics_process(v)
var sight := 70.0
var accuracy := 0.32
var mag := 30
var ammo := 30
var speed := 4.4
var pref_min := 12.0
var pref_max := 34.0

var _think_t := 0.0
var _visible_t := 0.0
var _has_los := false
var _burst_left := 0
var _shot_cd := 0.0
var _burst_cd := 0.0
var _reload_left := -1.0
var _move_to := Vector3.ZERO
var _moving := false
var _sprint := false
var _strafe_t := 0.0
var _crouch_t := 0.0
var _grenade_cd := 8.0
var _throw_t := -1.0
var _throw_at := Vector3.ZERO
var _idle_t := 0.0
var _look := 0.0
var _engage_t := 0.0
var _state_t := 0.0
var _stuck_t := 0.0
var _last_pos := Vector3.ZERO
var _repath := 0.0
var _glint: MeshInstance3D = null
var _follow_off := Vector3(2.5, 0, 3.0)
var _say_t := 0.0
var _resting := false
var _lod_acc := 0.0


func setup_ai(k: String, team_id: int, variant_name: String, pos: Vector3, yaw: float, zone_name: String, w: Node) -> void:
	kind = k
	team = team_id
	zone = zone_name
	world = w
	var ed: Dictionary = Data.ENEMIES[k]
	max_hp = float(ed["hp"])
	hp = max_hp
	speed = float(ed["speed"])
	display_name = String(ed["name"])
	var wkey: String = ed["weapon"]
	nw = Data.NPC_WEAPONS[wkey]
	setup_body(variant_name, wkey, randi() % 4)
	collision_layer = 4
	collision_mask = 1 | 2 | 4 | 8 | 16 | 64
	home = pos
	home_yaw = yaw
	facing = yaw
	rotation.y = yaw
	_look = yaw
	match k:
		"heavy":
			sight = 62.0
			accuracy = 0.2
			mag = 80
			pref_min = 10.0
			pref_max = 28.0
		"sniper":
			sight = 230.0
			accuracy = 0.62
			mag = 5
			is_sniper = true
		"officer":
			sight = 66.0
			accuracy = 0.3
			mag = 32
			pref_min = 8.0
			pref_max = 24.0
		"colonel":
			sight = 80.0
			accuracy = 0.26
			mag = 100
			is_boss = true
			pref_min = 10.0
			pref_max = 26.0
		"ally":
			sight = 75.0
			accuracy = 0.38
			mag = 30
			pref_min = 8.0
			pref_max = 30.0
		_:
			sight = 70.0
			accuracy = 0.26
			mag = 30
	ammo = mag
	add_to_group("ai")
	add_to_group("team%d" % team)
	agent = NavigationAgent3D.new()
	agent.path_desired_distance = 0.8
	agent.target_desired_distance = 1.0
	agent.radius = 0.35
	agent.height = 1.8
	agent.avoidance_enabled = false
	agent.path_max_distance = 6.0
	if "path_search_max_polygons" in agent:
		agent.set("path_search_max_polygons", 16384)
	add_child(agent)
	_think_t = randf() * 0.4
	_last_pos = pos
	if is_sniper:
		set_crouch(true)
		_make_glint()


func _make_glint() -> void:
	_glint = MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.5, 0.5)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = FX._tex.get("flash") if FX._tex.has("flash") else null
	m.albedo_color = Color(0.9, 0.95, 1.0, 0.9)
	m.no_depth_test = false
	q.material = m
	_glint.mesh = q
	_glint.visible = false
	_glint.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_glint)


# ------------------------------------------------------------------ senses
func hear(pos: Vector3, source: Node) -> void:
	if dead:
		return
	if source != null and is_instance_valid(source) and "team" in source and int(source.team) == team:
		return
	if state == COMBAT:
		return
	alert_pos = pos + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4))
	if state != ALERT:
		_set_state(ALERT)
	if source is Node3D and is_instance_valid(source) and (source as Node3D).global_position.distance_to(global_position) < 30.0:
		awareness = maxf(awareness, 0.6)


func _enemies() -> Array:
	var out: Array = []
	if team == 1:
		out.append_array(get_tree().get_nodes_in_group("player"))
		out.append_array(get_tree().get_nodes_in_group("team0"))
	else:
		out.append_array(get_tree().get_nodes_in_group("team1"))
		out.append_array(get_tree().get_nodes_in_group("vehicle_enemy"))
	return out


func _can_see(c: Node3D, d: float) -> bool:
	var to := c.global_position - global_position
	to.y = 0.0
	var fwd := -Basis(Vector3.UP, facing).z
	var cos_lim := 0.2 if state == COMBAT or state == ALERT else 0.45
	if d > 7.0 and to.normalized().dot(fwd) < cos_lim:
		return false
	var from := eye_world()
	var aim: Vector3 = c.get_aim_point() if c.has_method("get_aim_point") else c.global_position + Vector3.UP
	var hit := Ballistics.ray(get_world_3d().direct_space_state, from, aim, Ballistics.MASK_LOS, [get_rid()])
	if hit.is_empty():
		return true
	return hit.get("collider") == c


func _think(dt: float) -> void:
	var best: Node3D = null
	var best_d := 1e9
	var tgt_seen := false
	var tgt_d := 1e9
	for c in _enemies():
		if not is_instance_valid(c) or bool(c.get("dead")):
			continue
		var cn := c as Node3D
		var d := cn.global_position.distance_to(global_position)
		var rng := sight
		if c.is_in_group("player"):
			if bool(c.get("crouching")):
				rng *= 0.7
			if float(c.get("_combat_t")) > 0.0:
				rng *= 1.35
		if d > rng or not _can_see(cn, d):
			continue
		if c == target:
			tgt_seen = true
			tgt_d = d
		if d < best_d:
			best = cn
			best_d = d
	var pick: Node3D = best
	if tgt_seen and (best_d > 10.0 or tgt_d < best_d + 6.0):
		pick = target
		best_d = tgt_d
	if target != null and (not is_instance_valid(target) or bool(target.get("dead"))):
		target = null
	if pick == null:
		_has_los = false
		awareness = maxf(awareness - dt * 0.12, 0.0)
		return
	var rate := 1.0 / clampf(0.2 + best_d / 38.0, 0.2, 2.8)
	if state == COMBAT or state == ALERT or state == SEARCH:
		rate *= 2.5
	if pick.is_in_group("player") and bool(pick.get("crouching")):
		rate *= 0.6
	awareness = minf(awareness + dt * rate, 1.5)
	if awareness >= 1.0:
		target = pick
		last_seen = pick.global_position
		last_seen_t = 0.0
		_has_los = true
		if state != COMBAT:
			_enter_combat()
	else:
		_has_los = false
		if awareness > 0.35 and (state == IDLE or state == RETURN or state == FOLLOW):
			# something moved over there: turn and look
			alert_pos = pick.global_position
			_set_state(ALERT)


func _enter_combat() -> void:
	_set_state(COMBAT)
	_engage_t = 0.0
	_burst_cd = randf_range(0.35, 0.8) * (0.6 if is_sniper else 1.0)
	# share the contact with the squad
	for n in get_tree().get_nodes_in_group("team%d" % team):
		if n != self and n.has_method("hear") and (n as Node3D).global_position.distance_to(global_position) < 28.0:
			n.hear(last_seen, target)
	if team == 1 and global_position.distance_to(_cam_pos()) < 45.0 and randf() < 0.5:
		Audio.play_3d("radio", global_position, -8.0, 0.1, 5.0, 40.0)


func _set_state(s: int) -> void:
	state = s
	_state_t = 0.0
	if s != COMBAT:
		_burst_left = 0


# ------------------------------------------------------------------ main loop
func _physics_process(delta: float) -> void:
	if dead:
		update_anim(delta)
		if is_on_floor():
			velocity = Vector3.ZERO
			if anim.death_t >= 1.0:
				# the body has settled: nothing left to simulate
				set_physics_process(false)
		else:
			move_body(Vector3.ZERO, 4.0, delta)
		return
	# far from the camera and calm: run the whole tick less often, with the summed time
	_lod_acc += delta
	if _lod_acc + 0.0005 < _tick_interval():
		return
	delta = minf(_lod_acc, 0.2)
	_lod_acc = 0.0
	_state_t += delta
	last_seen_t += delta
	_think_t -= delta
	_grenade_cd -= delta
	if _think_t <= 0.0:
		var dt := 0.3 + randf() * 0.1
		_think(dt)
		_think_t = dt
	if target != null and _has_los:
		last_seen = target.global_position
		last_seen_t = 0.0
	var desired := Vector3.ZERO
	var want_face := facing
	var aim_at := Vector3.INF
	_sprint = false
	match state:
		IDLE:
			desired = _do_idle(delta)
			want_face = _look
		ALERT:
			desired = _do_alert(delta)
			want_face = _yaw_to(alert_pos)
		COMBAT:
			desired = _do_combat(delta)
			if target != null:
				want_face = _yaw_to(last_seen)
				aim_at = target.get_aim_point() if (_has_los and target.has_method("get_aim_point")) else last_seen + Vector3(0, 1.2, 0)
		SEARCH:
			desired = _do_search(delta)
			want_face = _yaw_to(last_seen) if desired.length() < 0.2 else atan2(-desired.x, -desired.z)
		RETURN:
			desired = _go_to(home, delta, 0.6)
			want_face = atan2(-desired.x, -desired.z) if desired.length() > 0.2 else home_yaw
			if global_position.distance_to(home) < 1.5:
				_set_state(FOLLOW if leader != null else IDLE)
				_look = home_yaw
		FOLLOW:
			desired = _do_follow(delta)
			want_face = atan2(-desired.x, -desired.z) if desired.length() > 0.3 else (leader.facing if leader != null and "facing" in leader else facing)
	if state != COMBAT and desired.length() > 0.3:
		want_face = atan2(-desired.x, -desired.z)
	turn_towards(want_face, 6.0 if state == COMBAT else 4.0, delta)
	# standing still on solid ground: skip the physics sweep entirely
	if desired.length_squared() < 0.01 and _resting and absf(velocity.x) + absf(velocity.z) < 0.05:
		velocity = Vector3.ZERO
	else:
		move_body(desired, 9.0, delta)
		_resting = is_on_floor() and desired.length_squared() < 0.01
	_update_aim_anim(aim_at)
	_update_throw(delta)
	_update_reload(delta)
	_check_stuck(delta, desired)
	if _glint:
		_glint.visible = state == COMBAT and _has_los and target != null and target.is_in_group("player") and _burst_cd < 1.2
		if _glint.visible:
			_glint.global_position = head_world() + (-Basis(Vector3.UP, facing).z) * 0.25
	update_anim(delta)


func _tick_interval() -> float:
	## Seconds between full AI ticks: every tick up close and in nearby fights,
	## 30 a second further out, 12 a second for calm soldiers far away.
	var d := global_position.distance_to(_cam_pos())
	if state == COMBAT:
		return 1.0 / 30.0 if d > 60.0 else 0.0
	if d > 90.0:
		return 1.0 / 12.0
	if d > 40.0:
		return 1.0 / 30.0
	return 0.0


func _yaw_to(p: Vector3) -> float:
	var d := p - global_position
	if Vector2(d.x, d.z).length_squared() < 0.01:
		return facing
	return atan2(-d.x, -d.z)


func _update_aim_anim(aim_at: Vector3) -> void:
	if aim_at == Vector3.INF:
		anim.aiming = 0.0
		anim.aim_yaw = lerpf(anim.aim_yaw, 0.0, 0.1)
		anim.aim_pitch = lerpf(anim.aim_pitch, 0.0, 0.1)
		return
	var from := global_position + Basis(Vector3.UP, facing) * Vector3(0.14, (1.05 if crouching else 1.42) * body_scale, 0.0)
	var d := aim_at - from
	anim.aim_yaw = clampf(wrapf(atan2(-d.x, -d.z) - facing, -PI, PI), -1.0, 1.0)
	anim.aim_pitch = atan2(d.y, Vector2(d.x, d.z).length())
	anim.aiming = 1.0 if (_burst_left > 0 or _has_los) else 0.0


# ------------------------------------------------------------------ behaviours
func _do_idle(delta: float) -> Vector3:
	_idle_t -= delta
	anim.pose = "armed"
	if patrol.size() > 1:
		var p: Vector3 = patrol[_patrol_i]
		if global_position.distance_to(p) < 1.2:
			if _idle_t <= 0.0:
				_idle_t = randf_range(3.0, 7.0)
				_patrol_i = (_patrol_i + 1) % patrol.size()
			return Vector3.ZERO
		if _idle_t > 0.0:
			return Vector3.ZERO
		return _go_to(p, delta, 0.4)
	if global_position.distance_to(home) > 2.5:
		return _go_to(home, delta, 0.45)
	if _idle_t <= 0.0:
		_idle_t = randf_range(2.5, 6.0)
		_look = home_yaw + randf_range(-0.9, 0.9)
	return Vector3.ZERO


func _leash_center() -> Vector3:
	return leader.global_position if (leader != null and is_instance_valid(leader)) else home


func _do_alert(delta: float) -> Vector3:
	if _state_t > 9.0:
		_set_state(FOLLOW if leader != null else RETURN)
		return Vector3.ZERO
	if is_sniper or is_boss:
		return Vector3.ZERO
	if global_position.distance_to(alert_pos) > 6.0 and _leash_center().distance_to(alert_pos) < (leash if leader == null else 25.0):
		return _go_to(alert_pos, delta, 0.75)
	return Vector3.ZERO


func _do_search(delta: float) -> Vector3:
	if _state_t > 12.0:
		_set_state(RETURN if leader == null else FOLLOW)
		return Vector3.ZERO
	if is_sniper:
		return Vector3.ZERO
	if global_position.distance_to(last_seen) > 2.0:
		return _go_to(last_seen, delta, 0.7)
	return Vector3.ZERO


func _do_follow(delta: float) -> Vector3:
	if leader == null or not is_instance_valid(leader):
		_set_state(IDLE)
		return Vector3.ZERO
	anim.pose = "armed"
	var lb := Basis(Vector3.UP, float(leader.get("facing")) if leader.get("facing") != null else 0.0)
	var spot := leader.global_position + lb * _follow_off
	var d := global_position.distance_to(spot)
	if d > 90.0:
		_teleport_near(leader.global_position)
		return Vector3.ZERO
	if d > 2.0:
		_sprint = d > 10.0
		return _go_to(spot, delta, 1.0 if d < 10.0 else 1.5)
	return Vector3.ZERO


func _teleport_near(p: Vector3) -> void:
	var map := get_world_3d().navigation_map
	var lb := Basis(Vector3.UP, float(leader.get("facing")))
	var back := p + lb * Vector3(_follow_off.x * 1.5, 0.0, 12.0 + _follow_off.z)
	var q := NavigationServer3D.map_get_closest_point(map, back)
	if Vector2(q.x - back.x, q.z - back.z).length() > 12.0 or world == null:
		q = world.terrain.ground_point(back.x, back.z) if world else back
	global_position = q + Vector3.UP * 0.2
	velocity = Vector3.ZERO
	_resting = false


func _do_combat(delta: float) -> Vector3:
	_engage_t += delta
	if target == null or not is_instance_valid(target):
		_set_state(SEARCH)
		return Vector3.ZERO
	var dist := global_position.distance_to(last_seen)
	# lost contact
	if last_seen_t > (14.0 if is_sniper else 6.0):
		target = null
		_set_state(SEARCH)
		return Vector3.ZERO
	# shooting
	_burst_cd -= delta
	_shot_cd -= delta
	# time the cooldown ran past zero this tick, carried into the next shot
	var over := clampf(-_shot_cd, 0.0, delta) if _shot_cd + delta > 0.0 else 0.0
	if _has_los and _reload_left < 0.0 and _throw_t < 0.0:
		if _burst_left <= 0 and _burst_cd <= 0.0:
			var b: Array = nw["burst"]
			_burst_left = randi_range(int(b[0]), int(b[1]))
		if _burst_left > 0 and _shot_cd <= 0.0:
			_shoot()
			_burst_left -= 1
			_shot_cd = 60.0 / float(nw["rpm"]) - over
			if _burst_left <= 0:
				_burst_cd = randf_range(0.6, 1.6) if not is_sniper else randf_range(2.6, 4.2)
	elif not _has_los and _grenade_cd <= 0.0 and (kind == "rifleman" or kind == "officer" or is_boss or kind == "ally") \
			and last_seen_t > 1.5 and dist > 7.0 and dist < 26.0 and randf() < 0.02:
		_start_throw(last_seen)
	# movement
	if is_sniper:
		return Vector3.ZERO
	var leash_c := _leash_center()
	var leash_r := leash if leader == null else 22.0
	if is_boss:
		leash_r = 14.0
	_strafe_t -= delta
	_crouch_t -= delta
	if not _has_los or dist > pref_max:
		if crouching and not is_sniper:
			set_crouch(false)
		var goal := last_seen
		if goal.distance_to(leash_c) > leash_r:
			goal = leash_c + (goal - leash_c).normalized() * leash_r
		if global_position.distance_to(goal) > 2.5:
			return _go_to(goal, delta, 0.85)
		return Vector3.ZERO
	if dist < pref_min:
		var away := (global_position - last_seen)
		away.y = 0.0
		var back_to := global_position + away.normalized() * 5.0
		if back_to.distance_to(leash_c) < leash_r:
			return _go_to(back_to, delta, 0.6)
	if _strafe_t <= 0.0:
		_strafe_t = randf_range(2.5, 5.5)
		if randf() < 0.45 and _crouch_t <= 0.0:
			set_crouch(true)
			_crouch_t = randf_range(2.5, 5.0)
			_moving = false
		else:
			set_crouch(false)
			var side := Vector3(-(last_seen - global_position).z, 0.0, (last_seen - global_position).x).normalized()
			if randf() < 0.5:
				side = -side
			var cand := global_position + side * randf_range(3.0, 6.0)
			if cand.distance_to(leash_c) < leash_r:
				_move_to = NavigationServer3D.map_get_closest_point(get_world_3d().navigation_map, cand)
				_moving = _move_to.distance_to(cand) < 4.0
			else:
				_moving = false
	if _crouch_t <= 0.0 and crouching and not is_sniper:
		set_crouch(false)
	if _moving:
		if global_position.distance_to(_move_to) < 1.0:
			_moving = false
			return Vector3.ZERO
		return _go_to(_move_to, delta, 0.55)
	return Vector3.ZERO


func _go_to(p: Vector3, delta: float, speed_frac: float) -> Vector3:
	_repath -= delta
	if _repath <= 0.0 or agent.target_position.distance_to(p) > 1.5:
		agent.target_position = p
		_repath = 0.6
	var next := agent.get_next_path_position()
	var d := next - global_position
	d.y = 0.0
	if d.length() < 0.05:
		d = p - global_position
		d.y = 0.0
	if d.length() < 0.05:
		return Vector3.ZERO
	var sp := speed * speed_frac
	if _sprint:
		sp = speed * 1.45
	if crouching:
		sp = minf(sp, 2.0)
	return d.normalized() * sp


func _check_stuck(delta: float, desired: Vector3) -> void:
	if desired.length() < 0.5:
		_stuck_t = 0.0
		_last_pos = global_position
		return
	_stuck_t += delta
	if _stuck_t > 1.6:
		if global_position.distance_to(_last_pos) < 0.5 and is_on_floor():
			velocity.y = 4.6
			_repath = 0.0
			_moving = false
		_stuck_t = 0.0
		_last_pos = global_position


# ------------------------------------------------------------------ weapons
func _shoot() -> void:
	if target == null:
		return
	ammo -= 1
	if ammo <= 0:
		_reload_left = 2.6 if mag < 60 else 4.0
		anim.reload_t = 0.0
		ammo = mag
	var muzzle := muzzle_world()
	var aim: Vector3 = target.get_aim_point() if target.has_method("get_aim_point") else target.global_position + Vector3.UP
	var dist := muzzle.distance_to(aim)
	var p := accuracy
	p *= clampf(1.25 - dist / float(nw["range"]), 0.12, 1.0)
	p *= clampf(0.3 + _engage_t / 5.0, 0.3, 1.0)
	if target.is_in_group("player"):
		if bool(target.get("crouching")):
			p *= 0.72
		var tv: Vector3 = target.get("velocity")
		if Vector2(tv.x, tv.z).length() > 5.0:
			p *= 0.7
		var diff := int(GS.settings.get("difficulty", 1))
		p *= [0.8, 1.0, 1.15][clampi(diff, 0, 2)]
	if crouching:
		p *= 1.1
	var hit_it := randf() < p
	var to := aim
	if hit_it:
		to += Vector3(randf_range(-0.12, 0.12), randf_range(-0.35, 0.25), randf_range(-0.12, 0.12))
	else:
		var side := (aim - muzzle).cross(Vector3.UP).normalized()
		to += side * randf_range(-1.8, 1.8) + Vector3.UP * randf_range(-0.9, 1.3)
		if randf() < 0.5:
			to += side * signf(randf() - 0.5) * 0.6
	var dir := (to - muzzle).normalized()
	var space := get_world_3d().direct_space_state
	var from := muzzle - dir * 0.5
	var hit := Ballistics.ray(space, from, from + dir * float(nw["range"]) * 1.2, Ballistics.MASK_BULLET, [get_rid()])
	var end: Vector3 = from + dir * float(nw["range"]) if hit.is_empty() else hit["position"]
	var dmg := float(nw["dmg"])
	if team == 0:
		dmg *= 1.0 + 0.06 * (GS.level - 1)
	Ballistics.apply_hit(hit, self, from, dir, dmg)
	var big := kind == "sniper" or kind == "heavy" or is_boss
	var cam_d := global_position.distance_to(_cam_pos())
	if cam_d < 180.0:
		FX.muzzle_flash(muzzle, dir, big)
		FX.tracer(muzzle, end, 300.0 if not is_sniper else 520.0)
	Audio.play_3d(String(nw["sound"]), muzzle, 0.0 if not big else 3.0, 0.07, 10.0, 450.0)
	anim.recoil = 0.8
	# near-miss whiz for the player
	if team == 1 and (hit.is_empty() or not (hit.get("collider") is Node and (hit.get("collider") as Node).is_in_group("player"))):
		for pl in get_tree().get_nodes_in_group("player"):
			var hp3: Vector3 = (pl as Node3D).global_position + Vector3.UP * 1.5
			var c := Ballistics.closest_on_segment(muzzle, end, hp3)
			if c.distance_to(hp3) < 2.2 and muzzle.distance_to(hp3) > 6.0:
				Audio.play_3d("whiz", c, -2.0, 0.2, 3.0, 20.0)


func _update_reload(delta: float) -> void:
	if _reload_left >= 0.0:
		_reload_left -= delta
		var total := 2.6 if mag < 60 else 4.0
		anim.reload_t = clampf(1.0 - _reload_left / total, 0.0, 1.0)
		if _reload_left < 0.0:
			anim.reload_t = -1.0
			if global_position.distance_to(_cam_pos()) < 35.0:
				Audio.play_3d("reload", global_position, -8.0, 0.1, 4.0, 30.0)


func _start_throw(at: Vector3) -> void:
	_throw_t = 0.0
	_throw_at = at
	_grenade_cd = randf_range(14.0, 22.0)
	if global_position.distance_to(_cam_pos()) < 40.0:
		Audio.play_3d("pin_pull", global_position, -6.0, 0.1, 4.0, 30.0)


func _update_throw(delta: float) -> void:
	if _throw_t < 0.0:
		anim.throw_t = -1.0
		return
	_throw_t += delta
	anim.throw_t = _throw_t / 0.9
	if _throw_t >= 0.5 and _throw_t - delta < 0.5:
		var g := Grenade.new()
		g.thrower = self
		g.damage = 90.0
		g.fuse = 2.2
		FX.root.add_child(g)
		var hand := rig_root.global_transform * anim.hand_r_pos
		g.global_position = hand
		var to := _throw_at + Vector3(randf_range(-2.5, 2.5), 0.0, randf_range(-2.5, 2.5))
		g.linear_velocity = _ballistic(hand, to, 0.9)
	if _throw_t >= 0.9:
		_throw_t = -1.0


static func _ballistic(from: Vector3, to: Vector3, t: float) -> Vector3:
	var g := 9.8
	var d := to - from
	var flat := Vector3(d.x, 0.0, d.z)
	var tt := clampf(t + flat.length() / 22.0, 0.7, 1.6)
	return flat / tt + Vector3.UP * (d.y / tt + 0.5 * g * tt)


# ------------------------------------------------------------------ damage
func _on_damaged(_amount: float, attacker: Node, _kind: String) -> void:
	if attacker is Node3D and is_instance_valid(attacker) and "team" in attacker and int(attacker.team) != team:
		awareness = 1.2
		if target == null or not _has_los:
			target = attacker as Node3D
			last_seen = target.global_position
			last_seen_t = 0.0
		if state != COMBAT:
			_enter_combat()
	if crouching and not is_sniper and randf() < 0.3:
		set_crouch(false)
	_strafe_t = minf(_strafe_t, 0.3)


func _on_died(_killer: Node) -> void:
	if _glint:
		_glint.visible = false
	anim.reload_t = -1.0
	anim.throw_t = -1.0
	_throw_t = -1.0
