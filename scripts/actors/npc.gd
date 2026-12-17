extends "res://scripts/actors/soldier_base.gd"
## Friendly characters at Posko Garuda. They stand in an idle pose, turn
## their head toward the player, show a mission marker (! / ?) and open the
## dialog, shop or medical screen through GS.talk_requested.

const Data = preload("res://scripts/game/data.gd")

const LOOKS := {
	"hendra": {"pose": "behind", "weapon": ""},
	"sari": {"pose": "crossed", "weapon": ""},
	"bayu": {"pose": "relaxed", "weapon": "rifle"},
	"dewi": {"pose": "hips", "weapon": ""},
	"rahmat": {"pose": "relaxed", "weapon": ""},
}

var npc_id := ""
var role := ""
var npc_kind := "quest"
# interactable interface (the player reads these through the group)
var prompt := "Bicara"
var hold_time := 0.0
var radius := 2.8
var enabled := true
var marker_offset := Vector3(0, 2.15, 0)

var talking := false
var home_yaw := 0.0
var _marker: Label3D
var _shift_t := 0.0
var _turn_to := 0.0
var _talk_s := 0.0
var _settle := 0


func setup_npc(id: String, xf: Transform3D, w: Node) -> void:
	npc_id = id
	world = w
	team = 0
	var d: Dictionary = Data.NPCS[id]
	display_name = String(d["name"])
	role = String(d["role"])
	npc_kind = String(d["kind"])
	var look: Dictionary = LOOKS.get(id, {"pose": "relaxed", "weapon": ""})
	setup_body(id, String(look["weapon"]), -1)
	anim.pose = String(look["pose"])
	collision_layer = 4 | 32
	collision_mask = 1
	max_hp = 99999.0
	hp = max_hp
	remove_from_group("damageable")
	add_to_group("interactable")
	add_to_group("npc")
	global_transform = Transform3D(Basis(), xf.origin + Vector3.UP * 0.05)
	var f := -xf.basis.z
	home_yaw = atan2(-f.x, -f.z)
	facing = home_yaw
	_turn_to = home_yaw
	rotation.y = facing
	match npc_kind:
		"shop":
			prompt = "Belanja"
		"medic":
			prompt = "Minta perawatan"
		_:
			prompt = "Bicara"
	_marker = Label3D.new()
	_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	_marker.font_size = 96
	_marker.pixel_size = 0.004
	_marker.outline_size = 18
	_marker.outline_modulate = Color(0, 0, 0, 0.85)
	_marker.no_depth_test = true
	_marker.position = marker_offset + Vector3(0, 0.3, 0)
	_marker.modulate = Color(1.0, 0.82, 0.25)
	_marker.fixed_size = false
	add_child(_marker)
	GS.quests_changed.connect(_refresh_marker)
	_refresh_marker()


func can_interact(_player: Node) -> bool:
	return enabled and not talking


func get_prompt() -> String:
	return "%s  -  %s" % [prompt, display_name]


func interact(_player: Node) -> void:
	talking = true
	GS.talk_requested.emit(self)


func end_talk() -> void:
	talking = false
	_refresh_marker()


func quest_status() -> String:
	## "ready" if a mission can be handed in here, "available" if one can be
	## accepted, otherwise "".
	var avail := false
	for q in Data.QUESTS:
		if q["giver"] != npc_id:
			continue
		var st := GS.quest_state(q["id"])
		if st == "ready":
			return "ready"
		if st == "available":
			avail = true
	return "available" if avail else ""


func _refresh_marker() -> void:
	if _marker == null:
		return
	match quest_status():
		"ready":
			_marker.text = "?"
			_marker.modulate = Color(0.55, 1.0, 0.45)
			_marker.visible = true
		"available":
			_marker.text = "!"
			_marker.modulate = Color(1.0, 0.82, 0.25)
			_marker.visible = true
		_:
			_marker.visible = false


func _physics_process(delta: float) -> void:
	var pl := get_tree().get_first_node_in_group("player") as Node3D
	if pl != null and pl.global_position.distance_to(global_position) > 80.0 and not talking and _settle >= 30:
		return
	var near := false
	if pl != null and not bool(pl.get("dead")):
		var d := pl.global_position.distance_to(global_position)
		if d < 7.0:
			near = true
			var lp: Vector3 = pl.global_position + Vector3.UP * (1.55 if not bool(pl.get("crouching")) else 1.0)
			anim.look_target = global_transform.affine_inverse() * lp
			# turn the whole body when the player stands beside or behind
			var yaw_to := atan2(-(pl.global_position.x - global_position.x), -(pl.global_position.z - global_position.z))
			if absf(wrapf(yaw_to - facing, -PI, PI)) > 1.0 or talking:
				_turn_to = yaw_to
	if not near:
		anim.look_target = Vector3.INF
		_shift_t -= delta
		if _shift_t <= 0.0:
			_shift_t = randf_range(5.0, 11.0)
			_turn_to = home_yaw + randf_range(-0.35, 0.35)
	turn_towards(_turn_to, 2.2, delta)
	_talk_s = move_toward(_talk_s, 1.0 if talking else 0.0, delta * 3.0)
	anim.talk = _talk_s
	if _marker:
		_marker.position.y = marker_offset.y + 0.3 + sin(Time.get_ticks_msec() * 0.003) * 0.05
	if not is_on_floor() or _settle < 30:
		_settle += 1
		move_body(Vector3.ZERO, 8.0, delta)
	update_anim(delta)
