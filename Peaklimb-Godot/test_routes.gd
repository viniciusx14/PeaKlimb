extends SceneTree

var game: Node2D
const DT := 1.0 / 120.0
var landings := 0

func _initialize() -> void:
	call_deferred("run")

func frame(axis: int = 0, up: bool = false, knives: int = 0, jump: bool = false, down: bool = false, boost: bool = false) -> void:
	await physics_frame
	game.runner.wind_force = game.challenge.wind_at(game.runner.position, game.elapsed)
	game.runner.advance(DT, axis, up, down, knives, jump, boost)
	game.update_route(DT)

func land(target: Vector2, wall: Dictionary = {}, leap: bool = false) -> bool:
	var start: Vector2 = game.runner.position
	var launched := false
	var dropped := false
	for i in range(430):
		var player = game.runner
		if player.is_on_floor() and absf(player.position.y - target.y) < 1.0 and absf(player.position.x - target.x) < 20.0:
			return true
		var approach := not wall.is_empty() and not launched
		var aim: float = float(wall.x) - float(wall.side) * 9.0 if approach else target.x
		var error: float = aim - player.position.x - player.velocity.x * 0.067
		var axis := int(signf(error)) if absf(error) > 3.0 else 0
		var jump := false
		var down := false
		if approach:
			if player.is_on_floor() and absf(player.position.x - aim) < 31.0:
				jump = true
			elif player.planted and player.position.y < target.y + 30.0:
				jump = true
				launched = true
		elif player.is_on_floor():
			var gap := leap
			if (player.position.y > target.y + 1.0 or gap) and not launched:
				var runup := clampf(absf(target.x - start.x) - 73.0, 0, 40)
				if gap:
					runup = 0.0
				if absf(player.position.x - start.x) >= runup:
					jump = true
					launched = true
			elif player.position.y < target.y - 1.0 and not dropped:
				jump = true
				down = true
				dropped = true
		await frame(axis, approach, 3 if approach else 0, jump, down)
	return false

func fail(hint: String) -> void:
	push_error(hint)
	quit(1)

func walk_link(target: int) -> bool:
	var initial := int(game.room.id)
	for link: Dictionary in game.mountain.entries(game.room):
		if int(link.target) != target:
			continue
		var direction := int(link.direction)
		for tick in range(52):
			await frame()
			game.mountain.crossing(0, DT)
		for tick in range(100):
			await frame(direction)
			game.mountain.crossing(direction, DT)
			if int(game.room.id) != initial:
				return int(game.room.id) == target
	return false

