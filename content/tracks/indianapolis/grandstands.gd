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
const CROWD = preload("res://content/tracks/mile_oval/grandstands/crowd_support_atlas.png")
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
	["North Vista",2715.0,2895.0,34,false,false],
	["Northwest Vista",2910.0,3270.0,34,false,false],
	["J Stand",3285.0,3385.0,30,false,false],
	["H Stand",3400.0,3490.0,30,false,false],
	["C Stand",MAIN_START-180.0,MAIN_START-10.0,34,true,false],
	["Tower Terrace",TERRACE_END-TERRACE_LENGTH,TERRACE_END,40,false,true],
	["Pit Road Terrace",LAP+70.0,LAP+235.0,18,false,true],
]
var _road: Array = []
var _builders: Dictionary = {}
var _frames: Dictionary = {}
var _materials: Dictionary = {}
var _origin := Vector3.ZERO
var _inside := false
var _lateral_shift := 0.0
var _container: Node3D

func _ready() -> void:
	var data: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/geometry.json"))
	for strip in data.strips:
		if strip.name == "RacingSurface":
			_road = strip.rows
	if _road.is_empty():
		return
	for pair in [["Concrete","969b98"],["Benches","c9cfce"],["Steel","566564"],
			["Roof","cbd1ce"],["Fascia","eeeae0"],["Underside","4e5b59"]]:
		_materials[pair[0]] = _material(pair[1])
	_materials["SuiteGlass"] = _material("263c44")
	_materials["RedSeats"] = _material("96524b")
	_materials["CreamSeats"] = _material("d7d0b7")
	var crowd := _material("c5c5c5")
	crowd.albedo_texture = CROWD
	crowd.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	_materials["Spectators"] = crowd
	for stand in STANDS:
		_build_stand(stand)
	_frames.clear()

func _build_stand(spec: Array) -> void:
	var first := float(spec[1])
	var end := float(spec[2])
	var rows := int(spec[3])
	var roofed := bool(spec[4])
	_inside = bool(spec[5])
	_lateral_shift = -TERRACE_SHIFT if str(spec[0]) == "Tower Terrace" else 0.0
	_frames.clear()
	_container = Node3D.new()
	_container.name = str(spec[0]).replace(" ","")
	_origin = _point((first+end)*.5,0,0)
	_container.position = _origin
	_container.set_meta("stand_name",spec[0])
	_container.set_meta("rows",rows)
	_container.set_meta("roofed",roofed)
	add_child(_container)
	_builders.clear()
	if str(spec[0]) == "Tower Terrace":
		_build_tower_terrace(first,end)
		return
	var enclosed := str(spec[0]) == "C Stand"
	for key in _materials:
		if not enclosed and key in ["SuiteGlass","RedSeats","CreamSeats"]: continue
		if enclosed and key == "Spectators": continue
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
	var bays := maxi(1,int(ceil((end-first)/22)))
	var bay_length := (end-first)/bays
	var front := 8.0 if not _inside else 43.0
	var tread := .86
	var rise := .46
	var base := 3.0 if roofed else 1.8
	var rear := front+rows*tread
	var top := base+(rows-1)*rise
	for bay in range(bays):
		var a := first+bay*bay_length
		var b := a+bay_length
		# Treads and risers follow the actual wall, including the curved vistas.
		_ribbon("Concrete",a,b,front,0,front,base-rise)
		for row in range(rows):
			var d := front+row*tread
			var h := base+row*rise
			_ribbon("Concrete",a,b,d,h,d+tread,h)
			_ribbon("Concrete",a,b,d,h-rise,d,h)
			_ribbon("Benches",a+1,b-1,d+.38,h+.30,d+.73,h+.30)
			_ribbon("Spectators",a+1.1,b-1.1,d+.35,h+.33,d+.74,h+.88,true)
			# Half-steps through a 2 m aisle between seating blocks.
			_box("Concrete",a,a+1,d,d+tread*.5,h-rise*.5,h)
		_ribbon("Concrete",a,b,rear,top,rear+2.5,top)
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
	for s in [first,end]:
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

