@tool
extends Node3D
## Approximate IMS stand groups from the official map, fitted to the imported oval.
## Material-batched scenery only: the racing surface and collision remain separate.
const LAP := 4023.36
const MAIN_START := 3316.068591024613+440.0
const MAIN_END := LAP+(298.3028649329201+700.9263297900769)*.5
# The Pagoda's widest roof is 66.45 m along the straight.
const TERRACE_END := LAP-33.225-20.0
const TERRACE_LENGTH := 380.0
const TERRACE_SHIFT := (43.0-(21.5+.55))*.5
const VISTA_TREAD := .78
const VISTA_RISE := .35
const VISTA_BASE := 2.45
# Front setback, paired seating sections, first bay with an upper deck.
const NORTH_VISTAS := {
	"Northeast Vista": [14.0,25,20],
	"North Vista": [12.0,8,8],
	"Northwest Vista": [18.0,10,0],
}
const CROWD_SHADER = preload("res://content/tracks/phoenix/crowd_sprite.gdshader")
const CROWD_SHIRTS := ["aa5650","476c88","c7bc9f","8e999b","c7a361","527361","a3a29b"]
const CROWD_SEAT_SPACING := .63
const CROWD_FILL := .58
const CROWD_BAYS_PER_BATCH := 4
const FLAG_SHADER = preload("res://content/tracks/indianapolis/grandstand_flags.gdshader")
const FLAG_COLORS := ["168342","f1f0e9","1556a5","eeeeee","c32a32","272830","eebd23"]
const FLAG_WIDTH := 1.65
const FLAG_POLE_HEIGHT := 2.65
const FLAG_SPACING := 14.0
const ASPHALT = preload("res://content/tracks/indianapolis/asphalt.gdshader")
const GasolineAlley = preload("res://content/tracks/indianapolis/gasoline_alley.gd")
# Name, start/end distance, rows, canopy, infield side. Unwrapped frontstretch
# intervals cross start/finish; the long east backstretch intentionally stays open.
const STANDS := [
	["Paddock",MAIN_START,LAP+65.0,44,true,false],
	["A Stand",LAP+65.0,LAP+190.0,44,true,false],
	["B Stand",LAP+190.0,LAP+298.3028649329201,44,true,false],
	["E Stand",LAP+298.3028649329201,MAIN_END,44,true,false],
	["Southwest Vista",515.0,690.0,32,false,false],
	["South Vista",705.0,890.0,32,false,false],
	["G Stand",905.0,995.0,24,false,false],
	# Leave the Turn 2 exit footprint for the VIP suites and a clearance gap.
	["Southeast Vista",1010.0,1220.0,32,false,false],
	["Northeast Vista",2240.0,2700.0,34,false,false],
	["North Vista",2715.0,2895.0,32,false,false],
	["Northwest Vista",2910.0,3270.0,34,false,false],
	["J Stand",3285.0,3385.0,30,false,false],
	["H Stand",3400.0,3490.0,30,false,false],
	["C Stand",MAIN_START-180.0,MAIN_START-10.0,34,true,false],
	["Tower Terrace",TERRACE_END-TERRACE_LENGTH,TERRACE_END,40,false,true],
	["Pit Road Terrace",LAP+70.0,LAP+235.0,18,false,true],
	["First Turn Terrace",421.0,518.0,8,false,true],
]
var _road: Array = []
var _outer_wall: Array = []
var _paving_material: ShaderMaterial
var _builders: Dictionary = {}
var _frames: Dictionary = {}
var _materials: Dictionary = {}
var _origin := Vector3.ZERO
var _inside := false
var _level_seating := false
var _lateral_shift := 0.0
var _container: Node3D
var _show_crowd := false
var _crowd_rng := RandomNumberGenerator.new()
var _crowd_quad: QuadMesh
var _flag_material: ShaderMaterial
var _flag_mesh: ArrayMesh

func _ready() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/geometry.json"))
	for strip in data.strips:
		if strip.name == "RacingSurface":
			_road = strip.rows
		elif strip.name == "OuterWall":
			_outer_wall = strip.rows
	if _road.is_empty():
		return
	_paving_material = ShaderMaterial.new()
	_paving_material.shader = ASPHALT
	_paving_material.set_shader_parameter("asphalt_tone",Color("8b8981"))
	_paving_material.set_shader_parameter("concrete_panel_m",8.0)
	for pair in [["Concrete","969b98"],["Benches","c9cfce"],["Steel","566564"],
			["Roof","cbd1ce"],["Fascia","eeeae0"],["Underside","4e5b59"]]:
		_materials[pair[0]] = _material(pair[1])
	_materials["SuiteGlass"] = _material("263c44")
	_materials["RedSeats"] = _material("96524b")
	_materials["CreamSeats"] = _material("d7d0b7")
	var aluminum := _material("8c9495")
	aluminum.metallic_specular = .10
	_materials["Aluminum"] = aluminum
	_show_crowd = not Engine.is_editor_hint() and str(get_tree().root.get_meta("roster_selection", {}).get("session_mode","practice")) == "race"
	if _show_crowd:
		var material := ShaderMaterial.new()
		material.shader = CROWD_SHADER
		_crowd_quad = QuadMesh.new()
		_crowd_quad.size = Vector2(.64,1.22)
		_crowd_quad.material = material
	_flag_material = ShaderMaterial.new()
	_flag_material.shader = FLAG_SHADER
	_flag_mesh = _make_flag_mesh()
	add_to_group("track_wind_visuals")
	for stand in STANDS:
		_build_stand(stand)
	_frames.clear()

