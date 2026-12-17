extends RefCounted
## Procedural firearms. Weapon space: origin at the pistol grip, barrel along
## -Z, +Y up. Each weapon carries the hand targets used by the arm IK
## (wrist transforms for the right/left hand bones), the point that sits in
## the shoulder pocket, the muzzle, the magazine well and hold parameters.

const SkinKit = preload("res://scripts/gen/skinkit.gd")
const Mats = preload("res://scripts/gen/mats.gd")

static var _cache: Dictionary = {}
## Mesh LOD "size" of the weapon stand-in (see SkinKit.commit_lod).
const WEAPON_LOD_SIZE := 0.12
static var _mat: ShaderMaterial = null


static func material() -> ShaderMaterial:
	if _mat == null:
		_mat = Mats.soldier(0, "weapon")
	return _mat


static func hand(pos: Vector3, fwd: Vector3, palm: Vector3, left: bool) -> Transform3D:
	## Wrist transform for a hand bone: `fwd` = wrist->knuckles, `palm` = the
	## direction the palm faces. (Rest: right palm faces -X, left palm +X.)
	var y := -fwd.normalized()
	var x := palm.normalized() if left else -palm.normalized()
	x = (x - y * y.dot(x)).normalized()
	var z := x.cross(y)
	return Transform3D(Basis(x, y, z), pos)


static func _rgrip() -> Transform3D:
	return hand(Vector3(0.034, 0.002, 0.052), Vector3(0, -0.5, -0.85), Vector3(-1, 0, 0), false)


static func _lguard(z: float, y_bottom: float) -> Transform3D:
	## Left hand cupping a handguard from below; y_bottom = underside height.
	var fwd := Vector3(0.7, 0.15, -0.7).normalized()
	var palm_c := Vector3(-0.004, y_bottom - 0.018, z)
	return hand(palm_c - fwd * 0.044, fwd, Vector3(0.15, 1, 0), true)


static func _lvgrip(z: float) -> Transform3D:
	## Left hand on a vertical foregrip at depth z.
	return hand(Vector3(-0.034, 0.002, z + 0.052), Vector3(0, -0.5, -0.85), Vector3(1, 0, 0), true)


static func _build(kind: String, k: SkinKit) -> Dictionary:
	var d: Dictionary = {}
	match kind:
		"pistol":
			d = _pistol(k)
		"rifle", "a_rifle":
			d = _rifle(k)
		"e_rifle":
			d = _e_rifle(k)
		"lmg", "e_lmg":
			d = _lmg(k)
		"smg", "e_smg":
			d = _smg(k)
		"sniper":
			d = _sniper(k, false)
		"e_sniper":
			d = _sniper(k, true)
		"shotgun":
			d = _shotgun(k)
		"launcher":
			d = _launcher(k)
		_:
			d = _rifle(k)
	return d


static func get_weapon(kind: String) -> Dictionary:
	if _cache.has(kind):
		return _cache[kind]
	var k := SkinKit.new()
	k.skinned = false
	var d := _build(kind, k)
	# stand-in for weapons that are small on screen
	var lo := SkinKit.new()
	lo.skinned = false
	lo.detail = 0.35
	lo.min_part = 0.025
	_build(kind, lo)
	d["mesh"] = k.commit_lod(lo, WEAPON_LOD_SIZE, material())
	d["kind"] = kind
	if not d.has("hold"):
		d["hold"] = "rifle"
	if not d.has("pocket"):
		d["pocket"] = Vector3(0.12, 0.14, -0.09)
	if not d.has("blade"):
		d["blade"] = 1.0
	if not d.has("low"):
		d["low"] = 0.55
	_cache[kind] = d
	return d


static func _c(id: int, shade: float = 1.0) -> Color:
	return SkinKit.col(id, shade)


static func _grip(k: SkinKit, id: int = 6, shade: float = 1.0) -> void:
	k.sbox(Vector3(0.03, 0.1, 0.045), Transform3D(Basis(Vector3(1, 0, 0), -0.3), Vector3(0, -0.022, 0.018)), _c(id, shade), 4.0, 8, 5)
	k.box(Vector3(0.006, 0.006, 0.06), Transform3D(Basis(), Vector3(0, -0.002, -0.032)), _c(6))
	k.box(Vector3(0.005, 0.022, 0.006), Transform3D(Basis(Vector3(1, 0, 0), 0.3), Vector3(0, 0.012, -0.022)), _c(5))


