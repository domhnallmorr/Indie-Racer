extends Node3D
## One signalman per assigned pit stall. Local +Z faces the apron, -X faces traffic.
const BLACK := Color("181b20")
const WHITE := Color("eeeae0")
var session: Node
var holders: Array[Dictionary] = []
const Mechanic := preload("res://content/vehicles/open_wheel/pit_crew/mechanic.gd")
const SIGNALMAN := preload("res://content/vehicles/open_wheel/pit_crew/signalman.glb")

func configure(race: Node,entries: Array,stations: Array) -> void:
	session = race
	var stalls := {}
	for station in stations:
		stalls[station.get_meta("pit_box_id")] = to_local(station.global_position).x
	var cube := BoxMesh.new()
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	cube.material = material
	for entry in entries:
		var id = entry.car.player_state.assigned_pit_box_id
		if not stalls.has(id): continue
		var info: Dictionary = entry.car.get_meta("roster_entry",{})
		var man := MultiMeshInstance3D.new()
		man.name = "Signalman%d"%holders.size()
		add_child(man)
		# Stand towards the exit end of each box to clear the pylon flares.
		man.position = Vector3(stalls[id]+5.25,.06,get_parent().get_node("ScoringPylon").position.z+.13)
		var parts := MultiMesh.new()
		parts.mesh = cube
		parts.use_colors = true
		parts.transform_format = MultiMesh.TRANSFORM_3D
		parts.instance_count = 3
		man.multimesh = parts
		var number := Label3D.new()
		number.text = str(info.get("number","P"))
		number.font_size = 72
		number.pixel_size = .006
		number.outline_size = 0
		number.modulate = Color("fff365")
		number.alpha_cut = Label3D.ALPHA_CUT_DISCARD
		number.visibility_range_end = 200
		man.add_child(number)
		var team := Color.html(info.get("colour","#31549b"))
		var finish := ShaderMaterial.new()
		finish.shader = preload("res://content/vehicles/open_wheel/pit_crew/mechanic.gdshader")
		finish.set_shader_parameter("team_colour",team)
		finish.set_shader_parameter("trim_colour",BLACK if team.get_luminance() > .5 else WHITE)
		var figure := Mechanic.new()
		man.add_child(figure)
		figure.rotation.y = PI
		figure.setup(finish,holders.size()*2.4,"",SIGNALMAN)
		var holder := {"entry":entry,"man":man,"number":number,"reach":0.0,
			"team":team,"figure":figure}
		holders.append(holder)
		_pose(holder,0.0)
	visible = false

func _process(delta: float) -> void:
	visible = session.status in [session.Status.RUNNING,session.Status.COOLDOWN]
	if not visible: return
	for holder in holders:
		var entry: Dictionary = holder.entry
		var car := to_local(entry.car.global_position)
		var distance: float = holder.man.position.x-car.x
		var show_board: bool = distance > 0 and distance < 165 and car.z > 340.13 and car.z < 366 \
			and not entry.car.player_state.is_in_pit_lane and not entry.get("retired",false) \
			and not entry.has("checkered_time")
		var reach := move_toward(holder.reach,1.0 if show_board else 0.0,delta*(1.9 if show_board else 1.4))
		if reach == holder.reach: continue
		holder.reach = reach
		_pose(holder,smoothstep(0,1,reach))

func _pose(holder: Dictionary,t: float) -> void:
	var figure: Mechanic = holder.figure
	# Rotate the shoulders into the reach while keeping both boots planted.
	figure.body(0,0,0,0,.065+.26*t,-.17-.36*t)
	var look := Basis(Vector3.UP,-1.15-.18*t)*Basis(Vector3.RIGHT,-.04)
	figure._joint("Head",figure.waist+figure.torso.y*.51,look)

	var face := Basis(Vector3.UP,lerpf(-.22,-1.31,t))
	var grip := Vector3(-.055,1.0+.45*t,.25+.37*t)
	var centre := grip+face.x*.81
	# Convert each grip to the mechanic's -Z forward frame. The wrist sits
	# behind the handle so the gloved fingers cross it as the board turns.
	for side: float in [-1,1]:
		var hand := figure.basis.inverse()*(grip-face.x*side*.125)
		var fingers := Vector3(-side*.28,-.35,-1).normalized()
		figure.arm(side,hand-fingers*.08,fingers)

	var parts: MultiMesh = holder.man.multimesh
	parts.set_instance_transform(0,Transform3D(face.scaled_local(Vector3(.73,.034,.034)),grip+face.x*.135))
	parts.set_instance_color(0,WHITE)
	parts.set_instance_transform(1,Transform3D(face.scaled_local(Vector3(.88,.60,.045)),centre))
	parts.set_instance_color(1,BLACK)
	parts.set_instance_transform(2,Transform3D(face.scaled_local(Vector3(.86,.067,.05)),centre+Vector3.UP*.255))
	parts.set_instance_color(2,holder.team)
	holder.number.transform = Transform3D(face,centre+face.z*.028-Vector3.UP*.025)