func _build_stand(spec: Array) -> void:
	var stand_name := str(spec[0])
	var first := float(spec[1])
	_crowd_rng.seed = 20010527+roundi(first)
	var end := float(spec[2])
	var rows := int(spec[3])
	var roofed := bool(spec[4])
	_inside = bool(spec[5])
	_level_seating = NORTH_VISTAS.has(stand_name)
	_lateral_shift = -TERRACE_SHIFT if stand_name == "Tower Terrace" else 0.0
	_frames.clear()
	_container = Node3D.new()
	_container.name = stand_name.replace(" ","")
	_origin = _point((first+end)*.5,0,0)
	_container.position = _origin
	_container.set_meta("stand_name",spec[0])
	_container.set_meta("rows",rows)
	_container.set_meta("roofed",roofed)
	add_child(_container)
	_builders.clear()
	if stand_name == "Tower Terrace":
		_build_tower_terrace(first,end)
		return
	if stand_name == "First Turn Terrace":
		_build_first_turn_terrace(first,end,rows)
		return
	if _level_seating:
		_build_north_vista(first,end,rows,NORTH_VISTAS[stand_name])
		return
	var enclosed := stand_name == "C Stand"
	for key in _materials:
		if key == "Aluminum": continue
		if not enclosed and key in ["SuiteGlass","RedSeats","CreamSeats"]: continue
		if not roofed and key in ["Roof","Underside"]:
			continue
		var builder := SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		builder.set_material(_materials[key])
		_builders[key] = builder
	if roofed:
		_build_double_tier(first,end,enclosed)
		_commit_meshes()
		_builders.clear()
		return
	var sections := [Vector2(first,end)]
	var section_ends: Array[float] = [first,end]
	if stand_name == "Pit Road Terrace":
		var opening_start := LAP+GasolineAlley.ENTRANCE_STATION-GasolineAlley.ENTRANCE_WIDTH*.5
		var opening_end := LAP+GasolineAlley.ENTRANCE_STATION+GasolineAlley.ENTRANCE_WIDTH*.5
		sections = [Vector2(first,opening_start),Vector2(opening_end,end)]
		section_ends.append_array([opening_start,opening_end])
	var bay_bounds: Array[Vector2] = []
	for section: Vector2 in sections:
		var count := ceili((section.y-section.x)/22.0)
		for i in range(count):
			bay_bounds.append(Vector2(lerpf(section.x,section.y,float(i)/count),
				lerpf(section.x,section.y,float(i+1)/count)))
	var front := 8.0 if not _inside else 43.0
	var tread := .86
	var rise := .46
	var base := 3.0 if roofed else 1.8
	var rear := front+rows*tread
	var top := base+(rows-1)*rise
	_build_paving(sections,front-2.0,rear+8.0)
	var crowd_seats := PackedVector3Array()
	for bay in range(bay_bounds.size()):
		var a := bay_bounds[bay].x
		var b := bay_bounds[bay].y
		# Treads and risers follow the actual wall, including the curved vistas.
		_ribbon("Concrete",a,b,front,0,front,base-rise)
		for row in range(rows):
			var d := front+row*tread
			var h := base+row*rise
			_ribbon("Concrete",a,b,d,h,d+tread,h)
			_ribbon("Concrete",a,b,d,h-rise,d,h)
			_ribbon("Benches",a+1,b-1,d+.38,h+.30,d+.73,h+.30)
			if _show_crowd:
				_append_crowd_row(crowd_seats,a,b,d+.51,h+.60,row)
			# Half-steps through a 2 m aisle between seating blocks.
			_box("Concrete",a,a+1,d,d+tread*.5,h-rise*.5,h)
		_ribbon("Concrete",a,b,rear,top,rear+2.5,top)
		_flush_crowd_batch(crowd_seats,bay,bay_bounds.size())
		# Open steel skeleton, diagonal rakers and railings.
		for s in [a+.2,(a+b)*.5]:
			for d in [front+.2,(front+rear)*.5,rear+2.2]:
				var h := minf(top,base+(d-front)/tread*rise)
				_beam(_point(s,d,0),_point(s,d,h),.22)
			_beam(_point(s,front,base-.25),_point(s,rear,top-.25),.22)
			_beam(_point(s,front+2,0),_point(s,rear,top-.25),.14)
			_beam(_point(s,rear+2.2,0),_point(s,front+5,base+3),.14)
			_beam(_point(s,rear+2.4,top),_point(s,rear+2.4,top+1.1),.06)
		for height in [.55,1.1]:
			_ribbon("Steel",a,b,rear+2.4,top+height,rear+2.46,top+height+.05)
		_beam(_point(a+.18,front,base+1),_point(a+.18,rear,top+1),.055)
		for row in range(0,rows,5):
			var d := front+row*tread
			var h := base+row*rise
			_beam(_point(a+.18,d,h),_point(a+.18,d,h+1),.055)
		# Light-coloured cantilever canopy over the upper/penthouse seating.
		if roofed:
			var lip := front+12
			var ceiling := top+5.5
			_ribbon("Roof",a,b,lip,ceiling,rear+4,ceiling+1.5)
			_ribbon("Underside",a,b,lip,ceiling-.22,rear+4,ceiling+1.28)
			_box("Fascia",a,b,lip-.15,lip+.15,ceiling-.7,ceiling+.12)
			_box("Fascia",a,b,rear+3.7,rear+4,ceiling+.6,ceiling+1.5)
			_beam(_point(a+.25,rear+2,0),_point(a+.25,rear+2,ceiling+1.2),.35)
			_beam(_point(a+.25,lip,ceiling-.4),_point(a+.25,rear+2,ceiling+1.2),.25)
			_beam(_point(a+.25,lip+3,ceiling-.3),_point(a+.25,rear+2,top+1),.18)
		# High rear fascia and periodic stair towers break up the long sections.
		_ribbon("Fascia",a,b,rear+2.5,top-.8,rear+2.5,top+.2)
		if bay%4 == 1:
			_box("Concrete",a+2,a+6,rear+2.5,rear+6.5,0,top)
	for s in section_ends:
		_beam(_point(s,front,base+1),_point(s,rear,top+1),.07)
		for row in range(rows):
			var d := front+row*tread
			var h := base+row*rise
			_quad("Concrete",_point(s,d,h-.46),_point(s,d+tread,h-.46),_point(s,d+tread,h),_point(s,d,h))
	_commit_meshes()
	var sign := Label3D.new()
	sign.name = "StandName"
	sign.text = str(spec[0]).to_upper()
	sign.font_size = 64
	sign.pixel_size = .018
	sign.outline_size = 0
	sign.modulate = Color("233834")
	var middle := (first+end)*.5
	var sign_d := front+11.75 if roofed else front-.15
	var sign_h := top+5.3 if roofed else base-.65
	sign.position = _point(middle,sign_d,sign_h)-_origin
	_container.add_child(sign)
	var outward := (_point(middle,1,1)-_point(middle,0,1)).normalized()
	sign.look_at(sign.global_position-outward,Vector3.UP,true)
	_builders.clear()

