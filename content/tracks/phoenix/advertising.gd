@tool
extends Node3D
## Existing period sponsor artwork on the actual Phoenix wall facets.
## Placements are authored scenery, not a claim about the 2001 sponsor roster.
const ART = preload("res://content/tracks/mile_oval/wall_ads/wall_ads.gd")
var panels: Array[Dictionary] = []
var _paint: Array[SurfaceTool] = []
var _logos: Array[SurfaceTool] = []
var _steel: SurfaceTool
var _stations: Array = []
var _wall: Array = []
var _apron: Array = []
var _scenery: Node3D
var _lap := 0.0

func build(data: Dictionary, scenery: Node3D) -> void:
	_scenery = scenery
	_stations = scenery._stations
	_lap = scenery._lap
	for strip in data.strips:
		if strip.name == "OuterWall": _wall = strip.rows
		if strip.name == "Apron": _apron = strip.rows
	for i in range(ART.NAMES.size()):
		var logo := StandardMaterial3D.new()
		logo.albedo_texture = ART.LOGOS[i]
		logo.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		logo.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		logo.roughness = .95
		logo.cull_mode = BaseMaterial3D.CULL_DISABLED
		logo.uv1_scale = Vector3(ART.REGIONS[i].size.x,ART.REGIONS[i].size.y,1)
		logo.uv1_offset = Vector3(ART.REGIONS[i].position.x,ART.REGIONS[i].position.y,0)
		_logos.append(_builder(logo))
		var paint := StandardMaterial3D.new()
		paint.albedo_color = Color("d2232b") if i == 3 else (Color("204c91") if i == 6 else Color("eeeae0"))
		paint.roughness = .95
		paint.cull_mode = BaseMaterial3D.CULL_DISABLED
		_paint.append(_builder(paint))
	var metal := StandardMaterial3D.new()
	metal.albedo_color = Color("69716e")
	metal.roughness = .85
	_steel = _builder(metal)
	# Mounted within the vertical portion of the existing outer catch fence.
	for i in range(5):
		_panel("BeforeDoglegFence",520+i*32,24,1.65,3.95,false,[2,5,6,4,3][i],2,.30)
	# Sparse wall panels leave most of the blue outer wall visible.
	var outer_stations := [24.0,112.0,242.0,330.0,415.0,480.0,710.0,808.0,895.0,1185.0,1410.0,1510.0]
	for i in range(outer_stations.size()):
		_panel("OuterWall",outer_stations[i],17.5,.10,1.08,false,(i+2)%8,3,.04)
	# This is the racing-facing (+outward) face of the main-straight separator.
	var station := 1460.0
	var index := 0
	var pit_wall_height: float = _scenery.PIT_WALL_HEIGHT
	while station+12.0 < _lap+178.0:
		_panel("PitWallTrackFace",station,12.0,pit_wall_height/14.0,pit_wall_height*14.0/15.0,true,index%8,3,.04)
		station += 12.5
		index += 1
	for i in range(4):
		_bank_board(960+i*50.0,[6,2,5,4][i],false)
	for i in range(4):
		_bank_board(1218+i*38.0,[3,6,7,2][i],true)
	for i in range(ART.NAMES.size()):
		_finish(ART.NAMES[i]+"Backgrounds",_paint[i])
		_finish(ART.NAMES[i]+"Artwork",_logos[i])
	_finish("BankBoardSupports",_steel)
	_paint.clear()
	_logos.clear()
	_scenery = null

func _builder(material: Material) -> SurfaceTool:
	var s := SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	s.set_material(material)
	return s

func _sample(s: float) -> Dictionary:
	s = fposmod(s,_lap)
	var i := 0
	while i < _stations.size()-2 and float(_stations[i+1]) < s: i += 1
	var t := inverse_lerp(float(_stations[i]),float(_stations[i+1]),s)
	var outer := _v(_wall[i][1]).lerp(_v(_wall[i+1][1]),t)
	var outward := _v(_wall[i][0]).lerp(_v(_wall[i+1][0]),t)-outer
	outward.y = 0
	return {"point":outer,"outward":outward.normalized()}

func _on_wall(s: float, height: float, inner: bool, lift: float) -> Vector3:
	var sample := _sample(s)
	if inner:
		return _scenery._pit_wall_point(_apron,s)+sample.outward*(.25+lift)+Vector3.UP*height
	return sample.point-sample.outward*lift+Vector3.UP*height

