extends CharacterBody3D
## Shared body for every human in the game (player, enemies, allies, NPCs):
## procedural rig + animator, health, hit zones, footsteps, death and
## weapon drop. Subclasses drive `move_dir`, aim and the weapon.

const SM = preload("res://scripts/gen/soldier_model.gd")
const WM = preload("res://scripts/gen/weapon_models.gd")
const Anim = preload("res://scripts/actors/soldier_anim.gd")
const WATER_Y := 1.0

signal died(who: Node, killer: Node)
signal damaged(amount: float, attacker: Node)

var team := 1
var variant := "rifleman"
var display_name := "Prajurit"
var max_hp := 100.0
var hp := 100.0
var dead := false
var world: Node = null

var rig: Dictionary = {}
var rig_root: Node3D
var skel: Skeleton3D
var anim: Anim
var weapon_mi: MeshInstance3D
var weapon_kind := ""
var weapon: Dictionary = {}
var col_shape: CollisionShape3D
var capsule: CapsuleShape3D

var facing := 0.0
var crouching := false
var gravity := 19.0
var in_water := false
var body_scale := 1.0
var anim_lod := true

var _flash := 0.0
var _anim_acc := 0.0
var _anim_frame := 0
var _last_phase := 0.0
var _step_i := 0
var _corpse_t := 0.0


func setup_body(v: String, wkind: String, skin_tone: int = -1) -> void:
	variant = v
	_anim_acc = randf() * 0.1   # spread the distant pose updates over different frames
	rig = SM.build_rig(v, skin_tone)
	rig_root = rig["root"]
	skel = rig["skel"]
	body_scale = float(rig["scale"])
	add_child(rig_root)
	weapon_mi = MeshInstance3D.new()
	weapon_mi.name = "Weapon"
	weapon_mi.layers = 2
	rig_root.add_child(weapon_mi)
	anim = Anim.new()
	anim.setup(skel, weapon_mi, {})
	set_weapon_kind(wkind)
	col_shape = CollisionShape3D.new()
	capsule = CapsuleShape3D.new()
	capsule.radius = 0.32
	capsule.height = 1.8 * body_scale
	col_shape.shape = capsule
	col_shape.position = Vector3(0, capsule.height * 0.5, 0)
	add_child(col_shape)
	floor_max_angle = deg_to_rad(48.0)
	floor_snap_length = 0.35
	# never inherit velocity from other people standing under us (stacked
	# capsules would otherwise launch each other into the sky)
	platform_floor_layers = 1 | 8 | 16 | 64
	platform_on_leave = CharacterBody3D.PLATFORM_ON_LEAVE_DO_NOTHING
	add_to_group("damageable")
	add_to_group("soldier")


func set_weapon_kind(k: String) -> void:
	weapon_kind = k
	if k == "":
		weapon = WM.get_weapon("rifle")
		weapon_mi.visible = false
		anim.pose = "unarmed" if anim.pose == "armed" else anim.pose
	else:
		weapon = WM.get_weapon(k)
		weapon_mi.mesh = weapon["mesh"]
		weapon_mi.visible = true
	anim.set_weapon(weapon)


func set_crouch(c: bool) -> void:
	if c == crouching:
		return
	if not c:
		# stand up only if there is head room
		var q := PhysicsShapeQueryParameters3D.new()
		var cs := CapsuleShape3D.new()
		cs.radius = 0.28
		cs.height = 1.75 * body_scale
		q.shape = cs
		q.transform = Transform3D(Basis(), global_position + Vector3(0, cs.height * 0.5 + 0.05, 0))
		q.collision_mask = 1
		q.exclude = [get_rid()]
		if not get_world_3d().direct_space_state.intersect_shape(q, 1).is_empty():
			return
	crouching = c
	capsule.height = (1.25 if c else 1.8) * body_scale
	col_shape.position = Vector3(0, capsule.height * 0.5, 0)


# ------------------------------------------------------------------ queries
func get_aim_point() -> Vector3:
	return global_position + Vector3(0, (0.95 if crouching else 1.3) * body_scale, 0)


func head_world() -> Vector3:
	if rig_root == null:
		return global_position + Vector3.UP * 1.65
	return rig_root.global_transform * anim.head_pos


