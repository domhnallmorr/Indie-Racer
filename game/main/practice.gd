extends Node3D
const TrackSessionData = preload("res://game/race/track_session_data.gd")
const Roster = preload("res://game/race/roster_data.gd")
const SessionResults = preload("res://game/race/session_results.gd")
const COCKPIT_SHADOW_DISTANCE_M := 320.0
const COCKPIT_NEAR_SHADOW_M := 20.0
const TCAM_NEAR_SHADOW_M := 8.0
const SPECTATOR_CHECKERED_SECONDS := 10.0
@export_file("*.json") var roster_file := "res://content/rosters/icr2_full/manifest.json"
@export var roster_seed := -1
var active_seed := 0
var paused_at_frame := -1
var wind = preload("res://game/race/session_wind.gd").new()
var roster = Roster.new()
var ai_profiles: Dictionary = {}
@export_file("*.json") var track_session_file := "res://content/tracks/mile_oval/session.json"
var track_data = TrackSessionData.new()
@export var ai_enabled := true
@export var ai_telemetry_enabled := true
@export var player_telemetry_enabled := true
var ai_cars: Array[Node3D] = []
@export var batch_static_visuals := true
@export var batch_ai_visuals := true
var visual_batches = preload("res://game/render/static_visual_batches.gd").new()
var lap_timing: Node
var qualifying_control: Node
var session_mode := "practice"
var spectator_mode := false
var race_director: Node
var grid_ids: Array = []
var player_grid_slot := 0
var rolling_start
var formation_leader: Node3D
var pace_car: Node3D
var race_control: Node
var incidents: Node
var max_fuel_capacity_gal := 35.0
var ai_strength := 100
var ai_session_clock = preload("res://game/ai/update_clock.gd").new()
@onready var session = $Session
@onready var player: Node3D = $DisplayCar
@onready var player_state = $DisplayCar/PlayerState
@onready var driver_eye: Camera3D = $DisplayCar/Cockpit.camera
@onready var sun: DirectionalLight3D = $Sun
var track_shadow_distance: float
var track_shadow_split: float
var track_shadow_mode: DirectionalLight3D.ShadowMode
var cockpit_shadows := false
var tcam_shadows := false

