extends Node
const Placement := preload("res://app/window_placement.gd")
## Owns native window lifetimes only. Playback state stays inside each viewer.
signal tools_changed()
signal open_failed(message: String)
var windows: Dictionary = {}
var settings_path := "user://tool_windows.cfg"
var _settings := ConfigFile.new()
var _opening: Dictionary = {}
var _normal_rects: Dictionary = {}
var _areas: Array[Rect2i] = []
var _elapsed := 0.0

func _ready() -> void:
	_settings.load(settings_path)
	_areas = Placement.usable_screens()
	get_window().close_requested.connect(_save_all)

func _process(delta: float) -> void:
	_elapsed += delta
	if _elapsed < 0.5:
		return
	_elapsed = 0.0
	var areas := Placement.usable_screens()
	var changed := areas != _areas
	_areas = areas
	for id in windows:
		var window: Window = windows[id]
		if changed and not _opening.has(id):
			correct_window(window)
		_remember(id, window)

func _main_screen() -> int:
	return clampi(get_window().current_screen, 0, _areas.size() - 1)

func _outer(window: Window) -> Rect2i:
	return Rect2i(window.get_position_with_decorations(), window.get_size_with_decorations())

func _remember(id: StringName, window: Window) -> void:
	if not _opening.has(id) and window.visible and window.is_inside_tree() and window.mode == Window.MODE_WINDOWED:
		_normal_rects[id] = _outer(window)

func _save_all() -> void:
	for id in windows:
		_remember(id, windows[id])
	for id in _normal_rects:
		_settings.set_value(str(id), "rect", _normal_rects[id])
	if not _normal_rects.is_empty():
		var error := _settings.save(settings_path)
		if error != OK:
			open_failed.emit("窗口位置保存失败：" + error_string(error))

func _exit_tree() -> void:
	_save_all()

func open_tool(tool: Dictionary) -> Window:
	var id: StringName = tool.id
	if str(tool.scene).is_empty():
		return null
	if windows.has(id) and is_instance_valid(windows[id]):
		var existing: Window = windows[id]
		if existing.mode == Window.MODE_MINIMIZED:
			existing.mode = Window.MODE_WINDOWED
		existing.show()
		existing.grab_focus()
		return existing
	var scene := load(str(tool.scene)) as PackedScene
	if scene == null:
		open_failed.emit("无法打开工具：" + str(tool.title))
		return null
	var window := Window.new()
	window.name = str(id) + "Window"
	window.title = str(tool.title) + " · SC Tools"
	window.size = tool.get("size", Vector2i(1200, 800))
	window.min_size = tool.get("min_size", Vector2i(900, 640) if id == &"story" else Vector2i(640, 480))
	window.transient = false
	window.exclusive = false
	window.visible = false
	window.initial_position = Window.WINDOW_INITIAL_POSITION_ABSOLUTE
	window.set_meta("tool_host", self)
	window.set_meta("tool_id", id)
	window.set_meta("preferred_min_size", window.min_size)
	# Do not inherit launcher-specific overrides through the native window.
	window.theme = preload("res://app/tool_theme.gd").create()
	window.close_requested.connect(close_tool.bind(id))
	add_child(window)
	windows[id] = window
	_opening[id] = true
	_areas = Placement.usable_screens()
	# Hidden native windows do not report decorations. Borrow the main window's
	# current frame metrics for a safe first placement, then verify after show.
	var frame := get_window().get_size_with_decorations() - get_window().size
	var inset := get_window().position - get_window().get_position_with_decorations()
	var initial := Placement.centered(window.size + frame, _areas[_main_screen()], windows.size() - 1)
	var saved: Variant = _settings.get_value(str(id), "rect", Rect2i())
	if saved is Rect2i and saved.size.x > 0 and saved.size.y > 0:
		var saved_screen := Placement.screen_for(saved, _areas)
		if saved_screen >= 0:
			initial = Placement.fit(saved, _areas[saved_screen])
	window.min_size = window.min_size.min((initial.size - frame).max(Vector2i.ONE))
	window.size = (initial.size - frame).max(Vector2i.ONE)
	window.position = initial.position + inset
	window.add_child(scene.instantiate())
	window.show()
	_finish_open.call_deferred(id)
	window.grab_focus()
	tools_changed.emit()
	return window

func close_tool(id: StringName) -> void:
	if not windows.has(id):
		return
	var window: Window = windows[id]
	_remember(id, window)
	_save_all()
	windows.erase(id)
	_opening.erase(id)
	# Detach now so audio, scans and HTTP work stop before another instance opens.
	remove_child(window)
	window.queue_free()
	tools_changed.emit()

func _finish_open(id: StringName) -> void:
	if not windows.has(id):
		return
	var window: Window = windows[id]
	_opening.erase(id)
	correct_window(window)
	_remember(id, window)

func _apply_rect(window: Window, desired: Rect2i, screen: int) -> void:
	var frame := window.get_size_with_decorations() - window.size
	var inset := window.position - window.get_position_with_decorations()
	var fitted := Placement.fit(desired, _areas[screen])
	var available := (Placement.fit(Rect2i(_areas[screen].position, _areas[screen].size), _areas[screen]).size - frame).max(Vector2i.ONE)
	var preferred: Vector2i = window.get_meta("preferred_min_size", Vector2i(640, 480))
	window.min_size = preferred.min(available)
	window.size = (fitted.size - frame).max(window.min_size)
	# Actual size can be increased by minimum constraints; fit it once more.
	fitted = Placement.fit(Rect2i(fitted.position, window.size + frame), _areas[screen])
	window.position = fitted.position + inset

func correct_window(window: Window) -> void:
	if window.mode != Window.MODE_WINDOWED or not window.visible:
		return
	var rect := _outer(window)
	var screen := Placement.screen_for(rect, _areas)
	if screen < 0:
		screen = _main_screen()
		rect = Placement.centered(rect.size, _areas[screen])
	_apply_rect(window, rect, screen)

func request_size(window: Window, desired_size: Vector2i) -> void:
	var id: StringName = window.get_meta("tool_id", &"")
	# The viewer's initial default must not overwrite restored user geometry.
	if _opening.has(id):
		return
	if window.mode != Window.MODE_WINDOWED:
		window.mode = Window.MODE_WINDOWED
	var previous := _outer(window)
	var frame := previous.size - window.size
	var size_with_frame := desired_size + frame
	var desired := Rect2i(previous.position + (previous.size - size_with_frame) / 2, size_with_frame)
	var screen := Placement.screen_for(previous, _areas)
	_apply_rect(window, desired, screen if screen >= 0 else _main_screen())
	_remember(id, window)
