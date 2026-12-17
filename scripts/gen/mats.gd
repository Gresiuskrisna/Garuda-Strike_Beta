extends RefCounted
## Material library. Every material is created once and cached.

const TEX := "res://assets/textures/"
const SH := "res://shaders/"

static var _cache: Dictionary = {}


static func tex(name: String) -> Texture2D:
	var key := "tex:" + name
	if not _cache.has(key):
		_cache[key] = load(TEX + name + ".png")
	return _cache[key]


static func shader(name: String) -> Shader:
	var key := "sh:" + name
	if not _cache.has(key):
		_cache[key] = load(SH + name + ".gdshader")
	return _cache[key]


static func shader_variant(name: String, defines: Array) -> Shader:
	## The same shader file compiled with extra #defines (e.g. LITE for phones).
	var key := "sh:" + name + ":" + ",".join(defines)
	if not _cache.has(key):
		var code := shader(name).code
		var nl := code.find("\n")
		var head := ""
		for d in defines:
			head += "#define %s\n" % d
		var sh := Shader.new()
		sh.code = code.substr(0, nl + 1) + head + code.substr(nl + 1)
		_cache[key] = sh
	return _cache[key]


static func lite_shader(name: String) -> Shader:
	## The phone build of a shader when the light graphics path is on.
	return shader_variant(name, ["LITE"]) if GS.lite_gfx else shader(name)


