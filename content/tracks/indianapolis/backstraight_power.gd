@tool
extends "res://content/tracks/indianapolis/water_tower.gd"
## Decorative distribution line outside the oval, behind both end grandstands.
const START_M := 1100.0
const END_M := 2520.0
const SETBACK := 12.0
const GRANDSTAND_SETBACK := 65.0
const POLE_HEIGHT := 18.0
var pole_positions: Array[Vector3] = []

func _ready() -> void:
	var geometry: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/geometry.json"))
	var road: Array = []
	for strip in geometry.strips:
		if strip.name == "RacingSurface": road = strip.rows
	for spec in [["Wood","655747"],["Hardware","777e79"],["Insulators","a4afa9"],["Wires","343b3b"]]:
		var material := StandardMaterial3D.new()
		material.albedo_color = Color(spec[1])
		material.roughness = .9
		var builder := SurfaceTool.new()
		builder.begin(Mesh.PRIMITIVE_TRIANGLES)
		builder.set_material(material)
		batches[spec[0]] = builder
	var spans := int(ceil((END_M-START_M)/42.0))
	var attachments: Array = []
	for i in range(spans+1):
		var s := lerpf(START_M,END_M,float(i)/spans)
		var at := s/4023.36*(road.size()-1)
		var index := int(at)
		var outer := _v(road[index][0]).lerp(_v(road[index+1][0]),at-index)
		var inner := _v(road[index][-1]).lerp(_v(road[index+1][-1]),at-index)
		var outward := outer-inner
		outward.y = 0
		outward = outward.normalized()
		# Bring the straight section in front of the workshop (facade at 30 m).
		# Transition beyond the suites and before the Turn 3 stand footprint.
		var near_track := smoothstep(1450.0,1600.0,s)*(1.0-smoothstep(2100.0,2230.0,s))
		var setback := lerpf(GRANDSTAND_SETBACK,SETBACK,near_track)
		var base := outer+outward*(setback+.5)
		base.y = -.18
		pole_positions.append(base)
		var pole := CylinderMesh.new()
		pole.bottom_radius = .23
		pole.top_radius = .14
		pole.height = POLE_HEIGHT
		pole.radial_segments = 10
		_append("Wood",pole,Transform3D(Basis.IDENTITY,base+Vector3.UP*POLE_HEIGHT*.5))
		var arm := base+Vector3.UP*17.1
		_bar("Wood",arm-outward*1.8,arm+outward*1.8,.10)
		for side in [-1.0,1.0]:
			_bar("Hardware",base+Vector3.UP*15.8,arm+outward*side*1.45,.035)
		var points: Array[Vector3] = []
		for offset in [-1.5,0.,1.5]:
			var foot: Vector3 = arm+outward*offset
			_bar("Hardware",foot,foot+Vector3.UP*.45,.035)
			_bar("Insulators",foot+Vector3.UP*.15,foot+Vector3.UP*.40,.12,10)
			points.append(foot+Vector3.UP*.45)
		# Lower communications cable accompanies the three power conductors.
		points.append(base+Vector3.UP*12.5+outward*.25)
		attachments.append(points)
	for i in range(spans):
		for wire in range(4):
			var a: Vector3 = attachments[i][wire]
			var b: Vector3 = attachments[i+1][wire]
			var previous := a
			for segment in range(1,17):
				var t := float(segment)/16.0
				var next := a.lerp(b,t)-Vector3.UP*(4.0*t*(1.0-t)*(1.0 if wire < 3 else 1.35))
				_bar("Wires",previous,next,.025 if wire < 3 else .035,5)
				previous = next
	# End-pole stays anchor away from the last span, outside the scenery footprint.
	for i in [0,spans]:
		var neighbour := 1 if i == 0 else spans-1
		var away := (pole_positions[i]-pole_positions[neighbour]).normalized()
		_bar("Hardware",pole_positions[i]+Vector3.UP*16.5,pole_positions[i]+away*7+Vector3.UP*.15,.025)
	for key in batches:
		var instance := MeshInstance3D.new()
		instance.name = key
		instance.mesh = batches[key].commit()
		add_child(instance)
	batches.clear()
