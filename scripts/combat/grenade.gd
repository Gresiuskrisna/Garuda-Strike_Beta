extends RigidBody3D
## Fragmentation grenade: bounces, then explodes when the fuse runs out.

const Mats = preload("res://scripts/gen/mats.gd")
const SkinKit = preload("res://scripts/gen/skinkit.gd")

var thrower: Node = null
var fuse := 2.5
var damage := 135.0
var radius := 7.5
var _bounces := 0
static var _mesh: Mesh = null


static func mesh() -> Mesh:
	if _mesh == null:
		var k := SkinKit.new()
		k.skinned = false
		k.sbox(Vector3(0.07, 0.09, 0.07), Transform3D(), SkinKit.col(13), 2.4, 10, 6)
		for i in 4:
			k.cyl(0.036, 0.036, 0.006, Transform3D(Basis(), Vector3(0, -0.03 + i * 0.02, 0)), SkinKit.col(13, 0.8), 10)
		k.cyl(0.014, 0.014, 0.025, Transform3D(Basis(), Vector3(0, 0.055, 0)), SkinKit.col(5), 8)
		k.box(Vector3(0.012, 0.07, 0.02), Transform3D(Basis(Vector3.BACK, 0.25), Vector3(0.022, 0.03, 0)), SkinKit.col(5, 0.8))
		_mesh = k.commit(Mats.soldier(0, "weapon"))
	return _mesh


func _ready() -> void:
	mass = 0.45
	collision_layer = 0
	collision_mask = 1 | 8 | 16 | 64
	continuous_cd = true
	contact_monitor = true
	max_contacts_reported = 2
	var pm := PhysicsMaterial.new()
	pm.bounce = 0.3
	pm.friction = 0.8
	physics_material_override = pm
	angular_damp = 1.5
	linear_damp = 0.15
	var cs := CollisionShape3D.new()
	var sh := SphereShape3D.new()
	sh.radius = 0.06
	cs.shape = sh
	add_child(cs)
	var mi := MeshInstance3D.new()
	mi.mesh = mesh()
	add_child(mi)
	body_entered.connect(_on_body)


func _on_body(_b: Node) -> void:
	if _bounces < 4 and linear_velocity.length() > 1.5:
		_bounces += 1
		Audio.play_3d("grenade_bounce", global_position, -6.0, 0.15, 4.0, 40.0)


func _physics_process(delta: float) -> void:
	fuse -= delta
	if fuse <= 0.0:
		var p := global_position
		FX.explosion(p, radius, damage, thrower, 1.15)
		_alert(p)
		queue_free()
	elif global_position.y < -50.0:
		queue_free()


func _alert(p: Vector3) -> void:
	for n in get_tree().get_nodes_in_group("ai"):
		if n.has_method("hear") and (n as Node3D).global_position.distance_to(p) < 60.0:
			n.hear(p, thrower)
