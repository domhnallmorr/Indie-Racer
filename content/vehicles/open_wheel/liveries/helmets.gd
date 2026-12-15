extends RefCounted

const PAINT := preload("res://content/vehicles/open_wheel/liveries/helmet.gdshader")
enum { RISE, BANDS, BOLT, STAR, FLAG, RINGS, SPLIT }
const ALIASES := {
	"Eddie Cheever Jr.": "Eddie Cheever",
	"Robby McGehee": "Robbie McGehee",
	"Sam Hornish Jnr.": "Sam Hornish Jr.",
	"Scott Sharpe": "Scott Sharp",
}

# Pattern, shell, side panel, stripe, pinstripe. Use driver identity because
# event substitutions can share a car texture and number (Carlson and Herb).
const DESIGNS := {
	"Airton Daré": [RISE, "ffde09", "0751b2", "009555", "ffffff"],
	"Al Unser Jr.": [RINGS, "ed1823", "171628", "ffffff", "b6c8da"],
	"Alex Barron": [SPLIT, "fcfcff", "124fb3", "f52431", "151738"],
	"Anthony Lazzaro": [RISE, "ffffff", "009358", "dc1429", "16202b"],
	"Arie Luyendyk": [BANDS, "ff5712", "ffffff", "164aa2", "15162b"],
	"Billy Boat": [BOLT, "feea23", "c81024", "151420", "ffffff"],
	"Billy Roe": [STAR, "102669", "ffffff", "da1e32", "ffca21"],
	"Brandon Erwin": [RINGS, "ffffff", "dd1328", "ffd124", "151821"],
	"Bruno Junqueira": [BOLT, "ffdf05", "00764d", "0748bc", "ffffff"],
	"Buddy Lazier": [BOLT, "ffffff", "3936a4", "ef1d27", "151323"],
	"Buzz Calkins": [RINGS, "ffd22b", "111429", "ff4321", "ffffff"],
	"Casey Mears": [SPLIT, "ff4722", "122461", "ffce15", "ffffff"],
	"Chris Menninga": [BANDS, "fbfcff", "0052b4", "ff5312", "161625"],
	"Cory Witherill": [BOLT, "171529", "00bdb4", "ff5724", "fff0cd"],
	"Davey Hamilton": [STAR, "ffffff", "df1a26", "184d9f", "0e1331"],
	"Didier André": [RINGS, "1452bf", "ffffff", "ed2139", "101633"],
	"Donnie Beechler": [FLAG, "ffe51f", "d41622", "ffffff", "14141b"],
	"Eddie Cheever": [STAR, "ffffff", "174292", "e91d2b", "e8b551"],
	"Eliseo Salazar": [STAR, "e7202f", "ffffff", "143ba0", "ffffff"],
	"Felipe Giaffone": [SPLIT, "ffde15", "0036a2", "00a459", "ffffff"],
	"Gil de Ferran": [RISE, "ffffff", "123d9b", "f52920", "101630"],
	"Greg Ray": [BOLT, "142161", "ffdf08", "f1361e", "ffffff"],
	"Hélio Castroneves": [BANDS, "1242b6", "eeff12", "ff4112", "ffffff"],
	"Jack Miller": [FLAG, "1555a3", "ffdf19", "ffffff", "de1628"],
	"Jaques Lazier": [RISE, "ffffff", "ea1a31", "3934a8", "14142c"],
	"Jeff Ward": [BOLT, "fe4720", "113eae", "ffed19", "ffffff"],
	"Jeret Schroeder": [SPLIT, "ffffff", "113762", "f6c722", "dc2026"],
	"Jimmy Vasser": [RINGS, "ffffff", "ff5812", "ff8316", "1350ae"],
	"John Hollansworth Jr.": [STAR, "073697", "ed2336", "ffffff", "101832"],
	"Jon Herb": [BANDS, "da1928", "ffffff", "0e3282", "111125"],
	"Laurent Redon": [SPLIT, "174dc1", "ffffff", "e31a36", "132043"],
	"Mark Dismore": [RISE, "161a36", "ffcd00", "ef3324", "ffffff"],
	"Michael Andretti": [FLAG, "c4cbd2", "eb1926", "ffffff", "191b24"],
	"Nicolas Minassian": [BANDS, "153daf", "ffffff", "ff2e32", "fdd524"],
	"Richie Hearn": [BOLT, "ffffff", "fa4916", "054bad", "12214b"],
	"Rick Treadway": [RINGS, "151323", "ffdc17", "ffffff", "e02634"],
	"Robbie Buhl": [BANDS, "ffffff", "008449", "ec1629", "1648a2"],
	"Robbie McGehee": [BOLT, "ffdd10", "0e4ea6", "ffffff", "ed2634"],
	"Robby Gordon": [RISE, "16151c", "ff6211", "ffd71c", "ffffff"],
	"Sam Hornish Jr.": [STAR, "ffdf12", "17151b", "e21c29", "ffffff"],
	"Sarah Fisher": [RISE, "143cb0", "ffffff", "f32944", "ffdb19"],
	"Scott Goodyear": [BANDS, "ffffff", "e4192c", "143d96", "151729"],
	"Scott Sharp": [SPLIT, "11245c", "173da0", "ffe015", "e91c30"],
	"Shigeaki Hattori": [RINGS, "ffffff", "ec1935", "152990", "ffce18"],
	"Stan Wattles": [RISE, "fcfcff", "122a79", "ffbf15", "141728"],
	"Stéphan Grégoire": [BOLT, "1445ad", "ffffff", "ed1c32", "172047"],
	"Tony Stewart": [BANDS, "ffffff", "ee1c2a", "1547a6", "ffdb11"],
	"Tyce Carlson": [SPLIT, "ffd41a", "16181e", "e21e31", "ffffff"],
}

static func apply(visual: Node3D, driver: String, team_colour: Color) -> void:
	var helmet := visual.find_child("DriverHelmet", true, false) as MeshInstance3D
	if not helmet:
		return
	var design: Array = DESIGNS.get(ALIASES.get(driver, driver), [])
	if design.is_empty():
		# Fictional fields and new entrants retain a stable personal accent.
		var seed_value := driver.hash()
		design = [seed_value % 7, team_colour, Color.WHITE,
			Color.from_hsv((seed_value % 360) / 360.0, 0.94, 1.0), Color("101524")]
	var paint := ShaderMaterial.new()
	paint.shader = PAINT
	var bounds := helmet.get_aabb()
	paint.set_shader_parameter("centre", bounds.get_center())
	paint.set_shader_parameter("radius", bounds.size * 0.5)
	paint.set_shader_parameter("pattern", design[0])
	var pigments := ["shell", "panel", "stripe", "trim"]
	for i in pigments.size():
		paint.set_shader_parameter(pigments[i], Color(design[i + 1]))
	helmet.material_override = paint
