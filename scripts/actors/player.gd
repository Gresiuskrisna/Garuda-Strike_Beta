extends "res://scripts/actors/soldier_base.gd"
## The player: third-person over-the-shoulder soldier with ADS, sniper scope,
## five weapons, grenades, medkits, stamina and interaction.

const Data = preload("res://scripts/game/data.gd")
const Ballistics = preload("res://scripts/combat/ballistics.gd")
const Grenade = preload("res://scripts/combat/grenade.gd")
const Rocket = preload("res://scripts/combat/rocket.gd")

signal hit_marker(kind: int)            ## 0 body, 1 head, 2 kill, 3 object
signal hurt(screen_angle: float, amount: float)
signal weapon_changed(id: String)
signal scope_changed(on: bool)
signal player_died
signal player_respawned
signal shot_fired

var cam_yaw := 0.0
var cam_pitch := -0.12
var pivot: Node3D
var arm: Node3D
var _arm_len := 3.1
var _hit_len := 3.1
var _side_k := 1.0
var cam: Camera3D
var shoulder := 1.0
var _shoulder_s := 1.0
var ads := false
var _ads_s := 0.0
var scoped := false
var stamina := 100.0
var _stam_wait := 0.0
var sprinting := false
var _fire_cd := 0.0
var _fire_over := 0.0   ## how far the cooldown ran past zero this tick (kept, so the fire rate is exact at 30 or 60 ticks)
var reload_t := -1.0
var reload_len := 1.0
var _switch_t := 0.0
var _bloom := 0.0
var _combat_t := 0.0
var throw_t := -1.0
var _thrown := false
var _medkit_cd := 0.0
var _regen_wait := 0.0
var interact_target: Node = null
var interact_hold := 0.0
var _shake := 0.0
var aim_point := Vector3.ZERO
var aim_node: Node = null
var input_enabled := true
var respawn_t := -1.0
var base_fov := 72.0
var spread_now := 0.0
var _jump_cd := 0.0
var _pivot_y := 1.6
var _hurt_snd := 0.0
var current := "rifle"
var in_base := false
var invulnerable := false     ## debug/screenshot runs: damage never drops HP below 40%
var _sprint_fov := 0.0
var _cam_kick := Vector2.ZERO


func _ready() -> void:
	team = 0
	display_name = "Kamu"
	collision_layer = 2
	collision_mask = 1 | 4 | 8 | 16 | 64
	current = GS.current_weapon if GS.owned.has(GS.current_weapon) else String(GS.owned[0])
	setup_body("player", current, 0)
	anim_lod = false
	# carry the rifle on the right side so it stays visible from the
	# over-the-shoulder camera (the soldiers' cross-body carry hides it)
	anim.low_yaw = -0.33
	anim.low_drop = 0.75
	anim.low_off = Vector3(0.06, -0.08, -0.04)
	max_hp = GS.max_health()
	hp = clampf(GS.health, 1.0, max_hp)
	add_to_group("player")
	pivot = Node3D.new()
	pivot.name = "CamPivot"
	pivot.top_level = true
	add_child(pivot)
	# camera boom: collision handled with a few raycasts in _update_camera
	# (a SpringArm3D shape cast against the heightmap costs several ms)
	arm = Node3D.new()
	arm.name = "Boom"
	pivot.add_child(arm)
	cam = Camera3D.new()
	cam.name = "Camera"
	cam.far = 1600.0
	cam.near = 0.05
	arm.add_child(cam)
	cam.current = true
	FX.shake_requested.connect(_on_shake)
	GS.settings_changed.connect(_apply_settings)
	_apply_settings()
	cam_yaw = facing


func _apply_settings() -> void:
	base_fov = float(GS.settings.get("fov", 72.0))


func place(pos: Vector3, yaw: float) -> void:
	global_position = pos
	facing = yaw
	rotation.y = yaw
	cam_yaw = yaw
	cam_pitch = -0.12
	velocity = Vector3.ZERO
	if pivot:
		pivot.global_position = pos + Vector3(0, 1.6, 0)


