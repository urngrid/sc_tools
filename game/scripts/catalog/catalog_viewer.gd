extends Control

const ToolTheme := preload("res://app/tool_theme.gd")
const Backend := preload("res://game/scripts/catalog/catalog_backend.gd")
const Layout := preload("res://game/scripts/catalog/catalog_calendar_layout.gd")
const MonthRow := preload("res://game/scripts/catalog/catalog_month_row.gd")
const UpdateDialog := preload("res://game/scripts/catalog/catalog_update_dialog.gd")
const Holdings := preload("res://game/scripts/catalog/catalog_holdings.gd")
const FesPairWindow := preload("res://game/scripts/catalog/catalog_fes_pair_window.gd")
const Events := preload("res://game/scripts/catalog/catalog_events.gd")
const AssetResolver := preload("res://game/scripts/assets/external_asset_resolver.gd")
const CALENDAR_FONT_PATH := "res://game/assets/fonts/ShipporiMincho-Regular.ttf"
const CHARACTER_ORDER := [
	"真乃", "灯織", "めぐる", "恋鐘", "摩美々", "咲耶", "結華", "霧子",
	"果穂", "智代子", "樹里", "凛世", "夏葉", "甘奈", "甜花", "千雪",
	"あさひ", "冬優子", "愛依", "透", "円香", "小糸", "雛菜", "にちか",
	"美琴", "ルカ", "羽那", "はるき", "はづき", "ルビー", "かな", "MEMちょ", "あかね",
]
const REMOVED_CATEGORIES := {"出率提升": true, "印章池": true}

var database_path := ""
var _backend := Backend.new()
var _update := UpdateDialog.new()
var _catalog_status := Label.new()
var _mode := OptionButton.new()
var _character_button := Button.new()
var _tag_button := Button.new()
var _character_popup: PopupPanel
var _tag_popup: PopupPanel
var _character_flow := HFlowContainer.new()
var _tag_flow := HFlowContainer.new()
var _clear_tags_button := Button.new()
var _choice := OptionButton.new()
var _detail_rows := VBoxContainer.new()
var _asset_resolver = AssetResolver.new()
var _calendar_font: Font
var _card_preview := PanelContainer.new()
var _card_preview_image := TextureRect.new()
var _card_preview_switch_panel := PanelContainer.new()
var _card_preview_switch := CheckButton.new()
var _preview_fes_pair_button := Button.new()
var _preview_fes_pair_window: Window
var _pool_banner_textures: Array[Texture2D] = []
var _pool_banner_paths: Array[String] = []
var _pool_banner_index := 0
var _pool_banner_switch := Button.new()
var _preview_switch_row: HBoxContainer
var _preview_card_id := ""
var _preview_normal_path := ""
var _preview_fes_path := ""
var _preview_fes_mode := false
var _scroll := ScrollContainer.new()
var _canvas := Control.new()
var _calendar_status := Label.new()
var _update_button := Button.new()
var _tabs := TabContainer.new()
var _holdings := Holdings.new()
var _events := Events.new()
var _tab_counts: Dictionary = {}
var _tag_button_instances: Array[Dictionary] = []
var _character_button_instances: Array[Dictionary] = []

var _records: Dictionary = {}
var _pools: Array = []
var _visible: Array = []
var _calendar_pools: Array = []
var _calendar_updates: Array = []
var _candidates: Array = []
var _rows: Dictionary = {}
var _first_month := 0
var _last_month := -1
var _selected: Dictionary = {}
var _type := ""
var _selected_character := ""
var _selected_tags: Array[String] = []
var _refresh_pending := false
var _loaded := false

func _ready() -> void:
	_calendar_font = ThemeDB.fallback_font
	var font_file := FontFile.new()
	if font_file.load_dynamic_font(ProjectSettings.globalize_path(CALENDAR_FONT_PATH)) == OK:
		_calendar_font = font_file
	ToolTheme.background(self)
	_build_ui()
	_backend.database_path = database_path
	add_child(_backend)
	_backend.completed.connect(_on_backend)
	add_child(_update)
	add_child(_asset_resolver)
	_update.setup(_backend)
	_load_records()

func _build_ui() -> void:
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 18)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	column.add_child(header)
	var heading := _label("卡牌与资料", 25)
	ToolTheme.heading(heading, 26)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	_update_button.text = "全局更新"
	_update_button.pressed.connect(_open_update)
	header.add_child(_update_button)
	_tabs.name = "CatalogTabs"
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.tab_changed.connect(_on_tab_changed)
	_tabs.add_theme_stylebox_override("panel", ToolTheme.panel(Color.WHITE, 10, ToolTheme.LINE))
	_tabs.add_theme_stylebox_override("tab_selected", ToolTheme.panel(Color.WHITE, 8, ToolTheme.LINE))
	_tabs.add_theme_stylebox_override("tab_unselected", ToolTheme.panel(ToolTheme.SOFT, 8, ToolTheme.LINE))
	_tabs.add_theme_stylebox_override("tab_hovered", ToolTheme.panel(Color("f7f2f8"), 8, ToolTheme.LINE))
	_tabs.add_theme_stylebox_override("tab_disabled", ToolTheme.panel(ToolTheme.SOFT, 8, ToolTheme.LINE))
	_tabs.add_theme_color_override("font_selected_color", ToolTheme.INK)
	_tabs.add_theme_color_override("font_unselected_color", ToolTheme.MUTED)
	_tabs.add_theme_color_override("font_hovered_color", ToolTheme.INK)
	column.add_child(_tabs)
	var calendar_page := VBoxContainer.new()
	calendar_page.name = "卡池日历"
	calendar_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_tabs.add_child(calendar_page)
	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 14)
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	calendar_page.add_child(body)
	_build_calendar(body)
	_build_sidebar(body)
	_holdings.name = "卡牌资料"
	_holdings.asset_resolver = _asset_resolver
	_tabs.add_child(_holdings)
	_events.name = "活动资料"
	_events.asset_resolver = _asset_resolver
	_events.calendar_font = _calendar_font
	_tabs.add_child(_events)
	_tab_counts["event"] = _events.library_count
	_add_placeholder_tab("联动素材", "归档联动与演唱会美术并关联本地素材。", "asset")
	_on_tab_changed(_tabs.current_tab)

