extends SceneTree

const Layout := preload("res://game/scripts/catalog/catalog_calendar_layout.gd")
const ThemeFactory := preload("res://app/tool_theme.gd")
const Viewer := preload("res://game/scenes/catalog_viewer.tscn")
const Launcher := preload("res://app/launcher.tscn")

var _failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _check(condition: bool, description: String) -> void:
	if not condition:
		_failures += 1
	print("PASS " if condition else "FAIL ", description)

func _check_secondary_handoffs() -> void:
	var april := Layout.month_number("2026-04")
	var updates := [
		{"date": "2026-03-18", "month": "2026-03", "slot": "late"},
		{"date": "2026-04-02", "month": "2026-04", "slot": "early"},
		{"date": "2026-04-09", "month": "2026-04", "slot": "mid"},
		{"date": "2026-04-17", "month": "2026-04", "slot": "late"},
		{"date": "2026-04-29", "month": "2026-05", "slot": "early"},
	]
	for item: Array in [["2026-03-18", "2026-04-09", 2.0], ["2026-04-11", "2026-04-29", 6.0]]:
		var pool := {"id": "secondary", "start": item[0], "end": item[1], "tier": "secondary"}
		var rows := Layout.calendar([pool], april, april + 1, updates)
		_check(rows[april].secondary[0].end == item[2], "secondary ends at the independent update boundary")
	var short_pool := {"id": "short", "start": "2026-04-11", "end": "2026-04-17", "tier": "secondary"}
	var span := Layout.spans([short_pool], updates)[0]
	_check(span.start == april * Layout.SLOTS + 3.0 and span.end == april * Layout.SLOTS + 4.0,
		"off-cycle start uses the current update cell center")

func _check_secondary_gaps() -> void:
	var may := Layout.month_number("2026-05")
	var updates := [
		{"date": "2026-04-29", "month": "2026-05", "slot": "early"},
		{"date": "2026-05-12", "month": "2026-05", "slot": "mid"},
		{"date": "2026-05-21", "month": "2026-05", "slot": "late"},
		{"date": "2026-05-30", "month": "2026-06", "slot": "early"},
	]
	var sakuya := {"id": "sakuya", "start": "2026-04-29", "end": "2026-05-12", "tier": "main"}
	var twilight := {"id": "twilight", "start": "2026-05-21", "end": "2026-05-30", "tier": "main"}
	var shorter := {"id": "shorter", "start": "2026-05-03", "end": "2026-05-09", "tier": "main"}
	var amana := {"id": "amana", "start": "2026-05-12", "end": "2026-05-30", "tier": "secondary"}
	var rows := Layout.calendar([twilight, amana, sakuya, shorter], may, may, updates)
	_check(rows[may].secondary[0].start == 2.0 and rows[may].secondary[0].end == 6.0,
		"secondary-only update remains positioned without a new main pool")
	var inside := {"id": "inside", "start": "2026-05-16", "end": "2026-05-21", "tier": "secondary"}
	var filtered := Layout.calendar([inside], may, may, updates)
	_check(filtered[may].secondary[0].start == 3.0 and filtered[may].secondary[0].end == 4.0,
		"filtering out every main pool preserves the update timeline")

func _check_recorded_empty_slot() -> void:
	var july := Layout.month_number("2026-07")
	var updates := [
		{"date": "2026-06-29", "month": "2026-07", "slot": "early"},
		{"date": "2026-07-08", "month": "2026-07", "slot": "mid"},
		{"date": "2026-07-17", "month": "2026-07", "slot": "late"},
	]
	var main := {"id": "ongoing", "start": "2026-06-29", "end": "2026-07-17", "tier": "main"}
	var next := {"id": "next", "start": "2026-07-17", "end": "2026-08-07", "tier": "main"}
	var slot := {"id": "empty", "start": "2026-07-08", "end": "2026-07-16", "tier": "main", "empty_slot": true}
	var secondary := {"id": "secondary", "start": "2026-07-08", "end": "2026-07-16", "tier": "secondary"}
	var rows := Layout.calendar([main, slot, next, secondary], july, july, updates)
	_check(rows[july].secondary[0].start == 2.0 and rows[july].secondary[0].end == 3.0,
		"regular update anchors a secondary-only cell independently of legacy empty records")
	_check(rows[july].main.size() == 2 and rows[july].main.all(func(part: Dictionary) -> bool:
		return part.start != 2.0
	), "legacy empty-slot records stay invisible")
	var filtered := Layout.calendar([secondary], july, july, updates)
	_check(filtered[july].secondary[0].start == 2.0 and filtered[july].secondary[0].end == 3.0,
		"secondary-only update survives filters")

