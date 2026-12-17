extends Node3D
## Builds the whole battlefield (terrain, water, sky, vegetation, structures,
## navigation) and owns the zone / spawn bookkeeping.

const Terrain = preload("res://scripts/world/terrain.gd")
const EnvBuilder = preload("res://scripts/world/env_builder.gd")
const Mats = preload("res://scripts/gen/mats.gd")
const Vegetation = preload("res://scripts/world/vegetation.gd")
const Structures = preload("res://scripts/world/structures.gd")

const GRASS_DENSITY := [0.0, 0.35, 0.7, 1.0]
const GRASS_DENSITY_PHONE := [0.12, 0.28, 0.5, 0.75]   ## lighter tables for touch devices
## Terrain detail: [near step (m), far step (m), switch distance (m)].
## Near tiles are swapped for coarse ones past the switch distance.
const TERRAIN_LOD := [1, 5, 120.0]
const TERRAIN_LOD_LITE := [2, 5, 75.0]
const NAV_CELL := 0.3
const NAV_CELL_H := 0.2

const ZONES := {
	"base": {"pos": Vector2(-122, 118), "r": 34.0, "team": 0},
	"village": {"pos": Vector2(8, 44), "r": 30.0, "team": 1},
	"checkpoint": {"pos": Vector2(2, -30), "r": 12.0, "team": 1},
	"radio": {"pos": Vector2(-112, -104), "r": 16.0, "team": 1, "bump": 15.0, "trample": true},
	"depot": {"pos": Vector2(128, 64), "r": 30.0, "team": 1},
	"hq": {"pos": Vector2(124, -120), "r": 36.0, "team": 1},
}

const ROADS := [
	[Vector2(-104, 103), Vector2(-75, 90), Vector2(-45, 74), Vector2(-18, 58), Vector2(8, 44)],
	[Vector2(8, 44), Vector2(34, 50), Vector2(60, 57), Vector2(90, 61), Vector2(116, 64)],
	[Vector2(8, 44), Vector2(6, 12), Vector2(2, -30)],
	[Vector2(2, -30), Vector2(-30, -50), Vector2(-62, -70), Vector2(-90, -90), Vector2(-106, -101)],
	[Vector2(2, -30), Vector2(25, -55), Vector2(50, -79), Vector2(80, -100), Vector2(102, -113)],
	[Vector2(-124, 98), Vector2(-127, 50), Vector2(-112, 0), Vector2(-97, -45), Vector2(-90, -90)],
	[Vector2(128, 44), Vector2(136, 5), Vector2(131, -40), Vector2(126, -86)],
]

var terrain: Terrain
var env: Environment
var sun: DirectionalLight3D
var world_env: WorldEnvironment
var zones: Dictionary = {}
var static_root: Node3D
var nav_region: NavigationRegion3D
var actors: Node3D
var props: Node3D
var fx_root: Node3D
var guard_points: Dictionary = {}
var sniper_points: Dictionary = {}
var flag_points: Dictionary = {}
var npc_points: Dictionary = {}
var spawn_point := Vector3.ZERO
var spawn_yaw := 0.0
var nav_ready := false
var vegetation: Node3D
var structures: Node3D
var radio_tower: Node3D
var extra_flags: Array = []
var tank_point := Transform3D()
var terrain_near: Array[MeshInstance3D] = []
var boss_point := Vector3.ZERO


func _init() -> void:
	name = "World"


