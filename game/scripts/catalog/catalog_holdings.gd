extends MarginContainer

const ToolTheme := preload("res://app/tool_theme.gd")
const FesPairWindow := preload("res://game/scripts/catalog/catalog_fes_pair_window.gd")
const DATA_PATH := "res://sc_catalog/local/data/%s_card_holdings.json"
const ICON_PATH := "images/content/%s/icon/%s.png"
const ART_PATH := "images/content/%s/%s/%s.jpg"
const ATLAS_PATH := "images/ui/idol_detail/parts"
const CARD_CELL := Vector2(82, 78)
const NAME_WIDTH := 96
const HEADER_HEIGHT := 60
const SEPARATION := 4
const GROUP_LABELS := {
	"イルミネーションスターズ": "イルミネ",
	"アンティーカ": "アンティーカ",
	"放課後クライマックスガールズ": "放クラ",
	"アルストロメリア": "アルスト",
	"ストレイライト": "ストレイ",
	"ノクチル": "ノクチル",
	"シーズ": "シーズ",
	"コメティック": "コメティック",
	"【推しの子】": "推しの子",
}

var asset_resolver: Node
var _data: Dictionary = {}
var _card_type := "P"
var _records: Dictionary = {}
var _records_by_id: Dictionary = {}
var _tiles: Dictionary = {}
var _categories: Dictionary = {}
var _casting_cards: Dictionary = {}
var _icons: Dictionary = {}
var _stars: Array[Texture2D] = []
var _selected: Dictionary = {}
var _series := ""
var _counts := Label.new()
var _heading := Label.new()
var _grid := VBoxContainer.new()
var _names := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _name_spacer := Control.new()
var _navigation := HBoxContainer.new()
var _column_headers := HBoxContainer.new()
var _title := Button.new()
var _enza_id := Button.new()
var _copy_status := Label.new()
var _facts := Label.new()
var _art := TextureRect.new()
var _art_hint := Label.new()
var _fes := CheckButton.new()
var _prefer_fes := false
var _pair_button := Button.new()
var _pair_window: Window
var _buttons := ButtonGroup.new()
var _type_buttons: Dictionary = {}
var _built := false

func _ready() -> void:
	_build_ui()

func configure(cards: Array, pools: Array) -> void:
	_records.clear()
	_records_by_id.clear()
	_categories.clear()
	var casting_cards := {}
	for card: Dictionary in cards:
		var id := str(card.get("enza_id", ""))
		if not id.is_empty():
			_records[id] = card
			_records_by_id[str(card.get("id", ""))] = card
	for pool: Dictionary in pools:
		var type_tags: Array = pool.get("type_tags", [])
		for entry: Dictionary in pool.get("entries", []):
			var card_id := str(entry.get("card_id", ""))
			var categories: Array = _categories.get(card_id, [])
			for tag: String in type_tags:
				if tag in ["常驻", "限定", "トワコレ", "コラボ"] and not categories.has(tag):
					categories.append(tag)
			if not card_id.is_empty() and not categories.is_empty():
				_categories[card_id] = categories
			if entry.type == "P" and "キャスコレ" in type_tags and _records_by_id.has(card_id):
				var character: String = entry.character
				var previous: Dictionary = casting_cards.get(character, {})
				var record: Dictionary = _records_by_id[card_id]
				if previous.is_empty() or str(record.get("released", "")) > str(previous.get("released", "")):
					casting_cards[character] = record
	var rebuild := _built and _card_type == "P" and casting_cards != _casting_cards
	_casting_cards = casting_cards
	if rebuild:
		var selected_id := str(_selected.get("enza_id", ""))
		var scroll_position := _scroll.scroll_horizontal
		var scroll_row := _scroll.scroll_vertical
		_switch_type("P")
		_scroll.set_deferred("scroll_horizontal", scroll_position)
		_scroll.set_deferred("scroll_vertical", scroll_row)
		var tile: Button = _tiles.get(selected_id)
		if tile != null:
			tile.set_pressed_no_signal(true)
			tile.pressed.emit()
		return
	if not _selected.is_empty():
		_show_details()

func show_holdings() -> void:
	if _built:
		return
	_built = true
	_load_stars()
	_switch_type("P")

