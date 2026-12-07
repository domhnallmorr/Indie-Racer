extends RefCounted
## Backstretch viewing bank and the two shorter banks at the south end.
const LAP := 4023.36
const HEIGHT := 2.4
const TOE_OFFSET := 24.0 # Inside racing edge; inner wall's rear face is 22.05 m.
const WIDTH := 40.0
const END_TAPER := 75.0
const PATH_ORIGIN := Vector2(2162.0,12.0)
const PATH_AREA := Vector2(460.0,28.0)
const PATH_RESOLUTION := Vector2i(1920,128)
const TURN_ONE_SITES := [
	Vector2(550,15),Vector2(566,12),Vector2(587,17),Vector2(612,14),
	Vector2(631,18),Vector2(648,12),Vector2(663,16),
]
const TURN_TWO_SITES := [
	Vector2(1005,13),Vector2(1022,15),Vector2(1045,11),Vector2(1060,16),
	Vector2(1084,14),Vector2(1101,12),Vector2(1120,15),
]

static func path_mask() -> ImageTexture:
	# Station, depth into the bank, and worn width in metres.
	var routes := [
		[Vector3(2165,36.5,0),Vector3(2171,36.7,1.9),Vector3(2186,37.2,2.1),
			Vector3(2202,36.4,1.8),Vector3(2220,36.3,2.1),Vector3(2243,37.1,1.8),
			Vector3(2263,37.5,2.0),Vector3(2284,37.2,1.8),Vector3(2305,36.7,2.1),
			Vector3(2326,37.4,1.8),Vector3(2355,36.8,1.8),Vector3(2389,36.5,1.9),
			Vector3(2421,37.2,1.7),Vector3(2463,36.1,1.9),Vector3(2497,36.7,1.8),
			Vector3(2537,36.0,1.65),Vector3(2578,36.9,1.65),Vector3(2604,36.0,1.5),
			Vector3(2619,35.6,0)],
		[Vector3(2186,37.2,1.1),Vector3(2187,31.8,.95),Vector3(2188.4,27.1,.85),Vector3(2192,23.6,0)],
		[Vector3(2220,36.3,1.05),Vector3(2224,31.4,.95),Vector3(2227,26.8,.82),Vector3(2231.5,21.6,0)],
		[Vector3(2263,37.5,1.1),Vector3(2265.3,32.6,.96),Vector3(2260.9,27.4,.76),Vector3(2259.3,22.4,0)],
		[Vector3(2305,36.7,1.0),Vector3(2305.8,31.5,.87),Vector3(2308,26.4,.77),Vector3(2309,20.8,0)],
		[Vector3(2377,36.6,1.0),Vector3(2381,30.9,.9),Vector3(2380,25.9,.76),Vector3(2374,21.2,0)],
		[Vector3(2463,36.1,1.0),Vector3(2465,28.4,.85),Vector3(2462,23.9,.74),Vector3(2456,20.2,0)],
		[Vector3(2553,36.3,.96),Vector3(2559,29.3,.86),Vector3(2557,24.3,.7),Vector3(2554,21.4,0)],
	]
	var mask := Image.create_empty(PATH_RESOLUTION.x,PATH_RESOLUTION.y,false,Image.FORMAT_R8)
	for route: Array in routes:
		for i in range(route.size()-1):
			var start: Vector3 = route[i]
			var end: Vector3 = route[i+1]
			var before: Vector3 = route[maxi(0,i-1)]
			var after: Vector3 = route[mini(route.size()-1,i+2)]
			var previous := start
			var steps := ceili(start.distance_to(end)/1.5)
			for step in range(1,steps+1):
				var point := start.cubic_interpolate(end,before,after,float(step)/steps)
				_paint_segment(mask,previous,point)
				previous = point
	mask.generate_mipmaps()
	return ImageTexture.create_from_image(mask)

static func _paint_segment(mask: Image, from: Vector3, to: Vector3) -> void:
	var texels_per_metre := Vector2(PATH_RESOLUTION)/PATH_AREA
	var a := Vector2(from.x,from.y)-PATH_ORIGIN
	var b := Vector2(to.x,to.y)-PATH_ORIGIN
	var segment := b-a
	var margin := Vector2.ONE*(maxf(from.z,to.z)*.5+.24)
	var first := Vector2i(((a.min(b)-margin)*texels_per_metre).floor()).max(Vector2i.ZERO)
	var end := Vector2i(((a.max(b)+margin)*texels_per_metre).ceil()).min(PATH_RESOLUTION)
	for y in range(first.y,end.y):
		for x in range(first.x,end.x):
			var point := (Vector2(x,y)+Vector2(.5,.5))/texels_per_metre
			var along := clampf((point-a).dot(segment)/segment.length_squared(),0.0,1.0)
			var distance := point.distance_to(a+segment*along)
			var width := lerpf(from.z,to.z,along)
			var wear := smoothstep(0.0,.65,width)*(1.0-smoothstep(width*.19,width*.5+.24,distance))
			mask.set_pixel(x,y,Color(maxf(mask.get_pixel(x,y).r,wear),0,0))

static func build(geometry: Dictionary) -> Dictionary:
	var reference: Dictionary = JSON.parse_string(FileAccess.get_file_as_string("res://content/tracks/indianapolis/ai/reference_paths.json"))
	var turns: Array = reference.bank_turn_sections
	var start: float = turns[1][1]+315.0
	var end: float = (turns[2][1]+turns[3][0])*.5
	return _bank(_road(geometry),"InfieldSpectatorBank",start,end,TOE_OFFSET,HEIGHT,Vector3i(18,22,int(WIDTH)),END_TAPER)

static func turn_mounds(geometry: Dictionary) -> Array[Dictionary]:
	var road := _road(geometry)
	var first := _bank(road,"FirstTurnMound",532.0,680.0,31.0,2.50,Vector3i(13,18,32),25.0)
	first.spectator_sites = TURN_ONE_SITES
	var second := _bank(road,"SecondTurnMound",984.0,1140.0,37.0,2.65,Vector3i(12,17,29),29.0)
	second.spectator_sites = TURN_TWO_SITES
	return [first,second]

static func _road(geometry: Dictionary) -> Array:
	for strip in geometry.strips:
		if strip.name == "RacingSurface":
			return strip.rows
	return []

static func _bank(road: Array, name: String, start: float, end: float, offset: float,
		height: float, profile: Vector3i, taper_length: float) -> Dictionary:
	var rows: Array = []
	var count := int(ceil((end-start)/2.0))
	for i in range(count+1):
		var s := lerpf(start,end,float(i)/count)
		var at := s/LAP*(road.size()-1)
		var index := int(at)
		var edge := _v(road[index][-1]).lerp(_v(road[index+1][-1]),at-index)
		var outer := _v(road[index][0]).lerp(_v(road[index+1][0]),at-index)
		var inward := edge-outer
		inward.y = 0
		inward = inward.normalized()
		var taper := smoothstep(0.0,taper_length,s-start)*smoothstep(0.0,taper_length,end-s)
		var row: Array = []
		for j in range(profile.z+1):
			var d := float(j)
			var cross_section := smoothstep(0.0,profile.x,d)*(1.0-smoothstep(profile.y,profile.z,d))
			var p := edge+inward*(offset+d)
			p.y = -.2+height*cross_section*taper
			row.append([p.x,p.y,p.z])
		rows.append(row)
	return {"name":name,"colour":"#50643a","collision":true,
		"rows":rows,"start_m":start,"end_m":end,"height_m":height}

static func _v(p: Array) -> Vector3:
	return Vector3(p[0],p[1],p[2])
