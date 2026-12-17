extends RefCounted
## Procedural soldier: an 18-bone Skeleton3D plus one skinned mesh per
## character variant (helmet, vest, mask, rank...). Rest pose: standing,
## arms hanging, facing -Z (+X is the character's right), feet on y = 0.
## Every bone's rest basis is identity, so procedural animation can work
## directly in model space (see scripts/actors/soldier_anim.gd).

const SkinKit = preload("res://scripts/gen/skinkit.gd")
const Mats = preload("res://scripts/gen/mats.gd")

const B_ROOT := 0
const B_HIPS := 1
const B_SPINE := 2
const B_CHEST := 3
const B_NECK := 4
const B_HEAD := 5
const B_UA_L := 6
const B_FA_L := 7
const B_HAND_L := 8
const B_UA_R := 9
const B_FA_R := 10
const B_HAND_R := 11
const B_TH_L := 12
const B_SH_L := 13
const B_FT_L := 14
const B_TH_R := 15
const B_SH_R := 16
const B_FT_R := 17

const BONE_NAMES := ["root", "hips", "spine", "chest", "neck", "head",
	"upper_arm_l", "forearm_l", "hand_l", "upper_arm_r", "forearm_r", "hand_r",
	"thigh_l", "shin_l", "foot_l", "thigh_r", "shin_r", "foot_r"]
const BONE_PARENT := [-1, 0, 1, 2, 3, 4, 3, 6, 7, 3, 9, 10, 1, 12, 13, 1, 15, 16]
## Model-space rest positions of the joints.
const BONE_POS := [
	Vector3(0, 0, 0), Vector3(0, 0.96, 0), Vector3(0, 1.06, 0), Vector3(0, 1.24, 0),
	Vector3(0, 1.47, 0), Vector3(0, 1.532, 0),
	Vector3(-0.19, 1.43, 0), Vector3(-0.19, 1.14, 0), Vector3(-0.19, 0.88, 0),
	Vector3(0.19, 1.43, 0), Vector3(0.19, 1.14, 0), Vector3(0.19, 0.88, 0),
	Vector3(-0.1, 0.93, 0), Vector3(-0.1, 0.51, 0), Vector3(-0.1, 0.09, 0),
	Vector3(0.1, 0.93, 0), Vector3(0.1, 0.51, 0), Vector3(0.1, 0.09, 0),
]
const UPPER_ARM := 0.29
const FOREARM := 0.26
const THIGH := 0.42
const SHIN := 0.42

## Character variants. Keys: team, head, mask, vest, gloves (-1 bare),
## female, beard, rolled (sleeves), pack, armband, patch, kneepads, holster,
## boards (shoulder boards), medals, radio, hair, scale, accent (Color).
const SPECS := {
	"player": {"team": 0, "head": "helmet_g", "goggles": true, "vest": "plate", "pack": true, "gloves": 2,
		"patch": true, "kneepads": true, "holster": true, "radio": true},
	"ally": {"team": 0, "head": "helmet_g", "vest": "plate", "gloves": 2, "patch": true, "kneepads": true, "radio": true},
	"guard_g": {"team": 0, "head": "helmet_g", "vest": "rig", "gloves": -1, "patch": true, "rolled": true},
	"hendra": {"team": 0, "head": "beret", "vest": "none", "gloves": -1, "patch": true, "holster": true,
		"boards": true, "hair": "short", "pockets": true},
	"sari": {"team": 0, "female": true, "head": "beret", "vest": "none", "gloves": -1, "patch": true,
		"holster": true, "hair": "bun", "pockets": true, "scale": 0.95},
	"bayu": {"team": 0, "head": "boonie", "vest": "rig", "gloves": -1, "beard": true, "rolled": true,
		"patch": true, "hair": "short"},
	"dewi": {"team": 0, "female": true, "head": "cap_soft", "vest": "none", "gloves": -1, "rolled": true,
		"patch": true, "hair": "bun", "pockets": true, "scale": 0.94},
	"rahmat": {"team": 0, "head": "helmet_g", "vest": "rig", "gloves": -1, "armband": true, "pack": true,
		"accent": Color(0.92, 0.92, 0.9)},
	"rifleman": {"team": 1, "head": "helmet_l", "mask": "gas", "vest": "plate", "gloves": 6, "armband": true,
		"kneepads": true},
	"heavy": {"team": 1, "head": "helmet_heavy", "vest": "heavy", "gloves": 6, "armband": true, "kneepads": true,
		"scale": 1.04},
	"sniper": {"team": 1, "head": "hood", "mask": "gas", "vest": "rig", "gloves": 6, "armband": true},
	"officer": {"team": 1, "head": "cap_officer", "vest": "none", "gloves": 6, "armband": true, "holster": true,
		"boards": true, "pockets": true, "belt_strap": true, "hair": "short"},
	"colonel": {"team": 1, "head": "cap_officer", "vest": "heavy", "gloves": 6, "holster": true, "boards": true,
		"medals": true, "hair": "short", "scale": 1.08},
}

static var _mesh_cache: Dictionary = {}
## Mesh LOD "size" of the body stand-in: on a phone at Rendah it takes over
## from about 40 m (60 m on Sedang, 120 m on Tinggi).
const BODY_LOD_SIZE := 0.35
static var _skin: Skin = null


# ------------------------------------------------------------------ skeleton
static func make_skeleton() -> Skeleton3D:
	var sk := Skeleton3D.new()
	for i in BONE_NAMES.size():
		sk.add_bone(BONE_NAMES[i])
	for i in BONE_NAMES.size():
		var p: int = BONE_PARENT[i]
		sk.set_bone_parent(i, p)
		var off: Vector3 = (BONE_POS[i] as Vector3) - ((BONE_POS[p] as Vector3) if p >= 0 else Vector3.ZERO)
		sk.set_bone_rest(i, Transform3D(Basis(), off))
		sk.set_bone_pose_position(i, off)
		sk.set_bone_pose_rotation(i, Quaternion())
	return sk