func _switch_type(card_type: String) -> void:
	_card_type = card_type
	for type: String in _type_buttons:
		_type_buttons[type].set_pressed_no_signal(type == _card_type)
	_data = _read_object(DATA_PATH % _card_type.to_lower())
	_heading.text = "%s 卡持有统计" % _card_type
	_selected = {}
	_series = ""
	_title.text = "选择一张卡牌"
	_title.disabled = true
	_enza_id.hide()
	_copy_status.text = ""
	_facts.text = ""
	_art.texture = null
	_art.hide()
	_art_hint.hide()
	_pair_button.hide()
	_fes.set_pressed_no_signal(false)
	_fes.hide()
	for container: Control in [_grid, _names, _column_headers, _navigation]:
		for child: Node in container.get_children():
			if child == _name_spacer:
				continue
			container.remove_child(child)
			child.queue_free()
	_buttons = ButtonGroup.new()
	_tiles.clear()
	_scroll.scroll_horizontal = 0
	_scroll.scroll_vertical = 0
	_fill_grid()

func _build_ui() -> void:
	for side: String in ["left", "right", "top", "bottom"]:
		add_theme_constant_override("margin_" + side, 12)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	add_child(column)
	var heading := HBoxContainer.new()
	column.add_child(heading)
	_heading.text = "P 卡持有统计"
	ToolTheme.heading(_heading, 22)
	_heading.size_flags_horizontal = SIZE_EXPAND_FILL
	heading.add_child(_heading)
	_counts.add_theme_font_size_override("font_size", 14)
	_counts.add_theme_color_override("font_color", ToolTheme.MUTED)
	heading.add_child(_counts)
	var toolbar := HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 12)
	column.add_child(toolbar)
	var type_switch := HBoxContainer.new()
	type_switch.add_theme_constant_override("separation", 0)
	toolbar.add_child(type_switch)
	var types := ButtonGroup.new()
	for card_type: String in ["P", "S"]:
		var button := Button.new()
		button.name = card_type + "Cards"
		button.text = card_type + " 卡"
		button.toggle_mode = true
		button.button_group = types
		button.set_pressed_no_signal(card_type == _card_type)
		_type_buttons[card_type] = button
		button.pressed.connect(func() -> void:
			if card_type != _card_type or not _built:
				show_holdings()
				if card_type != _card_type:
					_switch_type(card_type)
		)
		type_switch.add_child(button)
	toolbar.add_child(_navigation)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 12)
	body.size_flags_vertical = SIZE_EXPAND_FILL
	column.add_child(body)
	var table := VBoxContainer.new()
	table.add_theme_constant_override("separation", SEPARATION)
	table.size_flags_horizontal = SIZE_EXPAND_FILL
	body.add_child(table)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", SEPARATION)
	table.add_child(header)
	header.add_child(_grid_label("角色", NAME_WIDTH, 14, true))
	var column_headers := ScrollContainer.new()
	column_headers.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	column_headers.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column_headers.size_flags_horizontal = SIZE_EXPAND_FILL
	header.add_child(column_headers)
	_column_headers.add_theme_constant_override("separation", SEPARATION)
	column_headers.add_child(_column_headers)
	var table_body := HBoxContainer.new()
	table_body.add_theme_constant_override("separation", SEPARATION)
	table_body.size_flags_vertical = SIZE_EXPAND_FILL
	table.add_child(table_body)
	var names_view := ScrollContainer.new()
	names_view.custom_minimum_size.x = NAME_WIDTH
	names_view.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	names_view.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
	table_body.add_child(names_view)
	_names.add_theme_constant_override("separation", SEPARATION)
	names_view.add_child(_names)
	_scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	_scroll.custom_minimum_size.x = 230
	_scroll.follow_focus = true
	table_body.add_child(_scroll)
	_grid.add_theme_constant_override("separation", SEPARATION)
	_scroll.add_child(_grid)
	var horizontal_bar := _scroll.get_h_scroll_bar()
	var align_names := func() -> void:
		_name_spacer.custom_minimum_size.y = maxf(0.0, horizontal_bar.size.y - SEPARATION) if horizontal_bar.visible else 0.0
	horizontal_bar.visibility_changed.connect(align_names)
	horizontal_bar.resized.connect(align_names)
	_scroll.get_v_scroll_bar().value_changed.connect(func(value: float) -> void:
		names_view.scroll_vertical = roundi(value)
	)
	names_view.get_v_scroll_bar().value_changed.connect(func(value: float) -> void:
		_scroll.scroll_vertical = roundi(value)
	)
	_names.add_child(_name_spacer)
	var vertical_bar := _scroll.get_v_scroll_bar()
	var align_header := func() -> void:
		var inset := vertical_bar.size.x if vertical_bar.visible else 0.0
		column_headers.add_theme_stylebox_override("panel", _scroll_panel(inset))
		column_headers.scroll_horizontal = _scroll.scroll_horizontal
	vertical_bar.visibility_changed.connect(align_header)
	vertical_bar.resized.connect(align_header)
	horizontal_bar.value_changed.connect(func(value: float) -> void:
		column_headers.scroll_horizontal = roundi(value)
	)
	_scroll.add_theme_stylebox_override("panel", _scroll_panel(0))
	names_view.add_theme_stylebox_override("panel", _scroll_panel(0))
	column_headers.add_theme_stylebox_override("panel", _scroll_panel(0))
	var detail_frame := PanelContainer.new()
	detail_frame.custom_minimum_size.x = 248
	detail_frame.add_theme_stylebox_override("panel", ToolTheme.panel(ToolTheme.PAPER))
	body.add_child(detail_frame)
	var detail_scroll := ScrollContainer.new()
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_frame.add_child(detail_scroll)
	var detail := VBoxContainer.new()
	detail.size_flags_horizontal = SIZE_EXPAND_FILL
	detail.add_theme_constant_override("separation", 10)
	detail_scroll.add_child(detail)
	var detail_header := HBoxContainer.new()
	detail.add_child(detail_header)
	var detail_heading := _label("卡牌详情", 16)
	detail_heading.size_flags_horizontal = SIZE_EXPAND_FILL
	detail_header.add_child(detail_heading)
	_copy_status.add_theme_font_size_override("font_size", 13)
	_copy_status.add_theme_color_override("font_color", ToolTheme.MUTED)
	detail_header.add_child(_copy_status)
	_title.text = "选择一张卡牌"
	_title.disabled = true
	_title.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_title.add_theme_font_size_override("font_size", 17)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title.tooltip_text = "点击复制卡牌名称"
	_title.pressed.connect(func() -> void: _copy_detail(_title.text, "卡名"))
	detail.add_child(_title)
	_enza_id.alignment = HORIZONTAL_ALIGNMENT_LEFT
	_enza_id.add_theme_font_size_override("font_size", 14)
	_enza_id.tooltip_text = "点击复制 enza ID"
	_enza_id.pressed.connect(func() -> void: _copy_detail(str(_selected.get("enza_id", "")), "enza ID"))
	detail.add_child(_enza_id)
	_enza_id.hide()
	_art.custom_minimum_size.y = 128
	_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	detail.add_child(_art)
	_art.hide()
	_art_hint.text = "卡面资源暂缺"
	_art_hint.add_theme_font_size_override("font_size", 14)
	detail.add_child(_art_hint)
	_art_hint.hide()
	_fes.text = "Fes 卡面"
	_fes.toggled.connect(func(show_fes: bool) -> void:
		_prefer_fes = show_fes
		_show_art(show_fes)
	)
	detail.add_child(_fes)
	_fes.hide()
	_pair_button.text = "查看同主题 Fes 拼图"
	_pair_button.pressed.connect(_open_fes_pair)
	detail.add_child(_pair_button)
	_pair_button.hide()
	_facts.add_theme_font_size_override("font_size", 14)
	_facts.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail.add_child(_facts)

