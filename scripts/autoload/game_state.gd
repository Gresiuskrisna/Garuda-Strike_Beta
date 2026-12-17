extends Node
## Global game state (autoload "GS"): RPG progression, inventory, missions,
## settings, input map and save/load.

signal stats_changed
signal xp_gained(amount: int, reason: String)
signal leveled_up(new_level: int)
signal money_changed(total: int, delta: int)
signal notify(text: String, kind: String)
signal quests_changed
signal inventory_changed
signal settings_changed
signal flag_set(key: String)
signal talk_requested(npc: Node)
signal game_event(kind: String, data: Dictionary)

const Data = preload("res://scripts/game/data.gd")
const SAVE_PATH := "user://garuda_strike_save.json"
const SETTINGS_PATH := "user://garuda_strike_settings.cfg"
const MAX_LEVEL := 20
const UI_SCALES := [0.0, 1.0, 1.15, 1.3, 1.45, 1.6]   ## settings "ui_scale" index -> factor (0 = automatic)

var level: int = 1
var xp: int = 0
var skill_points: int = 0
var skills: Dictionary = {}
var money: int = 0
var owned: Array = []
var upgrades: Dictionary = {}
var mags: Dictionary = {}
var reserve: Dictionary = {}
var medkits: int = 0
var grenades: int = 0
var armor: float = 0.0
var health: float = 100.0
var counters: Dictionary = {}
var flags: Dictionary = {}
var quests: Dictionary = {}
var quest_start: Dictionary = {}
var tracked: String = ""
var play_time: float = 0.0
var saved_pos: Vector3 = Vector3.ZERO
var has_saved_pos: bool = false
var current_weapon: String = "rifle"

var pending_start: String = ""
var in_game: bool = false
## Touch-screen controls: phones and tablets, or "--touch" on desktop for testing.
var touch_mode: bool = false
## Lighter shaders, meshes and effects. On for the Mobile / Compatibility
## renderers (phones), or with "--lite" on a PC for testing.
var lite_gfx: bool = false
## Frame-rate caps offered in the settings (0 = follow the screen).
const FPS_CAPS := [30, 60, 0]

var settings: Dictionary = {
	"quality": 2,
	"mouse_sens": 1.0,
	"invert_y": false,
	"fov": 72.0,
	"vol_master": 0.9,
	"vol_music": 0.65,
	"vol_sfx": 0.9,
	"fullscreen": false,
	"show_fps": false,
	"difficulty": 1,
	"touch_sens": 1.0,
	"touch_size": 1.0,
	"aim_assist": true,
	"ui_scale": 0,
	"fps_cap": 2,
}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	touch_mode = OS.has_feature("mobile") or OS.has_feature("web_android") or OS.has_feature("web_ios") \
			or OS.get_cmdline_user_args().has("--touch")
	lite_gfx = RenderingServer.get_current_rendering_method() != "forward_plus" \
			or OS.get_cmdline_user_args().has("--lite")
	if touch_mode:
		# phones start on the light preset and a steady 30 fps; both can be raised in the settings
		settings["quality"] = 0
		settings["fov"] = 75.0
		settings["fps_cap"] = 0
	if OS.get_cmdline_user_args().has("--touch") and not OS.has_feature("mobile"):
		# trying the phone layout on a PC: the mouse acts as one finger
		Input.emulate_touch_from_mouse = true
	_setup_inputs()
	load_settings()
	new_game()


func key_hint(pc_text: String, touch_text: String) -> String:
	## Pick the keyboard or the touch wording of a hint.
	return touch_text if touch_mode else pc_text


func ui_scale() -> float:
	## Factor applied to the whole interface. On phones the automatic value
	## keeps text and buttons at a usable physical size.
	var i: int = clampi(int(settings.get("ui_scale", 0)), 0, UI_SCALES.size() - 1)
	if i > 0:
		return float(UI_SCALES[i])
	if not touch_mode:
		return 1.0
	var mm := short_side_mm()
	if mm <= 0.0:
		return 1.3
	return clampf(95.0 / mm, 1.0, 1.35)


