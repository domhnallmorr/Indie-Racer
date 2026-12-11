@tool
extends Node3D
## Lamp heads light nearby cars and structures. The strip meshes also sample
## the coverage so the whole oval stays lit with Compatibility's light budget.

const OVAL_POLES := 24
const OVAL_POLE_HEIGHT := 29.0
const PIT_POLE_HEIGHT := 12.0

var sources: Array[Dictionary] = []
var lamp_faces := StandardMaterial3D.new()
var _lights: Array[SpotLight3D] = []
var _garage_lights: Array[OmniLight3D] = []
var _halos: Array[Sprite3D] = []

func prepare(rows: Array, pit_boxes: Array) -> void:
	lamp_faces.albedo_color = Color("b0b4b1")
	lamp_faces.emission_enabled = true
	lamp_faces.emission = Color("fff3dc")
	lamp_faces.emission_energy_multiplier = 0.0
	var falloff := Gradient.new()
	falloff.offsets = PackedFloat32Array([0.0, 0.24, 0.61, 1.0])
	falloff.colors = PackedColorArray([Color(1, 0.97, 0.87, 0.44), Color(1, 0.88, 0.70, 0.16),
		Color(1, 0.82, 0.58, 0.05), Color(1, 0.82, 0.58, 0)])
	var halo := GradientTexture2D.new()
	halo.width = 64
	halo.height = 64
	halo.fill = GradientTexture2D.FILL_RADIAL
	halo.fill_from = Vector2(0.5, 0.5)
	halo.fill_to = Vector2(1.0, 0.5)
	halo.gradient = falloff
	var stations := PackedFloat32Array([0.0])
	for i in range(1, rows.size()):
		var offset := _point(rows[i][0]) - _point(rows[i - 1][0])
		stations.append(stations[-1] + Vector2(offset.x, offset.z).length())
	for i in range(OVAL_POLES):
		var station := stations[-1] * (i + 0.5) / OVAL_POLES
		var next := stations.bsearch(station)
		var weight := inverse_lerp(stations[next - 1], stations[next], station)
		var wall := _point(rows[next - 1][0]).lerp(_point(rows[next][0]), weight)
		var edge := _point(rows[next - 1][1]).lerp(_point(rows[next][1]), weight)
		var outward := ((wall - edge) * Vector3(1, 0, 1)).normalized()
		var base := wall + outward * 7.5
		base.y = -0.10
		var target := edge - outward * 12.0
		target.y -= 2.0
		_add_source(base, outward, target, OVAL_POLE_HEIGHT, false)
	# The roster-sized bays are roughly twice as far apart as the source stalls.
	for i in range(1, pit_boxes.size(), 2):
		var box: Dictionary = pit_boxes[i]
		var outward := Basis(Vector3.UP, deg_to_rad(box.heading_deg)).x
		var target := _point(box.position) + outward * 2.0
		var base := _point(box.position) - outward * 10.0
		base.y = 0.12
		_add_source(base, -outward, target, PIT_POLE_HEIGHT, true)
	for source in sources:
		var glow := Sprite3D.new()
		glow.texture = halo
		glow.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		glow.pixel_size = 0.044 if source.pit else 0.087
		glow.position = source.head
		glow.position += (Vector3(source.target)-glow.position).normalized()*0.72
		if not source.pit:
			glow.position.y += 0.43
		glow.visible = false
		add_child(glow)
		_halos.append(glow)
	if not Engine.is_editor_hint():
		for position_ in [Vector3(-162,4,-43),Vector3(-132,3.8,18),Vector3(83,3.8,10),
			Vector3(110,3.8,10),Vector3(134,3.8,10),Vector3(54,4.7,-28)]:
			var light := OmniLight3D.new()
			light.position = position_
			light.light_color = Color("ffe6bb")
			light.omni_range = 12.0
			light.visible = false
			add_child(light)
			_garage_lights.append(light)

func _point(coordinates: Array) -> Vector3:
	return Vector3(coordinates[0], coordinates[1], coordinates[2])

func _add_source(base: Vector3, outward: Vector3, target: Vector3, height: float, pit: bool) -> void:
	var head := base + Vector3.UP * height
	sources.append({"base": base, "head": head, "outward": outward, "target": target, "pit": pit})
	if Engine.is_editor_hint():
		return
	var light := SpotLight3D.new()
	light.position = head
	light.light_color = Color("ffe6be") if pit else Color("e6efff")
	light.spot_range = 36.0 if pit else 66.0
	light.spot_angle = 59.0 if pit else 51.0
	light.spot_attenuation = 0.8
	light.spot_angle_attenuation = 0.65
	light.visible = false
	add_child(light)
	light.look_at(to_global(target))
	_lights.append(light)

func set_intensity(intensity: float) -> void:
	lamp_faces.emission_energy_multiplier = 1.65 * intensity
	for i in range(_lights.size()):
		_lights[i].visible = intensity > 0.0
		_lights[i].light_energy = (2.4 if sources[i].pit else 4.4) * intensity
	for light in _garage_lights:
		light.visible = intensity > 0.0
		light.light_energy = 1.55 * intensity
	for glow in _halos:
		glow.visible = intensity > 0.0
		glow.modulate.a = intensity

func coverage(point: Vector3) -> Color:
	var oval := 0.0
	var pit := 0.0
	for source in sources:
		var offset: Vector3 = (point - source.target) * Vector3(1, 0, 1)
		var distance_squared := offset.length_squared()
		var along_radius := 26.0 if source.pit else 37.5
		if distance_squared >= along_radius * along_radius:
			continue
		var depth: float = offset.dot(source.outward)
		var along_squared := maxf(0.0, distance_squared - depth * depth)
		var across_radius := 21.0 if source.pit else 34.0
		var radius := sqrt(along_squared / (along_radius * along_radius)
			+ depth * depth / (across_radius * across_radius))
		if source.pit:
			pit += 1.0 - smoothstep(0.10, 1.0, radius)
		else:
			oval += 1.65 * (1.0 - smoothstep(0.08, 1.0, radius))
	# Keep peaks above 1.0 through the mesh's normalized vertex color channels.
	return Color(minf(oval, 1.0), minf(pit, 1.0), clampf(oval - 1.0, 0.0, 0.65))
