@tool
extends Node3D
## The same lamp banks drive the local spotlights and the strip-mesh light fill.

var _sources: Array[Dictionary] = []
var _lights: Array[SpotLight3D] = []
var lamp_faces := StandardMaterial3D.new()

func _init() -> void:
	lamp_faces.albedo_color = Color("d6d4c6")
	lamp_faces.emission_enabled = true
	lamp_faces.emission = Color("f5f4e3")
	lamp_faces.emission_energy_multiplier = 0.0

func add_bank(head: Vector3, target: Vector3, outward: Vector3, pit: bool) -> void:
	var along := 39.0 if pit else 66.0
	var across := 20.0 if pit else 39.0
	_sources.append({"target": target, "outward": outward, "along_squared": along * along,
		"across_squared": across * across, "pit": pit})
	if Engine.is_editor_hint():
		return
	var light := SpotLight3D.new()
	light.position = head
	light.light_color = Color("ffe6bf") if pit else Color("ebf4ff")
	light.spot_range = 46.0 if pit else 82.0
	light.spot_angle = 54.0 if pit else 60.0
	light.spot_attenuation = 0.9
	light.spot_angle_attenuation = 0.7
	light.visible = false
	add_child(light)
	light.look_at(to_global(target))
	_lights.append(light)

func set_intensity(intensity: float) -> void:
	lamp_faces.emission_energy_multiplier = 1.9 * intensity
	for i in range(_lights.size()):
		_lights[i].visible = intensity > 0.0
		_lights[i].light_energy = (2.6 if _sources[i].pit else 4.5) * intensity

func coverage(point: Vector3) -> Color:
	var oval := 0.0
	var pit := 0.0
	for source in _sources:
		var offset: Vector3 = (point - source.target) * Vector3(1, 0, 1)
		var distance_squared := offset.length_squared()
		if distance_squared >= source.along_squared:
			continue
		var cross_track: float = offset.dot(source.outward)
		var along_squared := maxf(0.0, distance_squared - cross_track * cross_track)
		var radius := sqrt(along_squared / float(source.along_squared)
			+ cross_track * cross_track / float(source.across_squared))
		var fill := 1.0 - smoothstep(0.18, 1.0, radius)
		if source.pit:
			pit += fill
		else:
			oval += fill
	return Color(minf(oval, 1.0), minf(pit, 1.0), 0.0)