func short_side_mm() -> float:
	## Physical length of the screen's short side in millimetres (0 = unknown).
	## "--phone" pretends to be a typical 6.5" phone for desktop testing.
	if OS.get_cmdline_user_args().has("--phone"):
		return 68.0
	if not touch_mode:
		return 0.0
	var win := DisplayServer.window_get_size()
	var dpi := float(DisplayServer.screen_get_dpi())
	if dpi < 50.0 or mini(win.x, win.y) <= 0:
		return 0.0
	return float(mini(win.x, win.y)) / dpi * 25.4


func _process(delta: float) -> void:
	if in_game and not get_tree().paused:
		play_time += delta


# ------------------------------------------------------------------ input map
func _setup_inputs() -> void:
	var keys := {
		"move_forward": [KEY_W, KEY_UP],
		"move_back": [KEY_S, KEY_DOWN],
		"move_left": [KEY_A, KEY_LEFT],
		"move_right": [KEY_D, KEY_RIGHT],
		"jump": [KEY_SPACE],
		"sprint": [KEY_SHIFT],
		"crouch": [KEY_C, KEY_CTRL],
		"reload": [KEY_R],
		"interact": [KEY_E],
		"grenade": [KEY_G],
		"medkit": [KEY_Q, KEY_H],
		"inventory": [KEY_TAB, KEY_I],
		"map": [KEY_M],
		"pause": [KEY_ESCAPE],
		"shoulder": [KEY_V],
		"weapon_1": [KEY_1],
		"weapon_2": [KEY_2],
		"weapon_3": [KEY_3],
		"weapon_4": [KEY_4],
		"weapon_5": [KEY_5],
	}
	for action in keys:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
		for k in keys[action]:
			var ev := InputEventKey.new()
			ev.physical_keycode = k
			InputMap.action_add_event(action, ev)
	for action in ["fire", "aim", "next_weapon", "prev_weapon"]:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
	if touch_mode:
		# every touch is also turned into a left click for the menus, so the
		# mouse buttons must not fire or aim: the on-screen controls drive them
		return
	var mouse := {"fire": MOUSE_BUTTON_LEFT, "aim": MOUSE_BUTTON_RIGHT}
	for action in mouse:
		var mb := InputEventMouseButton.new()
		mb.button_index = mouse[action]
		InputMap.action_add_event(action, mb)
	var wu := InputEventMouseButton.new()
	wu.button_index = MOUSE_BUTTON_WHEEL_UP
	InputMap.action_add_event("prev_weapon", wu)
	var wd := InputEventMouseButton.new()
	wd.button_index = MOUSE_BUTTON_WHEEL_DOWN
	InputMap.action_add_event("next_weapon", wd)


# ------------------------------------------------------------------ new game
func new_game() -> void:
	level = 1
	xp = 0
	skill_points = 0
	skills = {}
	for s in Data.SKILL_ORDER:
		skills[s] = 0
	money = 250
	owned = ["pistol", "rifle"]
	upgrades = {}
	mags = {}
	reserve = {}
	for w in Data.WEAPONS:
		upgrades[w] = 0
		mags[w] = 0
	mags["pistol"] = mag_size("pistol")
	mags["rifle"] = mag_size("rifle")
	for a in Data.AMMO:
		reserve[a] = 0
	reserve["9mm"] = 48
	reserve["556"] = 120
	medkits = 2
	grenades = 2
	armor = 50.0
	health = max_health()
	counters = {"kills": 0, "intel": 0, "caches": 0, "headshots": 0, "deaths": 0}
	flags = {}
	quests = {}
	quest_start = {}
	for q in Data.QUESTS:
		quests[q["id"]] = "locked"
	quests["m1"] = "available"
	quests["s1"] = "available"
	quests["s2"] = "available"
	tracked = ""
	play_time = 0.0
	has_saved_pos = false
	current_weapon = "rifle"


# ------------------------------------------------------------------ derived stats
func skill(id: String) -> int:
	return int(skills.get(id, 0))


func max_health() -> float:
	return 100.0 + 20.0 * skill("vit") + 4.0 * (level - 1)


func damage_mult() -> float:
	return 1.0 + 0.08 * skill("aim")


func spread_mult() -> float:
	return 1.0 - 0.09 * skill("aim")


func stamina_max() -> float:
	return 100.0 * (1.0 + 0.2 * skill("end"))


func speed_mult() -> float:
	return 1.0 + 0.04 * skill("end")


func reload_mult() -> float:
	return 1.0 / (1.0 + 0.12 * skill("log"))


