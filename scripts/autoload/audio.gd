extends Node
## Audio manager (autoload "Audio"): pooled 3D/2D sound effects, music with
## cross-fades, ambience loops and volume buses.

const DIR := "res://assets/audio/"
const SFX := [
	"pistol_shot", "rifle_shot", "rifle_shot2", "smg_shot", "shotgun_shot", "sniper_shot", "mg_shot",
	"cannon_shot", "rocket_launch", "reload", "shotgun_pump", "dry_fire", "weapon_switch", "pin_pull",
	"grenade_bounce", "explosion", "explosion2", "explosion_big", "distant_boom", "distant_boom2",
	"impact_dirt1", "impact_dirt2", "impact_dirt3", "impact_metal1", "impact_metal2", "impact_hard",
	"hit_flesh", "whiz", "step1", "step2", "step3", "step4", "body_fall", "heartbeat", "hurt", "medkit",
	"beep", "ui_click", "ui_hover", "ui_confirm", "ui_error", "pickup", "money", "levelup", "objective",
	"radio", "rocket_loop",
]
const LOOPS := ["amb_wind", "amb_battle", "fire_loop", "tank_engine", "music_menu", "music_combat",
	"sting_victory", "sting_defeat"]

var streams: Dictionary = {}
var _pool3d: Array[AudioStreamPlayer3D] = []
var _pool2d: Array[AudioStreamPlayer] = []
var _next3d := 0
var _next2d := 0
var _music_a: AudioStreamPlayer
var _music_b: AudioStreamPlayer
var _music_cur: AudioStreamPlayer
var _music_name := ""
var _amb_wind: AudioStreamPlayer
var _amb_battle: AudioStreamPlayer
var _heart: AudioStreamPlayer
var _tweens: Dictionary = {}


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_setup_buses()
	for n in SFX:
		var s: AudioStream = load(DIR + n + ".wav")
		if s:
			streams[n] = s
	for n in LOOPS:
		var s: AudioStream = load(DIR + n + ".ogg")
		if s:
			if n.begins_with("sting"):
				_set_loop(s, false)
			else:
				_set_loop(s, true)
			streams[n] = s
	if streams.has("rocket_loop"):
		_make_wav_loop(streams["rocket_loop"])
	if streams.has("heartbeat"):
		_make_wav_loop(streams["heartbeat"])
	for i in 40:
		var p := AudioStreamPlayer3D.new()
		p.bus = "SFX"
		p.attenuation_model = AudioStreamPlayer3D.ATTENUATION_INVERSE_DISTANCE
		p.max_polyphony = 1
		p.process_mode = Node.PROCESS_MODE_PAUSABLE
		add_child(p)
		_pool3d.append(p)
	for i in 16:
		var p2 := AudioStreamPlayer.new()
		p2.bus = "SFX"
		add_child(p2)
		_pool2d.append(p2)
	_music_a = _make_player("Music")
	_music_b = _make_player("Music")
	_amb_wind = _make_player("Ambience")
	_amb_battle = _make_player("Ambience")
	_heart = _make_player("SFX")
	if streams.has("heartbeat"):
		_heart.stream = streams["heartbeat"]
	apply_volumes()


func _make_player(bus: String) -> AudioStreamPlayer:
	var p := AudioStreamPlayer.new()
	p.bus = bus
	add_child(p)
	return p


func _set_loop(s: AudioStream, loop: bool) -> void:
	if s is AudioStreamOggVorbis:
		(s as AudioStreamOggVorbis).loop = loop


func _make_wav_loop(s: AudioStream) -> void:
	if s is AudioStreamWAV:
		var w := s as AudioStreamWAV
		w.loop_mode = AudioStreamWAV.LOOP_FORWARD
		w.loop_begin = 0
		w.loop_end = int(w.get_length() * w.mix_rate)


func _setup_buses() -> void:
	for b in ["Music", "SFX", "Ambience", "UI"]:
		if AudioServer.get_bus_index(b) == -1:
			AudioServer.add_bus()
			var idx := AudioServer.bus_count - 1
			AudioServer.set_bus_name(idx, b)
			AudioServer.set_bus_send(idx, "Master")
	# gentle limiter on master so explosions never clip
	var master := AudioServer.get_bus_index("Master")
	if AudioServer.get_bus_effect_count(master) == 0:
		var lim := AudioEffectHardLimiter.new()
		AudioServer.add_bus_effect(master, lim)


