extends RefCounted
## Mesh builder for characters and hand-held gear.
## Every vertex carries: bone indices/weights (4 each), the rest-pose position
## and normal in CUSTOM0/CUSTOM1 (so triplanar camo stays glued to the cloth
## while the skeleton moves) and a material id in COLOR.r (soldier.gdshader).
## COLOR.g is a brightness multiplier (0.5 = x1).
## Godot front faces are clockwise; _tri() orients every triangle against the
## averaged vertex normals so callers never have to think about winding.

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var tans := PackedFloat32Array()
var uvs := PackedVector2Array()
var cols := PackedColorArray()
var bones := PackedInt32Array()
var weights := PackedFloat32Array()
var c0 := PackedFloat32Array()
var c1 := PackedFloat32Array()
var idx := PackedInt32Array()

var skinned := true
## Share of the segments that round parts get (phones build crowds at 0.6).
var detail := 1.0
## Parts smaller than this (metres) are left out: used for light stand-in meshes.
var min_part := 0.0
var _bw := PackedInt32Array([0, 0, 0, 0])
var _ww := PackedFloat32Array([1.0, 0.0, 0.0, 0.0])


static func col(id: int, shade: float = 1.0) -> Color:
	return Color(float(id) / 15.0, clampf(shade * 0.5, 0.0, 1.0), 0.0, 1.0)


func _sg(n: int, lo: int) -> int:
	## Segment count at the current detail, kept even so parts stay symmetric.
	if detail >= 0.999:
		return n
	return maxi(lo, 2 * int(round(float(n) * detail * 0.5)))


func _tiny(extent: float) -> bool:
	return extent < min_part


func _rg(n: int, lo: int) -> int:
	if detail >= 0.999:
		return n
	return maxi(lo, int(round(float(n) * detail)))


# ------------------------------------------------------------------ weights
func bone(b: int) -> void:
	_bw = PackedInt32Array([b, 0, 0, 0])
	_ww = PackedFloat32Array([1.0, 0.0, 0.0, 0.0])


func blend(b0: int, b1: int, t: float) -> void:
	_bw = PackedInt32Array([b0, b1, 0, 0])
	_ww = PackedFloat32Array([1.0 - t, t, 0.0, 0.0])


func weights_from(w: Dictionary) -> void:
	## {bone_index: weight, ...} up to 4 entries, normalised.
	var bw := PackedInt32Array([0, 0, 0, 0])
	var ww := PackedFloat32Array([0.0, 0.0, 0.0, 0.0])
	var total := 0.0
	var i := 0
	for k in w:
		if i >= 4:
			break
		bw[i] = int(k)
		ww[i] = float(w[k])
		total += ww[i]
		i += 1
	if total <= 0.0:
		ww[0] = 1.0
		total = 1.0
	for j in 4:
		ww[j] /= total
	_bw = bw
	_ww = ww


# ------------------------------------------------------------------ core
func _add(p: Vector3, n: Vector3, c: Color) -> int:
	var i := verts.size()
	verts.append(p)
	norms.append(n)
	cols.append(c)
	var an := n.abs()
	var t: Vector3
	if an.y >= an.x and an.y >= an.z:
		uvs.append(Vector2(p.x, p.z))
		t = Vector3(1, 0, 0)
	elif an.x >= an.z:
		uvs.append(Vector2(p.z, p.y))
		t = Vector3(0, 0, 1)
	else:
		uvs.append(Vector2(p.x, p.y))
		t = Vector3(1, 0, 0)
	t = t - n * n.dot(t)
	if t.length_squared() < 0.000001:
		t = Vector3(0, 1, 0) - n * n.y
	t = t.normalized()
	tans.append(t.x)
	tans.append(t.y)
	tans.append(t.z)
	tans.append(1.0)
	for j in 4:
		bones.append(_bw[j])
		weights.append(_ww[j])
	c0.append(p.x)
	c0.append(p.y)
	c0.append(p.z)
	c0.append(0.0)
	c1.append(n.x)
	c1.append(n.y)
	c1.append(n.z)
	c1.append(0.0)
	return i