# ------------------------------------------------------------------ input
func _unhandled_input(event: InputEvent) -> void:
	if not input_enabled or dead:
		return
	if event is InputEventMouseMotion and Input.mouse_mode == Input.MOUSE_MODE_CAPTURED:
		var mm := event as InputEventMouseMotion
		var sens := 0.0022 * float(GS.settings.get("mouse_sens", 1.0))
		if ads:
			sens *= 0.6 if not scoped else 0.22
		var inv := -1.0 if bool(GS.settings.get("invert_y", false)) else 1.0
		cam_yaw -= mm.relative.x * sens
		cam_pitch = clampf(cam_pitch - mm.relative.y * sens * inv, -1.25, 1.15)
	elif event.is_action_pressed("shoulder"):
		shoulder = -shoulder
	elif event.is_action_pressed("reload"):
		start_reload()
	elif event.is_action_pressed("grenade"):
		throw_grenade()
	elif event.is_action_pressed("medkit"):
		use_medkit()
	elif event.is_action_pressed("next_weapon"):
		_cycle_weapon(1)
	elif event.is_action_pressed("prev_weapon"):
		_cycle_weapon(-1)
	else:
		for i in 5:
			if event.is_action_pressed("weapon_" + str(i + 1)):
				var w: String = Data.WEAPON_ORDER[i]
				if GS.owned.has(w):
					switch_weapon(w)


func look_touch(turn: Vector2) -> void:
	## Camera look from a touch drag; turn is already in radians.
	if not input_enabled or dead:
		return
	var sens := float(GS.settings.get("touch_sens", 1.0))
	if ads:
		sens *= 0.6 if not scoped else 0.25
	# aim friction: the view slows down while the crosshair is on an enemy
	if _on_enemy() and bool(GS.settings.get("aim_assist", true)):
		sens *= 0.6
	var inv := -1.0 if bool(GS.settings.get("invert_y", false)) else 1.0
	cam_yaw -= turn.x * sens
	cam_pitch = clampf(cam_pitch - turn.y * sens * inv, -1.25, 1.15)


func _on_enemy() -> bool:
	return is_instance_valid(aim_node) and aim_node is Node and (aim_node as Node).is_in_group("soldier") \
			and int((aim_node as Node).get("team")) == 1 and not bool((aim_node as Node).get("dead"))


func _aim_assist(delta: float) -> void:
	## Touch screens only: while aiming or firing, gently pull the view onto
	## a visible enemy close to the crosshair.
	if not GS.touch_mode or not bool(GS.settings.get("aim_assist", true)) or not input_enabled:
		return
	var firing := Input.is_action_pressed("fire")
	if not (ads or firing):
		return
	var cone := deg_to_rad(7.0 if ads else 4.0)
	var origin := cam.global_position
	var fwd := -cam.global_transform.basis.z
	var best: Node3D = null
	var best_p := Vector3.ZERO
	var best_a := cone
	for n in get_tree().get_nodes_in_group("soldier"):
		if int(n.get("team")) != 1 or bool(n.get("dead")):
			continue
		var p: Vector3 = n.get_aim_point() if n.has_method("get_aim_point") else (n as Node3D).global_position + Vector3(0, 1.3, 0)
		var to := p - origin
		var d := to.length()
		if d < 2.0 or d > 140.0:
			continue
		var a := fwd.angle_to(to / d)
		if a < best_a:
			best_a = a
			best = n
			best_p = p
	if best == null:
		return
	var hit := Ballistics.ray(get_world_3d().direct_space_state, origin, best_p, Ballistics.MASK_BULLET, [get_rid()])
	if not hit.is_empty():
		var col: Object = hit["collider"]
		if col != best and not (col is Node and best.is_ancestor_of(col as Node)):
			return
	var local := cam.global_transform.basis.inverse() * (best_p - origin)
	var yaw_err := atan2(-local.x, -local.z)
	var pitch_err := atan2(local.y, Vector2(local.x, local.z).length())
	var f := 1.0 - exp(-delta * (4.0 if ads else 2.5))
	var step := 1.2 * delta
	cam_yaw += clampf(yaw_err * f, -step, step)
	cam_pitch = clampf(cam_pitch + clampf(pitch_err * f, -step, step), -1.25, 1.15)