func muzzle_world() -> Vector3:
	return rig_root.global_transform * anim.muzzle_pos


func muzzle_dir_world() -> Vector3:
	return (rig_root.global_transform.basis * anim.muzzle_dir).normalized()


func eye_world() -> Vector3:
	return head_world() + Vector3(0, 0.02, 0)


func is_head_hit(from: Vector3, dir: Vector3) -> bool:
	var h := head_world()
	var t := (h - from).dot(dir)
	var closest := from + dir * maxf(t, 0.0)
	return closest.distance_to(h) < 0.15 * body_scale


func ground_y() -> float:
	if world and world.terrain:
		return world.terrain.height_at(global_position.x, global_position.z)
	return global_position.y


# ------------------------------------------------------------------ damage
func bullet_hit(dmg: float, attacker: Node, from: Vector3, dir: Vector3, point: Vector3) -> int:
	## Returns 1 for a headshot, 0 for a body hit, -1 if ignored.
	if dead:
		return -1
	if attacker != null and attacker != self and is_instance_valid(attacker) and "team" in attacker and int(attacker.team) == team:
		return -1
	var head := is_head_hit(from, dir)
	var mult := 2.4 if head else 1.0
	if not head and point.y - global_position.y < 0.75 * body_scale:
		mult = 0.8
	FX.blood(point, -dir)
	take_damage(dmg * mult, attacker, point, "headshot" if head else "bullet")
	return 1 if head else 0


func take_damage(amount: float, attacker: Node = null, point: Vector3 = Vector3.ZERO, kind: String = "bullet") -> void:
	if dead or amount <= 0.0:
		return
	if attacker != null and attacker != self and is_instance_valid(attacker) and "team" in attacker and int(attacker.team) == team:
		if kind != "explosion":
			return
		amount *= 0.25
	amount = _modify_damage(amount, attacker, kind)
	if amount <= 0.0:
		return
	hp -= amount
	_flash = 1.0
	var from_dir := Vector3.ZERO
	if attacker is Node3D and is_instance_valid(attacker):
		from_dir = (global_position - (attacker as Node3D).global_position)
	elif point != Vector3.ZERO:
		from_dir = global_position - point
	from_dir.y = 0.0
	if from_dir.length_squared() > 0.001:
		anim.hit(global_transform.basis.inverse() * from_dir.normalized(), clampf(amount / 40.0, 0.3, 1.5))
	damaged.emit(amount, attacker)
	_on_damaged(amount, attacker, kind)
	if hp <= 0.0:
		hp = 0.0
		die(attacker, from_dir, kind)


func _modify_damage(amount: float, _attacker: Node, _kind: String) -> float:
	return amount


func _on_damaged(_amount: float, _attacker: Node, _kind: String) -> void:
	pass


func die(killer: Node, dir: Vector3 = Vector3.ZERO, _kind: String = "bullet") -> void:
	if dead:
		return
	dead = true
	remove_from_group("damageable")
	collision_layer = 0
	collision_mask = 1
	velocity = Vector3.ZERO
	var d := dir
	if d.length_squared() < 0.001:
		d = global_transform.basis.z
	anim.die(global_transform.basis.inverse() * d.normalized())
	_drop_weapon()
	if global_position.distance_to(_cam_pos()) < 40.0:
		Audio.play_3d("body_fall", global_position, -4.0, 0.1, 4.0, 40.0)
	died.emit(self, killer)
	_on_died(killer)


func _on_died(_killer: Node) -> void:
	pass


func _drop_weapon() -> void:
	if weapon_mi == null or not weapon_mi.visible or world == null:
		return
	var xf := weapon_mi.global_transform
	var w := MeshInstance3D.new()
	w.mesh = weapon_mi.mesh
	w.layers = 2
	world.props.add_child(w)
	w.global_transform = xf
	weapon_mi.visible = false
	var gp: Vector3 = world.terrain.ground_point(xf.origin.x + randf_range(-0.4, 0.4), xf.origin.z + randf_range(-0.4, 0.4))
	var yaw := randf() * TAU
	var final := Transform3D(Basis(Vector3.UP, yaw) * Basis(Vector3.BACK, PI * 0.5), gp + Vector3(0, 0.04, 0))
	var tw := w.create_tween()
	tw.tween_property(w, "global_transform", final, 0.55).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	get_tree().create_timer(40.0, false).timeout.connect(w.queue_free)


