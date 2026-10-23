extends RefCounted
## Empty infield viewing bank, approximated from the user's backstraight photo.
const HEIGHT := 2.4
const TOE_OFFSET := 24.0 # Inside racing edge; inner wall's rear face is 22.05 m.
const WIDTH := 40.0
const END_TAPER := 75.0

static func build(geometry: Dictionary) -> Dictionary:
	var reference: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/ai/reference_paths.json"))
	var turns: Array = reference.bank_turn_sections
	var start: float = turns[1][1]+315.0
	var end: float = (turns[2][1]+turns[3][0])*.5
	var road: Array = []
	for strip in geometry.strips:
		if strip.name == "RacingSurface": road = strip.rows
	var rows: Array = []
	var count := int(ceil((end-start)/2.0))
	for i in range(count+1):
		var s := lerpf(start,end,float(i)/count)
		var at := s/4023.36*(road.size()-1)
		var index := int(at)
		var edge := _v(road[index][-1]).lerp(_v(road[index+1][-1]),at-index)
		var outer := _v(road[index][0]).lerp(_v(road[index+1][0]),at-index)
		var inward := edge-outer
		inward.y = 0
		inward = inward.normalized()
		var taper := smoothstep(0.0,END_TAPER,s-start)*smoothstep(0.0,END_TAPER,end-s)
		var row: Array = []
		for j in range(41):
			var d := float(j)
			# Eighteen-metre slopes and a four-metre rounded, broad crest.
			var profile := smoothstep(0.0,18.0,d)*(1.0-smoothstep(22.0,WIDTH,d))
			var p := edge+inward*(TOE_OFFSET+d)
			p.y = -.2+HEIGHT*profile*taper
			row.append([p.x,p.y,p.z])
		rows.append(row)
	return {"name":"InfieldSpectatorBank","colour":"#50643a","collision":true,
		"rows":rows,"start_m":start,"end_m":end,"height_m":HEIGHT}

static func _v(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])