static func skin() -> Skin:
	if _skin == null:
		_skin = Skin.new()
		for i in BONE_NAMES.size():
			_skin.add_named_bind(BONE_NAMES[i], Transform3D(Basis(), -(BONE_POS[i] as Vector3)))
	return _skin


static func build_rig(variant: String, skin_tone: int = -1) -> Dictionary:
	var spec: Dictionary = SPECS.get(variant, SPECS["rifleman"])
	var team: int = int(spec.get("team", 1))
	var root := Node3D.new()
	root.name = "Rig"
	var sk := make_skeleton()
	sk.name = "Skeleton"
	root.add_child(sk)
	var mi := MeshInstance3D.new()
	mi.name = "Body"
	mi.mesh = body_mesh(variant)
	sk.add_child(mi)
	mi.skin = skin()
	mi.skeleton = NodePath("..")
	mi.layers = 2
	var mat := Mats.soldier(team, variant)
	if spec.has("accent"):
		mat.set_shader_parameter("accent_color", spec["accent"])
	if skin_tone >= 0:
		var skins := [Color(0.58, 0.43, 0.34), Color(0.48, 0.35, 0.27), Color(0.66, 0.5, 0.4), Color(0.42, 0.3, 0.23)]
		mat.set_shader_parameter("skin_color", skins[skin_tone % skins.size()])
	mi.material_override = mat
	var s: float = float(spec.get("scale", 1.0))
	root.scale = Vector3(s, s, s)
	return {"root": root, "skel": sk, "body": mi, "mat": mat, "team": team, "scale": s}


static func body_mesh(variant: String) -> ArrayMesh:
	if _mesh_cache.has(variant):
		return _mesh_cache[variant]
	var spec: Dictionary = SPECS.get(variant, SPECS["rifleman"])
	# phones: everyone but the player's own soldier gets rounder parts with fewer segments
	var hi := _build_body(spec, 0.6 if GS.lite_gfx and variant != "player" else 1.0)
	# stand-in for soldiers that are small on screen: coarse and without the small details
	var lo := _build_body(spec, 0.3, 0.03)
	var m: ArrayMesh = hi.commit_lod(lo, BODY_LOD_SIZE)
	_mesh_cache[variant] = m
	return m


# ------------------------------------------------------------------ body
static func _c(id: int, shade: float = 1.0) -> Color:
	return SkinKit.col(id, shade)


static func _tilt(k: SkinKit, start: int, pitch: float, lift: float) -> void:
	## Tilt a helmet back (brim up at the front, lower at the nape) and lift it.
	var pivot := Vector3(0, 1.69, 0.0)
	var xf := Transform3D(Basis(), pivot + Vector3(0, lift, 0)) * Transform3D(Basis(Vector3.RIGHT, pitch), Vector3.ZERO) * Transform3D(Basis(), -pivot)
	k.xform_from(start, xf)


static func _w(a: int, wa: float, b: int = -1, wb: float = 0.0) -> Dictionary:
	var d := {a: wa}
	if b >= 0 and wb > 0.0:
		d[b] = wb
	return d


