extends RefCounted
## Procedural animation for the soldier rig (scripts/gen/soldier_model.gd):
## gait with foot IK, crouch / kneel, bladed aiming stance, weapon placement,
## two-bone arm IK onto the weapon grips, reload, recoil, grenade throw, hit
## flinch, idle poses for NPCs and a death fall. Everything is computed in
## model space (rig root space, character facing -Z) and written to the
## Skeleton3D as local bone rotations.

const SM = preload("res://scripts/gen/soldier_model.gd")

var skel: Skeleton3D
var weapon_node: Node3D
var weapon: Dictionary = {}

# ------------------------------------------------------------------ inputs
var velocity := Vector3.ZERO      ## model-space horizontal velocity (m/s)
var crouch := 0.0                 ## 0..1
var aim_pitch := 0.0              ## radians, + up
var aim_yaw := 0.0                ## upper-body yaw relative to facing, + left
var aiming := 0.0                 ## 0 low ready, 1 shouldered
var sprinting := false
var airborne := false
## low-ready carry: yaw across the body, how far the muzzle drops (0..1)
## and where the stock sits relative to the shoulder pocket
var low_yaw := 0.42
var low_drop := 1.0
var low_off := Vector3(-0.03, -0.06, -0.03)
var pose := "armed"               ## armed, relaxed, crossed, hips, behind, unarmed
var reload_t := -1.0              ## 0..1 while reloading
var throw_t := -1.0               ## 0..1 while throwing
var recoil := 0.0                 ## set to 1 on each shot, decays here
var talk := 0.0                   ## NPC talking nod
var look_target := Vector3.INF    ## model-space point for the head to look at

# ------------------------------------------------------------------ outputs
var head_pos := Vector3(0, 1.66, -0.01)
var muzzle_pos := Vector3(0, 1.4, -0.8)
var muzzle_dir := Vector3.FORWARD
var hand_r_pos := Vector3(0.2, 1.0, -0.3)
var weapon_xf := Transform3D()
var chest_pos := Vector3(0, 1.3, 0)

# ------------------------------------------------------------------ state
var phase := 0.0
var dead := false
var death_t := 0.0
var death_dir := Vector3.BACK
var death_var := 0
var _crouch_s := 0.0
var _aim_s := 0.0
var _sprint_s := 0.0
var _move_w := 0.0
var _reload_w := 0.0
var _throw_w := 0.0
var _vel_s := Vector3.ZERO
var _t := 0.0
var _kick := Vector3.ZERO
var _kick_v := Vector3.ZERO
var _recoil_s := 0.0
var _air_s := 0.0
var _rot: Array = []
var _dead_from: Array = []
var _off: Array = []
var _sway := Vector2.ZERO


func setup(sk: Skeleton3D, wnode: Node3D, w: Dictionary) -> void:
	skel = sk
	weapon_node = wnode
	weapon = w
	_rot.resize(SM.BONE_NAMES.size())
	_off.resize(SM.BONE_NAMES.size())
	for i in SM.BONE_NAMES.size():
		_rot[i] = Quaternion()
		var p: int = SM.BONE_PARENT[i]
		_off[i] = (SM.BONE_POS[i] as Vector3) - ((SM.BONE_POS[p] as Vector3) if p >= 0 else Vector3.ZERO)
	_t = randf() * 10.0
	phase = randf() * TAU


func set_weapon(w: Dictionary) -> void:
	weapon = w


func reset() -> void:
	dead = false
	death_t = 0.0
	if skel:
		skel.set_bone_pose_rotation(SM.B_ROOT, Quaternion())
		skel.set_bone_pose_position(SM.B_ROOT, Vector3.ZERO)


func hit(dir_model: Vector3, strength: float = 1.0) -> void:
	## Flinch away from a hit; dir_model = direction the bullet travelled.
	_kick_v += Vector3(dir_model.z, 0.0, -dir_model.x) * 5.0 * strength + Vector3(0, randf_range(-2, 2), 0) * strength