func apply_volumes() -> void:
	var s: Dictionary = GS.settings
	_set_bus_vol("Master", float(s["vol_master"]))
	_set_bus_vol("Music", float(s["vol_music"]))
	_set_bus_vol("SFX", float(s["vol_sfx"]))
	_set_bus_vol("Ambience", float(s["vol_sfx"]) * 0.8)
	_set_bus_vol("UI", float(s["vol_sfx"]))


func _set_bus_vol(bus: String, v: float) -> void:
	var i := AudioServer.get_bus_index(bus)
	if i >= 0:
		AudioServer.set_bus_volume_db(i, linear_to_db(maxf(v, 0.0001)))
		AudioServer.set_bus_mute(i, v <= 0.001)


# ------------------------------------------------------------------ effects
func play_3d(sound: String, pos: Vector3, volume_db: float = 0.0, pitch_var: float = 0.06,
		unit_size: float = 8.0, max_dist: float = 220.0) -> void:
	if not streams.has(sound):
		return
	var p := _pool3d[_next3d]
	_next3d = (_next3d + 1) % _pool3d.size()
	p.stop()
	p.stream = streams[sound]
	p.global_position = pos
	p.volume_db = volume_db
	p.unit_size = unit_size
	p.max_distance = max_dist
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play()


func play_2d(sound: String, volume_db: float = 0.0, pitch_var: float = 0.0, bus: String = "SFX") -> void:
	if not streams.has(sound):
		return
	var p := _pool2d[_next2d]
	_next2d = (_next2d + 1) % _pool2d.size()
	p.stop()
	p.stream = streams[sound]
	p.volume_db = volume_db
	p.bus = bus
	p.pitch_scale = 1.0 + randf_range(-pitch_var, pitch_var)
	p.play()


func play_ui(sound: String, volume_db: float = -4.0) -> void:
	play_2d(sound, volume_db, 0.0, "UI")


func make_loop_player(sound: String, parent: Node3D, volume_db: float = 0.0, unit_size: float = 6.0) -> AudioStreamPlayer3D:
	var p := AudioStreamPlayer3D.new()
	p.bus = "SFX"
	if streams.has(sound):
		p.stream = streams[sound]
	p.volume_db = volume_db
	p.unit_size = unit_size
	p.max_distance = 120.0
	p.autoplay = true
	parent.add_child(p)
	return p


# ------------------------------------------------------------------ music & ambience
func play_music(track: String, fade: float = 2.0, volume_db: float = 0.0) -> void:
	if track == _music_name:
		return
	_music_name = track
	var old := _music_cur
	var nxt := _music_b if _music_cur == _music_a else _music_a
	if track != "" and streams.has(track):
		nxt.stream = streams[track]
		nxt.volume_db = -40.0
		nxt.play()
		_fade(nxt, volume_db, fade)
	_music_cur = nxt if track != "" else null
	if old:
		_fade(old, -40.0, fade, true)


func play_sting(track: String) -> void:
	play_music("", 1.0)
	if streams.has(track):
		var p := _music_b if _music_cur == _music_a else _music_a
		p.stream = streams[track]
		p.volume_db = 0.0
		p.play()


func _fade(p: AudioStreamPlayer, to_db: float, dur: float, stop_after: bool = false) -> void:
	if _tweens.has(p) and is_instance_valid(_tweens[p]):
		(_tweens[p] as Tween).kill()
	var tw := create_tween()
	tw.tween_property(p, "volume_db", to_db, dur)
	if stop_after:
		tw.tween_callback(p.stop)
	_tweens[p] = tw


func start_ambience() -> void:
	if streams.has("amb_wind") and not _amb_wind.playing:
		_amb_wind.stream = streams["amb_wind"]
		_amb_wind.volume_db = -40.0
		_amb_wind.play()
		_fade(_amb_wind, -6.0, 3.0)
	if streams.has("amb_battle") and not _amb_battle.playing:
		_amb_battle.stream = streams["amb_battle"]
		_amb_battle.volume_db = -40.0
		_amb_battle.play()
		_fade(_amb_battle, -9.0, 3.0)


func set_battle_ambience(volume_db: float) -> void:
	if _amb_battle.playing:
		_fade(_amb_battle, volume_db, 4.0)


func stop_ambience() -> void:
	if _amb_wind.playing:
		_fade(_amb_wind, -40.0, 1.0, true)
	if _amb_battle.playing:
		_fade(_amb_battle, -40.0, 1.0, true)


func set_heartbeat(on: bool) -> void:
	if on and not _heart.playing:
		_heart.volume_db = -3.0
		_heart.play()
	elif not on and _heart.playing:
		_heart.stop()


func stop_all_sfx() -> void:
	for p in _pool3d:
		p.stop()
	_heart.stop()
