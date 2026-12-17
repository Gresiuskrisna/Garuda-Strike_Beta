extends Node3D
## Rocket / tank shell: flies straight with slight drop, explodes on impact.

const Mats = preload("res://scripts/gen/mats.gd")
const SkinKit = preload("res://scripts/gen/skinkit.gd")
const Ballistics = preload("res://scripts/combat/ballistics.gd")

var shooter: Node = null
var vel := Vector3.ZERO
var damage := 300.0
var radius := 7.0
var size := 1.4
var life := 6.0
var drop := 2.0
var shell := false
var _trail: GPUParticles3D
var _loop: AudioStreamPlayer3D
var _exclude: Array = []
static var _mesh: Mesh = null


static func mesh() -> Mesh:
	if _mesh == null:
		var k := SkinKit.new()
		k.skinned = false
		k.cyl_between(Vector3(0, 0, 0.25), Vector3(0, 0, -0.05), 0.035, SkinKit.col(13), 10)
		k.cyl_between(Vector3(0, 0, -0.05), Vector3(0, 0, -0.16), 0.045, SkinKit.col(13, 0.7), 12, true, 0.03)
		k.cyl_between(Vector3(0, 0, -0.16), Vector3(0, 0, -0.26), 0.03, SkinKit.col(13, 0.6), 12, true, 0.005)
		for i in 4:
			var a := TAU * i / 4.0
			k.box(Vector3(0.004, 0.05, 0.08), Transform3D(Basis(Vector3.BACK, a), Vector3(cos(a + PI * 0.5) * -0.035, sin(a + PI * 0.5) * -0.035, 0.22)), SkinKit.col(6))
		_mesh = k.commit(Mats.soldier(0, "weapon"))
	return _mesh


func setup(from: Vector3, dir: Vector3, speed: float, who: Node, is_shell: bool = false) -> void:
	global_position = from
	vel = dir.normalized() * speed
	shooter = who
	shell = is_shell
	if who is CollisionObject3D:
		_exclude = [(who as CollisionObject3D).get_rid()]
	look_at(from + dir, Vector3.UP if absf(dir.normalized().y) < 0.98 else Vector3.RIGHT)


func _ready() -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh()
	if shell:
		mi.scale = Vector3(1.3, 1.3, 1.0)
	add_child(mi)
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.6, 0.3)
	light.light_energy = 2.0 if not shell else 1.0
	light.omni_range = 4.0
	light.position = Vector3(0, 0, 0.35)
	add_child(light)
	if not shell:
		_trail = FX.rocket_trail(self)
		_loop = Audio.make_loop_player("rocket_loop", self, -2.0, 5.0)


func _physics_process(delta: float) -> void:
	life -= delta
	vel.y -= drop * delta
	var from := global_position
	var to := from + vel * delta
	var hit := Ballistics.ray(get_world_3d().direct_space_state, from, to, Ballistics.MASK_BULLET, _exclude)
	if not hit.is_empty():
		_explode(hit["position"] + (hit["normal"] as Vector3) * 0.2)
		return
	if world_height_check(to):
		return
	global_position = to
	if vel.length_squared() > 0.01:
		look_at(to + vel, Vector3.UP if absf(vel.normalized().y) < 0.98 else Vector3.RIGHT)
	if life <= 0.0:
		_explode(global_position)


func world_height_check(p: Vector3) -> bool:
	if p.y < -30.0:
		queue_free()
		return true
	return false


func _explode(p: Vector3) -> void:
	FX.explosion(p, radius, damage, shooter, size)
	for n in get_tree().get_nodes_in_group("ai"):
		if n.has_method("hear") and (n as Node3D).global_position.distance_to(p) < 80.0:
			n.hear(p, shooter)
	if _trail:
		# let the smoke trail linger
		var t := _trail
		t.emitting = false
		var gp := t.global_transform
		remove_child(t)
		FX.root.add_child(t)
		t.global_transform = gp
		get_tree().create_timer(4.0, false).timeout.connect(t.queue_free)
	queue_free()
