extends Node2D

const Cooper := preload("res://cooper.gd")
const Landscape := preload("res://landscape.gd")
const Stories := preload("res://stories.gd")
const Survival := preload("res://survival.gd")
const MountainPulse := preload("res://mountain_pulse.gd")
const Instinct := preload("res://instinct.gd")
const MountainMap := preload("res://mountain_map.gd")
const TrailChallenge := preload("res://trail_challenge.gd")
const SAVE := "user://expedicao.json"
var data: Dictionary
var room: Dictionary
var runner: Cooper
var terrain: Node2D
var art: Landscape
var camera: Camera2D
var hud: Label
var help: Label
var progress := {"unlocked": 1, "keys": [], "secrets": [], "badges": {}, "gold": 0, "totems": [], "finals": [], "medals": [],
	"knife": 1, "coat": false, "traps": 1, "pulse_unlocked": false,
	"instinct_level": 0, "resources": {}, "gathered": [], "surveyed": []}
var visited: Array[int] = []
var parent_route: Dictionary = {}
var elapsed := 0.0
var message := ""
var map := false
var cursor := 0
var report := false
var testing := false
var curtain: ColorRect
var crossing := false
var story: Array = []
var story_page := 0
var story_key := ""
var story_time := 0.0
var encounter := ""
var enemy := Vector2.ZERO
var enemy_hp := 0
var enemy_stun := 0.0
var encounter_clock := 0.0
var chase := false
var survival: Survival
var pulse: MountainPulse
var instinct: Instinct
var mountain: MountainMap
var challenge: TrailChallenge
var atlas_options: Array = []
var elevation_band := 0

static func point(pair: Array) -> Vector2:
	return Vector2(float(pair[0]), float(pair[1]))

func _ready() -> void:
	data = JSON.parse_string(FileAccess.get_file_as_string("res://routes.json"))
	# JSON decodes numeric IDs as floats. Array.find uses the Variant type as well as the value.
	data.main = data.main.map(func(id: Variant) -> int: return int(id))
	data.secrets = data.secrets.map(func(id: Variant) -> int: return int(id))
	if not testing and FileAccess.file_exists(SAVE):
		var saved: Variant = JSON.parse_string(FileAccess.get_file_as_string(SAVE))
		if saved is Dictionary:
			progress.merge(saved, true)
			if progress.badges.get("1", {}).get("finish", false):
				progress.instinct_level = maxi(1, int(progress.instinct_level))
			for field in ["keys", "secrets", "totems", "surveyed"]:
				progress[field] = progress[field].map(func(id: Variant) -> int: return int(id))
	var bindings := {"left": [KEY_A, KEY_LEFT], "right": [KEY_D, KEY_RIGHT], "up": [KEY_W, KEY_UP],
		"down": [KEY_S, KEY_DOWN], "knife_left": [KEY_J], "knife_right": [KEY_K], "jump": [KEY_SPACE],
		"boost": [KEY_SHIFT], "interact": [KEY_E], "map": [KEY_M], "confirm": [KEY_ENTER], "retry": [KEY_R],
		"weapon_1": [KEY_1], "weapon_2": [KEY_2], "weapon_3": [KEY_3], "fire": [KEY_F], "trap": [KEY_G],
		"upgrade": [KEY_U], "coat": [KEY_C], "buy_trap": [KEY_T], "pulse": [KEY_Q], "instinct": [KEY_V],
		"fullscreen": [KEY_F11]}
	for action: String in bindings:
		if not InputMap.has_action(action):
			InputMap.add_action(action)
			for key: Key in bindings[action]:
				var event := InputEventKey.new()
				event.physical_keycode = key
				InputMap.action_add_event(action, event)
	art = Landscape.new()
	art.game = self
	add_child(art)
	runner = Cooper.new()
	add_child(runner)
	survival = Survival.new()
	survival.game = self
	add_child(survival)
	pulse = MountainPulse.new()
	pulse.game = self
	instinct = Instinct.new()
	instinct.game = self
	mountain = MountainMap.new()
	mountain.game = self
	challenge = TrailChallenge.new()
	challenge.game = self
	camera = Camera2D.new()
	camera.zoom = Vector2(0.5, 0.5)
	add_child(camera)
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(10, 7)
	hud.add_theme_font_size_override("font_size", 10)
	hud.add_theme_color_override("font_shadow_color", Color("101827"))
	hud.add_theme_constant_override("shadow_offset_y", 1)
	layer.add_child(hud)
	help = Label.new()
	help.position = Vector2(10, 242)
	help.add_theme_font_size_override("font_size", 9)
	layer.add_child(help)
	var overlay := CanvasLayer.new()
	overlay.layer = 10
	add_child(overlay)
	curtain = ColorRect.new()
	curtain.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	curtain.color = Color("0c111b")
	curtain.modulate.a = 0.0
	curtain.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.add_child(curtain)
	open_room(1)

