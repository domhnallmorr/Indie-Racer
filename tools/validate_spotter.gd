extends SceneTree

class BankedPlayer extends "res://game/vehicle/basic_car.gd":
	func has_road_support() -> bool:
		return true

	func road_support_normal() -> Vector3:
		return Vector3.UP.rotated(Vector3.BACK, deg_to_rad(24.0))

var failures: Array[String] = []
var calls: Array[String] = []

func _initialize() -> void:
	call_deferred("validate")

func check(condition: bool, message: String) -> void:
	if not condition:
		failures.append(message)

func validate() -> void:
	var player := Node3D.new()
	var left := Node3D.new()
	var right := Node3D.new()
	root.add_child(player)
	root.add_child(left)
	root.add_child(right)
	var spotter = preload("res://game/race/spotter.gd").new()
	spotter.callout.connect(func(message: String, _sides: int): calls.append(message))
	left.position = Vector3(-3, 0, 0)
	right.position = Vector3(3, 0, 20)
	spotter.update(player, [left, right], 0.1)
	check(calls == ["CAR LEFT"], "Left overlap is called immediately")
	spotter.update(player, [left, right], 1.0)
	check(calls.size() == 1, "Persistent overlap does not spam calls")
	right.position.z = 0
	spotter.update(player, [left, right], 0.1)
	check(spotter.occupied_sides == 3, "Cars on both sides trigger three wide")
	left.position.z = 8
	spotter.update(player, [left, right], 0.1)
	check(spotter.occupied_sides == 3, "Clearance is debounced")
	spotter.update(player, [left, right], 0.4)
	check(calls.back() == "CLEAR LEFT — CAR RIGHT", "Remaining occupied side is explicit")
	right.position.z = -8
	spotter.update(player, [left, right], 0.5)
	check(calls.back() == "CLEAR RIGHT", "Passing car produces a clear call")
	spotter.reset()
	player.rotation.y = PI / 2.0
	left.position = player.global_basis * Vector3(-3, 0, 0)
	spotter.update(player, [left], 0.1)
	check(spotter.occupied_sides == 1, "Detection follows player heading")
	left.hide()
	spotter.update(player, [left], 0.5)
	check(spotter.occupied_sides == 0, "Hidden cars are ignored")
	spotter.reset()
	player.rotation = Vector3.ZERO
	left.show()
	left.position = Vector3(0, 0, -4)
	spotter.update(player, [left], 0.5)
	check(spotter.occupied_sides == 0, "Following a car does not trigger a side call")
	left.position = Vector3(-3, 4, 0)
	spotter.update(player, [left], 0.5)
	check(spotter.occupied_sides == 0, "Cars at another elevation are ignored")
	spotter.reset()
	calls.clear()
	left.position = Vector3(0.8, 0, -4.9)
	spotter.update(player, [left], 0.1)
	check(calls.is_empty(), "Slightly offset nose-to-tail traffic with a bumper gap stays quiet")
	left.position.z = -4.0
	spotter.update(player, [left], 0.1)
	check(calls.is_empty(), "Near-centre traffic stays quiet even if the boxes overlap lengthwise")
	left.position = Vector3(-3, 0, -4.5)
	spotter.update(player, [left], 0.1)
	check(calls.is_empty(), "A car in the next lane with a bumper gap stays quiet")
	left.position.z = -4.25
	check(spotter.update(player, [left], 0.1) == 1, "Real wheel overlap is picked up immediately")
	left.position.z = -4.5
	check(spotter.update(player, [left], 0.1) == 0 and spotter.occupied_sides == 1,
		"Raw detection drops at the bumper gap while display clearance is debounced")
	left.position.z = 0.0
	spotter.update(player, [left], 0.1)
	player.rotation.y = PI
	check(spotter.update(player, [left], 0.1) == 2 and calls == ["CAR LEFT", "CAR RIGHT"],
		"One opponent switches sides immediately during a spin")
	spotter.reset()
	player.rotation.y = 0.0
	left.position = Vector3(-3, 0, -4.9)
	var box := CollisionShape3D.new()
	box.name = "CollisionShape3D"
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.85, 0.64, 6.0)
	box.shape = shape
	left.add_child(box)
	check(spotter.update(player, [left], 0.1) == 1, "Detection uses the installed collision box length")
	spotter.reset()
	calls.clear()
	left.position = Vector3(-24, 0, 0)
	right.position = Vector3(8, 0, 0)
	check(spotter.update(player, [left, right], 0.1) == 3 and calls == ["THREE WIDE — HOLD YOUR LINE"],
		"Cars across multiple lanes are called on both sides")
	left.position.x = -26.4
	check(spotter.update(player, [left], 0.1) == 1, "A wide contact uses the lateral release margin")
	left.position.x = -27
	check(spotter.update(player, [left], 0.5) == 0 and spotter.occupied_sides == 0,
		"Traffic beyond the lateral range clears")
	right.position.z = 5
	check(spotter.update(player, [right], 0.1) == 0, "A car across multiple lanes with a bumper gap stays quiet")
	var banked_player := BankedPlayer.new()
	root.add_child(banked_player)
	right.position = Vector3(18, 0, 0).rotated(Vector3.BACK, deg_to_rad(24.0))
	check(spotter.update(banked_player, [right], 0.1) == 2, "Wide overlap is detected on the same bank")
	right.position += banked_player.road_support_normal() * 4.0
	check(spotter.update(banked_player, [right], 0.5) == 0 and spotter.occupied_sides == 0,
		"Cars well above the bank stay quiet")
	banked_player.position = Vector3(10, 0, 0)
	banked_player.player_state = preload("res://game/vehicle/player_state.gd").new()
	banked_player.add_child(banked_player.player_state)
	banked_player.player_state.set_in_pit_lane(true)
	check(spotter.update(player, [banked_player], 0.1) == 0, "Cars on pit road stay quiet")
	banked_player.player_state.set_in_pit_lane(false)
	check(spotter.update(player, [banked_player], 0.1) == 2, "Traffic is detected once it rejoins from pit road")
	for failure in failures:
		push_error(failure)
	if failures.is_empty():
		print("SPOTTER PASSED: collision-box overlap, wide traffic, banking, clearance, side changes, visibility and following.")
	quit(0 if failures.is_empty() else 1)