func _ready() -> void:
	var selection: Dictionary = get_tree().root.get_meta("roster_selection", {})
	var selected_track: String = selection.get("track_id","mile_oval")
	if selected_track != "mile_oval":
		ContentCatalog.refresh()
		var package: Dictionary = ContentCatalog.tracks.get(selected_track,{})
		if not package.get("available",false):
			push_error("Selected track is unavailable: "+selected_track)
			set_process(false)
			set_physics_process(false)
			return
		var previous := $MileOval
		remove_child(previous)
		previous.free()
		var circuit: Node3D = load(package.scene_path).instantiate()
		# Preserve the scene node contract used by cameras and race control.
		circuit.name = "MileOval"
		add_child(circuit)
		track_session_file = str(package.package_path)+"/session.json"
	# Capture the track's lighting after its scene has applied any overrides.
	track_shadow_distance = sun.directional_shadow_max_distance
	track_shadow_split = sun.directional_shadow_split_1
	track_shadow_mode = sun.directional_shadow_mode
	_update_camera_shadows()
	if batch_static_visuals:
		visual_batches.build($MileOval)
	roster_file = selection.get("file",roster_file)
	roster_seed = selection.get("seed",roster_seed)
	ai_telemetry_enabled = selection.get("ai_telemetry",ai_telemetry_enabled) and not "--no-telemetry" in OS.get_cmdline_user_args()
	player_telemetry_enabled = selection.get("player_telemetry",player_telemetry_enabled) and not "--no-telemetry" in OS.get_cmdline_user_args()
	session_mode = str(selection.get("session_mode","practice"))
	# Geometry-only packages can be driven before opponent paths are authored.
	if not ContentCatalog.supports_session(selected_track, session_mode):
		session_mode = "private_testing"
	if session_mode == "private_testing":
		ai_enabled = false
	spectator_mode = ai_enabled and bool(selection.get("spectator", false))
	if spectator_mode:
		player.driving_enabled = false
		player_telemetry_enabled = false
		player.process_mode = Node.PROCESS_MODE_DISABLED
		player.hide()
		player.collision_layer = 0
		player.collision_mask = 0
		var slipstream_group := preload("res://game/vehicle/slipstream.gd").GROUP
		if player.is_in_group(slipstream_group):
			player.remove_from_group(slipstream_group)
	session.incident_mode = str(selection.get("incident_mode","everyone"))
	if session.incident_mode not in ["off","ai_only","everyone"]:
		session.incident_mode = "everyone"
	max_fuel_capacity_gal = clampf(float(selection.get("max_fuel_capacity_gal",35.0)),2.0,35.0)
	ai_strength = clampi(int(selection.get("ai_strength",100)),90,120)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	active_seed = rng.randi_range(0,2147483647) if roster_seed < 0 else roster_seed
	var fps := preload("res://game/ui/fps_counter.gd").new()
	fps.practice = self
	fps.name = "FPSCounter"
	$HUD.add_child(fps)
	var error: Error = track_data.load_config(track_session_file)
	if error != OK:
		push_error("Cannot start practice: invalid track session file: " + track_session_file)
		$HUD/Panel/Label.text = "Practice could not start. Check the track session file."
		set_process(false)
		set_physics_process(false)
		return
	var selected_laps = selection.get("race_laps", track_data.race_laps)
	session.scale_incidents_with_race_length = bool(selection.get("scale_incidents_with_race_length",false))
	session.full_distance_laps = track_data.full_distance_laps
	session.circuit_length_m = track_data.circuit_length_m
	if selected_laps is int or selected_laps is float:
		track_data.race_laps = maxi(1, int(selected_laps))
	if ai_enabled and not _load_roster():
		player.driving_enabled = false
		$HUD/Panel/Label.text = "Roster could not load: "+"; ".join(roster.errors)+"\nF12: choose roster"
		set_process(false)
		set_physics_process(false)
		return
	_build_grid(selection)
	# Direct scene launches used by race diagnostics still begin on the grid.
	var pit_start: bool = session_mode == "race" and not spectator_mode and selection.get("race_pit_start", false)
	wind.configure(selection,track_data.wind_profile,active_seed,selected_track,session_mode,$MileOval.global_basis)
	get_tree().call_group("track_wind_visuals","set_track_wind",wind.world_mps)
	preload("res://game/render/session_clouds.gd").install(
		$MileOval, $WorldEnvironment, sun, selected_track, active_seed, wind.world_mps)
	if not spectator_mode and not _setup_player(selection, pit_start):
		return
	_add_limiter_end_marker()
	if pit_start:
		session.prepare_race(track_data.race_laps)
	elif session_mode == "race":
		session.start_race(track_data.race_laps)
	elif session_mode == "qualifying":
		session.start_qualifying()
	elif session_mode == "private_testing":
		session.start_private_testing()
	else:
		session.start_practice()
	if ai_enabled:
		_spawn_ai()
		set_ai_telemetry_recording(ai_telemetry_enabled)
	if spectator_mode and ai_cars.is_empty():
		$HUD/Panel/Label.text = "Spectator mode requires an AI field."
		set_process(false)
		set_physics_process(false)
		return
	if session_mode in ["race", "practice"]:
		_add_ai_pit_crews(ai_cars.size())
	if not spectator_mode:
		player_state.configure_stall(player,session,$MileOval.global_transform*track_data.pit_box_transform())
	for i in range(ai_cars.size()):
		var slot: int = track_data.ai_pit_index(i, spectator_mode)
		ai_cars[i].player_state.configure_stall(ai_cars[i],session,$MileOval.global_transform*track_data.pit_box_transform(slot))
	if $MileOval.has_node("PitStations"):
		$MileOval/PitStations.match_assigned_cars(field_cars(),track_data.pit_boxes)
	lap_timing = Node.new()
	lap_timing.name = "LapTiming"
	lap_timing.set_script(load("res://game/race/lap_timing.gd"))
	add_child(lap_timing)
	lap_timing.configure($MileOval,session,field_cars(),track_session_file.get_base_dir()+"/ai/timing_gates.json")
	if session_mode == "race":
		lap_timing.reset_for_race()
		session.green_flag.connect(_on_green_flag)
		session.checkered_flag.connect(_on_checkered_flag)
		for entry in lap_timing.entries:
			entry.order = grid_ids.find(_car_id(entry.car))
		for car in field_cars():
			if _car_id(car) == grid_ids[0]:
				formation_leader = car
	if $MileOval.has_method("configure_session_lighting"):
		$MileOval.configure_session_lighting(session, lap_timing)
	if session_mode not in ["private_testing", "qualifying"]:
		pace_car = preload("res://game/race/pace_car.gd").new()
		pace_car.name = "PaceCar"
		add_child(pace_car)
		pace_car.configure($MileOval,track_data,formation_leader,session_mode == "race" and not pit_start)
	if session_mode == "race" and not pit_start:
		_configure_rolling_start()
	race_control = preload("res://game/race/race_control.gd").new()
	race_control.name = "RaceControl"
	add_child(race_control)
	race_control.configure(self)
	session.race_control = race_control
	for lights in $MileOval.find_children("TrackCautionLights", "Node3D", true, false):
		lights.configure(session, race_control)
	if not spectator_mode:
		var clockwise: bool = ContentCatalog.tracks.get(selected_track, {}).get("direction") == "clockwise"
		player_state.pit_lane_changed.connect($SpotterAudio.set_in_pit_lane)
		$SpotterAudio.set_in_pit_lane(player_state.is_in_pit_lane)
		$SpotterAudio.configure(self, clockwise)
	incidents = preload("res://game/race/session_incidents.gd").new()
	incidents.name = "Incidents"
	add_child(incidents)
	incidents.configure(self)
	session.finished.connect(_on_session_finished)
	if session_mode == "qualifying":
		qualifying_control = preload("res://game/race/qualifying_control.gd").new()
		add_child(qualifying_control)
		qualifying_control.configure(self)
	player.telemetry_recording_changed.connect(func(recording: bool): player_telemetry_enabled = recording)
	if not ai_cars.is_empty():
		race_director = preload("res://game/camera/race_director.gd").new()
		race_director.name = "RaceDirector"
		add_child(race_director)
		race_director.configure(self, $InspectionCamera)
		race_director.set_enabled(spectator_mode)
	_add_race_ui()
	if not spectator_mode:
		var pit_monitor := preload("res://game/ui/pit_monitor.gd").new()
		pit_monitor.name = "PitMonitor"
		pit_monitor.practice = self
		add_child(pit_monitor)
		if pit_start:
			player.get_node("Cockpit").activate()
			pit_monitor.open()
	var history := preload("res://game/race/replay_buffer.gd").new()
	history.name = "ReplayBuffer"
	add_child(history)
	history.configure(self)
	var pause_menu := preload("res://game/ui/pause_menu.tscn").instantiate()
	pause_menu.restart_requested.connect(_restart_session)
	pause_menu.weekend_requested.connect(_return_to_weekend)
	add_child(pause_menu)
	_update_hud()
	# Start after track, saved setup and input bindings have been configured so
	# the recording metadata describes the actual session. F11 still toggles it.
	if player_telemetry_enabled and not pit_start:
		player.set_telemetry_recording(true)

