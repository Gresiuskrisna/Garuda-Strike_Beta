extends StaticBody3D
## Destructible object: explosive barrels, fuel tanks, ammo caches and the
## radio tower. Takes damage from bullets/explosions and explodes.

signal destroyed(node: Node)

var kind := "barrel"
var max_hp := 40.0
var hp := 40.0
var dead := false
var bullet_mult := 1.0
var explode_radius := 6.0
var explode_damage := 110.0
var explode_size := 1.0
var explode_offset := Vector3(0, 0.6, 0)
var counter_key := ""
var flag_key := ""
var persist_key := ""
var xp_reward := 0
var intact: Node3D
var wreck: Node3D
var burn_after := false
var display_name := ""
var fall_on_destroy := false  # towers topple over instead of vanishing
var fall_dir := Vector3(1, 0, 0)
var fall_height := 26.0
var _burning := false


func _ready() -> void:
	add_to_group("damageable")
	add_to_group("destructible")
	collision_layer = 64
	collision_mask = 0
	set_meta("surface", "metal")
	hp = max_hp
	if persist_key != "" and GS.has_flag("destroyed_" + persist_key):
		_set_destroyed_state()


func get_aim_point() -> Vector3:
	return global_position + explode_offset


func take_damage(amount: float, attacker: Node = null, _point: Vector3 = Vector3.ZERO, dmg_kind: String = "bullet") -> void:
	if dead:
		return
	if dmg_kind != "explosion":
		amount *= bullet_mult
	if amount <= 0.0:
		return
	hp -= amount
	if kind == "barrel" and hp < max_hp * 0.5 and not _burning:
		_burning = true
		FX.fire(self, Vector3(0, 1.0, 0), 0.5, false, false)
		get_tree().create_timer(randf_range(1.2, 2.2), false).timeout.connect(func() -> void:
			if not dead:
				destroy(attacker))
	if hp <= 0.0:
		# slight delay gives chain reactions a satisfying ripple
		if dmg_kind == "explosion":
			get_tree().create_timer(randf_range(0.08, 0.3), false).timeout.connect(destroy.bind(attacker))
		else:
			destroy(attacker)


func destroy(attacker: Node = null) -> void:
	if dead:
		return
	dead = true
	var pos := global_position + explode_offset
	FX.explosion(pos, explode_radius, explode_damage, attacker, explode_size)
	if kind == "cache":
		for k in 4:
			get_tree().create_timer(0.4 + k * randf_range(0.3, 0.6), false).timeout.connect(func() -> void:
				FX.explosion(pos + Vector3(randf_range(-2, 2), randf_range(0, 1.5), randf_range(-2, 2)), 3.0, 30.0, attacker, 0.7))
	_set_destroyed_state(true)
	if persist_key != "":
		GS.flags["destroyed_" + persist_key] = true
	if xp_reward > 0 and attacker != null and attacker.is_in_group("player"):
		GS.add_xp(xp_reward, display_name + " hancur")
	if counter_key != "":
		GS.count(counter_key)
	if flag_key != "":
		GS.set_flag(flag_key)
	destroyed.emit(self)


func _set_destroyed_state(animate: bool = false) -> void:
	dead = true
	if fall_on_destroy and is_instance_valid(intact):
		intact.rotation.y = atan2(fall_dir.x, fall_dir.z)
		if animate:
			var tw := create_tween()
			tw.tween_interval(0.4)
			tw.tween_property(intact, "rotation:x", deg_to_rad(84.0), 2.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
			tw.tween_callback(_on_fall_impact)
			Audio.play_3d("impact_metal2", global_position + Vector3.UP * 4.0, 2.0, 0.0, 14.0, 200.0)
		else:
			intact.rotation.x = deg_to_rad(84.0)
	else:
		if is_instance_valid(intact):
			intact.visible = false
		if is_instance_valid(wreck):
			wreck.visible = true
	if burn_after:
		FX.fire(self, Vector3(0, 0.5, 0), 1.3 if kind != "barrel" else 0.6, true, true)
	if kind == "barrel":
		for c in get_children():
			if c is CollisionShape3D:
				(c as CollisionShape3D).set_deferred("disabled", true)
	remove_from_group("damageable")


func _on_fall_impact() -> void:
	var dir := Vector3(fall_dir.x, 0, fall_dir.z).normalized()
	var space := get_world_3d().direct_space_state
	for k in 6:
		var p := global_position + dir * (fall_height * (0.25 + 0.15 * k))
		var q := PhysicsRayQueryParameters3D.create(p + Vector3.UP * 30.0, p + Vector3.DOWN * 40.0, 1)
		var hit := space.intersect_ray(q)
		if not hit.is_empty():
			p = hit["position"]
		FX.impact(p, Vector3.UP, "dirt", false)
		FX.impact(p + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)), Vector3.UP, "metal", false)
	var mid := global_position + dir * fall_height * 0.6
	Audio.play_3d("explosion2", mid, 3.0, 0.05, 25.0, 500.0)
	Audio.play_3d("impact_metal1", mid, 6.0, 0.1, 20.0, 300.0)
	FX.shake_requested.emit(0.45)
