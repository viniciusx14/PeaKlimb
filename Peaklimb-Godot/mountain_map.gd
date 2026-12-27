extends RefCounted

# One survey of the mountain. East/west changes here also orient the trail mouths in each room.
const TRAIL := [Vector2(218, 505), Vector2(283, 479), Vector2(337, 448), Vector2(409, 421),
	Vector2(485, 394), Vector2(438, 372), Vector2(519, 348), Vector2(609, 325), Vector2(558, 297),
	Vector2(474, 270), Vector2(405, 248), Vector2(472, 222), Vector2(547, 198), Vector2(606, 171),
	Vector2(544, 148), Vector2(475, 119), Vector2(505, 88)]
const SECRET_OFFSET := {2:Vector2(-74, -10), 3:Vector2(89, 2), 5:Vector2(-67, -10),
	7:Vector2(104, -7), 11:Vector2(-76, -8), 13:Vector2(105, -10), 17:Vector2(-74, -9),
	19:Vector2(104, -13), 23:Vector2(-100, -6), 27:Vector2(-108, -12)}
const EDGE_MARGIN := 19.0

var game: Node2D
var visits: Dictionary[int, Dictionary] = {}
var lock := 0.0
var origins: Dictionary[int, Vector2] = {}

func world_origin(id: int) -> Vector2:
	if origins.is_empty():
		var offset := Vector2.ZERO
		for index in range(game.data.main.size()):
			var current: int = game.data.main[index]
			origins[current] = offset
			if index + 1 >= TRAIL.size():
				continue
			var low: Dictionary = game.data.rooms[current - 1]
			var high: Dictionary = game.data.rooms[int(game.data.main[index + 1]) - 1]
			var east: bool = TRAIL[index + 1].x > TRAIL[index].x
			offset += Vector2(float(low.w) if east else -float(high.w), float(low.exit[1]) - float(high.route[0].y))
	if origins.has(id):
		return origins[id]
	for source: Dictionary in game.data.rooms:
		for door: Dictionary in source.doors:
			if int(door.get("to", 0)) == id and origins.has(int(source.id)):
				var secret: Dictionary = game.data.rooms[id - 1]
				return origins[int(source.id)] + Vector2(float(door.x) - float(secret.entry[0]), float(door.y) - float(secret.route[0].y))
	return Vector2.ZERO

func altitude(room: Dictionary, foot_y: float) -> int:
	var id := int(room.id)
	var index: int = game.data.main.find(id)
	if index < 0:
		for source: Dictionary in game.data.rooms:
			for door: Dictionary in source.doors:
				if int(door.get("to", 0)) == id:
					return altitude(source, float(door.y)) + roundi((float(room.route[0].y) - foot_y) * 0.105)
		return 620
	var rise := 0.0
	for stage in range(index):
		var lower: Dictionary = game.data.rooms[int(game.data.main[stage]) - 1]
		rise += float(lower.route[0].y) - float(lower.exit[1])
	return 620 + roundi((rise + float(room.route[0].y) - foot_y) * 0.105)

func entries(room: Dictionary) -> Array[Dictionary]:
	var id := int(room.id)
	var index: int = game.data.main.find(id)
	var result: Array[Dictionary] = []
	if index < 0:
		return result
	if index > 0:
		var floor_y := float(room.route[0].y)
		var west := int(signf(TRAIL[index - 1].x - TRAIL[index].x))
		result.append({"target": game.data.main[index - 1], "at": Vector2(edge_x(room, west), floor_y), "direction": west, "seam": index - 1})
	if index + 1 < TRAIL.size():
		var facing := int(signf(TRAIL[index + 1].x - TRAIL[index].x))
		result.append({"target": game.data.main[index + 1], "at": Vector2(edge_x(room, facing), room.exit[1]), "direction": facing, "seam": index})
	return result

func edge_x(room: Dictionary, side: int) -> float:
	return float(room.w) - EDGE_MARGIN if side > 0 else EDGE_MARGIN

func crossing(axis: int, dt: float) -> void:
	lock = maxf(0.0, lock - dt)
	if axis == 0 or lock > 0.0 or not game.runner.is_on_floor() or not game.encounter.is_empty():
		return
	for passage in entries(game.room):
		var distance: Vector2 = game.runner.position - passage.at
		if axis == int(passage.direction) and absf(distance.y) < 2.0 and distance.x * axis >= -3.0 and absf(distance.x) <= 21.0:
			game.cross_trail(travel.bind(passage.target), axis)
			return

func travel(target: int) -> void:
	var from := int(game.room.id)
	if target > from and not game.report:
		game.finish()
	visits[from] = {"visited": game.visited.duplicate(), "elapsed": game.elapsed, "checkpoint": game.runner.origin,
		"animals": game.survival.animals.duplicate(true), "traps": game.survival.traps.duplicate(),
		"health": game.survival.health, "cold": game.survival.cold}
	var health: int = game.survival.health
	var cold: float = game.survival.cold
	game.open_room(target)
	if visits.has(target):
		var state := visits[target]
		game.visited = state.visited
		game.elapsed = state.elapsed
		game.runner.origin = state.checkpoint
		game.survival.animals.assign(state.animals)
		game.survival.traps.assign(state.traps)
	game.survival.health = health
	game.survival.cold = cold
	for passage in entries(game.room):
		if int(passage.target) == from:
			game.runner.reset(passage.at - Vector2(passage.direction * 17, 2))
			game.update_camera(1.0)
			break
	lock = 0.36
	game.message = "Trilha de %s" % game.room.name

func point_on_atlas(id: int) -> Vector2:
	var index: int = game.data.main.find(id)
	if index >= 0:
		return TRAIL[index]
	for source: Dictionary in game.data.rooms:
		if source.doors.any(func(door: Dictionary) -> bool: return int(door.get("to", 0)) == id):
			var parent: int = game.data.main.find(int(source.id))
			if parent >= 0:
				return TRAIL[parent] + SECRET_OFFSET.get(id, Vector2(-62, 8))
	return TRAIL[0]