func field_cars() -> Array:
	return ai_cars if spectator_mode else [player] + ai_cars

func _player_slots() -> int:
	return 0 if spectator_mode else 1

func _setup_player(selection: Dictionary, pit_start: bool) -> bool:
	player.global_transform = $MileOval.global_transform * (track_data.grid_transform(player_grid_slot) if session_mode == "race" and not pit_start else track_data.pit_box_transform())
	player_state.assigned_pit_box_id = track_data.pit_boxes[track_data.player_pit_index].id
	player.track_data = track_data
	player.track = $MileOval
	player.wind_world_mps = wind.world_mps
	player.player_state = player_state
	player.driving_enabled = true
	if not player.physics_ready:
		player.driving_enabled = false
		$HUD/Panel/Label.text = "Player physics failed to load. Check physics CFG files and Output."
		set_process(false)
		return false
	player_state.configure_fuel(player.parameters.values,max_fuel_capacity_gal if session_mode == "race" else 0.0)
	player_state.configure_tyre_wear(active_seed ^ int("player".hash()))
	player_state.pit_fault_rng.seed = active_seed ^ int("player pit faults".hash())
	player.load_aero_setup(track_session_file)
	player.load_gearing_setup(track_session_file)
	player.load_roll_setup(track_session_file)
	player.load_suspension_setup(track_session_file)
	if session_mode == "race" and selection.has("race_car_setup"):
		var setup_error := preload("res://game/vehicle/saved_setups.gd").apply(player,selection.race_car_setup)
		if setup_error != OK: push_warning("Could not load selected race setup: "+error_string(setup_error))
	_configure_track_fuel(player_state)
	_update_pit_state()
	var pit_marker := preload("res://content/vehicles/open_wheel/pit_crew/pit_marker.gd").new()
	pit_marker.name = "PlayerPitCrew"
	if track_data.pit_boxes.size() > 1:
		var neighbour: int = 1 if track_data.player_pit_index == 0 else track_data.player_pit_index - 1
		pit_marker.compact_stall = track_data.pit_box_transform().origin.distance_to(track_data.pit_box_transform(neighbour).origin) < 10.0
	pit_marker.configure(track_data.pit_box_transform(),player_state.assigned_pit_box_id)
	$MileOval.add_child(pit_marker)
	pit_marker.watch_departure(player_state)
	$InspectionCamera.focus_player()
	return true

func start_race_from_pits() -> void:
	if spectator_mode or not session.is_pre_race() or not player_state.can_access_pit_setup():
		return
	player.global_transform = $MileOval.global_transform * track_data.grid_transform(player_grid_slot)
	player.reset_dynamics()
	player.get_node("Visual").basis = Basis.IDENTITY
	player.get_node("Cockpit").basis = Basis.IDENTITY
	player.reset_physics_interpolation()
	player_state.leave_stall_for_grid()
	_update_pit_state()
	lap_timing.reset_for_race()
	pace_car.start_formation()
	_configure_rolling_start()
	session.start_race(track_data.race_laps)
	for vehicle in ai_cars:
		vehicle.get_node("Driver").set_physics_process(true)
	if player_telemetry_enabled:
		player.set_telemetry_recording(true)
	_update_hud()

func _configure_rolling_start() -> void:
	if not track_data.launch_zone.is_empty():
		rolling_start = preload("res://game/race/rolling_start.gd").new()
		rolling_start.configure(self)

func set_ai_telemetry_recording(enabled: bool) -> void:
	ai_telemetry_enabled = enabled
	for vehicle in ai_cars:
		if not is_instance_valid(vehicle):
			continue
		var driver = vehicle.get_node("Driver")
		if (driver.diagnostic != null) == enabled:
			continue
		driver.set_telemetry_recording(enabled)
		if driver.diagnostic == null:
			continue
		var entry: Dictionary = vehicle.get_meta("roster_entry")
		var metadata := ConfigFile.new()
		metadata.set_value("roster","file",roster_file)
		metadata.set_value("roster","seed",active_seed)
		metadata.set_value("roster","ai_strength",ai_strength)
		metadata.set_value("run","wind_world_mps",wind.world_mps)
		metadata.set_value("driver","entry",entry)
		metadata.set_value("driver","ratings",vehicle.get_meta("sampled_ratings"))
		metadata.set_value("driver","track_profile",ai_profiles[entry.spec.ai_class])
		metadata.save(driver.diagnostic.get_path().get_basename()+".cfg")

