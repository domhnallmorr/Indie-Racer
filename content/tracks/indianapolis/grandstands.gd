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
const NE_START := 2130.0
const VISTAS := {
	"Southwest Vista": [10.0,9,0],
	"South Vista": [10.5,9,0],
	"Southeast Vista": [11.0,11,0],
	"Northeast Vista": [14.0,25,15],
	"North Vista": [12.0,8,8],
	"Northwest Vista": [18.0,10,0],
}
const CROWD_SEAT_SPACING := .60
const CROWD_DISTANCE := 245.0
# A failed draw leaves one to three consecutive seats free.
const FILL_BY_SESSION := {"race":.956,"qualifying":.65,"practice":.26}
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
	["Paddock",MAIN_START,LAP+103.0,50,true,false],
	["A Stand",LAP+103.0,LAP+200.0,50,true,false],
	["B Stand",LAP+200.0,LAP+298.3028649329201,44,true,false],
	["E Stand",LAP+298.3028649329201,MAIN_END,21,true,false],
	["Southwest Vista",515.0,690.0,35,false,false],
	["South Vista",705.0,890.0,33,false,false],
	["G Stand",905.0,995.0,24,false,false],
	# Leave the Turn 2 exit footprint for the VIP suites and a clearance gap.
	["Southeast Vista",1010.0,1220.0,39,false,false],
	["Northeast Vista",NE_START,2700.0,38,false,false],
	["North Vista",2715.0,2895.0,32,false,false],
	["Northwest Vista",2910.0,3270.0,34,false,false],
	["J Stand",3285.0,3385.0,34,false,false],
	["H Stand",3400.0,3546.0,36,false,false],
	["C Stand",MAIN_START-180.0,MAIN_START-10.0,42,true,false],
	["Tower Terrace",TERRACE_END-TERRACE_LENGTH,TERRACE_END,40,false,true],
	["Pit Road Terrace",LAP+70.0,LAP+235.0,18,false,true],
	["First Turn Terrace",421.0,518.0,8,false,true],
]
# May 2001 estimates. Lower bowl has a cross aisle between boxes and rear rows.
# The penthouses predate the three extra rows and high roof of 2016.
const WEST_STANDS := {
	"Paddock": { "upper":12, "split":18, "rise":.29, "deck":14.7, "front":14.8, "back":37.0, "roof":22.0, "bays":18, "boxes":69 },
	"A Stand": { "upper":12, "split":18, "rise":.28, "deck":14.7, "front":14.8, "back":36.5, "roof":22.0, "bays":7, "boxes":31 },
	"B Stand": { "upper":8, "split":20, "rise":.27, "deck":13.6, "front":14.3, "back":35.0, "roof":19.6, "bays":7, "boxes":25 },
	"E Stand": { "upper":5, "split":0, "rise":.38, "deck":10.1, "front":14.0, "back":23.0, "roof":15.6, "bays":16, "boxes":32 },
	"C Stand": { "upper":10, "split":16, "rise":.27, "deck":12.8, "front":17.4, "back":35.0, "roof":18.4, "bays":9, "boxes":18 },
}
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
var _fill := 0.0
var _distant_material: StandardMaterial3D
var _distant_rows: SurfaceTool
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
	for pair in [["Concrete","818582"],["Benches","afb4b2"],["Steel","475754"],
			["Roof","cbd1ce"],["Fascia","eeeae0"],["Underside","4e5b59"]]:
		_materials[pair[0]] = _material(pair[1])
	_materials["SuiteGlass"] = _material("263c44")
	_materials["RedSeats"] = _material("96524b")
	_materials["CreamSeats"] = _material("d7d0b7")
	_materials["Timber"] = _material("af9774")
	_materials["Shadow"] = _material("465052")
	var aluminum := _material("969d9a")
	aluminum.metallic_specular = .10
	_materials["Aluminum"] = aluminum
	# Baked shade keeps the deep galleries legible without real-time shadows.
	for pair in [["Gallery","252d30"],["Deck","676c69"],["Soffit","394344"],
			["Seats","969991"],["Trim","c3c4b8"],["Recess","141b20"],["Alloy","c7c5b8"],["Girder","85868a"],["Eaves","292b32"]]:
		var finish := _material(pair[1])
		finish.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_materials[pair[0]] = finish
	var mode := str(get_tree().root.get_meta("roster_selection",{}).get("session_mode","practice"))
	_fill = 0.0 if Engine.is_editor_hint() else FILL_BY_SESSION.get(mode,0.0)
	_show_crowd = _fill > 0
	if _show_crowd and mode == "race":
		_distant_material = _make_distant_crowd()
	if _show_crowd:
		var material := preload("res://shared/materials/grandstand_crowd.gd").create()
		material.set_shader_parameter("distance_softening",.6)
		material.set_shader_parameter("standing_fraction",{"practice":.02,"qualifying":.04,"race":.07}.get(mode,.0))
		material.set_shader_parameter("shade_from_instance_alpha",true)
		_crowd_quad = QuadMesh.new()
		_crowd_quad.size = Vector2(.72,1.24)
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
	_level_seating = not _inside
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
	if VISTAS.has(stand_name):
		_build_vista(first,end,rows,VISTAS[stand_name])
		return
	if roofed:
		_build_double_tier(first,end,stand_name)
		return
	var bench := "Aluminum" if stand_name in ["H Stand","J Stand"] else "Benches"
	_begin_batches(["Concrete","Steel",bench,"Fascia"])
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
	var base := 1.8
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
			_ribbon(bench,a+1,b-1,d+.38,h+.30,d+.73,h+.30)
			if bench == "Aluminum":
				_ribbon(bench,a+1,b-1,d+.38,h+.24,d+.38,h+.30)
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
		# High rear fascia and periodic stair towers break up the long sections.
		_ribbon("Fascia",a,b,rear+2.5,top-.8,rear+2.5,top+.2)
		if not _inside and bay%3 == 1:
			_vista_rear_stair(a+2,b-2,rear+2.5,top)
		if not _inside:
			_section_marker(a+.7,front-.1,base-.66,bay*2+1)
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
	var sign_d := front-.15
	var sign_h := base-.65
	sign.position = _point(middle,sign_d,sign_h)-_origin
	_container.add_child(sign)
	var outward := (_point(middle,1,1)-_point(middle,0,1)).normalized()
	sign.look_at(sign.global_position-outward,Vector3.UP,true)
	_builders.clear()

