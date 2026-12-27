extends Node2D

var game: Node2D
var cooper_textures: Dictionary[String, Texture2D] = {}
var seam_pose := false
var seam_position := Vector2.ZERO
var seam_face := 1
const TrailArt := preload("res://trail_art.gd")
const SECRET_COLORS := {2:"476660", 3:"5e5269", 5:"4d674c", 7:"573f45", 11:"52596e", 13:"4d476d",
	17:"985143", 19:"387179", 23:"69557e", 27:"507e83"}

func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for pose in ["cooper", "cooper_corrida", "cooper_escalada", "cooper_ar"]:
		var path := "res://assets/%s.png" % pose
		if ResourceLoader.exists(path):
			cooper_textures[pose] = load(path)

func _draw() -> void:
	if game.room.is_empty():
		return
	var room: Dictionary = game.room
	var view: Vector2 = game.camera.position - Vector2(480, 270)
	var world_view: Vector2 = view + game.mountain.world_origin(int(room.id))
	var ice: bool = int(room.paint) == 2
	var secret: bool = room.get("secret", false)
	var sky := Color("22243e") if secret else Color("20374c")
	var light := Color("d6b4a3") if secret else Color("efd19a")
	var rock := Color("283d51") if ice else Color("202e40")
	var edge := Color("93bdce") if ice else Color("71978d")
	var dusk := Color("555471") if secret else Color("46667a")
	var ascent: float = game.elevation_band / 16.0
	var forest := not secret and ascent < 0.53
	var snow := not secret and (ice or ascent >= 0.65)
	var terrain_tone: Color = [Color("674654"), Color("715052"), Color("414555"), Color("465780"),
		Color("4d4a64"), Color("5d6379")][int(room.material)]
	rock = rock.lerp(terrain_tone, 0.74)
	if forest:
		edge = Color("a9bc79")
	if snow:
		edge = Color("b7dded")
	if not secret:
		sky = sky.lerp(Color("304a68"), ascent)
		dusk = dusk.lerp(Color("748ca1"), ascent)
		rock = rock.lerp(Color("435a70"), ascent * 0.56)
		edge = edge.lerp(Color("b8d5e0"), ascent)
	if secret:
		dusk = Color(SECRET_COLORS[int(room.id)])
		rock = rock.lerp(dusk, 0.35)
		edge = edge.lerp(dusk.lightened(0.62), 0.43)
	var dark := (1.0 - clampf(sin((game.survival.clock - 6.0) * PI / 12.0), 0.0, 1.0)) * 0.32
	sky = sky.darkened(dark)
	dusk = dusk.darkened(dark * 0.9)
	var underground := smoothstep(683.0, 818.0, float(game.runner.position.y)) if game.pulse.intro else 0.0
	sky = sky.lerp(Color("121829"), underground)
	dusk = dusk.lerp(Color("283147"), underground)
	for band in range(30):
		draw_rect(Rect2(view + Vector2(0, band * 18), Vector2(962, 18)), sky.lerp(dusk, band / 39.0))
	if underground < 0.6:
		for cloud in range(7):
			var x := fposmod(71.0 + cloud * 213.0 - world_view.x * 0.18 + game.elapsed * 3.0, 1190.0) - 120.0
			var y := posmod(cloud * 41, 140) + 41.0
			for slice in range(3):
				draw_rect(Rect2(view + Vector2(x + slice * 11, y + slice * 5), Vector2(68 + cloud % 3 * 26 - slice * 8, 3)), Color(dusk.lightened(0.25), 0.24))
	var moon := view + Vector2(fposmod(755.0 - world_view.x * 0.08, 1120.0), 120 - world_view.y * 0.012)
	if underground < 1.0:
		for glow in range(6, 0, -1):
			draw_circle(moon, 42 + glow * 13, Color(light, 0.028 * (1.0 - underground)))
		draw_circle(moon, 42, Color(light, 1.0 - underground))
	for layer in range(4):
		var ridge := PackedVector2Array([view + Vector2(-140, 570)])
		var parallax := 0.13 + layer * 0.15
		var offset := fposmod(world_view.x * parallax, 140.0)
		for i in range(-1, 9):
			var col := floori(world_view.x * parallax / 140.0) + i
			var variation := float(posmod(hash(Vector2i(col, layer + 19)), 157))
			ridge.append(view + Vector2(i * 140 - offset, 285 + layer * 42 - variation - world_view.y * 0.017))
		ridge.append(view + Vector2(1120, 570))
		draw_colored_polygon(ridge, dusk.lerp(Color("121f31"), 0.16 + layer * 0.24))
	room_features(room, view, dusk, edge)
	draw_geography(room, view, rock, forest, snow)
	if int(room.id) == 1 and game.encounter.is_empty():
		for x in [95, 194, 409, 677, 1168]:
			var floor_at := Vector2(x, 490)
			var height := float(47 + x % 23)
			TrailArt.cabin(self, floor_at, Vector2(68 + x % 13, height), false)
	for row: Array in room.solid:
		var at := Vector2(row[0], row[1])
		var size := Vector2(row[2], row[3])
		if not Rect2(view - Vector2(10, 10), Vector2(980, 560)).intersects(Rect2(at, size)):
			continue
		if game.pulse.intro and row == game.pulse.BRIDGE:
			var shake := sin(game.elapsed * 75.0) * 2.0 if game.pulse.bridge_time >= 0.0 else 0.0
			TrailArt.bridge(self, at, size.x, shake)
			continue
		if game.pulse.intro and row == game.pulse.FRAGILE:
			draw_rect(Rect2(at, size), Color("624657"))
			for i in range(5, int(size.x) - 3, 12):
				draw_line(at + Vector2(i, 0), at + Vector2(i + 4, size.y), Color("be8777"), 2)
			continue
		if (int(room.id) == 1 and at.y == 490 and size.y == 16) or room.get("bridges", []).has(row):
			TrailArt.bridge(self, at, size.x)
			continue
		TrailArt.stratum(self, at, size, rock, edge, snow, not forest)
		if room.get("crumbles", []).has(row):
			var flaking := 0.0
			for ledge: Dictionary in game.challenge.ledges:
				if ledge.box == row:
					flaking = float(ledge.loaded)
			var amber := Color("e2a775")
			for x in range(9, int(size.x) - 8, 13):
				var hatch := at + Vector2(x, 2)
				draw_polyline(PackedVector2Array([hatch, hatch + Vector2(3, 7), hatch + Vector2(0, 15)]), amber, 2)
				if flaking > 0.0:
					draw_rect(Rect2(hatch + Vector2(1, 12.0 + flaking * (34 + x % 9)), Vector2(3, 3)), amber)
	for box: Array in room.danger:
		for x in range(int(box[0]), int(box[0] + box[2]) - 4, 9):
			draw_colored_polygon(PackedVector2Array([Vector2(x, box[1] + 21), Vector2(x + 4, box[1]), Vector2(x + 8, box[1] + 21)]), Color("ad6171"))
	for i in range(room.items.size()):
		var item: Dictionary = room.items[i]
		if game.visited.has(i):
			continue
		var at := Vector2(item.x, item.y)
		var tint := Color("f9cc80") if item.kind == "coin" else (Color("90d5be") if item.kind == "key" else Color("df9acb"))
		draw_circle(at, 14, Color(tint, 0.16))
		draw_rect(Rect2(at - Vector2(2, 5), Vector2(4, 10)), tint)
		draw_rect(Rect2(at - Vector2(5, 2), Vector2(10, 4)), tint)
	for door: Dictionary in room.doors:
		var at := Vector2(door.x, door.y)
		var back: bool = door.get("back", false)
		var unlocked: bool = back or game.progress.keys.has(int(door.get("to", 0)))
		if not unlocked:
			draw_colored_polygon(PackedVector2Array([at + Vector2(-17, 0), at + Vector2(-9, -25), at + Vector2(1, -36),
				at + Vector2(14, -21), at + Vector2(20, 0)]), rock.darkened(0.17))
			draw_polyline(PackedVector2Array([at + Vector2(3, -30), at + Vector2(-2, -20), at + Vector2(2, -12), at + Vector2(-3, -3)]), rock.lightened(0.27), 2)
			continue
		draw_rect(Rect2(at - Vector2(12, 36), Vector2(24, 36)), Color("111d2a"))
		draw_rect(Rect2(at - Vector2(8, 31), Vector2(16, 31)), Color("387470") if unlocked else Color("51445b"))
		draw_string(ThemeDB.fallback_font, at - Vector2(12, 42), "E ↩" if back else "E · %s" % int(door.to), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, light)
	for camp: Array in room.rest:
		var at := Vector2(camp[0], camp[1])
		draw_circle(at - Vector2(0, 10), 20, Color(1, 0.62, 0.24, 0.13))
		draw_rect(Rect2(at - Vector2(3, 14), Vector2(6, 12)), Color("efaa64"))
	var flag := Vector2(room.exit[0], room.exit[1])
	if game.encounter.is_empty():
		for link: Dictionary in game.mountain.entries(room):
			var mouth: Vector2 = link.at
			var side := int(link.direction)
			var tint := Color("d7bb80") if int(link.target) > int(room.id) else Color("8ea9bc")
			var edge_at := Vector2(float(room.w) if side > 0 else 0.0, mouth.y)
			TrailArt.gallery(self, edge_at, side, int(link.seam))
			if game.runner.position.distance_to(mouth) < 210.0:
				var arrow := "› " if int(link.direction) > 0 else "‹ "
				var destination: String = game.data.rooms[int(link.target) - 1].name
				var label_width := ThemeDB.fallback_font.get_string_size(arrow + destination, HORIZONTAL_ALIGNMENT_LEFT, -1, 17).x
				var label_x := mouth.x - label_width - 18.0 if side > 0 else mouth.x + 18.0
				draw_rect(Rect2(label_x - 4, mouth.y - 63, label_width + 8, 23), Color(0.06, 0.09, 0.12, 0.78))
				draw_string(ThemeDB.fallback_font, Vector2(label_x, mouth.y - 46), arrow + destination, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, tint)
	if int(room.id) == 1 and game.encounter.is_empty():
		for x in [434, 893, 1211]:
			draw_rect(Rect2(x, 463, 25, 15), Color("9b744c"))
			draw_rect(Rect2(x + 4, 469, 14, 3), light)
			draw_colored_polygon(PackedVector2Array([Vector2(x + 15, 465), Vector2(x + 22, 470), Vector2(x + 15, 475)]), light)
	if room.get("secret", false) or int(room.id) == 26:
		draw_rect(Rect2(flag - Vector2(2, 39), Vector2(4, 39)), edge)
		draw_colored_polygon(PackedVector2Array([flag - Vector2(0, 39), flag + Vector2(25, -35), flag + Vector2(0, -25)]), light)
	for zone: Array in game.challenge.gusts:
		var force: float = absf(game.challenge.wind_at(Vector2(zone[0] + 2, zone[1] + 2), game.elapsed)) / 460.0
		for i in range(11):
			var speed := 17.0 + force * 117.0
			var x := fposmod(i * 23.0 + game.elapsed * speed * float(zone[4]), float(zone[2])) + float(zone[0])
			var y := float(zone[1]) + fposmod(i * 17.0, float(zone[3]))
			draw_rect(Rect2(x, y, 8.0 + 22.0 * force, 2), Color(0.76, 0.86, 0.94, 0.21 + 0.39 * force))
	if seam_pose:
		draw_cooper(seam_position, seam_face, false)
	else:
		draw_cooper(game.runner.position.round(), game.runner.face, game.runner.planted)
	for hand: int in game.runner.knife_anchors:
		var anchor: Vector2 = game.runner.knife_anchors[hand]
		var shoulder: Vector2 = game.runner.position.round() + Vector2(game.runner.face * 3, -24 + hand * 5)
		var handle := anchor - Vector2(game.runner.face * 4, 0)
		var mark := Color("f3d19c") if hand == 0 else Color("88ded5")
		draw_line(shoulder, handle, mark.darkened(0.29), 4)
		draw_line(handle, anchor, mark, 3)
		draw_rect(Rect2(anchor - Vector2(2, 2), Vector2(4, 4)), mark)
	draw_life(view)
	draw_instinct()
	draw_mountain_pulse()
	if not game.story.is_empty():
		draw_story(view, rock, light)
	if game.map:
		draw_atlas(view)

