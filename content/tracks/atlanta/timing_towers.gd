@tool
extends "res://content/tracks/homestead/mesh_builder.gd"
## Period-style scoring pylons beside the pit-speed boundaries.
var tower_positions: Array[Vector3] = []

func build(data: Dictionary) -> void:
	for item in [["steel","8b9393"],["black","242d30"],["white","e2e0cf"],
		["red","a83831"],["base","a4a496"]]: _material(item[0],item[1])
	for strip in data.strips:
		if strip.name not in ["PitSpeedStart","PitSpeedEnd"]: continue
		var edge := (Vector3(strip.rows[0][1][0],0,strip.rows[0][1][2])+Vector3(strip.rows[1][1][0],0,strip.rows[1][1][2]))*.5
		var origin := edge+Vector3(0,-.16,-17)
		tower_positions.append(origin)
		_placement = Transform3D(Basis.IDENTITY,origin)
		_box("base",Vector3(0,.4,0),Vector3(6,.8,5))
		for x in [-1.6,1.6]:
			_beam("steel",Vector3(x,.8,0),Vector3(x,28,0),.3)
		_box("black",Vector3(0,18,0),Vector3(5,21,1.5))
		_box("red",Vector3(0,29,0),Vector3(5.5,2,1.8))
		_box("white",Vector3(0,30.2,0),Vector3(5.7,.4,2))
		for side in [-1.0,1.0]:
			_label("PIT IN" if strip.name == "PitSpeedStart" else "PIT OUT",Vector3(0,29,side*.96),side,.014)
			_label("LAP  001",Vector3(0,26,side*.81),side,.013)
			for row in range(8):
				_label("%02d   --" % (row+1),Vector3(0,23.5-row*2,side*.81),side,.016)
		for y in range(2,27,3):
			_beam("steel",Vector3(-1.6,y,-1),Vector3(1.6,y+3,-1),.09)
	_finish()

func _label(text: String, point: Vector3, side: float, scale: float) -> void:
	var label := Label3D.new()
	label.text = text
	label.font_size = 96
	label.pixel_size = scale
	label.modulate = Color("eddfb0")
	label.outline_size = 0
	label.no_depth_test = false
	label.transform = _placement*Transform3D(Basis(Vector3.UP,PI if side<0 else 0),point)
	add_child(label)
