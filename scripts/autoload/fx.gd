extends Node
## Visual effects (autoload "FX"): muzzle flashes, tracers, impacts, decals,
## explosions (with area damage), fire, smoke and floating damage numbers.

signal shake_requested(strength: float)

const T := "res://assets/textures/"
const MAX_DECALS := 70
const MAX_DECALS_LITE := 32

var root: Node3D = null
var _tex: Dictionary = {}
var _mats: Dictionary = {}
var _quad: QuadMesh
var _debris_mesh: BoxMesh
var _tracer_mesh: BoxMesh
var _decals: Array[Decal] = []
var _decal_i := 0
var _pm_cache: Dictionary = {}
var _quads: Dictionary = {}
var _flash_mat: StandardMaterial3D
var _flash_lights := 0


func _ready() -> void:
	for n in ["smoke", "fire", "flash", "spark", "bullet_hole", "scorch", "blood"]:
		_tex[n] = load(T + n + ".png")
	_quad = QuadMesh.new()
	_quad.size = Vector2(1, 1)
	_debris_mesh = BoxMesh.new()
	_debris_mesh.size = Vector3(0.12, 0.08, 0.1)
	var dm := StandardMaterial3D.new()
	dm.albedo_color = Color(0.18, 0.16, 0.14)
	dm.roughness = 1.0
	_debris_mesh.material = dm
	_tracer_mesh = BoxMesh.new()
	_tracer_mesh.size = Vector3(0.022, 0.022, 4.0)
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.albedo_color = Color(1.0, 0.85, 0.45)
	tm.emission_enabled = true
	tm.emission = Color(1.0, 0.75, 0.35)
	tm.emission_energy_multiplier = 6.0
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.albedo_color.a = 0.85
	_tracer_mesh.material = tm


func _root() -> Node:
	if is_instance_valid(root):
		return root
	return get_tree().current_scene


# ------------------------------------------------------------------ materials
func sprite_mat(tex_name: String, additive: bool, soft: float = 0.8) -> StandardMaterial3D:
	var key := tex_name + ("+" if additive else "") + str(soft)
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	if additive:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_texture = _tex[tex_name]
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	if soft > 0.0 and not GS.lite_gfx:
		m.proximity_fade_enabled = true
		m.proximity_fade_distance = soft
	_mats[key] = m
	return m


func smoke_lit_mat() -> StandardMaterial3D:
	## Sun-lit smoke for big plumes (unshaded smoke reads as flat dark blobs at range).
	if _mats.has("smoke_lit"):
		return _mats["smoke_lit"]
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = _tex["smoke"]
	m.vertex_color_use_as_albedo = true
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true
	m.roughness = 1.0
	m.specular_mode = BaseMaterial3D.SPECULAR_DISABLED
	m.backlight_enabled = true
	m.backlight = Color(0.35, 0.33, 0.3)
	if not GS.lite_gfx:
		m.proximity_fade_enabled = true
		m.proximity_fade_distance = 2.0
	_mats["smoke_lit"] = m
	return m


func _quad_with(mat: Material, size: float = 1.0) -> QuadMesh:
	var key := "%d:%.3f" % [mat.get_instance_id(), size]
	if _quads.has(key):
		return _quads[key]
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	q.material = mat
	_quads[key] = q
	return q


func _cam_dist(pos: Vector3) -> float:
	var cam := get_viewport().get_camera_3d()
	return cam.global_position.distance_to(pos) if cam else 0.0


func _too_far(pos: Vector3) -> bool:
	## Phones skip small effects that would only be a few pixels on screen.
	return GS.lite_gfx and _cam_dist(pos) > 70.0


func _gradient(stops: Array) -> GradientTexture1D:
	var g := Gradient.new()
	var offs := PackedFloat32Array()
	var cols := PackedColorArray()
	for s in stops:
		offs.append(float(s[0]))
		cols.append(s[1])
	g.offsets = offs
	g.colors = cols
	var gt := GradientTexture1D.new()
	gt.gradient = g
	return gt


