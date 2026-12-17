extends RefCounted
## Hitscan helpers shared by the player and the AI.

const MASK_BULLET := 79   ## world, player, soldiers, vehicles, destructible
const MASK_LOS := 73      ## world, vehicles, destructible


static func surface_of(col: Object) -> String:
	if col == null:
		return "dirt"
	if col.has_meta("surface"):
		return String(col.get_meta("surface"))
	if col is Node and (col as Node).is_in_group("soldier"):
		return "flesh"
	return "dirt"


static func ray(space: PhysicsDirectSpaceState3D, from: Vector3, to: Vector3, mask: int, exclude: Array = []) -> Dictionary:
	var q := PhysicsRayQueryParameters3D.create(from, to, mask, exclude)
	return space.intersect_ray(q)


static func apply_hit(hit: Dictionary, shooter: Node, from: Vector3, dir: Vector3, dmg: float) -> Dictionary:
	## Applies a bullet hit result. Returns {zone, killed, target}.
	var res := {"zone": -1, "killed": false, "target": null}
	if hit.is_empty():
		return res
	var col: Object = hit["collider"]
	var pos: Vector3 = hit["position"]
	var n: Vector3 = hit["normal"]
	if col != null and col.has_method("bullet_hit"):
		var was_dead: bool = bool(col.get("dead"))
		res["zone"] = col.bullet_hit(dmg, shooter, from, dir, pos)
		res["target"] = col
		res["killed"] = not was_dead and bool(col.get("dead"))
	elif col != null and col.has_method("take_damage"):
		col.take_damage(dmg, shooter, pos, "bullet")
		FX.impact(pos, n, surface_of(col), false)
		res["target"] = col
		res["zone"] = 2
	else:
		FX.impact(pos, n, surface_of(col), true)
	return res


static func spread_dir(dir: Vector3, degrees: float) -> Vector3:
	if degrees <= 0.0:
		return dir
	var r := deg_to_rad(degrees) * sqrt(randf())
	var a := randf() * TAU
	var side := dir.cross(Vector3.UP)
	if side.length_squared() < 0.001:
		side = dir.cross(Vector3.RIGHT)
	side = side.normalized()
	var up := side.cross(dir).normalized()
	return (dir + (side * cos(a) + up * sin(a)) * tan(r)).normalized()


static func closest_on_segment(a: Vector3, b: Vector3, p: Vector3) -> Vector3:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.0001), 0.0, 1.0)
	return a + ab * t
