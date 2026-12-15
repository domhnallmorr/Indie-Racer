extends Control

var practice: Node
var timing: Node
var tv_timing: Control
var active_page := ""
var driving_was_enabled := true
var driving_panels_visible := true

@onready var inspection_camera: Camera3D = practice.get_node("InspectionCamera")
@onready var compact_hud: Control = practice.get_node("HUD/Panel")
@onready var black_box: Control = practice.get_node("HUD/BlackBox")
@onready var pages: Dictionary = {
	"session": $Shell/Layout/Content/Pages/RosterPanel,
	"timing": $Shell/Layout/Content/Pages/TimingPanel,
	"controls": $Shell/Layout/Content/Pages/ControlsPanel,
	"diagnostics": $Shell/Layout/Content/Pages/PhysicsDebug,
}
@onready var page_title: Label = $Shell/Layout/Content/PageTitle

func _ready() -> void:
	$Shell/Layout/Navigation/Buttons/Drive.pressed.connect(close_shell)
	$Shell/Layout/Navigation/Buttons/Session.pressed.connect(open_page.bind("session"))
	$Shell/Layout/Navigation/Buttons/Timing.pressed.connect(open_page.bind("timing"))
	$Shell/Layout/Navigation/Buttons/Controls.pressed.connect(open_page.bind("controls"))
	$Shell/Layout/Navigation/Buttons/Diagnostics.pressed.connect(open_page.bind("diagnostics"))
	if practice.spectator_mode:
		$Shell/Layout/Navigation/Buttons/Drive.text = "RESUME VIEWING"
		$Shell/Layout/Navigation/Buttons/Diagnostics.hide()
		$Shell/Layout/Navigation/Buttons/Hint.text = "F12  Session\n9       Timing\nF10   Controls\nIns    Race Director\nEsc   Resume"
	for page in pages.values():
		page.hide()
	hide()

func _process(_delta: float) -> void:
	_update_driving_panels()

func _update_driving_panels() -> void:
	var show_driving_hud := not visible and driving_panels_visible
	var directed: bool = practice.race_director != null and practice.race_director.enabled
	var watching: bool = practice.spectator_mode or directed
	var show_tv: bool = show_driving_hud and (watching or (inspection_camera.current and (inspection_camera.tv_mode or inspection_camera.onboard_mode)))
	var show_live_lap: bool = show_driving_hud and timing.has_live_lap_timing() and timing.session.status == timing.session.Status.RUNNING
	tv_timing.set_display(show_tv, show_live_lap)
	tv_timing.director_graphics = show_tv and directed
	tv_timing.spectator_view = practice.spectator_mode
	compact_hud.visible = show_driving_hud and not show_tv
	black_box.visible = show_driving_hud and not watching
	practice.get_node("HUD/FPSCounter").visible = not watching

func open_page(page_name: String) -> void:
	if not pages.has(page_name):
		return
	if visible and active_page == page_name:
		close_shell()
		return
	active_page = page_name
	for name in pages:
		pages[name].visible = name == page_name
	page_title.text = {
		"session": "SESSION",
		"timing": "TIMING & STANDINGS",
		"controls": "CONTROLS",
		"diagnostics": "DIAGNOSTICS",
	}[page_name]
	if page_name == "timing":
		pages[page_name].refresh()
	if not visible:
		driving_was_enabled = practice.player.driving_enabled
	show()
	_update_driving_panels()
	practice.player.driving_enabled = false

func close_shell() -> void:
	hide()
	_update_driving_panels()
	practice.player.driving_enabled = driving_was_enabled
	if practice.qualifying_control != null and not practice.qualifying_control.is_active(practice.player):
		practice.player.driving_enabled = false
	active_page = ""

func toggle_page(page_name: String) -> void:
	open_page(page_name)

func _unhandled_input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo:
		return
	var page_name := ""
	match event.keycode:
		KEY_H:
			if not visible:
				driving_panels_visible = not driving_panels_visible
				_update_driving_panels()
				get_viewport().set_input_as_handled()
			return
		KEY_F12: page_name = "session"
		KEY_F10: page_name = "controls"
		KEY_8:
			if practice.spectator_mode or (not visible and practice.player.get_node("Cockpit").active):
				return
			page_name = "diagnostics"
		KEY_9: page_name = "timing"
		KEY_ESCAPE:
			if visible:
				close_shell()
				get_viewport().set_input_as_handled()
			return
	if not page_name.is_empty():
		toggle_page(page_name)
		get_viewport().set_input_as_handled()