func _curve(points: Array) -> CurveTexture:
	var c := Curve.new()
	for p in points:
		c.add_point(Vector2(float(p[0]), float(p[1])))
	var ct := CurveTexture.new()
	ct.curve = c
	return ct


func _particles(parent: Node, pos: Vector3, amount: int, lifetime: float, pm: ParticleProcessMaterial,
		mesh: Mesh, explosive: float = 1.0, one_shot: bool = true) -> GPUParticles3D:
	var p := GPUParticles3D.new()
	p.amount = amount
	p.lifetime = lifetime
	p.one_shot = one_shot
	p.explosiveness = explosive
	p.process_material = pm
	p.draw_pass_1 = mesh
	p.local_coords = false
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	p.visibility_aabb = AABB(Vector3(-30, -10, -30), Vector3(60, 60, 60))
	parent.add_child(p)
	if p.is_inside_tree():
		p.global_position = pos
	else:
		p.position = pos
	p.emitting = true
	if one_shot:
		get_tree().create_timer(lifetime + 0.6, false).timeout.connect(p.queue_free)
	return p


func _pm(key: String) -> ParticleProcessMaterial:
	if _pm_cache.has(key):
		return _pm_cache[key]
	var pm := ParticleProcessMaterial.new()
	match key:
		"dust":
			pm.direction = Vector3(0, 1, 0)
			pm.spread = 35.0
			pm.initial_velocity_min = 1.0
			pm.initial_velocity_max = 3.0
			pm.gravity = Vector3(0, -2.0, 0)
			pm.damping_min = 2.0
			pm.damping_max = 3.0
			pm.scale_min = 0.25
			pm.scale_max = 0.5
			pm.scale_curve = _curve([[0.0, 0.4], [1.0, 1.0]])
			pm.angle_min = -180.0
			pm.angle_max = 180.0
			pm.color_ramp = _gradient([[0.0, Color(0.55, 0.48, 0.38, 0.7)], [1.0, Color(0.55, 0.48, 0.38, 0.0)]])
		"sparks":
			pm.direction = Vector3(0, 1, 0)
			pm.spread = 50.0
			pm.initial_velocity_min = 4.0
			pm.initial_velocity_max = 9.0
			pm.gravity = Vector3(0, -12.0, 0)
			pm.scale_min = 0.04
			pm.scale_max = 0.09
			pm.color_ramp = _gradient([[0.0, Color(1.0, 0.9, 0.6, 1.0)], [1.0, Color(1.0, 0.4, 0.1, 0.0)]])
		"blood":
			pm.direction = Vector3(0, 1, 0)
			pm.spread = 40.0
			pm.initial_velocity_min = 1.0
			pm.initial_velocity_max = 2.5
			pm.gravity = Vector3(0, -6.0, 0)
			pm.scale_min = 0.15
			pm.scale_max = 0.3
			pm.scale_curve = _curve([[0.0, 0.5], [1.0, 1.0]])
			pm.color_ramp = _gradient([[0.0, Color(0.45, 0.02, 0.02, 0.9)], [1.0, Color(0.3, 0.0, 0.0, 0.0)]])
		"fireball":
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			pm.emission_sphere_radius = 0.6
			pm.direction = Vector3(0, 1, 0)
			pm.spread = 180.0
			pm.initial_velocity_min = 2.0
			pm.initial_velocity_max = 7.0
			pm.gravity = Vector3(0, 2.5, 0)
			pm.damping_min = 4.0
			pm.damping_max = 6.0
			pm.scale_min = 1.6
			pm.scale_max = 3.0
			pm.scale_curve = _curve([[0.0, 0.5], [0.3, 1.0], [1.0, 1.3]])
			pm.angle_min = -180.0
			pm.angle_max = 180.0
			pm.angular_velocity_min = -60.0
			pm.angular_velocity_max = 60.0
			pm.color_ramp = _gradient([
				[0.0, Color(1.0, 0.95, 0.8, 1.0)], [0.15, Color(1.0, 0.65, 0.2, 1.0)],
				[0.45, Color(0.85, 0.25, 0.05, 0.8)], [1.0, Color(0.15, 0.05, 0.02, 0.0)]])
		"smoke":
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			pm.emission_sphere_radius = 1.2
			pm.direction = Vector3(0, 1, 0)
			pm.spread = 60.0
			pm.initial_velocity_min = 1.0
			pm.initial_velocity_max = 4.0
			pm.gravity = Vector3(0, 1.2, 0)
			pm.damping_min = 1.0
			pm.damping_max = 2.0
			pm.scale_min = 2.5
			pm.scale_max = 4.5
			pm.scale_curve = _curve([[0.0, 0.4], [1.0, 1.6]])
			pm.angle_min = -180.0
			pm.angle_max = 180.0
			pm.angular_velocity_min = -15.0
			pm.angular_velocity_max = 15.0
			pm.color_ramp = _gradient([
				[0.0, Color(0.18, 0.16, 0.14, 0.0)], [0.08, Color(0.2, 0.17, 0.15, 0.85)],
				[0.6, Color(0.32, 0.3, 0.28, 0.5)], [1.0, Color(0.4, 0.38, 0.36, 0.0)]])
		"debris":
			pm.direction = Vector3(0, 1, 0)
			pm.spread = 55.0
			pm.initial_velocity_min = 7.0
			pm.initial_velocity_max = 15.0
			pm.gravity = Vector3(0, -14.0, 0)
			pm.angle_min = -180.0
			pm.angle_max = 180.0
			pm.angular_velocity_min = -400.0
			pm.angular_velocity_max = 400.0
			pm.scale_min = 0.6
			pm.scale_max = 2.0
		"bigsparks":
			pm.direction = Vector3(0, 1, 0)
			pm.spread = 80.0
			pm.initial_velocity_min = 8.0
			pm.initial_velocity_max = 22.0
			pm.gravity = Vector3(0, -9.8, 0)
			pm.scale_min = 0.08
			pm.scale_max = 0.2
			pm.color_ramp = _gradient([[0.0, Color(1.0, 0.9, 0.6, 1.0)], [1.0, Color(1.0, 0.3, 0.05, 0.0)]])
		"ring":
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
			pm.emission_ring_axis = Vector3(0, 1, 0)
			pm.emission_ring_radius = 1.0
			pm.emission_ring_inner_radius = 0.6
			pm.emission_ring_height = 0.2
			pm.direction = Vector3(1, 0, 0)
			pm.spread = 180.0
			pm.flatness = 0.9
			pm.initial_velocity_min = 8.0
			pm.initial_velocity_max = 12.0
			pm.damping_min = 6.0
			pm.damping_max = 8.0
			pm.scale_min = 1.5
			pm.scale_max = 2.5
			pm.scale_curve = _curve([[0.0, 0.5], [1.0, 1.5]])
			pm.color_ramp = _gradient([[0.0, Color(0.5, 0.44, 0.36, 0.7)], [1.0, Color(0.5, 0.44, 0.36, 0.0)]])
		"trail":
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			pm.emission_sphere_radius = 0.05
			pm.direction = Vector3(0, 0, 1)
			pm.spread = 12.0
			pm.initial_velocity_min = 0.4
			pm.initial_velocity_max = 1.4
			pm.gravity = Vector3(0, 0.35, 0)
			pm.damping_min = 0.8
			pm.damping_max = 1.4
			pm.scale_min = 0.7
			pm.scale_max = 1.1
			pm.scale_curve = _curve([[0.0, 0.35], [1.0, 2.6]])
			pm.angle_min = -180.0
			pm.angle_max = 180.0
			pm.color_ramp = _gradient([[0.0, Color(0.85, 0.82, 0.78, 0.0)], [0.05, Color(0.8, 0.78, 0.74, 0.6)],
				[1.0, Color(0.75, 0.75, 0.75, 0.0)]])
		"column":
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			pm.emission_sphere_radius = 0.7
			pm.direction = Vector3(0.1, 1, 0)
			pm.spread = 6.0
			pm.initial_velocity_min = 2.6
			pm.initial_velocity_max = 3.4
			pm.gravity = Vector3(0.45, 0.12, 0.18)
			pm.damping_min = 0.12
			pm.damping_max = 0.2
			pm.scale_min = 2.2
			pm.scale_max = 3.2
			pm.scale_curve = _curve([[0.0, 0.3], [0.3, 1.25], [1.0, 3.4]])
			pm.angle_min = -180.0
			pm.angle_max = 180.0
			pm.angular_velocity_min = -5.0
			pm.angular_velocity_max = 5.0
			pm.color_ramp = _gradient([
				[0.0, Color(0.08, 0.075, 0.07, 0.0)], [0.04, Color(0.09, 0.085, 0.08, 0.8)],
				[0.3, Color(0.25, 0.245, 0.24, 0.5)], [0.65, Color(0.45, 0.445, 0.44, 0.2)], [1.0, Color(0.55, 0.55, 0.55, 0.0)]])
		"flames":
			pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
			pm.emission_sphere_radius = 0.5
			pm.direction = Vector3(0, 1, 0)
			pm.spread = 10.0
			pm.initial_velocity_min = 1.0
			pm.initial_velocity_max = 2.2
			pm.gravity = Vector3(0, 1.5, 0)
			pm.scale_min = 0.8
			pm.scale_max = 1.6
			pm.scale_curve = _curve([[0.0, 0.6], [0.4, 1.0], [1.0, 0.2]])
			pm.angle_min = -180.0
			pm.angle_max = 180.0
			pm.color_ramp = _gradient([
				[0.0, Color(1.0, 0.8, 0.4, 0.0)], [0.15, Color(1.0, 0.65, 0.25, 1.0)],
				[0.6, Color(0.9, 0.3, 0.06, 0.6)], [1.0, Color(0.3, 0.08, 0.02, 0.0)]])
		"muzzle_smoke":
			pm.direction = Vector3(0, 0, -1)
			pm.spread = 15.0
			pm.initial_velocity_min = 0.6
			pm.initial_velocity_max = 1.6
			pm.gravity = Vector3(0, 0.6, 0)
			pm.damping_min = 1.0
			pm.damping_max = 2.0
			pm.scale_min = 0.25
			pm.scale_max = 0.45
			pm.scale_curve = _curve([[0.0, 0.4], [1.0, 1.4]])
			pm.color_ramp = _gradient([[0.0, Color(0.7, 0.7, 0.7, 0.35)], [1.0, Color(0.7, 0.7, 0.7, 0.0)]])
	_pm_cache[key] = pm
	return pm


