extends PanelContainer
const UI := preload("res://app/tool_theme.gd")
const Presentation := preload("res://game/scripts/story/story_presentation.gd")
var assets: Node
signal close_requested()
signal play_requested(path: String)
signal refresh_requested()
var catalog: Node
var tree := Tree.new()
var search := LineEdit.new()
var grouping := OptionButton.new()
var status_filter := OptionButton.new()
var summary := Label.new()
var detail := Label.new()
var play: Button
var _timer := Timer.new()
var _nodes: Dictionary = {}
var tag_filters: Dictionary = {}
var edit_button: Button
var editor := ConfirmationDialog.new()
var edit_fields: Dictionary = {}
var edit_error := Label.new()
var editing_path := ""

func setup(model: Node) -> void:
	catalog = model
	var background := StyleBoxFlat.new()
	background.bg_color = UI.PAPER
	add_theme_stylebox_override("panel", background)
	var margin := MarginContainer.new()
	for side in ["left", "top", "right", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 16)
	add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 10)
	margin.add_child(column)
	var header := HBoxContainer.new()
	column.add_child(header)
	var title := Label.new()
	title.text = "剧情阅读记录"
	UI.heading(title, 28)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(title)
	_button(header, "关闭", func() -> void: close_requested.emit())
	search.placeholder_text = "搜索剧情标题、角色、卡牌、原 JSON ID 或路径"
	column.add_child(search)
	var filters := HFlowContainer.new()
	column.add_child(filters)
	for label in ["剧情类别 → 角色", "角色 → 剧情类别"]:
		grouping.add_item(label)
	filters.add_child(grouping)
	for label in ["全部记录", "未读", "已读", "归属／数据待补"]:
		status_filter.add_item(label)
	filters.add_child(status_filter)
	_button(filters, "全部折叠", _collapse)
	_button(filters, "重新扫描", func() -> void: refresh_requested.emit())
	_button(filters, "JSON 所在目录", func() -> void:
		if catalog.store != null:
			OS.shell_open(ProjectSettings.globalize_path(catalog.store.path.get_base_dir())))
	var tags_bar := HFlowContainer.new()
	column.add_child(tags_bar)
	for kind in ["category","character","unit"]:
		var filter := OptionButton.new()
		filter.custom_minimum_size.x = 160
		filter.item_selected.connect(func(_index: int) -> void: refresh())
		tag_filters[kind] = filter
		tags_bar.add_child(filter)
	column.add_child(summary)
	tree.columns = 4
	tree.column_titles_visible = true
	tree.hide_root = true
	tree.select_mode = Tree.SELECT_ROW
	tree.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tree.custom_minimum_size.y = 180
	for index in 4:
		tree.set_column_title(index, ["剧情标题", "原 JSON ID", "阅读状态", "归属／数据标记"][index])
		tree.set_column_expand(index, index == 0 or index == 3)
		tree.set_column_custom_minimum_width(index, [250,135,85,150][index])
		tree.set_column_expand_ratio(index, 3 if index == 0 else 1)
	column.add_child(tree)
	detail.text = "展开分类后选择剧情；双击条目或点击打开剧情。阅读状态不会恢复播放进度。"
	detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(detail)
	var footer := HBoxContainer.new()
	column.add_child(footer)
	play = _button(footer, "打开选中剧情", _play)
	play.disabled = true
	edit_button = _button(footer, "编辑标题／标签", _edit_selected)
	edit_button.disabled = true
	_build_editor()
	_timer.one_shot = true
	_timer.wait_time = 0.2
	add_child(_timer)
	_timer.timeout.connect(refresh)
	search.text_changed.connect(func(_text: String) -> void: _timer.start())
	grouping.item_selected.connect(func(_index: int) -> void: refresh())
	status_filter.item_selected.connect(func(_index: int) -> void: refresh())
	tree.item_collapsed.connect(_expand)
	tree.item_selected.connect(_select)
	tree.item_activated.connect(_activate)
	catalog.changed.connect(_changed)
	visibility_changed.connect(func() -> void:
		if visible:
			refresh())
	refresh()

func _button(parent: Node, label: String, callback: Callable) -> Button:
	var button := Button.new()
	button.text = label
	button.pressed.connect(callback)
	parent.add_child(button)
	return button

func _changed() -> void:
	if catalog.scanning:
		summary.text = "正在扫描资源 JSON：%d / %d；已识别 %d 份剧情" % [catalog.processed,catalog.files.size(),catalog.entries.size()]
	elif visible:
		refresh()