func _build_vista(first: float,end: float,rows: int,layout: Array) -> void:
	var front := float(layout[0])
	var bays := int(layout[1])
	var first_deck_bay := int(layout[2])
	var rear := front+rows*VISTA_TREAD
	_build_paving([Vector2(first,end)],front-2.0,rear+10.2)
	var top := VISTA_BASE+(rows-1)*VISTA_RISE
	var bay_length := (end-first)/bays
	var crowd_seats := PackedVector3Array()
	var flag_positions := PackedVector3Array()
	var timber := _container.name == &"SouthwestVista"
	var keys := ["Concrete","Aluminum","Steel","Shadow"]
	if _container.name == &"NortheastVista": keys.append("Fascia")
	if timber: keys.append("Timber")
	_begin_batches(keys)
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
		var bench := "Timber" if timber and bay < 7 else "Aluminum"
		_section_marker(a+1.4,front-1.98,VISTA_BASE+.55,(bays-bay)*2-1)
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
				_ribbon(bench,section[0],section[1],d+.39,h+.31,d+.73,h+.31)
				_ribbon(bench,section[0],section[1],d+.39,h+.26,d+.39,h+.31)
			if bay > 0 and row < rows-1:
				_box("Concrete",a-.66,a+.66,d+VISTA_TREAD*.5,d+VISTA_TREAD,h,h+VISTA_RISE*.5)
			_append_crowd_row(crowd_seats,a,b,d+.51,h+.60,row)
		_box("Concrete",a,b,rear,rear+1.65,top-.24,top)
		var has_deck := bay >= first_deck_bay
		var perch := _container.name == &"NortheastVista" and bay in [9,19,23]
		var stairs := bay%3 == 1 and not perch
		var rail_start := a
		if has_deck:
			_vista_guardrail(a,a+3.0,rear+1.6,top)
			rail_start = a+4.65
		elif stairs:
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
		if has_deck:
			_vista_deck(a,b,rear,top,bay == first_deck_bay,bay == bays-1,stairs,crowd_seats)
		if perch:
			_camera_perch(middle,rear,top)
		if _container.name == &"NortheastVista" and bay in [6,17]:
			_kiosk(middle,rear+10)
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
	_flag_batch(_container,positions,first_flag,false)

func add_event_flags(parent: Node3D,points: PackedVector3Array) -> void:
	_flag_batch(parent,points,0,true)

func _flag_batch(parent: Node3D,points: PackedVector3Array,first: int,national: bool) -> void:
	var cloth := MultiMesh.new()
	cloth.transform_format = MultiMesh.TRANSFORM_3D
	cloth.use_colors = true
	cloth.use_custom_data = true
	cloth.mesh = _flag_mesh
	cloth.instance_count = points.size()
	for i in range(points.size()):
		var design := 7 if national else (first+i)%FLAG_COLORS.size()
		cloth.set_instance_transform(i,Transform3D(Basis.IDENTITY,points[i]))
		cloth.set_instance_color(i,Color("f6f1dc") if national else Color(FLAG_COLORS[design]))
		cloth.set_instance_custom_data(i,Color(design/8.0,fposmod(.618*i,1),0,1))
	var batch := MultiMeshInstance3D.new()
	batch.name = "EventFlags" if national else "GrandstandFlags"
	batch.multimesh = cloth
	batch.extra_cull_margin = 2
	batch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(batch)

func set_track_wind(world_mps: Vector3) -> void:
	# Keep a light local flutter at the top of the stands during calm sessions.
	var local_wind := (global_basis.inverse()*world_mps).slide(Vector3.UP)
	var breeze := Vector2(local_wind.x,local_wind.z)
	var speed := breeze.length()
	_flag_material.set_shader_parameter("wind_direction",breeze/speed if speed >= .1 else Vector2(.707107,.707107))
	_flag_material.set_shader_parameter("wind_strength",minf(speed/10.0,1.0) if speed >= .1 else .22)

