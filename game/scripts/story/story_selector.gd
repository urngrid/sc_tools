extends VBoxContainer
signal selected(path: String)
signal reader_requested(path: String)
signal reactions_requested()
signal back_requested()
signal records_requested()
signal diagnostics_requested()
const UI := preload("res://app/tool_theme.gd")
const Presentation := preload("res://game/scripts/story/story_presentation.gd")
const GROUPS := ["", "produce", "support", "idol", "events", "skills"]
var records: Node
var _read_labels: Dictionary = {}
var _mark_all: Button
var assets: Node
var library: RefCounted
var path_edit := LineEdit.new()
var _search := LineEdit.new()
var _group := OptionButton.new()
var _owner_scroll := ScrollContainer.new()
var _owner_rows := VBoxContainer.new()
var _character_sections: Dictionary = {}
var _collapsed: Dictionary = {}
var _owner_buttons: Array[Button] = []
var _image_queue: Array[WeakRef] = []
var _preview := TextureRect.new()
var _title := Label.new()
var _subtitle := Label.new()
var _source_info := Label.new()
var _count := Label.new()
var _matches: Array[Dictionary] = []
var _owners: Array[Dictionary] = []
var _episodes: Array[Dictionary] = []
var _episode_rows := VBoxContainer.new()
var _dialog := FileDialog.new()
var _favorites := OptionButton.new()
var _tabs: Array[Button] = []
var _play: Button
var _read: Button
var _episode_scroll := ScrollContainer.new()
var _episode_buttons: Array[Button] = []
var _owner_key := ""
var _open_hint := Label.new()

func setup(source: Node, catalog: RefCounted, last_path: String) -> void:
	assets = source
	library = catalog
	add_theme_constant_override("separation", 12)
	var header := HBoxContainer.new()
	add_child(header)
	button(header, "‹  关闭工具", func() -> void: back_requested.emit())
	var heading := Label.new()
	heading.text = "剧情相册"
	UI.heading(heading, 30)
	heading.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(heading)
	button(header, "阅读记录", func() -> void: records_requested.emit())
	button(header, "反应预览", func() -> void: reactions_requested.emit())
	button(header, "诊断", func() -> void: diagnostics_requested.emit())
	var tabs := HFlowContainer.new()
	tabs.add_theme_constant_override("h_separation", 6)
	add_child(tabs)
	var labels := ["全部剧情", "Produce 卡", "Support 卡", "角色剧情", "活动剧情", "支援技能"]
	for index in labels.size():
		_group.add_item(labels[index])
		var tab := button(tabs, labels[index], func() -> void:
			_group.select(index)
			_filter())
		tab.toggle_mode = true
		_tabs.append(tab)
	_group.hide()
	add_child(_group)
	_search.placeholder_text = "搜索剧情、卡牌、活动、角色或 ID…"
	_search.clear_button_enabled = true
	add_child(_search)
	_search.text_changed.connect(func(_value: String) -> void: _filter())
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 12)
	add_child(body)
	var owners := VBoxContainer.new()
	owners.custom_minimum_size.x = 552
	owners.size_flags_stretch_ratio = 1.55
	owners.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(owners)
	owners.add_child(_count)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	var info := PanelContainer.new()
	info.add_theme_stylebox_override("panel", UI.panel(UI.SOFT, 10, UI.LINE))
	owners.add_child(info)
	var info_column := Control.new()
	info_column.custom_minimum_size.y = 84
	info_column.clip_contents = true
	info.add_child(info_column)
	UI.heading(_title, 22)
	info_column.add_child(_title)
	_title.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_title.offset_bottom = 56
	_title.max_lines_visible = 2
	_title.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_source_info.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_source_info.add_theme_color_override("font_color", UI.INK)
	info_column.add_child(_source_info)
	_source_info.set_anchors_and_offsets_preset(Control.PRESET_TOP_WIDE)
	_source_info.offset_top = 60
	_source_info.offset_bottom = 84
	_owner_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_owner_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	owners.add_child(_owner_scroll)
	_owner_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_owner_rows.add_theme_constant_override("separation", 8)
	_owner_scroll.add_child(_owner_rows)
	var details := PanelContainer.new()
	details.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	details.size_flags_stretch_ratio = 1.0
	details.custom_minimum_size.x = 320
	body.add_child(details)
	var detail_column := VBoxContainer.new()
	detail_column.add_theme_constant_override("separation", 10)
	details.add_child(detail_column)
	_preview.custom_minimum_size = Vector2(0, 106)
	_preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	detail_column.add_child(_preview)
	_subtitle.add_theme_color_override("font_color", UI.MUTED)
	detail_column.add_child(_subtitle)
	_episode_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_episode_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	detail_column.add_child(_episode_scroll)
	_episode_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_episode_rows.add_theme_constant_override("separation", 8)
	_episode_scroll.add_child(_episode_rows)
	_open_hint.text = "选择章节后播放，或打开文字阅读。"
	_open_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_open_hint.add_theme_color_override("font_color", UI.MUTED)
	detail_column.add_child(_open_hint)
	var actions := HBoxContainer.new()
	detail_column.add_child(actions)
	_play = button(actions, "▷  播放剧情", _open)
	_read = button(actions, "文字阅读", func() -> void: reader_requested.emit(path_edit.text.strip_edges()))
	_play.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_read.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_mark_all = button(actions, "全设为已读", _mark_current_read)
	_build_direct_controls(last_path)
	_filter()

