extends AnimatableBody3D
## "Raksasa", the Legion heavy tank guarding Benteng Besi. Slowly patrols a
## short lane, traverses its turret toward the nearest enemy, fires main-gun
## shells (dodgeable) and coaxial machine-gun bursts. Only explosions hurt it.

const Vehicles = preload("res://scripts/gen/vehicles.gd")
const Ballistics = preload("res://scripts/combat/ballistics.gd")
const Rocket = preload("res://scripts/combat/rocket.gd")

const TURRET_Y := 1.67
const BARREL_POS := Vector3(0, 0.5, -1.8)

signal died(who: Node, killer: Node)
signal damaged(amount: float, attacker: Node)

var team := 1
var display_name := "Tank Raksasa"
var max_hp := 2400.0
var hp := 2400.0
var dead := false
var world: Node = null
var active := false

var hull: MeshInstance3D
var turret: Node3D
var turret_mi: MeshInstance3D
var barrel: Node3D
var barrel_mi: MeshInstance3D
var _turret_col: CollisionShape3D
var _engine: AudioStreamPlayer3D
var _home := Transform3D()
var _lane := 0.0
var _lane_dir := 1.0
var _lane_wait := 0.0
var _turret_yaw := 0.0
var _barrel_pitch := 0.0
var _target: Node3D = null
var _seen_t := 99.0
var _think_t := 0.0
var _gun_cd := 5.0
var _mg_cd := 2.0
var _mg_left := 0
var _mg_shot := 0.0
var _flash := 0.0
var _smoke: Node3D = null
var _hull_mat_flash: Array = []
var _rock := 0.0


