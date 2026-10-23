@tool
extends "res://content/tracks/mile_oval/grandstands/catchfence.gd"
## Sample actual wall distances: the imported section-boundary rows are uneven.
var _wall: Array = []
var _distances := PackedFloat32Array()
var _length := 0.0

func _ready() -> void:
	pass

func build(data: Dictionary) -> void:
	for strip in data.strips:
		if strip.name == "OuterWall": _wall = strip.rows
	_distances.append(0)
	for i in range(1,_wall.size()):
		_length += _v(_wall[i][1]).distance_to(_v(_wall[i-1][1]))
		_distances.append(_length)
	_build_fence(0,_length,true)

func _point(s: float, height: float) -> Vector3:
	var station := fposmod(s,_length)
	var i := clampi(_distances.bsearch(station)-1,0,_wall.size()-2)
	var t := (station-_distances[i])/(_distances[i+1]-_distances[i])
	var inner := _v(_wall[i][2]).lerp(_v(_wall[i+1][2]),t)
	var outer := _v(_wall[i][3]).lerp(_v(_wall[i+1][3]),t)
	var outward := (outer-inner).normalized()
	return (inner+outer)*.5+Vector3.UP*height-outward*maxf(0,height-2.8)*.75

func _v(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])