func _fill_grid() -> void:
	var rows: Array = _data.get("rows", [])
	var columns: Array = _data.get("columns", [])
	if rows.is_empty() or columns.is_empty():
		_counts.text = "尚未导入持有表"
		_grid.add_child(_label("请先通过工作簿导入 %s 卡持有记录。" % _card_type, 14))
		return
	for col: Dictionary in columns:
		_column_headers.add_child(_grid_label(col.title, int(CARD_CELL.x), 14, true))
	var first_round := Button.new()
	first_round.text = "服装轮次" if _card_type == "P" else "支援轮次"
	first_round.pressed.connect(func() -> void: _scroll.scroll_horizontal = 0)
	_navigation.add_child(first_round)
	var series := Button.new()
	series.text = "个人系列" if _card_type == "P" else "独立分类"
	series.pressed.connect(func() -> void:
		var previous_focus := get_viewport().gui_get_focus_owner()
		if previous_focus != null and _grid.is_ancestor_of(previous_focus):
			series.grab_focus()
		var round_count := int(_data.get("round_count", columns.size() - 4))
		_scroll.scroll_horizontal = roundi(round_count * (CARD_CELL.x + SEPARATION))
	)
	_navigation.add_child(series)
	var current_group := ""
	var total := 0
	var owned := 0
	var maxed := 0
	for row: Dictionary in rows:
		if current_group != row.group:
			current_group = row.group
			var group_bar := _new_row()
			var group_name := _grid_label(GROUP_LABELS.get(current_group, current_group), NAME_WIDTH, 13, true, 30)
			group_name.tooltip_text = current_group
			_names.add_child(group_name)
			var rule := Panel.new()
			rule.custom_minimum_size = Vector2(columns.size() * (CARD_CELL.x + SEPARATION) - SEPARATION, 30)
			rule.add_theme_stylebox_override("panel", ToolTheme.panel(ToolTheme.SOFT, 5))
			group_bar.add_child(rule)
		var line := _new_row()
		_names.add_child(_grid_label(row.name, NAME_WIDTH, 14))
		for col: Dictionary in columns:
			var card: Dictionary = row.cards.get(col.id, {})
			if card.is_empty() and _card_type == "P" and col.title == "キャスコレ":
				card = _casting_cards.get(row.name, {})
			if card.is_empty():
				var empty := Panel.new()
				empty.custom_minimum_size = CARD_CELL
				empty.add_theme_stylebox_override("panel", ToolTheme.panel(ToolTheme.PAPER, 5, Color("eee8f1")))
				line.add_child(empty)
				continue
			var level: Variant = card.get("limit_break")
			if card.has("limit_break"):
				total += 1
			if level != null:
				owned += 1
				if int(level) == 4:
					maxed += 1
			line.add_child(_tile(card, col.title))
	_names.move_child(_name_spacer, -1)
	_counts.text = "持有 %d / %d　满破 %d" % [owned, total, maxed]