func refresh() -> void:
	if catalog == null:
		return
	tree.clear()
	play.disabled = true
	edit_button.disabled = true
	detail.text = "选择剧情可编辑标题、归属和标签；修改保存在统一 catalog.json。"
	_update_tag_filters()
	_nodes = {}
	var count := 0
	var needle := search.text.to_lower().strip_edges()
	for entry in catalog.entries:
		if not _matches_tags(entry):
			continue
		if not needle.is_empty() and not ("%s %s %s %s %s" % [entry.title,entry.character,entry.owner,entry.id,entry.path]).to_lower().contains(needle):
			continue
		if status_filter.selected in [1,2] and catalog.status(entry.path) != status_filter.get_item_text(status_filter.selected):
			continue
		if status_filter.selected == 3 and entry.issues.is_empty():
			continue
		count += 1
		var keys: Array = ["category:"+entry.category_title,"character:"+entry.character,entry.owner_key]
		var labels: Array = [entry.category_title,entry.character,entry.owner]
		if grouping.selected == 1:
			keys = [keys[1],keys[0],keys[2]]
			labels = [labels[1],labels[0],labels[2]]
		var children: Dictionary = _nodes
		var group: Dictionary
		for index in 3:
			if not children.has(keys[index]):
				children[keys[index]] = {"title":labels[index],"children":{},"entries":[],"count":0,"image":entry.get("image", "") if index == 2 else ""}
			group = children[keys[index]]
			group.count += 1
			children = group.children
		group.entries.append(entry)
	var root := tree.create_item()
	_add_groups(root, _nodes)
	summary.text = "%d / %d 份剧情 · 非剧情 JSON %d 份" % [count,catalog.entries.size(),catalog.skipped]
	if catalog.scanning:
		summary.text += " · 扫描中 %d/%d" % [catalog.processed,catalog.files.size()]
	elif catalog.loaded_from_cache:
		summary.text += " · 已复用本地 JSON"
	if not catalog.scan_error.is_empty():
		summary.text += "\n" + catalog.scan_error
	if count == 0 and not catalog.scanning:
		detail.text = "没有符合条件的剧情。缺少 CommuList 信息的文件会标记归属未匹配，不会按 ID 猜测归属。"

func _add_groups(parent: TreeItem, groups: Dictionary) -> void:
	var keys := groups.keys()
	keys.sort()
	for key in keys:
		var group: Dictionary = groups[key]
		var item := tree.create_item(parent)
		item.set_text(0,"%s（%d）" % [group.title,group.count])
		item.set_tooltip_text(0,str(group.title))
		if assets != null and not str(group.get("image", "")).is_empty():
			item.set_icon(0, Presentation.thumbnail(assets, group.image, Vector2i(200, 64)))
			item.set_icon_max_width(0, 200)
		item.set_metadata(0,{"group":group,"loaded":false})
		item.collapsed = true
		tree.create_item(item) # Lazy children keep large inventories responsive.

func _expand(item: TreeItem) -> void:
	# Native Tree input locks its item list while emitting item_collapsed.
	# Populate after input dispatch; the row may be freed by a pending filter.
	_populate.call_deferred(item.get_instance_id())

func _populate(item_id: int) -> void:
	var item := instance_from_id(item_id) as TreeItem
	if item == null or item.get_tree() != tree:
		return
	var data: Variant = item.get_metadata(0)
	if item.collapsed or not data is Dictionary or not data.has("group") or data.loaded:
		return
	data.loaded = true
	var placeholder := item.get_first_child()
	if placeholder != null:
		placeholder.free()
	var group: Dictionary = data.group
	_add_groups(item, group.children)
	for entry in group.entries:
		var row := tree.create_item(item)
		row.set_text(0,entry.title)
		row.set_text(1,entry.id)
		row.set_custom_color(1,UI.MUTED)
		row.set_text(2,catalog.status(entry.path))
		row.set_text(3,"、".join(entry.issues))
		if not entry.issues.is_empty():
			row.set_custom_color(3,Color("997338"))
		for index in 4:
			row.set_tooltip_text(index,entry.path + "\n" + entry.title + "\n" + "、".join(entry.issues))
		row.set_metadata(0,entry)

func _select() -> void:
	var item := tree.get_selected()
	var data: Variant = item.get_metadata(0) if item != null else null
	play.disabled = not data is Dictionary or not data.has("path") or not data.get("valid",false)
	edit_button.disabled = not data is Dictionary or not data.has("path")
	if data is Dictionary and data.has("path"):
		detail.text = "%s\n%s · %s" % [data.title,data.path,"、".join(data.issues) if not data.issues.is_empty() else "归属已关联"]
		var tags: Dictionary = data.get("tags",{})
		detail.text += "\n分类：%s　角色：%s　组合：%s" % ["、".join(tags.get("category",[])),"、".join(tags.get("character",[])),"、".join(tags.get("unit",[]))]