func draw_geography(room: Dictionary, view: Vector2, rock: Color, forest: bool, snow: bool) -> void:
	var secret: bool = room.get("secret", false)
	var id := int(room.id)
	var visible := Rect2(view - Vector2(80, 110), Vector2(1120, 760))
	if id > 1 and not game.pulse.intro:
		TrailArt.continuous_face(self, room.route, visible, rock, id)
	for i in range(room.route.size()):
		var node: Dictionary = room.route[i]
		var at := Vector2(node.x, node.y)
		if not visible.has_point(at):
			continue
		var depth := 42 + posmod(i * 17 + id * 13, 46)
		if forest and (i + id) % 3 == 0:
			TrailArt.fir(self, at + Vector2(34, 0), 73 + i % 4 * 12, Color("254b46"))
			TrailArt.fir(self, at + Vector2(-35, 0), 49 + i % 3 * 7, Color("355c4e"))
		if snow and i == 3 and id % 2 == 0:
			TrailArt.cabin(self, at, Vector2(64, 45), true)
		if secret and i % 3 == 2:
			for x in [-38, 29]:
				var end := at + Vector2(x, depth * 0.6)
				draw_line(at + Vector2(x, 7), end, rock.lightened(0.16), 2)
				draw_rect(Rect2(end - Vector2(3, 3), Vector2(6, 5)), Color("a1b6b9"))

