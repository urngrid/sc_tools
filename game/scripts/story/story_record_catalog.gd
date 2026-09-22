extends Node
## Disk inventory and reading history belong to this module, not card UI state.
signal changed()
signal scan_finished()
signal edited()
const Store := preload("res://game/scripts/story/story_catalog_store.gd")
const Presentation := preload("res://game/scripts/story/story_presentation.gd")
var store: RefCounted
var loaded_from_cache := false
const CATEGORY_NAMES := {"produce_events":"育成／卡牌剧情", "game_event_communications":"活动剧情", "produce_communications":"育成交流", "mypage_communications":"主页交流", "special_communications":"特别交流", "business_unit_communication":"营业组合交流", "produce_communications_promises":"育成约定", "produce_communication_promise_results":"约定结果", "produce_communication_auditions":"试镜交流", "produce_communication_cheers":"应援交流", "produce_communication_judges":"评审交流", "produce_communication_televisions":"电视交流", "support_skills":"支援技能", "!custom":"自定义剧情"}
const STORY_KEYS := ["text", "speaker", "label", "id", "waitType", "charId", "bg", "voice", "select", "nextLabel", "textFrame", "bgm", "effectLabel", "movie"]
var entries: Array[Dictionary] = []
var scanning := false
var processed := 0
var skipped := 0
var files: Array[String] = []
var scan_error := ""
var history_path := "user://story_viewer/reading_history.cfg"
var history := ConfigFile.new()
var _root := ""
var _metadata: Dictionary = {}
var _history_section := ""
var _inventory: Dictionary = {}

func start_scan(root_path: String, metadata: Dictionary, force: bool = false) -> void:
	scanning = false
	_root = root_path.replace("\\", "/").trim_suffix("/")
	_history_section = _root.to_lower().sha256_text()
	_metadata = metadata
	if store == null:
		store = Store.new()
		if history_path != "user://story_viewer/reading_history.cfg":
			store.path = history_path.get_basename() + ".json"
		store.load_file()
	if not store.writable:
		scan_error = store.error
		changed.emit()
		return
	history = ConfigFile.new()
	history.load(history_path)
	entries.clear()
	files.clear()
	processed = 0
	skipped = 0
	scan_error = ""
	loaded_from_cache = false
	_inventory.clear()
	if not DirAccess.dir_exists_absolute(_root):
		scan_error = "资源目录不存在：" + _root
	else:
		_collect("")
	files.sort()
	for path in files:
		_inventory[path] = FileAccess.get_modified_time(_root.path_join(path))
	var cached: Variant = store.data.roots.get(_history_section,{})
	if not force and scan_error.is_empty() and cached is Dictionary and cached.get("complete", false) and cached.get("inventory", {}) == _inventory and cached.get("files") is Array:
		var complete := true
		for path in cached.files:
			if not store.by_path.has(path):
				complete = false
				break
		if complete:
			for path in cached.files:
				entries.append(_entry(store.by_path[path]))
			skipped = int(cached.get("skipped", 0))
			loaded_from_cache = true
			changed.emit()
			scan_finished.emit()
			return
	scanning = not files.is_empty()
	changed.emit()
	if not scanning:
		if scan_error.is_empty():
			_finish_scan()
		scan_finished.emit()

func _collect(relative: String) -> void:
	var directory := DirAccess.open(_root.path_join(relative))
	if directory == null:
		scan_error = "无法读取目录：" + relative
		return
	for folder in directory.get_directories():
		if not folder.begins_with(".") and not directory.is_link(folder):
			_collect(relative.path_join(folder))
	for file in directory.get_files():
		if file.get_extension().to_lower() == "json":
			files.append(relative.path_join(file))

func _process(_delta: float) -> void:
	if not scanning:
		return
	var deadline := Time.get_ticks_msec() + 8
	while processed < files.size():
		var path := files[processed]
		processed += 1
		var parser := JSON.new()
		var error := parser.parse(FileAccess.get_file_as_string(_root.path_join(path)))
		var recognized := false
		if error == OK and parser.data is Array:
			for track in parser.data:
				if track is Dictionary:
					for key in STORY_KEYS:
						if track.has(key):
							recognized = true
							break
				if recognized:
					break
		if recognized or _metadata.has(path) or error != OK:
			var row: Dictionary = store.ensure(path, _metadata.get(path, {}))
			var issues: Array[String] = []
			if not recognized:
				issues.append("JSON 无效" if error != OK else "不是可识别的剧情数组")
			row.scan[_history_section] = {"valid":recognized,"issues":issues,"modifiedTime":FileAccess.get_modified_time(_root.path_join(path))}
			entries.append(_entry(row))
		else:
			skipped += 1
		if Time.get_ticks_msec() >= deadline:
			break
	if processed == files.size():
		scanning = false
		_finish_scan()
		scan_finished.emit()
	changed.emit()