func revive(full: bool = true) -> void:
	dead = false
	hp = max_hp if full else max_hp * 0.5
	anim.reset()
	add_to_group("damageable")
	if weapon_kind != "":
		weapon_mi.visible = true


# ------------------------------------------------------------------ movement
func move_body(desired: Vector3, accel: float, delta: float) -> void:
	## desired = horizontal velocity in world space.
	if world and world.terrain:
		var gy: float = world.terrain.height_at(global_position.x, global_position.z)
		in_water = gy < WATER_Y - 0.25 and global_position.y < WATER_Y + 0.2
		if global_position.y < gy - 3.0:
			# fell through the world (bad spawn or tunnelling): put it back
			global_position.y = gy + 0.3
			velocity = Vector3.ZERO
	if in_water:
		desired *= 0.55
	var hv := Vector3(velocity.x, 0.0, velocity.z)
	var a := accel if is_on_floor() else accel * 0.25
	hv = hv.lerp(desired, 1.0 - exp(-a * delta))
	velocity.x = hv.x
	velocity.z = hv.z
	if not is_on_floor():
		velocity.y -= gravity * delta
	elif velocity.y < 0.0:
		velocity.y = -0.5
	move_and_slide()


func turn_towards(yaw: float, speed: float, delta: float) -> void:
	var diff := wrapf(yaw - facing, -PI, PI)
	facing += clampf(diff, -speed * delta, speed * delta)
	facing = wrapf(facing, -PI, PI)
	rotation.y = facing


# ------------------------------------------------------------------ animation
func _cam_pos() -> Vector3:
	var cam := get_viewport().get_camera_3d()
	return cam.global_position if cam else global_position


func update_anim(delta: float) -> void:
	## Drive the animator with LOD by distance to the camera.
	if anim == null:
		return
	if _flash > 0.0:
		_flash = maxf(_flash - delta * 6.0, 0.0)
		(rig["mat"] as ShaderMaterial).set_shader_parameter("hit_flash", _flash)
	var lv := global_transform.basis.inverse() * Vector3(velocity.x, 0.0, velocity.z)
	anim.velocity = lv
	anim.crouch = 1.0 if crouching else 0.0
	anim.airborne = not is_on_floor() and not dead and absf(velocity.y) > 1.5
	_anim_acc += delta
	_anim_frame += 1
	if dead and anim.death_t >= 1.0:
		return
	# time between pose updates by distance (in seconds, so it means the same
	# at 30 and 60 physics ticks and when the AI itself ticks less often)
	var interval := 0.0
	if anim_lod:
		var cam := get_viewport().get_camera_3d()
		if cam:
			var to := global_position - cam.global_position
			var d := to.length()
			var behind := to.dot(-cam.global_transform.basis.z) < -2.0
			if d > 150.0:
				interval = 10.0 / 60.0
			elif d > 80.0:
				interval = 4.0 / 60.0
			elif d > 35.0:
				interval = 2.0 / 60.0
			if behind and d > 8.0:
				interval = maxf(interval, 6.0 / 60.0)
	if _anim_acc + 0.0005 < interval:
		return
	var dt := minf(_anim_acc, 0.25)
	_anim_acc = 0.0
	anim.update(dt)
	_footsteps()


func _footsteps() -> void:
	if dead or not is_on_floor():
		_last_phase = anim.phase
		return
	var sp := Vector2(velocity.x, velocity.z).length()
	if sp < 1.0:
		_last_phase = anim.phase
		return
	var p := anim.phase
	var crossed := (_last_phase < PI and p >= PI) or (p < _last_phase)
	_last_phase = p
	if crossed:
		var d := global_position.distance_to(_cam_pos())
		if d < 28.0:
			_step_i = (_step_i + 1) % 4
			var vol := -16.0 if crouching else (-8.0 if sp > 4.5 else -12.0)
			if in_water:
				Audio.play_3d("impact_dirt" + str(1 + _step_i % 3), global_position, vol - 2.0, 0.2, 3.0, 30.0)
			else:
				Audio.play_3d("step" + str(_step_i + 1), global_position, vol, 0.12, 3.0, 30.0)