func _cycle_weapon(d: int) -> void:
	if GS.owned.size() < 2:
		return
	var i := GS.owned.find(current)
	i = (i + d + GS.owned.size()) % GS.owned.size()
	switch_weapon(String(GS.owned[i]))


func switch_weapon(w: String) -> void:
	if w == current or dead or not GS.owned.has(w):
		return
	current = w
	GS.current_weapon = w
	reload_t = -1.0
	anim.reload_t = -1.0
	_switch_t = 0.4
	set_weapon_kind(w)
	Audio.play_2d("weapon_switch", -6.0)
	weapon_changed.emit(w)


# ------------------------------------------------------------------ frame
func _physics_process(delta: float) -> void:
	if dead:
		update_anim(delta)
		if not (is_on_floor() and anim.death_t >= 1.0):
			move_body(Vector3.ZERO, 6.0, delta)
		respawn_t -= delta
		return
	var wd: Dictionary = Data.WEAPONS[current]
	_fire_cd -= delta
	_fire_over = clampf(-_fire_cd, 0.0, delta) if _fire_cd + delta > 0.0 else 0.0
	_switch_t -= delta
	_medkit_cd -= delta
	_jump_cd -= delta
	_combat_t -= delta
	_hurt_snd -= delta
	max_hp = GS.max_health()

	# -------------------------------------------------------------- movement
	var iv := Vector2.ZERO
	if input_enabled:
		iv = Input.get_vector("move_left", "move_right", "move_forward", "move_back")
	var want_aim := input_enabled and Input.is_action_pressed("aim") and _switch_t <= 0.0 and throw_t < 0.0
	if input_enabled and Input.is_action_just_pressed("crouch"):
		set_crouch(not crouching)
	var want_sprint := input_enabled and Input.is_action_pressed("sprint") and iv.y < -0.3 and not want_aim and stamina > 1.0
	if want_sprint and crouching:
		set_crouch(false)
	sprinting = want_sprint and is_on_floor() and not crouching
	if sprinting:
		stamina = maxf(stamina - 20.0 * delta, 0.0)
		_stam_wait = 1.0
		if stamina <= 0.5:
			sprinting = false
	else:
		_stam_wait -= delta
		if _stam_wait <= 0.0:
			stamina = minf(stamina + 22.0 * delta, GS.stamina_max())
	ads = want_aim and not sprinting
	var speed := 4.3
	if crouching:
		speed = 2.2
	if ads:
		speed = minf(speed, 2.7)
	if sprinting:
		speed = 7.0
	speed *= GS.speed_mult()
	var move := Basis(Vector3.UP, cam_yaw) * Vector3(iv.x, 0.0, iv.y)
	if move.length() > 1.0:
		move = move.normalized()
	move_body(move * speed, 11.0, delta)
	if input_enabled and Input.is_action_just_pressed("jump") and is_on_floor() and _jump_cd <= 0.0 and stamina >= 8.0:
		if crouching:
			set_crouch(false)
		else:
			velocity.y = 5.4
			stamina -= 8.0
			_jump_cd = 0.4

	# -------------------------------------------------------------- facing
	var firing := input_enabled and Input.is_action_pressed("fire")
	if firing or ads:
		_combat_t = 1.6
	var face_cam := _combat_t > 0.0 or ads or throw_t >= 0.0
	if face_cam:
		turn_towards(cam_yaw, 14.0, delta)
	elif move.length() > 0.1:
		turn_towards(atan2(-move.x, -move.z), 9.0, delta)

	# -------------------------------------------------------------- aim
	_aim_assist(delta)
	_update_aim()
	var aim_from: Vector3 = global_position + Basis(Vector3.UP, facing) * Vector3(0.14, (1.05 if crouching else 1.42) * body_scale, 0.0)
	var ad := aim_point - aim_from
	var want_yaw := atan2(-ad.x, -ad.z)
	anim.aim_yaw = clampf(wrapf(want_yaw - facing, -PI, PI), -1.3, 1.3)
	anim.aim_pitch = atan2(ad.y, Vector2(ad.x, ad.z).length())
	anim.aiming = 1.0 if (ads or (_combat_t > 0.0 and not sprinting)) else 0.0
	anim.sprinting = sprinting
	anim.reload_t = reload_t / reload_len if reload_t >= 0.0 else -1.0
	anim.throw_t = throw_t / 0.9 if throw_t >= 0.0 else -1.0

	# -------------------------------------------------------------- weapon
	_bloom = maxf(_bloom - delta * 7.0, 0.0)
	var sp: float = float(wd["ads_spread"]) if ads else float(wd["spread"])
	sp *= GS.spread_mult()
	if crouching:
		sp *= 0.7
	var hsp := Vector2(velocity.x, velocity.z).length()
	sp *= 1.0 + clampf(hsp / 4.0, 0.0, 1.5) * (0.35 if ads else 0.8)
	if not is_on_floor():
		sp *= 2.0
	spread_now = sp + _bloom * (0.35 if ads else 0.7)
	if reload_t >= 0.0:
		reload_t += delta
		if reload_t >= reload_len:
			_finish_reload()
	if throw_t >= 0.0:
		throw_t += delta
		if throw_t >= 0.5 and not _thrown:
			_release_grenade()
		if throw_t >= 0.9:
			throw_t = -1.0
	if input_enabled and _switch_t <= 0.0 and throw_t < 0.0 and not sprinting:
		var auto: bool = wd["auto"]
		var pressed := Input.is_action_pressed("fire") if auto else Input.is_action_just_pressed("fire")
		if pressed and _fire_cd <= 0.0:
			if reload_t >= 0.0:
				if current == "shotgun" and int(GS.mags[current]) > 0:
					reload_t = -1.0
			if reload_t < 0.0:
				if int(GS.mags[current]) > 0:
					_fire(wd)
				else:
					Audio.play_2d("dry_fire", -6.0)
					_fire_cd = 0.3
					start_reload()
	var want_scope := ads and bool(wd.get("scope", false)) and _ads_s > 0.85 and reload_t < 0.0
	if want_scope != scoped:
		scoped = want_scope
		scope_changed.emit(scoped)

	# -------------------------------------------------------------- misc
	_update_interact(delta)
	_collect_pickups()
	_regen(delta)
	GS.health = hp
	update_anim(delta)


