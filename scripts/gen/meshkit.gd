extends RefCounted
## Small procedural mesh builder. Accumulates primitives (with per-vertex
## colours used as material IDs / tints) into one ArrayMesh surface.
## Godot uses clockwise winding for front faces; every helper here emits
## triangles in that order.

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var uvs := PackedVector2Array()
var cols := PackedColorArray()
var idx := PackedInt32Array()

static var _prim_cache: Dictionary = {}


static func _prim_arrays(key: String) -> Array:
	if _prim_cache.has(key):
		return _prim_cache[key]
	var arr: Array = []
	match key:
		"sphere":
			var s := SphereMesh.new()
			s.radius = 0.5
			s.height = 1.0
			s.radial_segments = 16
			s.rings = 8
			arr = s.get_mesh_arrays()
		"sphere_lo":
			var s2 := SphereMesh.new()
			s2.radius = 0.5
			s2.height = 1.0
			s2.radial_segments = 10
			s2.rings = 5
			arr = s2.get_mesh_arrays()
		"hemi":
			var h := SphereMesh.new()
			h.radius = 0.5
			h.height = 0.5
			h.is_hemisphere = true
			h.radial_segments = 16
			h.rings = 5
			arr = h.get_mesh_arrays()
		"capsule":
			var c := CapsuleMesh.new()
			c.radius = 0.5
			c.height = 2.0
			c.radial_segments = 12
			c.rings = 4
			arr = c.get_mesh_arrays()
	_prim_cache[key] = arr
	return arr


func add_arrays(arr: Array, xf: Transform3D, color: Color) -> void:
	var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var n: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var uv: PackedVector2Array = arr[Mesh.ARRAY_TEX_UV]
	var ind: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var base := verts.size()
	var nb := xf.basis.inverse().transposed()
	var has_uv := uv.size() == v.size()
	for i in v.size():
		verts.append(xf * v[i])
		norms.append((nb * n[i]).normalized())
		cols.append(color)
		uvs.append(uv[i] if has_uv else Vector2.ZERO)
	for i in ind.size():
		idx.append(base + ind[i])


func add_mesh(m: Mesh, xf: Transform3D, color: Color) -> void:
	for s in m.get_surface_count():
		add_arrays(m.surface_get_arrays(s), xf, color)


# ------------------------------------------------------------------ primitives
func sphere(radius: Vector3, xf: Transform3D, color: Color, lo: bool = false) -> void:
	add_arrays(_prim_arrays("sphere_lo" if lo else "sphere"), xf * Transform3D(Basis.from_scale(radius * 2.0), Vector3.ZERO), color)


func hemisphere(radius: Vector3, xf: Transform3D, color: Color) -> void:
	add_arrays(_prim_arrays("hemi"), xf * Transform3D(Basis.from_scale(radius * 2.0), Vector3.ZERO), color)


func capsule(radius: float, height: float, xf: Transform3D, color: Color) -> void:
	## Capsule along local Y, total height `height` (including caps).
	var r := radius
	var hs := height / 2.0
	add_arrays(_prim_arrays("capsule"), xf * Transform3D(Basis.from_scale(Vector3(r * 2.0, hs, r * 2.0)), Vector3.ZERO), color)


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, uv_scale: float = 1.0) -> void:
	## Quad a-b-c-d given clockwise as seen from the front.
	var n := (c - a).cross(b - a).normalized()
	var base := verts.size()
	verts.append_array(PackedVector3Array([a, b, c, d]))
	for i in 4:
		norms.append(n)
		cols.append(color)
	var w := (b - a).length() * uv_scale
	var h := (d - a).length() * uv_scale
	uvs.append_array(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, h), Vector2(0, h)]))
	idx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))


func tri(a: Vector3, b: Vector3, c: Vector3, color: Color, face_dir: Vector3 = Vector3.ZERO) -> void:
	var n := (c - a).cross(b - a)
	if face_dir != Vector3.ZERO and n.dot(face_dir) < 0.0:
		var t := b
		b = c
		c = t
		n = -n
	n = n.normalized()
	var base := verts.size()
	verts.append_array(PackedVector3Array([a, b, c]))
	for i in 3:
		norms.append(n)
		cols.append(color)
	uvs.append_array(PackedVector2Array([Vector2(a.x, a.z), Vector2(b.x, b.z), Vector2(c.x, c.z)]))
	idx.append_array(PackedInt32Array([base, base + 1, base + 2]))