func cross(action: Callable) -> void:
	if testing:
		action.call()
		return
	if crossing:
		return
	crossing = true
	var fade := create_tween()
	fade.tween_property(curtain, "modulate:a", 1.0, 0.18).set_trans(Tween.TRANS_SINE)
	await fade.finished
	action.call()
	art.queue_redraw()
	await get_tree().process_frame
	fade = create_tween()
	fade.tween_property(curtain, "modulate:a", 0.0, 0.29).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	await fade.finished
	crossing = false

func cross_trail(action: Callable, side: int) -> void:
	if testing or DisplayServer.get_name() == "headless":
		cross(action)
		return
	if crossing:
		return
	crossing = true
	set_seam_pose(side, side)
	art.queue_redraw()
	await RenderingServer.frame_post_draw
	var viewport := get_viewport()
	var before := ImageTexture.create_from_image(viewport.get_texture().get_image())
	action.call()
	set_seam_pose(-side, side)
	hud.text = room.name
	art.queue_redraw()
	await get_tree().process_frame
	await RenderingServer.frame_post_draw
	var after := ImageTexture.create_from_image(viewport.get_texture().get_image())
	art.seam_pose = false
	art.queue_redraw()
	var slides: Array[TextureRect] = []
	var dimensions := viewport.get_visible_rect().size
	for texture in [before, after]:
		var sheet := TextureRect.new()
		sheet.texture = texture
		sheet.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		sheet.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		sheet.size = dimensions
		sheet.mouse_filter = Control.MOUSE_FILTER_IGNORE
		curtain.get_parent().add_child(sheet)
		sheet.position.x = 0.0 if slides.is_empty() else dimensions.x * side
		slides.append(sheet)
	var scroll := create_tween().set_parallel(true).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	scroll.tween_property(slides[0], "position:x", -dimensions.x * side, 0.38)
	scroll.tween_property(slides[1], "position:x", 0.0, 0.38)
	await scroll.finished
	for sheet in slides:
		sheet.queue_free()
	crossing = false

func set_seam_pose(border: int, facing: int) -> void:
	art.seam_pose = false
	var closest := INF
	for link: Dictionary in mountain.entries(room):
		if int(link.direction) != border:
			continue
		var mouth: Vector2 = link.at
		var gap := runner.position.distance_squared_to(mouth)
		if gap >= closest:
			continue
		closest = gap
		art.seam_pose = true
		art.seam_face = facing
		art.seam_position = Vector2(float(room.w) if border > 0 else 0.0, mouth.y)

