extends Window

signal partner_pressed(enza_id: String)

const ToolTheme := preload("res://app/tool_theme.gd")
const MARGIN := 16

var _aspect := AspectRatioContainer.new()
var _pictures := BoxContainer.new()
var _first := TextureRect.new()
var _second := TextureRect.new()
var _partner := Button.new()
var _partner_id := ""

func _ready() -> void:
	title = "Fes 同主题卡面"
	transient = true
	exclusive = true
	unresizable = true
	close_requested.connect(_close)
	visibility_changed.connect(func() -> void:
		if not visible:
			_first.texture = null
			_second.texture = null
	)

	var frame := PanelContainer.new()
	add_child(frame)
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var style := ToolTheme.panel(ToolTheme.PAPER, 0)
	for side: String in ["left", "right", "top", "bottom"]:
		style.set("content_margin_" + side, MARGIN)
	frame.add_theme_stylebox_override("panel", style)

	var layout := VBoxContainer.new()
	layout.add_theme_constant_override("separation", 12)
	frame.add_child(layout)
	_aspect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	layout.add_child(_aspect)
	_pictures.add_theme_constant_override("separation", 0)
	_aspect.add_child(_pictures)
	for picture: TextureRect in [_first, _second]:
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_SCALE
		picture.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		picture.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		picture.size_flags_vertical = Control.SIZE_EXPAND_FILL
		picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_pictures.add_child(picture)

	var actions := HBoxContainer.new()
	layout.add_child(actions)
	var close := Button.new()
	close.text = "关闭"
	close.pressed.connect(_close)
	_partner.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_partner.clip_text = true
	_partner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_partner.pressed.connect(func() -> void:
		_close()
		partner_pressed.emit(_partner_id)
	)
	actions.add_child(_partner)
	actions.add_child(close)

func show_pair(first: Texture2D, second: Texture2D, vertical: bool, partner_id: String, partner_title: String) -> void:
	_first.texture = first
	_second.texture = second
	_pictures.vertical = vertical
	var first_ratio := float(first.get_width()) / first.get_height()
	var second_ratio := float(second.get_width()) / second.get_height()
	if vertical:
		_first.size_flags_stretch_ratio = 1.0 / first_ratio
		_second.size_flags_stretch_ratio = 1.0 / second_ratio
		_aspect.ratio = 1.0 / (1.0 / first_ratio + 1.0 / second_ratio)
	else:
		_first.size_flags_stretch_ratio = first_ratio
		_second.size_flags_stretch_ratio = second_ratio
		_aspect.ratio = first_ratio + second_ratio
	_partner_id = partner_id
	_partner.text = "跳转到 %s" % partner_title
	_partner.tooltip_text = _partner.text

	var parent_window := get_parent().get_window()
	var usable := DisplayServer.screen_get_usable_rect(parent_window.current_screen)
	var available := parent_window.size if parent_window.gui_embed_subwindows else usable.size
	var max_width := roundi(available.x * 0.92)
	var max_height := roundi(available.y * 0.82)
	var footer := _partner.get_combined_minimum_size().y + MARGIN * 2 + 12
	var natural_width := mini(first.get_width(), second.get_width()) if vertical else first.get_width() + second.get_width()
	var width := mini(max_width, natural_width + MARGIN * 2)
	width = mini(width, maxi(1, floori((max_height - footer) * _aspect.ratio) + MARGIN * 2))
	var height := ceili((width - MARGIN * 2) / _aspect.ratio + footer)
	var dimensions := Vector2i(width, height)
	if parent_window.gui_embed_subwindows:
		popup(Rect2i((available - dimensions) / 2, dimensions))
	else:
		# Center on the parent window, with the entire preview visible on its screen.
		var position_on_screen := parent_window.position + (parent_window.size - dimensions) / 2
		position_on_screen = position_on_screen.clamp(usable.position, usable.end - dimensions)
		popup(Rect2i(position_on_screen, dimensions))
	_partner.grab_focus()

func _input(event: InputEvent) -> void:
	if visible and event.is_action_pressed("ui_cancel"):
		set_input_as_handled()
		_close()

func _close() -> void:
	hide()