func _build_direct_controls(last_path: String) -> void:
	var extra := VBoxContainer.new()
	var toggle := button(self, "路径与收藏  ▾", func() -> void: extra.visible = not extra.visible)
	toggle.alignment = HORIZONTAL_ALIGNMENT_LEFT
	extra.hide()
	add_child(extra)
	var direct := HBoxContainer.new()
	extra.add_child(direct)
	path_edit.placeholder_text = "produce_events/202100711.json，或 类型/ID"
	path_edit.text = last_path
	path_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	direct.add_child(path_edit)
	path_edit.text_submitted.connect(func(_value: String) -> void: _open())
	button(direct, "打开", _open)
	button(direct, "本地文件", func() -> void: _dialog.popup_centered_ratio())
	button(direct, "清除", func() -> void: path_edit.clear())
	_dialog.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	_dialog.access = FileDialog.ACCESS_FILESYSTEM
	_dialog.filters = PackedStringArray(["*.json ; 剧情 JSON"])
	add_child(_dialog)
	_dialog.file_selected.connect(func(path: String) -> void:
		path_edit.text = path
		selected.emit(path))
	_favorites.add_item("收藏剧情")
	for favorite in library.favorites:
		var path := str(favorite.get("path", "")) if favorite is Dictionary else str(favorite)
		_favorites.add_item(path)
	extra.add_child(_favorites)
	_favorites.item_selected.connect(func(index: int) -> void:
		if index > 0:
			path_edit.text = _favorites.get_item_text(index))

static func button(parent: Node, title: String, callback: Callable) -> Button:
	var result := Button.new()
	result.text = title
	result.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	result.pressed.connect(callback)
	parent.add_child(result)
	return result

func _filter() -> void:
	for index in _tabs.size():
		_tabs[index].set_pressed_no_signal(index == _group.selected)
	_matches = library.search(_search.text, GROUPS[_group.selected])
	_owners.clear()
	var by_owner := {}
	var image_available := {}
	for entry in _matches:
		var image_path: String = entry.image
		if not image_available.has(image_path):
			image_available[image_path] = not image_path.is_empty() and FileAccess.file_exists(assets.external(image_path.trim_prefix("/")))
		var illustrated: bool = entry.group in ["produce", "support", "events"] and image_available[image_path]
		var album: bool = Presentation.marathon_number(entry.path, entry.source) > 0 or (entry.group == "events" and str(entry.source.get("albumId", "")).strip_edges() != "")
		var key: String = entry.owner_key if illustrated or album else "story:" + entry.path
		var character := Presentation.character_for(entry)
		var title: String = entry.owner_title if illustrated or album else entry.title
		if entry.group in ["idol", "other", "skills"]:
			title = Presentation.family_for(entry)
			key = "scenario:" + character + ":" + title
		if not by_owner.has(key):
			var owner := {"key":key, "title":title, "image":image_path if illustrated else "", "group":entry.group, "character":character, "entries":[]}
			by_owner[key] = owner
			_owners.append(owner)
		by_owner[key].entries.append(entry)
	for child in _owner_rows.get_children():
		_owner_rows.remove_child(child)
		child.queue_free()
	_character_sections.clear()
	_owner_buttons.clear()
	_count.text = "%d 个条目 · %d 份剧情" % [_owners.size(), _matches.size()]
	_build_owner_rows()
	if not _owners.is_empty():
		var index := 0
		for candidate in _owners.size():
			if _owners[candidate].key == _owner_key:
				index = candidate
		_select(index)
	else:
		_episodes.clear()
		_clear_episodes()
		_preview.texture = null
		_preview.hide()
		_title.text = "没有匹配的剧情"
		_source_info.text = ""
		_subtitle.text = "试试其他分类或搜索词"
		_play.disabled = true
		_read.disabled = true

func _build_owner_rows() -> void:
	for index in _owners.size():
		var owner: Dictionary = _owners[index]
		var character: String = owner.character
		if not _character_sections.has(character):
			var section := VBoxContainer.new()
			_owner_rows.add_child(section)
			var content := VBoxContainer.new()
			var banners := GridContainer.new()
			banners.columns = 2
			banners.add_theme_constant_override("h_separation", 10)
			banners.add_theme_constant_override("v_separation", 10)
			var texts := VBoxContainer.new()
			texts.add_theme_constant_override("separation", 6)
			var grid := GridContainer.new()
			grid.columns = 6
			grid.add_theme_constant_override("h_separation", 6)
			grid.add_theme_constant_override("v_separation", 6)
			var header := button(section, character, func() -> void: pass)
			header.alignment = HORIZONTAL_ALIGNMENT_LEFT
			header.toggle_mode = true
			header.set_pressed_no_signal(not _collapsed.get(character, _character_sections.size() > 0))
			header.text = ("▾  " if header.button_pressed else "▸  ") + character
			header.toggled.connect(func(expanded: bool) -> void:
				_collapsed[character] = not expanded
				content.visible = expanded
				header.text = ("▾  " if expanded else "▸  ") + character)
			section.add_child(content)
			content.add_child(grid)
			content.add_child(banners)
			var indent := MarginContainer.new()
			indent.add_theme_constant_override("margin_left", 24)
			content.add_child(indent)
			indent.add_child(texts)
			content.visible = header.button_pressed
			_character_sections[character] = {"grid":grid, "banners":banners, "texts":texts, "content":content, "header":header}
		var illustrated: bool = not owner.image.is_empty()
		var banner: bool = illustrated and owner.group == "events"
		var target: Container = _character_sections[character].grid if illustrated else _character_sections[character].texts
		if banner:
			target = _character_sections[character].banners
		var tile := button(target, "", _select.bind(index))
		tile.toggle_mode = true
		tile.custom_minimum_size = Vector2(240, 112) if banner else (Vector2(80, 84) if illustrated else Vector2(0, 48))
		tile.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tile.tooltip_text = owner.title
		tile.mouse_entered.connect(func() -> void: _show_info(owner))
		tile.focus_entered.connect(func() -> void: _show_info(owner))
		tile.mouse_exited.connect(_restore_title)
		tile.set_meta("image_path", owner.image)
		tile.set_meta("image_bounds", Vector2i(640, 220) if banner else Vector2i(144, 144))
		if illustrated:
			tile.visibility_changed.connect(_queue_image.bind(tile), CONNECT_DEFERRED)
			_queue_image.call_deferred(tile)
		tile.expand_icon = true
		tile.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tile.add_theme_constant_override("icon_max_width", 320 if banner else 72)
		for state in ["normal", "hover", "pressed", "hover_pressed"]:
			var fill: Color = UI.SELECTED if state in ["pressed", "hover_pressed"] else Color.TRANSPARENT
			var style := UI.panel(fill, 8, Color.TRANSPARENT)
			style.content_margin_left = 4
			style.content_margin_right = 4
			style.content_margin_top = 4
			style.content_margin_bottom = 4
			tile.add_theme_stylebox_override(state, style)
		if not illustrated:
			var label := Label.new()
			label.text = owner.title
			label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			label.mouse_filter = Control.MOUSE_FILTER_IGNORE
			tile.add_child(label)
			label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			label.offset_left = 12
			label.offset_right = -12
			label.offset_top = 10
			label.offset_bottom = -10
			label.minimum_size_changed.connect(func() -> void: tile.custom_minimum_size.y = maxf(48, label.get_minimum_size().y + 20))
			tile.add_theme_stylebox_override("normal", UI.panel(Color.WHITE, 8, UI.LINE))
			tile.add_theme_stylebox_override("hover", UI.panel(UI.SOFT, 8, UI.LINE))
		_owner_buttons.append(tile)

func _queue_image(tile: Button) -> void:
	# Both first appearance and manual expansion arrive here after tree changes.
	if not is_instance_valid(tile) or not tile.is_visible_in_tree() or tile.icon != null:
		return
	if tile.get_meta("image_queued", false) or tile.get_meta("image_attempted", false):
		return
	tile.set_meta("image_queued", true)
	_image_queue.append(weakref(tile))
	set_process(true)

func _process(_delta: float) -> void:
	var deadline := Time.get_ticks_usec() + 4000
	while not _image_queue.is_empty():
		var reference: WeakRef = _image_queue.pop_front()
		var tile: Button = reference.get_ref()
		if not is_instance_valid(tile):
			continue
		tile.set_meta("image_queued", false)
		if not tile.is_visible_in_tree() or tile.icon != null:
			continue
		tile.set_meta("image_attempted", true)
		tile.icon = Presentation.thumbnail(assets, tile.get_meta("image_path"), tile.get_meta("image_bounds"))
		if Time.get_ticks_usec() >= deadline:
			break
	set_process(not _image_queue.is_empty())

func _show_info(owner: Dictionary, selected_path: String = "") -> void:
	_title.text = owner.title
	_title.tooltip_text = owner.title
	var paths := PackedStringArray()
	for entry in owner.entries:
		paths.append(str(entry.path).get_file().get_basename())
	_source_info.text = "源文件 ID：" + (selected_path.get_file().get_basename() if not selected_path.is_empty() else " / ".join(paths.slice(0, 4)) + (" …" if paths.size() > 4 else ""))
	_source_info.tooltip_text = selected_path if not selected_path.is_empty() else str(owner.entries[0].path)

func _restore_title() -> void:
	for owner in _owners:
		if owner.key == _owner_key:
			_show_info(owner, path_edit.text)
			return

func _select(index: int) -> void:
	if index < 0 or index >= _owners.size():
		return
	var owner: Dictionary = _owners[index]
	_owner_key = owner.key
	for candidate in _owner_buttons.size():
		_owner_buttons[candidate].set_pressed_no_signal(candidate == index)
	_preview.custom_minimum_size.y = 150 if owner.group == "events" else 106
	_preview.texture = Presentation.thumbnail(assets, owner.image, Vector2i(640, 160))
	_preview.visible = _preview.texture != null
	_show_info(owner)
	_subtitle.text = Presentation.GROUP_LABELS.get(owner.group, "剧情")
	_episodes.assign(owner.entries)
	_clear_episodes()
	_build_episodes()
	_episode_scroll.scroll_vertical = 0
	if not _episodes.is_empty():
		_select_episode(0)