# ------------------------------------------------------------------ models
static func _rifle(k: SkinKit) -> Dictionary:
	k.sbox(Vector3(0.04, 0.05, 0.2), Transform3D(Basis(), Vector3(0, 0.04, -0.04)), _c(6), 6.0)
	k.sbox(Vector3(0.042, 0.05, 0.25), Transform3D(Basis(), Vector3(0, 0.085, -0.06)), _c(5, 0.9), 6.0)
	k.box(Vector3(0.022, 0.01, 0.23), Transform3D(Basis(), Vector3(0, 0.115, -0.06)), _c(5, 0.75))
	k.sbox(Vector3(0.05, 0.056, 0.27), Transform3D(Basis(), Vector3(0, 0.083, -0.315)), _c(13), 5.0, 12, 6)
	k.box(Vector3(0.02, 0.008, 0.25), Transform3D(Basis(), Vector3(0, 0.114, -0.315)), _c(6))
	for i in 5:
		k.box(Vector3(0.052, 0.01, 0.012), Transform3D(Basis(), Vector3(0, 0.083, -0.21 - i * 0.05)), _c(6))
	k.cyl_between(Vector3(0, 0.083, -0.45), Vector3(0, 0.083, -0.57), 0.0105, _c(5), 10)
	k.cyl_between(Vector3(0, 0.083, -0.57), Vector3(0, 0.083, -0.625), 0.016, _c(5, 0.75), 10)
	k.box(Vector3(0.014, 0.04, 0.02), Transform3D(Basis(), Vector3(0, 0.125, -0.43)), _c(6))
	# red-dot optic
	k.cyl_between(Vector3(0, 0.15, 0.0), Vector3(0, 0.15, -0.08), 0.02, _c(6), 12)
	k.cyl_between(Vector3(0, 0.15, -0.0805), Vector3(0, 0.15, -0.084), 0.017, _c(9), 12)
	k.cyl_between(Vector3(0, 0.15, 0.004), Vector3(0, 0.15, 0.0005), 0.017, _c(9), 12)
	k.box(Vector3(0.024, 0.026, 0.05), Transform3D(Basis(), Vector3(0, 0.128, -0.04)), _c(6))
	# magazine
	k.box(Vector3(0.034, 0.04, 0.075), Transform3D(Basis(), Vector3(0, 0.012, -0.11)), _c(6))
	k.box(Vector3(0.026, 0.1, 0.062), Transform3D(Basis(Vector3(1, 0, 0), 0.1), Vector3(0, -0.03, -0.112)), _c(6, 1.25))
	k.box(Vector3(0.026, 0.07, 0.058), Transform3D(Basis(Vector3(1, 0, 0), 0.28), Vector3(0, -0.1, -0.128)), _c(6, 1.25))
	_grip(k)
	k.cyl_between(Vector3(0, 0.083, 0.07), Vector3(0, 0.083, 0.21), 0.016, _c(6), 10)
	k.sbox(Vector3(0.042, 0.095, 0.15), Transform3D(Basis(), Vector3(0, 0.068, 0.245)), _c(6, 1.2), 5.0, 10, 6)
	k.box(Vector3(0.044, 0.11, 0.016), Transform3D(Basis(), Vector3(0, 0.064, 0.325)), _c(12))
	k.box(Vector3(0.03, 0.012, 0.02), Transform3D(Basis(), Vector3(0, 0.103, 0.075)), _c(6))
	k.box(Vector3(0.003, 0.018, 0.05), Transform3D(Basis(), Vector3(0.022, 0.085, -0.03)), _c(6))
	return {"grip": _rgrip(), "support": _lguard(-0.27, 0.055), "stock": Vector3(0, 0.07, 0.333),
		"muzzle": Vector3(0, 0.083, -0.63), "mag": Vector3(0, -0.03, -0.11), "len": 0.96}


