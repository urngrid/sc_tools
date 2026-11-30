extends SceneTree

const Calendar := preload("res://game/scripts/catalog/catalog_event_calendar.gd")
const Viewer := preload("res://game/scenes/catalog_viewer.tscn")
const ThemeFactory := preload("res://app/tool_theme.gd")
var _failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(value: bool, message: String) -> void:
	print("PASS " if value else "FAIL ", message)
	if not value:
		_failures += 1

func _run() -> void:
	var card := {"reward": {"character": "結華"}}
	var event := {"id": "a", "title": "コラボフェス", "reward_card_ids": ["reward"], "start": "2026-11-18", "end": "2026-11-27"}
	var updates := [{"date": "2026-11-18", "month": "2026-11", "slot": "late"}]
	_check(Calendar.cell(event, updates) == "2026-11:late", "event uses independent update boundaries without pools")
	_check(Calendar.names(event, card) == ["結華"], "cell text comes from reward card characters")
	var rerun: Dictionary = event.duplicate(true)
	rerun.title = "【復刻】活动"
	var no_reward: Dictionary = event.duplicate(true)
	no_reward.reward_card_ids = []
	_check(not Calendar.eligible(rerun) and not Calendar.eligible(no_reward), "reruns and no-card activities do not enter the calendar")
	var collision := Calendar.project([event, event.duplicate(true)], card, updates)
	_check(collision.cells.is_empty() and collision.conflicts.size() == 1, "duplicate cycle never silently overwrites a calendar entry")
	var collaboration: Dictionary = event.duplicate(true)
	collaboration.id = "collaboration"
	collaboration.event_type = "collaboration"
	_check(Calendar.project([event, collaboration], card, updates).cells.values()[0].id == "a", "collaboration cannot displace a regular event in the default view")
	var separate := Calendar.project([event, collaboration], card, updates, "collaboration")
	_check(separate.cells.size() == 1 and separate.cells.values()[0].id == "collaboration" and separate.conflicts.is_empty(), "explicit collaboration selection projects an independent calendar")
	root.size = Vector2i(1200, 820)
	var viewer := Viewer.instantiate()
	viewer.theme = ThemeFactory.create()
	root.add_child(viewer)
	for frame in 600:
		await process_frame
		if viewer._loaded:
			break
	_check(viewer._loaded and viewer._records.event.size() >= 301, "actual database contains the historical activities and the November 27 update")
	var regular_events: Array = viewer._records.event.filter(func(item: Dictionary) -> bool:
		return Calendar.eligible(item) and item.get("event_type", "") != "collaboration"
	)
	var ip_events: Array = viewer._records.event.filter(func(item: Dictionary) -> bool:
		return Calendar.eligible(item) and item.get("event_type", "") == "collaboration"
	)
	var page: Control = viewer._events
	viewer._tabs.current_tab = 2
	for frame in 10:
		await process_frame
	_check(page._cells.size() == regular_events.size(), "default activity page retains all regular cycles")
	var month_count: int = page._last_month - page._first_month + 1
	_check(page._month_rows.size() == month_count and page._buttons.has("2018-04:late") and page._buttons.has("2026-12:early"), "all months coexist in one continuous table")
	var december: Control = page._month_rows[2018 * 12 + 11]
	var january: Control = page._month_rows[2019 * 12]
	_check(is_equal_approx(january.position.y - december.position.y, 40.0), "December and January are consecutive rows without paging")
	_check(page._scroll.size.x <= 360 and absf(page._scroll.size.x - viewer._scroll.size.x) < 20, "event calendar matches the narrow gasha calendar width")
	_check(page.get("character_select") == null and page.get("year_select") == null, "character filtering and year pagination are removed")
	_check(page._buttons["2026-11:late"].text == "結華" and page._buttons["2026-11:mid"].text == "愛依", "November cells display reward names instead of titles")
	page._buttons["2026-12:early"].pressed.emit()
	_check(page._buttons["2026-12:early"].text == "樹里"
		and page._selected.get("id", "") == "event-2026-11-27-fes-20052"
		and page._selected.get("reward_card_ids", []) == ["card-2030110140"],
		"November 27 Winter Festival and its Juri reward appear in early December")
	page._buttons["2026-11:late"].pressed.emit()
	_check(page._selected.start == "2026-11-18" and page._selected.title == "コラボフェス【第35回】", "clicking a character opens the correct activity detail")
	for index in page.type_select.item_count:
		if page.type_select.get_item_metadata(index) == "box":
			page.type_select.select(index)
	page._change_type(page.type_select.selected)
	_check(not page._buttons["2026-11:mid"].disabled and page._buttons["2026-11:late"].disabled, "activity type filter keeps only the matching reward events")
	page.type_select.select(0)
	page._change_type(0)
	_check(page._buttons["2018-04:late"].text.contains("真乃") and page._buttons["2018-04:late"].text.contains("めぐる"), "opening event keeps both reward character labels")
	page._buttons["2018-05:early"].pressed.emit()
	await page._jump_to(2018 * 12 + 3)
	var pictures := 0
	for child in page._detail.get_children():
		if child is TextureRect:
			pictures += 1
	_check(pictures == 1 and page._selected.title == "廻る歯車、運命の瞬間", "reviewed poster appears in the event detail")
	for frame in 8:
		await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://logs/catalog-events-continuous-2018.png")
	await page._jump_to(2018 * 12 + 9)
	for frame in 5:
		await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://logs/catalog-events-continuous-cross-year.png")
	page._buttons["2026-11:late"].pressed.emit()
	await page._jump_to(2026 * 12 + 10)
	for frame in 8:
		await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://logs/catalog-events-continuous-latest.png")
	_check(page._buttons["2023-07:mid"].text == "恋鐘" and page._buttons["2024-08:mid"].text == "円香", "both overlapping regular events stay in the default view")
	for index in page.type_select.item_count:
		if page.type_select.get_item_metadata(index) == "collaboration":
			page.type_select.select(index)
	page._change_type(page.type_select.selected)
	_check(page._cells.size() == ip_events.size() and page._buttons["2023-07:mid"].text == "MEMちょ" and page._buttons["2024-08:mid"].text == "あかね", "collaboration filter shows the two Oshi no Ko reward characters")
	_check(page._buttons["2026-11:late"].disabled and page._month_rows.size() == month_count, "collaboration view excludes regular events and preserves the month axis")
	page._buttons["2023-07:mid"].pressed.emit()
	await page._jump_to(2023 * 12 + 5)
	_check(page._selected.reward_card_ids == ["card-2048030010"] and page._cards.has("card-2048030010"), "Belles links the registered Be yellow MEMcho reward card")
	for frame in 8:
		await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://logs/catalog-events-collaboration-2023.png")
	page._buttons["2024-08:mid"].pressed.emit()
	await page._jump_to(2024 * 12 + 6)
	_check(page._selected.reward_card_ids == ["card-2048040010"] and page._cards.has("card-2048040010"), "Actors links the registered Akane reward card")
	for frame in 8:
		await process_frame
	if DisplayServer.get_name() != "headless":
		await RenderingServer.frame_post_draw
		root.get_texture().get_image().save_png("res://logs/catalog-events-collaboration-2024.png")
	var refreshed: Array = viewer._records.event.duplicate(true)
	for row: Dictionary in refreshed:
		if row.id == page._selected.id:
			row.title += " · refresh check"
	page.configure(refreshed, viewer._records.card, viewer._records.calendar_update)
	_check(page._selected.title.ends_with("refresh check"), "global reload refreshes the currently selected detail")
	page.configure(viewer._records.event, viewer._records.card, viewer._records.calendar_update)
	page.type_select.select(0)
	page._change_type(0)
	_check(page._cells.size() == regular_events.size() and page._buttons["2023-07:mid"].text == "恋鐘" and page._selected.get("event_type", "") != "collaboration", "clearing collaboration restores regular cells and detail without hidden-event leakage")
	viewer.queue_free()
	await process_frame
	print("EVENT_CALENDAR_FAILURES ", _failures)
	quit(1 if _failures else 0)