func _append_crowd_row(seats: PackedVector3Array,a: float,b: float,d: float,h: float,row: int,margin := 1.1) -> void:
	if not _show_crowd: return
	var stagger := .055 if row%2 == 0 else -.055
	var count := floori((b-a-2*margin)/CROWD_SEAT_SPACING)
	var vacant := 0
	var occupied := 0
	var start := (a+b-count*CROWD_SEAT_SPACING)*.5+stagger
	for seat in range(count):
		if vacant == 0 and _crowd_rng.randf() > _fill:
			vacant = _crowd_rng.randi_range(1,3)
		if vacant > 0:
			vacant -= 1
			continue
		seats.append(Vector3(start+(seat+.5)*CROWD_SEAT_SPACING,d,h))
		occupied += 1
	if _distant_material != null and occupied > 0:
		_distant_row(start,count,d,h)

func _crowd_shade(depth: float,station: float,height: float) -> float:
	if _container.name == &"EStand" and station >= _container.get_meta("upper_end_m"):
		return 1.0
	if _container.name in [&"Paddock",&"AStand",&"BStand",&"EStand"]:
		var upper := height >= float(_container.get_meta("deck_height_m"))
		return lerpf(1.0,.34,smoothstep(16.0,22.0,depth)) if upper else lerpf(1.0,.29,smoothstep(16.0,26.0,depth))
	if _container.name == &"CStand":
		return lerpf(1.0,.48,smoothstep(13,20,depth)) if height < 12.8 else 1.0
	return 1.0

# A repeating row of small silhouettes replaces individual quads in distant race shots.
# Keep the gangways clear and use mipmaps to settle subpixel detail.
func _make_distant_crowd() -> StandardMaterial3D:
	var material := StandardMaterial3D.new()
	material.albedo_texture = preload("res://shared/textures/race_fans_row.png")
	material.vertex_color_use_as_albedo = true
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
	material.alpha_scissor_threshold = .38
	return material

func _distant_row(start: float,count: int,d: float,h: float) -> void:
	if _distant_rows == null:
		_distant_rows = SurfaceTool.new()
		_distant_rows.begin(Mesh.PRIMITIVE_TRIANGLES)
		_distant_rows.set_material(_distant_material)
	var offset := posmod(roundi(start*9+h*21),64)
	var tint := Color.WHITE*_crowd_shade(d,start,h)*.87
	tint.a = 1
	for i in range(0,count,12):
		var last := mini(i+12,count)
		for corner in [0,1,2,0,2,3]:
			var seat := i if corner < 2 else last
			var v := 1 if corner in [0,3] else 0
			_distant_rows.set_color(tint)
			_distant_rows.set_uv(Vector2((offset+seat)/64.0,v))
			_distant_rows.add_vertex(_point(start+seat*CROWD_SEAT_SPACING,d,h+.62-v*1.14)-_origin)

func _flush_crowd_batch(seats: PackedVector3Array,bay: int,bays: int) -> void:
	if seats.is_empty() or ((bay+1)%CROWD_BAYS_PER_BATCH != 0 and bay != bays-1):
		return
	var sprites := MultiMesh.new()
	sprites.transform_format = MultiMesh.TRANSFORM_3D
	sprites.use_colors = true
	sprites.use_custom_data = true
	sprites.mesh = _crowd_quad
	sprites.instance_count = seats.size()
	var previous := -1
	for i in range(seats.size()):
		var seat := seats[i]
		var position := _point(seat.x,seat.y,seat.z)
		var outward := (_point(seat.x,seat.y+1.0,seat.z)-position).normalized()
		var basis := Basis(Vector3.UP.cross(outward),Vector3.UP,outward)
		basis = basis.scaled(Vector3.ONE*_crowd_rng.randf_range(.92,1.06))
		sprites.set_instance_transform(i,Transform3D(basis,position-_origin))
		var fan := _crowd_rng.randi_range(0,55)
		if fan == previous: fan = (fan+17)%56
		previous = fan
		var light := _crowd_shade(seat.y,seat.x,seat.z)
		sprites.set_instance_color(i,Color(1,1,1,light))
		# Stay within the same cell even with reduced precision instance data.
		var variant := (fan+_crowd_rng.randf_range(.27,.73))/56.0
		sprites.set_instance_custom_data(i,Color(variant,_crowd_rng.randf(),_crowd_rng.randf(),_crowd_rng.randf()))
	var crowd := MultiMeshInstance3D.new()
	crowd.name = "RaceCrowd%d" % _container.get_child_count()
	crowd.multimesh = sprites
	crowd.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_container.add_child(crowd)
	if _distant_rows != null:
		var far_rows := MeshInstance3D.new()
		far_rows.name = "Distant"+str(crowd.name)
		far_rows.mesh = _distant_rows.commit()
		far_rows.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		far_rows.visibility_range_begin = CROWD_DISTANCE
		far_rows.visibility_range_begin_margin = 8.0
		_container.add_child(far_rows)
		crowd.visibility_parent = crowd.get_path_to(far_rows)
		_distant_rows = null
	seats.clear()

func _vista_aisle(s: float,front: float,rows: int) -> void:
	_beam(_point(s,front,VISTA_BASE+.98),_point(s,front+rows*VISTA_TREAD,VISTA_BASE+(rows-1)*VISTA_RISE+.98),.06)
	for row in range(0,rows,4):
		var d := front+row*VISTA_TREAD
		var h := VISTA_BASE+row*VISTA_RISE
		_beam(_point(s,d,h),_point(s,d,h+.98),.055)