# ------------------------------------------------------------------ weapons
func muzzle_flash(pos: Vector3, dir: Vector3, big: bool = false) -> void:
	var parent := _root()
	if parent == null:
		return
	if _flash_mat == null:
		_flash_mat = StandardMaterial3D.new()
		_flash_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_flash_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_flash_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_flash_mat.albedo_texture = _tex["flash"]
		_flash_mat.albedo_color = Color(1.0, 0.85, 0.6)
		_flash_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_flash_mat.billboard_keep_scale = true
	var mi := MeshInstance3D.new()
	var s := randf_range(0.35, 0.55) * (1.8 if big else 1.0)
	mi.mesh = _quad_with(_flash_mat, 1.0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.global_position = pos + dir * 0.05
	mi.scale = Vector3(s, s, s)
	get_tree().create_timer(0.045, false).timeout.connect(mi.queue_free)
	# phones: a flash light only close to the camera and a few at a time
	# (every light that touches the ground adds work to its whole shader)
	if GS.lite_gfx and (_flash_lights >= 2 or _cam_dist(pos) > 30.0):
		return
	_flash_lights += 1
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.7, 0.35)
	light.light_energy = 3.5 if big else 2.2
	light.omni_range = 6.0 if big else 4.0
	light.shadow_enabled = false
	parent.add_child(light)
	light.global_position = pos + dir * 0.1
	get_tree().create_timer(0.06, false).timeout.connect(func() -> void:
		_flash_lights -= 1
		if is_instance_valid(light):
			light.queue_free())