func _build_north_vista(first: float,end: float,rows: int,layout: Array) -> void:
	var front := float(layout[0])
	var bays := int(layout[1])
	var first_deck_bay := int(layout[2])
	var rear := front+rows*VISTA_TREAD
	_build_paving([Vector2(first,end)],front-2.0,rear+7.0)
	var top := VISTA_BASE+(rows-1)*VISTA_RISE
	var bay_length := (end-first)/bays
	var crowd_seats := PackedVector3Array()
	var flag_positions := PackedVector3Array()
	_begin_batches(["Concrete","Aluminum","Steel"])
	for bay in range(bays):
		var a := first+bay*bay_length
		var b := a+bay_length
		var before_deck_gap := first_deck_bay < bays and bay == first_deck_bay-1
		var after_deck_gap := first_deck_bay > 0 and bay == first_deck_bay
		if before_deck_gap:
			b -= 1.65
		if after_deck_gap:
			a += 1.65
		var middle := (a+b)*.5
		# The front walkway is raised, with daylight between its columns.
		_box("Concrete",a,b,front-2.0,front,VISTA_BASE-.22,VISTA_BASE)
		_vista_guardrail(a,b,front-1.95,VISTA_BASE)
		for row in range(rows):
			var d := front+row*VISTA_TREAD
			var h := VISTA_BASE+row*VISTA_RISE
			_ribbon("Aluminum",a,b,d,h,d+VISTA_TREAD,h)
			if row > 0:
				_ribbon("Aluminum",a,b,d,h-VISTA_RISE,d,h)
			# Narrow central joints distinguish the two numbered sections.
			for section in [[a+.85,middle-.07],[middle+.07,b-.85]]:
				_ribbon("Aluminum",section[0],section[1],d+.39,h+.31,d+.73,h+.31)
				_ribbon("Aluminum",section[0],section[1],d+.39,h+.26,d+.39,h+.31)
			if bay > 0 and row < rows-1:
				_box("Concrete",a-.66,a+.66,d+VISTA_TREAD*.5,d+VISTA_TREAD,h,h+VISTA_RISE*.5)
			if _show_crowd:
				for seat in range(floori((b-a-2.2)/CROWD_SEAT_SPACING)):
					var s := a+1.1+(seat+.5)*CROWD_SEAT_SPACING
					if absf(s-middle) > .28 and _crowd_rng.randf() < CROWD_FILL:
						crowd_seats.append(Vector3(s,d+.51,h+.60))
		_box("Concrete",a,b,rear,rear+1.65,top-.24,top)
		var rail_start := a
		if bay >= first_deck_bay:
			_vista_guardrail(a,a+3.0,rear+1.6,top)
			rail_start = a+4.65
		if bay%3 == 1:
			var stair := _vista_rear_stair(a+2.0,b-2.0,rear+1.55,top)
			_vista_guardrail(rail_start,stair,rear+1.6,top)
			rail_start = stair+1.8
		_vista_guardrail(rail_start,b,rear+1.6,top)
		for s in [a,middle]:
			_beam(_point(s,front,VISTA_BASE-.18),_point(s,rear,top-.18),.26)
			for fraction in [.0,.33,.67,1.0]:
				var depth := lerpf(front-.9,rear+1.45,fraction)
				var height := lerpf(VISTA_BASE,top,fraction)-.22
				_box("Concrete",s-.27,s+.27,depth-.27,depth+.27,.04,.28)
				_beam(_point(s,depth,.20),_point(s,depth,height),.23)
			_beam(_point(s,front+.7,.35),_point(s,lerpf(front,rear,.67),top*.68),.12)
		for span in [[a,middle],[middle,b]]:
			_beam(_point(span[0],rear+1.45,.45),_point(span[1],rear+1.45,top-.4),.13)
			_beam(_point(span[1],rear+1.45,.45),_point(span[0],rear+1.45,top-.4),.13)
		for h in [VISTA_BASE-.28,top*.53,top-.28]:
			_ribbon("Steel",a,b,rear+1.37,h,rear+1.53,h+.15)
		if bay > 0:
			_vista_aisle(a,front,rows)
		if before_deck_gap:
			_vista_aisle(b-.12,front,rows)
			_beam(_point(b,rear+1.45,.15),_point(b,rear+1.45,top),.25)
		var has_deck := bay >= first_deck_bay
		if has_deck:
			_vista_deck(a,b,rear,top,bay == first_deck_bay,bay == bays-1)
		var flag_count := ceili((b-a)/FLAG_SPACING)
		var flag_spacing := (b-a)/flag_count
		var pole_depth := rear+5.51 if has_deck else rear+1.57
		var pole_base := top+1.05 if has_deck else top
		for i in range(flag_count):
			var s := a+(i+.5)*flag_spacing
			flag_positions.append(_flag_pole(s,pole_depth,pole_base))
		_flush_crowd_batch(crowd_seats,bay,bays)
	# Finish the end frames and keep rails inside the seating footprint.
	for s in [first+.12,end-.12]:
		_vista_aisle(s,front,rows)
		_beam(_point(s,rear+1.45,.15),_point(s,rear+1.45,top),.25)
		_beam(_point(s,front-.9,.15),_point(s,front-.9,VISTA_BASE),.25)
	_commit_meshes()
	_builders.clear()
	_add_flags(flag_positions,floori(first/FLAG_SPACING))