func _add_ai_pit_crews(count: int) -> void:
	const AiPitCrew = preload("res://content/vehicles/open_wheel/pit_crew/ai_pit_crew.gd")
	for i in range(count):
		var car = ai_cars[i]
		var entry: Dictionary = car.get_meta("roster_entry")
		var crew := AiPitCrew.new()
		crew.name = "AIPitCrew%d" % (i + 1)
		var box: int = track_data.ai_pit_index(i, spectator_mode)
		var pose: Transform3D = track_data.pit_box_transform(box)
		# Leave room between neighbouring crews on the shortest pit boxes.
		for adjacent in [box - 1, box + 1]:
			if adjacent >= 0 and adjacent < track_data.pit_boxes.size():
				var adjacent_pose: Transform3D = track_data.pit_box_transform(adjacent)
				if pose.origin.distance_to(adjacent_pose.origin) < 10.0:
					crew.compact_stall = true
		crew.configure(pose, car.player_state.assigned_pit_box_id, Color.html(entry.colour))
		crew.driver = car.get_node("Driver")
		$MileOval.add_child(crew)
		crew.watch_departure(car.player_state)

func _car_id(car: Node3D) -> String:
	return "player" if car == player else str(car.get_meta("roster_entry").id)

func _configure_track_fuel(state: Node) -> void:
	state.tyre_life_m = state.TYRE_LIFE_M
	var nominal_range_m: float = state.fuel_range_laps*state.fuel_reference_lap_m
	if track_data.path_based_pits:
		# Preserve consumption per metre while making lap-based strategy use
		# this circuit's length rather than the car's calibration circuit.
		state.fuel_per_lap_gal *= track_data.circuit_length_m/state.fuel_reference_lap_m
		state.fuel_reference_lap_m = track_data.circuit_length_m
	if track_data.full_tank_range_laps > 0.0:
		# Use the factory tank, so smaller race tanks still burn at the same rate.
		var nominal_range: float = nominal_range_m/state.fuel_reference_lap_m
		var range_scale: float = track_data.full_tank_range_laps/nominal_range
		state.fuel_per_lap_gal /= range_scale
		# Preserve end-of-stint wear for player contact wear and profile AI alike.
		state.tyre_life_m *= range_scale
	if state == player_state and track_session_file.get_base_dir().get_file() == "indianapolis":
		# Reduce player rolling and scrub wear by 10% at Indy.
		state.tyre_life_m /= 0.9

func _build_grid(selection: Dictionary) -> void:
	var fallback: Array = []
	for entry in roster.race_entries():
		fallback.append(entry.id)
	if not spectator_mode:
		fallback.append("player")
	var track_id := track_session_file.get_base_dir().get_file()
	var has_historical_grid: bool = roster.data.get("race_grid") is Array and roster.data.get("historical_grid_track") == track_id
	track_data.grid_columns = 3 if has_historical_grid and roster.data.get("historical_grid_columns") == 3 else 2
	var qualifying_grid: Array = selection.get("qualifying_grid", [])
	if session_mode == "race" and qualifying_grid.is_empty() and not has_historical_grid and not roster.entries.is_empty():
		var reference: Dictionary = {}
		if roster.data.get("ai_method","bicycle") == "ICR2":
			reference = JSON.parse_string(FileAccess.get_file_as_string(track_session_file.get_base_dir()+"/ai/race.lp.json"))
		fallback = preload("res://game/race/simulated_qualifying.gd").grid(roster,active_seed,track_id,ai_profiles,reference)
		if spectator_mode:
			fallback.erase("player")
	grid_ids = []
	for id in qualifying_grid:
		if id in fallback and id not in grid_ids:
			grid_ids.append(id)
	for id in fallback:
		if id not in grid_ids:
			grid_ids.append(id)
	player_grid_slot = grid_ids.find("player")

func _on_session_finished() -> void:
	if get_tree().current_scene != self or session_mode not in ["qualifying", "race"]:
		return
	var qualifying := session_mode == "qualifying"
	var selection := _save_weekend_selection(qualifying)
	var results := {"rows": selection.get("qualifying_results", [])} if qualifying else SessionResults.race(lap_timing, session.race_laps)
	results["mode"] = session_mode
	var track_id := str(selection.get("track_id", "mile_oval"))
	results["track_id"] = track_id
	results["track_name"] = ContentCatalog.tracks.get(track_id, {}).get("display_name", track_id.capitalize())
	if not qualifying:
		results["incidents"] = race_control.incident_log.duplicate(true)
		results["race_laps"] = session.race_laps
	get_tree().root.set_meta("session_results", results)
	get_tree().change_scene_to_file.call_deferred("res://game/ui/session_results.tscn")