func _add_placeholder_tab(tab_title: String, description: String, kind: String) -> void:
	var page := VBoxContainer.new()
	page.name = tab_title
	page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_theme_constant_override("separation", 14)
	_tabs.add_child(page)
	var spacer := Control.new()
	spacer.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(spacer)
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.custom_minimum_size = Vector2(300, 150)
	page.add_child(panel)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation", 10)
	panel.add_child(content)
	var heading := _label(tab_title, 22)
	ToolTheme.heading(heading, 22)
	content.add_child(heading)
	var detail := _label(description, 15, ToolTheme.MUTED)
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(detail)
	var count := _label("资料库　0 条", 13, ToolTheme.MUTED)
	content.add_child(count)
	_tab_counts[kind] = count
	var spacer_after := Control.new()
	spacer_after.size_flags_vertical = Control.SIZE_EXPAND_FILL
	page.add_child(spacer_after)

func _on_tab_changed(index: int) -> void:
	if _holdings.get_parent() == _tabs and index == _holdings.get_index():
		_holdings.show_holdings()

func _refresh_tab_counts() -> void:
	for kind: String in _tab_counts:
		var count: Label = _tab_counts[kind]
		count.text = "资料库　%d 条" % _records.get(kind, []).size()

func _build_calendar(body: HBoxContainer) -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = 350
	var edge := ToolTheme.panel()
	edge.content_margin_left = 0
	edge.content_margin_right = 0
	edge.content_margin_top = 0
	edge.content_margin_bottom = 0
	panel.add_theme_stylebox_override("panel", edge)
	body.add_child(panel)
	var calendar := VBoxContainer.new()
	calendar.add_theme_constant_override("separation", 0)
	panel.add_child(calendar)
	var header := HBoxContainer.new()
	header.custom_minimum_size.y = 37
	header.add_theme_constant_override("separation", 0)
	calendar.add_child(header)
	for title in ["月份", "上旬", "中旬", "下旬"]:
		var label := _label(title, 13, ToolTheme.MUTED)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		if title == "月份":
			label.custom_minimum_size.x = Layout.MONTH_WIDTH
		else:
			label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header.add_child(label)
	_scroll.name = "CalendarScroll"
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_ALWAYS
	calendar.add_child(_scroll)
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
	header.add_child(gutter)
	scrollbar.value_changed.connect(func(_value: float) -> void: _queue_months())
	_scroll.resized.connect(_queue_months)
	_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_canvas.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scroll.add_child(_canvas)
	_calendar_status.text = "正在读取资料库…"
	_calendar_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_calendar_status.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_calendar_status.add_theme_color_override("font_color", ToolTheme.MUTED)
	_canvas.add_child(_calendar_status)
	_calendar_status.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_calendar_status.offset_top = 20