func open_room(id: int) -> void:
	if is_instance_valid(terrain):
		remove_child(terrain)
		terrain.queue_free()
	terrain = Node2D.new()
	add_child(terrain)
	room = pulse.prepare(data.rooms[id - 1]).duplicate(true)
	challenge.enter(room)
	if not progress.surveyed.has(id):
		progress.surveyed.append(id)
		save()
	instinct.enter(room)
	var main_index: int = data.main.find(id)
	if main_index < 0:
		for source: Dictionary in data.rooms:
			if source.doors.any(func(door: Dictionary) -> bool: return int(door.get("to", 0)) == id):
				main_index = data.main.find(int(source.id))
				break
	elevation_band = maxi(0, main_index)
	survival.enter(room)
	for row: Array in room.solid:
		add_solid(row)
	visited = []
	elapsed = 0.0
	report = false
	map = false
	message = ""
	runner.origin = point(room.entry)
	runner.resistance = 1.3 if int(room.material) == 3 else 1.0
	runner.wind_force = 0.0
	runner.reset(runner.origin)
	update_camera(1.0)
	if id == 1:
		message = "Fale com Dona Cida (E) e atravesse o portão dourado." if int(progress.instinct_level) == 0 else "Atravesse o portão à direita. As passagens verdes são opcionais."
	elif pulse.intro:
		message = "Gruta do Lampião · A ponte estala sob os seus pés."

func add_solid(row: Array) -> void:
	var size := Vector2(float(row[2]), float(row[3]))
	var body := StaticBody2D.new()
	body.collision_layer = 2 if size.y < 40 else 1
	body.position = point(row) + size / 2.0
	var shape := RectangleShape2D.new()
	shape.size = size
	var box := CollisionShape2D.new()
	box.shape = shape
	box.one_way_collision = body.collision_layer == 2
	body.add_child(box)
	terrain.add_child(body)
	pulse.bind_solid(row, body)
	challenge.bind(row, body)

func save() -> void:
	if testing:
		return
	var file := FileAccess.open(SAVE, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(progress))

func collect() -> void:
	for i in range(room.items.size()):
		var item: Dictionary = room.items[i]
		if visited.has(i) or runner.position.distance_to(Vector2(item.x, item.y + 19)) > 26.0:
			continue
		visited.append(i)
		match item.kind:
			"coin": progress.gold += 1
			"key":
				if not progress.keys.has(int(item.value)):
					progress.keys.append(int(item.value))
				message = "Chave %s encontrada. Procure a porta com esse número." % int(item.value)
			"relic": message = "Relíquia encontrada. Chegue à bandeira para ganhar o broche."
			"totem":
				var number := int(item.value)
				if number > progress.totems.size() + 1:
					visited.erase(i)
					message = "Os totens precisam ser encontrados em ordem."
					continue
				if not progress.totems.has(number):
					progress.totems.append(number)
					message = "Totem %s" % Stories.TOTEMS[number - 1]
					if number == 5:
						show_story("visions")
					if number == 6:
						message += " · O esconderijo apareceu no atlas."
		save()

func interact() -> void:
	if int(room.id) == 1 and encounter.is_empty():
		for npc: Dictionary in room.npc:
			if npc.name == "Dona Cida" and runner.position.distance_to(Vector2(npc.x, npc.y)) < 58.0:
				if not instinct.unlock():
					message = "Dona Cida: V mostra sinais próximos. E recolhe gravetos, fibras e frutos."
				return
	if encounter.is_empty() and instinct.gather():
		return
	for door: Dictionary in room.doors:
		if runner.position.distance_to(Vector2(door.x, door.y)) > 32.0:
			continue
		if door.get("back", false):
			cross(return_to_route)
			return
		var id := int(door.to)
		if not progress.keys.has(id):
			message = "Passagem trancada. Encontre a chave %s." % id
			return
		parent_route = {"id": int(room.id), "position": runner.position, "visited": visited,
			"elapsed": elapsed, "checkpoint": runner.origin, "animals": survival.animals.duplicate(true),
			"traps": survival.traps.duplicate(), "health": survival.health, "cold": survival.cold}
		if not progress.secrets.has(id):
			progress.secrets.append(id)
			save()
		cross(open_room.bind(id))
		return

