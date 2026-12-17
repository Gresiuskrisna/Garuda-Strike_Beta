extends Node3D
## Debug: lineup of every soldier variant in different animation states.
## Run: godot --path . -- --rigtest   (screenshots to ../shots/rig_*.png)

const SM = preload("res://scripts/gen/soldier_model.gd")
const WM = preload("res://scripts/gen/weapon_models.gd")
const Anim = preload("res://scripts/actors/soldier_anim.gd")
const EnvBuilder = preload("res://scripts/world/env_builder.gd")

var anims: Array = []
var cam: Camera3D


func _ready() -> void:
	EnvBuilder.build(self)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.36, 0.33, 0.27)
	ground.material_override = gm
	add_child(ground)
	var setups := [
		["player", "rifle", {"low_yaw": -0.33, "low_drop": 0.75, "low_off": Vector3(0.06, -0.08, -0.04)}],
		["player", "rifle", {"aiming": 1.0}],
		["ally", "rifle", {}],
		["rifleman", "e_rifle", {"aiming": 1.0, "aim_pitch": 0.2}],
		["heavy", "e_lmg", {"velocity": Vector3(0, 0, -1.6)}],
		["sniper", "e_sniper", {"crouch": 1.0, "aiming": 1.0}],
		["officer", "e_smg", {"velocity": Vector3(0, 0, -4.5)}],
		["colonel", "e_lmg", {"aiming": 1.0}],
		["hendra", "pistol", {"pose": "behind"}],
		["sari", "pistol", {"pose": "crossed"}],
		["bayu", "rifle", {"pose": "relaxed"}],
		["dewi", "rifle", {"pose": "hips"}],
		["rahmat", "rifle", {"reload_t": 0.45}],
		["player", "pistol", {"aiming": 1.0}],
		["player", "launcher", {"aiming": 1.0}],
		["player", "shotgun", {"sprinting": true, "velocity": Vector3(0, 0, -6.5)}],
		["player", "sniper", {"crouch": 1.0, "velocity": Vector3(0, 0, -2.0)}],
	]
	var only := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--rig="):
			only = a.substr(6)
	var x := -float(setups.size() - 1) * 0.6
	for s in setups:
		var rig: Dictionary = SM.build_rig(s[0], 0)
		var root: Node3D = rig["root"]
		add_child(root)
		root.position = Vector3(x, 0, 0)
		x += 1.2
		var w: Dictionary = WM.get_weapon(s[1])
		var wn := MeshInstance3D.new()
		wn.mesh = w["mesh"]
		root.add_child(wn)
		var an := Anim.new()
		an.setup(rig["skel"], wn, w)
		var p: Dictionary = s[2]
		for k in p:
			an.set(k, p[k])
		anims.append(an)
	cam = Camera3D.new()
	cam.fov = 40
	add_child(cam)
	cam.current = true
	for i in 40:
		for an in anims:
			an.update(1.0 / 30.0)
		await get_tree().process_frame
	var x0 := -float(setups.size() - 1) * 0.6
	var views := [
		["rig_tps", Vector3(x0 + 0.62, 1.72, 2.5), Vector3(x0 + 0.3, 1.2, -3.0)],
		["rig_front", Vector3(0, 1.6, -13.5), Vector3(0, 0.9, 0)],
		["rig_back", Vector3(2, 2.0, 12.5), Vector3(0, 0.9, 0)],
		["rig_close_l", Vector3(-6.2, 1.55, -3.2), Vector3(-6.6, 1.2, 0)],
		["rig_close_r", Vector3(3.6, 1.5, -3.0), Vector3(3.3, 1.1, 0)],
		["rig_side", Vector3(-10.5, 1.4, -1.6), Vector3(-6.0, 1.0, 0)],
		["rig_faces", Vector3(0.6, 1.62, -2.3), Vector3(0.6, 1.5, 0)],
		["rig_faces2", Vector3(4.8, 1.62, -2.3), Vector3(4.8, 1.5, 0)],
	]
	for v in views:
		if only != "" and not (only.split(",") as Array).has(v[0]):
			continue
		cam.global_position = v[1]
		cam.look_at(v[2])
		for i in 6:
			for an in anims:
				an.update(1.0 / 30.0)
			await get_tree().process_frame
		var img := get_viewport().get_texture().get_image()
		var path := ProjectSettings.globalize_path("res://").path_join("../shots/" + v[0] + ".png")
		img.save_png(path)
		print("shot ", path)
	get_tree().quit()
