extends Control

signal pool_pressed(pools: Array)

const Layout := preload("res://game/scripts/catalog/catalog_calendar_layout.gd")
const ToolTheme := preload("res://app/tool_theme.gd")
const LINE := Color("eae3ee")
const P_INK := Color("5d407e")
const S_INK := Color("28606b")
const SIDE_INK := Color("78482d")
const EMPTY_SLOT := Color("d4cdda")
const AQUA_FILL := Color("dceff0")
const AQUA_SELECTED := Color("cbe5e7")
const AQUA_BORDER := Color("a9cdd0")
const SR_FILL := Color("e5e7eb")
const SR_SELECTED := Color("d6d9df")
const SR_BORDER := Color("c0c4cc")
const TOWA_FILL := Color("173f8f")
const TOWA_SELECTED := Color("2455ad")
const CAST_FILL := Color("b52d3b")
const CAST_SELECTED := Color("cf3c4b")
const PARA_FILL := Color("6741a5")
const PARA_SELECTED := Color("8058bf")
const CATEGORY_INK := Color("fffaff")
const UR_INK := Color("39263e")

var _buttons: Array[Button] = []
var _cell_font: Font

func configure(month: int, show_year: bool, blocks: Array, card_type: String, show_sr_only := false, cell_font: Font = null) -> void:
	_cell_font = cell_font
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size.y = Layout.ROW_HEIGHT
	var year_text := Layout.month_key(month).left(4)
	var month_text := "%d 月" % (month % 12 + 1)
	var timeline := Control.new()
	timeline.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(timeline)
	timeline.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	timeline.offset_left = Layout.MONTH_WIDTH
	for block: Dictionary in blocks:
		var button := _pool_button(block, card_type, show_sr_only)
		timeline.add_child(button)
		button.anchor_left = block.start / Layout.SLOTS
		button.anchor_right = block.end / Layout.SLOTS
		button.offset_left = 0
		button.offset_right = 0
		button.offset_top = block.top
		button.offset_bottom = block.top + block.height
		_buttons.append(button)
	for block: Dictionary in blocks:
		var text_layer := _pool_label(block, card_type, show_sr_only)
		timeline.add_child(text_layer)
		text_layer.anchor_left = block.start / Layout.SLOTS
		text_layer.anchor_right = block.end / Layout.SLOTS
		text_layer.offset_left = 0
		text_layer.offset_right = 0
		var is_secondary: bool = block.pools[0].tier == "secondary"
		if is_secondary:
			text_layer.offset_top = block.label_top + Layout.SECONDARY_LABEL_NUDGE_Y
			text_layer.offset_bottom = block.label_top + Layout.SECONDARY_LABEL_HEIGHT + Layout.SECONDARY_LABEL_NUDGE_Y
		else:
			text_layer.offset_top = (Layout.CONTENT_HEIGHT - Layout.MAIN_TITLE_HEIGHT) / 2
			text_layer.offset_bottom = (Layout.CONTENT_HEIGHT + Layout.MAIN_TITLE_HEIGHT) / 2
	if show_year:
		_add_date(year_text, 0, 8, P_INK)
	_add_date(month_text, 14, 12, ToolTheme.INK)
	resized.connect(queue_redraw)

func _add_date(text: String, top: int, font_size: int, ink: Color) -> void:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", ink)
	label.anchor_left = 0.0
	label.anchor_right = 0.0
	label.offset_right = Layout.MONTH_WIDTH
	label.offset_top = top
	label.offset_bottom = top + font_size + 2
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	add_child(label)

func _draw() -> void:
	var slot_width := (size.x - Layout.MONTH_WIDTH) / 3.0
	for slot in range(3):
		draw_rect(Rect2(Layout.MONTH_WIDTH + slot * slot_width + 2, 0, slot_width - 4, Layout.ROW_HEIGHT), EMPTY_SLOT)
	draw_line(Vector2(0, size.y - 1), Vector2(size.x, size.y - 1), LINE)
	for tick in range(3):
		var x := Layout.MONTH_WIDTH + slot_width * tick
		draw_line(Vector2(x, 0), Vector2(x, size.y), LINE)

func select(pool_id: String) -> void:
	for button in _buttons:
		button.set_pressed_no_signal(pool_id in button.get_meta("pool_ids"))