func _save_weekend_selection(save_qualifying: bool) -> Dictionary:
	var selection: Dictionary = get_tree().root.get_meta("roster_selection", {}).duplicate(true)
	selection.merge({"file": roster_file, "seed": active_seed, "race_laps": track_data.race_laps,
		"max_fuel_capacity_gal": max_fuel_capacity_gal}, true)
	if save_qualifying:
		var results: Array = []
		var order: Array = []
		for entry in lap_timing.standings():
			var id := _car_id(entry.car)
			order.append(id)
			results.append({"id": id, "name": entry.name, "best": entry.best,
				"laps": entry.get("qualifying_laps", []).duplicate(),
				"total": entry.get("qualifying_total", 0.0), "status": entry.get("qualifying_status", "No time")})
		selection["qualifying_grid"] = order
		selection["qualifying_results"] = results
	get_tree().root.set_meta("roster_selection", selection)
	return selection

func _return_to_weekend(save_qualifying: bool = false) -> void:
	_save_weekend_selection(save_qualifying)
	get_tree().root.set_meta("return_to_weekend", true)
	get_tree().change_scene_to_file.call_deferred("res://game/main/menu.tscn")

func _restart_session() -> void:
	# Keep the resolved seed, grid and session options, even on a random weekend.
	_save_weekend_selection(false)
	get_tree().reload_current_scene.call_deferred()

func _add_race_ui() -> void:
	var flag_hud := preload("res://game/ui/flag_hud.gd").new()
	flag_hud.name = "Flag"
	$HUD.add_child(flag_hud)
	flag_hud.configure(session, race_control)
	if not spectator_mode:
		var spotter_hud := preload("res://game/ui/spotter_hud.gd").new()
		spotter_hud.name = "Spotter"
		spotter_hud.practice = self
		spotter_hud.traffic_updated.connect($SpotterAudio.update_traffic)
		$HUD.add_child(spotter_hud)
	var black_box := preload("res://game/ui/black_box.gd").new()
	black_box.name = "BlackBox"
	black_box.practice = self
	$HUD.add_child(black_box)
	var race_ui := preload("res://game/ui/race_ui.tscn").instantiate()
	race_ui.practice = self
	race_ui.timing = lap_timing
	var tv_timing := preload("res://game/ui/tv_timing.gd").new()
	tv_timing.name = "TVTiming"
	tv_timing.timing = lap_timing
	tv_timing.camera = $InspectionCamera
	tv_timing.player = player
	tv_timing.director = race_director
	$HUD.add_child(tv_timing)
	race_ui.tv_timing = tv_timing
	var roster_panel = race_ui.get_node("Shell/Layout/Content/Pages/RosterPanel")
	roster_panel.practice = self
	roster_panel.shell = race_ui
	var timing_panel = race_ui.get_node("Shell/Layout/Content/Pages/TimingPanel")
	timing_panel.timing = lap_timing
	timing_panel.shell = race_ui
	var controls_panel = race_ui.get_node("Shell/Layout/Content/Pages/ControlsPanel")
	controls_panel.practice = self
	controls_panel.shell = race_ui
	var physics_debug = race_ui.get_node("Shell/Layout/Content/Pages/PhysicsDebug")
	physics_debug.player = player
	physics_debug.shell = race_ui
	$HUD.add_child(race_ui)

func _physics_process(_delta: float) -> void:
	_update_pit_state()
	if rolling_start != null and session.status in [session.Status.FORMATION,session.Status.RUNNING]:
		rolling_start.step(_delta)
	if ai_session_clock.advance(_delta) <= 0.0: return
	if session.status == session.Status.FORMATION and formation_leader != null:
		var leader_position: Vector3 = $MileOval.to_local(formation_leader.global_position)
		if rolling_start == null and pace_car.clear_of_track and track_data.in_green_zone(leader_position):
			session.show_green()
	elif session.is_cooldown():
		if spectator_mode:
			_finish_spectator_broadcast()
		else:
			_finish_when_parked()
	elif spectator_mode and session_mode == "race" and session.status == session.Status.RUNNING:
		if lap_timing.entries.all(func(entry: Dictionary) -> bool: return entry.get("retired", false)):
			session.finish_race()

func _on_checkered_flag() -> void:
	if session_mode == "race":
		preload("res://shared/materials/grandstand_crowd.gd").cheer($MileOval,true)
	for entry in lap_timing.entries:
		var state = entry.car.player_state
		if state.pit_stall_state in [state.StallState.STOPPED, state.StallState.SERVICING]:
			state.park_after_race()

func _finish_when_parked() -> void:
	for entry in lap_timing.entries:
		var state = entry.car.player_state
		if not entry.get("retired", false) and state.pit_stall_state != state.StallState.STOPPED:
			return
	session.finish_race()

func _finish_spectator_broadcast() -> void:
	# Classify the field at the flag. AI pit-in and parking are a driving-session requirement.
	var latest_crossing: float = session.checkered_time
	for entry in lap_timing.entries:
		if not entry.get("retired", false) and not entry.car.player_state.cooling_down:
			return
		latest_crossing = maxf(latest_crossing, entry.get("checkered_time", 0.0))
	if lap_timing.clock >= maxf(session.checkered_time + SPECTATOR_CHECKERED_SECONDS, latest_crossing + 3.0):
		session.finish_race()