func _build_sidebar(body: HBoxContainer) -> void:
	var sidebar := VBoxContainer.new()
	sidebar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sidebar.custom_minimum_size.x = 260
	sidebar.add_theme_constant_override("separation", 12)
	body.add_child(sidebar)
	var filters := _panel(sidebar, "筛选")
	for title in ["全部卡牌", "P 卡", "S 卡"]:
		_mode.add_item(title)
	for filter: OptionButton in [_mode]:
		filter.fit_to_longest_item = false
		filter.item_selected.connect(func(_index: int) -> void:
			_filter_pools()
			_reveal_matches()
		)
		filters.add_child(filter)
	_mode.add_theme_font_size_override("font_size", 13)
	var tag_header := HBoxContainer.new()
	tag_header.add_theme_constant_override("separation", 6)
	_character_button.text = "角色：全部"
	_character_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_character_button.pressed.connect(func() -> void: _show_filter_popup(_character_popup, _character_button))
	tag_header.add_child(_character_button)
	_tag_button.text = "其他标签：全部"
	_tag_button.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tag_button.pressed.connect(func() -> void: _show_filter_popup(_tag_popup, _tag_button))
	tag_header.add_child(_tag_button)
	filters.add_child(tag_header)
	_character_popup = _make_filter_popup("角色筛选", _character_flow, false)
	_tag_popup = _make_filter_popup("其他标签筛选", _tag_flow, true)
	add_child(_character_popup)
	add_child(_tag_popup)
	_character_flow.add_theme_constant_override("h_separation", 5)
	_character_flow.add_theme_constant_override("v_separation", 5)
	_character_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_tag_flow.add_theme_constant_override("h_separation", 5)
	_tag_flow.add_theme_constant_override("v_separation", 5)
	_tag_flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_clear_tags_button.text = "清除"
	_clear_tags_button.pressed.connect(_clear_tag_filters)
	var details := _panel(sidebar, "卡池详情", true)
	_choice.fit_to_longest_item = false
	_choice.item_selected.connect(func(index: int) -> void: _select(_candidates[index]))
	_choice.hide()
	details.add_child(_choice)
	var detail_scroll := ScrollContainer.new()
	detail_scroll.name = "PoolDetails"
	detail_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	detail_scroll.size_flags_stretch_ratio = 1.0
	detail_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	details.add_child(detail_scroll)
	_detail_rows.add_theme_constant_override("separation", 4)
	_detail_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_scroll.add_child(_detail_rows)
	_build_card_preview(details)
	_catalog_status.add_theme_font_size_override("font_size", 13)
	_catalog_status.add_theme_color_override("font_color", ToolTheme.MUTED)
	_catalog_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	sidebar.add_child(_catalog_status)
	var reload := Button.new()
	reload.text = "刷新资料库"
	reload.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	reload.pressed.connect(_load_records)
	sidebar.add_child(reload)
	_select({})

func _label(text: String, size_value: int, ink: Color = ToolTheme.INK) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", size_value)
	label.add_theme_color_override("font_color", ink)
	return label

func _panel(parent: VBoxContainer, title: String, expand := false) -> VBoxContainer:
	var panel := PanelContainer.new()
	if expand:
		panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	parent.add_child(panel)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 7)
	panel.add_child(column)
	column.add_child(_label(title, 16))
	return column

func _make_filter_popup(title: String, flow: Control, include_clear: bool) -> PopupPanel:
	var popup := PopupPanel.new()
	popup.theme = get_theme()
	popup.add_theme_stylebox_override("panel", ToolTheme.panel(Color.WHITE, 10, ToolTheme.LINE))
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 12)
	popup.add_child(margin)
	var content := VBoxContainer.new()
	content.custom_minimum_size = Vector2(300, 220)
	content.add_theme_constant_override("separation", 8)
	margin.add_child(content)
	content.add_child(_label(title, 15))
	if include_clear:
		var header := HBoxContainer.new()
		var hint := _label("可多选", 12, ToolTheme.MUTED)
		hint.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		header.add_child(hint)
		header.add_child(_clear_tags_button)
		content.add_child(header)
	else:
		content.add_child(_label("选择一个角色", 12, ToolTheme.MUTED))
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	content.add_child(scroll)
	scroll.add_child(flow)
	return popup

func _show_filter_popup(popup: PopupPanel, anchor: Control) -> void:
	var screen_id := get_window().current_screen
	var usable := DisplayServer.screen_get_usable_rect(screen_id)
	var popup_size := Vector2i(324, 250).min(usable.size)
	var anchor_pos := Vector2i(anchor.get_screen_position())
	var below := anchor_pos + Vector2i(0, roundi(anchor.size.y) + 4)
	var above := anchor_pos - Vector2i(0, popup_size.y + 4)
	var position := below if below.y + popup_size.y <= usable.end.y else above
	position.x = clampi(position.x, usable.position.x, usable.end.x - popup_size.x)
	position.y = clampi(position.y, usable.position.y, usable.end.y - popup_size.y)
	popup.popup(Rect2i(position, popup_size))

func _load_records() -> void:
	if _backend.request("list"):
		_catalog_status.text = "正在读取资料库…"
		if not _loaded:
			_calendar_status.text = _catalog_status.text

func _on_backend(action: String, result: Dictionary) -> void:
	if action == "preview" or (action == "apply" and not result.has("records")):
		return
	if not result.get("ok", false):
		_catalog_status.text = result.get("error", "资料库读取失败。")
		if not _loaded:
			_calendar_status.text = "资料库读取失败。"
		return
	_loaded = true
	_records = result.records
	_holdings.configure(_records.card, _records.pool)
	_events.configure(_records.event, _records.card, _records.get("calendar_update", []))
	_refresh_tab_counts()
	_catalog_status.text = "资料库　卡池 %d · 卡牌 %d · 活动 %d · 素材 %d" % [
		_records.pool.size(), _records.card.size(), _records.event.size(), _records.asset.size(),
	]
	_refresh_calendar()

func _open_update() -> void:
	_update.popup_centered(Vector2i(mini(int(size.x) - 30, 880), mini(int(size.y) - 30, 570)))
	_update.editor.grab_focus()

func _refresh_calendar() -> void:
	_pools = _records.get("pool", [])
	_calendar_updates = _records.get("calendar_update", [])
	var cards_by_id: Dictionary = {}
	for card: Dictionary in _records.get("card", []):
		cards_by_id[card.id] = card
	var characters: Dictionary = {}
	var tags: Dictionary = {}
	_first_month = 0
	_last_month = -1
	if not _pools.is_empty():
		_first_month = Layout.main_month(_pools[0].start, _pools[0].end, _calendar_updates) if _pools[0].tier == "main" else floori(Layout.boundary(_pools[0].start, false, _calendar_updates) / Layout.SLOTS)
	for pool: Dictionary in _pools:
		var display_start := Layout.main_month(pool.start, pool.end, _calendar_updates) if pool.tier == "main" else floori(Layout.boundary(pool.start, false, _calendar_updates) / Layout.SLOTS)
		var display_end := display_start if pool.tier == "main" else floori(Layout.boundary(pool.end, true, _calendar_updates) / Layout.SLOTS)
		if pool.tier == "main":
			display_end = Layout.main_last_month(pool.start, pool.end, _calendar_updates)
		_first_month = mini(_first_month, display_start)
		_last_month = maxi(_last_month, display_end)
		var pool_type_tags: Array = pool.get("type_tags", []).duplicate()
		for entry: Dictionary in pool.entries:
			var card: Dictionary = cards_by_id.get(entry.get("card_id", ""), {})
			var enza_id: String = str(card.get("enza_id", ""))
			if enza_id.length() == 10:
				entry["rarity_code"] = enza_id.substr(1, 2)
				if entry["rarity_code"] == "03" and "稀有度：SR" not in pool_type_tags:
					pool_type_tags.append("稀有度：SR")
			characters[entry.character] = true
		pool["type_tags"] = pool_type_tags
		for tag: String in pool.tags:
			if not REMOVED_CATEGORIES.has(tag):
				tags[tag] = true
		for tag: String in pool.get("type_tags", []):
			if not REMOVED_CATEGORIES.has(tag):
				tags[tag] = true
		for tag: String in pool.get("character_tags", []):
			characters[tag] = true
	var ordered_characters: Array = []
	for character: String in CHARACTER_ORDER:
		if characters.has(character):
			ordered_characters.append(character)
	var unlisted_characters: Array = []
	for character: String in characters.keys():
		if character not in CHARACTER_ORDER:
			unlisted_characters.append(character)
	unlisted_characters.sort()
	ordered_characters.append_array(unlisted_characters)
	_fill_character_buttons(ordered_characters)
	_fill_tag_buttons(tags.keys())
	_canvas.custom_minimum_size.y = maxi(1, _last_month - _first_month + 1) * Layout.ROW_HEIGHT
	_filter_pools()
	_jump_to.call_deferred(_last_month)

func _fill_character_buttons(values: Array) -> void:
	for child: Node in _character_flow.get_children():
		_character_flow.remove_child(child)
		child.queue_free()
	_character_button_instances.clear()
	if _selected_character not in values:
		_selected_character = ""
	_add_character_choice("全部角色", "")
	for character: String in values:
		_add_character_choice(character, character)
	_update_character_button()

func _add_character_choice(title: String, value: String) -> void:
	var button := Button.new()
	button.text = title
	button.toggle_mode = true
	button.add_theme_font_size_override("font_size", 12)
	_style_chip(button)
	button.button_pressed = value == _selected_character
	button.pressed.connect(func() -> void: _select_character(value))
	_character_flow.add_child(button)
	_character_button_instances.append({"value": value, "button": button})

func _select_character(value: String) -> void:
	_selected_character = value
	_sync_character_buttons()
	_update_character_button()
	_character_popup.hide()
	_filter_pools()
	_reveal_matches()

func _sync_character_buttons() -> void:
	for item: Dictionary in _character_button_instances:
		item.button.button_pressed = item.value == _selected_character

func _update_character_button() -> void:
	_character_button.text = "角色：全部" if _selected_character.is_empty() else "角色：%s" % _selected_character

func _fill_tag_buttons(values: Array) -> void:
	for child: Node in _tag_flow.get_children():
		_tag_flow.remove_child(child)
		child.queue_free()
	_tag_button_instances.clear()
	var available: Array[String] = []
	for value: String in values:
		if not REMOVED_CATEGORIES.has(value) and value not in available:
			available.append(value)
	available.sort()
	var remaining: Array[String] = []
	for tag: String in _selected_tags:
		if tag in available:
			remaining.append(tag)
	_selected_tags = remaining
	for tag: String in available:
		var button := Button.new()
		button.text = tag
		button.toggle_mode = true
		button.add_theme_font_size_override("font_size", 12)
		_style_chip(button)
		button.button_pressed = tag in _selected_tags
		button.pressed.connect(func() -> void: _toggle_tag(tag))
		_tag_flow.add_child(button)
		_tag_button_instances.append({"value": tag, "button": button})
	_update_tag_status()

func _style_chip(button: Button) -> void:
	var normal := ToolTheme.panel(Color.WHITE, 12, ToolTheme.LINE)
	var hover := ToolTheme.panel(ToolTheme.SOFT, 12, ToolTheme.LINE)
	var pressed := ToolTheme.panel(ToolTheme.SELECTED, 12, ToolTheme.ACCENT)
	for style: StyleBoxFlat in [normal, hover, pressed]:
		style.content_margin_left = 8
		style.content_margin_right = 8
		style.content_margin_top = 3
		style.content_margin_bottom = 3
	button.add_theme_stylebox_override("normal", normal)
	button.add_theme_stylebox_override("hover", hover)
	button.add_theme_stylebox_override("pressed", pressed)
	button.add_theme_stylebox_override("hover_pressed", pressed)
	button.add_theme_color_override("font_color", ToolTheme.INK)
	button.add_theme_color_override("font_pressed_color", ToolTheme.HOVER_INK)

func _toggle_tag(tag: String) -> void:
	if tag in _selected_tags:
		_selected_tags.erase(tag)
	else:
		_selected_tags.append(tag)
	_sync_tag_buttons()
	_filter_pools()
	_reveal_matches()

func _clear_tag_filters() -> void:
	_selected_tags.clear()
	_sync_tag_buttons()
	_filter_pools()
	_reveal_matches()

func _sync_tag_buttons() -> void:
	for item: Dictionary in _tag_button_instances:
		item.button.button_pressed = item.value in _selected_tags
	_update_tag_status()

func _update_tag_status() -> void:
	_tag_button.text = "其他标签：全部" if _selected_tags.is_empty() else "其他标签：%d 项" % _selected_tags.size()

func _filter_pools() -> void:
	_type = ["", "P", "S"][maxi(0, _mode.selected)]
	var character := _selected_character
	_visible.clear()
	for pool: Dictionary in _pools:
		if _selected_tags.is_empty() and pool.get("filter_only", false):
			continue
		var all_tags: Array = pool.get("tags", []).duplicate()
		all_tags.append_array(pool.get("type_tags", []))
		all_tags.append_array(pool.get("character_tags", []))
		var has_all_selected_tags := true
		for tag: String in _selected_tags:
			if tag not in all_tags:
				has_all_selected_tags = false
				break
		if not has_all_selected_tags:
			continue
		var matches := false
		for entry: Dictionary in pool.entries:
			if (_type.is_empty() or entry.type == _type) and (character.is_empty() or entry.character == character):
				matches = true
				break
		if matches:
			_visible.append(pool)
	_calendar_pools.clear()
	for pool: Dictionary in _visible:
		if not _selected_tags.is_empty() and pool.get("filter_only", false):
			var filtered_pool := pool.duplicate(true)
			filtered_pool["detail_tier"] = pool.tier
			filtered_pool.tier = "main"
			_calendar_pools.append(filtered_pool)
		else:
			_calendar_pools.append(pool)
	var same_pool: Dictionary = {}
	for pool: Dictionary in _visible:
		if pool.id == _selected.get("id", ""):
			same_pool = pool
			break
	_select_blocks([same_pool] if not same_pool.is_empty() else [])
	for row: Control in _rows.values():
		_canvas.remove_child(row)
		row.queue_free()
	_rows.clear()
	_calendar_status.visible = _visible.is_empty()
	if _loaded:
		_calendar_status.text = "资料库暂无卡池" if _pools.is_empty() else "没有符合筛选条件的卡池"
	_queue_months()

func _jump_to(month: int) -> void:
	_scroll.scroll_vertical = maxi(0, month - _first_month) * Layout.ROW_HEIGHT
	_queue_months()

func _reveal_matches() -> void:
	var first := _first_month + floori(float(_scroll.scroll_vertical) / Layout.ROW_HEIGHT)
	var last := _first_month + floori((_scroll.scroll_vertical + _scroll.size.y) / Layout.ROW_HEIGHT)
	var latest := -1
	for pool: Dictionary in _visible:
		var start := Layout.main_month(pool.start, pool.end, _calendar_updates) if pool.tier == "main" else floori(Layout.boundary(pool.start, false, _calendar_updates) / Layout.SLOTS)
		var end := Layout.main_last_month(pool.start, pool.end, _calendar_updates) if pool.tier == "main" else floori(Layout.boundary(pool.end, true, _calendar_updates) / Layout.SLOTS)
		if start <= last and end >= first:
			return
		latest = maxi(latest, end)
	if latest >= 0:
		_jump_to(latest)

func _queue_months() -> void:
	if not _refresh_pending:
		_refresh_pending = true
		_draw_months.call_deferred()

func _draw_months() -> void:
	_refresh_pending = false
	if _last_month < _first_month:
		return
	var first := maxi(_first_month, _first_month + floori(float(_scroll.scroll_vertical) / Layout.ROW_HEIGHT) - 1)
	var last := mini(_last_month, first + ceili(_scroll.size.y / Layout.ROW_HEIGHT) + 3)
	for month: int in _rows.keys():
		if month < first or month > last:
			_canvas.remove_child(_rows[month])
			_rows[month].queue_free()
			_rows.erase(month)
	var projection := Layout.calendar(_calendar_pools, first, last, _calendar_updates)
	for month in range(first, last + 1):
		if _rows.has(month):
			continue
		var row := MonthRow.new()
		row.name = "Month-" + Layout.month_key(month)
		row.configure(month, month == _first_month or month % 12 == 0, Layout.month_blocks(projection.get(month, {})), _type, _selected_tags.has("稀有度：SR"), _calendar_font)
		row.pool_pressed.connect(_select_blocks)
		_canvas.add_child(row)
		row.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
		row.offset_top = (month - _first_month) * Layout.ROW_HEIGHT
		row.offset_bottom = row.offset_top + Layout.ROW_HEIGHT
		row.select(_selected.get("id", ""))
		_rows[month] = row

func _select_blocks(pools: Array) -> void:
	_candidates = pools
	_choice.clear()
	_choice.visible = pools.size() > 1
	var selected_index := 0
	for index in range(pools.size()):
		var pool: Dictionary = pools[index]
		_choice.add_item(pool.title)
		if pool.id == _selected.get("id", ""):
			selected_index = index
	if not pools.is_empty():
		_choice.select(selected_index)
	_select({} if pools.is_empty() else pools[selected_index])

func _select(pool: Dictionary) -> void:
	_selected = pool
	_clear_card_preview()
	for row: Control in _rows.values():
		row.select(pool.get("id", ""))
	for child: Node in _detail_rows.get_children():
		_detail_rows.remove_child(child)
		child.queue_free()
	if pool.is_empty():
		_add_detail_text("提示", "选择卡池查看角色、日期、标签和来源。")
		return
	var heading := Label.new()
	heading.text = str(pool.title)
	heading.add_theme_font_size_override("font_size", 15)
	heading.add_theme_color_override("font_color", ToolTheme.INK)
	heading.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_detail_rows.add_child(heading)
	_add_detail_text("起止日期", "%s ～ %s" % [pool.start, pool.end])
	for type in ["P", "S"]:
		var entries: Array = []
		for entry: Dictionary in pool.entries:
			if entry.type == type:
				entries.append(entry)
		if not entries.is_empty():
			_add_card_detail_row(type + " 卡", entries)
	_add_detail_tag_row("角色标签", pool.get("character_tags", []))
	if pool.has("catchphrase"):
		_add_detail_text("宣传语", str(pool.catchphrase))
	if pool.has("gasha_id"):
		_add_detail_text("游戏卡池 ID", str(pool.gasha_id))
	if pool.has("banner_path"):
		var banner_path := str(pool.banner_path)
		_add_detail_text("宣传图", banner_path)
		var banner_paths: Array[String] = []
		if banner_path != "unknown":
			banner_paths.append(banner_path)
		for alternate_path: Variant in pool.get("alternate_banner_paths", []):
			banner_paths.append(str(alternate_path))
		_add_pool_banner_preview(banner_paths)
	_add_detail_tag_row("标签", pool.get("tags", []))
	_add_detail_tag_row("类型标签", pool.get("type_tags", []))
	_add_detail_text("ID", str(pool.id))
	for source: Dictionary in pool.sources:
		var value := _new_detail_value("来源")
		var link := str(source.get("url", ""))
		if link.begins_with("https://") or link.begins_with("http://"):
			value.push_color(Color("526a96"))
			value.push_underline()
			value.push_meta(link)
		value.add_text(str(source.get("label", "")))
		if link.begins_with("https://") or link.begins_with("http://"):
			value.pop()
			value.pop()
			value.pop()
		if source.has("reference"):
			value.add_text("　" + str(source.reference))
	var detail_tier: String = pool.get("detail_tier", pool.tier)
	_add_detail_text("卡池类型", "主力池" if detail_tier == "main" else "次级池")

func _find_card(card_id: String) -> Dictionary:
	for card: Dictionary in _records.get("card", []):
		if str(card.get("id", "")) == card_id:
			return card
	return {}

func _add_detail_text(field: String, text: String) -> void:
	_new_detail_value(field).add_text(text)

func _add_pool_banner_preview(relative_paths: Array[String]) -> void:
	_pool_banner_textures.clear()
	_pool_banner_paths.clear()
	_pool_banner_index = 0
	for relative_path: String in relative_paths:
		var clean_path := relative_path.strip_edges().replace("\\", "/")
		if clean_path.is_empty() or clean_path == "unknown":
			continue
		if not clean_path.begins_with("res://"):
			clean_path = "res://" + clean_path.trim_prefix("/")
		var image_path := ProjectSettings.globalize_path(clean_path)
		if not FileAccess.file_exists(image_path):
			continue
		var image := Image.load_from_file(image_path)
		if image == null or image.is_empty():
			continue
		image.generate_mipmaps()
		_pool_banner_textures.append(ImageTexture.create_from_image(image))
		_pool_banner_paths.append(clean_path)
	_show_pool_banner_preview()
	if _pool_banner_textures.size() > 1:
		_pool_banner_switch.visible = true
		_update_pool_banner_switch()

func _cycle_pool_banner() -> void:
	if _pool_banner_textures.size() < 2:
		return
	_pool_banner_index = (_pool_banner_index + 1) % _pool_banner_textures.size()
	_show_pool_banner_preview()
	_update_pool_banner_switch()

func _update_pool_banner_switch() -> void:
	_pool_banner_switch.text = "宣传图 %d / %d　›" % [_pool_banner_index + 1, _pool_banner_textures.size()]

func _show_pool_banner_preview() -> void:
	if _pool_banner_textures.is_empty() or not _preview_card_id.is_empty():
		return
	_card_preview_image.texture = _pool_banner_textures[_pool_banner_index]
	_card_preview_image.tooltip_text = _pool_banner_paths[_pool_banner_index]
	_card_preview_switch_panel.hide()
	_pool_banner_switch.visible = _pool_banner_textures.size() > 1

func _new_detail_row(field: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 8)
	var key := Label.new()
	key.text = field
	key.custom_minimum_size.x = 96
	key.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	key.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	key.clip_text = true
	key.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	key.add_theme_color_override("font_color", ToolTheme.MUTED)
	key.add_theme_font_size_override("font_size", 13)
	row.add_child(key)
	var divider := Label.new()
	divider.text = "│"
	divider.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	divider.add_theme_color_override("font_color", ToolTheme.LINE)
	divider.add_theme_font_size_override("font_size", 13)
	row.add_child(divider)
	return row

func _new_detail_value(field: String) -> RichTextLabel:
	var row := _new_detail_row(field)
	var value := RichTextLabel.new()
	value.selection_enabled = true
	value.fit_content = true
	value.scroll_active = false
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	value.add_theme_font_size_override("normal_font_size", 13)
	value.add_theme_color_override("default_color", ToolTheme.INK)
	value.meta_clicked.connect(_on_detail_meta_clicked)
	row.add_child(value)
	_detail_rows.add_child(row)
	return value

func _add_detail_tag_row(field: String, tags: Array) -> void:
	var visible_tags: Array[String] = []
	for tag: String in tags:
		if not REMOVED_CATEGORIES.has(tag) and tag not in visible_tags:
			visible_tags.append(tag)
	if visible_tags.is_empty():
		return
	var row := _new_detail_row(field)
	var flow := HFlowContainer.new()
	flow.add_theme_constant_override("h_separation", 4)
	flow.add_theme_constant_override("v_separation", 4)
	flow.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	for tag: String in visible_tags:
		var button := Button.new()
		button.text = tag
		button.toggle_mode = true
		button.add_theme_font_size_override("font_size", 12)
		_style_chip(button)
		if field == "角色标签":
			button.button_pressed = tag == _selected_character
			button.pressed.connect(func() -> void: _select_character(tag))
		else:
			button.button_pressed = tag in _selected_tags
			button.pressed.connect(func() -> void: _toggle_tag(tag))
		flow.add_child(button)
	row.add_child(flow)
	_detail_rows.add_child(row)

func _add_card_detail_row(field: String, entries: Array) -> void:
	var value := _new_detail_value(field)
	for index in range(entries.size()):
		if index > 0:
			value.add_text(" · ")
		var entry: Dictionary = entries[index]
		var card_id := str(entry.get("card_id", ""))
		var card := _find_card(card_id)
		if card.is_empty():
			value.add_text(str(entry.get("character", "")))
			continue
		value.push_color(Color("526a96"))
		value.push_underline()
		value.push_meta(card_id)
		value.add_text(str(card.get("title", "")))
		value.pop()
		value.pop()
		value.pop()

func _build_card_preview(parent: VBoxContainer) -> void:
	_card_preview.name = "CardArtPreview"
	_card_preview.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_card_preview.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_card_preview.size_flags_stretch_ratio = 2.0
	_card_preview.custom_minimum_size.y = 320
	var preview_frame := ToolTheme.panel(Color.WHITE, 8, ToolTheme.LINE)
	preview_frame.content_margin_left = 6
	preview_frame.content_margin_right = 6
	preview_frame.content_margin_top = 6
	preview_frame.content_margin_bottom = 6
	_card_preview.add_theme_stylebox_override("panel", preview_frame)
	var preview_column := VBoxContainer.new()
	preview_column.add_theme_constant_override("separation", 4)
	_card_preview.add_child(preview_column)
	_preview_switch_row = HBoxContainer.new()
	_preview_switch_row.custom_minimum_size.y = 42
	preview_column.add_child(_preview_switch_row)
	var switch_spacer := Control.new()
	switch_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_preview_switch_row.add_child(switch_spacer)
	_preview_fes_pair_button.text = "查看同主题 Fes 拼图"
	_preview_fes_pair_button.add_theme_font_size_override("font_size", 12)
	_preview_fes_pair_button.pressed.connect(_open_preview_fes_pair)
	_preview_fes_pair_button.hide()
	_preview_switch_row.add_child(_preview_fes_pair_button)
	_card_preview_switch_panel.custom_minimum_size = Vector2(128, 40)
	_card_preview_switch_panel.size_flags_horizontal = Control.SIZE_SHRINK_END
	_card_preview_switch_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	var switch_style := ToolTheme.panel(Color("f7f2f8"), 8, ToolTheme.LINE)
	switch_style.content_margin_left = 4
	switch_style.content_margin_right = 4
	switch_style.content_margin_top = 2
	switch_style.content_margin_bottom = 2
	_card_preview_switch_panel.add_theme_stylebox_override("panel", switch_style)
	_preview_switch_row.add_child(_card_preview_switch_panel)
	_pool_banner_switch.text = "下一张宣传图　›"
	_pool_banner_switch.visible = false
	_pool_banner_switch.pressed.connect(_cycle_pool_banner)
	_pool_banner_switch.add_theme_font_size_override("font_size", 12)
	_preview_switch_row.add_child(_pool_banner_switch)
	var preview_aspect := AspectRatioContainer.new()
	preview_aspect.ratio = 16.0 / 9.0
	preview_aspect.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_aspect.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_column.add_child(preview_aspect)
	var preview_surface := Control.new()
	preview_surface.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_surface.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_aspect.add_child(preview_surface)
	var backdrop := ColorRect.new()
	backdrop.color = ToolTheme.SOFT
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	preview_surface.add_child(backdrop)
	_card_preview_image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_card_preview_image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_card_preview_image.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_card_preview_image.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_card_preview_image.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	preview_surface.add_child(_card_preview_image)
	_card_preview_switch.text = "Fes Idol"
	_card_preview_switch.tooltip_text = "切换普通卡面与 Fes Idol 卡面"
	_card_preview_switch.button_pressed = false
	_card_preview_switch.toggled.connect(_set_card_preview_mode)
	_card_preview_switch.add_theme_font_size_override("font_size", 13)
	_card_preview_switch_panel.hide()
	_card_preview_switch_panel.add_child(_card_preview_switch)
	parent.add_child(_card_preview)