func return_to_route() -> void:
	if parent_route.is_empty():
		if room.get("secret", false):
			var secret_id := int(room.id)
			for level: Dictionary in data.rooms:
				for door: Dictionary in level.doors:
					if int(door.get("to", 0)) == secret_id:
						open_room(int(level.id))
						runner.reset(Vector2(door.x, door.y - 1))
						update_camera(1.0)
						message = "De volta à rota principal. Procure o portão dourado."
						return
		report = false
		map = true
		return
	var previous := parent_route
	parent_route = {}
	open_room(previous.id)
	runner.reset(previous.position)
	runner.origin = previous.checkpoint
	visited = previous.visited
	elapsed = previous.elapsed
	survival.animals.assign(previous.animals)
	survival.traps.assign(previous.traps)
	survival.health = previous.health
	survival.cold = previous.cold
	message = "De volta à rota principal. Siga até o portão dourado."

func finish() -> void:
	var id := str(int(room.id))
	var badge: Dictionary = progress.badges.get(id, {})
	badge.finish = true
	badge.fast = badge.get("fast", false) or elapsed < 35.0 + int(room.get("tier", 0)) * 3.0
	var all_coins := true
	for i in range(room.items.size()):
		if room.items[i].kind == "coin" and not visited.has(i):
			all_coins = false
		if room.items[i].kind == "relic" and visited.has(i):
			badge.relic = true
	badge.coins = badge.get("coins", false) or all_coins
	progress.badges[id] = badge
	if int(room.id) == 1:
		award("Primeira fogueira")
		instinct.unlock()
	var index: int = data.main.find(int(room.id))
	if index >= 0 and index + 1 < data.main.size():
		progress.unlocked = maxi(int(progress.unlocked), int(data.main[index + 1]))
	report = true
	message = "Broches   %s  %s  %s%s\n%s" % ["●", "●" if badge.fast else "○",
		"●" if badge.coins else "○", ("  ●" if badge.get("relic", false) else "  ○") if room.get("secret", false) else "",
		"Enter ou E · voltar à rota principal" if room.get("secret", false) else "Enter ou E · avançar para a próxima sala"]
	save()

func stages() -> Array:
	return data.rooms.filter(func(level: Dictionary) -> bool:
		return progress.secrets.has(int(level.id)) if level.get("secret", false) else int(level.id) <= int(progress.unlocked))

func award(title: String) -> void:
	if not progress.medals.has(title):
		progress.medals.append(title)

func show_story(key: String) -> void:
	story = Stories.PAGES[key]
	story_page = 0
	story_key = key
	story_time = 0.0
	if key != "visions" and not progress.finals.has(key):
		progress.finals.append(key)
		save()

func leave_report() -> void:
	var ending: String = data.endings.get(str(int(room.id)), "")
	var badge: Dictionary = progress.badges.get(str(int(room.id)), {})
	if not ending.is_empty() and badge.get("relic", false) and not progress.finals.has(ending):
		cross(show_story.bind(ending))
	elif room.get("secret", false):
		cross(return_to_route)
	else:
		var index: int = data.main.find(int(room.id)) + 1
		if index < data.main.size():
			cross(open_room.bind(int(data.main[index])))
		elif not progress.finals.has("mountain"):
			cross(show_story.bind("mountain"))
		else:
			report = false
			map = true

func alien_ready() -> bool:
	for id in data.secrets:
		if not progress.badges.get(str(int(id)), {}).get("relic", false):
			return false
	return true

func start_encounter(key: String) -> void:
	parent_route = {}
	open_room(1)
	room = room.duplicate(true)
	room.name = "Milharal dos Sinais" if key == "aliens" else "Esconderijo do Pé Grande"
	room.solid = [[0, 490, 1450, 110]]
	for old in terrain.get_children():
		terrain.remove_child(old)
		old.queue_free()
	var floor_shape := RectangleShape2D.new()
	floor_shape.size = Vector2(1450, 110)
	var body := StaticBody2D.new()
	body.position = Vector2(725, 545)
	var box := CollisionShape2D.new()
	box.shape = floor_shape
	body.add_child(box)
	terrain.add_child(body)
	for property in ["danger", "doors", "items", "rest"]:
		room[property] = []
	room.exit = [1320, 490]
	encounter = key
	enemy = Vector2(1020 if key == "aliens" else 465, 490)
	enemy_hp = 4 if key == "aliens" else 5
	enemy_stun = 0.0
	encounter_clock = 0.0
	chase = key == "curse"
	message = "Roubaram suas armas. Use J ou K de perto." if not chase else "Fuja para a crista. Use J ou K quando a criatura encurralar você."
	if key == "aliens":
		award("Guerra dos Mundos")