func build(progress: Callable) -> void:
	zones = ZONES.duplicate(true)
	static_root = Node3D.new()
	static_root.name = "Static"
	nav_region = NavigationRegion3D.new()
	nav_region.name = "Navigation"
	add_child(nav_region)
	nav_region.add_child(static_root)
	props = Node3D.new()
	props.name = "Props"
	add_child(props)
	actors = Node3D.new()
	actors.name = "Actors"
	add_child(actors)
	fx_root = Node3D.new()
	fx_root.name = "FX"
	add_child(fx_root)
	FX.root = fx_root

	progress.call(0.04, "Membentuk lembah...")
	await get_tree().process_frame
	terrain = Terrain.new()
	terrain.name = "Terrain"
	terrain.setup(1337, zones, ROADS)
	terrain.generate()
	add_child(terrain)

	progress.call(0.2, "Menanam rumput dan tanah...")
	await get_tree().process_frame
	var tmat := Mats.terrain(Terrain.WATER_Y)
	tmat.set_shader_parameter("mask_tex", terrain.build_mask_texture())
	var lod: Array = TERRAIN_LOD_LITE if GS.lite_gfx else TERRAIN_LOD
	var cnum := Terrain.RES / Terrain.CHUNK
	terrain_near.clear()
	for cz in cnum:
		for cx in cnum:
			# coarse tile in the distance, detailed tile close up (HLOD: the near
			# tile shows exactly while the far one is hidden for being too close)
			var far_tile := terrain.build_chunk(cx, cz, tmat, lod[1], 3.0)
			far_tile.name = "ChunkFar_%d_%d" % [cx, cz]
			far_tile.visibility_range_begin = lod[2]
			far_tile.visibility_range_begin_margin = 6.0
			if GS.lite_gfx:
				far_tile.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			static_root.add_child(far_tile)
			var near_tile := terrain.build_chunk(cx, cz, tmat, lod[0], 3.0)
			static_root.add_child(near_tile)
			near_tile.visibility_parent = near_tile.get_path_to(far_tile)
			terrain_near.append(near_tile)
		await get_tree().process_frame
	static_root.add_child(terrain.build_collision())
	# phones: the distant mountains with a vertex every 16 m instead of 12 m
	add_child(terrain.build_far_ring(tmat, 16.0 if GS.lite_gfx else 12.0))
	add_child(terrain.build_water(Mats.water()))

	progress.call(0.32, "Menyiapkan langit...")
	await get_tree().process_frame
	var e := EnvBuilder.build(self)
	world_env = e["world_env"]
	env = e["env"]
	sun = e["sun"]
	apply_quality(int(GS.settings["quality"]))

	progress.call(0.36, "Menggambar peta...")
	await get_tree().process_frame
	terrain.build_minimap(384)

	progress.call(0.42, "Membangun pos dan desa...")
	await get_tree().process_frame
	structures = Structures.new()
	structures.name = "Structures"
	add_child(structures)
	structures.setup(terrain, self, static_root, props, ROADS, zones)
	structures.build_all()

	progress.call(0.56, "Menanam pepohonan...")
	await get_tree().process_frame
	vegetation = Vegetation.new()
	vegetation.name = "Vegetation"
	add_child(vegetation)
	vegetation.setup(terrain, self)
	vegetation.block = structures.block
	vegetation.build_trees(static_root)
	await get_tree().process_frame
	vegetation.build_bushes_and_rocks(static_root)
	progress.call(0.64, "Menumbuhkan rumput...")
	await vegetation.build_grass((GRASS_DENSITY_PHONE if GS.touch_mode else GRASS_DENSITY)[clampi(int(GS.settings["quality"]), 0, 3)])

	progress.call(0.8, "Menghitung jalur pasukan...")
	await _bake_navigation()

	var base: Vector2 = zones["base"]["pos"]
	spawn_point = terrain.ground_point(base.x + 8.0, base.y - 6.0) + Vector3.UP * 0.2
	# the navigation map syncs asynchronously: wait until it answers queries
	var map := get_world_3d().navigation_map
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 15000:
		var q := NavigationServer3D.map_get_closest_point(map, spawn_point)
		if q.distance_to(spawn_point) < 6.0:
			break
		await get_tree().physics_frame
	progress.call(1.0, "Siap.")


func _bake_navigation() -> void:
	var nm := NavigationMesh.new()
	nm.geometry_parsed_geometry_type = NavigationMesh.PARSED_GEOMETRY_STATIC_COLLIDERS
	nm.geometry_collision_mask = 1
	nm.cell_size = NAV_CELL
	nm.cell_height = NAV_CELL_H
	nm.agent_radius = 0.3
	nm.agent_height = 1.8
	nm.agent_max_climb = 0.4
	nm.agent_max_slope = 40.0
	nm.region_min_size = 4.0
	nm.region_merge_size = 20.0
	nm.edge_max_length = 12.0
	nm.edge_max_error = 1.3
	nm.detail_sample_distance = 6.0
	nm.detail_sample_max_error = 1.0
	nm.filter_baking_aabb = AABB(Vector3(-188, -20, -188), Vector3(376, 150, 376))
	nav_region.navigation_mesh = nm
	var map := get_world_3d().navigation_map
	NavigationServer3D.map_set_cell_size(map, NAV_CELL)
	NavigationServer3D.map_set_cell_height(map, NAV_CELL_H)
	var t0 := Time.get_ticks_msec()
	nav_region.bake_navigation_mesh(true)
	await nav_region.bake_finished
	nav_ready = true
	print("[nav] baked in %d ms, %d polygons" % [Time.get_ticks_msec() - t0, nm.get_polygon_count()])


func find_path(from: Vector3, to: Vector3) -> PackedVector3Array:
	## Full-length path query (agents limit the polygon search by default).
	var q := NavigationPathQueryParameters3D.new()
	q.map = get_world_3d().navigation_map
	q.start_position = from
	q.target_position = to
	if "path_search_max_polygons" in q:
		q.set("path_search_max_polygons", 0)
	var r := NavigationPathQueryResult3D.new()
	NavigationServer3D.query_path(q, r)
	return r.path


func apply_quality(q: int) -> void:
	if env and sun:
		EnvBuilder.apply_quality(env, sun, get_viewport(), q)
	# on phones the ground only throws shadows (hills over the valley) from Tinggi up
	var ground_shadow := not GS.lite_gfx or q >= 2
	for t in terrain_near:
		if is_instance_valid(t):
			t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if ground_shadow \
					else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


func zone_center(zname: String) -> Vector3:
	var z: Dictionary = zones[zname]
	var p: Vector2 = z["pos"]
	return Vector3(p.x, float(z.get("height", terrain.height_at(p.x, p.y))), p.y)
