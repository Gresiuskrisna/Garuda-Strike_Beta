extends Node
## Debug: performance benchmark with the current renderer and settings.
## Places the player at a few typical spots and reports the CPU time of the
## game logic (process + physics), the real frame time, and what the
## renderer drew (objects, draw calls and primitives, for the main view and
## the shadow maps). Then it switches single features off at the village to
## show what each one costs.
## Run (phone settings, Mobile renderer):
##   xvfb-run -a godot --rendering-method mobile --path . --resolution 1600x720 -- --touch --phone --perftest
## Headless it reports the CPU side only (and cannot see MultiMesh bounds, so
## the per-kind "terlihat" census is only right in a window). "--quick" stops
## after the three spots; "--top" also lists the heaviest single meshes in view.

var main: Node
var _headless := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_headless = DisplayServer.get_name() == "headless"
	_run()


func _run() -> void:
	while main._menu == null:
		await get_tree().process_frame
	await _frames(5)
	main._start_game()
	await _frames(20)
	var pl = main.director.player
	pl.invulnerable = true
	var terrain = main.world.terrain
	_census()
	print("[perf] renderer %s, quality %d, window %s, 3D scale %.2f" % [
		RenderingServer.get_current_rendering_method(), int(GS.settings["quality"]),
		get_tree().root.size, get_viewport().scaling_3d_scale])
	var spots := [
		["posko", pl.global_position, pl.cam_yaw],
		["desa", _ground(terrain, -38.0, 58.0), _yaw(Vector3(-38, 0, 58), Vector3(8, 0, 44))],
		["lembah", _ground(terrain, -92.0, -80.0), _yaw(Vector3(-92, 0, -80), Vector3(10, 0, 30))],
	]
	for s in spots:
		pl.place(s[1], s[2])
		await _frames(30)
		await _measure(s[0], _n())
		_census(s[0], true)
	if OS.get_cmdline_user_args().has("--quick"):
		print("[perf] done")
		get_tree().quit()
		return
	# switch single features off at the village
	var sp: Array = spots[1]
	pl.place(sp[1], sp[2])
	await _frames(30)
	await _measure("desa (lagi)", _n())
	_bench_anim()
	var root := get_tree().root
	var env: Environment = main.world.env
	var sun: DirectionalLight3D = main.world.sun
	await _toggle("tanpa air", func(on: bool) -> void: _show(root, "River", on))
	await _toggle("tanpa efek layar", func(on: bool) -> void: main.game_ui.hud._fx.visible = on)
	await _toggle("langit statis", func(on: bool) -> void:
		env.sky.process_mode = Sky.PROCESS_MODE_AUTOMATIC if on else Sky.PROCESS_MODE_QUALITY)
	await _toggle("tanpa rumput", func(on: bool) -> void: _show(root, "Grass_*", on))
	await _toggle("tanpa pohon", func(on: bool) -> void:
		_show(root, "Trees_*", on)
		_show(root, "FarTrees_*", on)
		_show(root, "Bushes_*", on))
	await _toggle("tanpa bayangan", func(on: bool) -> void: sun.shadow_enabled = on)
	await _toggle("tanpa bangunan", func(on: bool) -> void: _show(root, "Structures", on))
	await _toggle("tanpa AI prajurit", func(on: bool) -> void:
		for n in get_tree().get_nodes_in_group("ai"):
			if not n.dead:
				n.set_physics_process(on))
	await _toggle("tanpa HUD", func(on: bool) -> void:
		main.game_ui.hud.set_process(on)
		main.game_ui.hud.visible = on)
	if main.game_ui.touch:
		await _toggle("tanpa kontrol sentuh", func(on: bool) -> void:
			main.game_ui.touch.set_process(on)
			main.game_ui.touch.visible = on)
	print("[perf] done")
	get_tree().quit()


func _toggle(label: String, f: Callable) -> void:
	f.call(false)
	await _frames(8)
	await _measure(label, _n())
	f.call(true)
	await _frames(8)