func _commit_meshes() -> void:
	for key in _builders:
		var builder: SurfaceTool = _builders[key]
		builder.generate_normals()
		var mesh := MeshInstance3D.new()
		mesh.name = key
		mesh.mesh = builder.commit()
		_container.add_child(mesh)

func _begin_terrace_batches(keys: Array) -> void:
	_builders.clear()
	for key in keys:
		var builder := SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		builder.set_material(_materials[key])
		_builders[key] = builder

func _terrace_seating(a: float,b: float,front: float,base: float,rows: int,rise: float) -> void:
	var rear := front+rows*.82
	var top := base+(rows-1)*rise
	for row in range(rows):
		var d := front+row*.82
		var h := base+row*rise
		_ribbon("Concrete",a,b,d,h,d+.82,h)
		_ribbon("Concrete",a,b,d,h-rise,d,h)
		_ribbon("Benches",a+1,b-1,d+.30,h+.32,d+.70,h+.32)
		_ribbon("Benches",a+1,b-1,d+.70,h+.32,d+.73,h+.65)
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
	_begin_terrace_batches(["Concrete","Benches","Steel"])
	for bay in range(18):
		var a := lerpf(first,end,bay/18.0)
		var b := lerpf(first,end,(bay+1)/18.0)
		_terrace_seating(a,b,43.0,1.5,32,.34)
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
		_begin_terrace_batches(["Concrete","Benches","Steel","Roof","Underside","Fascia","SuiteGlass"])
		for bay in range(3):
			var s0 := lerpf(a,b,bay/3.0)
			var s1 := lerpf(a,b,(bay+1)/3.0)
			_terrace_seating(s0,s1,56.0,15.3,8,.32)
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

func _build_double_tier(first: float,end: float,enclosed: bool = false) -> void:
	# Photo-inspired Paddock/Penthouse: a low bowl and a separate upper deck,
	# with daylight and exposed lattice steel between them. No solid infill.
	_container.set_meta("tiers",2)
	_container.set_meta("start_distance_m",first)
	_container.set_meta("end_distance_m",end)
	_container.set_meta("enclosed_upper_rear",enclosed)
	_container.set_meta("upper_rows",10 if enclosed else 20)
	_container.set_meta("seating_canopy",not enclosed)
	var bays := maxi(1,ceili((end-first)/22.0))
	var length := (end-first)/bays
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
				if not enclosed:
					_ribbon("Spectators",a+1.1,b-1.1,d+.32,h+.34,d+.70,h+.85,true)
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

func _ribbon(key: String,a: float,b: float,d0: float,h0: float,d1: float,h1: float,crowd: bool = false) -> void:
	# Intermediate sections preserve the frontstretch dogleg instead of bridging it.
	var steps := maxi(1,int(ceil((b-a)/6)))
	for i in range(steps):
		var s0 := lerpf(a,b,float(i)/steps)
		var s1 := lerpf(a,b,float(i+1)/steps)
		_quad(key,_point(s0,d0,h0),_point(s0,d1,h1),_point(s1,d1,h1),_point(s1,d0,h0),crowd,(s0-a)/8.0,(s1-a)/8.0)

func _quad(key: String,a: Vector3,b: Vector3,c: Vector3,d: Vector3,crowd: bool = false,u0: float = 0,u1: float = 1) -> void:
	var builder: SurfaceTool = _builders[key]
	var verts := [a,b,c,d]
	var uv := [Vector2(u0,.065),Vector2(u0,.002),Vector2(u1,.002),Vector2(u1,.065)]
	for idx in [0,1,2,0,2,3]:
		builder.set_uv(uv[idx] if crowd else Vector2.ZERO)
		builder.add_vertex(verts[idx]-_origin)

func _box(key: String,a: float,b: float,d0: float,d1: float,h0: float,h1: float) -> void:
	_ribbon(key,a,b,d0,h0,d0,h1)
	_ribbon(key,a,b,d1,h1,d1,h0)
	_ribbon(key,a,b,d0,h1,d1,h1)
	_ribbon(key,a,b,d1,h0,d0,h0)
	for s in [a,b]:
		_quad(key,_point(s,d0,h0),_point(s,d1,h0),_point(s,d1,h1),_point(s,d0,h1))