func run() -> void:
	game = load("res://main.tscn").instantiate()
	game.testing = true
	root.add_child(game)
	if game.instinct.observe() or game.instinct.gather():
		fail("Instinto disponível antes do prólogo")
		return
	if not await land(Vector2(204, 490)):
		fail("Dona Cida inalcançável no prólogo")
		return
	game.interact()
	if int(game.progress.instinct_level) != 1:
		fail("Dona Cida não ensinou Observador")
		return
	game.survival.forecast = "chuva"
	game.survival.next_weather = 4.0
	game.instinct.step(DT)
	if game.instinct.traces.is_empty() or not game.instinct.observe() or game.instinct.observe() or not "Chuva" in game.message:
		fail("Instinto não leu rastros, previsão ou intervalo de uso")
		return
	game.survival.step(4.1)
	if game.survival.climate != "chuva":
		fail("A previsão não corresponde ao clima seguinte")
		return
	if not await land(Vector2(291, 490)):
		fail("Recurso inicial inalcançável")
		return
	game.interact()
	game.interact()
	if int(game.progress.resources.get("gravetos", 0)) != 1:
		fail("Recurso inicial não foi coletado ou pôde ser duplicado")
		return
	game.open_room(1)
	if game.progress.gathered.size() != 1 or int(game.progress.instinct_level) != 1:
		fail("Progresso do Observador se perdeu ao trocar de sala")
		return
	print("Observador: prólogo, rastros, previsão real e coleta sem duplicação verificados.")
	game.open_room(2)
	if game.pulse.send(true) or game.progress.pulse_unlocked:
		fail("Pulso disponível antes da queda")
		return
	for i in range(300):
		var axis := 1 if game.runner.position.x < 256.0 and not game.pulse.fell else 0
		await frame(axis)
		if game.progress.pulse_unlocked:
			break
	if not game.progress.pulse_unlocked or not game.pulse.fell or game.runner.position.y < 909.0:
		fail("A travessia da ponte não levou ao desbloqueio no subsolo")
		return
	if game.pulse.send(false) or not game.pulse.send(true) or game.pulse.send(true):
		fail("O Pulso não respeitou contato firme e intervalo")
		return
	if not game.pulse.echoes.any(func(echo: Dictionary) -> bool: return echo.kind == "fragile"):
		fail("O Pulso não mostrou o apoio frágil")
		return
	game.art.queue_redraw()
	if not await land(Vector2(353, 820)):
		fail("O desvio pelo apoio frágil é inalcançável")
		return
	for tick in range(110):
		await frame()
	if game.room.solid.has(game.pulse.FRAGILE) or game.runner.position.y < 909.0:
		fail("O apoio frágil não cedeu e devolveu Cooper à bacia")
		return
	for target in [Vector2(144, 851), Vector2(221, 796), Vector2(305, 741), Vector2(381, 686), Vector2(490, 643)]:
		if not await land(target):
			fail("Saída do subsolo bloqueada em %s (jogador %s)" % [target, game.runner.position])
			return
	for node: Dictionary in game.room.route.slice(1):
		if not await land(Vector2(node.x, node.y), node.get("wall", {})):
			fail("A saída do subsolo não reconectou à rota da fase 2")
			return
	if not game.report:
		fail("A fase 2 deixou de registrar conclusão após o Pulso")
		return
	game.open_room(2)
	if game.pulse.intro or not game.progress.pulse_unlocked:
		fail("A segunda entrada não preservou o Pulso")
		return
	print("Ponte da fase 2: queda, desbloqueio, eco frágil, saída e reentrada verificados.")
	game.open_room(12)
	for i in range(20):
		await frame()
	var first: Dictionary = game.room.route[1]
	if not await land(Vector2(first.x, first.y)):
		fail("Regressão da fase 12: primeiro apoio %s" % str(game.runner.position))
		return
	print("Fase 12: primeiro apoio alcançado desde a entrada.")
	for level: Dictionary in game.data.rooms:
		game.open_room(int(level.id))
		for i in range(20):
			await frame()
		for point: Dictionary in level.route.slice(1):
			if not await land(Vector2(point.x, point.y), point.get("wall", {})):
				fail("Fase %d apoio %s · posição %s" % [int(level.id), point, game.runner.position])
				return
			landings += 1
			for branch: Dictionary in level.branches:
				if branch.from != point:
					continue
				if not await land(Vector2(branch.x, branch.y)):
					fail("Relíquia da fase %s inalcançável" % level.id)
					return
				landings += 1
				if not await land(Vector2(point.x, point.y), {}, true):
					fail("Retorno do desvio da fase %s inalcançável" % level.id)
					return
		if not game.report:
			fail("Saída da fase %s não registra conclusão" % level.id)
			return
		if level.get("secret", false) and not game.progress.badges[str(int(level.id))].get("relic", false):
			fail("O broche extra da fase %s não foi registrado" % level.id)
			return
	var doors := 0
	game.open_room(1)
	for id in [2, 3]:
		game.progress.keys.erase(id)
		var door: Dictionary = game.room.doors[id - 2]
		var key_x := 458 if id == 2 else 1184
		if not await land(Vector2(key_x, 490)):
			fail("Não foi possível atravessar o vilarejo até a chave %d" % id)
			return
		if not await land(Vector2(door.x, door.y)):
			fail("Não foi possível caminhar até a porta %d" % id)
			return
		game.interact()
		if int(game.room.id) != id:
			fail("A passagem %d não abriu após caminhar pela chave" % id)
			return
		for node: Dictionary in game.room.route.slice(1):
			if not await land(Vector2(node.x, node.y), node.get("wall", {})):
				fail("Não foi possível concluir a primeira secreta %d" % id)
				return
		game.leave_report()
		if int(game.room.id) != 1 or game.report:
			fail("A secreta %d não devolveu Cooper à rota principal" % id)
			return
	if not await land(Vector2(1396, 490)) or not game.report:
		fail("O portão principal não concluiu o Vale depois das duas secretas")
		return
	game.leave_report()
	if int(game.room.id) != 4:
		fail("A sequência Vale → segredos → fase 4 foi interrompida")
		return
	print("Vale → secretas 2 e 3 → Vale → fase 4 verificado.")
	for index in range(1, game.data.main.size() - 1):
		game.open_room(game.data.main[index])
		game.finish()
		game.leave_report()
		if int(game.room.id) != game.data.main[index + 1] or int(game.progress.unlocked) < int(game.room.id):
			fail("Sequência principal interrompida após a fase %d" % game.data.main[index])
			return
	var walked := 0
	for index in range(game.data.main.size() - 1):
		var previous: int = game.data.main[index]
		var following: int = game.data.main[index + 1]
		game.open_room(previous)
		var exit := Vector2(float(game.room.exit[0]), float(game.room.exit[1]))
		var height_before: int = game.mountain.altitude(game.room, exit.y)
		var upper: Dictionary = game.data.rooms[following - 1]
		var lower: Dictionary = game.data.rooms[previous - 1]
		var up_link: Dictionary = game.mountain.entries(lower).back()
		var down_link: Dictionary = game.mountain.entries(upper).front()
		var low_side := int(up_link.direction)
		var low_edge := Vector2(float(lower.w) if low_side > 0 else 0.0, float(up_link.at.y))
		var high_edge := Vector2(0.0 if low_side > 0 else float(upper.w), float(down_link.at.y))
		var low_world: Vector2 = game.mountain.world_origin(previous) + low_edge
		var high_world: Vector2 = game.mountain.world_origin(following) + high_edge
		if low_world != high_world or int(up_link.seam) != int(down_link.seam):
			fail("Costura geográfica desalinhada entre %d e %d" % [previous, following])
			return
		if height_before != game.mountain.altitude(upper, float(upper.route[0].y)):
			fail("Desnível fictício na conexão %d → %d" % [previous, following])
			return
		game.runner.reset(exit - Vector2(0, 2))
		if not await walk_link(following) or not await walk_link(previous):
			fail("Passagem a pé interrompida entre %d e %d, sala %d, posição %s" % [previous, following, int(game.room.id), game.runner.position])
			return
		walked += 1
	print("%d conexões principais atravessadas a pé nos dois sentidos." % walked)
	game.open_room(4)
	var ledge: Dictionary = game.challenge.ledges[0]
	var box: Array = ledge.box
	game.runner.reset(Vector2(float(box[0]) + float(box[2]) * 0.5, float(box[1]) - 4.0))
	for tick in range(92):
		await frame()
	if is_instance_valid(ledge.body) or game.room.solid.has(box):
		fail("A cornija frágil não cedeu com o peso")
		return
	game.runner.reset(game.runner.origin)
	for tick in range(285):
		await frame()
	if not is_instance_valid(ledge.body) or not game.room.solid.has(box):
		fail("A cornija frágil não voltou após a queda")
		return
	game.open_room(21)
	var zone: Array = game.challenge.gusts[0]
	var inside := Vector2(float(zone[0]) + float(zone[2]) * 0.5, float(zone[1]) + 25.0)
	if game.challenge.wind_at(inside, 0.3) != 0.0 or absf(game.challenge.wind_at(inside, 1.5)) < 400.0:
		fail("A rajada não alternou aviso e pressão de vento")
		return
	game.runner.reset(inside)
	game.elapsed = 1.5
	for tick in range(6):
		await frame()
	if game.runner.velocity.x * float(zone[4]) <= 0.0:
		fail("A rajada não empurrou o salto")
		return
	print("Cornija: queda e recuperação. Vento: pausa, rajada e efeito no ar.")
	for level: Dictionary in game.data.rooms:
		for door: Dictionary in level.doors:
			if door.get("back", false):
				continue
			game.open_room(int(level.id))
			var id := int(door.to)
			game.progress.keys.erase(id)
			game.runner.reset(Vector2(door.x, door.y))
			game.interact()
			if int(game.room.id) != int(level.id):
				fail("Porta %d abriu sem chave" % id)
				return
			for item: Dictionary in level.items:
				if item.kind == "key" and int(item.value) == id:
					game.runner.reset(Vector2(item.x, item.y + 19))
					game.collect()
			game.runner.reset(Vector2(door.x, door.y))
			game.interact()
			if int(game.room.id) != id or not game.progress.secrets.has(id):
				fail("Porta %d não abriu após a coleta" % id)
				return
			var back: Dictionary = game.room.doors[0]
			game.runner.reset(Vector2(back.x, back.y))
			game.interact()
			if int(game.room.id) != int(level.id) or game.runner.position.distance_to(Vector2(door.x, door.y)) > 1.0 or game.visited.is_empty():
				fail("O retorno da fase %d perdeu o percurso anterior" % id)
				return
			doors += 1
	game.open_room(12)
	var wall: Dictionary = game.room.route[3].wall
	var contact := Vector2(float(wall.x) - int(wall.side) * 10.5, float(game.room.route[3].y) + 60.0)
	await physics_frame
	game.runner.reset(contact)
	await frame(0, false, 1, false, false, true)
	if game.runner.tension > 0.0:
		fail("Uma faca não deveria tensionar o salto")
		return
	game.runner.reset(contact)
	for i in range(55):
		await frame(0, false, 3, false, false, true)
	if game.runner.tension < 0.9:
		fail("Duas facas não armaram a alavanca")
		return
	if game.runner.knife_anchors.size() != 2 or game.runner.knife_anchors[0].distance_to(game.runner.knife_anchors[1]) < 12.0:
		fail("As duas facas precisam cravar em pontos distintos")
		return
	await frame(0, false, 3)
	if game.runner.velocity.y >= -480 or game.runner.velocity.x * int(wall.side) >= 0:
		fail("A alavanca não lançou Cooper em arco para longe da parede")
		return
	game.runner.reset(contact)
	await frame(0, false, 2)
	if game.runner.knife_anchors.size() != 1 or not game.runner.knife_anchors.has(1):
		fail("K deveria cravar apenas a faca direita")
		return
	game.show_story("mountain")
	if game.story.is_empty() or not game.progress.finals.has("mountain"):
		fail("O final principal não foi registrado")
		return
	if not game.alien_ready():
		fail("Todos os broches extras deveriam liberar Last Stand")
		return
	for id in [17, 19, 23]:
		game.open_room(id)
		game.leave_report()
		if not game.progress.finals.has(game.data.endings[str(id)]):
			fail("Fase %d não abriu seu final" % id)
			return
	game.progress.totems = []
	for id in [4, 6, 9, 12, 16, 20]:
		game.open_room(id)
		for item: Dictionary in game.room.items:
			if item.kind == "totem":
				game.runner.reset(Vector2(item.x, item.y + 19))
				game.collect()
	if game.progress.totems.size() != 6:
		fail("Os seis totens precisam abrir o esconderijo")
		return
	for which in ["aliens", "curse"]:
		await physics_frame
		game.start_encounter(which)
		if which == "curse":
			game.runner.reset(Vector2(1000, 490))
			game.fight(DT, false)
			if game.chase:
				fail("A fuga do esconderijo não abriu o combate")
				return
		for hit in range(game.enemy_hp):
			game.runner.reset(game.enemy - Vector2(40, 0))
			game.enemy_stun = 0.0
			game.fight(DT, true)
		if not game.progress.finals.has(which):
			fail("Combate sem desfecho: %s" % which)
			return
	# Allow real Tweens without running player input or writing the fixture to disk.
	game.set_physics_process(false)
	game.testing = false
	await game.cross(game.open_room.bind(12))
	if int(game.room.id) != 12 or game.crossing or game.curtain.modulate.a != 0.0 or game.curtain.size.x < 480:
		fail("A transição não liberou a sala após o fade")
		return
	print("%d pousos físicos nas 27 fases." % landings)
	print("%d passagens com retorno, 10 broches extras, alavanca, transição e 6 finais verificados." % doors)
	quit()