func _run() -> void:
	Engine.max_fps = 60
	root.size = Vector2i(1000, 750)
	_check_secondary_handoffs()
	_check_secondary_gaps()
	_check_recorded_empty_slot()
	var feb := Layout.month_number("2026-02")
	var updates := [
		{"date": "2026-02-01", "month": "2026-02", "slot": "early"},
		{"date": "2026-02-11", "month": "2026-02", "slot": "mid"},
		{"date": "2026-02-21", "month": "2026-02", "slot": "late"},
		{"date": "2026-03-01", "month": "2026-03", "slot": "early"},
		{"date": "2026-05-21", "month": "2026-05", "slot": "late"},
	]
	var pools := [
		_test_pool("main-early", "2026-02-01", "2026-02-11", "main", [{"type": "P", "character": "果穂"}]),
		_test_pool("main-mid", "2026-02-11", "2026-02-21", "main", [{"type": "P", "character": "めぐる"}]),
		_test_pool("main-mixed", "2026-02-21", "2026-03-01", "main",
			[{"type": "P", "character": "愛依"}, {"type": "S", "character": "智代子"}]),
		_test_pool("secondary", "2026-02-25", "2026-03-10", "secondary",
			[{"type": "S", "character": "真乃"}], ["限定"]),
		_test_pool("asmr", "2026-05-22", "2026-05-31", "secondary",
			[{"type": "S", "character": "霧子"}], ["ASMR"], true),
	]
	var rows := Layout.calendar(pools, feb, feb + 1, updates)
	var blocks := Layout.month_blocks(rows[feb])
	var first: Dictionary = blocks[0]
	_check(first.height == Layout.CONTENT_HEIGHT and Layout.ROW_GAP_HEIGHT == 8, "every row reserves one fixed secondary track as its bottom spacing")
	var combined: Dictionary = blocks.filter(func(block: Dictionary) -> bool:
		return block.pools[0].id == "main-mixed"
	)[0]
	_check(combined.pools[0].entries.size() == 2 and combined.height == Layout.CONTENT_HEIGHT,
		"P and S share one primary block above the fixed secondary track")
	var feb_side: Dictionary = blocks.filter(func(block: Dictionary) -> bool:
		return block.pools[0].id == "secondary"
	)[0]
	var mar_side: Dictionary = Layout.month_blocks(rows[feb + 1]).filter(func(block: Dictionary) -> bool:
		return block.pools[0].id == "secondary"
	)[0]
	_check(feb_side.start == 5.0 and feb_side.after and mar_side.before and mar_side.end == 1.0,
		"off-cycle secondary uses the centers of its opening and closing update cells")
	_check(mar_side.label_top == Layout.CONTENT_HEIGHT - 2
		and mar_side.height == Layout.SECONDARY_BAR_HEIGHT and combined.height > feb_side.height,
		"one cross-month secondary fills the reserved track while keeping one-pixel gutters")
	_check(mar_side.label_top == Layout.CONTENT_HEIGHT - 2 and Layout.SECONDARY_LABEL_HEIGHT == 12
		and Layout.SECONDARY_FONT_SIZE == 10,
		"secondary labels are taller than their track and remain foreground text")
	var feb_secondary := blocks.filter(func(block: Dictionary) -> bool:
		return block.pools[0].tier == "secondary" and block.start < 6.0 and block.end > 4.0
	)
	_check(feb_secondary.size() == 1 and feb_secondary[0].pools.size() == 1
		and feb_secondary[0].end == 6.0 and feb_secondary[0].start == 5.0,
		"a secondary pool extends through the shared slot on the single reserved track")
	var dense: Array = []
	for number in 4:
		dense.append(_test_pool("dense-%d" % number, "2026-04-22", "2026-04-27",
			"secondary", [{"type": "S", "character": "凛世"}]))
	var april := Layout.month_number("2026-04")
	var dense_blocks := Layout.month_blocks(Layout.calendar(dense, april, april)[april])
	var dense_secondary := dense_blocks.filter(func(block: Dictionary) -> bool:
		return block.pools[0].tier == "secondary" and block.start < 6.0 and block.end > 4.0
	)
	var dense_height := 0
	for block: Dictionary in dense_secondary:
		dense_height += block.height
	_check(dense_secondary.size() == 1 and dense_height == Layout.SECONDARY_SLOT_HEIGHT - 2
		and dense_secondary[0].pools.size() == 4 and is_equal_approx(dense_secondary[0].start, 4.55) and is_equal_approx(dense_secondary[0].end, 5.45),
		"multiple overlapping secondary pools share one fixed track and cell")
	var grouped_main := pools.duplicate()
	grouped_main.append(_test_pool("main-overlap", "2026-02-25", "2026-03-10",
		"main", [{"type": "P", "character": "凛世"}]))
	var grouped_parts := Layout.month_blocks(Layout.calendar(grouped_main, feb, feb, updates)[feb])
	var shared_main: Dictionary = grouped_parts.filter(func(block: Dictionary) -> bool:
		return block.pools.size() > 1 and block.start < 6.0 and block.end > 4.0
	)[0]
	_check(shared_main.pools.size() == 2 and shared_main.height == Layout.CONTENT_HEIGHT,
		"overlapping main pools cohabit one primary cell")
	_check(Layout.boundary("2024-02-29", true, [{"date": "2024-02-29", "month": "2024-03", "slot": "early"}]) == (Layout.month_number("2024-02") + 1) * Layout.SLOTS,
		"leap-day end aligns to the month boundary")

	var viewer := Viewer.instantiate()
	viewer.theme = ThemeFactory.create()
	var database_path := "res://logs/catalog_test_%d.sqlite3" % OS.get_process_id()
	viewer.database_path = "res://logs"
	root.add_child(viewer)
	await _wait(viewer)
	viewer._filter_pools()
	_check(not viewer._loaded and viewer._pools.is_empty() and viewer._rows.is_empty()
		and viewer._calendar_status.text == "资料库读取失败。", "a database read failure leaves the calendar empty")
	viewer._backend.database_path = database_path
	viewer._load_records()
	await _wait(viewer)
	_check(viewer._loaded and viewer._pools.is_empty() and viewer._rows.is_empty()
		and viewer._calendar_updates.is_empty() and viewer._calendar_status.text == "资料库暂无卡池",
		"retry opens the empty database and shows its empty state")
	if not viewer._loaded:
		print(viewer._catalog_status.text)
		quit(1)
		return
	var tab_titles := PackedStringArray()
	for index in viewer._tabs.get_tab_count():
		tab_titles.append(viewer._tabs.get_tab_title(index))
	_check(tab_titles == PackedStringArray(["卡池日历", "卡牌资料", "活动资料", "联动素材"])
		and viewer._tabs.current_tab == 0, "calendar is the first tab with separate extension modules")
	_check(viewer._tabs.get_theme_stylebox("tab_unselected").bg_color == ThemeFactory.SOFT
		and viewer._tabs.get_theme_stylebox("panel").bg_color == Color.WHITE,
		"Catalog tabs use the light application theme instead of the native dark tab fill")
	viewer._tabs.current_tab = 1
	await process_frame
	_check(viewer._update_button.visible, "global update remains available on other tabs")
	viewer._tabs.current_tab = 0
	viewer._on_backend("list", {"ok": true, "records": {
		"pool": pools, "calendar_update": updates, "card": [], "event": [], "asset": [],
	}})
	viewer._jump_to(feb)
	await process_frame
	await process_frame
	await process_frame
	_check(viewer._visible.size() == 4 and viewer._visible.all(func(pool: Dictionary) -> bool: return pool.id != "asmr"),
		"filter-only ASMR pool stays out of the unfiltered calendar")
	_check(viewer._rows.has(feb) and is_equal_approx(viewer._rows[feb].size.y, Layout.ROW_HEIGHT), "rendered rows have fixed height")
	var feb_timeline: Control = viewer._rows[feb].get_child(0)
	var primary_titles: Array = feb_timeline.get_children().filter(func(child: Node) -> bool:
		return child is Control and child.name.begins_with("PoolTitle-main-")
	)
	var primary_style: StyleBox = viewer._rows[feb]._buttons[0].get_theme_stylebox("normal")
	_check(primary_titles.size() == 3 and primary_titles.all(func(label: Control) -> bool:
		return (label.offset_top == (Layout.CONTENT_HEIGHT - Layout.MAIN_TITLE_HEIGHT) / 2.0
			and label.offset_bottom == (Layout.CONTENT_HEIGHT + Layout.MAIN_TITLE_HEIGHT) / 2.0)
		) and primary_style.get_border_width(SIDE_LEFT) == 1
		and viewer._rows[feb]._buttons.all(func(button: Button) -> bool: return button.text.is_empty()),
		"primary titles keep one fixed foreground label above visible outlines")
	await _capture(root, "catalog-test-calendar.png")
	viewer._mode.select(1)
	viewer._mode.item_selected.emit(1)
	await process_frame
	await process_frame
	_check(viewer._visible.size() == 3 and viewer._rows[feb]._buttons[1].size.y == Layout.CONTENT_HEIGHT,
		"P-only filter hides S-only pools and the primary regains the full slot")
	viewer._mode.select(2)
	viewer._selected_tags.clear()
	viewer._selected_tags.append("限定")
	viewer._select_character("真乃")
	_check(viewer._visible.size() == 1 and viewer._visible[0].id == "secondary", "P/S, character, and tag filters intersect")
	viewer._mode.select(0)
	viewer._selected_tags.clear()
	viewer._selected_tags.append("ASMR")
	viewer._select_character("")
	await process_frame
	await process_frame
	var asmr_month := Layout.month_number("2026-05")
	var asmr_projection := Layout.calendar(viewer._calendar_pools, asmr_month, asmr_month)
	_check(viewer._visible.size() == 1 and viewer._visible[0].id == "asmr"
		and viewer._calendar_pools[0].tier == "main" and viewer._calendar_pools[0].detail_tier == "secondary"
		and asmr_projection.size() == 1 and asmr_projection.has(asmr_month),
		"ASMR filtering replaces every normal pool with Kiriko in the May main cell")
	viewer._select_blocks(viewer._calendar_pools)
	var detail_text := ""
	for label: RichTextLabel in viewer._detail_rows.find_children("*", "RichTextLabel", true, false):
		detail_text += label.get_parsed_text()
	_check(detail_text.contains("次级池") and detail_text.contains("霧子"),
		"filtered main-cell display retains the source pool tier and character in details")
	await _capture(root, "catalog-test-asmr-filter.png")

	root.size = Vector2i(760, 540)
	await process_frame
	await process_frame
	viewer._update_button.pressed.emit()
	var dialog: ConfirmationDialog = viewer._update
	_check(dialog.visible, "global update is reachable through its button")
	_check(dialog.size.x <= root.size.x and dialog.size.y <= root.size.y, "global update fits the minimum Catalog window")
	dialog.hide()
	root.size = Vector2i(1000, 750)
	await process_frame
	await process_frame
	viewer._update_button.pressed.emit()
	var batch := FileAccess.get_file_as_string("res://sc_catalog/update-example.json")
	viewer._update.editor.text = batch
	viewer._update._preview.pressed.emit()
	await _wait(viewer)
	_check(not dialog.get_ok_button().disabled and viewer._update._result_rows.size() == 5,
		"mixed batch previews five additions and enables commit")
	await _capture(dialog, "catalog-update.png")
	viewer._update.editor.insert_text_at_caret(" ")
	await process_frame
	_check(dialog.get_ok_button().disabled, "editing input invalidates approval to commit")
	viewer._update.editor.text = batch
	viewer._update._preview.pressed.emit()
	await _wait(viewer)
	dialog.confirmed.emit()
	await _wait(viewer)
	_check(viewer._pools.size() == 1 and viewer._pools[0].id == "example-pool"
		and viewer._records.get("card", []).size() == 1 and viewer._records.get("event", []).size() == 1
		and viewer._records.get("asset", []).size() == 1
		and viewer._calendar_updates.size() == 1
		and viewer._calendar_updates[0].date == "2026-02-21"
		and viewer._tab_counts.event.text == "资料库　1 条"
		and viewer._tab_counts.asset.text == "资料库　1 条", "commit persists all four content kinds plus the update timeline")
	viewer._update._preview.pressed.emit()
	await _wait(viewer)
	_check(dialog.get_ok_button().disabled and viewer._update._result_rows.size() == 5
		and viewer._update._result_rows[0].status == "skip", "repeated batch is skipped")
	viewer.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(database_path))
	await _check_launcher()
	quit(1 if _failures else 0)

