extends RefCounted

const RANGE := 240.0
const DURATION := 4.0
const SUPPLIES := ["gravetos", "fibras", "frutos"]

var game: Node2D
var sources: Array[Dictionary] = []
var traces: Array[Dictionary] = []
var active := 0.0
var sample_time := 0.0
var cooldown := 0.0

func enter(room: Dictionary) -> void:
	sources.clear()
	traces.clear()
	active = 0.0
	cooldown = 0.0
	sample_time = 0.0
	var id := int(room.id)
	if id == 1:
		add_source(id, 0, Vector2(291, 484), "gravetos")
		add_source(id, 1, Vector2(704, 484), "fibras")
		add_source(id, 2, Vector2(1147, 484), "frutos")
	elif not room.get("secret", false):
		for i in range(room.rest.size()):
			var site: Array = room.rest[i]
			add_source(id, i, Vector2(site[0] - 19, site[1] - 6), SUPPLIES[(id + i) % SUPPLIES.size()])

func add_source(id: int, index: int, at: Vector2, kind: String) -> void:
	sources.append({"id": "%d:%d" % [id, index], "position": at, "kind": kind})

func unlock() -> bool:
	if int(game.progress.instinct_level) >= 1:
		return false
	game.progress.instinct_level = 1
	game.message = "Instinto · Observador. V para ler rastros, clima e perigos; E coleta recursos."
	game.save()
	return true

func step(dt: float) -> void:
	if int(game.progress.instinct_level) < 1:
		return
	active = maxf(0.0, active - dt)
	cooldown = maxf(0.0, cooldown - dt)
	sample_time -= dt
	while not traces.is_empty() and float(traces[0].expires) <= game.elapsed:
		traces.pop_front()
	if sample_time > 0.0:
		return
	sample_time = 0.52
	for animal: Dictionary in game.survival.animals:
		if animal.hp <= 0 or animal.kind == "bird":
			continue
		traces.append({"position": Vector2(animal.position), "kind": animal.kind, "expires": game.elapsed + 5.5})

func observe() -> bool:
	if int(game.progress.instinct_level) < 1 or cooldown > 0.0:
		return false
	active = DURATION
	cooldown = DURATION + 0.8
	var weather: String = game.survival.climate
	if game.survival.next_weather <= 8.0 and weather != game.survival.forecast:
		game.message = "Instinto · %s se aproxima." % game.survival.forecast.capitalize()
	else:
		game.message = "Instinto · %s. Pegadas, riscos e recursos aparecem por perto." % weather.capitalize()
	return true

func gather() -> bool:
	if int(game.progress.instinct_level) < 1:
		return false
	for source in sources:
		if game.progress.gathered.has(source.id) or game.runner.position.distance_to(source.position) > 27.0:
			continue
		var kind: String = source.kind
		game.progress.resources[kind] = int(game.progress.resources.get(kind, 0)) + 1
		game.progress.gathered.append(source.id)
		game.message = "Coletado: %s (%d)." % [kind, int(game.progress.resources[kind])]
		game.save()
		return true
	return false