func _process(delta: float) -> void:
	# camera follows at render rate for smoothness
	_update_camera(delta)
	_update_camera_offsets(delta)


# ------------------------------------------------------------------ camera
func _update_camera(delta: float) -> void:
	_ads_s = move_toward(_ads_s, 1.0 if ads else 0.0, delta * 6.0)
	_shoulder_s = move_toward(_shoulder_s, shoulder, delta * 5.0)
	var target_h := (1.12 if crouching else 1.62) * body_scale
	if dead:
		# slow orbit looking down at the fallen body
		target_h = 0.9
		cam_pitch = lerpf(cam_pitch, -0.72, 1.0 - exp(-delta * 1.2))
		cam_yaw += delta * 0.12
	_pivot_y = lerpf(_pivot_y, target_h, 1.0 - exp(-delta * 8.0))
	var focus := global_position + Vector3(0, _pivot_y, 0)
	pivot.global_position = pivot.global_position.lerp(focus, 1.0 - exp(-delta * 22.0)) if pivot.global_position.distance_to(focus) < 3.0 else focus
	_cam_kick = _cam_kick.lerp(Vector2.ZERO, 1.0 - exp(-delta * 10.0))
	pivot.rotation = Vector3(cam_pitch + _cam_kick.y, cam_yaw + _cam_kick.x, 0.0)
	if dead:
		_arm_len = 4.2
		arm.position = Vector3.ZERO
	elif scoped:
		_arm_len = 0.0
		arm.position = Vector3(0.0, 0.03, 0.0)
	else:
		var l := lerpf(3.1, 1.45, _ads_s)
		if crouching:
			l -= 0.3
		_arm_len = l
		arm.position = Vector3(lerpf(0.58, 0.44, _ads_s) * _shoulder_s * _side_k, lerpf(0.0, 0.05, _ads_s), 0.0)
	_boom_collide(delta)
	var zoom: float = float(Data.WEAPONS[current]["zoom"])
	var fov := base_fov
	if scoped:
		fov = base_fov / zoom
	else:
		fov = lerpf(base_fov, base_fov / zoom, _ads_s)
	_sprint_fov = lerpf(_sprint_fov, 6.0 if sprinting else 0.0, 1.0 - exp(-delta * 4.0))
	cam.fov = lerpf(cam.fov, fov + _sprint_fov, 1.0 - exp(-delta * 14.0))
	# hide own body when the camera is inside it (scope / tight corners)
	var body_vis := not scoped and _hit_len > 0.45
	rig_root.visible = body_vis or dead