func _panel(zone: String, start: float, length: float, low: float, high: float, inner: bool, brand: int, repeats: int, lift: float) -> void:
	panels.append({"zone":zone,"station":start,"length":length,"brand":ART.NAMES[brand]})
	_strip(_paint[brand],start,start+length,low,high,inner,lift)
	var logo_height := (high-low)*.77
	for repeat in range(repeats):
		var mid := start+(repeat+.5)*length/repeats
		var width := minf(ART.ASPECTS[brand]*logo_height,length/repeats*.9)
		var h: float = width/ART.ASPECTS[brand]
		_strip(_logos[brand],mid-width*.5,mid+width*.5,(low+high-h)*.5,(low+high+h)*.5,inner,lift+.025)

func _strip(surface: SurfaceTool, start: float, end: float, low: float, high: float, inner: bool, lift: float) -> void:
	var samples: Array[float] = [start]
	for lap in range(int(floor(start/_lap)),int(floor(end/_lap))+1):
		for station in _stations:
			var s: float = float(station)+lap*_lap
			if s>start+.0001 and s<end-.0001: samples.append(s)
	samples.append(end)
	samples.sort()
	for i in range(samples.size()-1):
		var a := samples[i]
		var b := samples[i+1]
		var u := (a-start)/(end-start) if inner else 1-(a-start)/(end-start)
		var v := (b-start)/(end-start) if inner else 1-(b-start)/(end-start)
		var p := [_on_wall(a,low,inner,lift),_on_wall(b,low,inner,lift),_on_wall(b,high,inner,lift),_on_wall(a,high,inner,lift)]
		var normal: Vector3 = _sample((a+b)*.5).outward*(1.0 if inner else -1.0)
		_quad(surface,p,[Vector2(u,1),Vector2(v,1),Vector2(v,0),Vector2(u,0)],normal)

func _bank_height(s: float, distance: float, turn4: bool) -> float:
	if turn4:
		var taper := _ease((s-1180)/45)*_ease((1380-s)/45)
		return -.25+taper*pow(sin(PI*(distance-3)/40),1.3)*(_sample(s).point.y+11+.35*sin(s*.11))
	var taper := _ease((s-760)/45)*_ease((1170-s)/25)
	var profile := _ease((distance-3)/15)*(1-_ease((distance-38)/25))
	return -.25+taper*(8.25*profile+.28*sin(s*.13+distance*.41)*sin(PI*profile))

func _bank_board(station: float, brand: int, turn4: bool) -> void:
	var sample := _sample(station)
	var normal: Vector3 = -sample.outward
	var center: Vector3 = sample.point+sample.outward*11
	var ground := maxf(_bank_height(station-13,11,turn4),maxf(_bank_height(station,11,turn4),_bank_height(station+13,11,turn4)))
	center.y = ground+2.25
	var pose := Transform3D(Basis(Vector3.UP.cross(normal),Vector3.UP,normal),center)
	var width := 26.0
	var height := 4.0
	_flat(_paint[brand],pose,Vector2(width,height),0)
	var logo_height := 3.2
	var logo_width := minf(23,ART.ASPECTS[brand]*logo_height)
	_flat(_logos[brand],pose,Vector2(logo_width,logo_width/ART.ASPECTS[brand]),.025)
	for x in [-11.5,0.0,11.5]:
		var mesh := BoxMesh.new()
		mesh.size = Vector3(.18,4.7,.23)
		var array := ArrayMesh.new()
		array.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,mesh.surface_get_arrays(0))
		_steel.append_from(array,0,pose*Transform3D(Basis.IDENTITY,Vector3(x,-.25,-.18)))
	panels.append({"zone":"Turn4Bank" if turn4 else "Turn3Bank","station":station,"brand":ART.NAMES[brand],"bottom_height":center.y-height*.5})

func _flat(surface: SurfaceTool, pose: Transform3D, size: Vector2, z: float) -> void:
	var points: Array = []
	for p in [Vector3(-size.x/2,-size.y/2,z),Vector3(size.x/2,-size.y/2,z),Vector3(size.x/2,size.y/2,z),Vector3(-size.x/2,size.y/2,z)]: points.append(pose*p)
	_quad(surface,points,[Vector2(0,1),Vector2(1,1),Vector2(1,0),Vector2(0,0)],pose.basis.z)

func _quad(surface: SurfaceTool, points: Array, uvs: Array, normal: Vector3) -> void:
	for i in [0,2,1,0,3,2]:
		surface.set_normal(normal)
		surface.set_uv(uvs[i])
		surface.add_vertex(points[i])

func _finish(label: String, surface: SurfaceTool) -> void:
	surface.index()
	var mesh := MeshInstance3D.new()
	mesh.name = label
	mesh.mesh = surface.commit()
	mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mesh)

func _ease(t: float) -> float:
	t = clampf(t,0,1)
	return t*t*t*(10+t*(-15+6*t))

func _v(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])