func _show(root: Node, pattern: String, on: bool) -> void:
	for n in root.find_children(pattern, "Node3D", true, false):
		(n as Node3D).visible = on


func _ground(terrain, x: float, z: float) -> Vector3:
	return Vector3(x, terrain.height_at(x, z) + 0.2, z)


func _yaw(from: Vector3, to: Vector3) -> float:
	var d := to - from
	return atan2(-d.x, -d.z)


func _measure(label: String, n: int) -> void:
	var vp := get_viewport()
	var r := {"d": 0, "o": 0, "p": 0, "sd": 0, "sp": 0}
	var ph0 := Engine.get_physics_frames()
	var t0 := Time.get_ticks_usec()
	for i in n:
		await get_tree().process_frame
		if not _headless:
			r["d"] += vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
			r["o"] += vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_OBJECTS_IN_FRAME)
			r["p"] += vp.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
			r["sd"] += vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)
			r["sp"] += vp.get_render_info(Viewport.RENDER_INFO_TYPE_SHADOW, Viewport.RENDER_INFO_PRIMITIVES_IN_FRAME)
	var frame_ms := float(Time.get_ticks_usec() - t0) / 1000.0 / n
	var active := 0
	for s in get_tree().get_nodes_in_group("ai"):
		if s.is_physics_processing():
			active += 1
	var ticks := float(Engine.get_physics_frames() - ph0) / n
	print("[perf] %-20s frame %7.2f ms (%.1f fisika/frame) | AI aktif %2d | draw %5d (bayangan %5d) objek %5d | segitiga %6dk (bayangan %6dk)" % [
		label, frame_ms, ticks, active,
		r["d"] / n, r["sd"] / n, r["o"] / n, r["p"] / n / 1000, r["sp"] / n / 1000])


func _tris(mesh: Mesh) -> int:
	if mesh == null:
		return 0
	var t := 0
	for i in mesh.get_surface_count():
		var arr_mesh := mesh as ArrayMesh
		if arr_mesh != null:
			var il := arr_mesh.surface_get_array_index_len(i)
			t += (il if il > 0 else arr_mesh.surface_get_array_len(i)) / 3
		else:
			t += mesh.get_faces().size() / 3 / maxi(mesh.get_surface_count(), 1)
	return t


var _box_cache: Dictionary = {}


func _gbox(gi: GeometryInstance3D) -> AABB:
	## World-space bounds. MultiMesh bounds are summed from the instances here,
	## because the headless renderer reports them as empty.
	if gi is MultiMeshInstance3D:
		var id := gi.get_instance_id()
		if not _box_cache.has(id):
			var mm := (gi as MultiMeshInstance3D).multimesh
			var box := AABB()
			if mm and mm.mesh:
				var mb := mm.mesh.get_aabb()
				for k in mm.instance_count:
					var b: AABB = mm.get_instance_transform(k) * mb
					box = b if k == 0 else box.merge(b)
			_box_cache[id] = gi.global_transform * box
		return _box_cache[id]
	return gi.global_transform * gi.get_aabb()


func _in_view(gi: GeometryInstance3D, cam: Camera3D, planes: Array) -> bool:
	## Rough copy of the renderer's culling: frustum, visibility range and HLOD parent.
	if not gi.is_visible_in_tree():
		return false
	var box: AABB = _gbox(gi)
	var d := cam.global_position.distance_to(box.get_center())
	if gi.visibility_range_begin > 0.0 and d < gi.visibility_range_begin:
		return false
	if gi.visibility_range_end > 0.0 and d > gi.visibility_range_end:
		return false
	if not gi.visibility_parent.is_empty():
		var par := gi.get_node_or_null(gi.visibility_parent) as GeometryInstance3D
		if par:
			var pbox: AABB = _gbox(par)
			if cam.global_position.distance_to(pbox.get_center()) >= par.visibility_range_begin:
				return false
	for pl in planes:
		var outside := true
		for k in 8:
			if not (pl as Plane).is_point_over(box.get_endpoint(k)):
				outside = false
				break
		if outside:
			return false
	return true


