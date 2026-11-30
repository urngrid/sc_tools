extends VBoxContainer

const ToolTheme := preload("res://app/tool_theme.gd")
const Calendar := preload("res://game/scripts/catalog/catalog_event_calendar.gd")
const Layout := preload("res://game/scripts/catalog/catalog_calendar_layout.gd")
const TYPE_NAMES := {"scenario": "剧情活动", "fes": "Festival", "box": "Box 活动",
	"training": "偶像强化周", "collab_fes": "协力 Fes", "fes_tours": "Fes Tours", "collaboration": "联动活动"}
const TYPE_COLORS := {"scenario": Color("f3eaf6"), "fes": Color("e8f3fc"), "box": Color("fff1dd"),
	"training": Color("eaf5e8"), "collab_fes": Color("e6f4f3"), "fes_tours": Color("fcebef"), "collaboration": Color("f9e5ef")}

var library_count := Label.new()
var year_jump := OptionButton.new()
var type_select := OptionButton.new()
var _scroll := ScrollContainer.new()
var _grid := GridContainer.new()
var _detail := VBoxContainer.new()
var _status := Label.new()
var _cards := {}
var _cells := {}
var _events: Array = []
var _updates: Array = []
var _buttons := {}
var _month_rows := {}
var _selected: Dictionary = {}
var _first_month := 0
var _last_month := -1
var asset_resolver: Node
var calendar_font: Font

func _ready() -> void:
	add_theme_constant_override("separation", 10)
	var toolbar := HBoxContainer.new()
	toolbar.add_theme_constant_override("separation", 10)
	add_child(toolbar)
	toolbar.add_child(_label("活动日历", 21))
	toolbar.add_child(year_jump)
	year_jump.item_selected.connect(_jump_year)
	type_select.add_item("全部定例活动")
	for key: String in TYPE_NAMES:
		type_select.add_item(TYPE_NAMES[key])
		type_select.set_item_metadata(type_select.item_count - 1, key)
	type_select.item_selected.connect(_change_type)
	toolbar.add_child(type_select)
	var space := Control.new()
	space.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	toolbar.add_child(space)
	library_count.add_theme_color_override("font_color", ToolTheme.MUTED)
	toolbar.add_child(library_count)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	add_child(body)
	var left := VBoxContainer.new()
	left.custom_minimum_size.x = 350
	body.add_child(left)
	var note := _label("奖励角色 · 每旬一期", 13, ToolTheme.MUTED)
	left.add_child(note)
	var head := HBoxContainer.new()
	left.add_child(head)
	for text in ["月份", "上旬", "中旬", "下旬"]:
		var label := _label(text, 13, ToolTheme.MUTED)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		if text == "月份":
			label.custom_minimum_size.x = Layout.MONTH_WIDTH
		else:
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		head.add_child(label)
	_scroll.name = "EventCalendarScroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	left.add_child(_scroll)
	var scrollbar := _scroll.get_v_scroll_bar()
	for style_name in ["scroll", "grabber", "grabber_highlight", "grabber_pressed"]:
		var tint := ToolTheme.SOFT if style_name == "scroll" else Color("b2a5bb")
		var track := ToolTheme.panel(tint, 4, tint)
		track.content_margin_left = 4
		track.content_margin_right = 4
		track.content_margin_top = 4
		track.content_margin_bottom = 4
		scrollbar.add_theme_stylebox_override(style_name, track)
	var gutter := Control.new()
	gutter.custom_minimum_size.x = scrollbar.get_combined_minimum_size().x
	head.add_child(gutter)
	_grid.columns = 4
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 0)
	_grid.add_theme_constant_override("v_separation", 0)
	_scroll.add_child(_grid)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.add_theme_color_override("font_color", ToolTheme.MUTED)
	left.add_child(_status)
	var detail_panel := PanelContainer.new()
	detail_panel.custom_minimum_size.x = 380
	detail_panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_panel.add_theme_stylebox_override("panel", ToolTheme.panel())
	body.add_child(detail_panel)
	var detail_scroll := ScrollContainer.new()
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_panel.add_child(detail_scroll)
	_detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail.add_theme_constant_override("separation", 12)
	detail_scroll.add_child(_detail)
	_show_detail({})
	if not _events.is_empty():
		configure(_events, _cards.values(), _updates)