func box(size: Vector3, xf: Transform3D, color: Color) -> void:
	var h := size / 2.0
	var p := [
		Vector3(-h.x, -h.y, -h.z), Vector3(h.x, -h.y, -h.z), Vector3(h.x, h.y, -h.z), Vector3(-h.x, h.y, -h.z),
		Vector3(-h.x, -h.y, h.z), Vector3(h.x, -h.y, h.z), Vector3(h.x, h.y, h.z), Vector3(-h.x, h.y, h.z),
	]
	var faces := [
		[3, 2, 1, 0, Vector3(0, 0, -1)],
		[6, 7, 4, 5, Vector3(0, 0, 1)],
		[7, 3, 0, 4, Vector3(-1, 0, 0)],
		[2, 6, 5, 1, Vector3(1, 0, 0)],
		[7, 6, 2, 3, Vector3(0, 1, 0)],
		[0, 1, 5, 4, Vector3(0, -1, 0)],
	]
	var nb := xf.basis.inverse().transposed()
	for f in faces:
		var base := verts.size()
		var a: Vector3 = xf * (p[f[0]] as Vector3)
		var b: Vector3 = xf * (p[f[1]] as Vector3)
		var c: Vector3 = xf * (p[f[2]] as Vector3)
		var d: Vector3 = xf * (p[f[3]] as Vector3)
		var n: Vector3 = (nb * (f[4] as Vector3)).normalized()
		verts.append_array(PackedVector3Array([a, b, c, d]))
		for i in 4:
			norms.append(n)
			cols.append(color)
		var w := (b - a).length()
		var hh := (d - a).length()
		uvs.append_array(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, hh), Vector2(0, hh)]))
		# a,b,c,d are wound so that (c-a)x(b-a) points along the outward normal -> clockwise front
		var fn := (c - a).cross(b - a)
		if fn.dot(n) >= 0.0:
			idx.append_array(PackedInt32Array([base, base + 1, base + 2, base, base + 2, base + 3]))
		else:
			idx.append_array(PackedInt32Array([base, base + 2, base + 1, base, base + 3, base + 2]))


func cylinder(r_bottom: float, r_top: float, height: float, xf: Transform3D, color: Color, segs: int = 12,
		caps: bool = true, smooth: bool = true) -> void:
	## Cylinder/cone along local Y, centred on the origin.
	var hy := height / 2.0
	var nb := xf.basis.inverse().transposed()
	var slope := (r_bottom - r_top) / maxf(height, 0.0001)
	var base := verts.size()
	for i in segs + 1:
		var a := TAU * float(i) / float(segs)
		var cx := cos(a)
		var sz := sin(a)
		var nrm := Vector3(cx, slope, sz).normalized()
		verts.append(xf * Vector3(cx * r_bottom, -hy, sz * r_bottom))
		verts.append(xf * Vector3(cx * r_top, hy, sz * r_top))
		var wn := (nb * nrm).normalized()
		norms.append(wn)
		norms.append(wn)
		cols.append(color)
		cols.append(color)
		var u := float(i) / float(segs) * TAU * maxf(r_bottom, r_top)
		uvs.append(Vector2(u, 0))
		uvs.append(Vector2(u, height))
	for i in segs:
		var b0 := base + i * 2
		var b1 := b0 + 2
		# outward facing, clockwise from outside
		_tri_outward(b0, b0 + 1, b1, xf * Vector3.ZERO)
		_tri_outward(b1, b0 + 1, b1 + 1, xf * Vector3.ZERO)
	if not smooth:
		pass
	if caps:
		if r_top > 0.001:
			_disc(r_top, hy, true, xf, color, segs)
		if r_bottom > 0.001:
			_disc(r_bottom, -hy, false, xf, color, segs)