func _census(label: String = "", visible_only: bool = false) -> void:
	## Triangles by kind: the whole scene, or only what the camera can see.
	var cam := get_viewport().get_camera_3d()
	var planes: Array = []
	if cam:
		# make every plane face outwards: a point straight ahead must be "under" all of them
		var ahead := cam.global_position - cam.global_transform.basis.z * (cam.near + 1.0)
		for pl in cam.get_frustum():
			planes.append(-(pl as Plane) if (pl as Plane).is_point_over(ahead) else pl)
	var groups := {}
	var counts := {}
	for n in get_tree().root.find_children("*", "GeometryInstance3D", true, false):
		var gi := n as GeometryInstance3D
		if visible_only and (cam == null or not _in_view(gi, cam, planes)):
			continue
		var t := 0
		if gi is MultiMeshInstance3D:
			var mm := (gi as MultiMeshInstance3D).multimesh
			if mm:
				t = _tris(mm.mesh) * (mm.visible_instance_count if mm.visible_instance_count >= 0 else mm.instance_count)
		elif gi is MeshInstance3D:
			t = _tris((gi as MeshInstance3D).mesh)
		var key := String(gi.name).get_slice("_", 0).rstrip("0123456789")
		var p := gi.get_parent()
		while p != null and not (p.is_in_group("soldier") or p.name in ["Structures", "Props", "Vegetation", "Terrain", "Actors", "FX"]):
			p = p.get_parent()
		if p != null and p.is_in_group("soldier"):
			key = "Prajurit/" + key
		elif p != null:
			key = String(p.name) + "/" + key
		groups[key] = int(groups.get(key, 0)) + t
		counts[key] = int(counts.get(key, 0)) + 1
	var keys := groups.keys()
	keys.sort_custom(func(a, b): return int(groups[a]) > int(groups[b]))
	var total := 0
	for k in keys:
		total += int(groups[k])
	if visible_only:
		print("[perf] terlihat dari kamera (%s): %dk segitiga" % [label, total / 1000])
	else:
		print("[perf] segitiga di seluruh dunia: %dk" % (total / 1000))
	for k in keys.slice(0, 14 if visible_only else 16):
		print("[perf]   %-28s %7dk  (%d node)" % [k, int(groups[k]) / 1000, int(counts[k])])
	if visible_only and OS.get_cmdline_user_args().has("--top"):
		# the heaviest single meshes in view (not counting vegetation batches)
		var singles: Array = []
		for n in get_tree().root.find_children("*", "MeshInstance3D", true, false):
			var mi := n as MeshInstance3D
			if mi.mesh and _in_view(mi, cam, planes):
				var par := mi.get_parent()
				var scr: Script = par.get_script() if par else null
				var tag := scr.resource_path.get_file() if scr else par.get_class()
				singles.append([_tris(mi.mesh), String(mi.get_path()).trim_prefix("/root/Main/") + "  [" + tag + ", " + mi.mesh.get_class() + "]"])
		singles.sort_custom(func(a, b): return int(a[0]) > int(b[0]))
		for e in singles.slice(0, 12):
			print("[perf]     %6d  %s" % [int(e[0]), e[1]])


func _n() -> int:
	return 240 if _headless else 12


func _bench_anim() -> void:
	## Cost of one procedural animation update, per soldier.
	var list: Array = []
	for s in get_tree().get_nodes_in_group("ai"):
		if not s.dead and list.size() < 12:
			list.append(s)
	if list.is_empty():
		return
	var t0 := Time.get_ticks_usec()
	for k in 40:
		for s in list:
			s.anim.update(0.016)
	var per := float(Time.get_ticks_usec() - t0) / float(40 * list.size())
	print("[perf] animasi prosedural: %.0f us per prajurit per update" % per)


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame
