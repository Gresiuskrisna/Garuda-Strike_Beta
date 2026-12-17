extends Control
## Map drawing used both by the HUD minimap (player-centred, north up) and
## by the full tactical map: terrain image, zones, objective, squad,
## spotted enemies, NPCs and the player arrow.

const T = preload("res://scripts/ui/ui_theme.gd")
const Data = preload("res://scripts/game/data.gd")
const SoldierAI = preload("res://scripts/actors/soldier_ai.gd")

var world: Node
var director: Node
var full := false
var view_m := 75.0          ## half extent in metres (minimap)
var _t := 0.0


func setup(w: Node, d: Node, is_full: bool) -> void:
	world = w
	director = d
	full = is_full
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _process(delta: float) -> void:
	_t += delta
	if is_visible_in_tree():
		queue_redraw()


func _map_rect() -> Rect2:
	if not full:
		return Rect2(Vector2.ZERO, size)
	var s := minf(size.x, size.y)
	return Rect2((size - Vector2(s, s)) * 0.5, Vector2(s, s))


func to_screen(p: Vector3) -> Vector2:
	var r := _map_rect()
	if full:
		return r.position + Vector2((p.x + 200.0) / 400.0, (p.z + 200.0) / 400.0) * r.size
	var pl: Vector3 = director.player.global_position
	return r.size * 0.5 + Vector2(p.x - pl.x, p.z - pl.z) / (2.0 * view_m) * r.size


func _draw() -> void:
	if world == null or director == null or director.player == null:
		return
	var tex: Texture2D = world.terrain.minimap_tex
	var r := _map_rect()
	var tw := float(tex.get_width())
	if full:
		draw_texture_rect(tex, r, false)
	else:
		var pl: Vector3 = director.player.global_position
		var c := Vector2((pl.x + 200.0) / 400.0, (pl.z + 200.0) / 400.0) * tw
		var half := view_m / 400.0 * tw
		draw_rect(r, Color(0.1, 0.14, 0.1))
		draw_texture_rect_region(tex, r, Rect2(c - Vector2(half, half), Vector2(half, half) * 2.0))
	_draw_zones(r)
	_draw_objective()
	_draw_units()
	_draw_player()
	# frame
	draw_rect(r, Color(T.GOLD.r, T.GOLD.g, T.GOLD.b, 0.55), false, 2.0)
	if not full:
		var f := T.bold_font()
		draw_string(f, Vector2(r.size.x * 0.5 - 5, 16), "U", HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Color(1, 1, 1, 0.85))


func _zone_px(radius_m: float) -> float:
	var r := _map_rect()
	if full:
		return radius_m / 400.0 * r.size.x
	return radius_m / (2.0 * view_m) * r.size.x


func _draw_zones(r: Rect2) -> void:
	var f := T.bold_font()
	for z in world.zones:
		var zd: Dictionary = world.zones[z]
		var pos: Vector2 = zd["pos"]
		var c3 := Vector3(pos.x, 0, pos.y)
		var sp := to_screen(c3)
		var friendly: bool = z == "base" or GS.has_flag("cleared_" + z)
		var col := Color(0.4, 0.85, 0.4, 0.9) if friendly else Color(0.95, 0.3, 0.25, 0.9)
		var rad := _zone_px(float(zd["r"]))
		draw_arc(sp, rad, 0, TAU, 48, Color(col.r, col.g, col.b, 0.75), 2.0, true)
		draw_circle(sp, rad, Color(col.r, col.g, col.b, 0.09))
		if full:
			var name_: String = Data.ZONE_NAMES[z]
			var fs := 17
			var w := f.get_string_size(name_, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
			var tp := sp + Vector2(-w * 0.5, -rad - 8)
			draw_string(f, tp + Vector2(1, 1), name_, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0, 0, 0, 0.8))
			draw_string(f, tp, name_, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col.lightened(0.3))
			# little flag glyph
			draw_line(sp + Vector2(0, 6), sp + Vector2(0, -10), Color(0.1, 0.1, 0.1), 2.0)
			draw_rect(Rect2(sp + Vector2(1, -10), Vector2(9, 6)), col)


func objective_points() -> Array:
	## World positions of the tracked mission's targets.
	var out: Array = []
	var q: Dictionary = GS.tracked_quest()
	if q.is_empty():
		return out
	var st := GS.quest_state(q["id"])
	if st == "ready":
		var npc = director.npcs.get(q["giver"])
		if npc:
			out.append(npc.global_position)
		return out
	match String(q["id"]):
		"m2":
			if world.radio_tower and is_instance_valid(world.radio_tower) and not world.radio_tower.dead:
				out.append(world.radio_tower.global_position)
		"m3":
			for c in world.get_tree().get_nodes_in_group("quest_cache"):
				if is_instance_valid(c) and not c.dead:
					out.append((c as Node3D).global_position)
		"m4":
			if director.tank and is_instance_valid(director.tank) and not director.tank.dead:
				out.append(director.tank.global_position)
			if director.colonel and is_instance_valid(director.colonel) and not director.colonel.dead:
				out.append(director.colonel.global_position)
		_:
			var z: String = q.get("zone", "")
			if z != "":
				out.append(world.zone_center(z))
	return out


func _draw_objective() -> void:
	var pulse := 0.5 + 0.5 * sin(_t * 4.0)
	var r := _map_rect()
	for p in objective_points():
		var sp := to_screen(p)
		if not full:
			# clamp to the minimap edge so the target always shows a bearing
			var c := r.size * 0.5
			var d := sp - c
			var lim := r.size.x * 0.5 - 9.0
			if absf(d.x) > lim or absf(d.y) > lim:
				d *= lim / maxf(absf(d.x), absf(d.y))
				sp = c + d
		var s := 7.0 + pulse * 2.0
		var pts := PackedVector2Array([sp + Vector2(0, -s), sp + Vector2(s, 0), sp + Vector2(0, s), sp + Vector2(-s, 0)])
		draw_colored_polygon(pts, Color(T.GOLD.r, T.GOLD.g, T.GOLD.b, 0.95))
		draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0, 0, 0, 0.7), 1.5, true)


func _draw_units() -> void:
	var r := _map_rect()
	var pl: Node3D = director.player
	# NPCs with something to say
	for id in director.npcs:
		var n = director.npcs[id]
		var sp := to_screen(n.global_position)
		if not r.has_point(sp):
			continue
		var stt: String = n.quest_status()
		var col := T.GOLD if stt == "available" else (T.GREEN if stt == "ready" else Color(0.7, 0.8, 1.0))
		draw_circle(sp, 4.0 if full else 3.5, col)
	# squad and friendly garrisons
	for a in director.squad:
		if is_instance_valid(a) and not a.dead:
			var sp2 := to_screen(a.global_position)
			if r.has_point(sp2):
				draw_circle(sp2, 4.0, Color(0.35, 0.9, 0.4))
				draw_arc(sp2, 4.0, 0, TAU, 12, Color(0, 0, 0, 0.6), 1.0)
	for g in director.friendly_guards:
		if is_instance_valid(g) and not g.dead:
			var sp3 := to_screen(g.global_position)
			if r.has_point(sp3):
				draw_circle(sp3, 2.6, Color(0.35, 0.8, 0.4, 0.8))
	# enemies the player knows about: in combat with us or very close
	for zone in director.enemies:
		for e in director.enemies[zone]:
			if not is_instance_valid(e) or e.dead:
				continue
			var known: bool = (e.state == SoldierAI.COMBAT and e.target == pl) or e.global_position.distance_to(pl.global_position) < 18.0
			if not known:
				continue
			var sp4 := to_screen(e.global_position)
			if r.has_point(sp4):
				draw_circle(sp4, 4.0, Color(0.95, 0.22, 0.18))
				draw_arc(sp4, 4.0, 0, TAU, 12, Color(0, 0, 0, 0.6), 1.0)
	var tk = director.tank
	if tk and is_instance_valid(tk) and not tk.dead and (tk.active or full):
		var sp5 := to_screen(tk.global_position)
		if r.has_point(sp5):
			draw_rect(Rect2(sp5 - Vector2(6, 6), Vector2(12, 12)), Color(0.95, 0.22, 0.18))
			draw_rect(Rect2(sp5 - Vector2(6, 6), Vector2(12, 12)), Color(0, 0, 0, 0.7), false, 1.5)


func _draw_player() -> void:
	var pl: Node3D = director.player
	var sp := to_screen(pl.global_position)
	var yaw: float = pl.cam_yaw
	var fwd := Vector2(-sin(yaw), -cos(yaw))
	var right := Vector2(-fwd.y, fwd.x)
	var s := 9.0 if not full else 11.0
	var pts := PackedVector2Array([sp + fwd * s, sp - fwd * s * 0.6 + right * s * 0.6, sp - fwd * s * 0.25, sp - fwd * s * 0.6 - right * s * 0.6])
	# view cone
	if not full:
		var cone := PackedVector2Array([sp])
		for i in 9:
			var a := -0.55 + 1.1 * float(i) / 8.0
			var d := fwd.rotated(a)
			cone.append(sp + d * 46.0)
		draw_colored_polygon(cone, Color(1, 1, 1, 0.07))
	draw_colored_polygon(pts, Color(1, 1, 1))
	draw_polyline(pts + PackedVector2Array([pts[0]]), Color(0, 0, 0, 0.8), 1.5, true)