func _test_pool(id: String, start: String, end: String, tier: String, entries: Array,
		tags: Array = [], filter_only := false) -> Dictionary:
	return {
		"id": id, "title": id, "start": start, "end": end, "tier": tier,
		"entries": entries, "tags": tags, "filter_only": filter_only,
		"sources": [{"label": "Test", "reference": id}],
	}

func _check_launcher() -> void:
	var launcher := Launcher.instantiate()
	var settings := "res://logs/catalog_window_test_%d.cfg" % OS.get_process_id()
	launcher.tool_windows.settings_path = settings
	root.add_child(launcher)
	await process_frame
	launcher._buttons.catalog.pressed.emit()
	await process_frame
	var window: Window = launcher.tool_windows.windows.get(&"catalog")
	_check(window != null and window.get_child(0).name == "CatalogViewer", "launcher opens the Catalog scene in its tool window")
	if window != null:
		launcher._buttons.catalog.pressed.emit()
		_check(window == launcher.tool_windows.windows.catalog, "repeat launch reuses the Catalog window")
		window.close_requested.emit()
	launcher.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(settings))

func _wait(viewer: Control) -> void:
	var deadline := Time.get_ticks_msec() + 8000
	while viewer._backend._thread != null and Time.get_ticks_msec() < deadline:
		await process_frame
	_check(viewer._backend._thread == null, "backend request returned")

func _capture(window: Window, file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	var image := window.get_texture().get_image()
	_check(image.save_png("res://logs/" + file) == OK, "saved " + file)
