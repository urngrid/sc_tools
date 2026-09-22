extends RefCounted
## Shared visual tokens; this resource contains no tool or playback state.
const PAPER := Color("faf9fc")
const INK := Color("514957")
const MUTED := Color("8a8093")
const LINE := Color("d5ccdD")
const SOFT := Color("f2eef5")
const ACCENT := Color("ae578f")
const SELECTED := Color("f4dfed")
const HOVER_INK := Color("62354f")
const HeadingFont := preload("res://app/fonts/FZFWQingYinTiJWE.TTF")

static func body_font() -> Font:
	var font := SystemFont.new()
	font.font_names = PackedStringArray(["Microsoft YaHei UI", "Microsoft YaHei", "SimHei", "Noto Sans CJK SC"])
	return font

static func panel(color: Color = Color.WHITE, radius: int = 10, border: Color = LINE) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = 14
	style.content_margin_right = 14
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	return style

static func create() -> Theme:
	var result := Theme.new()
	result.default_font = body_font()
	result.default_font_size = 16
	for type in ["Label", "Button", "CheckBox", "CheckButton", "OptionButton", "LineEdit", "TextEdit", "Tree", "ItemList", "PopupMenu", "RichTextLabel", "SpinBox"]:
		for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color", "default_color"]:
			result.set_color(key, type, INK)
		result.set_color("font_disabled_color", type, MUTED)
		result.set_color("font_placeholder_color", type, MUTED)
		result.set_color("font_selected_color", type, INK)
		result.set_color("selection_color", type, SELECTED)
		result.set_color("font_outline_color", type, Color.TRANSPARENT)
		for key in ["font_hover_color", "font_hover_pressed_color", "font_hovered_color", "font_hovered_selected_color"]:
			result.set_color(key, type, HOVER_INK)
	for type in ["Button", "OptionButton"]:
		result.set_stylebox("normal", type, panel())
		result.set_stylebox("hover", type, panel(SOFT, 10, Color("bba8c7")))
		result.set_stylebox("pressed", type, panel(SELECTED, 10, ACCENT))
		result.set_stylebox("hover_pressed", type, panel(SELECTED, 10, ACCENT))
		result.set_stylebox("disabled", type, panel(SOFT))
		var focus := panel(Color.TRANSPARENT, 10, ACCENT)
		focus.draw_center = false
		result.set_stylebox("focus", type, focus)
	for type in ["LineEdit", "TextEdit"]:
		result.set_stylebox("normal", type, panel())
		result.set_stylebox("focus", type, panel(Color.WHITE, 10, ACCENT))
		result.set_stylebox("read_only", type, panel(SOFT))
		result.set_color("caret_color", type, INK)
	result.set_stylebox("panel", "PanelContainer", panel())
	result.set_stylebox("panel", "Panel", panel())
	result.set_stylebox("panel", "PopupMenu", panel())
	result.set_stylebox("hover", "PopupMenu", panel(SELECTED))
	# Native tooltips use their own theme types, independently of Panel/Label.
	result.set_stylebox("panel", "TooltipPanel", panel(PAPER, 8, LINE))
	result.set_color("font_color", "TooltipLabel", INK)
	result.set_color("font_outline_color", "TooltipLabel", Color.TRANSPARENT)
	result.set_constant("outline_size", "TooltipLabel", 0)
	result.set_font("font", "TooltipLabel", result.default_font)
	result.set_font_size("font_size", "TooltipLabel", 16)
	result.set_stylebox("embedded_border", "Window", panel())
	result.set_color("title_color", "Window", INK)
	for type in ["Tree", "ItemList"]:
		result.set_stylebox("panel", type, panel())
		result.set_stylebox("selected", type, panel(SELECTED, 8, SELECTED))
		result.set_stylebox("selected_focus", type, panel(SELECTED, 8, ACCENT))
		result.set_stylebox("cursor", type, panel(Color.TRANSPARENT, 8, LINE))
		result.set_stylebox("cursor_unfocused", type, panel(Color.TRANSPARENT, 8, LINE))
		result.set_color("guide_color", type, LINE)
		result.set_color("children_hl_line_color", type, LINE)
		result.set_color("parent_hl_line_color", type, LINE)
	result.set_constant("v_separation", "Tree", 10)
	result.set_constant("v_separation", "ItemList", 8)
	result.set_color("title_button_color", "Tree", INK)
	# Tree uses 'hovered', unlike Button's 'hover'. Override every text state
	# so the default near-white theme cannot wash out titles on our light rows.
	for key in ["font_hovered_color", "font_hovered_selected_color", "font_hovered_dimmed_color", "custom_button_font_highlight"]:
		result.set_color(key, "Tree", HOVER_INK)
	for state in ["hovered", "hovered_dimmed"]:
		result.set_stylebox(state, "Tree", panel(SOFT, 8, LINE))
	for state in ["hovered_selected", "hovered_selected_focus"]:
		result.set_stylebox(state, "Tree", panel(SELECTED, 8, ACCENT))
	var down := icon("M4 6 L8 10 L12 6")
	result.set_icon("arrow", "OptionButton", down)
	result.set_icon("arrow", "Tree", down)
	result.set_icon("arrow_collapsed", "Tree", icon("M6 4 L10 8 L6 12"))
	result.set_icon("arrow_collapsed_mirrored", "Tree", icon("M10 4 L6 8 L10 12"))
	result.set_icon("clear", "LineEdit", icon("M4 4 L12 12 M12 4 L4 12"))
	result.set_icon("unchecked", "CheckBox", icon("M3 3 H13 V13 H3 Z"))
	result.set_icon("checked", "CheckBox", icon("M3 3 H13 V13 H3 Z M5 8 L7 10 L11 6"))
	for state in ["title_button_normal", "title_button_hover", "title_button_pressed"]:
		result.set_stylebox(state, "Tree", panel(SOFT, 4))
	for type in ["VScrollBar", "HScrollBar"]:
		result.set_stylebox("scroll", type, panel(SOFT, 5, SOFT))
		for state in ["grabber", "grabber_highlight", "grabber_pressed"]:
			var grabber := panel(Color("b2a5bb"), 5, Color("b2a5bb"))
			grabber.content_margin_left = 4
			grabber.content_margin_right = 4
			grabber.content_margin_top = 4
			grabber.content_margin_bottom = 4
			result.set_stylebox(state, type, grabber)
	return result

static func icon(path: String) -> Texture2D:
	var picture := Image.new()
	picture.load_svg_from_string('<svg xmlns="http://www.w3.org/2000/svg" width="16" height="16" viewBox="0 0 16 16"><path d="%s" fill="none" stroke="#8a8093" stroke-width="1.6" stroke-linecap="round" stroke-linejoin="round"/></svg>' % path)
	return ImageTexture.create_from_image(picture)

static func heading(label: Label, size: int = 26) -> void:
	label.add_theme_font_override("font", HeadingFont)
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", INK)

static func background(control: Control) -> void:
	var fill := ColorRect.new()
	fill.name = "ToolBackground"
	fill.color = PAPER
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	control.add_child(fill)
	control.move_child(fill, 0)
	fill.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