func die(dir_model: Vector3) -> void:
	if dead:
		return
	dead = true
	death_t = 0.0
	var d := Vector3(dir_model.x, 0.0, dir_model.z)
	if d.length_squared() < 0.01:
		d = Vector3.BACK
	# bodies fall onto their back or front only: a sideways fall would
	# stand the spread arms straight up into the air
	var fz := signf(d.z) if absf(d.z) > 0.08 else (1.0 if randf() < 0.6 else -1.0)
	death_dir = Vector3(clampf(d.x, -0.3, 0.3), 0.0, fz).normalized()
	death_var = randi() % 3
	_dead_from = _rot.duplicate()


# ------------------------------------------------------------------ helpers
static func _ik(s: Vector3, t: Vector3, l1: float, l2: float, pole: Vector3) -> Array:
	## Two-bone IK. Returns [elbow, reached_target].
	var d := t - s
	var dist := d.length()
	var u := d / dist if dist > 0.0001 else Vector3.DOWN
	var reach := l1 + l2 - 0.0005
	var mn := absf(l1 - l2) + 0.001
	var dc := clampf(dist, mn, reach)
	var a := (l1 * l1 - l2 * l2 + dc * dc) / (2.0 * dc)
	var h := sqrt(maxf(l1 * l1 - a * a, 0.0))
	var pp := pole - u * u.dot(pole)
	if pp.length_squared() < 0.000001:
		pp = Vector3.FORWARD - u * u.z
	pp = pp.normalized()
	var e := s + u * a + pp * h
	var tt := s + u * dc
	return [e, tt]


static func _limb_bases(s: Vector3, e: Vector3, t: Vector3, pole: Vector3, knee: bool) -> Array:
	## Global bases for a 2-bone limb whose rest direction is -Y with the
	## hinge on local X (arms fold toward -Z, knees fold toward +Z).
	var y1 := (s - e).normalized()
	var f := (t - e).normalized()
	var perp := f - y1 * y1.dot(f)
	var z1: Vector3
	if perp.length_squared() > 0.00004:
		z1 = perp.normalized() if knee else -perp.normalized()
	else:
		var pp := pole - y1 * y1.dot(pole)
		z1 = (-pp.normalized()) if knee else pp.normalized()
	var x1 := y1.cross(z1).normalized()
	z1 = x1.cross(y1).normalized()
	var b1 := Basis(x1, y1, z1)
	var y2 := (e - t).normalized()
	var z2 := x1.cross(y2).normalized()
	var x2 := y2.cross(z2).normalized()
	var b2 := Basis(x2, y2, z2)
	return [b1, b2]


static func _hb(fwd: Vector3, palm: Vector3, left: bool) -> Basis:
	var y := -fwd.normalized()
	var x := palm.normalized() if left else -palm.normalized()
	x = (x - y * y.dot(x)).normalized()
	var z := x.cross(y)
	return Basis(x, y, z)


static func _path(keys: Array, t: float) -> Variant:
	## keys = [[t0, value0], [t1, value1], ...] (Vector3 or Transform3D)
	if t <= float(keys[0][0]):
		return keys[0][1]
	for i in keys.size() - 1:
		var a: Array = keys[i]
		var b: Array = keys[i + 1]
		if t <= float(b[0]):
			var w := smoothstep(float(a[0]), float(b[0]), t)
			if a[1] is Transform3D:
				return (a[1] as Transform3D).interpolate_with(b[1] as Transform3D, w)
			return (a[1] as Vector3).lerp(b[1] as Vector3, w)
	return keys[keys.size() - 1][1]


func _setr(i: int, b: Basis) -> void:
	_rot[i] = b.get_rotation_quaternion()