func _process(_delta: float) -> void:
	_update_camera_shadows()
	_update_hud()

func _update_camera_shadows() -> void:
	var tcam: bool = $InspectionCamera.tcam_active()
	if cockpit_shadows == driver_eye.current and tcam_shadows == tcam:
		return
	cockpit_shadows = driver_eye.current
	tcam_shadows = tcam
	sun.directional_shadow_max_distance = minf(track_shadow_distance,COCKPIT_SHADOW_DISTANCE_M) if cockpit_shadows else track_shadow_distance
	# Spend the near cascade on the cockpit and the cars immediately ahead.
	# Keep the full track distance on the T-cam, with a tighter first split for hands.
	var near_range := TCAM_NEAR_SHADOW_M if tcam_shadows else COCKPIT_NEAR_SHADOW_M
	sun.directional_shadow_split_1 = minf(track_shadow_split, near_range / sun.directional_shadow_max_distance) if cockpit_shadows or tcam_shadows else track_shadow_split
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS if cockpit_shadows and track_shadow_mode == DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS else track_shadow_mode

func _update_pit_state() -> void:
	if not spectator_mode:
		player.update_zone_state()

func _update_hud() -> void:
	$HUD/CooldownPrompt.visible = session.is_cooldown()
	if session.is_cooldown():
		var prompt := "Leader finished. Take the checkered flag"
		if spectator_mode:
			prompt = "Checkered flag"
		elif player_state.pit_stall_state == player_state.StallState.STOPPED or player.get_meta("retired", false):
			prompt = "Waiting for the field to return"
		elif player_state.cooling_down:
			prompt = "Cool-down lap. Return to your pit stall"
		$HUD/CooldownPrompt/Label.text = prompt + "   •   Esc: results"
	if spectator_mode:
		return
	# Use the same sampled position as the black box without sorting the field again.
	$HUD/Panel.refresh(self, $HUD/BlackBox.player_position + 1)

func _load_roster() -> bool:
	if not roster.load_roster(roster_file):
		return false
	var track_id: String = track_session_file.get_base_dir().get_file()
	var capacity: int = track_data.pit_boxes.size() - _player_slots()
	if ContentCatalog.tracks.get(track_id,{}).get("limit_roster_to_pit_boxes",false):
		roster.limit_to_capacity(capacity)
	if roster.entries.size() > capacity:
		roster.errors.append("Track needs one pit box per entrant")
	var profile_data: Dictionary = roster.read_json(track_session_file.get_base_dir()+"/ai/profiles.json")
	ai_profiles = profile_data.get("classes", {}) if profile_data.get("classes") is Dictionary else {}
	for entry in roster.entries:
		var profile = ai_profiles.get(entry.spec.ai_class)
		if not profile is Dictionary:
			roster.errors.append("Track has no AI profile for "+entry.spec.ai_class)
			continue
		for key in ["cornering_utilisation", "braking_utilisation", "braking_margin_m"]:
			var value = profile.get(key)
			if not (value is float or value is int) or not is_finite(float(value)) or value < 0 or (key != "braking_margin_m" and (value <= 0 or value > 1)):
				roster.errors.append("Invalid track AI profile: "+key)
		var factor = profile.get("minimum_cornering_factor",.8)
		if not (factor is float or factor is int) or not is_finite(float(factor)) or factor <= 0 or factor > 1:
			roster.errors.append("Invalid track AI profile: minimum_cornering_factor")
		for key in ["pit_cornering_utilisation","pit_minimum_cornering_factor","pit_braking_utilisation"]:
			if profile.has(key):
				var value = profile[key]
				if not (value is float or value is int) or not is_finite(float(value)) or value <= 0 or value > 1:
					roster.errors.append("Invalid track AI profile: "+key)
		for key in ["speed_plan_hz","steering_plan_hz"]:
			if profile.has(key):
				var value = profile[key]
				if not (value is int or value is float) or float(value) not in [15.0,30.0,60.0]:
					roster.errors.append("Invalid track AI profile: "+key)
		if profile.has("planning_full_rate_safety") and not profile.planning_full_rate_safety is bool:
			roster.errors.append("Invalid track AI profile: planning_full_rate_safety")
	return roster.errors.is_empty()

