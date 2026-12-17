extends RefCounted
## Builds the WorldEnvironment (custom sky, fog, post-processing) and the sun,
## and applies graphics-quality presets.

const Mats = preload("res://scripts/gen/mats.gd")

const HORIZON := Color(0.85, 0.71, 0.55)
const ZENITH := Color(0.21, 0.33, 0.52)


static func build(parent: Node) -> Dictionary:
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	var e := Environment.new()
	e.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sm := ShaderMaterial.new()
	sm.shader = Mats.lite_shader("sky")
	sm.set_shader_parameter("noise_tex", Mats.tex("noise"))
	sm.set_shader_parameter("zenith_color", ZENITH)
	sm.set_shader_parameter("horizon_color", HORIZON)
	sky.sky_material = sm
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	if GS.lite_gfx:
		# phones: the (still) sky is turned into ambient light once, not every frame
		sky.radiance_size = Sky.RADIANCE_SIZE_128
		sky.process_mode = Sky.PROCESS_MODE_QUALITY
	e.sky = sky
	e.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e.ambient_light_sky_contribution = 1.0
	e.ambient_light_energy = 1.0
	e.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e.tonemap_mode = Environment.TONE_MAPPER_ACES
	e.tonemap_exposure = 0.95
	e.tonemap_white = 6.0
	e.glow_enabled = true
	e.glow_intensity = 0.55
	e.glow_strength = 1.0
	e.glow_bloom = 0.04
	e.glow_hdr_threshold = 1.1
	e.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	e.fog_enabled = true
	e.fog_light_color = Color(0.74, 0.67, 0.58)
	e.fog_light_energy = 1.0
	e.fog_sun_scatter = 0.06
	e.fog_density = 0.0013
	e.fog_aerial_perspective = 0.25
	e.fog_sky_affect = 0.25
	e.fog_height = 3.0
	e.fog_height_density = 0.01
	e.volumetric_fog_density = 0.0016
	e.volumetric_fog_albedo = Color(0.95, 0.88, 0.78)
	e.volumetric_fog_anisotropy = 0.5
	e.volumetric_fog_length = 110.0
	e.volumetric_fog_ambient_inject = 0.2
	e.volumetric_fog_sky_affect = 0.0
	e.ssao_radius = 1.6
	e.ssao_intensity = 2.0
	e.ssao_power = 1.6
	e.ssao_detail = 0.6
	e.ssao_light_affect = 0.15
	e.ssr_max_steps = 48
	e.ssr_fade_in = 0.15
	e.ssr_fade_out = 2.5
	e.ssr_depth_tolerance = 0.3
	e.adjustment_enabled = true
	e.adjustment_brightness = 1.0
	e.adjustment_contrast = 1.07
	e.adjustment_saturation = 0.94
	we.environment = e
	parent.add_child(we)

	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	var dir := Vector3(0.82, -0.40, 0.32).normalized()
	sun.transform = Transform3D(Basis.looking_at(dir, Vector3.UP), Vector3.ZERO)
	sun.light_color = Color(1.0, 0.86, 0.69)
	sun.light_energy = 1.75
	sun.light_angular_distance = 0.6
	sun.shadow_enabled = true
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
	sun.shadow_blur = 1.0
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 150.0
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_fade_start = 0.85
	sun.light_volumetric_fog_energy = 0.6
	parent.add_child(sun)
	return {"world_env": we, "env": e, "sun": sun}


## quality: 0 = rendah, 1 = sedang, 2 = tinggi, 3 = ultra
## On phones (Mobile or Compatibility renderer) the screen-space effects and
## SDFGI do not exist, so the presets trade them for render scale, shadow
## size and distance instead.
static func apply_quality(e: Environment, sun: DirectionalLight3D, viewport: Viewport, quality: int) -> void:
	quality = clampi(quality, 0, 3)
	var full := RenderingServer.get_current_rendering_method() == "forward_plus"
	e.ssao_enabled = full and quality >= 1
	e.volumetric_fog_enabled = full and quality >= 2
	e.ssr_enabled = full and quality >= 2
	e.ssil_enabled = full and quality >= 3
	e.sdfgi_enabled = full and quality >= 3
	if e.sdfgi_enabled:
		e.sdfgi_cascades = 4
		e.sdfgi_min_cell_size = 0.3
		e.sdfgi_use_occlusion = true
		e.sdfgi_energy = 0.9
	e.glow_enabled = quality >= 1
	sun.light_angular_distance = 0.0 if quality <= 1 or not full else 0.6
	if full:
		sun.directional_shadow_max_distance = [70.0, 110.0, 150.0, 200.0][quality]
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if quality == 0 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		RenderingServer.directional_shadow_atlas_set_size([2048, 4096, 4096, 8192][quality], true)
		RenderingServer.directional_soft_shadow_filter_set_quality([1, 2, 3, 4][quality])
	else:
		sun.directional_shadow_max_distance = [40.0, 65.0, 100.0, 140.0][quality]
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if quality <= 2 else DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
		RenderingServer.directional_shadow_atlas_set_size([1024, 2048, 2048, 4096][quality], true)
		RenderingServer.directional_soft_shadow_filter_set_quality([0, 1, 1, 2][quality])
	if viewport:
		viewport.msaa_3d = Viewport.MSAA_DISABLED
		if full:
			viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if quality <= 1 else Viewport.SCREEN_SPACE_AA_DISABLED
			viewport.use_taa = quality >= 2
			viewport.scaling_3d_scale = 0.8 if quality == 0 else 1.0
			viewport.mesh_lod_threshold = [4.0, 2.0, 1.0, 0.75][quality]
		else:
			# phones: render the 3D view below native resolution; from Sedang up FXAA
			# hides the steps (on Rendah the upscale already softens them)
			viewport.use_taa = false
			viewport.screen_space_aa = Viewport.SCREEN_SPACE_AA_FXAA if quality >= 1 else Viewport.SCREEN_SPACE_AA_DISABLED
			viewport.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
			viewport.scaling_3d_scale = [0.62, 0.75, 0.88, 1.0][quality]
			viewport.mesh_lod_threshold = [6.0, 4.0, 2.0, 1.0][quality]