func draw_atlas(view: Vector2) -> void:
	draw_rect(Rect2(view, Vector2(960, 540)), Color("121e2e"))
	var contour := PackedVector2Array([view + Vector2(92, 525), view + Vector2(173, 451), view + Vector2(262, 416),
		view + Vector2(315, 320), view + Vector2(367, 275), view + Vector2(413, 160), view + Vector2(505, 57),
		view + Vector2(566, 102), view + Vector2(657, 187), view + Vector2(676, 279), view + Vector2(749, 335),
		view + Vector2(831, 438), view + Vector2(902, 525)])
	draw_colored_polygon(contour, Color("264052"))
	draw_polyline(contour, Color("506a79"), 3)
	for region in [["VALE", Vector2(115, 475)], ["ENCOSTA", Vector2(192, 386)], ["GARGANTA", Vector2(655, 325)],
		["GEADA", Vector2(691, 195)], ["CUME", Vector2(540, 82)]]:
		draw_string(ThemeDB.fallback_font, view + region[1], region[0], HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Color("8ca4a8"))
	var surveyed: Array = game.progress.surveyed
	for id: int in game.data.main:
		if not surveyed.has(id):
			continue
		var at: Vector2 = view + game.mountain.point_on_atlas(id)
		for edge: Dictionary in game.mountain.entries(game.data.rooms[id - 1]):
			if int(edge.target) > id and surveyed.has(edge.target):
				draw_line(at, view + game.mountain.point_on_atlas(int(edge.target)), Color("d0b789"), 4.0)
		for door: Dictionary in game.data.rooms[id - 1].doors:
			var target := int(door.get("to", 0))
			if surveyed.has(target):
				draw_dashed_line(at, view + game.mountain.point_on_atlas(target), Color("86b8ad"), 3.0, 6.0)
	for id in surveyed:
		var at: Vector2 = view + game.mountain.point_on_atlas(int(id))
		var tint := Color("88b7a8") if game.data.secrets.has(id) else Color("e0c493")
		draw_circle(at, 5.0, tint)
		if int(id) == int(game.room.id):
			draw_arc(at, 10, 0, TAU, 18, Color("fff2ca"), 3)
	if not game.atlas_options.is_empty():
		var selected: Dictionary = game.atlas_options[game.cursor]
		if int(selected.id) <= 27:
			var at: Vector2 = view + game.mountain.point_on_atlas(int(selected.id))
			draw_rect(Rect2(at - Vector2(12, 12), Vector2(24, 24)), Color("e2e7e0"), false, 2)