static func describe(path: String, metadata: Dictionary) -> Dictionary:
	var source: Dictionary = metadata.get("source", {})
	var issues: Array[String] = []
	var title := str(metadata.get("title", "")).strip_edges()
	if title.is_empty() and path.begins_with("support_skills/"):
		title = Presentation.title_for(path, source)
	var id := path.get_file().get_basename()
	if title.is_empty() or title == id:
		title = "未命名剧情"
		issues.append("缺标题")
	var character := str(source.get("name", "")) if source.get("name") != null else ""
	var card_name := str(source.get("cardName", ""))
	if character.is_empty() and card_name.contains("】"):
		character = card_name.get_slice("】", 1).strip_edges()
	if character.is_empty():
		character = "未标注角色"
		issues.append("缺角色信息")
	var owner := "未关联卡牌／活动"
	var owner_key := "unassigned"
	if source.has("enzaId"):
		owner_key = "card:" + str(source.enzaId)
		owner = card_name if not card_name.is_empty() else "未命名卡牌"
	elif source.has("albumId"):
		owner_key = "album:" + str(source.get("eventType", "")) + ":" + str(source.albumId)
		owner = str(source.get("eventAlbumName", "未命名活动"))
	elif not metadata.is_empty():
		owner = "角色独立剧情"
		owner_key = "individual"
	if metadata.is_empty():
		issues.append("归属未匹配")
	var category := path.get_base_dir()
	if path.begins_with("support_skills/"):
		category = "support_skills"
	if category.is_empty():
		category = "根目录"
	var category_title := Presentation.category_for(path, source, str(metadata.get("group", "")), str(CATEGORY_NAMES.get(category,category)))
	return {"path":path, "id":id, "title":title, "category":category, "category_title":category_title, "character":character, "owner":owner, "owner_key":owner_key, "image":Presentation.artwork(path, source), "issues":issues, "valid":true}

func _entry(row: Dictionary) -> Dictionary:
	var entry := describe(str(row.path),store.metadata(row))
	# Replace only old automatic category labels. Preserve user-authored tags.
	var old_label := str(CATEGORY_NAMES.get(str(row.path).get_base_dir(), str(row.path).get_base_dir()))
	if not row.get("userAnnotated", false) and row.tags.category == [old_label] and old_label != entry.category_title:
		row.tags.category = [entry.category_title]
	if not row.get("tagsInitialized",false):
		if row.tags.category.is_empty() and row.tags.character.is_empty() and row.tags.unit.is_empty():
			row.tags.category = [entry.category_title]
			row.tags.character = [] if entry.character == "未标注角色" else [entry.character]
		row.tagsInitialized = true
	entry["tags"] = row.tags.duplicate(true)
	if not row.tags.category.is_empty():
		entry.category_title = "、".join(row.tags.category)
	# Structural families stay consistent even when a record has custom tags.
	entry.category_title = Presentation.category_for(str(row.path), row.eventSourceData, str(row.get("group", "")), entry.category_title)
	if not row.tags.character.is_empty():
		entry.character = "、".join(row.tags.character)
		entry.issues.erase("缺角色信息")
	if row.get("userAnnotated",false):
		entry.issues.erase("归属未匹配")
	if row.eventSourceData.has("ownerTitle"):
		entry.owner = str(row.eventSourceData.ownerTitle)
		if not row.eventSourceData.has("enzaId") and not row.eventSourceData.has("albumId"):
			entry.owner_key = "custom:" + entry.owner
	var scan: Dictionary = row.scan.get(_history_section,{})
	entry.valid = bool(scan.get("valid",false))
	entry.issues.append_array(scan.get("issues",[]))
	return entry

func _finish_scan() -> void:
	var paths: Array[String] = []
	for entry in entries:
		paths.append(entry.path)
	store.data.roots[_history_section] = {"assetRoot":_root,"files":paths,"inventory":_inventory.duplicate(),"skipped":skipped,"complete":scan_error.is_empty(),"scannedAt":Time.get_datetime_string_from_system(true)}
	_save_store()

func _save_store() -> bool:
	if store.save():
		return true
	scan_error = store.error
	return false

func status(path: String) -> String:
	if store == null or not store.by_path.has(path):
		return "未读"
	return "已读" if store.by_path[path].reading.get(_history_section, "") == "已读" else "未读"

func set_read(paths: Array[String], read: bool) -> bool:
	if store == null or not store.writable:
		return false
	var previous := {}
	for path in paths:
		if not store.by_path.has(path):
			continue
		var row: Dictionary = store.by_path[path]
		previous[path] = row.reading.duplicate(true)
		row.reading[_history_section] = "已读" if read else "未读"
	if not _save_store():
		for path in previous:
			store.by_path[path].reading = previous[path]
		return false
	changed.emit()
	return true

static func parse_tags(value: String) -> Array[String]:
	var result: Array[String] = []
	for token in value.replace("，",",").replace("、",",").split(","):
		var tag := token.strip_edges()
		if not tag.is_empty() and not result.has(tag):
			result.append(tag)
	return result

func edit_record(path: String, title: String, owner: String, tags: Dictionary) -> bool:
	if store == null or not store.writable or not store.by_path.has(path):
		return false
	var row: Dictionary = store.by_path[path]
	var previous := row.duplicate(true)
	row.eventSourceData.eventTitle = title.strip_edges()
	if not owner.strip_edges().is_empty():
		row.eventSourceData.ownerTitle = owner.strip_edges()
	else:
		row.eventSourceData.erase("ownerTitle")
	row.tags = tags.duplicate(true)
	row.tagsInitialized = true
	row.userAnnotated = true
	if not _save_store():
		row.clear()
		row.merge(previous)
		return false
	for index in entries.size():
		if entries[index].path == path:
			entries[index] = _entry(row)
	edited.emit()
	changed.emit()
	return true