func tracer(from: Vector3, to: Vector3, speed: float = 380.0) -> void:
	var parent := _root()
	if parent == null:
		return
	var d := to - from
	var dist := d.length()
	if dist < 2.0:
		return
	var mi := MeshInstance3D.new()
	mi.mesh = _tracer_mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	var dirn := d / dist
	var start := from + dirn * 2.0
	mi.global_position = start
	mi.look_at(start + dirn, Vector3.UP if absf(dirn.y) < 0.98 else Vector3.RIGHT)
	var t := maxf(dist - 2.0, 0.01) / speed
	var tw := mi.create_tween()
	tw.tween_property(mi, "global_position", to - dirn * 1.5, t)
	tw.tween_callback(mi.queue_free)


func impact(pos: Vector3, normal: Vector3, surface: String = "dirt", decal: bool = true) -> void:
	var parent := _root()
	if parent == null:
		return
	if _too_far(pos):
		if decal:
			_place_decal(pos, normal, "bullet_hole", randf_range(0.14, 0.2))
		return
	var basis := _basis_from_normal(normal)
	if surface == "metal":
		var sp := _particles(parent, pos + normal * 0.05, 10, 0.5, _pm("sparks"), _quad_with(sprite_mat("spark", true, 0.0), 1.0))
		sp.global_transform.basis = basis
		Audio.play_3d("impact_metal" + str(randi_range(1, 2)), pos, -8.0, 0.1, 3.0, 60.0)
	elif surface == "flesh":
		blood(pos, normal)
		return
	else:
		var p := _particles(parent, pos + normal * 0.05, 8, 0.9, _pm("dust"), _quad_with(sprite_mat("smoke", false, 0.3), 1.0))
		p.global_transform.basis = basis
		if surface == "hard":
			var sp2 := _particles(parent, pos + normal * 0.05, 5, 0.35, _pm("sparks"), _quad_with(sprite_mat("spark", true, 0.0), 1.0))
			sp2.global_transform.basis = basis
			Audio.play_3d("impact_hard", pos, -8.0, 0.15, 3.0, 50.0)
		else:
			Audio.play_3d("impact_dirt" + str(randi_range(1, 3)), pos, -6.0, 0.15, 3.0, 50.0)
	if decal:
		_place_decal(pos, normal, "bullet_hole", randf_range(0.14, 0.2))