# ------------------------------------------------------------------ main
func update(delta: float) -> void:
	if skel == null:
		return
	_t += delta
	if dead:
		_update_dead(delta)
		return
	var off := _off
	_crouch_s = move_toward(_crouch_s, crouch, delta * 4.5)
	_aim_s = move_toward(_aim_s, aiming, delta * 7.0)
	_sprint_s = move_toward(_sprint_s, 1.0 if sprinting else 0.0, delta * 5.0)
	_reload_w = move_toward(_reload_w, 1.0 if reload_t >= 0.0 else 0.0, delta * 6.0)
	_throw_w = move_toward(_throw_w, 1.0 if throw_t >= 0.0 else 0.0, delta * 8.0)
	_air_s = move_toward(_air_s, 1.0 if airborne else 0.0, delta * 6.0)
	_vel_s = _vel_s.lerp(Vector3(velocity.x, 0.0, velocity.z), 1.0 - exp(-delta * 12.0))
	var speed := _vel_s.length()
	_move_w = move_toward(_move_w, clampf(speed / 1.2, 0.0, 1.0), delta * 5.0)
	_recoil_s = maxf(_recoil_s, recoil)
	recoil = 0.0
	_recoil_s = move_toward(_recoil_s, 0.0, delta * 9.0)
	# hit flinch spring
	# sub-stepped so long LOD frames can't make the spring explode
	var rem := delta
	while rem > 0.00001:
		var h := minf(rem, 1.0 / 60.0)
		_kick_v += (-_kick * 90.0 - _kick_v * 12.0) * h
		_kick += _kick_v * h
		rem -= h

	var run := clampf((speed - 3.2) / 2.5, 0.0, 1.0)
	var cycle := lerpf(1.3, 2.7, clampf((speed - 1.0) / 5.0, 0.0, 1.0)) * lerpf(1.0, 0.72, _crouch_s)
	if speed > 0.05:
		phase = fmod(phase + TAU * speed * delta / cycle, TAU)
	var stride := cycle * 0.5
	var md := _vel_s / speed if speed > 0.05 else Vector3.FORWARD
	var mw := _move_w * (1.0 - _air_s)
	var kneel := _crouch_s * (1.0 - _move_w) * (1.0 - _air_s)
	var armed := pose == "armed"
	var blade: float = float(weapon.get("blade", 1.0)) if armed else 0.0
	var blade_w := blade * _aim_s * (1.0 - _sprint_s)

	# ---------------------------------------------------------------- hips
	var bob := (0.016 + 0.035 * run) * mw
	var hip_y := lerpf(0.955, 0.66, _crouch_s) - 0.012 * mw - bob * (0.5 - 0.5 * cos(2.0 * phase))
	hip_y -= kneel * 0.16
	hip_y -= _air_s * 0.04
	var hip_x := 0.018 * cos(phase) * mw
	var hip_z := _crouch_s * 0.05 + kneel * 0.02
	var md_yaw := atan2(-md.x, -md.z)
	if absf(md_yaw) > PI * 0.5:
		md_yaw -= signf(md_yaw) * PI
	var hips_yaw := md_yaw * 0.45 * mw * (1.0 - _sprint_s * 0.5) - 0.35 * blade_w * (1.0 - _move_w)
	hips_yaw += 0.07 * sin(phase) * mw
	var hips_roll := 0.03 * cos(phase) * mw
	var hips_pitch := -0.06 * _crouch_s - 0.05 * run
	var gh := Transform3D(Basis(Vector3.UP, hips_yaw) * Basis(Vector3.RIGHT, hips_pitch) * Basis(Vector3.BACK, hips_roll), Vector3(hip_x, hip_y, hip_z))
	_setr(SM.B_HIPS, gh.basis)

	# ---------------------------------------------------------------- spine
	var blade_yaw := -0.62 * blade_w
	var upper_yaw := aim_yaw + blade_yaw - hips_yaw
	var lean := -0.1 * _crouch_s - 0.2 * run - 0.06 * mw * (1.0 - run) - 0.12 * _sprint_s + 0.15 * kneel
	var pitch_body := clampf(aim_pitch, -1.2, 1.2) * (1.0 - _sprint_s)
	var breath := sin(_t * 1.6) * 0.012
	var counter := -0.09 * sin(phase) * mw
	var sp_local := Basis(Vector3.RIGHT, lean * 0.5 + pitch_body * 0.25 + breath * 0.5 + _kick.x * 0.5) * Basis(Vector3.UP, upper_yaw * 0.4 + counter * 0.5 + _kick.y * 0.5) * Basis(Vector3.BACK, _kick.z * 0.5)
	var gs: Transform3D = gh * Transform3D(sp_local, off[SM.B_SPINE])
	_setr(SM.B_SPINE, sp_local)
	var ch_local := Basis(Vector3.RIGHT, lean * 0.5 + pitch_body * 0.35 + breath + _kick.x * 0.5) * Basis(Vector3.UP, upper_yaw * 0.6 + counter * 0.5 + _kick.y * 0.5) * Basis(Vector3.BACK, _kick.z * 0.5)
	var gc: Transform3D = gs * Transform3D(ch_local, off[SM.B_CHEST])
	_setr(SM.B_CHEST, ch_local)
	chest_pos = gc.origin

	# ---------------------------------------------------------------- head
	var head_yaw := aim_yaw
	var head_pitch := pitch_body
	if look_target != Vector3.INF:
		var hp0: Vector3 = (gc * Transform3D(Basis(), off[SM.B_NECK])).origin + Vector3(0, 0.2, 0)
		var lv := look_target - hp0
		if lv.length_squared() > 0.01:
			head_yaw = clampf(atan2(-lv.x, -lv.z), -1.1, 1.1)
			head_pitch = clampf(atan2(lv.y, Vector2(lv.x, lv.z).length()), -0.6, 0.5)
	head_pitch += talk * 0.05 * sin(_t * 8.0) - 0.08 * _aim_s * blade
	var chest_world_yaw := hips_yaw + upper_yaw
	var rel_yaw := head_yaw - chest_world_yaw
	var head_roll := -0.12 * blade_w
	var nk_local := Basis(Vector3.RIGHT, (head_pitch - pitch_body * 0.6 - lean) * 0.4) * Basis(Vector3.UP, rel_yaw * 0.45)
	var gn: Transform3D = gc * Transform3D(nk_local, off[SM.B_NECK])
	_setr(SM.B_NECK, nk_local)
	var hd_local := Basis(Vector3.RIGHT, (head_pitch - pitch_body * 0.6 - lean) * 0.6) * Basis(Vector3.UP, rel_yaw * 0.55) * Basis(Vector3.BACK, head_roll)
	var ghd: Transform3D = gn * Transform3D(hd_local, off[SM.B_HEAD])
	_setr(SM.B_HEAD, hd_local)
	head_pos = ghd * Vector3(0, 0.11, -0.005)

	# ---------------------------------------------------------------- weapon
	var hold: String = weapon.get("hold", "rifle")
	var stock: Vector3 = weapon.get("stock", Vector3(0, 0.07, 0.33))
	var pocket_l: Vector3 = weapon.get("pocket", Vector3(0.12, 0.14, -0.09))
	var low: float = weapon.get("low", 0.55)
	var aim_b := Basis(Vector3.UP, aim_yaw) * Basis(Vector3.RIGHT, aim_pitch)
	var w_aim: Transform3D
	var w_low: Transform3D
	if hold == "pistol":
		var shm: Vector3 = gc * Vector3(0, 0.19, 0)
		w_aim = Transform3D(aim_b, shm + aim_b * Vector3(0.035, -0.045, -0.47))
		var lb := Basis(Vector3.UP, aim_yaw + 0.15) * Basis(Vector3.RIGHT, aim_pitch * 0.3 - low)
		w_low = Transform3D(lb, gc * Vector3(0.07, -0.02, -0.3))
	else:
		var pocket: Vector3 = gc * pocket_l
		w_aim = Transform3D(aim_b, pocket - aim_b * stock)
		var lb := Basis(Vector3.UP, aim_yaw + low_yaw) * Basis(Vector3.RIGHT, aim_pitch * 0.3 - low * low_drop) * Basis(Vector3.BACK, -0.25 * low_drop)
		var pl := pocket + gc.basis * low_off
		w_low = Transform3D(lb, pl - lb * stock)
	var wx := w_low.interpolate_with(w_aim, _aim_s)
	if _sprint_s > 0.0 and hold != "launcher":
		var fdir := (gc.basis * Vector3(-0.55, 0.62, -0.3)).normalized()
		var port_b := Basis.looking_at(fdir, gc.basis * Vector3(0.1, 0.25, -1.0))
		var w_port := Transform3D(port_b, gc * Vector3(0.11, -0.14, -0.22))
		if hold == "pistol":
			w_port = Transform3D(Basis(Vector3.UP, 0.3) * Basis(Vector3.RIGHT, -1.1), gc * Vector3(0.1, -0.12, -0.22))
		wx = wx.interpolate_with(w_port, _sprint_s)
	if _reload_w > 0.0:
		var rb := aim_b * Basis(Vector3.RIGHT, -0.35) * Basis(Vector3.BACK, 0.55) * Basis(Vector3.UP, 0.35)
		var rp: Vector3 = gc * Vector3(0.06, 0.0, -0.33)
		var w_rel := Transform3D(rb, rp - rb * Vector3(0, 0.04, -0.1))
		if hold == "launcher":
			w_rel = w_aim.interpolate_with(w_low, 0.5)
		var jig := sin(clampf(reload_t, 0.0, 1.0) * PI * 3.0) * 0.015
		w_rel.origin.y += jig
		wx = wx.interpolate_with(w_rel, _reload_w)
	if _throw_w > 0.0:
		var tb := Basis(Vector3.UP, aim_yaw + 0.9) * Basis(Vector3.RIGHT, -0.9)
		var w_thr := Transform3D(tb, gc * Vector3(-0.12, -0.15, -0.25))
		wx = wx.interpolate_with(w_thr, _throw_w)
	if pose != "armed":
		var sb := Basis.looking_at((gc.basis * Vector3(-0.45, 0.89, 0.0)).normalized(), gc.basis * Vector3(0, 0, 1))
		wx = Transform3D(sb, gc * Vector3(0.12, -0.16, 0.2))
	# recoil: kick back and up around the shoulder
	if _recoil_s > 0.0:
		var kick_amt: float = _recoil_s * float(weapon.get("kick", 1.0))
		wx.origin += wx.basis.z * 0.035 * kick_amt + Vector3.UP * 0.01 * kick_amt
		wx.basis = wx.basis * Basis(Vector3.RIGHT, 0.07 * kick_amt)
	weapon_xf = wx
	if weapon_node:
		weapon_node.transform = wx
	muzzle_pos = wx * (weapon.get("muzzle", Vector3(0, 0.08, -0.6)) as Vector3)
	muzzle_dir = -wx.basis.z

	# ---------------------------------------------------------------- arms
	var grip_xf: Transform3D = wx * (weapon.get("grip", Transform3D()) as Transform3D)
	var sup_xf: Transform3D = wx * (weapon.get("support", Transform3D()) as Transform3D)
	var r_target := grip_xf
	var l_target := sup_xf
	var r_pole := gc.basis * Vector3(0.75, -0.6, 0.35)
	var l_pole := gc.basis * Vector3(-0.6, -0.8, 0.0)
	if hold == "pistol":
		r_pole = gc.basis * Vector3(0.5, -0.85, 0.2)
		l_pole = gc.basis * Vector3(-0.5, -0.85, 0.2)
	if pose != "armed":
		var swing := sin(phase) * 0.16 * mw
		match pose:
			"crossed":
				r_target = Transform3D(gc.basis * _hb(Vector3(-1, -0.1, 0.1), Vector3(0, 0.2, 1), false), gc * Vector3(-0.05, -0.02, -0.19))
				l_target = Transform3D(gc.basis * _hb(Vector3(1, 0.15, 0.1), Vector3(0, -0.2, 1), true), gc * Vector3(0.06, 0.03, -0.2))
				r_pole = gc.basis * Vector3(1, -0.5, 0.1)
				l_pole = gc.basis * Vector3(-1, -0.5, 0.1)
			"hips":
				r_target = Transform3D(gc.basis * _hb(Vector3(-0.3, -0.5, -0.6), Vector3(-1, 0, 0.3), false), gc * Vector3(0.2, -0.22, -0.03))
				l_target = Transform3D(gc.basis * _hb(Vector3(0.3, -0.5, -0.6), Vector3(1, 0, 0.3), true), gc * Vector3(-0.2, -0.22, -0.03))
				r_pole = gc.basis * Vector3(1, 0, 0.6)
				l_pole = gc.basis * Vector3(-1, 0, 0.6)
			"behind":
				r_target = Transform3D(gc.basis * _hb(Vector3(-0.8, -0.3, 0.2), Vector3(0, 0, -1), false), gc * Vector3(0.06, -0.27, 0.2))
				l_target = Transform3D(gc.basis * _hb(Vector3(0.8, -0.3, 0.2), Vector3(0, 0, -1), true), gc * Vector3(-0.04, -0.26, 0.21))
				r_pole = gc.basis * Vector3(1, -0.2, 0.4)
				l_pole = gc.basis * Vector3(-1, -0.2, 0.4)
			_:
				r_target = Transform3D(gc.basis * _hb(Vector3(0.05, -1, -0.15), Vector3(-1, 0, 0), false), gc * Vector3(0.215, -0.44, 0.03 - swing))
				l_target = Transform3D(gc.basis * _hb(Vector3(-0.05, -1, -0.15), Vector3(1, 0, 0), true), gc * Vector3(-0.215, -0.44, 0.03 + swing))
				r_pole = gc.basis * Vector3(0.2, 0, 1)
				l_pole = gc.basis * Vector3(-0.2, 0, 1)
	# reload: left hand fetches a fresh magazine
	if _reload_w > 0.0 and pose == "armed":
		var rt := clampf(reload_t, 0.0, 1.0) if reload_t >= 0.0 else 1.0
		var mag: Vector3 = wx * (weapon.get("mag", Vector3(0, -0.03, -0.1)) as Vector3)
		var down := -wx.basis.y
		var mag_t := Transform3D(sup_xf.basis, mag - wx.basis.x * 0.035 + down * 0.02)
		var below := Transform3D(sup_xf.basis, mag + down * 0.16 - wx.basis.x * 0.03)
		var pouch := Transform3D(gc.basis * _hb(Vector3(0.3, 0.5, -0.8), Vector3(0.2, 1, 0), true), gc * Vector3(-0.07, -0.08, -0.24))
		var keys := [[0.0, sup_xf], [0.14, mag_t], [0.3, below], [0.44, pouch], [0.58, below], [0.72, mag_t],
			[0.84, mag_t], [1.0, sup_xf]]
		var lt: Transform3D = _path(keys, rt)
		l_target = sup_xf.interpolate_with(lt, _reload_w)
	# throw: right hand winds up behind the head and snaps forward
	if _throw_w > 0.0:
		var tt := clampf(throw_t, 0.0, 1.0) if throw_t >= 0.0 else 1.0
		var hb0 := gc.basis * _hb(Vector3(0, 1, 0.2), Vector3(0, 0, -1), false)
		var keys2 := [[0.0, grip_xf], [0.28, Transform3D(hb0, gc * Vector3(0.24, 0.3, 0.2))],
			[0.42, Transform3D(hb0, gc * Vector3(0.26, 0.36, 0.16))],
			[0.6, Transform3D(gc.basis * _hb(Vector3(0, 0.3, -1), Vector3(0, -1, 0), false), gc * Vector3(0.14, 0.32, -0.42))],
			[0.8, Transform3D(gc.basis * _hb(Vector3(-0.3, -0.6, -0.7), Vector3(-1, 0, 0), false), gc * Vector3(0.0, -0.05, -0.38))],
			[1.0, grip_xf]]
		var thr: Transform3D = _path(keys2, tt)
		r_target = grip_xf.interpolate_with(thr, _throw_w)
		r_pole = gc.basis * Vector3(1, -0.2, 0.4)
	hand_r_pos = r_target.origin
	_arm(gc, SM.B_UA_R, SM.B_FA_R, SM.B_HAND_R, r_target, r_pole)
	_arm(gc, SM.B_UA_L, SM.B_FA_L, SM.B_HAND_L, l_target, l_pole)

	# ---------------------------------------------------------------- legs
	var lift := (0.075 + 0.09 * run) * lerpf(1.0, 0.6, _crouch_s)
	for side in [-1, 1]:
		var sx := float(side)
		var th: int = SM.B_TH_L if side < 0 else SM.B_TH_R
		var shb: int = SM.B_SH_L if side < 0 else SM.B_SH_R
		var ft: int = SM.B_FT_L if side < 0 else SM.B_FT_R
		var ph := phase + (0.0 if side < 0 else PI)
		var hipj: Vector3 = gh * (off[th] as Vector3)
		var base := Vector3(0.1 * sx * (1.0 + 0.4 * _crouch_s), 0.09, 0.0)
		base = Basis(Vector3.UP, hips_yaw * 0.5) * base
		if side < 0:
			base += Vector3(-0.03, 0.0, -0.13) * blade_w * (1.0 - _move_w)
			base += Vector3(-0.02, 0.0, -0.3) * kneel
		else:
			base += Vector3(0.05, 0.0, 0.13) * blade_w * (1.0 - _move_w)
			base += Vector3(0.03, 0.03, 0.44) * kneel
		var s := stride * 0.5 * sin(ph)
		var up := lift * pow(maxf(0.0, cos(ph)), 1.5)
		var foot := base + md * s * mw + Vector3.UP * up * mw
		if _air_s > 0.0:
			foot = foot.lerp(base + Vector3(0, 0.12 + 0.1 * sx * 0.0, -0.05 * sx), _air_s)
		var kpole := Basis(Vector3.UP, hips_yaw) * Vector3(0.12 * sx, 0.0, -1.0)
		if side > 0 and kneel > 0.0:
			kpole = kpole.lerp(Vector3(0.05, -0.9, -0.4), kneel)
		var r: Array = _ik(hipj, foot, SM.THIGH, SM.SHIN, kpole)
		var kn: Vector3 = r[0]
		var an: Vector3 = r[1]
		var bb: Array = _limb_bases(hipj, kn, an, kpole, true)
		var b_th: Basis = bb[0]
		var b_sh: Basis = bb[1]
		_setr(th, gh.basis.inverse() * b_th)
		_setr(shb, b_th.inverse() * b_sh)
		var fpitch := 0.22 * mw * maxf(0.0, cos(ph)) * signf(sin(ph)) * 1.4
		if side > 0:
			fpitch -= 1.25 * kneel
		var fyaw := hips_yaw * 0.6 + 0.08 * sx * -1.0
		var b_ft := Basis(Vector3.UP, fyaw) * Basis(Vector3.RIGHT, fpitch)
		_setr(ft, b_sh.inverse() * b_ft)

	# ---------------------------------------------------------------- write
	_apply(gh.origin)