func _tri_outward(i0: int, i1: int, i2: int, center: Vector3) -> void:
	var a := verts[i0]
	var b := verts[i1]
	var c := verts[i2]
	var n := (c - a).cross(b - a)
	var outward := ((a + b + c) / 3.0) - center
	# remove axial component roughly using vertex normal
	var vn := norms[i0]
	if n.dot(vn) >= 0.0:
		idx.append_array(PackedInt32Array([i0, i1, i2]))
	else:
		idx.append_array(PackedInt32Array([i0, i2, i1]))
	if outward == Vector3.ZERO:
		pass


func _disc(r: float, y: float, up: bool, xf: Transform3D, color: Color, segs: int) -> void:
	var nb := xf.basis.inverse().transposed()
	var n := (nb * (Vector3.UP if up else Vector3.DOWN)).normalized()
	var center := verts.size()
	verts.append(xf * Vector3(0, y, 0))
	norms.append(n)
	cols.append(color)
	uvs.append(Vector2(0, 0))
	for i in segs + 1:
		var a := TAU * float(i) / float(segs)
		verts.append(xf * Vector3(cos(a) * r, y, sin(a) * r))
		norms.append(n)
		cols.append(color)
		uvs.append(Vector2(cos(a) * r, sin(a) * r))
	for i in segs:
		var i0 := center
		var i1 := center + 1 + i
		var i2 := center + 2 + i
		var a3 := verts[i0]
		var b3 := verts[i1]
		var c3 := verts[i2]
		if (c3 - a3).cross(b3 - a3).dot(n) >= 0.0:
			idx.append_array(PackedInt32Array([i0, i1, i2]))
		else:
			idx.append_array(PackedInt32Array([i0, i2, i1]))


func prism_roof(w: float, d: float, h: float, xf: Transform3D, color: Color, overhang: float = 0.3) -> void:
	## Gable roof: ridge along local X, base at y=0.
	var hw := w / 2.0 + overhang
	var hd := d / 2.0 + overhang
	var r0 := xf * Vector3(-hw, h, 0)
	var r1 := xf * Vector3(hw, h, 0)
	var f0 := xf * Vector3(-hw, 0, -hd)
	var f1 := xf * Vector3(hw, 0, -hd)
	var b0 := xf * Vector3(-hw, 0, hd)
	var b1 := xf * Vector3(hw, 0, hd)
	var up := xf.basis * Vector3.UP
	var fwd := xf.basis * Vector3.FORWARD
	_quad_facing(f0, f1, r1, r0, color, (fwd + up).normalized())
	_quad_facing(b1, b0, r0, r1, color, (-fwd + up).normalized())
	# gable triangles
	tri(xf * Vector3(-w / 2.0, 0, -d / 2.0), xf * Vector3(-w / 2.0, 0, d / 2.0), xf * Vector3(-w / 2.0, h * (d / 2.0) / hd, 0), color, xf.basis * Vector3.LEFT)
	tri(xf * Vector3(w / 2.0, 0, -d / 2.0), xf * Vector3(w / 2.0, 0, d / 2.0), xf * Vector3(w / 2.0, h * (d / 2.0) / hd, 0), color, xf.basis * Vector3.RIGHT)


func _quad_facing(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color, facing: Vector3) -> void:
	var n := (c - a).cross(b - a)
	if n.dot(facing) < 0.0:
		quad(b, a, d, c, color)
	else:
		quad(a, b, c, d, color)


func double_quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, color: Color) -> void:
	quad(a, b, c, d, color)
	quad(b, a, d, c, color)


# ------------------------------------------------------------------ output
func is_empty() -> bool:
	return verts.is_empty()


func commit(mesh: ArrayMesh = null, material: Material = null) -> ArrayMesh:
	if mesh == null:
		mesh = ArrayMesh.new()
	if verts.is_empty():
		return mesh
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	if material:
		mesh.surface_set_material(mesh.get_surface_count() - 1, material)
	return mesh


func clear() -> void:
	verts = PackedVector3Array()
	norms = PackedVector3Array()
	uvs = PackedVector2Array()
	cols = PackedColorArray()
	idx = PackedInt32Array()