func blood(pos: Vector3, normal: Vector3) -> void:
	var parent := _root()
	if parent == null or _too_far(pos):
		return
	var p := _particles(parent, pos, 8, 0.6, _pm("blood"), _quad_with(sprite_mat("smoke", false, 0.0), 1.0))
	p.global_transform.basis = _basis_from_normal(normal)


func _basis_from_normal(n: Vector3) -> Basis:
	var y := n.normalized()
	if y.length() < 0.1:
		y = Vector3.UP
	var x := y.cross(Vector3.FORWARD if absf(y.z) < 0.9 else Vector3.RIGHT).normalized()
	var z := x.cross(y).normalized()
	return Basis(x, y, z)


func _place_decal(pos: Vector3, normal: Vector3, tex_name: String, size: float, color: Color = Color.WHITE) -> void:
	var parent := _root()
	if parent == null:
		return
	var d: Decal = null
	var max_decals := MAX_DECALS_LITE if GS.lite_gfx else MAX_DECALS
	if _decals.size() < max_decals:
		d = Decal.new()
		parent.add_child(d)
		_decals.append(d)
	else:
		var i := _decal_i % _decals.size()
		_decal_i = (i + 1) % _decals.size()
		d = _decals[i]
		if not is_instance_valid(d):
			d = Decal.new()
			parent.add_child(d)
			_decals[i] = d
	d.cull_mask = 1
	d.texture_albedo = _tex[tex_name]
	d.modulate = color
	d.size = Vector3(size, 0.25, size)
	d.upper_fade = 0.2
	d.lower_fade = 0.2
	d.distance_fade_enabled = true
	d.distance_fade_begin = 40.0
	d.distance_fade_length = 15.0
	var b := _basis_from_normal(normal)
	b = b.rotated(b.y.normalized(), randf() * TAU)
	d.global_transform = Transform3D(b, pos)