func _pool_button(block: Dictionary, card_type: String, show_sr_only: bool) -> Button:
	var pools: Array = block.pools
	var secondary: bool = pools[0].tier == "secondary"
	var button := Button.new()
	button.toggle_mode = true
	button.clip_text = true
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	var texts := PackedStringArray()
	var ids := PackedStringArray()
	var tooltip := PackedStringArray()
	for pool: Dictionary in pools:
		var names := _pool_characters(pool, PackedStringArray(["P", "S"] if card_type.is_empty() else [card_type]), show_sr_only)
		ids.append(pool.id)
		texts.append(" · ".join(names))
		tooltip.append("%s　%s\n%s ～ %s" % [pool.title, " · ".join(names), pool.start, pool.end])
	button.set_meta("pool_ids", ids)
	button.tooltip_text = "\n".join(tooltip)
	var has_p: bool = card_type != "S" and pools[0].entries.any(func(entry: Dictionary) -> bool: return entry.type == "P")
	var ink := SIDE_INK if secondary else (P_INK if has_p else S_INK)
	var sr_only := _pools_are_sr_only(pools)
	var palette := _pool_palette(pools, secondary, sr_only, ink)
	ink = palette.ink
	var fill: Color = palette.fill
	var selected_fill: Color = palette.selected
	var border: Color = palette.border
	for state in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var selected: bool = state in ["pressed", "hover_pressed", "focus"]
		var state_border := ink if selected else border
		var style := ToolTheme.panel(selected_fill if selected else fill, 0, state_border)
		style.content_margin_left = 0
		style.content_margin_right = 0
		style.content_margin_top = 0
		style.content_margin_bottom = 0
		if secondary and state != "focus":
			style.set_border_width_all(0)
		elif not secondary:
			style.set_border_width_all(1)
		if state == "focus":
			style.draw_center = false
		button.add_theme_stylebox_override(state, style)
		button.add_theme_color_override("font_color" if state == "normal" else "font_%s_color" % state, ink)
	button.text = ""
	button.pressed.connect(func() -> void: pool_pressed.emit(pools))
	if not secondary and pools.size() > 1:
		var merged_has_p := false
		for pool: Dictionary in pools:
			if pool.entries.any(func(entry: Dictionary) -> bool: return entry.type == "P"):
				merged_has_p = true
				break
		var marker_ink := P_INK if card_type == "P" or (card_type.is_empty() and merged_has_p) else S_INK
		_add_card_marker(button, 0.0, 5, marker_ink)
		_add_card_marker(button, 1.0, -8, marker_ink)
	return button

func _pool_label(block: Dictionary, card_type: String, show_sr_only: bool) -> Control:
	var pools: Array = block.pools
	var secondary: bool = pools[0].tier == "secondary"
	var types := PackedStringArray(["P", "S"] if card_type.is_empty() else [card_type])
	var group_has_p := pools.any(func(pool: Dictionary) -> bool: return pool.entries.any(func(entry: Dictionary) -> bool: return entry.type == "P"))
	var group_palette := _pool_palette(pools, secondary, _pools_are_sr_only(pools), SIDE_INK if secondary else (P_INK if group_has_p else S_INK))
	var group_ink: Color = group_palette.ink
	var rainbow_outline: bool = group_palette.get("rainbow_outline", false)
	var label := VBoxContainer.new()
	label.name = "PoolTitle-" + pools[0].id
	label.alignment = BoxContainer.ALIGNMENT_CENTER
	label.add_theme_constant_override("separation", 0)
	label.clip_contents = true
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var visible_pool_count := 0
	for pool: Dictionary in pools:
		if not _pool_characters(pool, types, show_sr_only).is_empty():
			visible_pool_count += 1
	var line_height := Layout.SECONDARY_LABEL_HEIGHT if secondary else Layout.MAIN_TITLE_HEIGHT
	var base_font_size := Layout.SECONDARY_FONT_SIZE if secondary else 13
	var font_size := mini(base_font_size, maxi(6, floori(float(line_height) / maxi(1, visible_pool_count)) - 1))
	for pool: Dictionary in pools:
		var names := _pool_characters(pool, types, show_sr_only)
		if names.is_empty():
			continue
		var limited_names := PackedByteArray()
		for character: String in names:
			limited_names.append(1 if _pool_character_is_limited(pool, character, types) else 0)
		var line_names := names.duplicate()
		if pools.size() == 1:
			if block.before:
				line_names[0] = "‹ " + line_names[0]
			if block.after:
				line_names[line_names.size() - 1] += " ›"
		var ink := group_ink
		var line: Control
		if line_names.size() == 2:
			line = _paired_names_line(line_names[0], line_names[1], ink, font_size, limited_names[0] == 1, limited_names[1] == 1, rainbow_outline)
		elif line_names.size() > 2:
			line = _multiple_names_line(line_names, limited_names, ink, font_size, rainbow_outline)
		else:
			line = _paired_name_label(" · ".join(line_names), HORIZONTAL_ALIGNMENT_CENTER, ink, font_size, limited_names[0] == 1, rainbow_outline)
			line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_theme_color_override("font_color", ink)
		line.add_theme_constant_override("line_spacing", -1)
		line.custom_minimum_size.y = 0
		line.size_flags_vertical = Control.SIZE_EXPAND_FILL
		label.add_child(line)
	if secondary:
		label.z_index = 1
	return label