func _tile(card: Dictionary, series: String) -> Button:
	var button := Button.new()
	var limit_break: Variant = card.get("limit_break")
	button.custom_minimum_size = CARD_CELL
	button.toggle_mode = true
	button.button_group = _buttons
	button.tooltip_text = "%s\n%s · %s" % [card.title, series, _ownership(card)]
	button.pressed.connect(_select_card.bind(card, series))
	button.set_meta("enza_id", card.enza_id)
	if not str(card.enza_id).is_empty():
		_tiles[str(card.enza_id)] = button
	for state: String in ["normal", "hover", "pressed", "hover_pressed", "focus"]:
		var active := state in ["pressed", "hover_pressed", "focus"]
		var style := ToolTheme.panel(ToolTheme.SELECTED if active else Color.WHITE, 6, ToolTheme.ACCENT if active else ToolTheme.LINE)
		if state == "focus":
			style.draw_center = false
		if active:
			style.set_border_width_all(2)
		button.add_theme_stylebox_override(state, style)
	var icon := _icon(str(card.enza_id))
	if icon != null:
		var portrait := _image_rect(icon, Rect2(9, 4, 68, 68))
		if limit_break == null:
			portrait.modulate = Color(0.60, 0.60, 0.60, 0.70)
		button.add_child(portrait)
	else:
		var placeholder := _label(str(card.title).get_slice("】", 0).trim_prefix("【"), 12)
		placeholder.mouse_filter = MOUSE_FILTER_IGNORE
		placeholder.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		placeholder.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
		placeholder.offset_left = 16
		placeholder.offset_right = -5
		placeholder.offset_top = 5
		placeholder.offset_bottom = -5
		button.add_child(placeholder)
	if limit_break != null:
		var level := int(limit_break)
		if level > 0 and _stars.size() == 2:
			for star in range(level):
				var badge := _image_rect(_stars[1 if level == 4 else 0], Rect2(3, 53 - star * 12, 14, 14))
				button.add_child(badge)
		elif level > 0:
			var count := _label(str(level), 13, ToolTheme.ACCENT)
			count.mouse_filter = MOUSE_FILTER_IGNORE
			count.position = Vector2(3, 49)
			button.add_child(count)
	return button