func _spawn_ai() -> void:
	var data = JSON.parse_string(FileAccess.get_file_as_string(track_session_file.get_base_dir()+"/ai/race_line.json"))
	if not data is Dictionary or not data.get("points") is Array or data.points.size() < 3:
		push_error("AI needs a valid race line")
		return
	var corridor_path := track_session_file.get_base_dir()+"/ai/racing_corridor.json"
	if FileAccess.file_exists(corridor_path):
		data["racing_corridor"] = JSON.parse_string(FileAccess.get_file_as_string(corridor_path))
	var corners_path := track_session_file.get_base_dir()+"/ai/corner_regions.json"
	if FileAccess.file_exists(corners_path):
		var corners = JSON.parse_string(FileAccess.get_file_as_string(corners_path))
		if corners is Dictionary:
			data["corner_regions"] = corners
		else:
			push_warning("Invalid corner regions: "+corners_path+"; using curvature fallback")
	var racecraft_path := track_session_file.get_base_dir()+"/ai/racecraft.json"
	if FileAccess.file_exists(racecraft_path):
		var racecraft_data = JSON.parse_string(FileAccess.get_file_as_string(racecraft_path))
		if racecraft_data is Dictionary and racecraft_data.get("schema_version") == 1 and racecraft_data.get("overrides") is Dictionary:
			data["racecraft_tuning"] = racecraft_data.overrides
		else:
			push_warning("Invalid racecraft overrides: "+racecraft_path)
	var use_icr2: bool = roster.data.get("ai_method", "bicycle") == "ICR2"
	data["profile_directory"] = track_session_file.get_base_dir()+"/ai/"
	var spawn_entries: Array[Dictionary] = roster.race_entries() if session_mode == "race" else roster.entries
	if session_mode == "race":
		spawn_entries = spawn_entries.duplicate()
		spawn_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return grid_ids.find(a.id) < grid_ids.find(b.id))
	for i in range(spawn_entries.size()):
		var pit_slot: int = track_data.ai_pit_index(i, spectator_mode)
		var entry: Dictionary = spawn_entries[i]
		var roster_index: int = roster.entries.find(entry)
		var grid_slot: int = grid_ids.find(entry.id)
		var vehicle = load(entry.spec.scene).instantiate()
		vehicle.set_script(load("res://game/vehicle/icr2_car.gd" if use_icr2 else "res://game/vehicle/player_bicycle.gd"))
		vehicle.human_controlled = false
		vehicle.name = "AI_"+entry.id
		vehicle.physics_components = entry.spec.components.duplicate(true)
		vehicle.set_meta("driver_name",entry.driver_name)
		vehicle.set_meta("roster_entry",entry)
		var visual: Node3D = vehicle.get_node("Visual")
		const ChassisBodywork = preload("res://content/vehicles/open_wheel/models/chassis_bodywork.gd")
		if visual is ChassisBodywork:
			visual.chassis = entry.get("chassis", "dallara")
		var state := Node.new()
		state.name = "PlayerState"
		state.set_script(load("res://game/vehicle/player_state.gd"))
		vehicle.add_child(state)
		add_child(vehicle)
		vehicle.global_transform = $MileOval.global_transform * (track_data.grid_transform(grid_slot) if session_mode == "race" else track_data.pit_box_transform(pit_slot))
		vehicle.track_data = track_data
		vehicle.track = $MileOval
		vehicle.wind_world_mps = wind.world_mps
		vehicle.player_state = state
		state.configure_fuel(vehicle.parameters.values,max_fuel_capacity_gal if session_mode == "race" else 0.0)
		_configure_track_fuel(state)
		state.assigned_pit_box_id = track_data.pit_boxes[pit_slot].id
		vehicle.update_zone_state()
		var livery: Texture2D = load(entry.livery) if entry.has("livery") else null
		preload("res://content/vehicles/open_wheel/liveries/apply_livery.gd").apply(visual,livery,Color.html(entry.colour))
		preload("res://content/vehicles/open_wheel/liveries/helmets.gd").apply(visual,entry.driver_name,Color.html(entry.colour))
		var excluded: Array[Node] = []
		if visual.has_meta("steering_wheel_pivot"):
			var steering_visual := preload("res://game/vehicle/ai_steering_visual.gd").new()
			if steering_visual.install(vehicle, visual):
				excluded.append(steering_visual)
			else:
				steering_visual.free()
		if batch_ai_visuals and vehicle.has_node("WheelVisuals") and not "--no-ai-visual-batches" in OS.get_cmdline_user_args():
			# Batch chassis pieces, leaving the steering and tyre branches active.
			for wheel in vehicle.get_node("WheelVisuals").wheels: excluded.append(wheel.node)
			var batching = preload("res://game/render/static_visual_batches.gd").new()
			batching.build(visual,excluded,0.0,true)
			vehicle.set_meta("visual_batches",batching)
		var driver := Node.new()
		driver.name = "Driver"
		driver.set_script(load("res://game/ai/icr2_driver.gd" if use_icr2 else "res://game/ai/oval_driver.gd"))
		vehicle.add_child(driver)
		var sampled: Dictionary = roster.sample(entry,active_seed)
		state.configure_tyre_wear(int(sampled.variation_seed))
		state.pit_fault_rng.seed = int(sampled.variation_seed) ^ 0x517FA017
		driver.configure_performance(sampled,ai_profiles[entry.spec.ai_class])
		driver.configure_strength(ai_strength)
		driver.configure(vehicle,data,4.0+6.0*(roster.entries.size()-1-roster_index))
		if not "--no-ai-motion-smoothing" in OS.get_cmdline_user_args():
			var smoothing = preload("res://game/render/ai_motion_smoothing.gd").new()
			smoothing.name = "AIMotionSmoothing"
			vehicle.add_child(smoothing)
			smoothing.configure(vehicle,driver)
			driver.visual_smoothing = smoothing
		# Round-robin phases balance traffic work over the shared physics clock.
		driver.traffic_phase = i
		if session_mode == "race":
			driver.configure_race_pits(session,$MileOval.global_transform*track_data.pit_box_transform(pit_slot))
			driver.start_formation(track_data.grid_lateral_offset(grid_slot), track_data.pace_speed_kph, track_data.grid_row(grid_slot))
			if session.is_pre_race():
				driver.set_physics_process(false)
		else:
			driver.configure_practice(session,int(sampled.variation_seed))
		vehicle.set_meta("sampled_ratings",sampled)
		ai_cars.append(vehicle)
	# All drivers above use the same race/corridor data and track transform.
	# Share exact-position projections so a packed field does not project each
	# opponent again for every observer. Position/index keys still invalidate
	# results immediately when a car moves or switches between pit/race modes.
	var traffic_projection_cache := {}
	var contact_filter = preload("res://game/ai/car_contact_filter.gd").new()
	var field := field_cars()
	contact_filter.configure(field)
	for vehicle in ai_cars:
		var driver = vehicle.get_node("Driver")
		driver.rivals.assign(field)
		driver.racecraft.projection_cache = traffic_projection_cache
		driver.contact_filter = contact_filter

	for vehicle in ai_cars:
		vehicle.get_node("Driver")._update_car_collisions()