func _vista_guardrail(a: float,b: float,d: float,h: float) -> void:
	if b <= a+.01: return
	for level in [.48,1.04]:
		_ribbon("Steel",a,b,d-.03,h+level,d+.03,h+level+.06)
	var posts := maxi(1,ceili((b-a)/2.8))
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

func _vista_deck(a: float,b: float,rear: float,top: float,starts: bool,ends: bool,stairs: bool,crowd_seats: PackedVector3Array) -> void:
	var front := rear+1.65
	var back := rear+5.55
	var floor_height := top+1.05
	_box("Concrete",a,b,front,back,floor_height-.23,floor_height)
	_vista_guardrail(a,a+3.0,front,floor_height)
	_vista_guardrail(a+4.65,b,front,floor_height)
	if stairs:
		var landing := _vista_rear_stair(a+2,b-2,back,floor_height)
		_vista_guardrail(a,landing,back,floor_height)
		_vista_guardrail(landing+1.8,b,back,floor_height)
	else:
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
			_append_crowd_row(crowd_seats,section[0],section[1],d+.18,h+.3,row,.2)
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
		# Enclosed bays below the rear rows alternate with open access tunnels.
		if bay%3 != 1:
			var mid := (a+b)*.5
			_box("Concrete",a,b,65,68.85,.04,9.85)
			_box("Steel",mid-2.1,mid+2.1,68.84,68.95,.06,3.8)
			_box("Benches",mid-2.5,mid+2.5,68.9,69.8,3.8,4.0)
			_ribbon("Steel",a,b,68.9,7.5,68.9,8.5)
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

func _section_marker(s: float,d: float,h: float,number: int) -> void:
	var plate := "Gallery" if _builders.has("Foundation") else ("Shadow" if _builders.has("Shadow") else "Steel")
	var scale_factor := .58 if _builders.has("Foundation") and h < 3.0 else 1.0
	_box(plate,s-.53*scale_factor,s+.53*scale_factor,d-.05,d+.06,h-.32*scale_factor,h+.32*scale_factor)
	var label := Label3D.new()
	label.text = str(number)
	label.font_size = 48
	label.pixel_size = .012*scale_factor
	label.modulate = Color("fff5d5")
	label.outline_size = 0
	label.alpha_cut = Label3D.ALPHA_CUT_DISCARD
	label.visibility_range_end = 145
	label.position = _point(s,d-.09,h)-_origin
	_container.add_child(label)
	label.look_at(label.global_position+(_point(s,d-1,h)-_point(s,d,h)),Vector3.UP,true)

func _camera_perch(s: float,rear: float,top: float) -> void:
	var d := rear+7.6
	var floor_y := top+3.1
	for side in [-1,1]:
		var station: float = s+side*2
		for z in [d-1.6,d+1.6]:
			_beam(_point(station,z,0),_point(station,z,floor_y+2.6),.14)
			_beam(_point(station,z,.3),_point(s-side*2,z,floor_y),.10)
	_box("Steel",s-2.2,s+2.2,d-1.75,d+1.75,floor_y-.25,floor_y)
	_box("Fascia",s-2.4,s+2.4,d-1.95,d+1.95,floor_y+2.6,floor_y+2.84)
	_vista_guardrail(s-2,s+2,d-1.65,floor_y)
	for side in [-1,1]:
		_beam(_point(s+side*.65,d,floor_y),_point(s,d-.46,floor_y+1.35),.08)
	_box("Shadow",s-.31,s+.31,d-1.65,d+.18,floor_y+1.29,floor_y+1.89)

func _kiosk(s: float,d: float) -> void:
	_box("Concrete",s-6,s+6,d-2.7,d+2.7,0,3.55)
	_box("Steel",s-6.5,s+6.5,d-3.4,d+3.4,3.55,3.83)
	for side in [-1,1]:
		for offset in [-4,0,4]:
			var x: float = s+offset
			_box("Shadow",x-1.45,x+1.45,d+side*2.7-.1,d+side*2.7+.1,1,2.7)
			_box("Fascia",x-1.65,x+1.65,d+side*2.7-.4,d+side*2.7+.4,.91,1.02)

