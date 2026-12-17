extends RefCounted
## Procedural vehicle meshes (truck, jeep, tank, helicopter). Models face -Z,
## origin at ground level. Each mesh has one surface per material.

const MatLib = preload("res://scripts/gen/mats.gd")
const MeshKit = preload("res://scripts/gen/meshkit.gd")

static var _cache: Dictionary = {}


class Multi:
	var kits: Dictionary = {}

	func k(mat: String) -> MeshKit:
		if not kits.has(mat):
			kits[mat] = MeshKit.new()
		return kits[mat]

	func box(mat: String, size: Vector3, pos: Vector3, rot: Vector3 = Vector3.ZERO) -> void:
		k(mat).box(size, Transform3D(Basis.from_euler(rot), pos), Color.WHITE)

	func cyl(mat: String, r0: float, r1: float, h: float, pos: Vector3, rot: Vector3 = Vector3.ZERO, segs: int = 12) -> void:
		k(mat).cylinder(r0, r1, h, Transform3D(Basis.from_euler(rot), pos), Color.WHITE, segs)

	func wheel(mat_tire: String, mat_hub: String, r: float, w: float, pos: Vector3) -> void:
		var rot := Vector3(0, 0, PI / 2.0)
		cyl(mat_tire, r, r, w, pos, rot, 14)
		cyl(mat_hub, r * 0.55, r * 0.55, w + 0.04, pos, rot, 10)

	func build() -> ArrayMesh:
		var mesh := ArrayMesh.new()
		for m in kits:
			(kits[m] as MeshKit).commit(mesh, MatLib.get_mat(m))
		return mesh


static func truck(burnt: bool = false, faction: int = 0) -> ArrayMesh:
	var key := "truck%s%d" % [burnt, faction]
	if _cache.has(key):
		return _cache[key]
	var m := Multi.new()
	var body := "metal_burnt" if burnt else ("metal_olive" if faction == 0 else "metal_grey")
	var dark := "metal_burnt" if burnt else "metal_dark"
	m.box(dark, Vector3(1.9, 0.3, 7.0), Vector3(0, 0.95, 0))
	m.box(body, Vector3(2.35, 1.45, 1.9), Vector3(0, 1.95, -2.35))
	m.box(body, Vector3(2.1, 0.95, 1.35), Vector3(0, 1.55, -3.95))
	m.box(dark, Vector3(1.9, 0.75, 0.08), Vector3(0, 1.5, -4.65))
	m.box(dark, Vector3(2.4, 0.22, 0.25), Vector3(0, 0.95, -4.75))
	m.box(body, Vector3(2.5, 0.12, 1.9), Vector3(0, 2.72, -2.35))
	if not burnt:
		m.box("glass", Vector3(2.05, 0.62, 0.06), Vector3(0, 2.25, -3.31), Vector3(-0.12, 0, 0))
		m.box("glass", Vector3(0.06, 0.55, 0.9), Vector3(1.18, 2.25, -2.3))
		m.box("glass", Vector3(0.06, 0.55, 0.9), Vector3(-1.18, 2.25, -2.3))
		m.box("lamp", Vector3(0.3, 0.2, 0.05), Vector3(0.75, 1.75, -4.64))
		m.box("lamp", Vector3(0.3, 0.2, 0.05), Vector3(-0.75, 1.75, -4.64))
	for sx in [-1.0, 1.0]:
		m.box(body, Vector3(0.45, 0.12, 1.4), Vector3(sx * 1.05, 1.42, -3.6))
		m.box(body, Vector3(0.4, 0.1, 3.6), Vector3(sx * 1.2, 1.35, 1.3))
	# cargo bed
	m.box("wood_dark", Vector3(2.45, 0.14, 4.6), Vector3(0, 1.25, 1.1))
	for sx in [-1.0, 1.0]:
		m.box("wood_dark", Vector3(0.08, 0.6, 4.6), Vector3(sx * 1.2, 1.6, 1.1))
	m.box("wood_dark", Vector3(2.45, 0.6, 0.08), Vector3(0, 1.6, 3.38))
	if burnt:
		for zz in [-0.8, 0.6, 2.0, 3.2]:
			m.box("metal_burnt", Vector3(2.4, 0.06, 0.06), Vector3(0, 3.05, zz))
	else:
		var canvas := "canvas" if faction == 0 else "canvas_dark"
		m.box(canvas, Vector3(2.5, 1.3, 4.55), Vector3(0, 2.55, 1.1))
		m.k(canvas).prism_roof(4.55, 2.5, 0.35, Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(0, 3.2, 1.1)), Color.WHITE, 0.0)
	var tire := "metal_burnt" if burnt else "tire"
	for p in [Vector3(1.05, 0.55, -3.6), Vector3(-1.05, 0.55, -3.6), Vector3(1.05, 0.55, 0.4), Vector3(-1.05, 0.55, 0.4),
			Vector3(1.05, 0.55, 1.7), Vector3(-1.05, 0.55, 1.7)]:
		m.wheel(tire, dark, 0.55 if not burnt else 0.42, 0.42, p)
	var mesh := m.build()
	_cache[key] = mesh
	return mesh