func _flag_pole(s: float,depth: float,base: float) -> Vector3:
	var pole_top := _point(s,depth,base+FLAG_POLE_HEIGHT)
	_beam(_point(s,depth,base-.18),pole_top,.075)
	return pole_top-_origin-Vector3.UP*.13

func _make_flag_mesh() -> ArrayMesh:
	var cloth := SurfaceTool.new()
	cloth.begin(Mesh.PRIMITIVE_TRIANGLES)
	cloth.set_material(_flag_material)
	for segment in range(12):
		var left := segment/12.0
		var right := (segment+1)/12.0
		for uv in [Vector2(left,0),Vector2(right,1),Vector2(right,0),
			Vector2(left,0),Vector2(left,1),Vector2(right,1)]:
			cloth.set_uv(uv)
			cloth.set_normal(Vector3.FORWARD)
			cloth.add_vertex(Vector3(uv.x*FLAG_WIDTH,-uv.y*.92,0))
	return cloth.commit()

func _add_flags(positions: PackedVector3Array,first_flag: int) -> void:
	var cloth := MultiMesh.new()
	cloth.transform_format = MultiMesh.TRANSFORM_3D
	cloth.use_colors = true
	cloth.use_custom_data = true
	cloth.mesh = _flag_mesh
	cloth.instance_count = positions.size()
	# IMS's racing-flag mix. The pole positions and sequence are fitted to the scenery.
	for i in range(positions.size()):
		var kind := (first_flag+i)%FLAG_COLORS.size()
		cloth.set_instance_transform(i,Transform3D(Basis.IDENTITY,positions[i]))
		cloth.set_instance_color(i,Color(FLAG_COLORS[kind]))
		cloth.set_instance_custom_data(i,Color(kind/8.0,fposmod(i*.618,1.0),0,1))
	var flags := MultiMeshInstance3D.new()
	flags.name = "GrandstandFlags"
	flags.multimesh = cloth
	flags.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	flags.extra_cull_margin = 2.0
	_container.add_child(flags)

func set_track_wind(world_mps: Vector3) -> void:
	# Keep a light local flutter at the top of the stands during calm sessions.
	var local_wind := (global_basis.inverse()*world_mps).slide(Vector3.UP)
	var breeze := Vector2(local_wind.x,local_wind.z)
	var speed := breeze.length()
	_flag_material.set_shader_parameter("wind_direction",breeze/speed if speed >= .1 else Vector2(.707107,.707107))
	_flag_material.set_shader_parameter("wind_strength",minf(speed/10.0,1.0) if speed >= .1 else .22)

func _append_crowd_row(seats: PackedVector3Array,a: float,b: float,d: float,h: float,row: int) -> void:
	var stagger := .08 if row%2 == 0 else -.08
	for seat in range(floori((b-a-2.2)/CROWD_SEAT_SPACING)):
		if _crowd_rng.randf() < CROWD_FILL:
			seats.append(Vector3(a+1.1+(seat+.5)*CROWD_SEAT_SPACING+stagger,d,h))

func _flush_crowd_batch(seats: PackedVector3Array,bay: int,bays: int) -> void:
	if seats.is_empty() or ((bay+1)%CROWD_BAYS_PER_BATCH != 0 and bay != bays-1):
		return
	var sprites := MultiMesh.new()
	sprites.transform_format = MultiMesh.TRANSFORM_3D
	sprites.use_colors = true
	sprites.use_custom_data = true
	sprites.mesh = _crowd_quad
	sprites.instance_count = seats.size()
	for i in range(seats.size()):
		var seat := seats[i]
		var position := _point(seat.x,seat.y,seat.z)
		var outward := (_point(seat.x,seat.y+1.0,seat.z)-position).normalized()
		var basis := Basis(Vector3.UP.cross(outward),Vector3.UP,outward)
		basis = basis.scaled(Vector3.ONE*_crowd_rng.randf_range(.92,1.06))
		sprites.set_instance_transform(i,Transform3D(basis,position-_origin))
		sprites.set_instance_color(i,Color(CROWD_SHIRTS[_crowd_rng.randi_range(0,CROWD_SHIRTS.size()-1)]))
		sprites.set_instance_custom_data(i,Color(_crowd_rng.randf(),_crowd_rng.randf(),_crowd_rng.randf(),_crowd_rng.randf()))
	var crowd := MultiMeshInstance3D.new()
	crowd.name = "RaceCrowd%d" % _container.get_child_count()
	crowd.multimesh = sprites
	crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_container.add_child(crowd)
	seats.clear()

func _vista_aisle(s: float,front: float,rows: int) -> void:
	_beam(_point(s,front,VISTA_BASE+.98),_point(s,front+rows*VISTA_TREAD,VISTA_BASE+(rows-1)*VISTA_RISE+.98),.06)
	for row in range(0,rows,4):
		var d := front+row*VISTA_TREAD
		var h := VISTA_BASE+row*VISTA_RISE
		_beam(_point(s,d,h),_point(s,d,h+.98),.055)

