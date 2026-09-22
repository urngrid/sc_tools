extends SceneTree
const Placement := preload("res://app/window_placement.gd")
const UI := preload("res://app/tool_theme.gd")
var failures := 0
var checks := 0

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print("PASS " if condition else "FAIL ", label)

func luminance(color: Color) -> float:
	var linear := color.srgb_to_linear()
	return linear.r * 0.2126 + linear.g * 0.7152 + linear.b * 0.0722

func _run() -> void:
	var areas: Array[Rect2i] = [Rect2i(-1920, 0, 1920, 1040), Rect2i(0, 40, 1440, 860)]
	var centered := Placement.centered(Vector2i(1000, 700), areas[0])
	check(centered.position.x < 0 and areas[0].grow(-24).encloses(centered), "negative-coordinate monitor centers correctly")
	check(centered.get_center() == areas[0].get_center(), "first window centers in usable area")
	var cascade := Placement.centered(Vector2i(1000, 700), areas[0], 1)
	check(cascade.position - centered.position == Vector2i(32, 32), "new tool cascades by 32 pixels")
	var oversized := Placement.fit(Rect2i(-200, -200, 3000, 2000), areas[1])
	check(areas[1].grow(-24).encloses(oversized), "oversized window clears top taskbar and all screen edges")
	check(Placement.screen_for(Rect2i(4000, 0, 800, 600), areas) == -1, "disconnected monitor position is rejected")
	check(Placement.screen_for(centered, areas) == 0, "saved position selects the correct monitor")
	var tiny := Rect2i(0, 0, 480, 320)
	check(tiny.encloses(Placement.fit(Rect2i(0, 0, 1280, 900), tiny)), "small displays do not overflow")
	var theme := UI.create()
	for key in ["font_hovered_color", "font_hovered_selected_color", "font_hovered_dimmed_color"]:
		var color := theme.get_color(key, "Tree")
		var contrast := (luminance(UI.SELECTED) + 0.05) / (luminance(color) + 0.05)
		check(contrast >= 4.5, "readable Tree text contrast: " + key)
	var manager = load("res://app/tool_windows.gd").new()
	manager.settings_path = "res://logs/placement_test_%d.cfg" % OS.get_process_id()
	root.add_child(manager)
	root.size = Vector2i(960, 680)
	var tool := {"id": &"spine", "title":"Placement test", "scene":"res://game/scenes/spine_viewer.tscn", "size":Vector2i(1320, 820)}
	var window: Window = manager.open_tool(tool)
	await process_frame
	await process_frame
	var before := manager._outer(window) as Rect2i
	check(DisplayServer.screen_get_usable_rect(window.current_screen).grow(-23).encloses(before), "live native frame is fully visible")
	# Move and resize to a safe user-chosen position, then persist on close.
	manager.request_size(window, Vector2i(700, 600))
	window.position += Vector2i(35, 12)
	manager.correct_window(window)
	var saved := manager._outer(window) as Rect2i
	manager.close_tool(&"spine")
	await process_frame
	var config := ConfigFile.new()
	check(config.load(manager.settings_path) == OK and config.get_value("spine", "rect") == saved, "window position and size are saved to disk")
	var settings_path: String = manager.settings_path
	manager.queue_free()
	await process_frame
	manager = load("res://app/tool_windows.gd").new()
	manager.settings_path = settings_path
	root.add_child(manager)
	window = manager.open_tool(tool)
	await process_frame
	await process_frame
	check(manager._outer(window) == saved, "new manager restores geometry; Spine startup does not overwrite it")
	var current := manager._outer(window) as Rect2i
	manager.open_tool(tool)
	check(manager._outer(window) == current, "focusing an existing window does not reposition it")
	manager.request_size(window, Vector2i(720, 620))
	var resized := manager._outer(window) as Rect2i
	check((resized.get_center() - current.get_center()).length() <= 1.5, "orientation resize preserves center when there is room")
	window.position = Vector2i(-100000, -100000)
	manager.correct_window(window)
	check(DisplayServer.screen_get_usable_rect(window.current_screen).encloses(manager._outer(window)), "offscreen live window returns to the main screen")
	manager.close_tool(&"spine")
	await process_frame
	manager.queue_free()
	await process_frame
	# Actual hover input and screenshot for the previously washed-out Tree titles.
	root.theme = theme
	var fill := ColorRect.new()
	fill.color = UI.PAPER
	fill.size = Vector2(root.size)
	root.add_child(fill)
	var tree := Tree.new()
	tree.position = Vector2(32, 32)
	tree.size = Vector2(850, 500)
	tree.hide_root = true
	tree.column_titles_visible = true
	tree.set_column_title(0, "剧情标题")
	root.add_child(tree)
	var top := tree.create_item()
	var row := tree.create_item(top)
	row.set_text(0, "Produce 卡剧情 · 悬停时保持深紫文字")
	var selected := tree.create_item(top)
	selected.set_text(0, "Support 卡剧情 · 选中后悬停")
	await process_frame
	var mouse := InputEventMouseMotion.new()
	mouse.position = tree.position + tree.get_item_area_rect(row).get_center()
	root.push_input(mouse)
	await process_frame
	check(tree.get_item_at_position(mouse.position - tree.position) == row, "native Tree receives hover over title text")
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://logs/title_hover.png")
	selected.select(0)
	mouse.position = tree.position + tree.get_item_area_rect(selected).get_center()
	root.push_input(mouse)
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png("res://logs/title_hover_selected.png")
	check(tree.get_selected() == selected, "selected-hover state remains selected")
	tree.queue_free()
	fill.queue_free()
	await process_frame
	print("PLACEMENT & HOVER: %d PASS / %d FAIL" % [checks - failures, failures])
	quit(1 if failures else 0)