static func jeep(burnt: bool = false, faction: int = 0) -> ArrayMesh:
	var key := "jeep%s%d" % [burnt, faction]
	if _cache.has(key):
		return _cache[key]
	var m := Multi.new()
	var body := "metal_burnt" if burnt else ("metal_olive" if faction == 0 else "metal_grey")
	var dark := "metal_burnt" if burnt else "metal_dark"
	m.box(body, Vector3(1.75, 0.65, 3.9), Vector3(0, 0.95, 0))
	m.box(body, Vector3(1.6, 0.35, 1.3), Vector3(0, 1.38, -1.25))
	m.box(dark, Vector3(1.5, 0.5, 0.06), Vector3(0, 1.0, -1.97))
	m.box(dark, Vector3(1.6, 0.06, 0.06), Vector3(0, 1.95, -0.5))
	for sx in [-0.78, 0.78]:
		m.box(dark, Vector3(0.06, 0.6, 0.06), Vector3(sx, 1.65, -0.5))
	if not burnt:
		m.box("glass", Vector3(1.45, 0.45, 0.04), Vector3(0, 1.65, -0.52))
	m.box("canvas_dark", Vector3(0.5, 0.5, 0.5), Vector3(0.4, 1.45, 0.4))
	m.box("canvas_dark", Vector3(0.5, 0.5, 0.5), Vector3(-0.4, 1.45, 0.4))
	m.box(dark, Vector3(1.7, 0.06, 0.06), Vector3(0, 2.0, 0.9))
	for sx in [-0.8, 0.8]:
		m.box(dark, Vector3(0.06, 0.8, 0.06), Vector3(sx, 1.6, 0.9))
	for sx in [-1.0, 1.0]:
		m.box(body, Vector3(0.3, 0.08, 1.0), Vector3(sx * 0.92, 1.2, -1.35))
		m.box(body, Vector3(0.3, 0.08, 1.0), Vector3(sx * 0.92, 1.2, 1.35))
	var tire := "metal_burnt" if burnt else "tire"
	for p in [Vector3(0.88, 0.42, -1.35), Vector3(-0.88, 0.42, -1.35), Vector3(0.88, 0.42, 1.35), Vector3(-0.88, 0.42, 1.35)]:
		m.wheel(tire, dark, 0.42, 0.32, p)
	m.wheel(tire, dark, 0.4, 0.25, Vector3(0, 1.1, 2.08) + Vector3.ZERO)
	var mesh := m.build()
	_cache[key] = mesh
	return mesh