func damage_taken_mult() -> float:
	var diff: int = int(settings.get("difficulty", 1))
	var d: float = [0.6, 1.0, 1.4][clampi(diff, 0, 2)]
	return d * (1.0 - 0.06 * skill("arm"))


func max_grenades() -> int:
	return 4 + skill("arm")


func ammo_max(ammo_type: String) -> int:
	var base: int = int(Data.AMMO[ammo_type]["max"])
	return int(base * (1.0 + 0.2 * skill("log")))


func weapon_damage(id: String) -> float:
	var w: Dictionary = Data.WEAPONS[id]
	return float(w["dmg"]) * (1.0 + 0.12 * int(upgrades.get(id, 0))) * damage_mult()


func mag_size(id: String) -> int:
	var w: Dictionary = Data.WEAPONS[id]
	var m: int = int(w["mag"])
	if m <= 1:
		return m
	return int(round(m * (1.0 + 0.2 * int(upgrades.get(id, 0)))))


func reload_time(id: String) -> float:
	var w: Dictionary = Data.WEAPONS[id]
	return float(w["reload"]) * reload_mult() * (1.0 - 0.08 * int(upgrades.get(id, 0)))


func xp_to_next() -> int:
	return int(100.0 * pow(float(level), 1.45))


# ------------------------------------------------------------------ progression
func add_xp(amount: int, reason: String = "") -> void:
	if amount <= 0:
		return
	xp += amount
	xp_gained.emit(amount, reason)
	while level < MAX_LEVEL and xp >= xp_to_next():
		xp -= xp_to_next()
		level += 1
		skill_points += 1
		health = max_health()
		leveled_up.emit(level)
	stats_changed.emit()


func add_money(amount: int) -> void:
	money += amount
	money_changed.emit(money, amount)
	stats_changed.emit()


func spend(amount: int) -> bool:
	if money < amount:
		return false
	money -= amount
	money_changed.emit(money, -amount)
	stats_changed.emit()
	return true


func raise_skill(id: String) -> bool:
	var sk: Dictionary = Data.SKILLS[id]
	if skill_points <= 0 or skill(id) >= int(sk["max"]):
		return false
	skills[id] = skill(id) + 1
	skill_points -= 1
	if id == "vit":
		health = minf(health + 20.0, max_health())
	stats_changed.emit()
	inventory_changed.emit()
	return true


func count(key: String, amount: int = 1) -> void:
	counters[key] = int(counters.get(key, 0)) + amount
	check_quests()


func set_flag(key: String, value: bool = true) -> void:
	flags[key] = value
	flag_set.emit(key)
	check_quests()


func has_flag(key: String) -> bool:
	return bool(flags.get(key, false))


# ------------------------------------------------------------------ inventory
func give_weapon(id: String) -> void:
	if not owned.has(id):
		owned.append(id)
		var ordered: Array = []
		for w in Data.WEAPON_ORDER:
			if owned.has(w):
				ordered.append(w)
		owned = ordered
		mags[id] = mag_size(id)
		var a: String = Data.WEAPONS[id]["ammo"]
		reserve[a] = mini(ammo_max(a), int(reserve.get(a, 0)) + int(Data.AMMO[a]["pack"]))
	inventory_changed.emit()


func add_ammo(ammo_type: String, amount: int) -> int:
	var before: int = int(reserve.get(ammo_type, 0))
	reserve[ammo_type] = mini(ammo_max(ammo_type), before + amount)
	inventory_changed.emit()
	return int(reserve[ammo_type]) - before


func buy(kind: String, id: String) -> bool:
	var price := price_of(kind, id)
	if price < 0:
		return false
	match kind:
		"weapon":
			if owned.has(id):
				return false
		"ammo":
			if int(reserve.get(id, 0)) >= ammo_max(id):
				return false
		"item":
			if id == "grenade" and grenades >= max_grenades():
				return false
			if id == "armor" and armor >= 100.0:
				return false
			if id == "medkit" and medkits >= 9:
				return false
		"upgrade":
			if not owned.has(id) or int(upgrades.get(id, 0)) >= 3:
				return false
	if not spend(price):
		return false
	match kind:
		"weapon":
			give_weapon(id)
		"ammo":
			add_ammo(id, int(Data.AMMO[id]["pack"]))
		"item":
			if id == "medkit":
				medkits += 1
			elif id == "grenade":
				grenades += 1
			elif id == "armor":
				armor = 100.0
		"upgrade":
			upgrades[id] = int(upgrades.get(id, 0)) + 1
	inventory_changed.emit()
	stats_changed.emit()
	return true


