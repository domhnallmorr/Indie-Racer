extends MeshInstance3D
## One session-local cloud field for the sky, mirrors and depth-based shadows.
# Horizontal frequency, aspect ratio, coverage start and full opacity.
const PROFILES := {
	"atlanta": Vector4(2.4, 1.0, .54, .71),
	"chicagoland": Vector4(1.7, 1.41, .54, .72),
	"gateway": Vector4(3.0, 1.0, .63, .84),
	"homestead": Vector4(2.5, 1.0, .57, .76),
	"indianapolis": Vector4(2.5, 1.2, .525, .615),
	"kansas": Vector4(2.6, 1.58, .50, .77),
	"kentucky": Vector4(3.0, 1.0, .63, .84),
	"michigan": Vector4(2.3, 1.3, .54, .75),
	"mile_oval": Vector4(2.7, 1.1, .56, .76),
	"nashville": Vector4(3.0, 1.0, .63, .84),
	"phoenix": Vector4(1.8, 1.0, .6584, .7884),
	"pikes_peak": Vector4(3.2, 1.0, .64, .83),
	"richmond": Vector4(3.0, 1.0, .63, .84),
	"surfers_paradise": Vector4(2.1, 1.25, .55, .74),
	"texas": Vector4(2.8, 1.2, .58, .78),
}
var _sky: ShaderMaterial
var _shadow: ShaderMaterial
var _reflectors: Array[ShaderMaterial] = []
var _sun: DirectionalLight3D
var _wind := Vector2.ZERO
var _offset := Vector2.ZERO
var _age := 0.0

static func install(track: Node3D, world: WorldEnvironment, sun: DirectionalLight3D,
		track_id: String, session_seed: int, wind: Vector3) -> void:
	if not PROFILES.has(track_id) or world.environment == null or world.environment.sky == null:
		return
	# These skies are loaded from shared resources. Keep all other tracks' live
	# material references intact so their twilight scripts still drive the sky.
	if track_id in ["mile_oval", "michigan", "phoenix"]:
		world.environment = world.environment.duplicate()
		world.environment.sky = world.environment.sky.duplicate()
		world.environment.sky.sky_material = world.environment.sky.sky_material.duplicate()
	var sky := world.environment.sky
	if not sky.sky_material is ShaderMaterial:
		return
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	sky.process_mode = Sky.PROCESS_MODE_REALTIME
	var clouds = new()
	clouds.name = "CloudShadows"
	for surface in track.get_tree().get_nodes_in_group("cloud_reflectors"):
		if track.is_ancestor_of(surface):
			clouds._reflectors.append(surface.get_active_material(0))
	clouds._configure(sky.sky_material, sun, track_id, session_seed, wind)
	track.add_child(clouds)

func _configure(material: ShaderMaterial, sun: DirectionalLight3D, track_id: String,
		session_seed: int, wind: Vector3) -> void:
	_sky = material
	_sun = sun
	_wind = Vector2(wind.x, wind.z)
	_shadow = ShaderMaterial.new()
	_shadow.shader = preload("res://shared/materials/weather/cloud_shadow.gdshader")
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	mesh = quad
	material_override = _shadow
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	extra_cull_margin = 10000.0
	var rng := RandomNumberGenerator.new()
	var salt := "Indianapolis clouds" if track_id == "indianapolis" else track_id + " clouds"
	rng.seed = session_seed ^ int(salt.hash())
	var profile: Vector4 = PROFILES[track_id]
	var low := Vector4(rng.randf_range(-64,64), rng.randf_range(-64,64),
		rng.randf_range(-.075,.085), rng.randf_range(1.8,3.2) * profile.x / 2.5)
	var high := Vector4(rng.randf_range(-64,64), rng.randf_range(-64,64),
		rng.randf_range(-.09,.07), rng.randf_range(1.0,2.1))
	var stretch := Vector2(rng.randf_range(.85,1.55) * profile.y / 1.2, rng.randf_range(3.2,6.0))
	if track_id == "phoenix":
		low.z *= .55
		high.z -= .08
	if track_id in ["mile_oval", "michigan"]:
		_sky.set_shader_parameter("session_clouds", true)
	for target in [_sky, _shadow] + _reflectors:
		target.set_shader_parameter("low_clouds", low)
		target.set_shader_parameter("high_clouds", high)
		target.set_shader_parameter("cloud_stretch", stretch)
		target.set_shader_parameter("cloud_edges", Vector2(profile.z, profile.w))
		target.set_shader_parameter("prairie_banks", track_id == "kansas")
	_process(0.0)

func _process(delta: float) -> void:
	_offset += _wind * delta
	_age += delta
	var motion := Vector3(_offset.x, _offset.y, _age)
	_sky.set_shader_parameter("cloud_motion", motion)
	for reflector in _reflectors:
		reflector.set_shader_parameter("cloud_motion",motion)
	var sunward := _sun.global_basis.z
	var strength := smoothstep(.04, .30, sunward.y) * clampf(_sun.light_energy / .8, 0.0, 1.0)
	visible = _sun.is_visible_in_tree() and strength > .001
	if visible:
		_shadow.set_shader_parameter("cloud_motion", motion)
		_shadow.set_shader_parameter("shadow_strength", strength * .29)
		_shadow.set_shader_parameter("sun_slope", Vector2(sunward.x, sunward.z) / sunward.y)