func _vista_guardrail(a: float,b: float,d: float,h: float) -> void:
	for level in [.48,1.04]:
		_ribbon("Steel",a,b,d-.03,h+level,d+.03,h+level+.06)
	var posts := ceili((b-a)/2.8)
	for i in range(posts+1):
		var s := lerpf(a,b,float(i)/posts)
		_beam(_point(s,d,h),_point(s,d,h+1.1),.065)

func _vista_rear_stair(a: float,b: float,rear: float,top: float) -> float:
	var run := minf(13.5,b-a-2.6)
	var high_end := a+run
	var landing_height := top*.5
	_box("Concrete",a-1.6,a,rear+.2,rear+4.0,landing_height-.22,landing_height)
	_box("Concrete",high_end,high_end+1.8,rear-.16,rear+1.95,top-.22,top)
	for flight in range(2):
		var depth := rear+2.25 if flight == 0 else rear+.2
		var low := .04 if flight == 0 else landing_height
		var high := landing_height if flight == 0 else top
		var steps := ceili((high-low)/.195)
		var start := high_end if flight == 0 else a
		var finish := a if flight == 0 else high_end
		for step in range(steps):
			var s0 := lerpf(start,finish,float(step)/steps)
			var s1 := lerpf(start,finish,float(step+1)/steps)
			var h := lerpf(low,high,float(step+1)/steps)
			_box("Concrete",minf(s0,s1),maxf(s0,s1),depth,depth+1.75,h-.13,h)
			if step%5 == 0:
				for d in [depth,depth+1.75]:
					_beam(_point(s0,d,h),_point(s0,d,h+1.0),.055)
		for d in [depth,depth+1.75]:
			_beam(_point(start,d,low+.02),_point(finish,d,high-.18),.17)
			_beam(_point(start,d,low+1.1),_point(finish,d,high+1.1),.065)
	_vista_guardrail(a-1.6,a,rear+3.98,landing_height)
	for d in [rear+.2,rear+3.98]:
		_beam(_point(a-1.52,d,.12),_point(a-1.52,d,landing_height),.18)
	_beam(_point(high_end+1.65,rear+1.9,.12),_point(high_end+1.65,rear+1.9,top),.18)
	return high_end

func _vista_deck(a: float,b: float,rear: float,top: float,starts: bool,ends: bool) -> void:
	var front := rear+1.65
	var back := rear+5.55
	var floor_height := top+1.05
	_box("Concrete",a,b,front,back,floor_height-.23,floor_height)
	_vista_guardrail(a,a+3.0,front,floor_height)
	_vista_guardrail(a+4.65,b,front,floor_height)
	_vista_guardrail(a,b,back,floor_height)
	for step in range(6):
		var d := front-(6-step)*.24
		var h := top+(step+1)*.175
		_box("Concrete",a+3.0,a+4.65,d,d+.24,h-.175,h)
	for s in [a+3.0,a+4.65]:
		_beam(_point(s,front-1.44,top+1.04),_point(s,front,floor_height+1.04),.06)
	for row in range(2):
		var d := front+.75+row*1.11
		var h := floor_height+.34+row*.17
		for section in [[a+.8,a+2.85],[a+4.8,b-.8]]:
			_ribbon("Aluminum",section[0],section[1],d,h,d+.40,h)
			_ribbon("Aluminum",section[0],section[1],d+.40,h+.10,d+.46,h+.49)
	for s in [(a+b)*.5,a]:
		_beam(_point(s,back-.08,.15),_point(s,back-.08,floor_height-.2),.22)
		_beam(_point(s,rear+1.45,top-2.0),_point(s,back-.08,floor_height-.2),.15)
	if starts:
		_beam(_point(a,front,floor_height+1.07),_point(a,back,floor_height+1.07),.065)
	if ends:
		_beam(_point(b,front,floor_height+1.07),_point(b,back,floor_height+1.07),.065)
		_beam(_point(b,back-.08,.15),_point(b,back-.08,floor_height-.2),.22)

func _commit_meshes() -> void:
	for key in _builders:
		var builder: SurfaceTool = _builders[key]
		builder.generate_normals()
		var mesh := MeshInstance3D.new()
		mesh.name = key
		mesh.mesh = builder.commit()
		_container.add_child(mesh)

func _begin_batches(keys: Array) -> void:
	_builders.clear()
	for key in keys:
		var builder := SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		builder.set_material(_materials[key])
		_builders[key] = builder

func _terrace_seating(a: float,b: float,front: float,base: float,rows: int,rise: float,crowd_seats: PackedVector3Array) -> void:
	var rear := front+rows*.82
	var top := base+(rows-1)*rise
	for row in range(rows):
		var d := front+row*.82
		var h := base+row*rise
		_ribbon("Concrete",a,b,d,h,d+.82,h)
		_ribbon("Concrete",a,b,d,h-rise,d,h)
		_ribbon("Benches",a+1,b-1,d+.30,h+.32,d+.70,h+.32)
		_ribbon("Benches",a+1,b-1,d+.70,h+.32,d+.73,h+.65)
		if _show_crowd:
			_append_crowd_row(crowd_seats,a,b,d+.51,h+.60,row)
		_box("Concrete",a,a+1,d,d+.41,h-rise*.5,h)
		if row%4 == 0:
			_beam(_point(a+.65,d,h),_point(a+.65,d,h+1),.045)
	_beam(_point(a+.65,front,base+1),_point(a+.65,rear,top+1),.045)
	_ribbon("Concrete",a,b,rear,top,rear+1.8,top)
	for d in [front,rear+1.7]:
		var h := base if d == front else top
		for height in [.55,1.05]:
			_ribbon("Steel",a,b,d,h+height,d+.05,h+height+.045)
		for s in [a+.6,(a+b)*.5,b-.6]:
			_beam(_point(s,d,h),_point(s,d,h+1.05),.05)
	for s in [a,(a+b)*.5,b]:
		_beam(_point(s,front,base-.25),_point(s,rear,top-.25),.22)
		_beam(_point(s,front,base-1.0),_point(s,rear,top-1.0),.14)
		for segment in range(6):
			var d0 := lerpf(front,rear,segment/6.0)
			var d1 := lerpf(front,rear,(segment+1)/6.0)
			var h0 := lerpf(base,top,segment/6.0)
			var h1 := lerpf(base,top,(segment+1)/6.0)
			_beam(_point(s,d0,h0-.25),_point(s,d1,h1-1.0),.075)