func draw_instinct() -> void:
	if not game.encounter.is_empty() or int(game.progress.instinct_level) < 1:
		return
	var instinct = game.instinct
	var at: Vector2 = game.runner.position
	var scanning: bool = instinct.active > 0.0
	var seed_colors := {"gravetos": Color("d8a377"), "fibras": Color("a8c4a0"), "frutos": Color("dd8c98")}
	for source: Dictionary in instinct.sources:
		if game.progress.gathered.has(source.id):
			continue
		var location: Vector2 = source.position
		var tint: Color = seed_colors[source.kind]
		draw_rect(Rect2(location - Vector2(3, 4), Vector2(6, 6)), tint)
		if scanning and at.distance_to(location) < instinct.RANGE:
			draw_circle(location, 11, Color(tint, 0.24))
			draw_string(ThemeDB.fallback_font, location - Vector2(28, 9), source.kind.capitalize(), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, tint)
		if at.distance_to(location) < 24.0:
			draw_string(ThemeDB.fallback_font, location - Vector2(19, 30), "E · coletar", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, tint)
	if not scanning:
		return
	for track: Dictionary in instinct.traces:
		var location: Vector2 = track.position
		if at.distance_to(location) < instinct.RANGE:
			var tint := Color("d7a77a") if track.kind == "bear" else Color("d7c99c")
			var width := 7 if track.kind == "bear" else 4
			draw_rect(Rect2(location - Vector2(width, 3), Vector2(width, 3)), tint)
			draw_rect(Rect2(location + Vector2(2, -5), Vector2(width, 3)), tint)
	for hazard: Array in game.room.danger:
		var location := Vector2(hazard[0] + hazard[2] * 0.5, hazard[1] - 65.0)
		if at.distance_to(location) < instinct.RANGE:
			draw_string(ThemeDB.fallback_font, location - Vector2(25, 7), "QUEDA", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("e7a16a"))