static func _e_rifle(k: SkinKit) -> Dictionary:
	k.sbox(Vector3(0.044, 0.07, 0.3), Transform3D(Basis(), Vector3(0, 0.06, -0.07)), _c(5, 0.9), 6.0)
	k.sbox(Vector3(0.04, 0.022, 0.28), Transform3D(Basis(), Vector3(0, 0.1, -0.06)), _c(5, 0.8), 5.0)
	k.sbox(Vector3(0.05, 0.05, 0.2), Transform3D(Basis(), Vector3(0, 0.062, -0.32)), _c(7), 5.0)
	k.sbox(Vector3(0.036, 0.03, 0.16), Transform3D(Basis(), Vector3(0, 0.105, -0.3)), _c(7, 0.9), 5.0)
	k.cyl_between(Vector3(0, 0.075, -0.42), Vector3(0, 0.075, -0.6), 0.011, _c(5), 10)
	k.box(Vector3(0.03, 0.045, 0.03), Transform3D(Basis(), Vector3(0, 0.09, -0.43)), _c(5, 0.8))
	k.box(Vector3(0.012, 0.05, 0.015), Transform3D(Basis(), Vector3(0, 0.115, -0.55)), _c(5, 0.8))
	k.cyl_between(Vector3(0, 0.075, -0.6), Vector3(0, 0.075, -0.65), 0.015, _c(5, 0.7), 10)
	k.box(Vector3(0.03, 0.02, 0.04), Transform3D(Basis(), Vector3(0, 0.12, -0.17)), _c(5, 0.8))
	var segs := [[Vector3(0, -0.005, -0.12), 0.15, 0.08], [Vector3(0, -0.075, -0.142), 0.38, 0.08], [Vector3(0, -0.14, -0.18), 0.62, 0.07]]
	for s in segs:
		k.box(Vector3(0.028, s[2], 0.06), Transform3D(Basis(Vector3(1, 0, 0), s[1]), s[0]), _c(7, 1.35))
	_grip(k, 7, 0.75)
	k.sbox(Vector3(0.042, 0.105, 0.26), Transform3D(Basis(Vector3(1, 0, 0), 0.12), Vector3(0, 0.04, 0.2)), _c(7), 5.0, 10, 6)
	k.box(Vector3(0.044, 0.11, 0.012), Transform3D(Basis(Vector3(1, 0, 0), 0.12), Vector3(0, 0.025, 0.33)), _c(5, 0.7))
	return {"grip": _rgrip(), "support": _lguard(-0.3, 0.037), "stock": Vector3(0, 0.025, 0.335),
		"muzzle": Vector3(0, 0.075, -0.655), "mag": Vector3(0, -0.03, -0.12), "len": 0.99}


static func _lmg(k: SkinKit) -> Dictionary:
	k.sbox(Vector3(0.06, 0.09, 0.36), Transform3D(Basis(), Vector3(0, 0.06, -0.06)), _c(5, 0.85), 6.0)
	k.sbox(Vector3(0.058, 0.03, 0.2), Transform3D(Basis(), Vector3(0, 0.12, -0.03)), _c(5, 0.75), 6.0)
	k.cyl_between(Vector3(0, 0.07, -0.24), Vector3(0, 0.07, -0.62), 0.025, _c(6), 12)
	for i in 6:
		k.cyl_between(Vector3(0, 0.07, -0.28 - i * 0.06), Vector3(0, 0.07, -0.295 - i * 0.06), 0.027, _c(6, 1.3), 12)
	k.cyl_between(Vector3(0, 0.07, -0.62), Vector3(0, 0.07, -0.82), 0.012, _c(5), 10)
	k.cyl_between(Vector3(0, 0.07, -0.82), Vector3(0, 0.07, -0.87), 0.017, _c(5, 0.7), 10)
	k.box(Vector3(0.015, 0.05, 0.015), Transform3D(Basis(), Vector3(0, 0.13, -0.24)), _c(6))
	k.box(Vector3(0.015, 0.05, 0.015), Transform3D(Basis(), Vector3(0, 0.13, -0.38)), _c(6))
	k.box(Vector3(0.015, 0.014, 0.16), Transform3D(Basis(), Vector3(0, 0.158, -0.31)), _c(6))
	k.sbox(Vector3(0.085, 0.11, 0.12), Transform3D(Basis(), Vector3(-0.035, -0.04, -0.1)), _c(13), 6.0)
	k.box(Vector3(0.03, 0.015, 0.05), Transform3D(Basis(), Vector3(-0.045, 0.07, -0.05)), _c(8, 0.9))
	for sd in [-1.0, 1.0]:
		k.cyl_between(Vector3(0.016 * sd, 0.04, -0.6), Vector3(0.016 * sd, 0.036, -0.38), 0.006, _c(5, 0.8), 6)
	_grip(k)
	k.sbox(Vector3(0.045, 0.1, 0.24), Transform3D(Basis(), Vector3(0, 0.045, 0.22)), _c(6, 1.15), 5.0, 10, 6)
	k.box(Vector3(0.047, 0.11, 0.014), Transform3D(Basis(), Vector3(0, 0.045, 0.34)), _c(12))
	return {"grip": _rgrip(), "support": _lguard(-0.33, 0.045), "stock": Vector3(0, 0.045, 0.345),
		"muzzle": Vector3(0, 0.07, -0.875), "mag": Vector3(-0.035, -0.03, -0.1), "len": 1.22, "low": 0.45}