func _build_tower_terrace(first: float,end: float) -> void:
	var terrace := _container
	terrace.set_meta("start_distance_m",first)
	terrace.set_meta("end_distance_m",end)
	terrace.set_meta("upper_sections",6)
	terrace.set_meta("upper_section_gap_m",7.0)
	terrace.set_meta("pagoda_gap_m",20.0)
	terrace.set_meta("front_offset_m",43.0-TERRACE_SHIFT)
	terrace.set_meta("pit_wall_clearance_m",43.0-TERRACE_SHIFT-22.05)
	# Broad continuous lower seating, safely behind the pit road.
	_build_paving([Vector2(first,end)],41.0,43.0+32*.82+2.0)
	_begin_batches(["Concrete","Benches","Steel"])
	var crowd_seats := PackedVector3Array()
	var lower_bays := 18
	for bay in range(lower_bays):
		var a := lerpf(first,end,float(bay)/lower_bays)
		var b := lerpf(first,end,float(bay+1)/lower_bays)
		_terrace_seating(a,b,43.0,1.5,32,.34,crowd_seats)
		_flush_crowd_batch(crowd_seats,bay,lower_bays)
		for s in [a,(a+b)*.5]:
			_beam(_point(s,69,0),_point(s,69,12),.24)
			_beam(_point(s,53,0),_point(s,53,5.5),.20)
	_commit_meshes()
	# Six independent shallow upper decks and glazed rear rooms. The open
	# 7 m slots cut through both the seating and rooms, never the lower bowl.
	var section_length := (end-first-5*7.0)/6
	for section in range(6):
		var a := first+section*(section_length+7)
		var b := a+section_length
		_container = Node3D.new()
		_container.name = "UpperSection%d"%(section+1)
		_container.set_meta("start_distance_m",a)
		_container.set_meta("end_distance_m",b)
		terrace.add_child(_container)
		_begin_batches(["Concrete","Benches","Steel","Roof","Underside","Fascia","SuiteGlass"])
		var upper_bays := 3
		for bay in range(upper_bays):
			var s0 := lerpf(a,b,float(bay)/upper_bays)
			var s1 := lerpf(a,b,float(bay+1)/upper_bays)
			_terrace_seating(s0,s1,56.0,15.3,8,.32,crowd_seats)
			_flush_crowd_batch(crowd_seats,bay,upper_bays)
			for s in [s0,(s0+s1)*.5,s1]:
				_beam(_point(s,56,0),_point(s,56,15.05),.24)
				_beam(_point(s,64.4,0),_point(s,64.4,20.2),.24)
			_beam(_point(s0,64.4,12.5),_point(s1,64.4,17.2),.12)
		_ribbon("Fascia",a,b,64.4,17.54,64.4,18.2)
		_ribbon("SuiteGlass",a,b,64.4,18.2,64.4,20.05)
		_ribbon("Fascia",a,b,64.4,20.05,64.4,20.3)
		_ribbon("Fascia",a,b,68.0,17.54,68.0,20.3)
		_ribbon("Roof",a,b,63.8,20.35,68.5,20.5)
		_ribbon("Underside",a,b,63.8,20.2,68.5,20.35)
		for s in [a,b]:
			_quad("Fascia",_point(s,64.4,17.54),_point(s,68,17.54),_point(s,68,20.3),_point(s,64.4,20.3))
			_beam(_point(s,56,16.35),_point(s,62.56,18.59),.06)
		for window in range(25):
			var s := lerpf(a,b,window/24.0)
			_box("Fascia",s-.045,s+.045,64.3,64.5,18.15,20.1)
		_commit_meshes()
	_container = terrace
	_builders.clear()

func _build_first_turn_terrace(first: float,end: float,rows: int) -> void:
	_build_paving([Vector2(first,end)],29.5,31.5+rows*.82+3.0)
	_begin_batches(["Concrete","Benches","Steel"])
	var bays := 6
	var seats := PackedVector3Array()
	for bay in range(bays):
		var a := lerpf(first,end,float(bay)/bays)
		var b := lerpf(first,end,float(bay+1)/bays)
		_terrace_seating(a,b,31.5,.75,rows,.33,seats)
		_flush_crowd_batch(seats,bay,bays)
	_commit_meshes()
	_builders.clear()

