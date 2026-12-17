extends Node3D
## Loot dropped by enemies: ammo, money, medkits, grenades. Collected by
## walking over it.

const Mats = preload("res://scripts/gen/mats.gd")
const MeshKit = preload("res://scripts/gen/meshkit.gd")
const Data = preload("res://scripts/game/data.gd")

var kind := "ammo"
var amount := 0
var life := 90.0
var _t := 0.0
var _visual: Node3D
var _base_y := 0.0

static var _meshes: Dictionary = {}


static func make_mesh(k: String) -> Mesh:
	if _meshes.has(k):
		return _meshes[k]
	var mesh := ArrayMesh.new()
	var kits := {}
	match k:
		"ammo":
			var a := MeshKit.new()
			a.box(Vector3(0.42, 0.22, 0.24), Transform3D(Basis(), Vector3(0, 0.11, 0)), Color.WHITE)
			a.commit(mesh, Mats.get_mat("metal_green_drum"))
			var b := MeshKit.new()
			b.box(Vector3(0.12, 0.04, 0.05), Transform3D(Basis(), Vector3(0, 0.24, 0)), Color.WHITE)
			b.commit(mesh, Mats.get_mat("metal_dark"))
		"money":
			var m := MeshKit.new()
			m.box(Vector3(0.26, 0.1, 0.14), Transform3D(Basis(), Vector3(0, 0.05, 0)), Color.WHITE)
			m.commit(mesh, Mats.get_mat("pickup_glow"))
		"medkit":
			# olive medical pouch with a white band (no protected emblems)
			var w := MeshKit.new()
			w.box(Vector3(0.36, 0.2, 0.26), Transform3D(Basis(), Vector3(0, 0.1, 0)), Color.WHITE)
			w.commit(mesh, Mats.get_mat("metal_olive"))
			var r := MeshKit.new()
			r.box(Vector3(0.37, 0.07, 0.27), Transform3D(Basis(), Vector3(0, 0.1, 0)), Color.WHITE)
			r.box(Vector3(0.1, 0.03, 0.05), Transform3D(Basis(), Vector3(0, 0.215, 0)), Color.WHITE)
			r.commit(mesh, Mats.get_mat("paint_white"))
		"grenade":
			var g := MeshKit.new()
			g.sphere(Vector3(0.07, 0.09, 0.07), Transform3D(Basis(), Vector3(0, 0.09, 0)), Color.WHITE)
			g.commit(mesh, Mats.get_mat("metal_green_drum"))
			var g2 := MeshKit.new()
			g2.box(Vector3(0.03, 0.06, 0.05), Transform3D(Basis(), Vector3(0.02, 0.19, 0)), Color.WHITE)
			g2.commit(mesh, Mats.get_mat("metal_dark"))
	_meshes[k] = mesh
	return mesh


func setup(k: String, amt: int) -> void:
	kind = k
	amount = amt


func _ready() -> void:
	add_to_group("pickup")
	_visual = MeshInstance3D.new()
	(_visual as MeshInstance3D).mesh = make_mesh(kind)
	_visual.scale = Vector3.ONE * 1.4
	add_child(_visual)
	_base_y = 0.15
	_t = randf() * 10.0


func _process(delta: float) -> void:
	_t += delta
	life -= delta
	if _visual:
		_visual.rotation.y = _t * 1.6
		_visual.position.y = _base_y + sin(_t * 3.0) * 0.06
	if life <= 0.0:
		queue_free()
	elif life < 5.0:
		visible = fmod(life, 0.3) > 0.12


func collect(player: Node) -> bool:
	match kind:
		"ammo":
			var gained := 0
			for w in GS.owned:
				var a: String = Data.WEAPONS[w]["ammo"]
				var pack: int = int(Data.AMMO[a]["pack"])
				gained += GS.add_ammo(a, int(ceil(pack * 0.5)))
			if gained <= 0:
				return false
			GS.notify.emit("+ Amunisi", "loot")
		"money":
			GS.add_money(amount)
			GS.notify.emit("+%d Kredit" % amount, "money")
			Audio.play_2d("money", -8.0)
		"medkit":
			if GS.medkits >= 9:
				return false
			GS.medkits += 1
			GS.inventory_changed.emit()
			GS.notify.emit("+1 Kotak P3K", "loot")
		"grenade":
			if GS.grenades >= GS.max_grenades():
				return false
			GS.grenades += 1
			GS.inventory_changed.emit()
			GS.notify.emit("+1 Granat", "loot")
	Audio.play_2d("pickup", -6.0)
	queue_free()
	if player:
		pass
	return true
