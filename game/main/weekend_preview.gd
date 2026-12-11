extends PanelContainer

const METRES_PER_MILE := 1609.344

@onready var summary: RichTextLabel = %SetupSummary
@onready var photo: TextureRect = %TrackPhoto
@onready var track_name: Label = %TrackName
@onready var track_length: Label = %TrackLength
@onready var circuit_map: Control = %CircuitMap

var track_path := ""
var circuit := PackedVector2Array()
var circuit_bounds := Rect2()
var start_finish := Vector2.ZERO

func _ready() -> void:
	circuit_map.draw.connect(_draw_circuit)
	circuit_map.resized.connect(circuit_map.queue_redraw)

func set_main_menu(showing_main_menu: bool) -> void:
	$Stack/Header/Brand.visible = not showing_main_menu
	$Stack/Header/Divider.visible = not showing_main_menu
	var heading: Label = $Stack/Header/Heading
	heading.text = "INDIE RACER" if showing_main_menu else "RACE WEEKEND"
	heading.offset_left = 15.0 if showing_main_menu else 136.0
	heading.add_theme_font_size_override("font_size", 28 if showing_main_menu else 23)

func show_track(metadata: Dictionary, display_name: String) -> void:
	track_name.text = display_name
	var length_m := float(metadata.get("length_m", 0.0))
	track_length.text = "%.2f MI" % (length_m / METRES_PER_MILE) if length_m > 0.0 else ""
	var package_path := str(metadata.get("package_path", ""))
	if package_path == track_path:
		return
	track_path = package_path
	photo.texture = null
	if not track_path.is_empty():
		var image_path := track_path.path_join("weekend_preview.webp")
		if ResourceLoader.exists(image_path, "Texture2D"):
			photo.texture = load(image_path)
	_load_circuit()

func _load_circuit() -> void:
	circuit.clear()
	var path := track_path.path_join("ai/reference_paths.json")
	if FileAccess.file_exists(path):
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
		if data is Dictionary:
			var points: Array = data.get("reference_path", [])
			# The reference line is sampled roughly every two metres. Thin it for the inset.
			var step := maxi(1, ceili(points.size() / 360.0))
			for index in range(0, points.size(), step):
				var point: Array = points[index]
				circuit.append(Vector2(point[0], point[2]))
			if not circuit.is_empty():
				circuit.append(circuit[0])
				circuit_bounds = Rect2(circuit[0], Vector2.ZERO)
				for point in circuit:
					circuit_bounds = circuit_bounds.expand(point)
				var line: Array = data.get("start_finish_position", points[0])
				start_finish = Vector2(line[0], line[2])
	%MapFrame.visible = circuit.size() > 2
	circuit_map.queue_redraw()

func _draw_circuit() -> void:
	if circuit.size() < 3 or not circuit_bounds.has_area():
		return
	var available := circuit_map.size - Vector2(18, 14)
	var scale_factor := minf(available.x / circuit_bounds.size.x, available.y / circuit_bounds.size.y)
	var origin := (circuit_map.size - circuit_bounds.size * scale_factor) * 0.5
	var screen_points := PackedVector2Array()
	for point in circuit:
		screen_points.append(origin + (point - circuit_bounds.position) * scale_factor)
	circuit_map.draw_polyline(screen_points, Color("#89b5d8"), 2.25, true)
	var marker := origin + (start_finish - circuit_bounds.position) * scale_factor
	circuit_map.draw_circle(marker, 3.5, Color("#ffb358"), true, -1.0, true)