func _on_green_flag() -> void:
	if session_mode == "race":
		preload("res://shared/materials/grandstand_crowd.gd").cheer($MileOval,false)
	lap_timing.reset_for_race()
	if rolling_start != null:
		if rolling_start.green_shown: return
		# Explicit session greens (e.g. diagnostic fixtures) bypass formation.
		rolling_start.complete = true
	for vehicle in ai_cars:
		vehicle.get_node("Driver").release_to_race()

func _notification(what: int) -> void:
	# Engine frame numbers keep increasing while the cars are stationary.
	if what == NOTIFICATION_PAUSED:
		paused_at_frame = Engine.get_physics_frames()
	elif what == NOTIFICATION_UNPAUSED and paused_at_frame >= 0:
		var elapsed := Engine.get_physics_frames() - paused_at_frame
		$MileOval.set_meta(&"paused_frames", int($MileOval.get_meta(&"paused_frames", 0)) + elapsed)
		paused_at_frame = -1

func _input(event: InputEvent) -> void:
	if not event is InputEventKey or not event.pressed or event.echo or event.is_command_or_control_pressed() or event.alt_pressed:
		return
	if event.keycode not in [KEY_ESCAPE, KEY_P, KEY_PAUSE] or not has_node("PauseMenu"):
		return
	if event.keycode == KEY_P and get_viewport().gui_get_focus_owner() is LineEdit:
		return
	# The pit monitor consumes Escape in its own input handler before this one.
	get_viewport().set_input_as_handled()
	if event.keycode == KEY_ESCAPE and $HUD/RaceUI.visible:
		$HUD/RaceUI.close_shell()
	elif event.keycode == KEY_ESCAPE and session.is_cooldown():
		session.finish_race()
	else:
		var track_id := track_session_file.get_base_dir().get_file()
		var title: String = ContentCatalog.tracks.get(track_id, {}).get("display_name", track_id.capitalize())
		$PauseMenu.open(title, session.display_name())

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo and (event.keycode == KEY_INSERT or event.physical_keycode == KEY_INSERT) and race_director != null:
		var race_ui := get_node_or_null("HUD/RaceUI") as Control
		if race_ui == null or not race_ui.visible:
			race_director.set_enabled(true)
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_F8:
		if race_control != null:
			race_control.call_caution("Manual caution")
		get_viewport().set_input_as_handled()
	if event is InputEventKey and event.pressed and not event.echo and event.keycode == KEY_R and player.driving_enabled:
		if session.is_pre_race():
			return
		if qualifying_control != null:
			qualifying_control.end_attempt("Reset to garage")
			get_viewport().set_input_as_handled()
			return
		player.global_transform = $MileOval.global_transform * (track_data.grid_transform(player_grid_slot) if session_mode == "race" and session.status == session.Status.FORMATION else track_data.pit_box_transform())
		player.reset_dynamics()
		if session.session_type != session.SessionType.RACE:
			player_state.park_in_stall()
		player_state.speed_mps = 0
		player.get_node("Visual").basis = Basis.IDENTITY
		player.get_node("Cockpit").basis = Basis.IDENTITY
		lap_timing.invalidate(player)
		_update_pit_state()

func _add_limiter_end_marker() -> void:
	var line := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = Vector3(.3,.025,10)
	line.mesh = box
	line.position = Vector3(track_data.speed_exit_x,.04,101)
	if track_data.path_based_pits:
		line.transform = track_data.limiter_pose
		box.size = Vector3(10,.025,.3)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.2,1,0.25)
	line.material_override = material
	$MileOval.add_child(line)
	var sign := Label3D.new()
	sign.text = "END %.0f MPH\nFULL SPEED" % (track_data.speed_limit_kph/1.609344)
	sign.font_size = 64
	sign.pixel_size = .012
	sign.position = Vector3(track_data.speed_exit_x,2.2,94.5)
	sign.rotation.y = -PI / 2
	if track_data.path_based_pits:
		sign.transform = track_data.limiter_pose
		sign.position += sign.basis.x*7+Vector3.UP*2.2
	$MileOval.add_child(sign)
