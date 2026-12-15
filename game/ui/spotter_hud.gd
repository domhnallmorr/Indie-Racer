extends "res://game/ui/broadcast_panel.gd"

signal traffic_updated(detected_sides: int, occupied_sides: int, driving_enabled: bool)

const Spotter = preload("res://game/race/spotter.gd")
const BOTH := Spotter.LEFT | Spotter.RIGHT
const AMBER := Color("ffce72")
const MINT := Color("90d5ac")
const CLEAR_SECONDS := 2.0
const FADE_SECONDS := 0.35
const HALF_WIDTH := 182

var practice: Node
var spotter := Spotter.new()
var label: Label
var sides := 0
var clear_seconds := 0.0

func _ready() -> void:
	super()
	set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	offset_left = -HALF_WIDTH
	offset_right = HALF_WIDTH
	offset_top = 129 # Nine pixels below the virtual mirror.
	offset_bottom = offset_top + 34
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	label = Label.new()
	label.add_theme_font_override("font", font)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(label)
	spotter.callout.connect(_on_callout)
	hide()

func _physics_process(delta: float) -> void:
	if not practice.player.driving_enabled or practice.player_state.is_in_pit_lane:
		spotter.reset()
		sides = 0
		clear_seconds = 0.0
		hide()
		traffic_updated.emit(0, 0, false)
		return
	if clear_seconds > 0.0:
		clear_seconds = maxf(0.0, clear_seconds - delta)
		if clear_seconds < FADE_SECONDS:
			if sides == 0:
				modulate.a = clear_seconds / FADE_SECONDS
			else:
				queue_redraw() # Fade only the cleared side while the other car remains.
	var detected_sides := spotter.update(practice.player, practice.ai_cars, delta)
	var directed: bool = practice.race_director != null and practice.race_director.enabled
	visible = not directed and (spotter.occupied_sides != 0 or clear_seconds > 0.0)
	traffic_updated.emit(detected_sides, spotter.occupied_sides, true)

func _on_callout(message: String, occupied_sides: int) -> void:
	var was_wide := sides == BOTH
	sides = occupied_sides
	clear_seconds = CLEAR_SECONDS if sides == 0 or was_wide else 0.0
	modulate.a = 1.0
	label.modulate = MINT if sides == 0 else WHITE
	match sides:
		0:
			_caption(message, -37, 97, 16)
		BOTH:
			_caption("THREE WIDE", -125, 115, 16)
		_:
			_caption("CAR LEFT" if sides == Spotter.LEFT else "CAR RIGHT", -68, 136, 18)
	queue_redraw()

func _caption(value: String, x: int, width: int, pixels: int) -> void:
	label.text = value
	label.add_theme_font_size_override("font_size", pixels)
	label.position = Vector2(HALF_WIDTH + x, 0)
	label.size = Vector2(width, 34)

func _draw() -> void:
	# Keep the main warning centred when either side lights up.
	draw_set_transform(Vector2(HALF_WIDTH, 0))
	var half := 139 if sides == BOTH else 77
	_plate(Vector2(-half, 0), Vector2(half * 2, 34), 9, Color("10141ced"))
	draw_rect(Rect2(-half, 32, half * 2 - 9, 2), MINT if sides == 0 else AMBER)
	if sides == 0:
		draw_polyline(PackedVector2Array([Vector2(-56, 16), Vector2(-51, 21), Vector2(-42, 11)]), MINT, 2.8, true)
		return
	if sides & Spotter.LEFT:
		_direction(-1, half + 18)
	if sides & Spotter.RIGHT:
		_direction(1, half + 18)
	if sides == BOTH:
		draw_line(Vector2(-6, 8), Vector2(-6, 25), Color("59606a"))
		_text(Vector2(1, 22), "HOLD YOUR LINE", 124, 14, AMBER, HORIZONTAL_ALIGNMENT_CENTER)
	elif clear_seconds > 0.0:
		var left := sides == Spotter.RIGHT
		var x := -182 if left else 71
		var opacity := minf(1.0, clear_seconds / FADE_SECONDS)
		_plate(Vector2(x, 0), Vector2(111, 34), 9, Color("162b2bea") * Color(1, 1, 1, opacity))
		_text(Vector2(x + 6, 22), "CLEAR LEFT" if left else "CLEAR RIGHT", 99, 13, Color(MINT, opacity), HORIZONTAL_ALIGNMENT_CENTER)

func _direction(side: int, distance: int) -> void:
	var centre := distance * side
	_plate(Vector2(centre - 24, 0), Vector2(48, 34), 9, AMBER)
	for offset in [-5, 5]:
		var x: int = centre + offset
		draw_polyline(PackedVector2Array([
			Vector2(x - 3 * side, 10), Vector2(x + 3 * side, 17), Vector2(x - 3 * side, 24),
		]), INK, 3.4, true)