func _play() -> void:
	_select()
	if not play.disabled:
		# Opening a story changes reading status and rebuilds this tree.
		# Never run that rebuild inside Tree's item_activated callback.
		play_requested.emit.call_deferred(str(tree.get_selected().get_metadata(0).path))

func _activate() -> void:
	var item := tree.get_selected()
	if item == null:
		return
	var data: Variant = item.get_metadata(0)
	if data is Dictionary and data.has("group"):
		item.collapsed = not item.collapsed
	else:
		_play()

func _collapse() -> void:
	var root := tree.get_root()
	if root == null:
		return
	for child in root.get_children():
		child.set_collapsed_recursive(true)

func _update_tag_filters() -> void:
	for kind in tag_filters:
		var filter: OptionButton = tag_filters[kind]
		var previous := filter.get_item_text(filter.selected) if filter.selected > 0 else ""
		var tags: Array[String] = []
		for entry in catalog.entries:
			for tag in entry.get("tags",{}).get(kind,[]):
				if not tags.has(str(tag)):
					tags.append(str(tag))
		tags.sort()
		filter.clear()
		filter.add_item({"category":"全部剧情分类标签","character":"全部角色标签","unit":"全部组合标签"}[kind])
		for tag in tags:
			filter.add_item(tag)
		filter.select(tags.find(previous)+1 if tags.has(previous) else 0)

func _matches_tags(entry: Dictionary) -> bool:
	for kind in tag_filters:
		var filter: OptionButton = tag_filters[kind]
		if filter.selected > 0 and not entry.get("tags",{}).get(kind,[]).has(filter.get_item_text(filter.selected)):
			return false
	return true

func _build_editor() -> void:
	editor.title = "编辑剧情记录"
	editor.ok_button_text = "保存到统一 JSON"
	editor.cancel_button_text = "取消"
	editor.dialog_hide_on_ok = false
	add_child(editor)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation",8)
	editor.add_child(column)
	for key in ["title","owner","category","character","unit"]:
		var label := Label.new()
		label.text = {"title":"剧情标题","owner":"卡牌／活动归属（留空使用原归属）","category":"剧情分类标签（逗号分隔）","character":"角色标签（逗号分隔）","unit":"组合标签（逗号分隔）"}[key]
		column.add_child(label)
		var field := LineEdit.new()
		edit_fields[key] = field
		column.add_child(field)
	edit_error.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	edit_error.custom_minimum_size.x = 320
	column.add_child(edit_error)
	editor.confirmed.connect(_save_edit)

func _edit_selected() -> void:
	var item := tree.get_selected()
	if item == null:
		return
	var entry: Variant = item.get_metadata(0)
	if not entry is Dictionary or not entry.has("path") or catalog.store == null:
		return
	editing_path = entry.path
	var row: Dictionary = catalog.store.by_path[editing_path]
	edit_fields.title.text = str(row.eventSourceData.get("eventTitle",""))
	edit_fields.owner.text = str(row.eventSourceData.get("ownerTitle",""))
	for kind in ["category","character","unit"]:
		edit_fields[kind].text = ", ".join(row.tags[kind])
	edit_error.text = "ID：%s · 修改只影响本地记录，不修改剧情脚本。" % entry.id
	editor.popup_centered(Vector2i(mini(650,int(size.x)-32),440))

func _save_edit() -> void:
	var tags := {}
	for kind in ["category","character","unit"]:
		tags[kind] = catalog.parse_tags(edit_fields[kind].text)
	if catalog.edit_record(editing_path,edit_fields.title.text,edit_fields.owner.text,tags):
		editor.hide()
		_reveal_path(tree.get_root(), editing_path)
	else:
		edit_error.text = "保存失败：" + catalog.scan_error

func _contains_path(group: Dictionary, path: String) -> bool:
	for entry in group.entries:
		if entry.path == path:
			return true
	for child in group.children.values():
		if _contains_path(child,path):
			return true
	return false

func _reveal_path(parent: TreeItem, path: String) -> void:
	if parent == null:
		return
	for item in parent.get_children():
		var data: Variant = item.get_metadata(0)
		if not data is Dictionary:
			continue
		if data.get("path", "") == path:
			item.select(0)
			tree.ensure_cursor_is_visible()
			_select()
			return
		if data.has("group") and _contains_path(data.group,path):
			item.collapsed = false
			_populate(item.get_instance_id())
			_reveal_path(item,path)
			return