func _build_double_tier(first: float,end: float,stand: String) -> void:
	var enclosed := stand == "C Stand"
	var turn := stand == "E Stand"
	var profile: Dictionary = WEST_STANDS[stand]
	var upper_rows := int(profile.upper)
	var lower_rows := int(_container.get_meta("rows"))-upper_rows
	var upper_base := float(profile.deck)
	var roof := float(profile.roof)
	var upper_front := float(profile.front)
	var back := float(profile.back)
	var bays := int(profile.bays)
	var length := (end-first)/bays
	var split := int(profile.split)
	var upper_rise := .30 if enclosed else (.39 if turn else .455)
	var reverse_numbers := enclosed or stand in ["Paddock","A Stand"]
	# E's final eight sections are a single open bowl. Two sections share an aisle.
	var covered_bays := 12 if turn else bays
	var covered_end := first+covered_bays*length
	_container.set_meta("tiers",2)
	_container.set_meta("start_distance_m",first)
	_container.set_meta("end_distance_m",end)
	_container.set_meta("upper_end_m",covered_end)
	_container.set_meta("deck_height_m",upper_base)
	_container.set_meta("lower_rows",lower_rows)
	_container.set_meta("roof_height_m",roof)
	_container.set_meta("enclosed_upper_rear",enclosed)
	_container.set_meta("upper_rows",upper_rows)
	_container.set_meta("seating_canopy",not enclosed)
	# Finish the banking transition before the foot of the straight's stairs.
	_build_paving([Vector2(first,end)],6.0 if turn else 3.0,back+7.0)
	var keys := ["Concrete","Steel","Roof","Fascia","Gallery","Deck","Soffit","Seats","Trim","Recess"]
	if not turn:
		var verge := ShaderMaterial.new()
		verge.shader = preload("res://content/tracks/indianapolis/grass.gdshader")
		verge.set_shader_parameter("turf_detail",preload("res://shared/materials/track/surfaces.gd").GRASS)
		verge.set_shader_parameter("atlas",preload("res://content/tracks/mile_oval/backstraight/material_atlas.png"))
		_materials["Verge"] = verge
		_materials["Foundation"] = _material("888782")
		keys.append_array(["Verge","Foundation"])
	if not enclosed: keys.append_array(["Alloy","Girder","Eaves"])
	if enclosed or stand == "Paddock": keys.append_array(["SuiteGlass","Shadow"])
	if enclosed: keys.append_array(["RedSeats","CreamSeats","Underside"])
	_begin_batches(keys)
	var crowd_seats := PackedVector3Array()
	var previous_press_room := false
	for bay in range(bays):
		var a := first+bay*length
		var b := a+length
		var press_room := stand == "Paddock" and absf((a+b)*.5-LAP) < 48.0
		var tiers := [[8.0,1.5,lower_rows,.78 if turn else .68,profile.rise]]
		if bay < covered_bays:
			tiers.append([upper_front,upper_base,upper_rows,.82,upper_rise])
		for tier in tiers:
			var front := float(tier[0])
			var base := float(tier[1])
			var count := int(tier[2])
			var tread := float(tier[3])
			var rise := float(tier[4])
			var lower := base < 10
			var aisle := 1.35 if lower and split > 0 else 0.0
			var rear := front+count*tread+aisle
			var top := base+(count-1)*rise
			if aisle > 0:
				var cross_depth := front+split*tread
				var level := base+(split-1)*rise
				_ribbon("Deck",a,b,cross_depth,level,cross_depth+aisle,level)
				_vista_guardrail(a+1.1,b-.9,cross_depth+aisle-.08,level)
			for row in range(count):
				var d := front+row*tread+(aisle if row >= split else 0.0)
				var h := base+row*rise
				var shaded := bay < covered_bays and d >= upper_front+(0.0 if enclosed else 3.2) and (not enclosed or lower)
				var floor_key := "Soffit" if shaded else ("Deck" if enclosed else "Seats")
				_ribbon(floor_key,a,b,d,h,d+tread,h)
				_ribbon("Deck" if lower and not turn and not shaded else floor_key,a,b,d,h-rise,d,h)
				if enclosed and base > 10:
					for seat in range(floori((b-a-2)/.55)):
						var s := a+1+seat*.55
						var material := "RedSeats" if (bay*3+seat/10)%5 == 0 else "CreamSeats"
						_ribbon(material,s,s+.46,d+.30,h+.32,d+.70,h+.32)
						_ribbon(material,s,s+.46,d+.70,h+.32,d+.73,h+.75)
				else:
					var bench := "Gallery" if shaded else ("Seats" if enclosed else "Alloy")
					_ribbon(bench,a+1,b-1,d+.30,h+.32,d+.64,h+.32)
					if lower and not turn and not shaded:
						_ribbon("Trim",a+1,b-1,d+.30,h+.245,d+.30,h+.32)
						_ribbon("Soffit",a+1,b-1,d+.30,h+.21,d+.30,h+.245)
					if not lower or row >= split or stand != "Paddock":
						_ribbon(bench,a+1,b-1,d+.64,h+.32,d+.67,h+.65)
				_append_crowd_row(crowd_seats,a,b,d+.51,h+.60,row)
				_box("Deck",a,a+1,d,d+tread*.5,h-rise*.5,h)
				if row%4 == 0:
					_beam(_point(a+.65,d,h),_point(a+.65,d,h+1),.055)
			_beam(_point(a+.65,front,base+1),_point(a+.65,rear,top+1),.055)
			_ribbon("Deck",a,b,rear,top,rear+1.8,top)
			if not lower and enclosed:
				# Continuous floor below the stepped Penthouse, with a steel edge channel.
				_ribbon("Soffit",a,b,front,base-.42,rear+1.8,top-.42)
				_ribbon("Trim",a,b,front-.05,base-.38,front-.05,base+.14)
			elif lower and enclosed:
				_west_gallery(a,b,rear+1.8,top,upper_base,back)
				# Close the exposed gallery ends where the next stand steps down.
				if bay == covered_bays-1 or bay == 0:
					var edge := a if bay == 0 else b
					var screen := lerpf(upper_front,rear,.45)
					var sill := base+(screen-front-aisle)*rise/tread
					_quad("Gallery",_point(edge,screen,sill),_point(edge,rear+1.8,top),
						_point(edge,rear+1.8,upper_base+.45),_point(edge,screen,upper_base))
					for post in range(5):
						var t := post*.25
						var depth := lerpf(screen,rear+1.8,t)
						_beam(_point(edge,depth,lerpf(sill,top,t)),_point(edge,depth,upper_base+.45*t),.17)
					_beam(_point(edge,screen,sill),_point(edge,upper_front,upper_base-.42),.2)
					_beam(_point(edge,upper_front,0),_point(edge,upper_front,upper_base if enclosed else roof),.33)
					_beam(_point(edge,upper_front,upper_base-.42),_point(edge,rear+1.8,upper_base+.45),.23)
			if not lower or turn:
				_vista_guardrail(a,b,front,base)
			if base > 10 and bay%3 == 1:
				var access := a+2+minf(13.5,b-a-6.6)
				_vista_guardrail(a,access,rear+1.7,top)
				_vista_guardrail(access+1.8,b,rear+1.7,top)
			else:
				_vista_guardrail(a,b,rear+1.7,top)
			if not lower and not enclosed:
				_balcony(a,b,front,base,rear,top,back,press_room or previous_press_room)
				continue
			for s in [a,(a+b)*.5]:
				_beam(_point(s,front,base-.25),_point(s,rear,top-.25),.25)
				_beam(_point(s,front,base-1.05),_point(s,rear,top-1.05),.16)
				_beam(_point(s,rear,0),_point(s,rear,top-.25),.24)
				for segment in range(8):
					var d0 := lerpf(front,rear,segment/8.0)
					var d1 := lerpf(front,rear,(segment+1)/8.0)
					var h0 := lerpf(base,top,segment/8.0)
					var h1 := lerpf(base,top,(segment+1)/8.0)
					_beam(_point(s,d0,h0-.25),_point(s,d1,h1-1.05),.095)
		previous_press_room = press_room
		_flush_crowd_batch(crowd_seats,bay,bays)
		if turn:
			_box("Steel",a,b,8,8.35,.04,1.2)
		else:
			_front_access(a,b,bay,bays)
		var index := bays-1-bay if reverse_numbers else bay
		var first_box := roundi(index*float(profile.boxes)/bays)
		var boxes := roundi((index+1)*float(profile.boxes)/bays)-first_box
		for box in range(boxes):
			var center := a+1.0+(box+.5)*(length-2.0)/boxes
			_section_marker(center,7.92 if turn else 6.1,.76 if turn else 2.14,
				first_box+(boxes-box if reverse_numbers else box+1))
			if box > 0 and split > 0 and not enclosed:
				var divider := a+1.0+box*(length-2.0)/boxes
				var high := 2.26+(split-1)*float(profile.rise)
				_beam(_point(divider,8,2.26),_point(divider,8+split*.68,high),.07)
				for row in range(0,split,4):
					var h := 1.5+row*float(profile.rise)
					_beam(_point(divider,8+row*.68,h),_point(divider,8+row*.68,h+.78),.065)
		if bay >= covered_bays: continue
		_section_marker(a+1.2,upper_front-.32,upper_base-.8,index*2+1)
		if enclosed:
			_hulman_suite(a,b)
			for h in [upper_base-1.28,upper_base-.31]:
				_box("Steel",a,b,upper_front-.24,upper_front+.26,h-.11,h+.11)
			for j in range(8):
				var s0 := a+j*length/8
				var s1 := a+(j+1)*length/8
				var heights := Vector2(upper_base-1.28,upper_base-.31)
				if j%2: heights = Vector2(heights.y,heights.x)
				_beam(_point(s0,upper_front,heights.x),_point(s1,upper_front,heights.y),.145)
		else:
			_penthouse_roof(a,b,upper_front,back,roof,upper_base)
			if press_room:
				_press_box(a,b,upper_base)
		for s in [a,(a+b)*.5]:
			if enclosed:
				_beam(_point(s,upper_front,0),_point(s,upper_front,upper_base),.32)
			var high := upper_base if enclosed else roof+minf(back-upper_front,15.0)*.05
			_beam(_point(s,back,0),_point(s,back,high),.23)
			if not enclosed and back > upper_front+15:
				_beam(_point(s,back,high-2.4),_point(s,upper_front+15,high-.12),.19)
				_beam(_point(s,back,high-.12),_point(s,upper_front+15,high-.12),.18)
		_beam(_point(a,back,1),_point(b,back,upper_base-3),.15)
		_beam(_point(b,back,1),_point(a,back,upper_base-3),.15)
		if bay%3 == 1:
			var landing := upper_base+upper_rise*(upper_rows-1)
			var stair := _vista_rear_stair(a+2,b-2,back+.4,landing)
			var walkway := upper_front+upper_rows*.82+1.8
			_box("Concrete",stair,stair+1.8,walkway,back+.24,landing-.22,landing)
			for s in [stair,stair+1.8]:
				_beam(_point(s,walkway,landing+1),_point(s,back+.24,landing+1),.065)
	if not enclosed:
		_build_canopy_flags(first,covered_end,upper_front,roof)
	_commit_meshes()
	_builders.clear()