func _boom_collide(delta: float) -> void:
	var space := get_world_3d().direct_space_state
	var mask := 1 | 8 | 64
	var ex := [get_rid()]
	# 1) keep the over-the-shoulder offset out of walls
	var pv := pivot.global_position
	var side_target := arm.global_position
	var side_k := 1.0
	if side_target.distance_to(pv) > 0.05:
		var dir := (side_target - pv).normalized()
		var h := space.intersect_ray(PhysicsRayQueryParameters3D.create(pv, side_target + dir * 0.2, mask, ex))
		if not h.is_empty():
			side_k = clampf((pv.distance_to(h["position"]) - 0.2) / pv.distance_to(side_target), 0.0, 1.0)
	_side_k = lerpf(_side_k, side_k, 1.0 - exp(-delta * 12.0)) if side_k > _side_k else side_k
	# 2) pull the camera in front of anything between the boom and the lens
	var want := _arm_len
	if want > 0.01:
		var o := arm.global_position
		var b := arm.global_transform.basis
		var back := b.z
		for off in [Vector3.ZERO, b.y * 0.16, -b.y * 0.16, b.x * 0.16, -b.x * 0.16]:
			var from: Vector3 = o + off * 0.5
			var h2 := space.intersect_ray(PhysicsRayQueryParameters3D.create(from, from + back * (_arm_len + 0.22), mask, ex))
			if not h2.is_empty():
				want = minf(want, maxf(from.distance_to(h2["position"]) - 0.22, 0.05))
	if want < _hit_len:
		_hit_len = want
	else:
		_hit_len = lerpf(_hit_len, want, 1.0 - exp(-delta * 5.0))
	cam.position = Vector3(0.0, 0.0, _hit_len)


func _update_camera_offsets(delta: float) -> void:
	if _shake > 0.0:
		_shake = maxf(_shake - delta * 1.8, 0.0)
		var s := _shake * _shake * 0.35
		cam.h_offset = randf_range(-s, s)
		cam.v_offset = randf_range(-s, s)
	else:
		cam.h_offset = 0.0
		cam.v_offset = 0.0