func _arm(gc: Transform3D, ua: int, fa: int, hand: int, target: Transform3D, pole: Vector3) -> void:
	var s: Vector3 = gc * (_off[ua] as Vector3)
	var reach := SM.UPPER_ARM + SM.FOREARM
	var to_t := target.origin - s
	var dist := to_t.length()
	var shift := Vector3.ZERO
	if dist > reach * 0.97:
		shift = to_t.normalized() * minf(dist - reach * 0.97, 0.06)
		s += shift
	var r: Array = _ik(s, target.origin, SM.UPPER_ARM, SM.FOREARM, pole)
	var e: Vector3 = r[0]
	var w: Vector3 = r[1]
	var bb: Array = _limb_bases(s, e, w, pole, false)
	var b_ua: Basis = bb[0]
	var b_fa: Basis = bb[1]
	_setr(ua, gc.basis.inverse() * b_ua)
	_setr(fa, b_ua.inverse() * b_fa)
	_setr(hand, b_fa.inverse() * target.basis.orthonormalized())
	skel.set_bone_pose_position(ua, (_off[ua] as Vector3) + gc.basis.inverse() * shift)


func _apply(hips_pos: Vector3) -> void:
	skel.set_bone_pose_position(SM.B_HIPS, hips_pos)
	for i in range(1, _rot.size()):
		skel.set_bone_pose_rotation(i, _rot[i])


