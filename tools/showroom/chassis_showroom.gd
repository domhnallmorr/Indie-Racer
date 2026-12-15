extends Node3D

const CAR := preload("res://content/vehicles/open_wheel/models/open_wheel.glb")
const Bodywork := preload("res://content/vehicles/open_wheel/models/chassis_bodywork.gd")
const WheelVisuals := preload("res://game/vehicle/wheel_visuals.gd")
const Livery := preload("res://content/vehicles/open_wheel/liveries/apply_livery.gd")
const EXHIBITS := [
	{
		"chassis": "dallara",
		"caption": "#68  Hélio Castroneves   /   Team Penske",
		"paint": preload("res://content/vehicles/open_wheel/liveries/helio_castroneves_2001.png"),
	},
	{
		"chassis": "g_force",
		"caption": "#33  Tony Stewart   /   Chip Ganassi Racing",
		"paint": preload("res://content/vehicles/open_wheel/liveries/tony_stewart_2001.png"),
	},
]

const HOME_TARGET := Vector3(0, 0.38, 0.06)
const HOME_YAW := deg_to_rad(38.0)
const HOME_PITCH := deg_to_rad(22.0)
const HOME_DISTANCE := 7.6

var car: Bodywork
var exhibit_index := -1
var target := HOME_TARGET
var yaw := HOME_YAW
var pitch := HOME_PITCH
var distance := HOME_DISTANCE
var drag_button := MOUSE_BUTTON_NONE
var orbiting := false

@onready var camera: Camera3D = $Camera
@onready var chassis_buttons: HBoxContainer = %ChassisButtons
@onready var caption: Label = %LiveryCaption


func _ready() -> void:
	var window := get_window()
	window.title = "Indie Racer | Chassis Showroom"
	window.min_size = Vector2i(640, 400)
	if DisplayServer.get_name() != "headless":
		window.mode = Window.MODE_WINDOWED
		var work_area := DisplayServer.screen_get_usable_rect(window.current_screen)
		window.size = Vector2i(1280, 720).min(work_area.size - Vector2i(64, 64)).max(window.min_size)
		window.move_to_center()
	get_viewport().msaa_3d = Viewport.MSAA_4X
	for index in EXHIBITS.size():
		chassis_buttons.get_child(index).pressed.connect(_show_chassis.bind(index))
	%ResetView.pressed.connect(_reset_view)
	%TopView.pressed.connect(_top_view)
	%FrontRim.pressed.connect(_rim_view.bind(false))
	%RearRim.pressed.connect(_rim_view.bind(true))
	get_window().focus_exited.connect(_end_drag)
	_show_chassis(0)
	_reset_view()


func _show_chassis(index: int) -> void:
	if index == exhibit_index:
		return
	exhibit_index = index
	if is_instance_valid(car):
		car.free()
	var exhibit: Dictionary = EXHIBITS[index]
	var model := CAR.instantiate()
	model.set_script(Bodywork)
	car = model
	car.chassis = exhibit.chassis
	$Stage/CarMount.add_child(car)
	WheelVisuals.fit_wheels(car)
	Livery.apply(car, exhibit.paint)
	for part: MeshInstance3D in car.find_children("*", "MeshInstance3D", true, false):
		if part.name.begins_with("Driver") or part.name == &"HelmetVisor":
			part.hide()
	chassis_buttons.get_child(index).button_pressed = true
	caption.text = exhibit.caption


func _reset_view() -> void:
	target = HOME_TARGET
	yaw = HOME_YAW
	pitch = HOME_PITCH
	distance = HOME_DISTANCE
	_update_camera()


func _top_view() -> void:
	target = HOME_TARGET
	yaw = PI
	pitch = deg_to_rad(89.0)
	distance = 9.5
	_update_camera()


func _rim_view(rear: bool) -> void:
	var wheel := car.get_node("WheelRearLeft" if rear else "WheelFrontLeft") as Node3D
	target = to_local(wheel.global_position) + Vector3(-.09, .015, 0)
	yaw = deg_to_rad(-118.0 if rear else -62.0)
	pitch = deg_to_rad(10.0)
	distance = 1.65
	_update_camera()


func _update_camera() -> void:
	var offset := Vector3(sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
	camera.position = target + offset * distance
	camera.look_at(target)


func _end_drag() -> void:
	drag_button = MOUSE_BUTTON_NONE


func _input(event: InputEvent) -> void:
	if drag_button == MOUSE_BUTTON_NONE:
		return
	if event is InputEventMouseButton and event.button_index == drag_button and not event.pressed:
		_end_drag()
		get_viewport().set_input_as_handled()
	elif event is InputEventMouseMotion:
		if orbiting:
			yaw = wrapf(yaw + event.relative.x * 0.008, -PI, PI)
			pitch = clampf(pitch + event.relative.y * 0.008, deg_to_rad(3.0), deg_to_rad(89.0))
		else:
			var height := get_viewport().get_visible_rect().size.y
			var units_per_pixel := 2.0 * distance * tan(deg_to_rad(camera.fov * 0.5)) / height
			target += (camera.basis.y * event.relative.y - camera.basis.x * event.relative.x) * units_per_pixel
		_update_camera()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventMouseButton or not event.pressed:
		return
	match event.button_index:
		MOUSE_BUTTON_LEFT, MOUSE_BUTTON_MIDDLE, MOUSE_BUTTON_RIGHT:
			if drag_button == MOUSE_BUTTON_NONE:
				drag_button = event.button_index
				orbiting = drag_button == MOUSE_BUTTON_LEFT and not event.shift_pressed
		MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN:
			var step := -1.0 if event.button_index == MOUSE_BUTTON_WHEEL_UP else 1.0
			distance = clampf(distance * pow(1.15, step * event.factor), 0.55, 22.0)
			_update_camera()


func _unhandled_key_input(event: InputEvent) -> void:
	if not event.pressed or event.echo:
		return
	match event.keycode:
		KEY_1: _show_chassis(0)
		KEY_2: _show_chassis(1)
		KEY_R: _reset_view()
		KEY_T: _top_view()
		KEY_F: _rim_view(false)
		KEY_B: _rim_view(true)
		KEY_ESCAPE: get_tree().quit()