func clear_decals() -> void:
	for d in _decals:
		if is_instance_valid(d):
			d.queue_free()
	_decals.clear()
	_decal_i = 0


# ------------------------------------------------------------------ explosions
func explosion(pos: Vector3, radius: float, damage: float, attacker: Node = null, size: float = 1.0,
		sound: String = "") -> void:
	var parent := _root()
	if parent == null:
		return
	# visuals
	var fb := _particles(parent, pos + Vector3.UP * 0.4, int(22 * size), 0.9, _pm("fireball"),
		_quad_with(sprite_mat("fire", true, 1.0), size), 0.95)
	_particles(parent, pos + Vector3.UP * 0.8, int(18 * size), 5.5, _pm("smoke"),
		_quad_with(sprite_mat("smoke", false, 1.5), size), 0.85)
	_particles(parent, pos + Vector3.UP * 0.3, int(26 * size), 2.2, _pm("debris"), _debris_mesh, 1.0)
	_particles(parent, pos + Vector3.UP * 0.3, int(40 * size), 1.4, _pm("bigsparks"),
		_quad_with(sprite_mat("spark", true, 0.0), 1.0), 1.0)
	_particles(parent, pos + Vector3.UP * 0.2, int(20 * size), 1.6, _pm("ring"),
		_quad_with(sprite_mat("smoke", false, 1.0), 1.0), 1.0)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.25)
	light.light_energy = 12.0 * size
	light.omni_range = 18.0 * size
	light.shadow_enabled = false
	parent.add_child(light)
	light.global_position = pos + Vector3.UP * 1.5
	var tw := light.create_tween()
	tw.tween_property(light, "light_energy", 0.0, 0.7)
	tw.tween_callback(light.queue_free)
	_place_decal(pos + Vector3.UP * 0.1, Vector3.UP, "scorch", radius * 0.9 * clampf(size, 0.8, 2.0))
	if sound == "":
		sound = "explosion_big" if size > 1.4 else ("explosion" if randf() < 0.5 else "explosion2")
	Audio.play_3d(sound, pos, 6.0 if size > 1.4 else 3.0, 0.08, 18.0, 600.0)
	# camera shake by distance
	var cam := get_viewport().get_camera_3d()
	if cam:
		var dist := cam.global_position.distance_to(pos)
		var s := clampf(1.0 - dist / (radius * 6.0), 0.0, 1.0) * size
		if s > 0.02:
			shake_requested.emit(s)
	# damage
	if damage > 0.0:
		_apply_area_damage(pos, radius, damage, attacker)


func _apply_area_damage(pos: Vector3, radius: float, damage: float, attacker: Node) -> void:
	var space := get_viewport().get_world_3d().direct_space_state
	for n in get_tree().get_nodes_in_group("damageable"):
		if not is_instance_valid(n) or not (n is Node3D):
			continue
		var node := n as Node3D
		var center := node.global_position + Vector3.UP * 0.9
		if n.has_method("get_aim_point"):
			center = n.get_aim_point()
		var d := center.distance_to(pos)
		var r := radius
		if n.has_method("explosion_radius_bonus"):
			r += float(n.explosion_radius_bonus())
		if d > r:
			continue
		var falloff := pow(1.0 - d / r, 0.8)
		var q := PhysicsRayQueryParameters3D.create(pos + Vector3.UP * 0.5, center, 1)
		var hit := space.intersect_ray(q)
		if not hit.is_empty() and n is CollisionObject3D and hit.get("collider") != n:
			falloff *= 0.35
		if n.has_method("take_damage"):
			n.take_damage(damage * falloff, attacker, center, "explosion")