func draw_mountain_pulse() -> void:
	var pulse = game.pulse
	if pulse.timer <= 0.0:
		return
	var progress := clampf(1.0 - (pulse.timer - pulse.ECHO_HOLD) / pulse.DURATION, 0.0, 1.0)
	var radius: float = pulse.RANGE * progress
	if radius >= 2.0 and progress < 1.0:
		draw_arc(pulse.origin, radius, 0.0, TAU, 44, Color(0.58, 0.84, 0.86, 0.56 * (1.0 - progress)), 3.0)
	for echo: Dictionary in pulse.echoes:
		if echo.distance > radius:
			continue
		var at: Vector2 = echo.position
		var alpha := clampf(pulse.timer * 4.0, 0.0, 1.0)
		match echo.kind:
			"grip":
				var tint := Color(0.58, 0.92, 0.81, alpha)
				draw_rect(Rect2(at - Vector2(8, 9), Vector2(16, 6)), tint)
				if pulse.intro:
					draw_string(ThemeDB.fallback_font, at - Vector2(21, 15), "FIRME", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, tint)
			"fragile":
				var tint := Color(1.0, 0.64, 0.46, alpha)
				draw_polyline(PackedVector2Array([at + Vector2(-9, -2), at + Vector2(-4, -11), at + Vector2(2, -2), at + Vector2(9, -11)]), tint, 3)
				if pulse.intro:
					draw_string(ThemeDB.fallback_font, at - Vector2(28, 16), "FRÁGIL", HORIZONTAL_ALIGNMENT_LEFT, -1, 16, tint)
			"passage":
				draw_rect(Rect2(at - Vector2(10, 15), Vector2(20, 30)), Color(0.72, 0.66, 1.0, alpha), false, 3)
			"animal":
				draw_circle(at, 5.0, Color(0.98, 0.88, 0.51, alpha))