func _paired_names_line(left_name: String, right_name: String, ink: Color, font_size: int, left_bold: bool, right_bold: bool, rainbow_outline: bool) -> HBoxContainer:
	var pair := HBoxContainer.new()
	pair.alignment = BoxContainer.ALIGNMENT_CENTER
	pair.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pair.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var left := _paired_name_label(left_name, HORIZONTAL_ALIGNMENT_RIGHT, ink, font_size, left_bold, rainbow_outline)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pair.add_child(left)
	var separator := _paired_name_label(" · ", HORIZONTAL_ALIGNMENT_CENTER, ink, font_size, false)
	pair.add_child(separator)
	var right := _paired_name_label(right_name, HORIZONTAL_ALIGNMENT_LEFT, ink, font_size, right_bold, rainbow_outline)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	pair.add_child(right)
	return pair

func _multiple_names_line(names: PackedStringArray, limited_names: PackedByteArray, ink: Color, font_size: int, rainbow_outline: bool) -> HBoxContainer:
	var line := HBoxContainer.new()
	line.alignment = BoxContainer.ALIGNMENT_CENTER
	line.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for index in range(names.size()):
		if index > 0:
			line.add_child(_paired_name_label(" · ", HORIZONTAL_ALIGNMENT_CENTER, ink, font_size, false))
		var name_label := _paired_name_label(names[index], HORIZONTAL_ALIGNMENT_CENTER, ink, font_size, limited_names[index] == 1, rainbow_outline)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(name_label)
	return line

func _paired_name_label(text: String, alignment: int, ink: Color, font_size: int, bold: bool, rainbow_outline := false) -> Control:
	if rainbow_outline:
		return _rainbow_outlined_label(text, alignment, font_size, bold)
	return _new_card_name_label(text, alignment, ink, font_size, bold)

