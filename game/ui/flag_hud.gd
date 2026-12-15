extends "res://game/ui/broadcast_panel.gd"
## Brief race-control flag aligned with the top-left driving HUD.
enum Flag { GREEN, YELLOW, CHEQUERED }
const DURATION := 6.0
const TINT := [Color("90d5ac"), Color("ffce72"), Color("e1e6ed")]
const CLOTH := [Color("58d78b"), Color("ffc349"), Color("f7f8f6")]

var flag := Flag.GREEN
var elapsed := 0.0
var cloth_material := ShaderMaterial.new()

func _ready() -> void:
	super()
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -130
	offset_right = -18
	offset_top = 18
	offset_bottom = 86
	mouse_filter = Control.MOUSE_FILTER_IGNORE

	# Keep the fabric in one draw call. Only its wave phase changes each frame.
	var plane := PlaneMesh.new()
	plane.orientation = PlaneMesh.FACE_Z
	plane.size = Vector2(65, 38)
	plane.subdivide_width = 55
	plane.subdivide_depth = 9
	var cloth := MeshInstance2D.new()
	cloth.name = "Cloth"
	cloth.position = Vector2(57.5, 30.6)
	cloth.mesh = plane
	cloth_material.shader = preload("res://game/ui/flag_cloth.gdshader")
	cloth.material = cloth_material
	add_child(cloth)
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
	cloth_material.set_shader_parameter("elapsed", elapsed)
	cloth_material.set_shader_parameter("cloth_colour", CLOTH[flag])
	cloth_material.set_shader_parameter("chequered", flag == Flag.CHEQUERED)
	show()
	set_process(true)
	queue_redraw()

func _process(delta: float) -> void:
	elapsed += delta
	if elapsed >= DURATION:
		hide()
		set_process(false)
		return
	modulate.a = smoothstep(0.0, 0.18, elapsed) * (1.0 - smoothstep(DURATION - 0.55, DURATION, elapsed))
	cloth_material.set_shader_parameter("elapsed", elapsed)

func _draw() -> void:
	_plate(Vector2.ZERO, Vector2(112, 66), 13, Color("10141ced"))
	draw_rect(Rect2(0, 66, 99, 2), TINT[flag])
	draw_line(Vector2(28, 10), Vector2(20.3, 58), Color("080b11"), 4.0, true)
	draw_line(Vector2(28, 10), Vector2(20.3, 58), Color("c9d2dd"), 2.2, true)
	draw_circle(Vector2(28, 10), 1.75, WHITE, true, -1, true)