func draw_story(view: Vector2, rock: Color, light: Color) -> void:
	draw_rect(Rect2(view, Vector2(960, 540)), Color(0.035, 0.046, 0.09, 0.82))
	var center := view + Vector2(480, 268)
	var t: float = game.story_time
	var tint: Color = {"volcano": Color("f38855"), "ship": Color("83d7cf"), "future": Color("a598d5"),
		"aliens": Color("9dd6a6"), "curse": Color("cf6c65"), "visions": Color("b5a0cb")}.get(game.story_key, light)
	for glint in range(7, 0, -1):
		draw_circle(center, 43.0 + glint * 12.0 + sin(t * 1.5) * 5.0, Color(tint, 0.045))
	draw_colored_polygon(PackedVector2Array([center + Vector2(-143, 85), center + Vector2(-8, -74),
		center + Vector2(129, 85)]), rock.lightened(0.10))
	match game.story_key:
		"volcano":
			for i in range(23):
				var rise := fposmod(t * (44.0 + i % 4) + i * 9.0, 128.0)
				var a := center + Vector2(sin(i * 3.24) * rise * 0.61, -71 - rise)
				draw_rect(Rect2(a, Vector2(4, 5)), Color(tint, 1.0 - rise / 144.0))
		"ship", "aliens":
			var ship := center + Vector2(0, -75 + sin(t * 1.7) * 9.0)
			draw_colored_polygon(PackedVector2Array([ship + Vector2(-21, 3), ship + Vector2(23, 3), ship + Vector2(79, 137), ship + Vector2(-70, 137)]), Color(tint, 0.25))
			draw_rect(Rect2(ship - Vector2(64, 13), Vector2(128, 21)), rock.lightened(0.3))
			draw_rect(Rect2(ship - Vector2(37, 16), Vector2(74, 5)), tint)
		"future":
			draw_cooper(center + Vector2(-33, 62), 1, false)
			draw_cooper(center + Vector2(39, 62), -1, false)
		"curse", "visions":
			for i in range(5):
				var a := center + Vector2(i * 53 - 105, 18 + cos(i * 1.4) * 18)
				draw_rect(Rect2(a, Vector2(15, 48)), rock.darkened(0.38))
				draw_circle(a + Vector2(6, sin(t * 2.4 + i) * 4.0), 6, tint)
		_:
			draw_circle(center + Vector2(52, -26 - minf(t, 4.0) * 12.0), 37, tint)
			draw_cooper(center + Vector2(-18, 54), 1, false)