func _build_double_tier(first: float,end: float,enclosed: bool = false) -> void:
	# Photo-inspired Paddock/Penthouse: a low bowl and a separate upper deck,
	# with daylight and exposed lattice steel between them. No solid infill.
	_container.set_meta("tiers",2)
	_container.set_meta("start_distance_m",first)
	_container.set_meta("end_distance_m",end)
	_container.set_meta("enclosed_upper_rear",enclosed)
	_container.set_meta("upper_rows",10 if enclosed else 20)
	_container.set_meta("seating_canopy",not enclosed)
	_build_paving([Vector2(first,end)],6.0,34.0 if enclosed else 42.0)
	var bays := maxi(1,ceili((end-first)/22.0))
	var length := (end-first)/bays
	var crowd_seats := PackedVector3Array()
	for bay in range(bays):
		var a := first+bay*length
		var b := a+length
		for tier in [[8.0,1.5,24,.82,.34],[18.0,12.8,10 if enclosed else 20,.82,.30 if enclosed else .42]]:
			var front := float(tier[0])
			var base := float(tier[1])
			var count := int(tier[2])
			var tread := float(tier[3])
			var rise := float(tier[4])
			var rear := front+count*tread
			var top := base+(count-1)*rise
			for row in range(count):
				var d := front+row*tread
				var h := base+row*rise
				_ribbon("Concrete",a,b,d,h,d+tread,h)
				_ribbon("Concrete",a,b,d,h-rise,d,h)
				if enclosed and base > 10:
					# Alternating pale/red individual upper seats from the reference.
					var seats := floori((b-a-2)/.55)
					for seat in range(seats):
						var s := a+1+seat*.55
						var material := "RedSeats" if (bay*3+seat/10)%5 == 0 else "CreamSeats"
						_ribbon(material,s,s+.46,d+.30,h+.32,d+.70,h+.32)
						_ribbon(material,s,s+.46,d+.70,h+.32,d+.73,h+.75)
				else:
					_ribbon("Benches",a+1,b-1,d+.30,h+.32,d+.70,h+.32)
					_ribbon("Benches",a+1,b-1,d+.70,h+.32,d+.73,h+.65)
				if _show_crowd and not enclosed:
					_append_crowd_row(crowd_seats,a,b,d+.51,h+.60,row)
				_box("Concrete",a,a+1,d,d+tread*.5,h-rise*.5,h)
				if row%4 == 0:
					_beam(_point(a+.65,d,h),_point(a+.65,d,h+1),.045)
			_beam(_point(a+.65,front,base+1),_point(a+.65,rear,top+1),.045)
			_ribbon("Concrete",a,b,rear,top,rear+1.8,top)
			for d in [front,rear+1.7]:
				var h := base if d == front else top
				for height in [.55,1.05]:
					_ribbon("Steel",a,b,d,h+height,d+.05,h+height+.045)
				for s in [a+.6,(a+b)*.5,b-.6]:
					_beam(_point(s,d,h),_point(s,d,h+1.05),.05)
			for s in [a,(a+b)*.5]:
				_beam(_point(s,front,base-.25),_point(s,rear,top-.25),.22)
				_beam(_point(s,front,base-1.05),_point(s,rear,top-1.05),.14)
				for segment in range(8):
					var d0 := lerpf(front,rear,segment/8.0)
					var d1 := lerpf(front,rear,(segment+1)/8.0)
					var h0 := lerpf(base,top,segment/8.0)
					var h1 := lerpf(base,top,(segment+1)/8.0)
					_beam(_point(s,d0,h0-.25),_point(s,d1,h1-1.05),.075)
		if enclosed:
			# Uncovered shallow upper tier. Only the rear gallery has a roof;
			# its 0.6 m eave ends behind the seats (rear seating edge is 26.2 m).
			_ribbon("Roof",a,b,27.4,18.25,30.5,18.4)
			_ribbon("Underside",a,b,27.4,18.1,30.5,18.25)
			_box("Fascia",a,b,27.35,27.5,18.05,18.3)
			_ribbon("Fascia",a,b,28.0,15.5,28.0,16.2)
			_ribbon("SuiteGlass",a,b,28.0,16.2,28.0,18.05)
			_ribbon("Fascia",a,b,28.0,18.05,28.0,18.2)
			for window in range(9):
				var s := a+(b-a)*window/8.0
				_box("Fascia",s-.045,s+.045,27.9,28.1,16.15,18.1)
			if bay%3 == 1:
				_box("Concrete",a+2,a+4,28.2,30.2,0,15.5)
			for s in [a,(a+b)*.5]:
				_beam(_point(s,18,0),_point(s,18,12.5),.24)
				_beam(_point(s,28,0),_point(s,28,18.1),.24)
		else:
			# The adjoining main grandstand retains its full seating canopy.
			_ribbon("Roof",a,b,16.0,25.0,38.0,26.1)
			_ribbon("Underside",a,b,16.0,24.78,38.0,25.88)
			_box("Fascia",a,b,15.9,16.1,24.65,25.05)
			_box("Fascia",a,b,37.8,38.0,25.65,26.1)
			for d in range(18,38,3):
				var h := 24.65+(d-16)*.05
				_ribbon("Steel",a,b,d,h,d+.09,h+.12)
			for s in [a,(a+b)*.5]:
				for d in [18.0,36.0]:
					var roof_h: float = 24.65+(d-16)*.05
					_beam(_point(s,d,0),_point(s,d,roof_h),.24)
					_beam(_point(s,d,21.8),_point(s,d+(-3 if d == 36 else 3),roof_h),.13)
				_beam(_point(s,16,24.65),_point(s,38,25.75),.18)
				_beam(_point(s,16,23.9),_point(s,38,25.0),.12)
				for j in range(7):
					var d := 16+j*3.0
					_beam(_point(s,d,24.65+(d-16)*.05),_point(s,d+3,23.9+(d+3-16)*.05),.07)
		_flush_crowd_batch(crowd_seats,bay,bays)
		# Longitudinal floor girders and diagonal bracing in the open gap.
		for h in [11.55,12.5]:
			_ribbon("Steel",a,b,18.0,h,18.15,h+.12)
		for j in range(4):
			var s0 := a+j*length/4
			var s1 := a+(j+1)*length/4
			_beam(_point(s0,18,11.55),_point(s1,18,12.5),.09)
		var brace_rear := 28.0 if enclosed else 36.0
		var brace_top := 15.2 if enclosed else 19.0
		_beam(_point(a,brace_rear,2),_point(b,brace_rear,brace_top),.13)
		_beam(_point(b,brace_rear,2),_point(a,brace_rear,brace_top),.13)
	if not enclosed:
		_build_canopy_flags(first,end)