func price_of(kind: String, id: String) -> int:
	match kind:
		"weapon":
			return int(Data.WEAPONS[id]["price"])
		"ammo":
			return int(Data.AMMO[id]["price"])
		"item":
			return int(Data.ITEMS[id]["price"])
		"upgrade":
			return int(Data.WEAPONS[id]["upgrade_price"]) * (int(upgrades.get(id, 0)) + 1)
	return -1


# ------------------------------------------------------------------ quests
func quest_state(id: String) -> String:
	return String(quests.get(id, "locked"))


func accept_quest(id: String) -> void:
	if quest_state(id) != "available":
		return
	quests[id] = "active"
	var q: Dictionary = Data.quest(id)
	for o in q["objectives"]:
		if o.get("relative", false):
			quest_start[id + ":" + String(o["key"])] = int(counters.get(o["key"], 0))
	tracked = id
	notify.emit("MISI BARU: " + String(q["title"]), "quest")
	quests_changed.emit()
	check_quests()


func objective_progress(qid: String, o: Dictionary) -> Array:
	## Returns [current, target, done]
	match String(o["type"]):
		"zone":
			var z: String = o["zone"]
			var done: bool = has_flag("cleared_" + z)
			var alive: int = int(counters.get("alive_" + z, 0))
			var total: int = int(counters.get("total_" + z, 0))
			return [total - alive if not done else total, total, done]
		"flag":
			var f: bool = has_flag(String(o["key"]))
			return [1 if f else 0, 1, f]
		"count":
			var key: String = o["key"]
			var cur: int = int(counters.get(key, 0))
			if o.get("relative", false):
				cur -= int(quest_start.get(qid + ":" + key, 0))
			var target: int = int(o["target"])
			return [mini(cur, target), target, cur >= target]
	return [0, 1, false]


func check_quests() -> void:
	var changed := false
	for q in Data.QUESTS:
		var id: String = q["id"]
		if quest_state(id) != "active":
			continue
		var all_done := true
		for o in q["objectives"]:
			var p: Array = objective_progress(id, o)
			if not p[2]:
				all_done = false
		if all_done:
			quests[id] = "ready"
			changed = true
			notify.emit("MISI SELESAI: kembali ke " + String(Data.NPCS[q["giver"]]["name"]), "quest_ready")
	if changed:
		Audio.play_ui("objective")
	quests_changed.emit()


func turn_in(id: String) -> void:
	if quest_state(id) != "ready":
		return
	var q: Dictionary = Data.quest(id)
	quests[id] = "done"
	add_money(int(q["money"]))
	add_xp(int(q["xp"]), "Misi: " + String(q["title"]))
	var nxt: String = q.get("unlock", "")
	if nxt != "" and quest_state(nxt) == "locked":
		quests[nxt] = "available"
	if tracked == id:
		tracked = ""
		for qq in Data.QUESTS:
			if quest_state(qq["id"]) == "active":
				tracked = qq["id"]
				break
	quests_changed.emit()


func active_quests() -> Array:
	var out: Array = []
	for q in Data.QUESTS:
		var st := quest_state(q["id"])
		if st == "active" or st == "ready":
			out.append(q)
	return out


func tracked_quest() -> Dictionary:
	if tracked != "" and (quest_state(tracked) == "active" or quest_state(tracked) == "ready"):
		return Data.quest(tracked)
	var act := active_quests()
	if act.size() > 0:
		return act[0]
	return {}


func all_main_done() -> bool:
	return quest_state("m4") == "done"


# ------------------------------------------------------------------ save / load
func has_save() -> bool:
	return FileAccess.file_exists(SAVE_PATH)


func save_game(player_position: Vector3) -> bool:
	var d := {
		"version": 1,
		"level": level, "xp": xp, "skill_points": skill_points, "skills": skills, "money": money,
		"owned": owned, "upgrades": upgrades, "mags": mags, "reserve": reserve,
		"medkits": medkits, "grenades": grenades, "armor": armor, "health": health,
		"counters": counters, "flags": flags, "quests": quests, "quest_start": quest_start,
		"tracked": tracked, "play_time": play_time, "weapon": current_weapon,
		"pos": [player_position.x, player_position.y, player_position.z],
	}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(d, "\t"))
	f.close()
	return true


