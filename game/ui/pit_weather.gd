extends PanelContainer

const SessionWind = preload("res://game/race/session_wind.gd")
const MAP_INK := Color("9ab8cd")
const WIND_INK := Color("ffc46e")
const FINISH_INK := Color("f0f3e5")

var circuit := PackedVector2Array()
var circuit_bounds := Rect2()
var start_finish := Vector2.ZERO
var airflow := Vector2.ZERO
var map: Control
var speed: Label
var source: Label

func _ready() -> void:
	var layout := HBoxContainer.new()
	layout.add_theme_constant_override("separation",24)
	add_child(layout)
	map = Control.new()
	map.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map.draw.connect(_draw_map)
	map.resized.connect(map.queue_redraw)
	layout.add_child(map)
	var readings := VBoxContainer.new()
	readings.custom_minimum_size.x = 205
	readings.alignment = BoxContainer.ALIGNMENT_CENTER
	readings.add_theme_constant_override("separation",8)
	layout.add_child(readings)
	_label(readings,"WIND SPEED",15,MAP_INK)
	speed = _label(readings,"",34,Color("f0f3e5"))
	_label(readings,"WIND FROM",15,MAP_INK)
	source = _label(readings,"",28,WIND_INK)

func load_circuit(path: String, north_heading_deg: float) -> void:
	if not FileAccess.file_exists(path):
		return
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data is not Dictionary:
		return
	var points: Array = data.get("reference_path", [])
	# Thin the reference line for the map while retaining the authored shape.
	var step := maxi(1, ceili(points.size() / 360.0))
	var rotation := -deg_to_rad(north_heading_deg)
	for index in range(0, points.size(), step):
		var point: Array = points[index]
		circuit.append(Vector2(point[0],point[2]).rotated(rotation))
	if circuit.size() > 2:
		var line: Array = data.get("start_finish_position",points[0])
		start_finish = Vector2(line[0],line[2]).rotated(rotation)
		circuit.append(circuit[0])
		circuit_bounds = Rect2(circuit[0],Vector2.ZERO)
		for point in circuit:
			circuit_bounds = circuit_bounds.expand(point)
	map.queue_redraw()

func show_wind(wind: SessionWind, track_basis: Basis, north_heading_deg: float) -> void:
	speed.text = "%.1f mph" % wind.speed_mph
	source.text = "Calm"
	airflow = Vector2.ZERO
	if not is_zero_approx(wind.speed_mph):
		var bearing := wind.source_bearing_deg()
		var compass: String = SessionWind.DIRECTIONS[roundi(bearing / 45.0) % SessionWind.DIRECTIONS.size()]
		source.text = "%s (%03d°)" % [compass,roundi(bearing) % 360]
		var local_wind := track_basis.inverse() * wind.world_mps
		airflow = Vector2(local_wind.x,local_wind.z).rotated(-deg_to_rad(north_heading_deg)).normalized()
	map.queue_redraw()

func _draw_map() -> void:
	var center := map.size * 0.5
	var font := get_theme_default_font()
	if circuit_bounds.has_area():
		var available := map.size - Vector2(70,54)
		var scale_factor := minf(available.x / circuit_bounds.size.x,available.y / circuit_bounds.size.y)
		var origin := center - circuit_bounds.get_center() * scale_factor
		var screen_points := PackedVector2Array()
		for point in circuit:
			screen_points.append(origin + point * scale_factor)
		map.draw_polyline(screen_points,Color("324e63"),10.0,true)
		map.draw_polyline(screen_points,MAP_INK,3.0,true)
		_draw_start_finish(origin + start_finish * scale_factor,font)
	map.draw_string(font,Vector2(12,21),"N",HORIZONTAL_ALIGNMENT_LEFT,-1,17,MAP_INK)
	map.draw_colored_polygon(PackedVector2Array([Vector2(18,26),Vector2(12,39),Vector2(24,39)]),MAP_INK)
	if airflow != Vector2.ZERO:
		var tip := center + airflow * 62.0
		var base := tip - airflow * 22.0
		var wing := airflow.orthogonal() * 12.0
		map.draw_line(center - airflow * 62.0,base,WIND_INK,6.0,true)
		map.draw_colored_polygon(PackedVector2Array([tip,base + wing,base - wing]),WIND_INK)

func _draw_start_finish(position: Vector2, font: Font) -> void:
	const LABEL := "START / FINISH"
	const FONT_SIZE := 14
	var width := font.get_string_size(LABEL,HORIZONTAL_ALIGNMENT_LEFT,-1,FONT_SIZE).x
	var label_x := clampf(position.x - width * 0.5,32.0,map.size.x - width - 8.0)
	var label_y := position.y - 12.0 if position.y < map.size.y * 0.5 else position.y + 23.0
	var baseline := Vector2(label_x,label_y)
	map.draw_circle(position,7.0,Color("151d25"),true,-1.0,true)
	map.draw_circle(position,4.5,FINISH_INK,true,-1.0,true)
	map.draw_string_outline(font,baseline,LABEL,HORIZONTAL_ALIGNMENT_LEFT,-1,FONT_SIZE,4,Color("151d25"))
	map.draw_string(font,baseline,LABEL,HORIZONTAL_ALIGNMENT_LEFT,-1,FONT_SIZE,FINISH_INK)

func _label(parent: Control, title: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = title
	label.add_theme_font_size_override("font_size",font_size)
	label.add_theme_color_override("font_color",color)
	parent.add_child(label)
	return label