# ------------------------------------------------------------------ persistent effects
func fire(parent: Node3D, local_pos: Vector3, scale_mul: float = 1.0, with_smoke: bool = true, with_light: bool = true) -> Node3D:
	var holder := Node3D.new()
	parent.add_child(holder)
	holder.position = local_pos
	var f := _particles(holder, Vector3.ZERO, int(26 * scale_mul), 1.2, _pm("flames"),
		_quad_with(sprite_mat("fire", true, 0.6), scale_mul), 0.0, false)
	f.position = Vector3.ZERO
	if with_smoke:
		var s := _particles(holder, Vector3.UP * 1.5 * scale_mul, int(30 * scale_mul), 9.0,
			_pm("column"), _quad_with(sprite_mat("smoke", false, 2.0), scale_mul), 0.0, false)
		s.position = Vector3.UP * 1.5 * scale_mul
		s.visibility_aabb = AABB(Vector3(-40, -5, -40), Vector3(80, 80, 80))
	if with_light:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.55, 0.2)
		l.light_energy = 2.5 * scale_mul
		l.omni_range = 9.0 * scale_mul
		l.position = Vector3.UP * 0.8
		holder.add_child(l)
		var tw := l.create_tween().set_loops()
		tw.tween_property(l, "light_energy", 1.6 * scale_mul, 0.13)
		tw.tween_property(l, "light_energy", 2.8 * scale_mul, 0.17)
		tw.tween_property(l, "light_energy", 2.1 * scale_mul, 0.11)
	return holder


func rocket_trail(parent: Node3D) -> GPUParticles3D:
	var p := _particles(parent, Vector3.ZERO, 90, 1.8, _pm("trail"), _quad_with(smoke_lit_mat(), 0.55), 0.0, false)
	p.position = Vector3(0, 0, 0.3)
	p.visibility_aabb = AABB(Vector3(-150, -60, -150), Vector3(300, 120, 300))
	return p


func smoke_column(parent: Node3D, local_pos: Vector3, scale_mul: float = 1.0) -> GPUParticles3D:
	var holder := Node3D.new()
	parent.add_child(holder)
	holder.position = local_pos
	var s := _particles(holder, Vector3.ZERO, int(110 * scale_mul), 14.0, _pm("column"),
		_quad_with(smoke_lit_mat(), 1.4 * scale_mul), 0.0, false)
	s.position = Vector3.ZERO
	s.visibility_aabb = AABB(Vector3(-60, -5, -60), Vector3(120, 120, 120))
	s.preprocess = 10.0
	return s


# ------------------------------------------------------------------ ui-ish world fx
func damage_number(pos: Vector3, amount: float, crit: bool = false) -> void:
	var parent := _root()
	if parent == null:
		return
	var l := Label3D.new()
	l.text = str(int(round(amount)))
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.fixed_size = true
	l.pixel_size = 0.0011 if crit else 0.0008
	l.font_size = 48
	l.outline_size = 12
	l.modulate = Color(1.0, 0.85, 0.2) if crit else Color(1, 1, 1)
	l.outline_modulate = Color(0, 0, 0, 0.8)
	parent.add_child(l)
	l.global_position = pos + Vector3(randf_range(-0.3, 0.3), 0.3, randf_range(-0.3, 0.3))
	var tw := l.create_tween()
	tw.set_parallel(true)
	tw.tween_property(l, "global_position", l.global_position + Vector3.UP * 1.2, 0.9)
	tw.tween_property(l, "modulate:a", 0.0, 0.9).set_delay(0.3)
	tw.chain().tween_callback(l.queue_free)


func warmup(at: Vector3) -> void:
	## Spawn each effect once (off-screen) so the GPU pipelines compile during loading.
	impact(at, Vector3.UP, "dirt", false)
	impact(at, Vector3.UP, "metal", false)
	blood(at, Vector3.UP)
	muzzle_flash(at, Vector3.FORWARD)
	tracer(at, at + Vector3(0, 0, -30))
	var parent := _root()
	if parent:
		for k in ["fireball", "smoke", "debris", "bigsparks", "ring"]:
			_particles(parent, at, 2, 0.3, _pm(k), _quad_with(sprite_mat("smoke", false, 1.0), 1.0))
