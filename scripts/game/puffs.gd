extends Node2D
## Soft puffs of smoke, dust and wood chips, drawn as circles in world space.

const LIMIT := 420

var _puffs := []


## `velocity` is in world units a second. `gravity` pulls chips back down.
func add(at: Vector2, color: Color, size: float, velocity: Vector2, life: float, gravity: float = 0.0) -> void:
	if _puffs.size() >= LIMIT:
		_puffs.pop_front()
	_puffs.append({"pos": at, "vel": velocity, "color": color, "size": size, "life": life, "age": 0.0, "gravity": gravity})


func _process(delta: float) -> void:
	if _puffs.is_empty():
		return
	var kept := []
	for puff in _puffs:
		puff["age"] += delta
		if puff["age"] >= puff["life"]:
			continue
		puff["vel"].y += puff["gravity"] * delta
		puff["vel"] *= 1.0 - 0.6 * delta
		puff["pos"] += puff["vel"] * delta
		kept.append(puff)
	_puffs = kept
	queue_redraw()


func _draw() -> void:
	for puff in _puffs:
		var k: float = puff["age"] / puff["life"]
		var color: Color = puff["color"]
		var grow := 1.0 + k * (2.2 if puff["gravity"] == 0.0 else 0.0)
		color.a *= (1.0 - k) * minf(k * 6.0, 1.0)
		draw_circle(puff["pos"], puff["size"] * grow, color, true, -1.0, true)