func _tri(a: int, b: int, c: int) -> void:
	var pa := verts[a]
	var fn := (verts[c] - pa).cross(verts[b] - pa)
	if fn.dot(norms[a] + norms[b] + norms[c]) >= 0.0:
		idx.append(a)
		idx.append(b)
		idx.append(c)
	else:
		idx.append(a)
		idx.append(c)
		idx.append(b)


func _quad(a: int, b: int, c: int, d: int) -> void:
	_tri(a, b, c)
	_tri(a, c, d)


# ------------------------------------------------------------------ primitives
func box(size: Vector3, xf: Transform3D, c: Color) -> void:
	## Sharp-edged box (flat shaded).
	if _tiny(maxf(size.x, maxf(size.y, size.z))):
		return
	var h := size * 0.5
	var nb := xf.basis.inverse().transposed()
	var faces := [
		[Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(0, 1, 0)],
		[Vector3(0, 0, 1), Vector3(1, 0, 0), Vector3(0, 1, 0)],
		[Vector3(-1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
		[Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(0, 1, 0)],
		[Vector3(0, 1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
		[Vector3(0, -1, 0), Vector3(1, 0, 0), Vector3(0, 0, 1)],
	]
	for f in faces:
		var fn: Vector3 = f[0]
		var u: Vector3 = f[1]
		var v: Vector3 = f[2]
		var ctr := fn * h
		var hu := u * h
		var hv := v * h
		var n := (nb * fn).normalized()
		var i0 := _add(xf * (ctr - hu - hv), n, c)
		var i1 := _add(xf * (ctr + hu - hv), n, c)
		var i2 := _add(xf * (ctr + hu + hv), n, c)
		var i3 := _add(xf * (ctr - hu + hv), n, c)
		_quad(i0, i1, i2, i3)


static func _spow(v: float, e: float) -> float:
	return signf(v) * pow(absf(v), e)


func sbox(size: Vector3, xf: Transform3D, c: Color, roundness: float = 6.0, segs: int = 10, rings: int = 6) -> void:
	## Superellipsoid "soft box": |x/a|^n + |y/b|^n + |z/c|^n = 1.
	## roundness 2 = ellipsoid, 4..8 = rounded box.
	if _tiny(maxf(size.x, maxf(size.y, size.z))):
		return
	segs = _sg(segs, 4)
	rings = _rg(rings, 3)
	var r := size * 0.5
	var e := 2.0 / roundness
	var nb := xf.basis.inverse().transposed()
	var base := verts.size()
	for i in rings + 1:
		var phi := -PI * 0.5 + PI * float(i) / float(rings)
		var cp := cos(phi)
		var sp := sin(phi)
		for j in segs + 1:
			var th := -PI + TAU * float(j) / float(segs)
			var p := Vector3(r.x * _spow(cp, e) * _spow(cos(th), e), r.y * _spow(sp, e), r.z * _spow(cp, e) * _spow(sin(th), e))
			var q := Vector3(p.x / r.x, p.y / r.y, p.z / r.z)
			var n := Vector3(_spow(q.x, roundness - 1.0) / r.x, _spow(q.y, roundness - 1.0) / r.y, _spow(q.z, roundness - 1.0) / r.z)
			if n.length_squared() < 1e-12:
				n = Vector3(0, signf(sp) if sp != 0.0 else 1.0, 0)
			_add(xf * p, (nb * n).normalized(), c)
	var row := segs + 1
	for i in rings:
		for j in segs:
			var a := base + i * row + j
			_quad(a, a + 1, a + row + 1, a + row)


func ellipsoid(radii: Vector3, xf: Transform3D, c: Color, segs: int = 12, rings: int = 8) -> void:
	sbox(radii * 2.0, xf, c, 2.0, segs, rings)


func dome(radii: Vector3, xf: Transform3D, c: Color, segs: int = 16, rings: int = 6, bottom: float = 0.0, flare: float = 0.0) -> void:
	## Upper half ellipsoid (helmets, caps). `bottom` extends a vertical skirt
	## below the equator (metres), `flare` widens that skirt.
	if _tiny(2.0 * maxf(radii.x, maxf(radii.y, radii.z))):
		return
	segs = _sg(segs, 6)
	rings = _rg(rings, 2)
	var nb := xf.basis.inverse().transposed()
	var base := verts.size()
	var row := segs + 1
	var nr := rings + 1
	for i in rings + 1:
		var phi := PI * 0.5 * float(i) / float(rings)
		for j in segs + 1:
			var th := TAU * float(j) / float(segs)
			var p := Vector3(radii.x * cos(phi) * cos(th), radii.y * sin(phi), radii.z * cos(phi) * sin(th))
			var n := Vector3(p.x / (radii.x * radii.x), p.y / (radii.y * radii.y), p.z / (radii.z * radii.z))
			_add(xf * p, (nb * n).normalized(), c)
	for i in rings:
		for j in segs:
			var a := base + i * row + j
			_quad(a, a + 1, a + row + 1, a + row)
	if bottom > 0.0:
		var b2 := verts.size()
		for j in segs + 1:
			var th := TAU * float(j) / float(segs)
			var n := Vector3(cos(th) / radii.x, 0.0, sin(th) / radii.z)
			var nn := (nb * n).normalized()
			_add(xf * Vector3(radii.x * cos(th), 0.0, radii.z * sin(th)), nn, c)
			_add(xf * Vector3((radii.x + flare) * cos(th), -bottom, (radii.z + flare) * sin(th)), nn, c)
		for j in segs:
			var a := b2 + j * 2
			_quad(a, a + 2, a + 3, a + 1)
		# inner side so the rim has thickness when seen from below
		var b3 := verts.size()
		for j in segs + 1:
			var th := TAU * float(j) / float(segs)
			var nn := (nb * Vector3(-cos(th) / radii.x, 0.0, -sin(th) / radii.z)).normalized()
			_add(xf * Vector3((radii.x - 0.006) * cos(th), 0.0, (radii.z - 0.006) * sin(th)), nn, c)
			_add(xf * Vector3((radii.x + flare - 0.006) * cos(th), -bottom, (radii.z + flare - 0.006) * sin(th)), nn, c)
		for j in segs:
			var a := b3 + j * 2
			_quad(a, a + 2, a + 3, a + 1)
		var b4 := verts.size()
		var dn := (nb * Vector3.DOWN).normalized()
		for j in segs + 1:
			var th := TAU * float(j) / float(segs)
			_add(xf * Vector3((radii.x + flare) * cos(th), -bottom, (radii.z + flare) * sin(th)), dn, c)
			_add(xf * Vector3((radii.x + flare - 0.006) * cos(th), -bottom, (radii.z + flare - 0.006) * sin(th)), dn, c)
		for j in segs:
			var a := b4 + j * 2
			_quad(a, a + 2, a + 3, a + 1)
	if nr == 0:
		pass


func cyl(r0: float, r1: float, h: float, xf: Transform3D, c: Color, segs: int = 10, caps: bool = true) -> void:
	## Cylinder / cone along local Y, centred on the origin.
	if _tiny(maxf(2.0 * maxf(r0, r1), h)):
		return
	segs = _sg(segs, 4)
	var nb := xf.basis.inverse().transposed()
	var hy := h * 0.5
	var slope := (r0 - r1) / maxf(h, 0.0001)
	var base := verts.size()
	for j in segs + 1:
		var th := TAU * float(j) / float(segs)
		var n := (nb * Vector3(cos(th), slope, sin(th))).normalized()
		_add(xf * Vector3(cos(th) * r0, -hy, sin(th) * r0), n, c)
		_add(xf * Vector3(cos(th) * r1, hy, sin(th) * r1), n, c)
	for j in segs:
		var a := base + j * 2
		_quad(a, a + 2, a + 3, a + 1)
	if caps:
		for side in [-1.0, 1.0]:
			var r := r0 if side < 0.0 else r1
			if r < 0.0005:
				continue
			var n := (nb * Vector3(0, side, 0)).normalized()
			var ci := _add(xf * Vector3(0, hy * side, 0), n, c)
			var b2 := verts.size()
			for j in segs + 1:
				var th := TAU * float(j) / float(segs)
				_add(xf * Vector3(cos(th) * r, hy * side, sin(th) * r), n, c)
			for j in segs:
				_tri(ci, b2 + j, b2 + j + 1)


func cyl_between(a: Vector3, b: Vector3, r: float, c: Color, segs: int = 8, caps: bool = true, r_end: float = -1.0) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.0001:
		return
	var y := d / l
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y).normalized()
	cyl(r, r if r_end < 0.0 else r_end, l, Transform3D(Basis(x, y, z), (a + b) * 0.5), c, segs, caps)


func tube(rings: Array, c: Color, segs: int = 12, shape: float = 2.0, cap_bottom: bool = true, cap_top: bool = true) -> void:
	## Lofted horizontal rings (rest pose limbs/torso are vertical).
	## ring = [y, Vector2 centre(x,z), Vector2 radius(x,z), {bone: weight}]
	## shape: superellipse exponent (2 = ellipse, 3..4 = boxier).
	segs = _sg(segs, 6)
	var e := 2.0 / shape
	var nr := rings.size()
	var base := verts.size()
	var row := segs + 1
	for i in nr:
		var rg: Array = rings[i]
		var y: float = rg[0]
		var ctr: Vector2 = rg[1]
		var rad: Vector2 = rg[2]
		weights_from(rg[3])
		var ip := maxi(i - 1, 0)
		var inx := mini(i + 1, nr - 1)
		var ra: Vector2 = (rings[ip] as Array)[2]
		var rb: Vector2 = (rings[inx] as Array)[2]
		var dy: float = float((rings[inx] as Array)[0]) - float((rings[ip] as Array)[0])
		var drx := (rb.x - ra.x) / dy if absf(dy) > 0.0001 else 0.0
		var drz := (rb.y - ra.y) / dy if absf(dy) > 0.0001 else 0.0
		for j in segs + 1:
			var th := TAU * float(j) / float(segs)
			var ct := cos(th)
			var st := sin(th)
			var px := rad.x * _spow(ct, e)
			var pz := rad.y * _spow(st, e)
			var qx := px / rad.x
			var qz := pz / rad.y
			var n2 := Vector2(_spow(qx, shape - 1.0) / rad.x, _spow(qz, shape - 1.0) / rad.y).normalized()
			var dr := absf(n2.x) * drx + absf(n2.y) * drz
			var n := Vector3(n2.x, -dr, n2.y).normalized()
			_add(Vector3(ctr.x + px, y, ctr.y + pz), n, c)
	for i in nr - 1:
		for j in segs:
			var a := base + i * row + j
			_quad(a, a + 1, a + row + 1, a + row)
	for which in [0, 1]:
		if (which == 0 and not cap_bottom) or (which == 1 and not cap_top):
			continue
		var ri := 0 if which == 0 else nr - 1
		var rg: Array = rings[ri]
		weights_from(rg[3])
		var y: float = rg[0]
		var ctr: Vector2 = rg[1]
		var rad: Vector2 = rg[2]
		var up := Vector3.DOWN if which == 0 else Vector3.UP
		var dome_h := minf(rad.x, rad.y) * 0.35 * up.y
		var ci := _add(Vector3(ctr.x, y + dome_h, ctr.y), up, c)
		var b2 := verts.size()
		for j in segs + 1:
			var th := TAU * float(j) / float(segs)
			var px := rad.x * _spow(cos(th), e)
			var pz := rad.y * _spow(sin(th), e)
			var n := (Vector3(px / rad.x, 0.0, pz / rad.y) * 0.6 + up).normalized()
			_add(Vector3(ctr.x + px, y, ctr.y + pz), n, c)
		for j in segs:
			_tri(ci, b2 + j, b2 + j + 1)


func strap(points: Array, width: float, thick: float, c: Color, up_hint: Vector3 = Vector3.FORWARD) -> void:
	## Flat band through a list of points (webbing, straps, belts).
	for i in points.size() - 1:
		var a: Vector3 = points[i]
		var b: Vector3 = points[i + 1]
		var d := b - a
		var l := d.length()
		if l < 0.0001:
			continue
		var y := d / l
		var x := up_hint.cross(y).normalized()
		if x.length_squared() < 0.001:
			x = Vector3.RIGHT
		var z := x.cross(y).normalized()
		box(Vector3(width, l, thick), Transform3D(Basis(x, y, z), (a + b) * 0.5), c)


func xform_from(start: int, xf: Transform3D) -> void:
	## Transform every vertex added since `start` (positions, normals, tangents
	## and the rest-pose copies in CUSTOM0/1).
	var nb := xf.basis.inverse().transposed()
	for i in range(start, verts.size()):
		var p := xf * verts[i]
		var n := (nb * norms[i]).normalized()
		verts[i] = p
		norms[i] = n
		var t := (xf.basis * Vector3(tans[i * 4], tans[i * 4 + 1], tans[i * 4 + 2])).normalized()
		tans[i * 4] = t.x
		tans[i * 4 + 1] = t.y
		tans[i * 4 + 2] = t.z
		c0[i * 4] = p.x
		c0[i * 4 + 1] = p.y
		c0[i * 4 + 2] = p.z
		c1[i * 4] = n.x
		c1[i * 4 + 1] = n.y
		c1[i * 4 + 2] = n.z


# ------------------------------------------------------------------ output
func commit(material: Material = null) -> ArrayMesh:
	return _commit({}, material)


func commit_lod(lo, lod_size: float, material: Material = null) -> ArrayMesh:
	## This mesh plus a lighter stand-in `lo` (another SkinKit) in one surface.
	## The renderer draws the stand-in once the model is small on screen; how
	## small depends on the quality preset's mesh LOD threshold, and zooming
	## in (scope) brings the full mesh back.
	var base := verts.size()
	var lo_idx := PackedInt32Array()
	lo_idx.resize(lo.idx.size())
	for i in lo.idx.size():
		lo_idx[i] = lo.idx[i] + base
	verts.append_array(lo.verts)
	norms.append_array(lo.norms)
	tans.append_array(lo.tans)
	uvs.append_array(lo.uvs)
	cols.append_array(lo.cols)
	c0.append_array(lo.c0)
	c1.append_array(lo.c1)
	bones.append_array(lo.bones)
	weights.append_array(lo.weights)
	return _commit({lod_size: lo_idx}, material)


func _commit(lods: Dictionary, material: Material) -> ArrayMesh:
	var arr: Array = []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TANGENT] = tans
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_CUSTOM0] = c0
	arr[Mesh.ARRAY_CUSTOM1] = c1
	if skinned:
		arr[Mesh.ARRAY_BONES] = bones
		arr[Mesh.ARRAY_WEIGHTS] = weights
	arr[Mesh.ARRAY_INDEX] = idx
	var flags := (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM0_SHIFT) | (Mesh.ARRAY_CUSTOM_RGBA_FLOAT << Mesh.ARRAY_FORMAT_CUSTOM1_SHIFT)
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], lods, flags)
	if material:
		m.surface_set_material(0, material)
	return m
