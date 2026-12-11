extends Control
## Brief race-control flag, drawn as a rippling cloth mesh in screen space.
enum Flag { GREEN, YELLOW, CHEQUERED }
const DURATION := 6.0
const COLUMNS := 32
const ROWS := 8
var flag := Flag.GREEN
var elapsed := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -148.0
	offset_right = 12.0
	offset_top = 20.0
	offset_bottom = 140.0
	scale = Vector2(0.8, 0.8)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	hide()
	set_process(false)

func configure(session: Node, race_control: Node) -> void:
	session.green_flag.connect(fly.bind(Flag.GREEN))
	session.checkered_flag.connect(fly.bind(Flag.CHEQUERED))
	session.finished.connect(func():
		if session.session_type != session.SessionType.RACE or not is_finite(session.checkered_time):
			fly(Flag.CHEQUERED))
	race_control.green_flag.connect(fly.bind(Flag.GREEN))
	race_control.yellow_out.connect(fly.bind(Flag.YELLOW))
	race_control.yellow_out_debris.connect(fly.bind(Flag.YELLOW))
	race_control.restart_cancelled.connect(fly.bind(Flag.YELLOW))

func fly(next_flag: Flag) -> void:
	flag = next_flag
	elapsed = 0.0
	modulate.a = 0.0
	show()
	set_process(true)
	queue_redraw()

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed >= DURATION:
		hide()
		set_process(false)
		return
	modulate.a = minf(clampf(elapsed / 0.18, 0.0, 1.0), clampf((DURATION - elapsed) / 0.55, 0.0, 1.0))
	queue_redraw()

func _cloth_point(u: float, v: float) -> Vector2:
	var wave := sin(u * TAU * 1.4 - elapsed * 10.0)
	return Vector2(22.0 + u * 120.0, 18.0 + v * 72.0 + wave * u * 10.0 + u * u * 5.0)

func _draw() -> void:
	# A subtle hand-wave swings the pole while ripples travel to the free edge.
	draw_set_transform_matrix(Transform2D(sin(elapsed * 5.0) * 0.06, Vector2(12.0, 112.0)) * Transform2D(0.0, Vector2(-12.0, -112.0)))
	draw_line(Vector2(22, 14), Vector2(22, 112), Color(0.02, 0.025, 0.03, 0.8), 7.0, true)
	draw_line(Vector2(22, 14), Vector2(22, 112), Color("c9d2db"), 3.0, true)
	for column in range(COLUMNS):
		var u := float(column) / COLUMNS
		var next_u := float(column + 1) / COLUMNS
		for row in range(ROWS):
			var v := float(row) / ROWS
			var next_v := float(row + 1) / ROWS
			var color := Color("25dc65") if flag == Flag.GREEN else Color("ffcf24")
			if flag == Flag.CHEQUERED:
				color = Color("f5f5ed") if (column / 4 + row) % 2 == 0 else Color("171b20")
			var shade := 0.84 + 0.16 * cos(u * TAU * 1.4 - elapsed * 10.0)
			color = Color(color.r * shade, color.g * shade, color.b * shade)
			draw_colored_polygon(PackedVector2Array([
				_cloth_point(u, v), _cloth_point(next_u, v),
				_cloth_point(next_u, next_v), _cloth_point(u, next_v),
			]), color)
	var outline := PackedVector2Array()
	for column in range(COLUMNS + 1):
		outline.append(_cloth_point(float(column) / COLUMNS, 0.0))
	for column in range(COLUMNS, -1, -1):
		outline.append(_cloth_point(float(column) / COLUMNS, 1.0))
	outline.append(_cloth_point(0.0, 0.0))
	draw_polyline(outline, Color(0.02, 0.025, 0.03, 0.85), 1.5, true)