func _select_card(card: Dictionary, series: String) -> void:
	_selected = card
	_series = series
	_show_details()

func _show_details() -> void:
	var id := str(_selected.enza_id)
	var record: Dictionary = _records.get(id, {})
	_title.text = str(record.get("title", _selected.title))
	_title.disabled = _title.text == "卡名待确认" or _title.text.is_empty()
	_enza_id.text = "enza ID  " + id
	_enza_id.visible = not id.is_empty()
	_copy_status.text = ""
	var rarity := "UR" if id.substr(1, 2) == "05" else "SSR"
	var label := _card_type if id.is_empty() else "%s-%s" % [_card_type, rarity]
	if _series != rarity:
		label += " · " + _series
	var lines := PackedStringArray([label, _ownership(_selected)])
	var released := str(record.get("released", _selected.get("released", "")))
	if not released.is_empty():
		lines.append("首发  " + released)
	var tags: Array = _categories.get(str(record.get("id", "")), []).duplicate()
	for tag: String in record.get("tags", []):
		if not tag.begins_with("稀有度") and not tags.has(tag):
			tags.append(tag)
	if not tags.is_empty():
		lines.append(" · ".join(PackedStringArray(tags)))
	var partner := _paired_card(id)
	if not partner.is_empty():
		lines.append("同主题卡  " + str(partner.title))
	if id.is_empty():
		lines.append("卡牌 ID 待确认")
	if _selected.has("cell"):
		lines.append("工作表 1 · %s" % _selected.cell)
	_facts.text = "\n".join(lines)
	_fes.visible = _card_type == "P" and not id.is_empty() and FileAccess.file_exists(_fes_path(id))
	var show_fes := _fes.visible and _prefer_fes
	_fes.set_pressed_no_signal(show_fes)
	_show_art(show_fes)

func _copy_detail(value: String, field: String) -> void:
	if not value.is_empty():
		DisplayServer.clipboard_set(value)
		_copy_status.text = "已复制 " + field

func _show_art(fes: bool) -> void:
	var category := "fes_card" if fes else "card"
	var id := str(_selected.enza_id)
	var texture := _load_texture(_resolve(ART_PATH % [_asset_category(), category, id]), true) if not id.is_empty() else null
	_art.texture = texture
	_art.visible = texture != null
	_art_hint.visible = texture == null
	_art_hint.text = "卡名与图标待核对" if id.is_empty() else "卡面资源暂缺"
	var partner := _paired_card(id)
	_pair_button.disabled = false
	_pair_button.tooltip_text = ""
	_pair_button.visible = fes and texture != null and not partner.is_empty() and FileAccess.file_exists(_fes_path(partner.enza_id))

func _paired_card(id: String) -> Dictionary:
	var card: Dictionary = _records.get(id, {})
	var partner: Dictionary = _records_by_id.get(card.get("same_theme_card_id", ""), {})
	if partner.get("enza_id", "") == "":
		return {}
	return partner

func _fes_path(id: String) -> String:
	return _resolve(ART_PATH % ["idols", "fes_card", id])

func _open_fes_pair() -> void:
	var id := str(_selected.enza_id)
	var partner := _paired_card(id)
	if not _pair_button.visible or partner.is_empty():
		return
	var partner_art := _load_texture(_fes_path(partner.enza_id), true)
	if partner_art == null:
		_pair_button.disabled = true
		_pair_button.tooltip_text = "无法读取另一张 Fes 卡面"
		return
	if _pair_window == null:
		_pair_window = FesPairWindow.new()
		_pair_window.theme = get_theme()
		_pair_window.partner_pressed.connect(_jump_to_partner)
		add_child(_pair_window)
	var side: String = _records[id].fes_pair_side
	var current_first := side in ["left", "top"]
	var first := _art.texture if current_first else partner_art
	var second := partner_art if current_first else _art.texture
	_pair_window.show_pair(first, second, side in ["top", "bottom"], partner.enza_id, partner.title)

