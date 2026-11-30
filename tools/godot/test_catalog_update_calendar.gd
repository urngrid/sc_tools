extends SceneTree

const Layout := preload("res://game/scripts/catalog/catalog_calendar_layout.gd")
const Viewer := preload("res://game/scenes/catalog_viewer.tscn")
const ThemeFactory := preload("res://app/tool_theme.gd")

var _failures := 0
var _updates := [
	{"date": "2026-10-30", "month": "2026-11", "slot": "early"},
	{"date": "2026-11-10", "month": "2026-11", "slot": "mid"},
	{"date": "2026-11-18", "month": "2026-11", "slot": "late"},
	{"date": "2026-11-27", "month": "2026-12", "slot": "early"},
	{"date": "2026-12-08", "month": "2026-12", "slot": "mid"},
]

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, text: String) -> void:
	print("PASS " if condition else "FAIL ", text)
	if not condition:
		_failures += 1

func _run() -> void:
	var november := Layout.month_number("2026-11")
	var origin := november * Layout.SLOTS
	var chiyuki := {"id": "chiyuki", "start": "2026-11-18", "end": "2026-12-08", "tier": "secondary"}
	var twilight := {"id": "twilight", "start": "2026-11-10", "end": "2026-11-27", "tier": "main"}
	var cast := {"id": "cast", "start": "2026-10-30", "end": "2026-11-18", "tier": "main"}
	var span := Layout.spans([chiyuki], _updates)[0]
	_check(span.start == origin + 4.0 and span.end == origin + 8.0,
		"Chiyuki begins at late November even with no main pools")
	var mixed := Layout.spans([cast, twilight, chiyuki], _updates)
	var same: Dictionary = mixed.filter(func(item: Dictionary) -> bool: return item.pool.id == "chiyuki")[0]
	_check(same.start == span.start and same.end == span.end,
		"adding/removing overlapping main pools cannot move a secondary")
	_check(Layout.main_span(twilight.start, twilight.end, _updates) == Vector2(origin + 2.0, origin + 4.0),
		"a two-cycle main pool occupies only its opening cell")
	_check(Layout.main_span(cast.start, "2026-12-20", _updates) == Vector2(origin, origin + 2.0),
		"extending a main pool cannot push it into a later cell")
	_check(Layout.boundary("2026-11-11", false, _updates) == origin + 3.0,
		"off-cycle birthday start snaps to the middle of the current cycle")
	_check(Layout.main_span("2026-11-12", "2026-12-08", _updates) == Vector2(origin + 3.0, origin + 4.0),
		"an off-cycle main pool starts at the center and stays within one cell")
	var calendar := Layout.calendar([chiyuki], november, november + 1, _updates)
	_check(calendar[november].secondary[0].start == 4.0 and calendar[november].secondary[0].end == 6.0
		and calendar[november + 1].secondary[0].start == 0.0 and calendar[november + 1].secondary[0].end == 2.0,
		"secondary spans late November through early December")
	root.size = Vector2i(1100, 760)
	var viewer := Viewer.instantiate()
	viewer.theme = ThemeFactory.create()
	root.add_child(viewer)
	for frame in 360:
		await process_frame
		if viewer._loaded:
			break
	_check(viewer._loaded and not viewer._pools.is_empty(), "live Catalog loads the actual database")
	if viewer._loaded:
		viewer._select_character("千雪")
		viewer._mode.select(2)
		viewer._filter_pools()
		viewer._jump_to(november)
		for frame in 12:
			await process_frame
		var pool: Dictionary = viewer._pools.filter(func(item: Dictionary) -> bool:
			return item.id == "gasha-2026-11-18-prelude"
		)[0]
		var actual := Layout.spans([pool], viewer._calendar_updates)[0]
		_check(actual.start == origin + 4.0 and actual.end == origin + 8.0,
			"actual saved Chiyuki record keeps late-November placement under S/character filters")
		var found := false
		if viewer._rows.has(november):
			for button: Button in viewer._rows[november]._buttons:
				if "gasha-2026-11-18-prelude" in button.get_meta("pool_ids"):
					found = is_equal_approx(button.anchor_left, 4.0 / 6.0) and is_equal_approx(button.anchor_right, 1.0)
		_check(found, "rendered November row places Chiyuki in the late cell")
		viewer._select_blocks([pool])
		for frame in 4:
			await process_frame
		if DisplayServer.get_name() != "headless":
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("res://logs/catalog-update-boundaries.png")
	viewer.queue_free()
	await process_frame
	print("UPDATE_CALENDAR_FAILURES ", _failures)
	quit(1 if _failures else 0)