func _clear_episodes() -> void:
	for child in _episode_rows.get_children():
		_episode_rows.remove_child(child)
		child.queue_free()
	_episode_buttons.clear()
	_read_labels.clear()
	if _mark_all != null:
		_mark_all.disabled = _episodes.is_empty()

func _build_episodes() -> void:
	for index in _episodes.size():
		var entry: Dictionary = _episodes[index]
		var line := HBoxContainer.new()
		_episode_rows.add_child(line)
		var row := button(line, "", _select_episode.bind(index))
		row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var content := HBoxContainer.new()
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(content)
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.offset_left = 12
		content.offset_right = -12
		content.add_theme_constant_override("separation", 8)
		var star := Label.new()
		star.text = "\u2726"
		star.mouse_filter = Control.MOUSE_FILTER_IGNORE
		star.add_theme_color_override("font_color", Color.WHITE)
		star.add_theme_stylebox_override("normal", UI.panel(UI.ACCENT, 6, UI.ACCENT))
		star.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		content.add_child(star)
		var caption := Label.new()
		caption.text = Presentation.episode_marker(entry, index) + "  " + entry.title
		caption.mouse_filter = Control.MOUSE_FILTER_IGNORE
		caption.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		caption.add_theme_color_override("font_color", UI.INK)
		content.add_child(caption)
		row.toggle_mode = true
		row.alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.custom_minimum_size.y = 50
		row.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		row.tooltip_text = entry.title + "\n" + entry.path
		row.add_theme_stylebox_override("normal", UI.panel(UI.SOFT, 12, UI.SOFT))
		var state := Label.new()
		state.mouse_filter = Control.MOUSE_FILTER_IGNORE
		state.add_theme_color_override("font_color", UI.INK)
		content.add_child(state)
		_read_labels[entry.path] = state
		var menu := MenuButton.new()
		menu.text = "⋯"
		menu.tooltip_text = "阅读记录标注"
		menu.custom_minimum_size.x = 42
		line.add_child(menu)
		var popup := menu.get_popup()
		popup.add_check_item("标为已读", 1)
		popup.add_check_item("标为未读", 0)
		popup.about_to_popup.connect(func() -> void:
			var read: bool = records != null and records.status(entry.path) == "已读"
			popup.set_item_checked(0, read)
			popup.set_item_checked(1, not read))
		popup.id_pressed.connect(func(id: int) -> void:
			var paths: Array[String] = [str(entry.path)]
			_set_read(paths, id == 1))
		_episode_buttons.append(row)
	_refresh_read_labels()

func _refresh_read_labels() -> void:
	for path in _read_labels:
		_read_labels[path].text = records.status(path) if records != null else "未读"

func _set_read(paths: Array[String], read: bool) -> void:
	if records != null and records.set_read(paths, read):
		_refresh_read_labels()
	else:
		_open_hint.text = "阅读标注保存失败，请检查诊断。"

func _mark_current_read() -> void:
	var paths: Array[String] = []
	for entry in _episodes:
		paths.append(str(entry.path))
	_set_read(paths, true)

func _select_episode(index: int) -> void:
	path_edit.text = _episodes[index].path
	_restore_title()
	for candidate in _episode_buttons.size():
		_episode_buttons[candidate].set_pressed_no_signal(candidate == index)
	_open_hint.text = "已选择：" + _episodes[index].title
	_play.disabled = false
	_read.disabled = false

func _open() -> void:
	var path := path_edit.text.strip_edges().replace("\\", "/")
	if path.is_empty():
		return
	if path.is_valid_int():
		path = "produce_events/" + path
	if not path.ends_with(".json"):
		path += ".json"
	selected.emit(path)
