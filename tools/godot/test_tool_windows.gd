extends SceneTree
var failures := 0
var checks := 0
const Placement := preload("res://app/window_placement.gd")

func fits(window: Window) -> bool:
	var outer := Rect2i(window.get_position_with_decorations(), window.get_size_with_decorations())
	var usable := DisplayServer.screen_get_usable_rect(window.current_screen)
	return usable.grow(-Placement.MARGIN + 1).encloses(outer)

func _initialize() -> void:
	call_deferred("_run")

func check(condition: bool, message: String) -> void:
	checks += 1
	if not condition:
		failures += 1
	print("PASS " if condition else "FAIL ", message)

func capture(window: Window, file: String) -> void:
	if DisplayServer.get_name() == "headless":
		return
	await RenderingServer.frame_post_draw
	window.get_texture().get_image().save_png("res://logs/" + file)

func _run() -> void:
	root.size = Vector2i(960, 680)
	var launcher = load("res://app/launcher.tscn").instantiate()
	launcher.tool_windows.settings_path = "res://logs/window_test_%d.cfg" % OS.get_process_id()
	root.add_child(launcher)
	await process_frame
	await capture(root, "launcher.png")
	check(launcher._buttons.size() == 6, "three tools and three reserved entries")
	check(not launcher._buttons.catalog.disabled and launcher._buttons.reserved_2.disabled, "Catalog is enabled and reserved entries are disabled")
	var original_size := root.size
	launcher._buttons.spine.pressed.emit()
	await process_frame
	await process_frame
	var spine_window: Window = launcher.tool_windows.windows.spine
	var spine = spine_window.get_child(0)
	check(spine_window.get_window_id() != root.get_window_id(), "Spine has a separate native window")
	check(spine.spine_node != null and spine.spine_load_errors.is_empty(), "original Spine asset loads")
	check(fits(spine_window), "Spine title bar and outer border are on screen")
	await capture(spine_window, "spine_viewer.png")
	launcher._buttons.story.pressed.emit()
	await process_frame
	var story_window: Window = launcher.tool_windows.windows.story
	var story = story_window.get_child(0)
	check(story_window.get_window_id() != spine_window.get_window_id(), "Story has a separate native window")
	check(story.initialization_phase == "就绪" and story.selector.visible, "original Story selector initializes")
	await process_frame
	check(fits(story_window), "Story title bar and outer border are on screen")
	check(root.size == original_size and launcher.visible, "launcher stays open at its original size")
	check(story.assets.resolver != root.get_node("ExternalAssetResolver"), "Story owns an independent asset resolver")
	var story_size := story_window.size
	spine.orientation_toggle_button.pressed.emit()
	await process_frame
	check(root.size == original_size and story_window.size == story_size, "Spine orientation changes only its own window")
	if DisplayServer.get_name() != "headless":
		check(spine_window.size.x <= 760 and spine_window.size.y <= 980 and fits(spine_window), "Spine portrait is bounded by usable screen space")
	launcher._buttons.story.pressed.emit()
	check(launcher.tool_windows.windows.size() == 2 and launcher.tool_windows.windows.story == story_window, "repeat launch focuses the existing tool")
	var previous_position := story_window.position
	launcher._buttons.story.pressed.emit()
	check(story_window.position == previous_position, "repeat launch preserves window placement")
	await capture(story_window, "story_selector.png")
	story.open_story("produce_events/202100711.json")
	story.translation.cancel()
	story.runner.seek_to_track(21)
	story.runner.step(0)
	await process_frame
	check(story.stage.actors.has("madoka"), "Story playback loads its own character")
	check(spine.spine_node != null, "Spine stays alive during Story playback")
	await capture(story_window, "story_playback.png")
	story.debug_back()
	check(story.selector.visible and story.stage.actors.is_empty(), "Story internal back returns to selector and releases actors")
	story.debug_back()
	await process_frame
	check(not launcher.tool_windows.windows.has(&"story") and launcher.tool_windows.windows.has(&"spine"), "Story top-level back closes only Story")
	launcher._buttons.story.pressed.emit()
	await process_frame
	story_window = launcher.tool_windows.windows.story
	check(story_window.get_child(0).selector.visible, "Story reopens cleanly")
	spine._go_back()
	await process_frame
	check(not launcher.tool_windows.windows.has(&"spine") and is_instance_valid(story_window), "Spine back closes only Spine")
	story_window.close_requested.emit()
	await process_frame
	check(launcher.tool_windows.windows.is_empty(), "native close clears the window registry")
	launcher._buttons.spine.pressed.emit()
	await process_frame
	await process_frame
	check(launcher.tool_windows.windows.spine.get_child(0).spine_node != null, "Spine reopens cleanly")
	launcher.tool_windows.windows.spine.close_requested.emit()
	await process_frame
	launcher.queue_free()
	await process_frame
	await process_frame
	print("WINDOW TESTS: %d PASS / %d FAIL" % [checks - failures, failures])
	quit(1 if failures else 0)