func room_features(room: Dictionary, view: Vector2, dusk: Color, edge: Color) -> void:
	var profile: String = room.get("profile", "valley")
	var seed := int(room.id)
	var secret: bool = room.get("secret", false)
	var first := floori(view.x / 172.0)
	for i in range(first - 1, first + 8):
		var x := i * 172.0 + fposmod(view.x * 0.4, 172.0)
		var at := Vector2(x, view.y + (390 if not secret else 245))
		var tint := dusk.darkened(0.34)
		match profile:
			"chimney":
				draw_colored_polygon(PackedVector2Array([at + Vector2(-46, 210), at + Vector2(-37, -260), at + Vector2(16, -172), at + Vector2(30, 218)]), tint)
			"overhang":
				draw_colored_polygon(PackedVector2Array([at + Vector2(-99, -340), at + Vector2(100, -340), at + Vector2(70, -87), at + Vector2(-6, 10)]), tint)
			"terraces":
				for j in range(3):
					draw_rect(Rect2(at + Vector2(j * 26 - 70, j * 22 - 42), Vector2(116 - j * 22, 18)), tint)
			"needles":
				draw_colored_polygon(PackedVector2Array([at + Vector2(-60, 200), at + Vector2(-12, -116 - posmod(i * 29, 80)), at + Vector2(50, 200)]), tint)
			"switchback":
				draw_polyline(PackedVector2Array([at + Vector2(-69, -126), at + Vector2(65, -78), at + Vector2(-20, -38), at + Vector2(74, 12)]), tint, 9)
			"ridge":
				draw_polyline(PackedVector2Array([at + Vector2(-71, 33), at + Vector2(-29, -21), at + Vector2(13, -65), at + Vector2(85, -78)]), tint, 18)
		if secret:
			for j in range(3):
				var light_at := at + Vector2(j * 40 + posmod(i * 13 + seed, 21), -80 + posmod(j * 53 + seed, 139))
				if seed in [17, 19, 27]:
					draw_rect(Rect2(light_at, Vector2(27, 3)), Color(edge, 0.42))
				else:
					draw_circle(light_at, 4, Color(edge, 0.42))
	if game.encounter == "aliens":
		for x in range(35, 1440, 17):
			draw_line(Vector2(x, 490), Vector2(x + 4, 421 + posmod(x * 3, 27)), Color("67684d"), 3)
		for x in [470, 840, 1130]:
			draw_arc(Vector2(x, 488), 45, PI, TAU, 20, Color("a6bd88"), 3)
	elif game.encounter == "curse":
		for x in [80, 113, 160]:
			draw_rect(Rect2(x, 473, 32, 14), Color("4c624c"))
			draw_line(Vector2(x + 1, 487), Vector2(x + 18, 480), Color("b2a293"), 3)

func draw_life(view: Vector2) -> void:
	if not game.encounter.is_empty():
		var enemy: Vector2 = game.enemy
		var alien: bool = game.encounter == "aliens"
		var body := Color("6f9b87") if alien else Color("503947")
		var h := 34 if alien else 62
		draw_rect(Rect2(enemy - Vector2(12, h), Vector2(24, h - 4)), body)
		draw_rect(Rect2(enemy - Vector2(16, h - 5), Vector2(34, 12)), body.lightened(0.14))
		for x in [-7, 5]:
			draw_rect(Rect2(enemy + Vector2(x, -h + 8), Vector2(4, 3)), Color("e6c2a0") if alien else Color("dd705e"))
		return
	for animal: Dictionary in game.survival.animals:
		if animal.hp <= 0:
			continue
		var at: Vector2 = animal.position.round()
		if animal.kind == "bird":
			var wing := sin(game.elapsed * 15.0) * 7.0
			draw_polyline(PackedVector2Array([at + Vector2(-14, wing - 11), at + Vector2(0, -16), at + Vector2(14, wing - 11)]), Color("a8bac5"), 3)
		else:
			var bear: bool = animal.kind == "bear"
			var coat := Color("77585b") if bear else Color("b3a192")
			var size := Vector2(43, 25) if bear else Vector2(30, 16)
			draw_rect(Rect2(at - Vector2(size.x * 0.52, size.y + 6), size), coat)
			draw_rect(Rect2(at + Vector2(9, -size.y - 10), Vector2(12, 11)), coat.lightened(0.19))
			for x in [-9, 8]:
				draw_rect(Rect2(at + Vector2(x, -9), Vector2(5, 9)), coat.darkened(0.2))
	for npc: Dictionary in game.room.get("npc", []):
		var at := Vector2(npc.x, npc.y)
		draw_rect(Rect2(at - Vector2(7, 32), Vector2(14, 25)), Color("79795f"))
		draw_rect(Rect2(at - Vector2(5, 32), Vector2(10, 9)), Color("cda481"))
	for trap: Vector2 in game.survival.traps:
		draw_rect(Rect2(trap - Vector2(10, 5), Vector2(20, 4)), Color("c6a598"))
	if game.survival.trace_time > 0.0:
		draw_line(game.runner.position - Vector2(0, 15), game.survival.trace, Color("e8ba78"), 2)
	if game.survival.climate != "limpo":
		for i in range(36):
			var flow: float = game.elapsed * (170.0 if game.survival.climate == "chuva" else 42.0)
			var at := view + Vector2(fposmod(i * 239.0 + flow * 0.19, 960.0), fposmod(i * 73.0 + flow, 540.0))
			draw_rect(Rect2(at, Vector2(2, 12 if game.survival.climate == "chuva" else 3)), Color(0.7, 0.83, 0.91, 0.39))
	if game.survival.event == "desabamento":
		draw_rect(Rect2(game.survival.event_position, Vector2(24, 18)), Color("786580"))
	if game.survival.event == "tornado":
		for band in range(9):
			var wind := Vector2(700 + sin(game.elapsed * 8.0 + band) * 28.0, 196 + band * 13)
			draw_line(view + wind, view + wind + Vector2(91 - band * 8, 0), Color(0.65, 0.79, 0.85, 0.22), 4)
	if game.survival.event == "invasão":
		draw_rect(Rect2(view + Vector2(720, 65), Vector2(100, 10)), Color("a0d4b2"))
	var totems: int = game.progress.totems.size()
	if totems > 0 and totems < 6 and (game.survival.clock >= 19.0 or game.survival.clock < 5.0):
		var interval := 10.0 - totems
		var phase := fposmod(game.elapsed, interval)
		if phase < 0.5 + totems * 0.17:
			var shadow: Vector2 = game.runner.position + Vector2((228 - totems * 25) * -game.runner.face, 12)
			draw_rect(Rect2(shadow - Vector2(14, 66), Vector2(28, 66)), Color(0.07, 0.08, 0.14, 0.84))
			if totems >= 4:
				for eye in [-5, 5]:
					draw_rect(Rect2(shadow + Vector2(eye, -55), Vector2(3, 3)), Color("d8635f"))
				for mark in range(4):
					draw_rect(Rect2(shadow + Vector2(mark * 8 + 12, (mark % 2) * 3), Vector2(6, 3)), Color("604952"))