func _jump_to_partner(id: String) -> void:
	var button: Button = _tiles.get(id)
	if button != null:
		button.set_pressed_no_signal(true)
		button.grab_focus()
		_scroll.ensure_control_visible(button)
		button.pressed.emit()
		return
	var card: Dictionary = _records.get(id, {})
	if not card.is_empty():
		var previous := _buttons.get_pressed_button()
		if previous != null:
			previous.set_pressed_no_signal(false)
		_select_card({"enza_id": id, "title": card.title}, "キャスコレ")

func _ownership(card: Dictionary) -> String:
	if not card.has("limit_break"):
		return "暂无持有记录"
	if card.limit_break == null:
		return "未持有"
	var level := int(card.limit_break)
	return ["已持有 · 未突破", "已持有 · 1 突破", "已持有 · 2 突破", "已持有 · 3 突破", "已持有 · 4 突破（满破）"][level]

func _load_stars() -> void:
	var atlas := _load_texture(_resolve(ATLAS_PATH + ".png"))
	var frames: Dictionary = _read_object(_resolve(ATLAS_PATH + ".json")).get("frames", {})
	if atlas == null:
		return
	var bounds := Rect2(Vector2.ZERO, atlas.get_size())
	for filename: String in ["normal_limit_break_star.png", "max_limit_break_star.png"]:
		var info: Dictionary = frames.get(filename, {})
		var frame: Dictionary = info.get("frame", {})
		if frame.is_empty() or info.get("rotated", false):
			_stars.clear()
			return
		var region := Rect2(frame.x, frame.y, frame.w, frame.h)
		if not bounds.encloses(region):
			_stars.clear()
			return
		var sprite := AtlasTexture.new()
		sprite.atlas = atlas
		sprite.region = region
		sprite.filter_clip = true
		_stars.append(sprite)

func _icon(id: String) -> Texture2D:
	if id.is_empty():
		return null
	if not _icons.has(id):
		_icons[id] = _load_texture(_resolve(ICON_PATH % [_asset_category(), id]))
	return _icons[id] as Texture2D

func _asset_category() -> String:
	return "support_idols" if _card_type == "S" else "idols"

func _resolve(relative_path: String) -> String:
	return asset_resolver.resolve_external_path(relative_path)

func _read_object(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var result: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return result if result is Dictionary else {}

func _load_texture(path: String, mipmaps := false) -> Texture2D:
	if not FileAccess.file_exists(path):
		return null
	var image := Image.load_from_file(path)
	if image == null or image.is_empty():
		return null
	if mipmaps:
		image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

func _image_rect(texture: Texture2D, rect: Rect2) -> TextureRect:
	var image := TextureRect.new()
	image.mouse_filter = MOUSE_FILTER_IGNORE
	image.texture = texture
	image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	image.position = rect.position
	image.size = rect.size
	return image

func _new_row() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", SEPARATION)
	_grid.add_child(row)
	return row

func _grid_label(value: String, width: int, font_size: int, header := false, height := 0.0) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(width, height if height > 0.0 else (HEADER_HEIGHT if header else CARD_CELL.y))
	var style := ToolTheme.panel(ToolTheme.SOFT if header else ToolTheme.PAPER, 5)
	style.content_margin_left = 4
	style.content_margin_right = 4
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	frame.add_theme_stylebox_override("panel", style)
	var label := _label(value, font_size)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY if header else TextServer.AUTOWRAP_OFF
	frame.add_child(label)
	return frame

func _scroll_panel(right_inset: float) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color.WHITE
	style.content_margin_right = right_inset
	return style

func _label(value: String, font_size: int, ink := ToolTheme.INK) -> Label:
	var label := Label.new()
	label.text = value
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", ink)
	return label
