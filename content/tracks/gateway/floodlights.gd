@tool
extends Node3D
## Each lamp bank contributes a local light and a continuous wash for the strip meshes.

var lamp_faces := StandardMaterial3D.new()
var _sources: Array[Dictionary] = []
var _lights: Array[SpotLight3D] = []

func _init() -> void:
	lamp_faces.albedo_color = Color("d6d4c6")
	lamp_faces.emission_enabled = true
	lamp_faces.emission = Color("fff3de")
	lamp_faces.emission_energy_multiplier = 0.0

func add_bank(head: Vector3, target: Vector3, outward: Vector3, pit: bool) -> void:
	_sources.append({"target": Vector2(target.x, target.z), "outward": Vector2(outward.x, outward.z), "pit": pit})
	if Engine.is_editor_hint():
		return
	var light := SpotLight3D.new()
	light.position = head
	light.light_color = Color("ffe8c8") if pit else Color("e9efff")
	light.spot_range = 42.0 if pit else 72.0
	light.spot_angle = 51.0 if pit else 48.0
	light.spot_attenuation = 0.8
	light.spot_angle_attenuation = 0.7
	light.visible = false
	add_child(light)
	light.look_at(to_global(target))
	_lights.append(light)

func set_intensity(intensity: float) -> void:
	lamp_faces.emission_energy_multiplier = intensity * 2.3
	for i in range(_lights.size()):
		var light := _lights[i]
		light.visible = intensity > 0.0
		light.light_energy = intensity * (2.1 if _sources[i].pit else 2.9)

func coverage(point: Vector3) -> Color:
	var planar := Vector2(point.x, point.z)
	var oval := 0.0
	var pit := 0.0
	for source in _sources:
		var offset: Vector2 = planar - source.target
		var distance := offset.length_squared()
		var radius := 30.0 if source.pit else 49.0
		if distance >= radius * radius:
			continue
		var across := offset.dot(source.outward)
		var across_radius := 17.0 if source.pit else 27.0
		var attenuation := (distance - across * across) / (radius * radius) + pow(across / across_radius, 2.0)
		var energy := 1.0 - smoothstep(0.10, 1.0, attenuation)
		if source.pit:
			pit += energy
		else:
			oval += energy
	return Color(clampf(oval, 0.0, 1.0), clampf(pit, 0.0, 1.0), 0.0)