func draw_cooper(at: Vector2, face: int, climbing: bool) -> void:
	var pose := "cooper"
	if climbing:
		pose = "cooper_escalada"
	elif not game.runner.is_on_floor():
		pose = "cooper_ar"
	elif absf(game.runner.velocity.x) > 10.0:
		pose = "cooper_corrida"
	var cooper_texture: Texture2D = cooper_textures.get(pose, cooper_textures.get("cooper"))
	if cooper_texture:
		draw_set_transform(at, 0, Vector2(face, 1))
		draw_texture(cooper_texture, Vector2(-cooper_texture.get_width() / 2.0, -cooper_texture.get_height()))
		draw_set_transform(Vector2.ZERO)
		return
	var ink := Color("111b2a")
	var teal := Color("78aeaa")
	var gold := Color("dfa56f")
	var phase := Time.get_ticks_msec() / 90.0
	var stride := roundf(sin(phase) * 4.0) if absf(game.runner.velocity.x) > 10.0 or climbing else 0.0
	draw_rect(Rect2(at + Vector2(-10, -31), Vector2(20, 27)), ink)
	draw_rect(Rect2(at + Vector2(-6, -37), Vector2(12, 13)), ink)
	draw_rect(Rect2(at + Vector2(-6 + face * 3, -33), Vector2(11, 7)), gold)
	draw_rect(Rect2(at + Vector2(-8, -26), Vector2(16, 5)), Color("b96352"))
	draw_rect(Rect2(at + Vector2(-6, -21), Vector2(13, 13)), teal)
	draw_rect(Rect2(at + Vector2(-5 - face * 7, -22), Vector2(7, 14)), Color("a16e50"))
	for side in [-1, 1]:
		var knee := at + Vector2(side * 4, -8)
		var boot := knee + Vector2(side * stride, 6)
		draw_line(knee, boot, Color("4a6370"), 4)
		draw_rect(Rect2(boot - Vector2(2, 1), Vector2(6, 3)), ink)
		if climbing:
			continue
		var hand := at + Vector2(face * 7, -18 + side * stride)
		draw_line(at + Vector2(face * 3, -20), hand, teal, 4)
		draw_rect(Rect2(hand - Vector2(2, 2), Vector2(4, 4)), gold)