func configure(events: Array, cards: Array, updates: Array) -> void:
	var first_load := _last_month < _first_month
	var selected_id := str(_selected.get("id", ""))
	_events = events
	_updates = updates
	_cards.clear()
	for card: Dictionary in cards:
		_cards[card.id] = card
	_first_month = 0
	_last_month = -1
	for event: Dictionary in events:
		if not Calendar.eligible(event) or Calendar.names(event, _cards).is_empty():
			continue
		var month := Layout.month_number(Calendar.cell(event, updates).left(7))
		_first_month = month if _last_month < _first_month else mini(_first_month, month)
		_last_month = maxi(_last_month, month)
	if not is_node_ready():
		return
	library_count.text = "资料库　%d 条" % events.size()
	year_jump.clear()
	year_jump.add_item("定位年份")
	if _last_month >= _first_month:
		for year in range(int(_first_month / 12.0), int(_last_month / 12.0) + 1):
			year_jump.add_item("%d 年" % year, year)
	_render()
	_selected = {}
	for event: Dictionary in _cells.values():
		if event.get("id", "") == selected_id:
			_selected = event
			break
	if _selected.is_empty() and not _cells.is_empty():
		_select_latest()
	else:
		_select(_selected)
	if first_load and not _selected.is_empty():
		_jump_to.call_deferred(Layout.month_number(Calendar.cell(_selected, _updates).left(7)))

func _change_type(_index: int) -> void:
	_render()
	_select_latest()
	if not _selected.is_empty():
		_jump_to.call_deferred(Layout.month_number(Calendar.cell(_selected, _updates).left(7)))

func _jump_year(index: int) -> void:
	if index > 0:
		_jump_to(year_jump.get_item_id(index) * 12)
		year_jump.select(0)

func _jump_to(month: int) -> void:
	await get_tree().process_frame
	month = clampi(month, _first_month, _last_month)
	if _month_rows.has(month):
		_scroll.scroll_vertical = int(_month_rows[month].position.y)

func _select_latest() -> void:
	var latest: Dictionary = {}
	for event: Dictionary in _cells.values():
		if latest.is_empty() or event.start > latest.start:
			latest = event
	_select(latest)

func _render() -> void:
	for child in _grid.get_children():
		_grid.remove_child(child)
		child.queue_free()
	_buttons.clear()
	_month_rows.clear()
	var event_type := str(type_select.get_item_metadata(type_select.selected)) if type_select.selected > 0 else ""
	var projection := Calendar.project(_events, _cards, _updates, event_type)
	_cells = projection.cells
	for month in range(_first_month, _last_month + 1):
		var month_key := Layout.month_key(month)
		var date := _month_date(month, month == _first_month or month % 12 == 0)
		_grid.add_child(date)
		_month_rows[month] = date
		for slot: String in Calendar.SLOTS:
			var key := "%s:%s" % [month_key, slot]
			var event: Dictionary = _cells.get(key, {})
			var button := Button.new()
			button.custom_minimum_size = Vector2(80, 32)
			button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
			button.add_theme_font_size_override("font_size", 13)
			if calendar_font:
				button.add_theme_font_override("font", calendar_font)
			var names := Calendar.names(event, _cards)
			var visible_event := not event.is_empty()
			button.text = "／".join(names) if visible_event else "—"
			if button.text.length() > 7:
				button.add_theme_font_size_override("font_size", 10)
			button.disabled = not visible_event
			button.toggle_mode = true
			button.set_pressed_no_signal(visible_event and event.get("id", "") == _selected.get("id", ""))
			button.clip_text = true
			var color: Color = TYPE_COLORS.get(event.get("event_type", ""), ToolTheme.SOFT) if visible_event else ToolTheme.SOFT
			button.add_theme_stylebox_override("normal", _cell_style(color, ToolTheme.LINE))
			button.add_theme_stylebox_override("hover", _cell_style(color.lightened(0.2), ToolTheme.MUTED))
			button.add_theme_stylebox_override("pressed", _cell_style(color.darkened(0.05), ToolTheme.INK))
			button.add_theme_stylebox_override("disabled", _cell_style(ToolTheme.SOFT, ToolTheme.LINE))
			button.add_theme_color_override("font_color", ToolTheme.INK)
			if visible_event:
				button.tooltip_text = "%s\n%s ～ %s\n奖励：%s" % [event.title, event.start, event.end, "／".join(names)]
				button.pressed.connect(_select.bind(event))
				button.set_meta("event_id", event.id)
			_grid.add_child(button)
			_buttons[key] = button
	_status.text = "%d 期 · 定例更新旬位" % _cells.size()
	if not projection.conflicts.is_empty():
		_status.text = "存在重复旬位，须先校对资料：" + ", ".join(projection.conflicts)

