extends Node
## Debug helper: renders screenshots from fixed viewpoints (run with -- --shots).
## Views: [name, camera (x, height above ground, z), target (x, height above ground, z)]

var views := [
	["overview", Vector3(-150, 70, 160), Vector3(0, 5, 0)],
	["base", Vector3(-95, 16, 142), Vector3(-122, 1, 112)],
	["base_close", Vector3(-101, 2.4, 101), Vector3(-126, 1.5, 117)],
	["village", Vector3(32, 14, 78), Vector3(8, 1, 42)],
	["village_street", Vector3(-12, 2.0, 57), Vector3(8, 2.5, 42)],
	["checkpoint", Vector3(14, 7, -8), Vector3(2, 1, -30)],
	["radio", Vector3(-88, 6, -78), Vector3(-112, 10, -104)],
	["depot", Vector3(100, 12, 92), Vector3(128, 1, 60)],
	["hq", Vector3(88, 20, -78), Vector3(124, 1, -120)],
	["bridge", Vector3.ZERO, Vector3.ZERO],
]

func run(world: Node) -> void:
	var cam := Camera3D.new()
	cam.fov = 70
	cam.far = 3000
	world.add_child(cam)
	cam.current = true
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://").path_join("../shots"))
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--view="):
			only = a.substr(7)
	var t = world.terrain
	for v in views:
		if only != "" and not (only.split(",") as Array).has(v[0]):
			continue
		var from: Vector3 = v[1]
		var to: Vector3 = v[2]
		if v[0] == "bridge" and t.bridges.size() > 0:
			var b: Dictionary = t.bridges[0]
			var bp: Vector3 = b["pos"]
			var dir: Vector2 = b["dir"]
			from = Vector3(bp.x + dir.y * 16.0 - dir.x * 10.0, 0, bp.z - dir.x * 16.0 - dir.y * 10.0)
			from.y = maxf(t.height_at(from.x, from.z), 1.0) + 3.0
			to = bp + Vector3(0, 0.5, 0)
		else:
			from.y += t.height_at(from.x, from.z)
			to.y += t.height_at(to.x, to.z)
		cam.global_position = from
		cam.look_at(to)
		for i in 10:
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		var path := ProjectSettings.globalize_path("res://").path_join("../shots/" + v[0] + ".png")
		img.save_png(path)
		print("shot ", path)
	get_tree().quit()