# ------------------------------------------------------------------ death
func _update_dead(delta: float) -> void:
	death_t = minf(death_t + delta * 1.25, 1.0)
	var t := death_t
	var fall := ease(clampf(t * 1.15, 0.0, 1.0), 2.4)
	var bounce := sin(clampf((t - 0.8) / 0.2, 0.0, 1.0) * PI) * 0.05
	var axis := Vector3.UP.cross(death_dir).normalized()
	var ang := fall * PI * 0.5 * 0.96 - bounce
	var root_b := Basis(axis, ang)
	var lift := 0.13 * fall
	skel.set_bone_pose_rotation(SM.B_ROOT, root_b.get_rotation_quaternion())
	skel.set_bone_pose_position(SM.B_ROOT, Vector3(0, lift, 0) - death_dir * 0.1 * fall)
	var buckle := sin(clampf(t * 1.6, 0.0, 1.0) * PI)
	var v := float(death_var)
	var target: Array = []
	target.resize(_rot.size())
	for i in _rot.size():
		target[i] = Quaternion()
	target[SM.B_HIPS] = Basis(Vector3.UP, 0.2 * (v - 1.0)).get_rotation_quaternion()
	target[SM.B_SPINE] = Basis(Vector3.BACK, 0.12 * (v - 1.0)).get_rotation_quaternion()
	target[SM.B_HEAD] = (Basis(Vector3.UP, 0.7 * (1.0 - v)) * Basis(Vector3.RIGHT, 0.2)).get_rotation_quaternion()
	target[SM.B_UA_L] = Basis(Vector3.BACK, -1.1 - 0.3 * v).get_rotation_quaternion()
	target[SM.B_UA_R] = (Basis(Vector3.BACK, 0.9 + 0.4 * (2.0 - v)) * Basis(Vector3.RIGHT, 0.3)).get_rotation_quaternion()
	target[SM.B_FA_L] = Basis(Vector3.RIGHT, 0.5 + 0.3 * v).get_rotation_quaternion()
	target[SM.B_FA_R] = Basis(Vector3.RIGHT, 0.9 - 0.2 * v).get_rotation_quaternion()
	target[SM.B_TH_L] = (Basis(Vector3.BACK, -0.15) * Basis(Vector3.RIGHT, 0.25 * buckle + 0.15 * v)).get_rotation_quaternion()
	target[SM.B_TH_R] = (Basis(Vector3.BACK, 0.12) * Basis(Vector3.RIGHT, 0.6 * buckle + 0.1)).get_rotation_quaternion()
	target[SM.B_SH_L] = Basis(Vector3.RIGHT, -0.5 * buckle - 0.15 * v).get_rotation_quaternion()
	target[SM.B_SH_R] = Basis(Vector3.RIGHT, -1.0 * buckle - 0.35).get_rotation_quaternion()
	target[SM.B_FT_L] = Basis(Vector3.RIGHT, -0.4).get_rotation_quaternion()
	target[SM.B_FT_R] = Basis(Vector3.RIGHT, -0.3).get_rotation_quaternion()
	var w := smoothstep(0.0, 0.45, t)
	var hip_drop := 0.25 * buckle * (1.0 - fall)
	skel.set_bone_pose_position(SM.B_HIPS, Vector3(0, 0.96 - hip_drop, 0))
	for i in range(1, _rot.size()):
		var from: Quaternion = _dead_from[i] if _dead_from.size() > i else Quaternion()
		_rot[i] = from.slerp(target[i], w)
		skel.set_bone_pose_rotation(i, _rot[i])
	for ua in [SM.B_UA_L, SM.B_UA_R]:
		skel.set_bone_pose_position(ua, _off[ua])
	head_pos = Vector3(0, 0.2, 0)
