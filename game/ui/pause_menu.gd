extends CanvasLayer
## Only this overlay handles session input while the scene tree is paused.
signal restart_requested
signal weekend_requested

var previous_focus: Control
var pending: Button

func _ready() -> void:
	%Resume.pressed.connect(_resume)
	%Replay.pressed.connect(_replay)
	$ReplayView.closed.connect(_back_from_replay)
	%Restart.pressed.connect(_ask.bind(%Restart))
	%Weekend.pressed.connect(_ask.bind(%Weekend))
	%Cancel.pressed.connect(_cancel)
	%Confirm.pressed.connect(_confirm)

func open(track_name: String, session_name: String) -> void:
	previous_focus = get_viewport().gui_get_focus_owner()
	%Track.text = track_name
	%Session.text = session_name.to_upper()
	%Replay.disabled = $ReplayView.history.last_frame < 1
	%Replay.focus_mode = Control.FOCUS_NONE if %Replay.disabled else Control.FOCUS_ALL
	%Resume.focus_neighbor_bottom = NodePath("../Restart" if %Replay.disabled else "../Replay")
	%Replay.tooltip_text = "Available once the session is underway" if %Replay.disabled else "Review the last ten minutes"
	get_tree().paused = true
	show()
	%Resume.grab_focus()

func _input(event: InputEvent) -> void:
	if $ReplayView.visible:
		return
	# A second click on the original action must not confirm a session exit.
	if pending != null and event is InputEventMouseButton and event.double_click:
		get_viewport().set_input_as_handled()
		return
	if not visible or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode not in [KEY_ESCAPE, KEY_P, KEY_PAUSE] or event.is_command_or_control_pressed() or event.alt_pressed:
		return
	get_viewport().set_input_as_handled()
	if pending != null and event.keycode == KEY_ESCAPE:
		_cancel()
	else:
		_resume()

func _replay() -> void:
	$Center.hide()
	$Dim.hide()
	$ReplayView.open()

func _back_from_replay() -> void:
	$Dim.show()
	$Center.show()
	%Replay.grab_focus()

func _ask(action: Button) -> void:
	pending = action
	%Prompt.text = "Restart this session?" if action == %Restart else "Return to Race Weekend?"
	%Confirm.text = "Restart session" if action == %Restart else "Return to Race Weekend"
	%Actions.hide()
	%Confirmation.show()
	%Cancel.grab_focus()

func _cancel() -> void:
	%Confirmation.hide()
	%Actions.show()
	pending.grab_focus()
	pending = null

func _confirm() -> void:
	var restarting := pending == %Restart
	_resume()
	if restarting:
		restart_requested.emit()
	else:
		weekend_requested.emit()

func _resume() -> void:
	if pending != null:
		_cancel()
	hide()
	get_tree().paused = false
	if is_instance_valid(previous_focus) and previous_focus.is_visible_in_tree():
		previous_focus.grab_focus()
	previous_focus = null

func _exit_tree() -> void:
	if visible:
		get_tree().paused = false