func fight(dt: float, attacking: bool) -> void:
	encounter_clock += dt
	enemy_stun = maxf(0.0, enemy_stun - dt)
	if chase and runner.position.x >= 990.0:
		chase = false
		enemy.x = 1260.0
		message = "A saída está fechada. Atordoe a criatura com as facas."
	if enemy_stun == 0.0:
		enemy.x = move_toward(enemy.x, runner.position.x, (118.0 if not chase else 157.0) * dt)
		if not chase and runner.position.distance_to(enemy) < 65.0 and attacking:
			enemy_hp -= 1
			enemy_stun = 0.36
			enemy.x += (1.0 if enemy.x >= runner.position.x else -1.0) * 65.0
		elif runner.position.distance_to(enemy) < 22.0:
			runner.velocity = Vector2(-220 if runner.position.x < enemy.x else 220, -240)
			runner.lock = 0.28
			enemy_stun = 0.5
	if enemy_hp <= 0 or (encounter == "aliens" and encounter_clock >= 35.0):
		var ending := encounter
		encounter = ""
		cross(show_story.bind(ending))

func update_camera(weight: float) -> void:
	var aim := Vector2(runner.position.x, runner.position.y - 59)
	if mount_edge_visible():
		var exits := mountain.entries(room)
		if not exits.is_empty():
			var seam: Dictionary = exits.back()
			var distance := absf(runner.position.y - float(seam.at.y))
			if int(seam.target) > int(room.id) and distance < 220.0:
				var look_ahead := (1.0 - smoothstep(75.0, 220.0, distance)) * 96.0
				aim.x += int(seam.direction) * look_ahead
	aim.x = clampf(aim.x, 480.0, maxf(480.0, float(room.w) - 480.0))
	aim.y = clampf(aim.y, 270.0, maxf(270.0, float(room.h) - 270.0))
	if encounter.is_empty():
		for link: Dictionary in mountain.entries(room):
			var mouth: Vector2 = link.at
			var distance := runner.position.distance_to(mouth)
			if distance < 165.0:
				var fit := 1.0 - smoothstep(42.0, 165.0, distance)
				var edge_center := 480.0 if int(link.direction) < 0 else maxf(480.0, float(room.w) - 480.0)
				aim = aim.lerp(Vector2(edge_center, mouth.y - 68.0), fit)
				break
	camera.position = camera.position.lerp(aim, weight)

func mount_edge_visible() -> bool:
	return encounter.is_empty() and room.has("edge_theme")