static func _build_body(spec: Dictionary, detail: float = 1.0, min_part: float = 0.0) -> SkinKit:
	var k := SkinKit.new()
	k.detail = detail
	k.min_part = min_part
	var camo := _c(0)
	var skn := _c(1)
	var female: bool = spec.get("female", false)
	var rolled: bool = spec.get("rolled", false)
	var gl: int = int(spec.get("gloves", -1))
	var hand_col: Color = _c(gl) if gl >= 0 else skn

	# ---------------------------------------------------------------- torso
	var bust := 0.012 if female else 0.0
	var waist := -0.014 if female else 0.0
	var hip := 0.012 if female else 0.0
	var sh := -0.012 if female else 0.0
	k.tube([
		[0.84, Vector2(0, 0.005), Vector2(0.15 + hip, 0.105), _w(B_HIPS, 1.0)],
		[0.92, Vector2(0, 0.0), Vector2(0.172 + hip, 0.118), _w(B_HIPS, 1.0)],
		[1.0, Vector2(0, 0.0), Vector2(0.168 + hip * 0.5, 0.115), _w(B_HIPS, 0.7, B_SPINE, 0.3)],
		[1.08, Vector2(0, -0.004), Vector2(0.162 + waist, 0.112), _w(B_HIPS, 0.25, B_SPINE, 0.75)],
		[1.16, Vector2(0, -0.008), Vector2(0.168 + waist, 0.118), _w(B_SPINE, 0.7, B_CHEST, 0.3)],
		[1.25, Vector2(0, -0.01 - bust), Vector2(0.182, 0.126 + bust), _w(B_SPINE, 0.25, B_CHEST, 0.75)],
		[1.34, Vector2(0, -0.01 - bust), Vector2(0.194 + sh, 0.13 + bust), _w(B_CHEST, 1.0)],
		[1.41, Vector2(0, 0.0), Vector2(0.208 + sh, 0.124), _w(B_CHEST, 1.0)],
		[1.455, Vector2(0, 0.006), Vector2(0.16 + sh, 0.096), _w(B_CHEST, 1.0)],
		[1.48, Vector2(0, 0.012), Vector2(0.07, 0.06), _w(B_CHEST, 0.6, B_NECK, 0.4)],
	], camo, 16, 2.6, true, false)
	# collar
	k.tube([
		[1.445, Vector2(0, 0.01), Vector2(0.082, 0.076), _w(B_CHEST, 1.0)],
		[1.505, Vector2(0, 0.013), Vector2(0.07, 0.067), _w(B_CHEST, 0.55, B_NECK, 0.45)],
	], _c(0, 0.92), 12, 2.0, false, false)
	# neck
	k.tube([
		[1.44, Vector2(0, 0.012), Vector2(0.06, 0.057), _w(B_CHEST, 0.5, B_NECK, 0.5)],
		[1.51, Vector2(0, 0.014), Vector2(0.054, 0.053), _w(B_NECK, 1.0)],
		[1.57, Vector2(0, 0.014), Vector2(0.05, 0.05), _w(B_NECK, 0.3, B_HEAD, 0.7)],
	], skn, 10, 2.0, false, false)

	# ---------------------------------------------------------------- arms
	for side in [-1, 1]:
		var sx := float(side)
		var x := 0.19 * sx
		var ua: int = B_UA_L if side < 0 else B_UA_R
		var fa: int = B_FA_L if side < 0 else B_FA_R
		var hb: int = B_HAND_L if side < 0 else B_HAND_R
		var upper := [
			[1.47, Vector2(x * 0.97, 0.0), Vector2(0.056, 0.058), _w(B_CHEST, 0.45, ua, 0.55)],
			[1.40, Vector2(x, 0.0), Vector2(0.059, 0.058), _w(ua, 0.9, B_CHEST, 0.1)],
			[1.30, Vector2(x, 0.003), Vector2(0.052, 0.052), _w(ua, 1.0)],
			[1.20, Vector2(x, 0.003), Vector2(0.047, 0.047), _w(ua, 0.9, fa, 0.1)],
			[1.17, Vector2(x, 0.004), Vector2(0.046, 0.047), _w(ua, 0.75, fa, 0.25)],
			[1.14, Vector2(x, 0.005), Vector2(0.046, 0.048), _w(ua, 0.5, fa, 0.5)],
			[1.11, Vector2(x, 0.003), Vector2(0.046, 0.047), _w(ua, 0.25, fa, 0.75)],
		]
		var lower := [
			[1.06, Vector2(x, -0.002), Vector2(0.044, 0.045), _w(fa, 1.0)],
			[0.98, Vector2(x, -0.004), Vector2(0.04, 0.042), _w(fa, 1.0)],
			[0.92, Vector2(x, 0.0), Vector2(0.035, 0.037), _w(fa, 1.0)],
			[0.89, Vector2(x, 0.0), Vector2(0.033, 0.035), _w(fa, 0.6, hb, 0.4)],
		]
		if rolled:
			k.tube(upper, camo, 12, 2.0, false, false)
			# rolled cuff
			k.tube([
				[1.135, Vector2(x, 0.004), Vector2(0.052, 0.053), _w(ua, 0.45, fa, 0.55)],
				[1.095, Vector2(x, 0.002), Vector2(0.051, 0.052), _w(ua, 0.2, fa, 0.8)],
			], _c(0, 0.9), 12, 2.0, true, true)
			var skin_arm := [[1.13, Vector2(x, 0.004), Vector2(0.043, 0.044), _w(ua, 0.4, fa, 0.6)]]
			skin_arm.append_array(lower)
			k.tube(skin_arm, skn, 10, 2.0, false, true)
		else:
			var all_rings := upper.duplicate()
			all_rings.append_array(lower)
			k.tube(all_rings, camo, 12, 2.0, false, true)
			# sleeve cuff
			k.tube([
				[0.955, Vector2(x, -0.002), Vector2(0.042, 0.044), _w(fa, 1.0)],
				[0.915, Vector2(x, 0.0), Vector2(0.039, 0.041), _w(fa, 1.0)],
			], _c(0, 0.88), 10, 2.0, false, true)
		# deltoid
		k.weights_from(_w(ua, 0.7, B_CHEST, 0.3))
		k.ellipsoid(Vector3(0.066, 0.06, 0.066), Transform3D(Basis(), Vector3(0.188 * sx, 1.428, 0.0)), camo, 12, 6)
		# hand: palm, curled fingers, thumb
		k.bone(hb)
		k.sbox(Vector3(0.034, 0.088, 0.082), Transform3D(Basis(), Vector3(x - 0.003 * sx, 0.836, 0.0)), hand_col, 3.5, 8, 5)
		k.sbox(Vector3(0.042, 0.052, 0.078), Transform3D(Basis(Vector3(0, 0, 1), 0.25 * sx), Vector3(x - 0.02 * sx, 0.783, 0.002)), hand_col, 3.0, 8, 5)
		k.sbox(Vector3(0.024, 0.055, 0.024), Transform3D(Basis(Vector3(1, 0, 0), 0.5) * Basis(Vector3(0, 0, 1), -0.3 * sx), Vector3(x - 0.012 * sx, 0.83, -0.043)), hand_col, 3.0, 6, 4)
		if gl >= 0:
			k.tube([
				[0.905, Vector2(x, 0.0), Vector2(0.038, 0.04), _w(fa, 0.5, hb, 0.5)],
				[0.87, Vector2(x, 0.0), Vector2(0.036, 0.042), _w(hb, 1.0)],
			], hand_col, 10, 2.0, true, false)

	# ---------------------------------------------------------------- legs
	for side in [-1, 1]:
		var sx := float(side)
		var x := 0.1 * sx
		var th: int = B_TH_L if side < 0 else B_TH_R
		var shb: int = B_SH_L if side < 0 else B_SH_R
		var ft: int = B_FT_L if side < 0 else B_FT_R
		k.tube([
			[0.96, Vector2(x * 0.88, 0.0), Vector2(0.089 + hip * 0.5, 0.095), _w(B_HIPS, 0.65, th, 0.35)],
			[0.88, Vector2(x, 0.0), Vector2(0.088 + hip * 0.5, 0.092), _w(B_HIPS, 0.2, th, 0.8)],
			[0.78, Vector2(x, -0.003), Vector2(0.079, 0.085), _w(th, 1.0)],
			[0.66, Vector2(x, -0.004), Vector2(0.069, 0.073), _w(th, 1.0)],
			[0.56, Vector2(x, -0.006), Vector2(0.059, 0.063), _w(th, 0.85, shb, 0.15)],
			[0.53, Vector2(x, -0.008), Vector2(0.057, 0.062), _w(th, 0.7, shb, 0.3)],
			[0.51, Vector2(x, -0.009), Vector2(0.056, 0.061), _w(th, 0.5, shb, 0.5)],
			[0.48, Vector2(x, -0.008), Vector2(0.055, 0.06), _w(th, 0.25, shb, 0.75)],
			[0.42, Vector2(x, -0.002), Vector2(0.056, 0.06), _w(shb, 1.0)],
			[0.34, Vector2(x, 0.002), Vector2(0.056, 0.058), _w(shb, 1.0)],
			[0.29, Vector2(x, 0.0), Vector2(0.058, 0.06), _w(shb, 1.0)],
			[0.265, Vector2(x, 0.0), Vector2(0.05, 0.052), _w(shb, 1.0)],
		], camo, 12, 2.0, false, true)
		var boot := _c(2)
		k.tube([
			[0.275, Vector2(x, 0.0), Vector2(0.05, 0.052), _w(shb, 1.0)],
			[0.17, Vector2(x, 0.0), Vector2(0.048, 0.05), _w(shb, 0.85, ft, 0.15)],
			[0.11, Vector2(x, -0.004), Vector2(0.05, 0.058), _w(shb, 0.35, ft, 0.65)],
			[0.07, Vector2(x, -0.01), Vector2(0.052, 0.07), _w(ft, 1.0)],
		], boot, 10, 2.2, false, false)
		k.bone(ft)
		k.sbox(Vector3(0.1, 0.085, 0.27), Transform3D(Basis(), Vector3(x, 0.058, -0.055)), boot, 3.2, 10, 6)
		k.sbox(Vector3(0.106, 0.026, 0.285), Transform3D(Basis(), Vector3(x, 0.013, -0.055)), _c(6), 6.0, 10, 4)
		k.box(Vector3(0.03, 0.004, 0.11), Transform3D(Basis(Vector3(1, 0, 0), -0.5), Vector3(x, 0.1, -0.1)), _c(10, 0.8))
		if spec.get("kneepads", false):
			k.weights_from(_w(shb, 0.75, th, 0.25))
			k.sbox(Vector3(0.088, 0.1, 0.04), Transform3D(Basis(Vector3(1, 0, 0), -0.08), Vector3(x, 0.505, -0.066)), _c(6, 1.3), 3.0, 8, 5)
		if side > 0 and spec.get("holster", false):
			k.bone(th)
			k.sbox(Vector3(0.042, 0.17, 0.1), Transform3D(Basis(Vector3(0, 0, 1), 0.06), Vector3(0.188, 0.8, 0.005)), _c(6), 4.0, 8, 5)
			k.sbox(Vector3(0.03, 0.07, 0.035), Transform3D(Basis(Vector3(1, 0, 0), -0.35), Vector3(0.19, 0.9, 0.03)), _c(6, 0.8), 4.0, 6, 4)
			k.tube([
				[0.75, Vector2(x, -0.003), Vector2(0.082, 0.088), _w(th, 1.0)],
				[0.73, Vector2(x, -0.003), Vector2(0.081, 0.087), _w(th, 1.0)],
			], _c(10), 12, 2.0, false, false)

	# ---------------------------------------------------------------- belt
	k.tube([
		[0.97, Vector2(0, 0.0), Vector2(0.178 + hip * 0.5, 0.123), _w(B_HIPS, 0.85, B_SPINE, 0.15)],
		[1.025, Vector2(0, -0.002), Vector2(0.174 + hip * 0.3, 0.121), _w(B_HIPS, 0.7, B_SPINE, 0.3)],
	], _c(10), 16, 2.6, false, false)
	k.weights_from(_w(B_HIPS, 0.8, B_SPINE, 0.2))
	k.sbox(Vector3(0.05, 0.036, 0.012), Transform3D(Basis(), Vector3(0, 0.998, -0.126)), _c(5), 5.0, 6, 4)
	for pp in [[-0.15, -0.075, -0.75], [0.15, -0.075, 0.75], [-0.1, 0.11, 0.35]]:
		var bx: float = pp[0]
		var bz: float = pp[1]
		var yaw: float = pp[2]
		k.sbox(Vector3(0.07, 0.085, 0.045), Transform3D(Basis(Vector3.UP, yaw), Vector3(bx * 1.06, 0.97, bz * 1.5)), _c(3, 0.95), 4.0, 8, 5)
	k.cyl(0.04, 0.04, 0.13, Transform3D(Basis(), Vector3(0.09, 0.95, 0.125)), _c(13), 10)

	# ---------------------------------------------------------------- vests
	var vest: String = spec.get("vest", "none")
	var vc := _c(3)
	if vest == "plate" or vest == "heavy":
		var g := 0.022 if vest == "plate" else 0.04
		k.tube([
			[1.08, Vector2(0, -0.004), Vector2(0.168 + g, 0.12 + g), _w(B_SPINE, 0.75, B_CHEST, 0.25)],
			[1.2, Vector2(0, -0.008), Vector2(0.176 + g, 0.124 + g), _w(B_SPINE, 0.3, B_CHEST, 0.7)],
			[1.3, Vector2(0, -0.01), Vector2(0.19 + g, 0.132 + g), _w(B_CHEST, 1.0)],
			[1.39, Vector2(0, -0.004), Vector2(0.192 + g, 0.128 + g), _w(B_CHEST, 1.0)],
		], vc, 16, 3.0, false, false)
		k.weights_from(_w(B_CHEST, 0.85, B_SPINE, 0.15))
		var fz := -0.152 - (g - 0.022)
		k.sbox(Vector3(0.29 + g, 0.31 + g, 0.05 + g * 0.5), Transform3D(Basis(), Vector3(0, 1.255, fz)), vc, 5.0, 10, 6)
		k.sbox(Vector3(0.3 + g, 0.32 + g, 0.05), Transform3D(Basis(), Vector3(0, 1.27, 0.143 + (g - 0.022))), vc, 5.0, 10, 6)
		k.bone(B_CHEST)
		for sd in [-1.0, 1.0]:
			k.sbox(Vector3(0.065, 0.03, 0.27), Transform3D(Basis(Vector3(0, 0, 1), -0.32 * sd), Vector3(0.105 * sd, 1.468, 0.0)), vc, 4.0, 8, 4)
		k.weights_from(_w(B_CHEST, 0.6, B_SPINE, 0.4))
		for i in 3:
			var px := -0.082 + i * 0.082
			k.sbox(Vector3(0.074, 0.115, 0.046), Transform3D(Basis(), Vector3(px, 1.17, fz - 0.046)), _c(3, 1.08), 4.5, 8, 5)
			k.box(Vector3(0.056, 0.045, 0.024), Transform3D(Basis(Vector3(1, 0, 0), 0.1), Vector3(px, 1.245, fz - 0.046)), _c(6))
			k.box(Vector3(0.076, 0.012, 0.05), Transform3D(Basis(), Vector3(px, 1.226, fz - 0.046)), _c(3, 0.9))
		k.bone(B_CHEST)
		k.sbox(Vector3(0.17, 0.07, 0.034), Transform3D(Basis(), Vector3(0, 1.355, fz - 0.04)), _c(3, 0.92), 4.0, 8, 4)
		k.sbox(Vector3(0.06, 0.075, 0.05), Transform3D(Basis(Vector3.UP, -0.9), Vector3(0.19 + g, 1.2, -0.11)), _c(3, 1.05), 4.0, 8, 4)
		if vest == "heavy":
			# neck guard, pauldrons, groin plate
			k.tube([
				[1.43, Vector2(0, 0.012), Vector2(0.105, 0.098), _w(B_CHEST, 1.0)],
				[1.505, Vector2(0, 0.015), Vector2(0.085, 0.08), _w(B_CHEST, 0.7, B_NECK, 0.3)],
			], vc, 14, 2.4, false, true)
			for sd in [-1, 1]:
				var uab: int = B_UA_L if sd < 0 else B_UA_R
				k.weights_from(_w(uab, 0.65, B_CHEST, 0.35))
				k.dome(Vector3(0.082, 0.062, 0.085), Transform3D(Basis(Vector3(0, 0, 1), -0.35 * sd), Vector3(0.2 * sd, 1.43, 0.0)), _c(4), 12, 4, 0.05, 0.01)
			k.bone(B_HIPS)
			k.sbox(Vector3(0.17, 0.14, 0.03), Transform3D(Basis(Vector3(1, 0, 0), 0.08), Vector3(0, 0.91, -0.135)), vc, 5.0, 8, 4)
	elif vest == "rig":
		k.weights_from(_w(B_CHEST, 0.55, B_SPINE, 0.45))
		k.sbox(Vector3(0.3, 0.17, 0.05), Transform3D(Basis(), Vector3(0, 1.17, -0.142)), vc, 5.0, 10, 5)
		for i in 4:
			var px := -0.105 + i * 0.07
			k.sbox(Vector3(0.062, 0.1, 0.04), Transform3D(Basis(), Vector3(px, 1.15, -0.184)), _c(3, 1.08), 4.5, 6, 4)
			k.box(Vector3(0.05, 0.035, 0.022), Transform3D(Basis(), Vector3(px, 1.215, -0.184)), _c(6))
		k.bone(B_CHEST)
		for sd in [-1.0, 1.0]:
			k.strap([Vector3(0.11 * sd, 1.25, -0.14), Vector3(0.12 * sd, 1.4, -0.12), Vector3(0.1 * sd, 1.468, -0.02),
				Vector3(0.09 * sd, 1.43, 0.1), Vector3(0.03 * sd, 1.25, 0.14), Vector3(-0.1 * sd, 1.08, 0.13)], 0.045, 0.012, _c(10), Vector3.FORWARD)
	if vest == "none":
		# uniform tunic details: pockets, buttons
		k.bone(B_CHEST)
		if spec.get("pockets", false):
			for sd in [-1.0, 1.0]:
				k.sbox(Vector3(0.085, 0.095, 0.016), Transform3D(Basis(), Vector3(0.085 * sd, 1.325, -0.128 - bust)), _c(0, 0.9), 5.0, 6, 4)
				k.box(Vector3(0.088, 0.03, 0.02), Transform3D(Basis(), Vector3(0.085 * sd, 1.365, -0.13 - bust)), _c(0, 0.85))
			for i in 4:
				k.weights_from(_w(B_CHEST, 1.0 - i * 0.2, B_SPINE, i * 0.2))
				k.ellipsoid(Vector3(0.006, 0.006, 0.004), Transform3D(Basis(), Vector3(0, 1.4 - i * 0.085, -0.13 - bust * (1.0 - i * 0.3))), _c(5), 6, 3)
	if spec.get("belt_strap", false):
		k.bone(B_CHEST)
		k.strap([Vector3(0.13, 1.46, -0.07), Vector3(0.06, 1.33, -0.135), Vector3(-0.06, 1.18, -0.13), Vector3(-0.15, 1.04, -0.12)], 0.035, 0.008, _c(2), Vector3.FORWARD)
	if spec.get("pack", false):
		k.bone(B_CHEST)
		var pz := 0.145 + (0.06 if vest == "plate" else 0.03)
		k.sbox(Vector3(0.27, 0.34, 0.12), Transform3D(Basis(), Vector3(0, 1.22, pz + 0.06)), _c(3, 0.92), 4.0, 10, 6)
		k.sbox(Vector3(0.22, 0.14, 0.05), Transform3D(Basis(), Vector3(0, 1.17, pz + 0.135)), _c(3, 1.05), 4.0, 8, 5)
		k.box(Vector3(0.24, 0.02, 0.1), Transform3D(Basis(), Vector3(0, 1.39, pz + 0.06)), _c(10))
	if spec.get("radio", false):
		k.bone(B_CHEST)
		k.sbox(Vector3(0.07, 0.12, 0.05), Transform3D(Basis(Vector3.UP, 1.3), Vector3(-0.205, 1.25, 0.05)), _c(3, 0.95), 4.0, 8, 4)
		k.cyl_between(Vector3(-0.215, 1.31, 0.07), Vector3(-0.24, 1.72, 0.16), 0.0035, _c(6), 5, false, 0.002)
	if spec.get("boards", false):
		k.bone(B_CHEST)
		for sd in [-1.0, 1.0]:
			k.sbox(Vector3(0.05, 0.014, 0.115), Transform3D(Basis(Vector3(0, 0, 1), -0.3 * sd), Vector3(0.16 * sd, 1.462, 0.0)), _c(8), 5.0, 6, 4)
	if spec.get("medals", false):
		k.bone(B_CHEST)
		for i in 3:
			k.box(Vector3(0.022, 0.012, 0.006), Transform3D(Basis(), Vector3(-0.115 + i * 0.024, 1.36, -0.205)), _c(8 if i != 1 else 14, 0.8))
			k.ellipsoid(Vector3(0.009, 0.009, 0.003), Transform3D(Basis(), Vector3(-0.115 + i * 0.024, 1.34, -0.205)), _c(5, 1.4), 6, 3)

	# ---------------------------------------------------------------- arm insignia
	if spec.get("armband", false):
		k.tube([
			[1.375, Vector2(-0.19, 0.0), Vector2(0.0615, 0.061), _w(B_UA_L, 1.0)],
			[1.315, Vector2(-0.19, 0.002), Vector2(0.0575, 0.0575), _w(B_UA_L, 1.0)],
		], _c(8), 12, 2.0, false, false)
	if spec.get("patch", false):
		k.bone(B_UA_L)
		k.sbox(Vector3(0.012, 0.058, 0.05), Transform3D(Basis(), Vector3(-0.247, 1.37, 0.0)), _c(8), 5.0, 6, 4)
		k.sbox(Vector3(0.008, 0.03, 0.026), Transform3D(Basis(), Vector3(-0.253, 1.372, 0.0)), _c(11, 1.5), 4.0, 6, 3)

	# ---------------------------------------------------------------- head
	var hstart := k.verts.size()
	_build_head(k, spec)
	k.xform_from(hstart, Transform3D(Basis(), Vector3(0, -0.018, 0)))
	return k