func _month_date(month: int, show_year: bool) -> Control:
	var date := Control.new()
	date.custom_minimum_size = Vector2(Layout.MONTH_WIDTH, Layout.ROW_HEIGHT)
	if show_year:
		var year := _label(Layout.month_key(month).left(4), 8, ToolTheme.ACCENT)
		year.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		year.size = Vector2(Layout.MONTH_WIDTH, 12)
		date.add_child(year)
	var label := _label("%d 月" % (month % 12 + 1), 12)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.position.y = 14
	label.size = Vector2(Layout.MONTH_WIDTH, 16)
	date.add_child(label)
	return date

func _select(event: Dictionary) -> void:
	_selected = event
	for button: Button in _buttons.values():
		button.set_pressed_no_signal(not event.is_empty() and button.get_meta("event_id", "") == event.get("id", ""))
	_show_detail(event)

func _show_detail(event: Dictionary) -> void:
	for child in _detail.get_children():
		_detail.remove_child(child)
		child.queue_free()
	if event.is_empty():
		_detail.add_child(_label("选择一期活动", 21))
		_detail.add_child(_label("查看宣传图与奖励卡牌。", 14, ToolTheme.MUTED))
		return
	var title := _label(event.title, 21)
	title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail.add_child(title)
	_detail.add_child(_label("%s ～ %s" % [event.start, event.end], 15, ToolTheme.MUTED))
	_detail.add_child(_label(TYPE_NAMES.get(event.get("event_type", ""), "活动"), 13, ToolTheme.MUTED))
	var texture := _local_texture(event.get("banner_path", ""))
	if texture:
		var picture := TextureRect.new()
		picture.texture = texture
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		picture.custom_minimum_size.y = 215
		_detail.add_child(picture)
	else:
		_detail.add_child(_label("暂无已关联的宣传图", 14, ToolTheme.MUTED))
	_detail.add_child(_label("奖励偶像卡", 17))
	for id: String in event.get("reward_card_ids", []):
		var card: Dictionary = _cards.get(id, {})
		if card.is_empty():
			continue
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_detail.add_child(row)
		if asset_resolver and card.has("enza_id"):
			var directory := "idols" if card.type == "P" else "support_idols"
			var path: String = asset_resolver.resolve_external_path("images/content/%s/icon/%s.png" % [directory, card.enza_id])
			var icon_texture := _file_texture(path)
			if icon_texture:
				var icon := TextureRect.new()
				icon.texture = icon_texture
				icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
				icon.custom_minimum_size = Vector2(54, 54)
				icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
				row.add_child(icon)
		var text := _label("%s · %s" % [card.type, card.title], 16)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(text)
	for source: Dictionary in event.get("sources", []):
		if source.has("url"):
			var link := LinkButton.new()
			link.text = source.label
			link.tooltip_text = source.url
			link.add_theme_color_override("font_color", ToolTheme.ACCENT)
			link.add_theme_color_override("font_hover_color", ToolTheme.HOVER_INK)
			link.pressed.connect(func() -> void: OS.shell_open(source.url))
			_detail.add_child(link)
			break

func _local_texture(path: String) -> Texture2D:
	if path.is_empty() or path == "unknown":
		return null
	return _file_texture(ProjectSettings.globalize_path("res://" + path))

func _cell_style(color: Color, border: Color) -> StyleBoxFlat:
	var style := ToolTheme.panel(color, 5, border)
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	style.content_margin_left = 2
	style.content_margin_right = 2
	return style

func _file_texture(path: String) -> Texture2D:
	if path.is_empty() or not FileAccess.file_exists(path):
		return null
	var image := Image.load_from_file(path)
	return ImageTexture.create_from_image(image) if image and not image.is_empty() else null

func _label(text: String, font_size: int, color := ToolTheme.INK) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label
