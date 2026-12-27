extends RefCounted

const BREAK_TIME := 0.52
const REFORM_TIME := 2.15

var game: Node2D
var ledges: Array[Dictionary] = []
var gusts: Array = []

func enter(room: Dictionary) -> void:
	ledges.clear()
	gusts = room.get("gusts", [])
	for box: Array in room.get("crumbles", []):
		ledges.append({"box": box, "body": null, "loaded": 0.0, "reform": 0.0})

func bind(box: Array, body: StaticBody2D) -> void:
	for ledge in ledges:
		if ledge.box == box:
			ledge.body = body
			return

func step(dt: float) -> void:
	var feet: Vector2 = game.runner.position
	for ledge in ledges:
		var box: Array = ledge.box
		var area := Rect2(float(box[0]), float(box[1]), float(box[2]), float(box[3]))
		if not is_instance_valid(ledge.body):
			ledge.reform = maxf(0.0, float(ledge.reform) - dt)
			# Leave enough room for the full body before recreating the collision.
			if ledge.reform == 0.0 and not area.grow(34.0).has_point(feet):
				game.room.solid.append(box)
				game.add_solid(box)
			continue
		var standing: bool = game.runner.is_on_floor() and absf(feet.y - area.position.y) < 1.0 and feet.x > area.position.x - 9.0 and feet.x < area.end.x + 9.0
		if not standing and ledge.loaded == 0.0:
			continue
		ledge.loaded = float(ledge.loaded) + dt
		if ledge.loaded >= BREAK_TIME:
			var body: StaticBody2D = ledge.body
			ledge.body = null
			ledge.loaded = 0.0
			ledge.reform = REFORM_TIME
			game.room.solid.erase(box)
			body.get_parent().remove_child(body)
			body.queue_free()

func wind_at(feet: Vector2, elapsed: float) -> float:
	var cycle := fposmod(elapsed, 2.8)
	if cycle < 0.9 or cycle > 2.05:
		return 0.0
	for zone: Array in gusts:
		if Rect2(zone[0], zone[1], zone[2], zone[3]).has_point(feet):
			return float(zone[4]) * 460.0 * sin((cycle - 0.9) / 1.15 * PI)
	return 0.0
