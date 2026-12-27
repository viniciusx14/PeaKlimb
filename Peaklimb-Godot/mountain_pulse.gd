extends RefCounted

const BRIDGE := [176, 643, 274, 16]
const BASIN := [45, 910, 405, 70]
const SUPPORTS := [[78, 851, 111, 18], [160, 796, 123, 18], [242, 741, 127, 18], [322, 686, 119, 18]]
const FRAGILE := [312, 820, 88, 16]
const RANGE := 224.0
const DURATION := 0.72
const ECHO_HOLD := 0.85

var game: Node2D
var bridge: StaticBody2D
var fragile: StaticBody2D
var bridge_time := -1.0
var weak_time := 0.0
var intro := false
var fell := false
var timer := 0.0
var cooldown := 0.0
var origin := Vector2.ZERO
var echoes: Array[Dictionary] = []

func prepare(source: Dictionary) -> Dictionary:
	bridge = null
	fragile = null
	bridge_time = -1.0
	weak_time = 0.0
	intro = int(source.id) == 2 and not game.progress.pulse_unlocked
	fell = false
	timer = 0.0
	cooldown = 0.0
	echoes.clear()
	if not intro:
		return source
	var room := source.duplicate(true)
	room.entry = [129, 630]
	room.h = 980
	room.solid[0] = [450, 643, room.w - 450, 60]
	room.solid.append_array([[0, 643, 176, 76], BRIDGE, BASIN])
	return room

func bind_solid(row: Array, body: StaticBody2D) -> void:
	if intro and row == BRIDGE:
		bridge = body
	elif intro and row == FRAGILE:
		fragile = body

func step(dt: float) -> void:
	timer = maxf(0.0, timer - dt)
	cooldown = maxf(0.0, cooldown - dt)
	if not intro:
		return
	var at: Vector2 = game.runner.position
	if is_instance_valid(bridge) and bridge.is_inside_tree():
		if bridge_time < 0.0 and at.x > 229.0 and at.x < 435.0 and absf(at.y - 643.0) < 35.0:
			bridge_time = 0.32
			game.message = "A madeira está cedendo!"
		if bridge_time >= 0.0:
			bridge_time -= dt
			if bridge_time <= 0.0:
				remove_solid(bridge, BRIDGE)
				fell = true
	if fell and not game.progress.pulse_unlocked and game.runner.is_on_floor() and at.y >= 909.0 and at.x < 450.0:
		game.progress.pulse_unlocked = true
		game.runner.origin = Vector2(at.x, 907)
		for row in SUPPORTS + [FRAGILE]:
			game.room.solid.append(row)
			game.add_solid(row)
		game.message = "Pulso aprendido! Aperte Q. Suba pelos apoios à esquerda."
		game.save()
	if is_instance_valid(fragile) and fragile.is_inside_tree():
		if game.runner.is_on_floor() and absf(at.y - 820.0) < 1.0 and at.x >= 312.0 and at.x <= 400.0:
			weak_time += dt
			if weak_time >= 0.36:
				game.message = "O apoio frágil cedeu. A pedra firme fica à esquerda."
				remove_solid(fragile, FRAGILE)
		else:
			weak_time = 0.0

func remove_solid(body: StaticBody2D, row: Array) -> void:
	game.room.solid.erase(row)
	body.get_parent().remove_child(body)
	body.queue_free()

func send(stable: bool) -> bool:
	if not game.progress.pulse_unlocked or not stable or cooldown > 0.0:
		return false
	origin = game.runner.position - Vector2(0, 12)
	timer = DURATION + ECHO_HOLD
	cooldown = 1.85
	echoes.clear()
	for row: Array in game.room.solid:
		var x := float(row[0]) + float(row[2]) * 0.5 if row[3] < 40 else clampf(origin.x, float(row[0]) + 9.0, float(row[0] + row[2]) - 9.0)
		var mark := Vector2(x, row[1])
		if row[3] >= 40 and row[1] < origin.y and row[1] + row[3] > origin.y:
			mark = Vector2(row[0] if origin.x < x else row[0] + row[2], origin.y)
		if absf(mark.y - game.runner.position.y) > 3.0 or absf(mark.x - origin.x) > 36.0:
			mark_echo(mark, "fragile" if row == FRAGILE or row == BRIDGE else "grip")
	for door: Dictionary in game.room.doors:
		if not door.get("back", false):
			mark_echo(Vector2(door.x, door.y - 20), "passage")
	for animal: Dictionary in game.survival.animals:
		if animal.hp > 0:
			mark_echo(animal.position - Vector2(0, 18), "animal")
	return true

func mark_echo(at: Vector2, kind: String) -> void:
	var distance := origin.distance_to(at)
	if distance <= RANGE:
		echoes.append({"position": at, "kind": kind, "distance": distance})