func _build_canopy_flags(first: float,end: float) -> void:
	# Follow the same spacing and colour sequence across all four adjoining roofs.
	var first_flag := ceili((first-MAIN_START)/FLAG_SPACING-.5)
	var end_flag := ceili((end-MAIN_START)/FLAG_SPACING-.5)
	var positions := PackedVector3Array()
	for i in range(first_flag,end_flag):
		var s := MAIN_START+(i+.5)*FLAG_SPACING
		# Mount just behind the front fascia on the sloped canopy.
		positions.append(_flag_pole(s,18.0,25.1))
	_add_flags(positions,first_flag)

func _build_paving(sections: Array,front: float,rear: float) -> void:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	surface.set_material(_paving_material)
	for section: Vector2 in sections:
		var steps := ceili((section.y-section.x)/(LAP/(_road.size()-1)))
		var previous := _paving_row(section.x,front,rear)
		for step in range(1,steps+1):
			var station := lerpf(section.x,section.y,float(step)/steps)
			var next := _paving_row(station,front,rear)
			for i in range(next.size()-1):
				var face := PackedVector3Array([previous[i],next[i],next[i+1],previous[i+1]])
				if _inside:
					face.reverse()
				surface.add_triangle_fan(face)
			previous = next
	surface.generate_normals()
	var paving := MeshInstance3D.new()
	paving.name = "ConcoursePaving"
	paving.mesh = surface.commit()
	# Use common track coordinates for the concrete joints across adjoining stands.
	paving.position = -_origin
	paving.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_container.add_child(paving)

func _paving_row(s: float,front: float,rear: float) -> PackedVector3Array:
	var toe := _point(s,front,0)
	var edge := _point(s,rear,0)
	# Keep the infield surface under the adjoining parking and garage paving.
	toe.y = -.18 if _inside else -.14
	edge.y = toe.y
	if _inside:
		return PackedVector3Array([toe,edge])
	# Carry the apron down from the banked outside wall to the level concourse.
	var at := fposmod(s,LAP)/LAP*(_outer_wall.size()-1)
	var i := int(at)
	var wall_base := _v(_outer_wall[i][0]).lerp(_v(_outer_wall[i+1][0]),at-i)
	return PackedVector3Array([wall_base,toe,edge])

func _point(s: float, distance: float, height: float) -> Vector3:
	if not _frames.has(s):
		var at := fposmod(s,LAP)/LAP*(_road.size()-1)
		var i := int(at)
		var f := at-i
		var outer := _v(_road[i][0]).lerp(_v(_road[i+1][0]),f)
		var inner := _v(_road[i][-1]).lerp(_v(_road[i+1][-1]),f)
		var outward := outer-inner
		outward.y = 0
		_frames[s] = [inner if _inside else outer,(-outward if _inside else outward).normalized()]
	var frame: Array = _frames[s]
	var p: Vector3 = frame[0]+frame[1]*(distance+_lateral_shift)
	if _level_seating:
		p.y = 0.0
	p.y = -.25 if is_zero_approx(height) else p.y+height
	return p

func _beam(a: Vector3,b: Vector3,width: float) -> void:
	var axis := (b-a).normalized()
	var side := axis.cross(Vector3.FORWARD).normalized()
	if side.length_squared() < .5:
		side = axis.cross(Vector3.RIGHT).normalized()
	var depth := side.cross(axis).normalized()
	var box := BoxMesh.new()
	box.size = Vector3(width,a.distance_to(b),width)
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,box.surface_get_arrays(0))
	var builder: SurfaceTool = _builders.Steel
	builder.append_from(mesh,0,Transform3D(Basis(side,axis,depth),(a+b)*.5-_origin))
func _material(hex: String) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(hex)
	mat.roughness = .9
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return mat

func _v(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])

func _ribbon(key: String,a: float,b: float,d0: float,h0: float,d1: float,h1: float) -> void:
	# Intermediate sections preserve the frontstretch dogleg instead of bridging it.
	var steps := maxi(1,int(ceil((b-a)/6)))
	for i in range(steps):
		var s0 := lerpf(a,b,float(i)/steps)
		var s1 := lerpf(a,b,float(i+1)/steps)
		_quad(key,_point(s0,d0,h0),_point(s0,d1,h1),_point(s1,d1,h1),_point(s1,d0,h0))

func _quad(key: String,a: Vector3,b: Vector3,c: Vector3,d: Vector3) -> void:
	var builder: SurfaceTool = _builders[key]
	var verts := [a,b,c,d]
	for idx in [0,1,2,0,2,3]:
		builder.set_uv(Vector2.ZERO)
		builder.add_vertex(verts[idx]-_origin)

func _box(key: String,a: float,b: float,d0: float,d1: float,h0: float,h1: float) -> void:
	_ribbon(key,a,b,d0,h0,d0,h1)
	_ribbon(key,a,b,d1,h1,d1,h0)
	_ribbon(key,a,b,d0,h1,d1,h1)
	_ribbon(key,a,b,d1,h0,d0,h0)
	for s in [a,b]:
		_quad(key,_point(s,d0,h0),_point(s,d1,h0),_point(s,d1,h1),_point(s,d0,h1))