func _new_card_name_label(text: String, alignment: int, ink: Color, font_size: int, bold: bool) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = alignment
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.clip_text = true
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	if _cell_font != null:
		label.add_theme_font_override("font", _cell_font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_constant_override("line_spacing", -1)
	label.add_theme_color_override("font_color", ink)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if bold:
		_apply_bold_font(label)
	return label

func _rainbow_outlined_label(text: String, alignment: int, font_size: int, bold: bool) -> Control:
	var offsets: Array[Vector2] = [
		Vector2(-1, -1), Vector2(0, -1), Vector2(1, -1), Vector2(1, 0),
		Vector2(1, 1), Vector2(0, 1), Vector2(-1, 1), Vector2(-1, 0),
	]
	var colors: Array[Color] = [
		Color("ff5aa8"), Color("ff9b53"), Color("f2cf58"), Color("68c978"),
		Color("48c6d8"), Color("5284f5"), Color("9661e8"), Color("d852d2"),
	]
	var wrapper := Control.new()
	wrapper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrapper.clip_contents = false
	var foreground := _new_card_name_label(text, alignment, Color.WHITE, font_size, bold)
	wrapper.custom_minimum_size = foreground.get_combined_minimum_size()
	for index in range(offsets.size()):
		var outline := _new_card_name_label(text, alignment, colors[index], font_size, bold)
		outline.anchor_right = 1.0
		outline.anchor_bottom = 1.0
		outline.offset_left = offsets[index].x
		outline.offset_right = offsets[index].x
		outline.offset_top = offsets[index].y
		outline.offset_bottom = offsets[index].y
		wrapper.add_child(outline)
	foreground.anchor_right = 1.0
	foreground.anchor_bottom = 1.0
	wrapper.add_child(foreground)
	return wrapper

func _apply_bold_font(label: Control) -> void:
	if _cell_font == null:
		return
	var bold_font := FontVariation.new()
	bold_font.base_font = _cell_font
	bold_font.variation_embolden = 0.5
	label.add_theme_font_override("font", bold_font)

func _pools_are_sr_only(pools: Array) -> bool:
	var found_card := false
	for pool: Dictionary in pools:
		for entry: Dictionary in pool.entries:
			found_card = true
			if str(entry.get("rarity_code", "")) != "03":
				return false
	return found_card

func _pool_is_limited(pool: Dictionary) -> bool:
	if str(pool.get("title", "")).contains("限定"):
		return true
	for tag: String in pool.get("type_tags", []) + pool.get("tags", []):
		if tag.contains("限定"):
			return true
	return false

func _pool_palette(pools: Array, secondary: bool, sr_only: bool, fallback_ink: Color) -> Dictionary:
	var tags := PackedStringArray()
	var is_ur := false
	for pool: Dictionary in pools:
		for tag: String in pool.get("type_tags", []):
			tags.append(tag)
		for entry: Dictionary in pool.get("entries", []):
			if str(entry.get("rarity_code", "")) == "05":
				is_ur = true
	# Named collections take precedence over their underlying UR rarity.
	if tags.has("トワコレ") or tags.has("トワイライトコレクション"):
		return {"fill": TOWA_FILL, "selected": TOWA_SELECTED, "border": Color("102d68"), "ink": CATEGORY_INK}
	if tags.has("キャスコレ") or tags.has("キャスティングコレクション"):
		return {"fill": CAST_FILL, "selected": CAST_SELECTED, "border": Color("7d1725"), "ink": CATEGORY_INK}
	if tags.has("パラコレ") or tags.has("パラレルコレクション"):
		return {"fill": PARA_FILL, "selected": PARA_SELECTED, "border": Color("43256f"), "ink": CATEGORY_INK}
	if is_ur:
		return {"fill": Color.WHITE, "selected": Color("f8f6fa"), "border": Color("cbb7d2"), "ink": UR_INK, "rainbow_outline": true}
	if secondary:
		return {"fill": Color("f5e8db"), "selected": Color("eedbcc"), "border": Color("b18a70"), "ink": Color("5a3428")}
	if sr_only:
		return {"fill": SR_FILL, "selected": SR_SELECTED, "border": SR_BORDER, "ink": Color("424957")}
	return {"fill": AQUA_FILL, "selected": AQUA_SELECTED, "border": AQUA_BORDER, "ink": fallback_ink}

func _pool_character_is_limited(pool: Dictionary, character: String, types: PackedStringArray) -> bool:
	for entry: Dictionary in pool.entries:
		if entry.character != character or not types.has(entry.type):
			continue
		if entry.has("is_limited"):
			if bool(entry.is_limited):
				return true
			continue
		if entry.has("limited"):
			if bool(entry.limited):
				return true
			continue
		var rarity_code := str(entry.get("rarity_code", ""))
		if _pool_is_limited(pool) and not rarity_code.is_empty() and rarity_code != "03":
			return true
	return false

func _pool_characters(pool: Dictionary, types: PackedStringArray, show_sr_only := false) -> PackedStringArray:
	var has_non_sr := false
	for entry: Dictionary in pool.entries:
		var rarity_code := str(entry.get("rarity_code", ""))
		if not rarity_code.is_empty() and rarity_code != "03":
			has_non_sr = true
			break
	var names := PackedStringArray()
	for entry: Dictionary in pool.entries:
		if not types.has(entry.type):
			continue
		var is_sr := str(entry.get("rarity_code", "")) == "03"
		if show_sr_only and not is_sr:
			continue
		if not show_sr_only and has_non_sr and is_sr:
			continue
		if entry.character not in names:
			names.append(entry.character)
	return names

func _add_card_marker(button: Button, edge: float, x: int, ink: Color) -> void:
	var marker := ColorRect.new()
	marker.color = ink
	marker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	button.add_child(marker)
	marker.anchor_left = edge
	marker.anchor_right = edge
	marker.anchor_top = 0.5
	marker.anchor_bottom = 0.5
	marker.offset_left = x
	marker.offset_right = x + 3
	marker.offset_top = -5
	marker.offset_bottom = 5