## Returns {"hull": ArrayMesh, "turret": ArrayMesh, "barrel": ArrayMesh}. Turret pivot at y = 2.05.
static func tank(burnt: bool = false) -> Dictionary:
	var key := "tank%s" % burnt
	if _cache.has(key):
		return _cache[key]
	var paint := "metal_burnt" if burnt else "metal_grey"
	var dark := "metal_burnt" if burnt else "metal_dark"
	var tread := "metal_burnt" if burnt else "tread"
	var h := Multi.new()
	h.box(paint, Vector3(3.0, 1.0, 6.6), Vector3(0, 1.15, 0.1))
	h.box(paint, Vector3(3.0, 0.25, 2.0), Vector3(0, 1.32, -3.35), Vector3(0.52, 0, 0))
	h.box(paint, Vector3(3.0, 0.6, 1.0), Vector3(0, 0.85, -3.4), Vector3(-0.6, 0, 0))
	h.box(paint, Vector3(4.3, 0.1, 6.8), Vector3(0, 1.62, 0.05))
	h.box(dark, Vector3(2.4, 0.08, 1.6), Vector3(0, 1.68, 2.4))
	for i in 6:
		h.box(dark, Vector3(2.2, 0.05, 0.08), Vector3(0, 1.72, 1.8 + i * 0.22))
	for sx in [-1.0, 1.0]:
		h.box(tread, Vector3(0.75, 1.05, 7.0), Vector3(sx * 1.85, 0.62, 0.0))
		h.box(paint, Vector3(0.08, 0.55, 6.4), Vector3(sx * 2.25, 1.15, 0.0))
		for i in 6:
			h.cyl(dark, 0.38, 0.38, 0.3, Vector3(sx * 2.08, 0.48, -2.5 + i * 1.0), Vector3(0, 0, PI / 2.0), 12)
		h.cyl(dark, 0.32, 0.32, 0.3, Vector3(sx * 2.08, 0.75, -3.35), Vector3(0, 0, PI / 2.0), 12)
		h.cyl(dark, 0.32, 0.32, 0.3, Vector3(sx * 2.08, 0.75, 3.35), Vector3(0, 0, PI / 2.0), 12)
	h.box(dark, Vector3(0.3, 0.3, 0.3), Vector3(1.0, 1.7, 3.1))
	h.box(dark, Vector3(0.3, 0.3, 0.3), Vector3(-1.0, 1.7, 3.1))
	var t := Multi.new()
	t.box(paint, Vector3(2.6, 0.85, 2.9), Vector3(0, 0.45, 0.25))
	t.box(paint, Vector3(2.2, 0.7, 0.9), Vector3(0, 0.4, -1.45), Vector3(-0.2, 0, 0))
	t.box(paint, Vector3(2.8, 0.15, 3.2), Vector3(0, 0.05, 0.25))
	t.box(paint, Vector3(2.0, 0.6, 0.9), Vector3(0, 0.45, 2.0))
	t.cyl(paint, 0.42, 0.38, 0.38, Vector3(0.65, 1.05, 0.5))
	t.cyl(dark, 0.36, 0.36, 0.06, Vector3(0.65, 1.27, 0.5))
	t.box(dark, Vector3(1.0, 0.75, 0.45), Vector3(0, 0.5, -1.95))
	t.cyl(dark, 0.03, 0.02, 2.2, Vector3(-0.9, 1.9, 1.3))
	t.cyl(dark, 0.04, 0.04, 0.9, Vector3(0.65, 1.42, 0.0), Vector3(PI / 2.0, 0, 0), 6)
	for sx in [-1.0, 1.0]:
		for i in 3:
			t.cyl(dark, 0.07, 0.07, 0.32, Vector3(sx * 1.25, 0.75, -0.6 + i * 0.25), Vector3(-0.4, 0, 0), 6)
	var b := Multi.new()
	b.cyl(dark, 0.11, 0.1, 4.4, Vector3(0, 0, -2.2), Vector3(PI / 2.0, 0, 0), 10)
	b.cyl(dark, 0.17, 0.17, 0.55, Vector3(0, 0, -2.4), Vector3(PI / 2.0, 0, 0), 10)
	b.cyl(dark, 0.18, 0.18, 0.45, Vector3(0, 0, -4.35), Vector3(PI / 2.0, 0, 0), 10)
	var out := {"hull": h.build(), "turret": t.build(), "barrel": b.build()}
	_cache[key] = out
	return out


static func helicopter() -> ArrayMesh:
	if _cache.has("heli"):
		return _cache["heli"]
	var m := Multi.new()
	var paint := "metal_olive"
	m.k(paint).sphere(Vector3(1.2, 1.05, 2.4), Transform3D(Basis(), Vector3(0, 1.75, -0.6)), Color.WHITE)
	m.box(paint, Vector3(2.0, 1.5, 2.4), Vector3(0, 1.75, 0.6))
	m.k("glass").sphere(Vector3(0.95, 0.75, 1.1), Transform3D(Basis(), Vector3(0, 2.0, -2.1)), Color.WHITE)
	m.cyl(paint, 0.45, 0.18, 5.5, Vector3(0, 2.0, 4.2), Vector3(PI / 2.0, 0, 0), 10)
	m.box(paint, Vector3(0.12, 1.3, 0.9), Vector3(0, 2.6, 6.8))
	m.box(paint, Vector3(1.6, 0.08, 0.5), Vector3(0, 2.1, 6.4))
	m.cyl("metal_dark", 0.15, 0.15, 0.5, Vector3(0, 2.75, 0.0))
	for a in 4:
		var ang := float(a) * PI / 2.0 + 0.3
		var dir := Vector3(cos(ang), 0, sin(ang))
		m.k("metal_dark").box(Vector3(0.35, 0.04, 5.2), Transform3D(Basis(Vector3.UP, ang), Vector3(0, 3.02, 0) + dir * 2.6 * 0.0) * Transform3D(Basis(), Vector3(0, 0, 2.6)), Color.WHITE)
	for sx in [-1.0, 1.0]:
		m.box("metal_dark", Vector3(0.1, 0.1, 3.6), Vector3(sx * 1.1, 0.12, 0.0))
		m.box("metal_dark", Vector3(0.08, 0.9, 0.08), Vector3(sx * 0.95, 0.55, -0.9), Vector3(0, 0, sx * 0.25))
		m.box("metal_dark", Vector3(0.08, 0.9, 0.08), Vector3(sx * 0.95, 0.55, 0.9), Vector3(0, 0, sx * 0.25))
	var mesh := m.build()
	_cache["heli"] = mesh
	return mesh