func _update_aim() -> void:
	var origin := cam.global_position
	var fwd := -cam.global_transform.basis.z
	var skip := maxf((global_position + Vector3(0, 1.3, 0) - origin).dot(fwd), 0.0)
	var start := origin + fwd * skip
	var hit := Ballistics.ray(get_world_3d().direct_space_state, start, start + fwd * 900.0, Ballistics.MASK_BULLET, [get_rid()])
	if hit.is_empty():
		aim_point = start + fwd * 900.0
		aim_node = null
	else:
		aim_point = hit["position"]
		aim_node = hit["collider"]


func screen_angle_of(world_pos: Vector3) -> float:
	var d := world_pos - global_position
	var local := Basis(Vector3.UP, cam_yaw).inverse() * d
	return atan2(local.x, -local.z)


# ------------------------------------------------------------------ shooting
func _fire(wd: Dictionary) -> void:
	_fire_cd = 60.0 / float(wd["rpm"]) - _fire_over
	GS.mags[current] = int(GS.mags[current]) - 1
	var muzzle := muzzle_world()
	var origin := cam.global_position
	var fwd := -cam.global_transform.basis.z
	var skip := maxf((global_position + Vector3(0, 1.3, 0) - origin).dot(fwd), 0.0)
	var start := origin + fwd * skip
	var dmg := GS.weapon_damage(current)
	var space := get_world_3d().direct_space_state
	var ex := [get_rid()]
	var big := current == "shotgun" or current == "sniper" or current == "launcher"
	FX.muzzle_flash(muzzle, muzzle_dir_world(), big)
	Audio.play_2d(String(wd["sound"]), -1.0, 0.04)
	anim.recoil = 1.0
	var rec := float(wd["recoil"]) * (0.6 if ads else 1.0) * (0.75 if crouching else 1.0)
	cam_pitch = clampf(cam_pitch + rec * 0.011, -1.25, 1.15)
	cam_yaw += randf_range(-1.0, 1.0) * rec * 0.004
	_cam_kick += Vector2(randf_range(-0.004, 0.004), rec * 0.006)
	_bloom = minf(_bloom + rec * 0.55, 7.0)
	_combat_t = 2.0
	shot_fired.emit()
	_alert_enemies(global_position, 75.0 if current != "sniper" else 110.0)
	if wd.get("explosive", false):
		var r := Rocket.new()
		FX.root.add_child(r)
		var dir := Ballistics.spread_dir((aim_point - muzzle).normalized(), spread_now * 0.3)
		r.setup(muzzle + dir * 0.3, dir, 62.0, self)
		r.damage = dmg
		r.radius = float(wd.get("radius", 7.0))
		if int(GS.mags[current]) <= 0:
			get_tree().create_timer(0.5, false).timeout.connect(start_reload)
		return
	var pellets := int(wd["pellets"])
	var best_kind := -1
	var killed := false
	var range_m: float = wd["range"]
	for i in pellets:
		var dir := Ballistics.spread_dir((aim_point - start).normalized(), spread_now)
		var to := start + dir * range_m
		var hit := Ballistics.ray(space, start, to, Ballistics.MASK_BULLET, ex)
		var end := to if hit.is_empty() else (hit["position"] as Vector3)
		# the muzzle must see the same point (cover in front of the gun)
		var chest := global_position + Vector3(0, (1.0 if crouching else 1.38), 0)
		var block := Ballistics.ray(space, chest, end + (end - chest).normalized() * 0.05, Ballistics.MASK_BULLET, ex)
		if not block.is_empty() and (block["position"] as Vector3).distance_to(end) > 0.4:
			hit = block
			end = block["position"]
		var falloff := 1.0
		var dist := start.distance_to(end)
		if current == "shotgun":
			falloff = clampf(1.25 - dist / 30.0, 0.25, 1.0)
		elif dist > range_m * 0.6:
			falloff = 0.8
		if i == 0 or randf() < 0.3:
			FX.tracer(muzzle, end, 420.0)
		var res := Ballistics.apply_hit(hit, self, start, (end - start).normalized(), dmg * falloff)
		var z: int = res["zone"]
		if z >= 0:
			if res["killed"]:
				killed = true
				if z == 1:
					GS.counters["headshots"] = int(GS.counters.get("headshots", 0)) + 1
					GS.add_xp(10, "Tembakan kepala")
			if z == 1:
				best_kind = 1
			elif z == 0 and best_kind != 1:
				best_kind = 0
			elif z == 2 and best_kind < 0:
				best_kind = 3
	if killed:
		hit_marker.emit(2)
	elif best_kind >= 0:
		hit_marker.emit(best_kind)
	if current == "shotgun" or current == "sniper":
		get_tree().create_timer(0.28, false).timeout.connect(func() -> void:
			if not dead:
				Audio.play_2d("shotgun_pump" if current == "shotgun" else "reload", -10.0, 0.05))
	if int(GS.mags[current]) <= 0:
		get_tree().create_timer(0.25, false).timeout.connect(start_reload)


