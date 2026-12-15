extends Node3D
## Distance only affects idle boxes. A TV cut must never interrupt a stop.
const Service := preload("res://content/vehicles/open_wheel/pit_crew/pit_service.gd")
const WAVE_SECONDS := 1.25
const DETAIL_DISTANCE := 48.0

var compact_stall := false
var state: Node
var wave_remaining := 0.0
var colour := Color("142e7a")
var trim := Color("f2a514")
var distant := MeshInstance3D.new()
var detail: Service
var clock := 0.0
var next_pose := 0.0

func configure(pit_pose: Transform3D, box_id: String, overall_colour := Color.TRANSPARENT) -> void:
	transform = pit_pose
	set_meta("pit_box_id", box_id)
	clock = fposmod(float(box_id.hash()), 17.0)
	if overall_colour.a > 0.0:
		colour = overall_colour
		trim = Color("192437") if colour.get_luminance() > .68 else Color("eeeae2")

func _ready() -> void:
	var finish := ShaderMaterial.new()
	finish.shader = preload("res://content/vehicles/open_wheel/pit_crew/mechanic.gdshader")
	finish.set_shader_parameter("team_colour",colour)
	finish.set_shader_parameter("trim_colour",trim)
	distant.name = "StandbyCrew"
	distant.mesh = Service.standby_mesh(compact_stall)
	distant.material_override = finish
	distant.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(distant)

func watch_departure(player_state: Node) -> void:
	state = player_state
	state.pit_stall_changed.connect(_on_pit_stall_changed)
	state.pit_service_started.connect(_on_pit_stall_changed)

func _on_pit_stall_changed() -> void:
	next_pose = 0.0
	if state.pit_stall_state == state.StallState.RELEASING:
		wave_remaining = WAVE_SECONDS
	elif state.pit_stall_state != state.StallState.NONE:
		wave_remaining = 0.0
	if detail:
		detail.clear_service()

func _approaching() -> bool:
	return state.is_in_pit_lane

func _process(delta: float) -> void:
	clock += delta
	wave_remaining = maxf(0.0,wave_remaining-delta)
	if state == null or not is_instance_valid(state.car):
		if detail:
			detail.clear_service()
		return
	var active: bool = state.pit_stall_state == state.StallState.SERVICING and not state.car.get_meta("retired",false)
	var parked: bool = state.pit_stall_state == state.StallState.STOPPED
	var approach := 0.0
	if active or parked:
		approach = 1.0
	elif wave_remaining > 0:
		approach = smoothstep(0.0,.38,wave_remaining)
	elif state.pit_stall_state == state.StallState.NONE and _approaching():
		approach = 1.0-smoothstep(7.0,24.0,state.car.global_position.distance_to(global_position))

	var camera := get_viewport().get_camera_3d()
	var distance := camera.global_position.distance_to(global_position) if camera else INF
	var performing := active or wave_remaining > 0.0 or (approach > 0.0 and not parked)
	var near := distance < DETAIL_DISTANCE + (4.0 if detail and detail.visible else 0.0)
	distant.visible = not performing and not near
	if distant.visible:
		if detail and detail.visible:
			detail.clear_service()
			detail.hide()
		return
	if detail == null:
		detail = Service.new()
		detail.name = "ServiceCrew"
		add_child(detail)
		detail.setup(state.car,distant.material_override,compact_stall)
	if not performing and detail.visible and not detail.servicing and clock < next_pose:
		return
	detail.show()
	next_pose = clock if performing else clock + (.05 if distance < 20.0 else .18)
	detail.pose(state,clock,active,approach,wave_remaining,performing or distance < 26.0)
