extends CharacterBody2D

const SPEED := 212.0
var tension := 0.0
var tension_wall := 0
var lock := 0.0
var drop := 0.0
var grace := 0.0
var grip := 1.0
var face := 1
var planted := false
var origin: Vector2
var resistance := 1.0
var wind_force := 0.0
var wall_probe: RayCast2D
var knife_probes: Array[RayCast2D] = []
var knife_anchors: Dictionary[int, Vector2] = {}

func _ready() -> void:
	collision_layer = 0
	collision_mask = 3
	var shape := RectangleShape2D.new()
	shape.size = Vector2(20, 32)
	var box := CollisionShape2D.new()
	box.shape = shape
	box.position.y = -16
	add_child(box)
	wall_probe = RayCast2D.new()
	wall_probe.position.y = -15
	wall_probe.collision_mask = 1
	add_child(wall_probe)
	for height in [-28.0, -11.0]:
		var probe := RayCast2D.new()
		probe.position.y = height
		probe.collision_mask = 1
		add_child(probe)
		knife_probes.append(probe)

func wall_side(prefer: int) -> int:
	for side in [prefer, -prefer]:
		wall_probe.target_position = Vector2(side * 13, 0)
		wall_probe.force_raycast_update()
		if wall_probe.is_colliding():
			return side
	return 0

func reset(at: Vector2) -> void:
	position = at
	velocity = Vector2.ZERO
	tension = 0.0
	tension_wall = 0
	lock = 0.0
	drop = 0.0
	grace = 0.0
	grip = 1.0
	planted = false
	knife_anchors.clear()
	set_collision_mask_value(2, true)

func sample_knives(mask: int, preferred: int) -> int:
	for side in [preferred, -preferred]:
		var contacts: Dictionary[int, Vector2] = {}
		for hand in range(knife_probes.size()):
			if not mask & (1 << hand):
				continue
			var probe := knife_probes[hand]
			probe.target_position = Vector2(side * 14, 0)
			probe.force_raycast_update()
			if probe.is_colliding() and absf(probe.get_collision_normal().x) > 0.8:
				var hit := probe.get_collision_point()
				var previous: Vector2 = knife_anchors.get(hand, hit)
				contacts[hand] = previous if absf(previous.x - hit.x) < 0.5 and absf(previous.y - hit.y) <= 5.0 else hit
		if not contacts.is_empty():
			knife_anchors = contacts
			return side
	knife_anchors.clear()
	return 0

func advance(dt: float, axis: int, up: bool, down: bool, knives: int, jump: bool, wind: bool) -> void:
	var floor_contact := is_on_floor()
	lock = maxf(0.0, lock - dt)
	drop = maxf(0.0, drop - dt)
	grace = 0.10 if floor_contact else maxf(0.0, grace - dt)
	var preferred := axis if axis != 0 else face
	var wall := 0
	if not floor_contact and lock == 0.0 and knives != 0 and not down and grip > 0.0:
		wall = sample_knives(knives, preferred)
	else:
		knife_anchors.clear()
	if axis != 0:
		face = axis
	planted = wall != 0
	var both := knife_anchors.size() == 2
	var staff := down and not floor_contact and lock == 0.0 and wall_side(preferred) != 0
	if floor_contact:
		grip = minf(1.0, grip + dt * 0.95)
	if not both or wall != tension_wall:
		tension = 0.0
	if both and wind:
		tension_wall = wall
		tension = minf(1.0, tension + dt * 2.35)
		velocity = Vector2.ZERO
		move_and_slide()
		return
	if tension >= 0.16:
		var power := tension
		tension = 0.0
		planted = false
		knife_anchors.clear()
		lock = 0.24
		grace = 0.0
		grip = maxf(0.0, grip - 0.22 * power)
		velocity = Vector2(-wall * lerpf(115.0, 345.0, power) * (0.51 if up else 1.0), -lerpf(350.0, 600.0, power))
		move_and_slide()
		return
	tension = 0.0
	var floor_hit := get_last_slide_collision() if jump and down and floor_contact else null
	var support: Object = floor_hit.get_collider() if floor_hit else null
	if is_instance_valid(support) and support is CollisionObject2D and support.collision_layer == 2:
		drop = 0.105
		velocity.y = 65.0
		grace = 0.0
	elif jump and (planted or grace > 0.0):
		velocity.y = -470.0
		if planted:
			velocity.x = -wall * 245.0
			lock = 0.13
			planted = false
			knife_anchors.clear()
		grace = 0.0
	if planted:
		face = wall
		velocity.x = 0.0
		velocity.y = (-150.0 if up else 0.0) if both else (-58.0 if up else 108.0)
		var recovery := 0.38 if both and not up else (-0.16 if both else -0.31) * resistance
		grip = clampf(grip + recovery * dt, 0.0, 1.0)
	elif staff and not jump:
		velocity = Vector2(0, 102)
	else:
		if lock == 0.0:
			velocity.x = move_toward(velocity.x, axis * SPEED, dt * (2150.0 if floor_contact else 1600.0))
		velocity.y = minf(650.0, velocity.y + 1100.0 * dt)
		if not floor_contact:
			velocity.x += wind_force * dt
	set_collision_mask_value(2, drop == 0.0 and velocity.y >= 0.0)
	move_and_slide()
