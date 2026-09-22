extends Control
const Catalog := preload("res://app/tool_catalog.gd")
const Windows := preload("res://app/tool_windows.gd")
const UI := preload("res://app/tool_theme.gd")
const INK := UI.INK
const MUTED := UI.MUTED
const ACCENT := UI.ACCENT
var tool_windows := Windows.new()
var _buttons: Dictionary = {}
var _status: Label

func _ready() -> void:
	theme = UI.create()
	get_window().min_size = Vector2i(800, 620)
	get_viewport().gui_embed_subwindows = false
	add_child(tool_windows)
	_build_ui()
	tool_windows.tools_changed.connect(_update_status)
	tool_windows.open_failed.connect(func(message: String) -> void: _status.text = message)
	_update_status()

func _label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	if font_size >= 22:
		label.add_theme_font_override("font", UI.HeadingFont)
	return label

func _box(color: Color, border: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = border
	box.set_border_width_all(1)
	box.set_corner_radius_all(12)
	box.content_margin_left = 22
	box.content_margin_right = 22
	box.content_margin_top = 20
	box.content_margin_bottom = 20
	return box

func _build_ui() -> void:
	var background := ColorRect.new()
	background.color = UI.PAPER
	background.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(background)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for edge in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + edge, 36)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 18)
	margin.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var brand := _label("SC / TOOLS", 16, ACCENT)
	brand.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(brand)
	header.add_child(_label("工作台  /  01", 14, MUTED))
	column.add_child(_label("选择一个工具", 32, INK))
	column.add_child(_label("每个工具都会在独立窗口中打开，可同时使用。", 16, MUTED))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	column.add_child(grid)
	for index in Catalog.TOOLS.size():
		_add_card(grid, Catalog.TOOLS[index], index)
	_status = _label("", 14, MUTED)
	column.add_child(_status)

func _add_card(grid: GridContainer, tool: Dictionary, index: int) -> void:
	var enabled := not str(tool.scene).is_empty()
	var card := PanelContainer.new()
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card.size_flags_vertical = Control.SIZE_EXPAND_FILL
	card.add_theme_stylebox_override("panel", _box(Color.WHITE if enabled else UI.SOFT, UI.LINE))
	grid.add_child(card)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	card.add_child(column)
	column.add_child(_label("%02d  /  %s" % [index + 1, tool.subtitle], 13, ACCENT if enabled else MUTED))
	column.add_child(_label(tool.title, 22, INK if enabled else MUTED))
	var description := _label(tool.description, 14, MUTED)
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(description)
	var button := Button.new()
	button.custom_minimum_size.y = 38
	button.disabled = not enabled
	button.text = "打开工具  ↗" if enabled else "即将加入"
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND if enabled else Control.CURSOR_ARROW
	button.add_theme_font_size_override("font_size", 15)
	button.add_theme_color_override("font_color", Color.WHITE)
	button.add_theme_color_override("font_hover_color", Color.WHITE)
	button.add_theme_color_override("font_pressed_color", Color.WHITE)
	button.add_theme_color_override("font_disabled_color", MUTED)
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		var color := UI.SOFT if state == "disabled" else ACCENT
		if state == "hover":
			color = Color("c16ba1")
		var style := _box(color, UI.LINE if state == "focus" else color)
		style.content_margin_top = 6
		style.content_margin_bottom = 6
		button.add_theme_stylebox_override(state, style)
	button.pressed.connect(func() -> void: tool_windows.open_tool(tool))
	column.add_child(button)
	_buttons[tool.id] = button

func _update_status() -> void:
	_status.text = "2 个可用工具 · 4 个预留位置" if tool_windows.windows.is_empty() else "已打开 %d 个工具窗口 · 关闭工具窗口即可结束该工具" % tool_windows.windows.size()
	for tool in Catalog.TOOLS:
		if not str(tool.scene).is_empty():
			_buttons[tool.id].text = "切换到窗口  ↗" if tool_windows.windows.has(tool.id) else "打开工具  ↗"
