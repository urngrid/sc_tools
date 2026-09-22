extends PanelContainer
const UI := preload("res://app/tool_theme.gd")
## Deliberately independent of the player dependencies so the escape route can
## still work when the main scene script fails to compile or initialize.
var _info := Label.new()
var _details := RichTextLabel.new()
var _dragging := false
var _drag_origin := Vector2.ZERO
var _expanded := true
var _elapsed := 0.0

func _ready() -> void:
	theme = UI.create()
	position = Vector2(18,18)
	size = Vector2(355,210)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var style := StyleBoxFlat.new()
	style.bg_color = Color("faf9fcf5")
	style.border_color = UI.LINE
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 10
	style.content_margin_right = 10
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	add_theme_stylebox_override("panel", style)
	add_theme_font_size_override("font_size", 14)
	var column := VBoxContainer.new()
	add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var title := Label.new()
	title.text = "DEBUG · Story Viewer  ⋮⋮"
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.mouse_filter = Control.MOUSE_FILTER_STOP
	title.gui_input.connect(_drag)
	header.add_child(title)
	var collapse := Button.new()
	collapse.text = "−"
	collapse.pressed.connect(func() -> void:
		_expanded = not _expanded
		_info.visible = _expanded
		_details.visible = _expanded
		collapse.text = "−" if _expanded else "+"
		size.y = 0)
	header.add_child(collapse)
	var back := Button.new()
	back.text = "返回上级"
	back.pressed.connect(_back)
	column.add_child(back)
	_info.text = "初始化中…"
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size.x = 320
	column.add_child(_info)
	_details.custom_minimum_size = Vector2(320,90)
	_details.bbcode_enabled = false
	_details.scroll_following = true
	column.add_child(_details)

func _process(delta: float) -> void:
	_elapsed += delta
	var viewer := get_parent().get_parent()
	if viewer.has_method("debug_snapshot"):
		var snapshot: Dictionary = viewer.debug_snapshot()
		_info.text = str(snapshot.get("state", ""))
		_details.text = str(snapshot.get("details", ""))
	elif _elapsed > 2:
		_info.text = "播放器初始化失败：根脚本未就绪。\n请查看 Godot Debugger 的首条脚本错误。"
	var viewport_size := get_viewport_rect().size
	position.x = clampf(position.x, 0, maxf(0,viewport_size.x - size.x))
	position.y = clampf(position.y, 0, maxf(0,viewport_size.y - size.y))

func _drag(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		_dragging = event.pressed
		_drag_origin = get_global_mouse_position() - position
	elif event is InputEventMouseMotion and _dragging:
		position = get_global_mouse_position() - _drag_origin

func _back() -> void:
	var viewer := get_parent().get_parent()
	if viewer.has_method("debug_back"):
		viewer.debug_back()
	else:
		get_window().close_requested.emit()