# Level pedestrian walk between the wall and the first seating row.
# Keep the opening at each aisle clear of railings and the lower seats.
func _front_access(a: float,b: float,bay: int,bays: int) -> void:
	const WALK := 6.2
	const DECK := 1.5
	const FOOT := 3.5
	const PAD := -.09
	const STEPS := 10
	const RUN := (WALK-FOOT)/(STEPS-1)
	const RISE := (DECK-PAD)/STEPS
	# Recess the frame above the concrete and let the deck overhang it.
	_box("Foundation",a,b,6.45,8.4,-.23,.69)
	_ribbon("Deck",a,b,6.45,.70,8.4,.70)
	_ribbon("Recess",a,b,7.65,.69,7.65,1.32)
	_box("Soffit",a,b,WALK,8.0,1.27,1.46)
	_box("Seats",a,b,WALK-.03,8.0,1.46,DECK)
	var supports := ceili((b-a)/2.65)
	for i in range(supports):
		var s := lerpf(a,b,float(i)/supports)
		_box("Deck",s,s+.11,6.57,6.75,.69,1.28)
		_beam(_point(s,6.28,1.26),_point(s,7.64,1.26),.12)
	# A flight straddles the boundary between two seating bays. Inset the
	# first flight so the end of each freestanding platform remains closed.
	var center := a+(.99 if bay == 0 else .30)
	var left := center-.82
	var right := center+.82
	var end := b if bay == bays-1 else b-.52
	if bay == 0:
		_front_rail(a,left,WALK,DECK)
	_front_rail(right,end,WALK,DECK)
	for side in [a,b]:
		if (side == a and bay == 0) or (side == b and bay == bays-1):
			for y in [DECK+.52,DECK+1.07]:
				_beam(_point(side,WALK,y),_point(side,8,y),.06)
			_beam(_point(side,8,DECK),_point(side,8,DECK+1.1),.065)
	# The turf shader culls back faces. Wind the top toward the sky.
	_ribbon("Verge",right+.22,end-.22,6.45,-.105,3.32,-.105)
	_box("Foundation",left-.22,right+.22,3.04,4.05,-.16,PAD)
	for i in range(STEPS):
		var d := FOOT+i*RUN
		var y := PAD+(i+1)*RISE
		_ribbon("Deck",left,right,d,y-RISE,d,y)
		if i < STEPS-1:
			_ribbon("Trim",left,right,d,y,d+RUN,y)
			_ribbon("Seats",left,right,d-.015,y-.035,d-.015,y)
	for s in [left,right]:
		_beam(_point(s,FOOT,PAD),_point(s,WALK,DECK-.12),.15)
		for i in [0,3,6,9]:
			var d: float = FOOT+i*RUN
			var y: float = PAD+(i+1)*RISE
			_beam(_point(s,d,y-.16),_point(s,d,y+1.07),.065)
		for height in [.36,.71,1.07]:
			_beam(_point(s,FOOT,PAD+RISE+height),_point(s,WALK,DECK+height),.055)

