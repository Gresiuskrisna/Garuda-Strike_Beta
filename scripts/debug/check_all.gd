extends SceneTree
## Debug: compiles every script in the project and reports failures.
## Run: godot --headless --path . -s res://scripts/debug/check_all.gd


func _initialize() -> void:
	var files: Array = []
	_collect("res://scripts", files)
	var bad := 0
	for f in files:
		var s: Script = load(f)
		if s == null or not s.can_instantiate():
			print("[check] FAIL ", f)
			bad += 1
	print("[check] %d scripts, %d failed" % [files.size(), bad])
	quit()


func _collect(dir: String, out: Array) -> void:
	for d in DirAccess.get_directories_at(dir):
		_collect(dir + "/" + d, out)
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(".gd") and f != "check_all.gd":
			out.append(dir + "/" + f)
