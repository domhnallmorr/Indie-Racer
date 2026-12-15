extends Control
## Shared palette, type and slanted plates for broadcast and driving screens.
const ACCENT := Color("c33745")
const INK := Color("13171f")
const WHITE := Color("f5f7fa")
const MUTED := Color("bec8d3")
const FOLLOWED := Color("ffdc8c")
const FASTER := Color("8ee6a1")
const SLOWER := Color("ff929b")

var font := FontVariation.new()

func _ready() -> void:
	font.base_font = ThemeDB.fallback_font
	font.variation_embolden = 0.65

func _plate(origin: Vector2, extent: Vector2, slant: float, color: Color) -> void:
	draw_colored_polygon(PackedVector2Array([
		origin + Vector2(slant, 0),
		origin + Vector2(extent.x, 0),
		origin + Vector2(extent.x - slant, extent.y),
		origin + Vector2(0, extent.y),
	]), color)

func _text(at: Vector2, value: String, width: float, font_size: int, color: Color, alignment := HORIZONTAL_ALIGNMENT_LEFT) -> void:
	while font_size > 11 and font.get_string_size(value, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x > width:
		font_size -= 1
	draw_string(font, at, value, alignment, width, font_size, color)

func _driver_plate(driver: Dictionary, followed: bool) -> Dictionary:
	var roster: Dictionary = driver.car.get_meta("roster_entry", {})
	# The player's Tipperary livery carries 01 and is outside the AI roster.
	var number := str(roster.get("number", "01" if followed else "—"))
	var team := Color.from_string(str(roster.get("colour", "")), Color("142e7a") if followed else Color("9ba8b8"))
	team = team.lerp(Color("66768a"), 0.26)
	var ink := INK if team.srgb_to_linear().get_luminance() > 0.19 else WHITE
	var driver_name := str(driver.name)
	if " " in driver_name:
		driver_name = driver_name.left(1) + ". " + driver_name.split(" ", true, 1)[1]
	return {"number": number, "team": team, "ink": ink, "driver": driver_name}
