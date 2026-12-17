extends Node3D
## Flag pole whose cloth switches between the Garuda and Legion flags.

const Mats = preload("res://scripts/gen/mats.gd")

var team := 1
var cloth: MeshInstance3D


func setup(t: int, height: float = 9.0) -> void:
	team = t
	var pole := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.05
	cm.bottom_radius = 0.08
	cm.height = height
	cm.radial_segments = 8
	cm.material = Mats.get_mat("metal_white")
	pole.mesh = cm
	pole.position.y = height / 2.0
	add_child(pole)
	var cap := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.1
	sm.height = 0.2
	sm.radial_segments = 12   # the default 64 x 32 made this 10 cm ball 4,000 triangles
	sm.rings = 6
	sm.material = Mats.get_mat("paint_yellow")
	cap.mesh = sm
	cap.position.y = height + 0.05
	add_child(cap)
	cloth = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.orientation = PlaneMesh.FACE_Z
	pm.size = Vector2(2.4, 1.5)
	pm.subdivide_width = 18
	pm.subdivide_depth = 8
	pm.center_offset = Vector3(1.2, 0, 0)
	cloth.mesh = pm
	cloth.position = Vector3(0.06, height - 0.85, 0)
	cloth.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(cloth)
	set_team(t)


func set_team(t: int) -> void:
	team = t
	if cloth:
		cloth.material_override = Mats.flag("garuda" if t == 0 else "legion")