func setup_tank(xf: Transform3D, w: Node) -> void:
	world = w
	_home = xf
	var parts: Dictionary = Vehicles.tank(false)
	hull = MeshInstance3D.new()
	hull.mesh = parts["hull"]
	add_child(hull)
	turret = Node3D.new()
	turret.position = Vector3(0, TURRET_Y, 0.3)
	hull.add_child(turret)
	turret_mi = MeshInstance3D.new()
	turret_mi.mesh = parts["turret"]
	turret.add_child(turret_mi)
	barrel = Node3D.new()
	barrel.position = BARREL_POS
	turret.add_child(barrel)
	barrel_mi = MeshInstance3D.new()
	barrel_mi.mesh = parts["barrel"]
	barrel.add_child(barrel_mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(4.3, 1.55, 7.0)
	cs.shape = bs
	cs.position = Vector3(0, 0.95, 0.05)
	add_child(cs)
	_turret_col = CollisionShape3D.new()
	var ts := BoxShape3D.new()
	ts.size = Vector3(2.7, 0.95, 3.6)
	_turret_col.shape = ts
	add_child(_turret_col)
	collision_layer = 8
	collision_mask = 0
	sync_to_physics = false
	set_meta("surface", "metal")
	add_to_group("damageable")
	add_to_group("vehicle")
	add_to_group("vehicle_enemy")
	global_transform = _ground_xf(xf.origin, _yaw_of(xf.basis))
	_update_turret_col()


static func _yaw_of(b: Basis) -> float:
	var f := -b.z
	return atan2(-f.x, -f.z)


func _ground_xf(p: Vector3, yaw: float) -> Transform3D:
	var t = world.terrain
	var g: float = t.height_at(p.x, p.z)
	var n: Vector3 = t.normal_at(p.x, p.z)
	var bs := Basis(Vector3.UP, yaw)
	var tilt := Vector3.UP.cross(n)
	if tilt.length() > 0.01:
		bs = Basis(tilt.normalized(), Vector3.UP.angle_to(n) * 0.8) * bs
	return Transform3D(bs, Vector3(p.x, g - 0.05, p.z))


func _update_turret_col() -> void:
	var b := Basis(Vector3.UP, _turret_yaw)
	_turret_col.transform = Transform3D(b, Vector3(0, TURRET_Y + 0.45, 0.3) + b * Vector3(0, 0, 0.0))


# ------------------------------------------------------------------ interface
func get_aim_point() -> Vector3:
	return global_position + global_transform.basis.y * 1.5


func explosion_radius_bonus() -> float:
	return 2.6


func take_damage(amount: float, attacker: Node = null, _point: Vector3 = Vector3.ZERO, kind: String = "bullet") -> void:
	if dead:
		return
	if attacker != null and is_instance_valid(attacker) and "team" in attacker and int(attacker.team) == team:
		return
	if kind != "explosion":
		return
	hp -= amount
	_flash = 1.0
	damaged.emit(amount, attacker)
	if attacker is Node3D and is_instance_valid(attacker) and attacker.is_in_group("player"):
		_target = attacker
		_seen_t = 0.0
	if hp < max_hp * 0.5 and _smoke == null:
		_smoke = FX.smoke_column(hull, Vector3(0, 1.8, 1.8), 0.6)
	if hp <= 0.0:
		hp = 0.0
		_die(attacker)


func _die(killer: Node) -> void:
	dead = true
	remove_from_group("damageable")
	remove_from_group("vehicle_enemy")
	var p := global_position + Vector3.UP * 1.6
	FX.explosion(p, 9.0, 120.0, self, 2.6, "explosion_big")
	get_tree().create_timer(0.35, false).timeout.connect(func():
		FX.explosion(p + Vector3(0, 1.2, 0.5), 5.0, 0.0, self, 1.6))
	var parts: Dictionary = Vehicles.tank(true)
	hull.mesh = parts["hull"]
	turret_mi.mesh = parts["turret"]
	barrel_mi.mesh = parts["barrel"]
	barrel.rotation.x = -0.25
	turret.rotation.y += randf_range(-0.6, 0.6)
	turret.position.y += 0.08
	FX.fire(hull, Vector3(0, 1.9, 0.6), 1.4, true, true)
	if _engine:
		_engine.stop()
	died.emit(self, killer)


# ------------------------------------------------------------------ behaviour
func _enemies() -> Array:
	var out: Array = []
	out.append_array(get_tree().get_nodes_in_group("player"))
	out.append_array(get_tree().get_nodes_in_group("team0"))
	return out


func _visible(n: Node3D) -> bool:
	var from := turret.global_position + Vector3.UP * 0.6
	var to: Vector3 = n.get_aim_point() if n.has_method("get_aim_point") else n.global_position + Vector3.UP
	var hit := Ballistics.ray(get_world_3d().direct_space_state, from, to, Ballistics.MASK_LOS | 2 | 4, [get_rid()])
	return hit.is_empty() or hit.get("collider") == n


func _physics_process(delta: float) -> void:
	if dead:
		return
	var pl := get_tree().get_first_node_in_group("player") as Node3D
	var near := pl != null and pl.global_position.distance_to(global_position) < 150.0
	if near != active:
		active = near
		if active and _engine == null:
			_engine = Audio.make_loop_player("tank_engine", self, 2.0, 12.0)
		if _engine:
			if active:
				_engine.play()
			else:
				_engine.stop()
	if _flash > 0.0:
		_flash = maxf(_flash - delta * 4.0, 0.0)
	if not active:
		return
	_seen_t += delta
	_think_t -= delta
	if _think_t <= 0.0:
		_think_t = 0.4
		var best: Node3D = null
		var best_d := 120.0
		for e in _enemies():
			if not is_instance_valid(e) or bool(e.get("dead")):
				continue
			var d := (e as Node3D).global_position.distance_to(global_position)
			var lim := best_d if not e.is_in_group("player") else best_d + 25.0
			if d < lim and _visible(e):
				best = e
				best_d = d
		if best != null:
			_target = best
			_seen_t = 0.0
	if _target != null and (not is_instance_valid(_target) or bool(_target.get("dead"))):
		_target = null
	_drive(delta)
	_aim_and_fire(delta)
	_update_turret_col()


func _drive(delta: float) -> void:
	# patrol 8 m back and forth along the hull axis, pausing at each end
	if _lane_wait > 0.0:
		_lane_wait -= delta
		return
	var speed := 1.6
	_lane += _lane_dir * speed * delta
	if absf(_lane) > 8.0:
		_lane = clampf(_lane, -8.0, 8.0)
		_lane_dir = -_lane_dir
		_lane_wait = randf_range(4.0, 8.0)
	var yaw := _yaw_of(_home.basis)
	var fwd := -Basis(Vector3.UP, yaw).z
	var p := _home.origin + fwd * _lane
	var xf := _ground_xf(p, yaw)
	_rock = lerpf(_rock, _lane_dir * 0.01, delta * 2.0)
	xf.basis = xf.basis * Basis(Vector3.RIGHT, _rock * sin(Time.get_ticks_msec() * 0.004))
	global_transform = xf


func _aim_and_fire(delta: float) -> void:
	var want_yaw := 0.0
	var want_pitch := 0.0
	var aim := Vector3.ZERO
	if _target != null and _seen_t < 6.0:
		aim = (_target.get_aim_point() if _target.has_method("get_aim_point") else _target.global_position)
		var local: Vector3 = hull.global_transform.affine_inverse() * aim
		var rel: Vector3 = local - turret.position
		want_yaw = atan2(-rel.x, -rel.z)
		var flat := Vector2(rel.x, rel.z).length()
		want_pitch = clampf(atan2(rel.y - BARREL_POS.y, flat), -0.12, 0.3)
	var dy := wrapf(want_yaw - _turret_yaw, -PI, PI)
	_turret_yaw = wrapf(_turret_yaw + clampf(dy, -0.55 * delta, 0.55 * delta), -PI, PI)
	_barrel_pitch = move_toward(_barrel_pitch, want_pitch, 0.4 * delta)
	turret.rotation.y = _turret_yaw
	barrel.rotation.x = _barrel_pitch
	if _target == null or _seen_t > 2.0:
		return
	var on_target := absf(dy) < 0.06
	_gun_cd -= delta
	_mg_cd -= delta
	if on_target and _gun_cd <= 0.0 and _seen_t < 0.6:
		_fire_main(aim)
		_gun_cd = randf_range(5.5, 7.5)
	if absf(dy) < 0.35 and _mg_left <= 0 and _mg_cd <= 0.0 and aim.distance_to(global_position) < 75.0:
		_mg_left = randi_range(8, 16)
	if _mg_left > 0:
		_mg_shot -= delta
		if _mg_shot <= 0.0:
			_mg_shot = 60.0 / 600.0
			_mg_left -= 1
			_fire_mg(aim)
			if _mg_left <= 0:
				_mg_cd = randf_range(1.2, 2.4)


func _muzzle() -> Transform3D:
	return barrel.global_transform * Transform3D(Basis(), Vector3(0, 0, -4.7))


func _fire_main(aim: Vector3) -> void:
	var m := _muzzle()
	var from := m.origin
	var dir := (aim - from).normalized()
	dir = Ballistics.spread_dir(dir, 1.2)
	var r := Rocket.new()
	r.damage = 140.0
	r.radius = 6.0
	r.size = 1.6
	r.drop = 1.0
	FX.root.add_child(r)
	r.setup(from, dir, 95.0, self, true)
	FX.muzzle_flash(from, -m.basis.z, true)
	Audio.play_3d("cannon_shot", from, 8.0, 0.05, 25.0, 900.0)
	var tw := barrel_mi.create_tween()
	barrel_mi.position.z = 0.55
	tw.tween_property(barrel_mi, "position:z", 0.0, 0.6).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	for n in get_tree().get_nodes_in_group("player"):
		var d := (n as Node3D).global_position.distance_to(from)
		if d < 60.0:
			FX.shake_requested.emit(clampf(1.0 - d / 60.0, 0.1, 0.8) * 0.6)


func _fire_mg(aim: Vector3) -> void:
	var m := turret.global_transform * Transform3D(Basis(), Vector3(0.45, 0.55, -2.2))
	var from := m.origin
	var dir := (aim - from).normalized()
	var acc := 0.22
	if _target.is_in_group("player") and bool(_target.get("crouching")):
		acc *= 0.7
	var hit_it := randf() < acc
	var to := aim
	if hit_it:
		to += Vector3(randf_range(-0.15, 0.15), randf_range(-0.3, 0.2), randf_range(-0.15, 0.15))
	else:
		var side := dir.cross(Vector3.UP).normalized()
		to += side * randf_range(-2.0, 2.0) + Vector3.UP * randf_range(-1.0, 1.2)
	dir = (to - from).normalized()
	var hit := Ballistics.ray(get_world_3d().direct_space_state, from, from + dir * 120.0, Ballistics.MASK_BULLET, [get_rid()])
	var end: Vector3 = from + dir * 120.0 if hit.is_empty() else hit["position"]
	Ballistics.apply_hit(hit, self, from, dir, 7.0)
	FX.muzzle_flash(from, dir, false)
	FX.tracer(from, end, 340.0)
	Audio.play_3d("mg_shot", from, 1.0, 0.06, 10.0, 450.0)
	if not hit.is_empty() and not (hit.get("collider") is Node and (hit.get("collider") as Node).is_in_group("player")):
		for pl in get_tree().get_nodes_in_group("player"):
			var hp3: Vector3 = (pl as Node3D).global_position + Vector3.UP * 1.5
			var c := Ballistics.closest_on_segment(from, end, hp3)
			if c.distance_to(hp3) < 2.0:
				Audio.play_3d("whiz", c, -2.0, 0.2, 3.0, 20.0)