static func _smg(k: SkinKit) -> Dictionary:
	k.sbox(Vector3(0.042, 0.07, 0.26), Transform3D(Basis(), Vector3(0, 0.06, -0.06)), _c(6, 1.1), 6.0)
	k.cyl_between(Vector3(0, 0.07, -0.19), Vector3(0, 0.07, -0.34), 0.017, _c(6, 0.8), 12)
	k.sbox(Vector3(0.046, 0.05, 0.1), Transform3D(Basis(), Vector3(0, 0.055, -0.2)), _c(6, 1.25), 5.0)
	k.sbox(Vector3(0.03, 0.09, 0.03), Transform3D(Basis(Vector3(1, 0, 0), -0.12), Vector3(0, -0.015, -0.205)), _c(6), 4.0)
	k.box(Vector3(0.025, 0.14, 0.035), Transform3D(Basis(Vector3(1, 0, 0), 0.05), Vector3(0, -0.05, -0.09)), _c(5, 0.8))
	k.box(Vector3(0.012, 0.03, 0.015), Transform3D(Basis(), Vector3(0, 0.105, -0.17)), _c(6))
	k.box(Vector3(0.012, 0.025, 0.02), Transform3D(Basis(), Vector3(0, 0.103, 0.03)), _c(6))
	_grip(k)
	for sd in [-1.0, 1.0]:
		k.cyl_between(Vector3(0.016 * sd, 0.065, 0.07), Vector3(0.016 * sd, 0.05, 0.29), 0.005, _c(5, 0.7), 6)
	k.box(Vector3(0.042, 0.08, 0.012), Transform3D(Basis(), Vector3(0, 0.045, 0.298)), _c(6))
	return {"grip": _rgrip(), "support": _lvgrip(-0.205), "stock": Vector3(0, 0.045, 0.305),
		"muzzle": Vector3(0, 0.07, -0.345), "mag": Vector3(0, -0.06, -0.09), "len": 0.65, "low": 0.5}