static func _build_head(k: SkinKit, spec: Dictionary) -> void:
	var skn := _c(1)
	var female: bool = spec.get("female", false)
	var fw := 0.94 if female else 1.0
	var head_rings := [
		[1.552, Vector2(0, -0.046), Vector2(0.026 * fw, 0.02), _w(B_HEAD, 1.0)],
		[1.566, Vector2(0, -0.036), Vector2(0.05 * fw, 0.05), _w(B_HEAD, 1.0)],
		[1.59, Vector2(0, -0.013), Vector2(0.066 * fw, 0.083), _w(B_HEAD, 1.0)],
		[1.625, Vector2(0, -0.003), Vector2(0.074 * fw, 0.098), _w(B_HEAD, 1.0)],
		[1.66, Vector2(0, 0.004), Vector2(0.079 * fw, 0.103), _w(B_HEAD, 1.0)],
		[1.70, Vector2(0, 0.008), Vector2(0.08 * fw, 0.103), _w(B_HEAD, 1.0)],
		[1.735, Vector2(0, 0.012), Vector2(0.074 * fw, 0.095), _w(B_HEAD, 1.0)],
		[1.765, Vector2(0, 0.015), Vector2(0.058 * fw, 0.075), _w(B_HEAD, 1.0)],
		[1.785, Vector2(0, 0.016), Vector2(0.032 * fw, 0.042), _w(B_HEAD, 1.0)],
	]
	k.tube(head_rings, skn, 14, 2.0, true, true)
	k.bone(B_HEAD)
	var mask: String = spec.get("mask", "none")
	var head: String = spec.get("head", "none")
	if mask == "none" and head != "helmet_heavy":
		# face
		k.sbox(Vector3(0.024, 0.044, 0.03), Transform3D(Basis(Vector3(1, 0, 0), -0.22), Vector3(0, 1.652, -0.103)), skn, 2.6, 8, 5)
		k.sbox(Vector3(0.11 * fw, 0.016, 0.022), Transform3D(Basis(), Vector3(0, 1.706, -0.092)), _c(1, 0.96), 3.0, 8, 4)
		for sd in [-1.0, 1.0]:
			k.ellipsoid(Vector3(0.012, 0.0075, 0.006), Transform3D(Basis(), Vector3(0.031 * sd * fw, 1.688, -0.095)), _c(11), 8, 4)
			k.box(Vector3(0.03, 0.006, 0.008), Transform3D(Basis(Vector3(0, 0, 1), 0.12 * sd), Vector3(0.032 * sd * fw, 1.702, -0.1)), _c(11))
			k.sbox(Vector3(0.016, 0.05, 0.03), Transform3D(Basis(Vector3.UP, 0.2 * sd), Vector3(0.079 * sd * fw, 1.668, 0.014)), skn, 3.0, 6, 4)
		k.sbox(Vector3(0.034, 0.008, 0.012), Transform3D(Basis(), Vector3(0, 1.598, -0.087)), _c(1, 0.72), 3.0, 6, 3)
		for sd in [-1.0, 1.0]:
			k.ellipsoid(Vector3(0.02, 0.012, 0.012), Transform3D(Basis(), Vector3(0.047 * sd * fw, 1.652, -0.08)), _c(1, 1.0), 8, 4)
			k.ellipsoid(Vector3(0.019, 0.011, 0.006), Transform3D(Basis(), Vector3(0.031 * sd * fw, 1.686, -0.092)), _c(1, 0.78), 8, 4)
		k.ellipsoid(Vector3(0.026, 0.018, 0.02), Transform3D(Basis(), Vector3(0, 1.566, -0.066)), _c(1, 0.98), 8, 4)
		if spec.get("beard", false):
			k.tube([
				[1.548, Vector2(0, -0.048), Vector2(0.03, 0.024), _w(B_HEAD, 1.0)],
				[1.565, Vector2(0, -0.038), Vector2(0.053, 0.053), _w(B_HEAD, 1.0)],
				[1.59, Vector2(0, -0.015), Vector2(0.069, 0.086), _w(B_HEAD, 1.0)],
				[1.612, Vector2(0, -0.006), Vector2(0.075, 0.097), _w(B_HEAD, 1.0)],
			], _c(12, 1.9), 14, 2.0, true, false)
	var hair: String = spec.get("hair", "none")
	if hair != "none":
		k.bone(B_HEAD)
		k.dome(Vector3(0.085 * fw, 0.088, 0.1), Transform3D(Basis(), Vector3(0, 1.702, 0.022)), _c(11), 14, 5, 0.035, 0.0)
		if hair == "bun":
			k.ellipsoid(Vector3(0.04, 0.034, 0.034), Transform3D(Basis(), Vector3(0, 1.715, 0.118)), _c(11), 10, 5)
	k.bone(B_HEAD)
	match mask:
		"gas":
			var rub := _c(12)
			k.ellipsoid(Vector3(0.082, 0.088, 0.06), Transform3D(Basis(), Vector3(0, 1.64, -0.068)), rub, 14, 8)
			for sd in [-1.0, 1.0]:
				var ex := Basis(Vector3(1, 0, 0), PI * 0.5) * Basis(Vector3(0, 0, 1), 0.0)
				var dirb := Basis(Vector3.UP, -0.32 * sd) * ex
				k.cyl(0.029, 0.029, 0.014, Transform3D(dirb, Vector3(0.035 * sd, 1.686, -0.112)), _c(5), 14)
				k.cyl(0.024, 0.024, 0.018, Transform3D(dirb, Vector3(0.035 * sd, 1.686, -0.114)), _c(9), 14)
				k.strap([Vector3(0.075 * sd, 1.68, -0.06), Vector3(0.084 * sd, 1.7, 0.03), Vector3(0.05 * sd, 1.73, 0.1)], 0.016, 0.004, rub, Vector3(sd, 0, 0))
			var fdir := Vector3(0.3, -0.5, -0.81).normalized()
			k.cyl_between(Vector3(0.022, 1.6, -0.118), Vector3(0.022, 1.6, -0.118) + fdir * 0.08, 0.037, _c(13), 14)
			k.cyl_between(Vector3(0.022, 1.6, -0.118) + fdir * 0.078, Vector3(0.022, 1.6, -0.118) + fdir * 0.086, 0.03, _c(6), 12)
			k.cyl_between(Vector3(-0.025, 1.6, -0.12), Vector3(-0.03, 1.59, -0.142), 0.019, _c(6), 10)
	match head:
		"helmet_g":
			var h0 := k.verts.size()
			var cover := _c(0, 0.95)
			k.dome(Vector3(0.122, 0.112, 0.134), Transform3D(Basis(), Vector3(0, 1.695, 0.008)), cover, 18, 6, 0.03, 0.006)
			k.tube([
				[1.728, Vector2(0, 0.008), Vector2(0.121, 0.133), _w(B_HEAD, 1.0)],
				[1.75, Vector2(0, 0.008), Vector2(0.115, 0.127), _w(B_HEAD, 1.0)],
			], _c(10), 18, 2.0, false, false)
			for sd in [-1.0, 1.0]:
				k.sbox(Vector3(0.012, 0.024, 0.1), Transform3D(Basis(), Vector3(0.124 * sd, 1.69, 0.004)), _c(6), 4.0, 6, 3)
				k.strap([Vector3(0.106 * sd, 1.676, 0.018), Vector3(0.078 * sd, 1.6, -0.02), Vector3(0.0, 1.556, -0.05)], 0.013, 0.004, _c(10), Vector3(sd, 0, 0))
			if spec.get("goggles", false):
				k.tube([
					[1.758, Vector2(0, 0.009), Vector2(0.114, 0.126), _w(B_HEAD, 1.0)],
					[1.776, Vector2(0, 0.01), Vector2(0.108, 0.12), _w(B_HEAD, 1.0)],
				], _c(6), 18, 2.0, false, false)
				for sd in [-1.0, 1.0]:
					k.sbox(Vector3(0.05, 0.034, 0.02), Transform3D(Basis(Vector3.UP, -0.35 * sd) * Basis(Vector3(1, 0, 0), -0.5), Vector3(0.037 * sd, 1.772, -0.112)), _c(9), 4.0, 8, 4)
			else:
				k.sbox(Vector3(0.045, 0.04, 0.016), Transform3D(Basis(Vector3(1, 0, 0), -0.5), Vector3(0, 1.73, -0.13)), _c(6), 4.0, 6, 3)
			_tilt(k, h0, 0.16, 0.022)
		"helmet_l":
			var h1 := k.verts.size()
			var hc := _c(4)
			k.dome(Vector3(0.127, 0.116, 0.138), Transform3D(Basis(), Vector3(0, 1.69, 0.01)), hc, 18, 6, 0.045, 0.022)
			k.sbox(Vector3(0.022, 0.014, 0.21), Transform3D(Basis(), Vector3(0, 1.803, 0.008)), _c(4, 0.85), 4.0, 6, 3)
			for sd in [-1.0, 1.0]:
				k.ellipsoid(Vector3(0.008, 0.008, 0.004), Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(0.13 * sd, 1.68, 0.0)), _c(5), 6, 3)
			_tilt(k, h1, 0.12, 0.018)
		"helmet_heavy":
			var hh := _c(4, 0.9)
			k.dome(Vector3(0.135, 0.126, 0.145), Transform3D(Basis(), Vector3(0, 1.685, 0.01)), hh, 18, 6, 0.085, 0.0)
			var face := Basis(Vector3(1, 0, 0), 0.05)
			k.sbox(Vector3(0.17, 0.16, 0.06), Transform3D(face, Vector3(0, 1.635, -0.108)), _c(5, 0.9), 3.4, 12, 7)
			k.box(Vector3(0.12, 0.014, 0.02), Transform3D(face, Vector3(0, 1.683, -0.137)), _c(14, 0.6))
			for i in 4:
				k.box(Vector3(0.006, 0.05, 0.012), Transform3D(face, Vector3(-0.03 + i * 0.02, 1.6, -0.139)), _c(6))
		"cap_officer":
			var top := _c(4, 0.9)
			k.tube([
				[1.712, Vector2(0, 0.012), Vector2(0.087, 0.103), _w(B_HEAD, 1.0)],
				[1.745, Vector2(0, 0.008), Vector2(0.094, 0.11), _w(B_HEAD, 1.0)],
			], _c(8), 16, 2.0, false, false)
			k.tube([
				[1.745, Vector2(0, 0.008), Vector2(0.094, 0.11), _w(B_HEAD, 1.0)],
				[1.785, Vector2(0, 0.0), Vector2(0.118, 0.137), _w(B_HEAD, 1.0)],
				[1.8, Vector2(0, -0.002), Vector2(0.116, 0.135), _w(B_HEAD, 1.0)],
			], top, 16, 2.0, false, true)
			k.sbox(Vector3(0.16, 0.012, 0.072), Transform3D(Basis(Vector3(1, 0, 0), 0.32), Vector3(0, 1.716, -0.118)), _c(2, 0.8), 3.0, 10, 4)
			k.sbox(Vector3(0.03, 0.028, 0.01), Transform3D(Basis(), Vector3(0, 1.77, -0.124)), _c(5, 1.5), 4.0, 6, 3)
		"beret":
			k.tube([
				[1.728, Vector2(0, 0.014), Vector2(0.084, 0.104), _w(B_HEAD, 1.0)],
				[1.744, Vector2(0, 0.014), Vector2(0.085, 0.105), _w(B_HEAD, 1.0)],
			], _c(2), 16, 2.0, false, false)
			k.ellipsoid(Vector3(0.1, 0.034, 0.118), Transform3D(Basis(Vector3(0, 0, 1), -0.22), Vector3(0.014, 1.774, 0.014)), _c(15), 16, 6)
			k.sbox(Vector3(0.024, 0.03, 0.01), Transform3D(Basis(), Vector3(-0.045, 1.762, -0.093)), _c(8), 4.0, 6, 3)
		"boonie":
			var bc := _c(0)
			k.tube([
				[1.7, Vector2(0, 0.012), Vector2(0.09, 0.105), _w(B_HEAD, 1.0)],
				[1.76, Vector2(0, 0.012), Vector2(0.094, 0.108), _w(B_HEAD, 1.0)],
				[1.79, Vector2(0, 0.012), Vector2(0.088, 0.1), _w(B_HEAD, 1.0)],
			], bc, 16, 2.2, false, true)
			k.tube([
				[1.715, Vector2(0, 0.012), Vector2(0.093, 0.108), _w(B_HEAD, 1.0)],
				[1.735, Vector2(0, 0.012), Vector2(0.095, 0.11), _w(B_HEAD, 1.0)],
			], _c(10), 16, 2.2, false, false)
			k.cyl(0.175, 0.1, 0.035, Transform3D(Basis(), Vector3(0, 1.7, 0.012)), bc, 18, true)
		"cap_soft":
			var sc := _c(0)
			k.tube([
				[1.7, Vector2(0, 0.014), Vector2(0.087, 0.104), _w(B_HEAD, 1.0)],
				[1.77, Vector2(0, 0.01), Vector2(0.09, 0.104), _w(B_HEAD, 1.0)],
				[1.785, Vector2(0, 0.01), Vector2(0.088, 0.1), _w(B_HEAD, 1.0)],
			], sc, 16, 2.6, false, true)
			k.sbox(Vector3(0.15, 0.012, 0.075), Transform3D(Basis(Vector3(1, 0, 0), 0.2), Vector3(0, 1.712, -0.12)), sc, 3.0, 10, 4)
		"hood":
			var hd := _c(0, 0.92)
			k.dome(Vector3(0.112, 0.118, 0.128), Transform3D(Basis(), Vector3(0, 1.67, 0.02)), hd, 16, 6, 0.12, 0.03)
			k.sbox(Vector3(0.23, 0.05, 0.08), Transform3D(Basis(), Vector3(0, 1.79, -0.06)), hd, 3.0, 8, 4)