func load_game() -> bool:
	if not has_save():
		return false
	var f := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if f == null:
		return false
	var parsed: Variant = JSON.parse_string(f.get_as_text())
	f.close()
	if typeof(parsed) != TYPE_DICTIONARY:
		return false
	var d: Dictionary = parsed
	new_game()
	level = int(d.get("level", 1))
	xp = int(d.get("xp", 0))
	skill_points = int(d.get("skill_points", 0))
	var sk: Dictionary = d.get("skills", {})
	for s in sk:
		skills[s] = int(sk[s])
	money = int(d.get("money", 0))
	owned = []
	for w in d.get("owned", ["pistol", "rifle"]):
		if Data.WEAPONS.has(w):
			owned.append(String(w))
	var up: Dictionary = d.get("upgrades", {})
	for w in up:
		upgrades[w] = int(up[w])
	var mg: Dictionary = d.get("mags", {})
	for w in mg:
		mags[w] = int(mg[w])
	var rs: Dictionary = d.get("reserve", {})
	for a in rs:
		reserve[a] = int(rs[a])
	medkits = int(d.get("medkits", 0))
	grenades = int(d.get("grenades", 0))
	armor = float(d.get("armor", 0.0))
	health = float(d.get("health", 100.0))
	var c: Dictionary = d.get("counters", {})
	for k in c:
		counters[k] = int(c[k])
	var fl: Dictionary = d.get("flags", {})
	for k in fl:
		flags[k] = bool(fl[k])
	var qs: Dictionary = d.get("quests", {})
	for k in qs:
		quests[k] = String(qs[k])
	var qst: Dictionary = d.get("quest_start", {})
	for k in qst:
		quest_start[k] = int(qst[k])
	tracked = String(d.get("tracked", ""))
	play_time = float(d.get("play_time", 0.0))
	current_weapon = String(d.get("weapon", "rifle"))
	var p: Array = d.get("pos", [])
	if p.size() == 3:
		saved_pos = Vector3(float(p[0]), float(p[1]), float(p[2]))
		has_saved_pos = true
	return true


# ------------------------------------------------------------------ settings
func load_settings() -> void:
	var cf := ConfigFile.new()
	if cf.load(SETTINGS_PATH) == OK:
		for k in settings.keys():
			settings[k] = cf.get_value("settings", k, settings[k])
	if touch_mode:
		# phones offer 30 and 60 only: "follow the screen" would outrun the 60 Hz physics
		settings["fps_cap"] = mini(int(settings["fps_cap"]), 1)
	apply_settings()


func save_settings() -> void:
	var cf := ConfigFile.new()
	for k in settings.keys():
		cf.set_value("settings", k, settings[k])
	cf.save(SETTINGS_PATH)


func apply_settings() -> void:
	if not touch_mode:
		var fs: bool = bool(settings["fullscreen"])
		var mode := DisplayServer.window_get_mode()
		if fs and mode != DisplayServer.WINDOW_MODE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_FULLSCREEN)
		elif not fs and mode == DisplayServer.WINDOW_MODE_FULLSCREEN:
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	var root := get_tree().root if is_inside_tree() else null
	if root:
		var f := ui_scale()
		if not is_equal_approx(root.content_scale_factor, f):
			root.content_scale_factor = f
	if is_instance_valid(Audio):
		Audio.apply_volumes()
	_apply_fps_cap()
	settings_changed.emit()


func fps_cap() -> int:
	return int(FPS_CAPS[clampi(int(settings.get("fps_cap", 2)), 0, FPS_CAPS.size() - 1)])


func _apply_fps_cap() -> void:
	## The physics clock follows the cap: at 30 fps it ticks 30 times a second,
	## which halves the AI and physics work instead of running two ticks per frame.
	var cap := fps_cap()
	var ticks := 30 if cap == 30 else 60
	if Engine.physics_ticks_per_second != ticks:
		Engine.physics_ticks_per_second = ticks
	# a test run with a fixed time step must not also be held back to real time
	if not OS.get_cmdline_args().has("--fixed-fps"):
		Engine.max_fps = cap


func format_time(t: float) -> String:
	var s := int(t)
	return "%02d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]