static func _tri(key: String, albedo: String, normal: String, scale: float, tint: Color = Color.WHITE,
		rough: float = 0.9, metallic: float = 0.0, nstr: float = 1.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	if albedo != "":
		m.albedo_texture = tex(albedo)
	m.albedo_color = tint
	if normal != "":
		m.normal_enabled = true
		m.normal_texture = tex(normal)
		m.normal_scale = nstr
	m.roughness = rough
	m.metallic = metallic
	m.uv1_triplanar = true
	m.uv1_world_triplanar = true
	m.uv1_triplanar_sharpness = 4.0
	m.uv1_scale = Vector3.ONE * scale
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_cache[key] = m
	return m


static func _flat(key: String, color: Color, rough: float = 0.8, metallic: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = rough
	m.metallic = metallic
	_cache[key] = m
	return m


static func get_mat(id: String) -> Material:
	if _cache.has("m:" + id):
		return _cache["m:" + id]
	var m: Material
	match id:
		"concrete":
			m = _tri("m:" + id, "concrete_albedo", "concrete_normal", 0.22, Color(0.95, 0.94, 0.9), 0.92)
		"concrete_dark":
			m = _tri("m:" + id, "concrete_albedo", "concrete_normal", 0.22, Color(0.55, 0.55, 0.53), 0.92)
		"plaster":
			m = _tri("m:" + id, "plaster_albedo", "plaster_normal", 0.2, Color.WHITE, 0.95)
		"plaster_tint":
			m = _tri("m:" + id, "plaster_albedo", "plaster_normal", 0.2, Color(0.92, 0.86, 0.75), 0.95)
		"wood":
			m = _tri("m:" + id, "wood_albedo", "wood_normal", 0.5, Color.WHITE, 0.85)
		"wood_dark":
			m = _tri("m:" + id, "wood_albedo", "wood_normal", 0.5, Color(0.55, 0.5, 0.45), 0.85)
		"crate":
			m = _tri("m:" + id, "wood_albedo", "wood_normal", 1.1, Color(0.62, 0.68, 0.45), 0.8)
		"roof":
			m = _tri("m:" + id, "roof_albedo", "roof_normal", 0.35, Color.WHITE, 0.8)
		"rock":
			m = _tri("m:" + id, "rock_albedo", "rock_normal", 0.18, Color(0.92, 0.9, 0.87), 0.9, 0.0, 1.2)
		"rock_dark":
			m = _tri("m:" + id, "rock_albedo", "rock_normal", 0.18, Color(0.62, 0.6, 0.58), 0.9, 0.0, 1.2)
		"metal_olive":
			m = _tri("m:" + id, "concrete_albedo", "", 0.6, Color(0.36, 0.40, 0.25), 0.55, 0.35)
		"metal_grey":
			m = _tri("m:" + id, "concrete_albedo", "", 0.6, Color(0.32, 0.33, 0.33), 0.5, 0.4)
		"metal_dark":
			m = _tri("m:" + id, "concrete_albedo", "", 0.8, Color(0.16, 0.16, 0.17), 0.45, 0.6)
		"metal_rust":
			m = _tri("m:" + id, "rock_albedo", "", 0.5, Color(0.62, 0.38, 0.24), 0.8, 0.3)
		"metal_burnt":
			m = _tri("m:" + id, "rock_albedo", "rock_normal", 0.4, Color(0.17, 0.15, 0.14), 0.95, 0.2)
		"metal_red":
			m = _tri("m:" + id, "concrete_albedo", "", 0.6, Color(0.62, 0.12, 0.08), 0.5, 0.3)
		"metal_white":
			m = _tri("m:" + id, "concrete_albedo", "", 0.6, Color(0.85, 0.85, 0.82), 0.5, 0.3)
		"metal_green_drum":
			m = _tri("m:" + id, "concrete_albedo", "", 0.6, Color(0.24, 0.32, 0.2), 0.55, 0.4)
		"canvas", "canvas_dark":
			var cm := _tri("m:" + id, "concrete_albedo", "fabric_normal", 0.9,
				Color(0.48, 0.48, 0.34) if id == "canvas" else Color(0.3, 0.32, 0.24), 0.95, 0.0, 0.6)
			# thin cloth: sunlight shines through to the underside
			cm.backlight_enabled = true
			cm.backlight = Color(0.5, 0.48, 0.34) if id == "canvas" else Color(0.34, 0.36, 0.26)
			m = cm
		"sandbag":
			m = _tri("m:" + id, "plaster_albedo", "fabric_normal", 1.4, Color(0.78, 0.7, 0.55), 0.98, 0.0, 0.8)
		"hesco":
			m = _tri("m:" + id, "plaster_albedo", "fabric_normal", 0.8, Color(0.62, 0.57, 0.44), 0.97, 0.0, 1.0)
		"dirt":
			m = _tri("m:" + id, "dirt_albedo", "dirt_normal", 0.3, Color(0.9, 0.88, 0.85), 0.97)
		"tread":
			m = _tri("m:" + id, "tread_albedo", "tread_normal", 1.0, Color.WHITE, 0.6, 0.6)
		"tire":
			m = _flat("m:" + id, Color(0.06, 0.06, 0.06), 0.85)
		"glass":
			var g := _flat("m:" + id, Color(0.08, 0.1, 0.12), 0.05, 0.5)
			m = g
		"paper":
			var p := StandardMaterial3D.new()
			p.albedo_texture = tex("intel_paper")
			p.roughness = 0.9
			m = p
		"red_folder":
			m = _flat("m:" + id, Color(0.55, 0.08, 0.06), 0.7)
		"wire":
			m = _flat("m:" + id, Color(0.22, 0.2, 0.18), 0.5, 0.7)
		"black":
			m = _flat("m:" + id, Color(0.04, 0.04, 0.04), 0.7)
		"lamp":
			var lm := StandardMaterial3D.new()
			lm.albedo_color = Color(1.0, 0.9, 0.7)
			lm.emission_enabled = true
			lm.emission = Color(1.0, 0.85, 0.6)
			lm.emission_energy_multiplier = 4.0
			m = lm
		"red_light":
			var rl := StandardMaterial3D.new()
			rl.albedo_color = Color(1.0, 0.1, 0.05)
			rl.emission_enabled = true
			rl.emission = Color(1.0, 0.1, 0.05)
			rl.emission_energy_multiplier = 8.0
			m = rl
		"helipad":
			m = _tri("m:" + id, "concrete_albedo", "concrete_normal", 0.3, Color(0.42, 0.42, 0.4), 0.9)
		"paint_white":
			m = _flat("m:" + id, Color(0.88, 0.86, 0.8), 0.8)
		"paint_yellow":
			m = _flat("m:" + id, Color(0.85, 0.65, 0.1), 0.7)
		"bark":
			var b := StandardMaterial3D.new()
			b.albedo_texture = tex("bark_albedo")
			b.normal_enabled = true
			b.normal_texture = tex("bark_normal")
			b.roughness = 0.95
			b.uv1_scale = Vector3(0.7, 0.35, 1.0)
			b.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			m = b
		"pickup_glow":
			var pg := StandardMaterial3D.new()
			pg.albedo_color = Color(1.0, 0.85, 0.3)
			pg.emission_enabled = true
			pg.emission = Color(1.0, 0.75, 0.2)
			pg.emission_energy_multiplier = 1.5
			m = pg
		_:
			m = _flat("m:" + id, Color(1, 0, 1))
	_cache["m:" + id] = m
	return m


static func foliage(kind: String) -> ShaderMaterial:
	var key := "fol:" + kind
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = lite_shader("foliage")
	m.set_shader_parameter("albedo_tex", tex("pine" if kind == "pine" else "leaves"))
	m.set_shader_parameter("noise_tex", tex("noise"))
	if kind == "pine":
		m.set_shader_parameter("tint", Color(0.85, 0.95, 0.85))
	elif kind == "bush":
		m.set_shader_parameter("tint", Color(0.85, 0.9, 0.7))
		m.set_shader_parameter("wind", 0.6)
	elif kind == "dry":
		m.set_shader_parameter("tint", Color(1.25, 1.05, 0.6))
	else:
		m.set_shader_parameter("tint", Color(0.95, 1.0, 0.85))
	_cache[key] = m
	return m


static func grass() -> ShaderMaterial:
	if _cache.has("grass"):
		return _cache["grass"]
	var m := ShaderMaterial.new()
	m.shader = shader("grass")
	m.set_shader_parameter("noise_tex", tex("noise"))
	_cache["grass"] = m
	return m


static func terrain(water_level: float) -> ShaderMaterial:
	if _cache.has("terrain"):
		return _cache["terrain"]
	var m := ShaderMaterial.new()
	m.shader = lite_shader("terrain")
	for n in ["grass", "dirt", "rock"]:
		m.set_shader_parameter(n + "_albedo", tex(n + "_albedo"))
		m.set_shader_parameter(n + "_normal", tex(n + "_normal"))
	m.set_shader_parameter("noise_tex", tex("noise"))
	m.set_shader_parameter("water_level", water_level)
	_cache["terrain"] = m
	return m


static func water() -> ShaderMaterial:
	if _cache.has("water"):
		return _cache["water"]
	var m := ShaderMaterial.new()
	m.shader = lite_shader("water")
	m.set_shader_parameter("normal_tex", tex("water_normal"))
	m.set_shader_parameter("noise_tex", tex("noise"))
	_cache["water"] = m
	return m


static func flag(faction: String) -> ShaderMaterial:
	var key := "flag:" + faction
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = shader("flag")
	m.set_shader_parameter("flag_tex", tex("flag_garuda" if faction == "garuda" else "flag_legion"))
	m.set_shader_parameter("width", 2.4)
	_cache[key] = m
	return m


## Soldier material per team. Each soldier gets its own instance so hits can flash.
static func soldier(team: int, variant: String = "") -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader("soldier")
	m.set_shader_parameter("noise_tex", tex("noise"))
	m.set_shader_parameter("fabric_normal", tex("fabric_normal"))
	if team == 0:
		m.set_shader_parameter("camo1", Color(0.33, 0.37, 0.22))
		m.set_shader_parameter("camo2", Color(0.2, 0.25, 0.14))
		m.set_shader_parameter("camo3", Color(0.4, 0.32, 0.21))
		m.set_shader_parameter("camo4", Color(0.11, 0.12, 0.09))
		m.set_shader_parameter("vest_color", Color(0.3, 0.32, 0.21))
		m.set_shader_parameter("helmet_color", Color(0.29, 0.32, 0.21))
		m.set_shader_parameter("accent_color", Color(0.85, 0.66, 0.2))
		m.set_shader_parameter("webbing_color", Color(0.22, 0.23, 0.16))
	else:
		m.set_shader_parameter("camo1", Color(0.36, 0.36, 0.37))
		m.set_shader_parameter("camo2", Color(0.22, 0.22, 0.24))
		m.set_shader_parameter("camo3", Color(0.47, 0.46, 0.45))
		m.set_shader_parameter("camo4", Color(0.1, 0.1, 0.11))
		m.set_shader_parameter("vest_color", Color(0.12, 0.12, 0.13))
		m.set_shader_parameter("helmet_color", Color(0.18, 0.18, 0.19))
		m.set_shader_parameter("accent_color", Color(0.65, 0.08, 0.06))
		m.set_shader_parameter("webbing_color", Color(0.1, 0.1, 0.1))
		if variant == "officer" or variant == "colonel":
			m.set_shader_parameter("camo1", Color(0.2, 0.21, 0.22))
			m.set_shader_parameter("camo2", Color(0.17, 0.17, 0.18))
			m.set_shader_parameter("camo3", Color(0.24, 0.24, 0.25))
			m.set_shader_parameter("camo4", Color(0.12, 0.12, 0.13))
	var skins := [Color(0.58, 0.43, 0.34), Color(0.48, 0.35, 0.27), Color(0.66, 0.5, 0.4), Color(0.42, 0.3, 0.23)]
	m.set_shader_parameter("skin_color", skins[randi() % skins.size()])
	return m