static func _sniper(k: SkinKit, enemy: bool) -> Dictionary:
	var furn := 7 if enemy else 13
	k.sbox(Vector3(0.05, 0.07, 0.42), Transform3D(Basis(), Vector3(0, 0.055, -0.12)), _c(furn), 5.0, 10, 6)
	k.cyl_between(Vector3(0, 0.085, 0.07), Vector3(0, 0.085, -0.2), 0.022, _c(5, 0.85), 12)
	k.cyl_between(Vector3(0.02, 0.09, 0.035), Vector3(0.06, 0.07, 0.035), 0.005, _c(5), 6)
	k.ellipsoid(Vector3(0.01, 0.01, 0.01), Transform3D(Basis(), Vector3(0.062, 0.069, 0.035)), _c(6), 8, 4)
	k.cyl_between(Vector3(0, 0.085, -0.2), Vector3(0, 0.085, -0.9), 0.016, _c(5, 0.9), 12, true, 0.013)
	k.sbox(Vector3(0.036, 0.03, 0.07), Transform3D(Basis(), Vector3(0, 0.085, -0.93)), _c(5, 0.7), 5.0)
	k.sbox(Vector3(0.055, 0.06, 0.3), Transform3D(Basis(), Vector3(0, 0.062, -0.42)), _c(furn, 0.95), 5.0, 10, 6)
	var sy := 0.152
	var r := 0.016 if enemy else 0.018
	k.cyl_between(Vector3(0, sy, 0.06), Vector3(0, sy, -0.2), r, _c(6), 14)
	k.cyl_between(Vector3(0, sy, -0.2), Vector3(0, sy, -0.27), r, _c(6), 14, true, r * 1.5)
	k.cyl_between(Vector3(0, sy, -0.271), Vector3(0, sy, -0.274), r * 1.3, _c(9), 14)
	k.cyl_between(Vector3(0, sy, 0.06), Vector3(0, sy, 0.11), r, _c(6), 14, true, r * 1.2)
	k.cyl_between(Vector3(0, sy, 0.111), Vector3(0, sy, 0.114), r * 1.05, _c(9), 14)
	k.cyl(0.012, 0.012, 0.02, Transform3D(Basis(), Vector3(0, sy + r + 0.008, -0.07)), _c(6, 1.2), 10)
	k.cyl(0.011, 0.011, 0.02, Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3(r + 0.008, sy, -0.07)), _c(6, 1.2), 10)
	k.box(Vector3(0.04, 0.035, 0.015), Transform3D(Basis(), Vector3(0, 0.12, 0.0)), _c(6))
	k.box(Vector3(0.04, 0.035, 0.015), Transform3D(Basis(), Vector3(0, 0.12, -0.14)), _c(6))
	k.box(Vector3(0.03, 0.08, 0.08), Transform3D(Basis(), Vector3(0, 0.0, -0.07)), _c(6))
	_grip(k, furn, 0.8)
	k.sbox(Vector3(0.046, 0.12, 0.3), Transform3D(Basis(Vector3(1, 0, 0), 0.05), Vector3(0, 0.05, 0.22)), _c(furn), 5.0, 10, 6)
	k.sbox(Vector3(0.04, 0.03, 0.15), Transform3D(Basis(), Vector3(0, 0.12, 0.2)), _c(furn, 0.9), 5.0)
	k.box(Vector3(0.048, 0.125, 0.016), Transform3D(Basis(), Vector3(0, 0.048, 0.37)), _c(12))
	if not enemy:
		for sd in [-1.0, 1.0]:
			k.cyl_between(Vector3(0.018 * sd, 0.028, -0.52), Vector3(0.018 * sd, 0.03, -0.3), 0.006, _c(5, 0.8), 6)
	return {"grip": _rgrip(), "support": _lguard(-0.36, 0.032), "stock": Vector3(0, 0.05, 0.378),
		"muzzle": Vector3(0, 0.085, -0.97), "mag": Vector3(0, -0.02, -0.07), "eye": Vector3(0, sy, 0.2), "len": 1.35, "low": 0.45}


static func _shotgun(k: SkinKit) -> Dictionary:
	k.sbox(Vector3(0.045, 0.075, 0.2), Transform3D(Basis(), Vector3(0, 0.06, -0.05)), _c(5, 0.75), 6.0)
	k.cyl_between(Vector3(0, 0.08, -0.15), Vector3(0, 0.08, -0.7), 0.012, _c(5), 10)
	k.cyl_between(Vector3(0, 0.05, -0.15), Vector3(0, 0.05, -0.6), 0.012, _c(5, 0.85), 10)
	k.ellipsoid(Vector3(0.004, 0.004, 0.004), Transform3D(Basis(), Vector3(0, 0.094, -0.69)), _c(8), 6, 3)
	k.sbox(Vector3(0.052, 0.052, 0.16), Transform3D(Basis(), Vector3(0, 0.052, -0.38)), _c(7), 4.0, 10, 6)
	for i in 5:
		k.box(Vector3(0.054, 0.054, 0.006), Transform3D(Basis(), Vector3(0, 0.052, -0.32 - i * 0.03)), _c(7, 0.8))
	_grip(k, 7, 0.85)
	k.sbox(Vector3(0.042, 0.11, 0.28), Transform3D(Basis(Vector3(1, 0, 0), 0.15), Vector3(0, 0.03, 0.21)), _c(7), 5.0, 10, 6)
	k.box(Vector3(0.044, 0.12, 0.016), Transform3D(Basis(Vector3(1, 0, 0), 0.15), Vector3(0, 0.01, 0.345)), _c(12))
	return {"grip": _rgrip(), "support": _lguard(-0.36, 0.026), "stock": Vector3(0, 0.01, 0.35),
		"muzzle": Vector3(0, 0.08, -0.71), "mag": Vector3(0, 0.03, -0.1), "pump": Vector3(0, 0.052, -0.38), "len": 1.06}


