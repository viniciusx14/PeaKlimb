extends Node2D

var game: Node2D
var animals: Array[Dictionary] = []
var traps: Array[Vector2] = []
var clock := 17.0
var climate := "limpo"
var forecast := "limpo"
var cold := 0.0
var event := ""
var event_position := Vector2.ZERO
var event_time := 0.0
var next_weather := 18.0
var immunity := 0.0
var health := 3
var cooldown := 0.0
var weapon := 1
var trace := Vector2.ZERO
var trace_time := 0.0
var rng := RandomNumberGenerator.new()

func enter(room: Dictionary) -> void:
	animals.clear()
	traps.clear()
	for entry: Dictionary in room.get("animals", []):
		var animal := entry.duplicate()
		animal.position = Vector2(animal.x, animal.y)
		animal.hp = 3 if animal.kind == "bear" else 1
		animals.append(animal)
	cold = 0.0
	health = 3
	event = ""
	climate = "limpo"
	next_weather = 14.0 + int(room.id) % 9
	forecast = choose_weather(int(room.get("tier", 0)))
	immunity = 0.0
	trace_time = 0.0

func hurt() -> void:
	if immunity > 0.0:
		return
	immunity = 1.1
	health -= 1
	if health == 0:
		game.runner.reset(game.runner.origin)
		health = 3
		cold = 0.0
	else:
		game.runner.velocity.y = -185.0
		game.runner.lock = 0.19

func choose_weather(altitude: int) -> String:
	return ["limpo", "chuva", "neve" if altitude >= 3 else "limpo"][rng.randi_range(0, 2)]

func step(dt: float) -> void:
	var at: Vector2 = game.runner.position
	clock = fposmod(clock + dt * 0.13, 24.0)
	immunity = maxf(0.0, immunity - dt)
	cooldown = maxf(0.0, cooldown - dt)
	trace_time = maxf(0.0, trace_time - dt)
	next_weather -= dt
	var altitude := int(game.room.get("tier", 0))
	if next_weather <= 0.0:
		next_weather = rng.randf_range(20.0, 36.0)
		climate = forecast
		forecast = choose_weather(altitude)
		if altitude > 1 and rng.randf() < altitude * 0.13:
			event = ["tornado", "desabamento", "invasão"][rng.randi_range(0, 2)]
			event_time = 5.0
			event_position = at + Vector2(20, -160)
			game.message = event.capitalize()
			if event == "invasão":
				game.award("Guerra dos Mundos")
				game.save()
	if not event.is_empty():
		event_time -= dt
		if event == "tornado" and not game.runner.is_on_floor():
			game.runner.velocity.x += sin(event_time * 6.0) * 410.0 * dt
		if event == "desabamento":
			event_position.y += dt * 220.0
			if at.distance_to(event_position) < 37.0:
				hurt()
		if event_time <= 0.0:
			event = ""
	cold = clampf(cold + (0.024 if (altitude >= 4 or climate == "neve") and not game.progress.coat else -0.12) * dt, 0.0, 1.0)
	game.runner.resistance = ((1.32 if int(game.room.material) == 3 else 1.0) + cold * 0.6) / (1.0 + (int(game.progress.knife) - 1) * 0.17)
	if cold >= 1.0:
		hurt()
	for animal in animals:
		if animal.hp <= 0:
			continue
		var near: bool = animal.position.distance_to(at) < 145.0
		var speed := 3.1 if animal.kind == "bird" else 1.65
		animal.position.x = animal.x + sin(game.elapsed * speed + float(animal.x)) * animal.span
		if animal.kind == "bird":
			animal.position.y = animal.y + sin(game.elapsed * 2.1) * 24.0
		elif animal.kind == "bear" and near:
			animal.position.x += clampf(at.x - float(animal.x), -54.0, 54.0)
		for i in range(traps.size() - 1, -1, -1):
			if animal.kind == "bear" and traps[i].distance_to(animal.position) < 33.0:
				animal.hp = 0
				traps.remove_at(i)
				game.award("Cuidado onde Pisa")
				game.message = "Urso capturado. Medalha: Cuidado onde Pisa."
				game.save()
		if animal.hp > 0 and animal.position.distance_to(at) < 24.0:
			hurt()
	for number in range(1, 4):
		if Input.is_action_just_pressed("weapon_%d" % number):
			weapon = number
	if Input.is_action_just_pressed("fire") and cooldown == 0.0:
		cooldown = [0.62, 0.26, 0.95][weapon - 1]
		if weapon == 3 and Input.is_action_pressed("down"):
			game.runner.velocity.y = -555.0
			game.runner.lock = 0.22
			trace = at + Vector2(0, 77)
		else:
			var reach: float = [180.0, 340.0, 255.0][weapon - 1]
			trace = at + Vector2(game.runner.face * reach, -15)
			for animal in animals:
				var direction: Vector2 = animal.position - at
				if animal.hp > 0 and direction.x * game.runner.face > 0 and absf(direction.x) < reach and absf(direction.y) < 34:
					animal.hp -= 2 if weapon == 3 else 1
		trace_time = 0.10
	if Input.is_action_just_pressed("trap") and game.runner.is_on_floor() and int(game.progress.traps) > 0:
		traps.append(at)
		game.progress.traps -= 1
		game.save()
	for npc: Dictionary in game.room.get("npc", []):
		if at.distance_to(Vector2(npc.x, npc.y)) >= 65.0:
			continue
		if Input.is_action_just_pressed("interact") and npc.name == "Comerciante":
			game.message = "U faca · C casaco · T armadilha"
		if npc.name == "Comerciante":
			shop()

func shop() -> void:
	var item := ""
	var price := 0
	if Input.is_action_just_pressed("upgrade") and int(game.progress.knife) < 3:
		item = "knife"
		price = 3 + int(game.progress.knife)
	elif Input.is_action_just_pressed("coat") and not game.progress.coat:
		item = "coat"
		price = 6
	elif Input.is_action_just_pressed("buy_trap"):
		item = "traps"
		price = 2
	if item.is_empty():
		return
	if int(game.progress.gold) < price:
		game.message = "São necessárias %d moedas." % price
		return
	game.progress.gold -= price
	game.progress[item] = true if item == "coat" else int(game.progress[item]) + 1
	game.message = "Equipamento atualizado."
	game.save()