func _alert_enemies(p: Vector3, r: float) -> void:
	for n in get_tree().get_nodes_in_group("ai"):
		if n.has_method("hear") and (n as Node3D).global_position.distance_to(p) < r:
			n.hear(p, self)


func start_reload() -> void:
	if dead or reload_t >= 0.0 or throw_t >= 0.0:
		return
	var wd: Dictionary = Data.WEAPONS[current]
	var mag := GS.mag_size(current)
	var a: String = wd["ammo"]
	if int(GS.mags[current]) >= mag or int(GS.reserve.get(a, 0)) <= 0:
		if int(GS.reserve.get(a, 0)) <= 0 and int(GS.mags[current]) <= 0:
			GS.notify.emit("Amunisi habis!", "warn")
		return
	reload_len = GS.reload_time(current)
	reload_t = 0.0
	Audio.play_2d("shotgun_pump" if current == "shotgun" else "reload", -4.0, 0.03)


func _finish_reload() -> void:
	reload_t = -1.0
	var wd: Dictionary = Data.WEAPONS[current]
	var a: String = wd["ammo"]
	var need := GS.mag_size(current) - int(GS.mags[current])
	var take := mini(need, int(GS.reserve.get(a, 0)))
	GS.mags[current] = int(GS.mags[current]) + take
	GS.reserve[a] = int(GS.reserve[a]) - take
	GS.inventory_changed.emit()


func throw_grenade() -> void:
	if dead or throw_t >= 0.0 or GS.grenades <= 0 or _switch_t > 0.0:
		return
	reload_t = -1.0
	throw_t = 0.0
	_thrown = false
	Audio.play_2d("pin_pull", -6.0)


func _release_grenade() -> void:
	_thrown = true
	GS.grenades -= 1
	GS.inventory_changed.emit()
	var g := Grenade.new()
	g.thrower = self
	FX.root.add_child(g)
	var hand := rig_root.global_transform * anim.hand_r_pos
	var fwd := -cam.global_transform.basis.z
	g.global_position = hand + fwd * 0.3
	var dir := (fwd + Vector3.UP * 0.32).normalized()
	g.linear_velocity = dir * 17.0 + Vector3(velocity.x, 0.0, velocity.z) * 0.5
	g.angular_velocity = Vector3(randf_range(-8, 8), randf_range(-8, 8), randf_range(-8, 8))


func use_medkit() -> void:
	if dead or _medkit_cd > 0.0:
		return
	if GS.medkits <= 0:
		GS.notify.emit("Tidak punya Kotak P3K", "warn")
		return
	if hp >= max_hp - 0.5:
		GS.notify.emit("Kesehatan sudah penuh", "info")
		return
	GS.medkits -= 1
	hp = minf(hp + 60.0, max_hp)
	_medkit_cd = 1.0
	Audio.play_2d("medkit", -4.0)
	GS.notify.emit("+60 HP", "heal")
	GS.inventory_changed.emit()