func _front_rail(a: float,b: float,d: float,h: float) -> void:
	var posts := ceili((b-a)/2.45)
	for i in range(posts+1):
		var s := lerpf(a,b,float(i)/posts)
		_beam(_point(s,d,h-.13),_point(s,d,h+1.07),.065)
	for level in [.36,.71,1.07]:
		_box("Soffit",a,b,d-.03,d+.03,h+level-.03,h+level+.03)

# Behind the lower rows, the concourse is visible through the gap between decks.
func _west_gallery(a: float,b: float,d: float,h: float,deck: float,back: float) -> void:
	var ceiling := deck+.45
	_ribbon("Gallery",a,b,d,h-.22,d,ceiling)
	_ribbon("Soffit",a,b,d,ceiling,back,ceiling)
	_ribbon("Deck",a,b,d-.04,h-.08,d-.04,h+.82)
	_ribbon("Trim",a,b,d-.05,h+.82,d-.05,h+.91)
	for s in [a,(a+b)*.5]:
		_box("Steel",s,s+.24,d-.22,d+.05,h,ceiling)
		_ribbon("Recess",s+.6,s+2.55,d-.09,h,d-.09,h+2.25)
		_box("Soffit",s+.48,s+2.67,d-.3,d,h+2.25,h+2.46)

