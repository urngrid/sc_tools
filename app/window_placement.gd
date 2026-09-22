extends RefCounted
## Geometry uses outer window bounds, including the native title bar.
const MARGIN := 24
const CASCADE := 32

static func fit(rect: Rect2i, usable: Rect2i) -> Rect2i:
	var inset := mini(MARGIN, mini(usable.size.x, usable.size.y) / 4)
	var safe := usable.grow(-inset)
	var fitted_size := rect.size.clamp(Vector2i.ONE, safe.size)
	var last := safe.end - fitted_size
	return Rect2i(rect.position.clamp(safe.position, last), fitted_size)

static func centered(size: Vector2i, usable: Rect2i, order: int = 0) -> Rect2i:
	var offset := Vector2i.ONE * CASCADE * (order % 4)
	return fit(Rect2i(usable.position + (usable.size - size) / 2 + offset, size), usable)

static func screen_for(rect: Rect2i, areas: Array[Rect2i]) -> int:
	var best := -1
	var area := 0
	for index in areas.size():
		var overlap := rect.intersection(areas[index])
		var value := overlap.get_area()
		if value > area:
			area = value
			best = index
	return best

static func usable_screens() -> Array[Rect2i]:
	var result: Array[Rect2i] = []
	for screen in DisplayServer.get_screen_count():
		result.append(DisplayServer.screen_get_usable_rect(screen))
	if result.is_empty():
		result.append(Rect2i(0, 0, 1280, 900))
	return result