static func _pistol(k: SkinKit) -> Dictionary:
	k.sbox(Vector3(0.026, 0.032, 0.18), Transform3D(Basis(), Vector3(0, 0.064, -0.06)), _c(5, 0.85), 6.0, 10, 5)
	for i in 5:
		k.box(Vector3(0.028, 0.02, 0.003), Transform3D(Basis(), Vector3(0, 0.064, 0.0 + i * 0.006)), _c(5, 0.6))
	k.sbox(Vector3(0.024, 0.024, 0.13), Transform3D(Basis(), Vector3(0, 0.038, -0.05)), _c(6), 6.0)
	k.sbox(Vector3(0.028, 0.1, 0.044), Transform3D(Basis(Vector3(1, 0, 0), -0.25), Vector3(0, -0.012, 0.01)), _c(6, 1.15), 4.0, 8, 5)
	k.box(Vector3(0.006, 0.006, 0.05), Transform3D(Basis(), Vector3(0, 0.012, -0.03)), _c(6))
	k.box(Vector3(0.004, 0.02, 0.005), Transform3D(Basis(), Vector3(0, 0.022, -0.022)), _c(5))
	k.box(Vector3(0.006, 0.008, 0.008), Transform3D(Basis(), Vector3(0, 0.084, -0.14)), _c(6))
	k.box(Vector3(0.018, 0.008, 0.008), Transform3D(Basis(), Vector3(0, 0.084, 0.02)), _c(6))
	var lfwd := Vector3(0.35, -0.45, -0.82).normalized()
	return {"grip": hand(Vector3(0.034, 0.012, 0.05), Vector3(0, -0.45, -0.89), Vector3(-1, 0, 0), false),
		"support": hand(Vector3(-0.03, -0.03, 0.005) - lfwd * 0.044, lfwd, Vector3(1, 0.25, 0.25), true),
		"stock": Vector3(0, 0.03, 0.06), "muzzle": Vector3(0, 0.064, -0.152), "mag": Vector3(0, -0.06, 0.012),
		"len": 0.2, "hold": "pistol", "blade": 0.0, "low": 0.75}


static func _launcher(k: SkinKit) -> Dictionary:
	k.cyl_between(Vector3(0, 0.11, 0.42), Vector3(0, 0.11, -0.58), 0.046, _c(13), 16)
	k.cyl_between(Vector3(0, 0.11, 0.42), Vector3(0, 0.11, 0.5), 0.046, _c(6), 16, true, 0.058)
	k.cyl_between(Vector3(0, 0.11, -0.58), Vector3(0, 0.11, -0.6), 0.05, _c(6), 16)
	k.cyl_between(Vector3(0, 0.11, -0.6), Vector3(0, 0.11, -0.68), 0.045, _c(13, 0.7), 14, true, 0.03)
	k.cyl_between(Vector3(0, 0.11, -0.68), Vector3(0, 0.11, -0.76), 0.03, _c(13, 0.6), 14, true, 0.006)
	for z in [0.25, -0.05, -0.42]:
		k.cyl_between(Vector3(0, 0.11, z), Vector3(0, 0.11, z - 0.02), 0.049, _c(6), 16)
	k.sbox(Vector3(0.03, 0.1, 0.045), Transform3D(Basis(Vector3(1, 0, 0), -0.2), Vector3(0, 0.02, 0.012)), _c(6), 4.0)
	k.sbox(Vector3(0.03, 0.09, 0.035), Transform3D(Basis(Vector3(1, 0, 0), -0.1), Vector3(0, 0.03, -0.25)), _c(6), 4.0)
	k.sbox(Vector3(0.03, 0.06, 0.08), Transform3D(Basis(), Vector3(-0.065, 0.15, -0.05)), _c(6), 5.0)
	k.cyl_between(Vector3(-0.065, 0.165, -0.091), Vector3(-0.065, 0.165, -0.094), 0.012, _c(9), 10)
	k.sbox(Vector3(0.05, 0.03, 0.12), Transform3D(Basis(), Vector3(0, 0.055, 0.15)), _c(12), 4.0)
	return {"grip": hand(Vector3(0.034, 0.02, 0.05), Vector3(0, -0.6, -0.8), Vector3(-1, 0, 0), false),
		"support": _lvgrip(-0.25), "stock": Vector3(0, 0.04, 0.15), "muzzle": Vector3(0, 0.11, -0.77),
		"rear": Vector3(0, 0.11, 0.5), "mag": Vector3(0, 0.11, -0.6), "len": 1.3, "hold": "launcher",
		"pocket": Vector3(0.15, 0.262, 0.03), "blade": 0.5, "low": 0.25}