func _physics_process(dt: float) -> void:
	if Input.is_action_just_pressed("fullscreen"):
		get_window().mode = Window.MODE_WINDOWED if get_window().mode == Window.MODE_FULLSCREEN else Window.MODE_FULLSCREEN
	if testing or crossing:
		return
	if not story.is_empty():
		story_time += dt
		hud.text = "%s\n\n%s" % [story[0], story[story_page + 1]]
		help.text = "Enter  ·  continuar"
		art.queue_redraw()
		if Input.is_action_just_pressed("confirm"):
			story_page += 1
			story_time = 0.0
			if story_page + 1 >= story.size():
				var visions := story == Stories.PAGES.visions
				story = []
				if not visions:
					cross(return_to_route)
		return
	if encounter.is_empty() and Input.is_action_just_pressed("map"):
		if progress.totems.size() >= 4 and progress.totems.size() < 6 and not map and not report:
			message = "A trilha de volta sumiu. Encontre os totens restantes."
		else:
			map = not map
			cursor = 0
	if map:
		var options := stages().filter(func(level: Dictionary) -> bool: return progress.surveyed.has(int(level.id)))
		if alien_ready():
			options.append({"id": 28, "name": "Last Stand"})
		if progress.totems.size() == 6:
			options.append({"id": 29, "name": "Esconderijo do Pé Grande"})
		cursor = clampi(cursor + int(Input.is_action_just_pressed("down")) - int(Input.is_action_just_pressed("up")), 0, options.size() - 1)
		atlas_options = options
		hud.text = "ATLAS DA MONTANHA  ·  %s" % options[cursor].name
		help.position.y = 23
		help.text = "↑/↓ selecionar · M fechar" + (" · Enter inicia o encontro" if int(options[cursor].id) >= 28 else " · Acesse as trilhas a pé")
		art.queue_redraw()
		if Input.is_action_just_pressed("confirm"):
			var selection := int(options[cursor].id)
			if selection >= 28:
				parent_route = {}
				cross(start_encounter.bind("aliens" if selection == 28 else "curse"))
		return
	help.position.y = 242
	if report:
		if Input.is_action_just_pressed("confirm") or Input.is_action_just_pressed("interact"):
			leave_report()
	else:
		if Input.is_action_just_pressed("retry"):
			runner.reset(runner.origin)
		if Input.is_action_just_pressed("interact"):
			interact()
			if crossing:
				return
		var knives := int(Input.is_action_pressed("knife_left")) | (int(Input.is_action_pressed("knife_right")) << 1)
		var direction := int(Input.get_axis("left", "right"))
		runner.wind_force = challenge.wind_at(runner.position, elapsed) if encounter.is_empty() else 0.0
		runner.advance(dt, direction, Input.is_action_pressed("up"), Input.is_action_pressed("down"), knives,
			Input.is_action_just_pressed("jump"), Input.is_action_pressed("boost"))
		if encounter.is_empty():
			mountain.crossing(direction, dt)
			if crossing:
				return
			update_route(dt)
			if Input.is_action_just_pressed("pulse"):
				pulse.send(runner.is_on_floor() or runner.knife_anchors.size() == 2)
			if not story.size() and not report:
				survival.step(dt)
				instinct.step(dt)
				if Input.is_action_just_pressed("instinct"):
					instinct.observe()
		else:
			fight(dt, Input.is_action_just_pressed("knife_left") or Input.is_action_just_pressed("knife_right"))
	update_camera(minf(1.0, dt * 7.0))
	var altitude := mountain.altitude(room, runner.position.y)
	hud.text = "%02d  %s  ·  %d m    Ouro %d   Vida %d\nFôlego %d%%   Tensão %d%%   %02dh · %s\n%s" % [int(room.id), room.name, altitude, int(progress.gold),
		survival.health, int(runner.grip * 100), int(runner.tension * 100), int(survival.clock), survival.climate, message]
	help.text = "A/D mover · Espaço pular · J/K facas · W/S sobe/desce · Shift tensiona · E porta · M atlas"
	if int(progress.instinct_level) >= 1:
		help.text += "\nV Instinto" + ("  ·  Q Pulso" if progress.pulse_unlocked else "")
	elif progress.pulse_unlocked:
		help.text += "\nQ Pulso"
	art.queue_redraw()

func update_route(dt: float) -> void:
	elapsed += dt
	pulse.step(dt)
	challenge.step(dt)
	collect()
	for camp: Array in room.rest:
		if runner.is_on_floor() and runner.position.distance_to(point(camp)) < 22.0:
			runner.origin = point(camp) - Vector2(0, 1)
			survival.cold = 0.0
			survival.health = 3
	if runner.position.y > float(room.h) + 65.0:
		runner.reset(runner.origin)
	if (testing or room.get("secret", false) or int(room.id) == data.main.back()) and runner.is_on_floor() and runner.position.distance_to(point(room.exit)) < 42.0:
		finish()
