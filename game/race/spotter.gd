extends RefCounted
## Player-relative overlap detection, independent of presentation and audio.
signal callout(message: String, occupied_sides: int)

const BasicCar = preload("res://game/vehicle/basic_car.gd")
const LEFT := 1
const RIGHT := 2
const DEFAULT_HALF_SIZE := Vector3(0.925, 0.32, 2.175)
const SIDE_RANGE := 26.0 # Covers the widest racing surface in the current track set.
const SIDE_RELEASE_MARGIN := 0.6
const CLEAR_DELAY := 0.4

class Contact:
	var side: int
	var clear_at: float

var occupied_sides := 0
var _contacts: Dictionary[int, Contact] = {}
var _elapsed := 0.0

func reset() -> void:
	occupied_sides = 0
	_contacts.clear()
	_elapsed = 0.0

func update(player: Node3D, cars: Array, delta: float) -> int:
	_elapsed += delta
	var detected := 0
	var player_box := _collision_box(player)
	var player_pose := player_box.global_transform if player_box != null else player.global_transform
	var player_half_size := _half_size(player_box) * player_pose.basis.get_scale().abs()
	var player_basis := player_pose.basis.orthonormalized()
	var to_player := player_basis.transposed()
	var road_up := player_basis.y
	if player is BasicCar and player.has_road_support():
		road_up = player.road_support_normal()
	for car in cars:
		if not is_instance_valid(car) or car == player or not car.is_visible_in_tree():
			continue
		if car is BasicCar and car.player_state != null and car.player_state.is_in_pit_lane:
			continue
		var car_box := _collision_box(car)
		var car_pose: Transform3D = car_box.global_transform if car_box != null else car.global_transform
		var separation := car_pose.origin - player_pose.origin
		var offset := to_player * separation
		if absf(separation.dot(road_up)) > 2.5 or absf(offset.x) < player_half_size.x:
			continue
		var side := LEFT if offset.x < 0.0 else RIGHT
		var id: int = car.get_instance_id()
		var contact: Contact = _contacts.get(id)
		var margin := SIDE_RELEASE_MARGIN if contact != null and contact.side == side else 0.0
		if absf(offset.x) > SIDE_RANGE + margin:
			continue
		# Project the opponent's oriented box onto the player's longitudinal axis.
		var other: Basis = to_player * car_pose.basis
		var projection := Vector3(other.x.z, other.y.z, other.z.z).abs()
		var reach := player_half_size.z + projection.dot(_half_size(car_box))
		if absf(offset.z) > reach:
			continue
		detected |= side
		if contact == null:
			contact = Contact.new()
			_contacts[id] = contact
		# One opponent can only hold one side, even if it crosses during the delay.
		contact.side = side
		contact.clear_at = _elapsed + CLEAR_DELAY
	var next := 0
	for id in _contacts.keys():
		var contact: Contact = _contacts[id]
		if _elapsed >= contact.clear_at:
			_contacts.erase(id)
		else:
			next |= contact.side
	if next == occupied_sides:
		return detected
	var previous := occupied_sides
	occupied_sides = next
	var message := ""
	match next:
		3: message = "THREE WIDE — HOLD YOUR LINE"
		LEFT: message = "CLEAR RIGHT — CAR LEFT" if previous == 3 else "CAR LEFT"
		RIGHT: message = "CLEAR LEFT — CAR RIGHT" if previous == 3 else "CAR RIGHT"
		0:
			message = "ALL CLEAR" if previous == 3 else ("CLEAR LEFT" if previous == LEFT else "CLEAR RIGHT")
	callout.emit(message, occupied_sides)
	return detected

func _collision_box(car: Node3D) -> CollisionShape3D:
	var collision := car.get_node_or_null("CollisionShape3D") as CollisionShape3D
	if collision != null and collision.shape is BoxShape3D:
		return collision
	return null

func _half_size(collision: CollisionShape3D) -> Vector3:
	return DEFAULT_HALF_SIZE if collision == null else (collision.shape as BoxShape3D).size * 0.5