func _on_detail_meta_clicked(meta: Variant) -> void:
	var link := str(meta)
	if link.begins_with("https://") or link.begins_with("http://"):
		OS.shell_open(link)
	else:
		_select_preview_card(link)

func _select_preview_card(card_id: String) -> void:
	var card := _find_card(card_id)
	if card.is_empty():
		return
	var enza_id := str(card.get("enza_id", "")).trim_suffix(".0")
	if enza_id.length() != 10 or not enza_id.is_valid_int():
		return
	var category := "support_idols" if str(card.get("type", "")) == "S" or enza_id.begins_with("2") else "idols"
	_preview_card_id = card_id
	_preview_normal_path = _asset_resolver.resolve_external_path("images/content/%s/card/%s.jpg" % [category, enza_id])
	_preview_fes_path = _fes_card_path(enza_id) if category == "idols" else ""
	var has_fes_card := category == "idols" and not _preview_fes_path.is_empty() and FileAccess.file_exists(_preview_fes_path)
	_card_preview_switch_panel.visible = has_fes_card
	_pool_banner_switch.hide()
	_preview_fes_mode = false
	_card_preview_switch.set_pressed_no_signal(false)
	_load_selected_card_image()

func _set_card_preview_mode(show_fes: bool) -> void:
	if _preview_card_id.is_empty():
		return
	_preview_fes_mode = show_fes and not _preview_fes_path.is_empty() and FileAccess.file_exists(_preview_fes_path)
	_card_preview_switch.set_pressed_no_signal(_preview_fes_mode)
	_load_selected_card_image()

func _load_selected_card_image() -> void:
	var image_path := _preview_fes_path if _preview_fes_mode else _preview_normal_path
	_card_preview_image.texture = _load_preview_texture(image_path)
	_preview_fes_pair_button.hide()
	if _preview_fes_mode and _card_preview_image.texture != null:
		var card := _find_card(_preview_card_id)
		var partner := _find_card(str(card.get("same_theme_card_id", "")))
		_preview_fes_pair_button.visible = FileAccess.file_exists(_fes_card_path(str(partner.get("enza_id", ""))))

func _load_preview_texture(image_path: String) -> Texture2D:
	if image_path.is_empty() or not FileAccess.file_exists(image_path):
		return null
	var image := Image.load_from_file(image_path)
	if image == null or image.is_empty():
		return null
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

func _fes_card_path(enza_id: String) -> String:
	enza_id = enza_id.trim_suffix(".0")
	if enza_id.is_empty():
		return ""
	return _asset_resolver.resolve_external_path("images/content/idols/fes_card/%s.jpg" % enza_id)

func _open_preview_fes_pair() -> void:
	if not _preview_fes_pair_button.visible:
		return
	var card := _find_card(_preview_card_id)
	var partner_id := str(card.get("same_theme_card_id", ""))
	var partner := _find_card(partner_id)
	var partner_art := _load_preview_texture(_fes_card_path(str(partner.get("enza_id", ""))))
	if partner_art == null:
		_preview_fes_pair_button.hide()
		return
	if _preview_fes_pair_window == null:
		_preview_fes_pair_window = FesPairWindow.new()
		_preview_fes_pair_window.theme = get_theme()
		_preview_fes_pair_window.partner_pressed.connect(func(id: String) -> void:
			_select_preview_card(id)
			_set_card_preview_mode(true)
		)
		add_child(_preview_fes_pair_window)
	var side := str(card.get("fes_pair_side", ""))
	var current_first := side in ["left", "top"]
	var first := _card_preview_image.texture if current_first else partner_art
	var second := partner_art if current_first else _card_preview_image.texture
	_preview_fes_pair_window.show_pair(first, second, side in ["top", "bottom"], partner_id, partner.title)

func _clear_card_preview() -> void:
	_preview_card_id = ""
	_preview_normal_path = ""
	_preview_fes_path = ""
	_preview_fes_mode = false
	_pool_banner_textures.clear()
	_pool_banner_paths.clear()
	_pool_banner_index = 0
	_card_preview_image.texture = null
	_card_preview_image.tooltip_text = ""
	_card_preview_switch_panel.hide()
	_preview_fes_pair_button.hide()
	_pool_banner_switch.hide()
	_card_preview_switch.set_pressed_no_signal(false)