# Trackside the deck reads as three horizontal bands. The column line sits
# behind the projecting beam, independent of the much closer roof posts.
func _balcony(a: float,b: float,front: float,base: float,rear: float,top: float,back: float,press_edge: bool) -> void:
	var lip := front-.25
	var bottom := base-1.48
	_box("Deck",a,b,lip,front+.48,base-.27,base+.04)
	_ribbon("Recess",a,b,front+.12,base-.28,front+.12,base-.79)
	_box("Girder",a,b,lip,front+.78,bottom,base-.78)
	_box("Eaves",a,b,lip-.05,front+.82,bottom-.12,bottom)
	_ribbon("Soffit",a,b,front+.78,bottom,rear,base-.45)
	# Deeper service beams shade the last rows while retaining the open rear.
	_ribbon("Gallery",a,b,rear,base-.46,rear,base-.82)
	_ribbon("Eaves",a,b,rear,base-.82,back,base-.38)
	_ribbon("Deck",a,b,back,base-.65,back,base-.38)
	_ribbon("Trim",a,b,lip-.02,base-.08,lip-.02,base+.02)
	_ribbon("Deck",a,b,lip-.02,bottom,lip-.02,bottom+.08)
	_ribbon("Gallery",a,b,rear,base-.45,rear+1.8,top-.24)
	_ribbon("Deck",a,b,rear+1.8,top-.24,back,top-.24)
	_ribbon("Soffit",a,b,back,top-.24,back,top+.48)
	var support := front+4.1
	_beam(_point(a,support,0),_point(a,support,base-.65),.28)
	# The support at a is shared. Keep both braces above the window heads
	# whenever either adjoining bay contains a press room.
	var joint := _point(a,support,base-(.93 if press_edge else 3.1))
	_beam(joint,_point(a,lip,base-.93 if press_edge else bottom),.2)
	_beam(joint,_point(a,rear,base-.45),.18)
	for s in [a,(a+b)*.5]:
		_beam(_point(s,lip,bottom),_point(s,rear,base-.45),.18)
		_beam(_point(s,rear,base-.9),_point(s,back,base-.46),.18)
		_beam(_point(s,rear,base-.85),_point(s,back,base-2.2),.12)
		_box("Steel",s-.055,s+.055,lip-.09,front+.18,bottom,base)
		_beam(_point(s,rear,base-.5),_point(s,back,top-.24),.2)

func _penthouse_roof(a: float,b: float,front: float,back: float,h: float,base: float) -> void:
	var lip := front-2.0
	var rear := minf(back+1.8,front+15.0)
	var rise := (rear-lip)*.05
	_ribbon("Roof",a,b,lip,h,rear,h+rise)
	_ribbon("Eaves",a,b,lip,h-.18,rear,h+rise-.18)
	_box("Trim",a,b,lip-.06,lip+.06,h-.17,h+.04)
	_box("Fascia",a,b,rear-.1,rear+.1,h+rise-.35,h+rise)
	for j in range(1,8):
		var d := lerpf(lip,rear,j/8.0)
		var y := h+(d-lip)*.05
		_ribbon("Soffit",a,b,d,y-.34,d+.08,y-.17)
	var posts := maxi(2,roundi((b-a)/5.2))
	for j in range(posts):
		var s := lerpf(a,b,float(j)/posts)
		var d := front+1.5
		var fork := _point(s,d,h-1.75)
		_beam(_point(s,d,base),fork,.125)
		_beam(_point(s,lip,h-.22),_point(s,rear,h+rise-.22),.16)
		_beam(fork,_point(s,lip+.6,h-.23),.115)
		_beam(fork,_point(s,d+2.6,h+.06),.115)
		if rear >= back:
			_beam(_point(s,back,h-1.8),_point(s,back-2.8,h+.35),.13)

func _press_box(a: float,b: float,upper_base: float) -> void:
	# Enclosed former press rooms between decks opposite the bricks.
	_box("Shadow",a,b,18.3,22.8,upper_base-4.1,upper_base-1.19)
	_box("Fascia",a,b,18.18,18.36,upper_base-4.1,upper_base-3.32)
	_box("SuiteGlass",a,b,18.20,18.31,upper_base-3.32,upper_base-1.30)
	for window in range(9):
		var s := lerpf(a,b,window/8.0)
		if window%2 == 0:
			_box("Trim",s-.14,s+.14,17.96,18.3,upper_base-4.1,upper_base-1.19)
		_box("Fascia",s-.065,s+.065,18.1,18.29,upper_base-3.32,upper_base-1.30)

func _hulman_suite(a: float,b: float) -> void:
	# The suite roof stops behind the open rows of chairs.
	_box("Shadow",a,b,28,34.8,15.46,18.29)
	_box("Fascia",a,b,27.85,28.05,15.46,16.2)
	_box("SuiteGlass",a,b,27.91,28.03,16.2,18.08)
	_box("Roof",a,b,27.4,35.35,18.1,18.4)
	_ribbon("Underside",a,b,27.4,18.09,35.35,18.09)
	_box("Fascia",a,b,27.35,27.5,18.05,18.4)
	for window in range(9):
		var s := lerpf(a,b,window/8.0)
		_box("Fascia",s-.055,s+.055,27.8,28.1,16.12,18.12)
	for s in [a,(a+b)*.5]:
		_beam(_point(s,28,0),_point(s,28,16),.32)
		_beam(_point(s,34,0),_point(s,34,16),.32)

func _build_canopy_flags(first: float,end: float,front: float,roof: float) -> void:
	# Follow the same spacing and colour sequence across all four adjoining roofs.
	var first_flag := ceili((first-MAIN_START)/FLAG_SPACING-.5)
	var end_flag := ceili((end-MAIN_START)/FLAG_SPACING-.5)
	var positions := PackedVector3Array()
	for i in range(first_flag,end_flag):
		var s := MAIN_START+(i+.5)*FLAG_SPACING
		# Mount just behind the front fascia on the sloped canopy.
		positions.append(_flag_pole(s,front,roof+.1))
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