# ------------------------------------------------------------------ damage
func _modify_damage(amount: float, _attacker: Node, kind: String) -> float:
	amount *= GS.damage_taken_mult()
	if kind == "headshot":
		amount *= 0.7
	if GS.armor > 0.0:
		var absorb := minf(GS.armor, amount * 0.55)
		GS.armor -= absorb
		amount -= absorb
	if invulnerable:
		amount = minf(amount, maxf(hp - max_hp * 0.4, 0.0))
	return amount


func _on_damaged(amount: float, attacker: Node, _kind: String) -> void:
	_regen_wait = 6.0
	var src := global_position
	if attacker is Node3D and is_instance_valid(attacker):
		src = (attacker as Node3D).global_position
	hurt.emit(screen_angle_of(src), amount)
	_shake = maxf(_shake, clampf(amount / 60.0, 0.15, 0.6))
	if _hurt_snd <= 0.0:
		Audio.play_2d("hurt", -6.0, 0.1)
		_hurt_snd = 0.6
	GS.health = hp


func _regen(delta: float) -> void:
	_regen_wait -= delta
	if _regen_wait > 0.0:
		return
	var cap := max_hp if in_base else max_hp * 0.35
	var rate := 9.0 if in_base else 3.0
	if hp < cap:
		hp = minf(hp + rate * delta, cap)
	if in_base and GS.armor < 50.0:
		GS.armor = minf(GS.armor + 4.0 * delta, 50.0)


func _on_died(_killer: Node) -> void:
	GS.counters["deaths"] = int(GS.counters.get("deaths", 0)) + 1
	respawn_t = 5.0
	reload_t = -1.0
	throw_t = -1.0
	if scoped:
		scoped = false
		scope_changed.emit(false)
	player_died.emit()


func respawn(pos: Vector3, yaw: float) -> void:
	revive(true)
	max_hp = GS.max_health()
	hp = max_hp
	GS.health = hp
	collision_layer = 2
	collision_mask = 1 | 4 | 8 | 16 | 64
	set_crouch(false)
	place(pos, yaw)
	stamina = GS.stamina_max()
	set_weapon_kind(current)
	rig_root.visible = true
	player_respawned.emit()


# ------------------------------------------------------------------ world interaction
func _update_interact(delta: float) -> void:
	var best: Node = null
	var best_d := 99.0
	var fwd := -Basis(Vector3.UP, cam_yaw).z
	for n in get_tree().get_nodes_in_group("interactable"):
		if not n.has_method("can_interact") or not n.can_interact(self):
			continue
		var p: Vector3 = (n as Node3D).global_position
		var d := p.distance_to(global_position)
		var r: float = float(n.get("radius")) if n.get("radius") != null else 2.3
		if d > r:
			continue
		var to := (p - global_position)
		to.y = 0.0
		var facing_ok := d < 1.2 or (to.normalized().dot(fwd) > 0.25)
		if not facing_ok:
			continue
		if d < best_d:
			best_d = d
			best = n
	if best != interact_target:
		interact_hold = 0.0
	interact_target = best
	if best == null or not input_enabled:
		interact_hold = 0.0
		return
	var ht: float = float(best.get("hold_time")) if best.get("hold_time") != null else 0.0
	if ht <= 0.0:
		if Input.is_action_just_pressed("interact"):
			best.interact(self)
	else:
		if Input.is_action_pressed("interact"):
			interact_hold += delta
			if interact_hold >= ht:
				interact_hold = 0.0
				best.interact(self)
		else:
			interact_hold = maxf(interact_hold - delta * 2.0, 0.0)


func _collect_pickups() -> void:
	for n in get_tree().get_nodes_in_group("pickup"):
		if (n as Node3D).global_position.distance_to(global_position + Vector3(0, 0.3, 0)) < 1.5:
			n.collect(self)


func _on_shake(s: float) -> void:
	_shake = maxf(_shake, s)
