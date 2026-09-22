extends RefCounted
const JsonStore := preload("res://game/scripts/story/story_json_store.gd")
var path := "user://story_viewer/catalog.json"
var data: Dictionary = {}
var by_path: Dictionary = {}
var error := ""
var writable := true
var _disk_index: Dictionary = {}
var _disk_root := ""

func load_file() -> bool:
	error = ""
	writable = true
	var result := JsonStore.read_json(path)
	if not result.ok:
		if not result.get("missing",false):
			error = result.error
			writable = false
			return false
		data = {"schemaVersion":1,"commuListImported":false,"stories":[],"playlists":[],"favorites":[],"roots":{}}
	else:
		var value: Variant = result.data
		if not value is Dictionary or value.get("schemaVersion") != 1 or not value.get("stories") is Array or not value.get("roots") is Dictionary or not value.get("playlists") is Array or not value.get("favorites") is Array:
			error = "统一剧情 JSON 结构无效：" + path
			writable = false
			return false
		var seen := {}
		for row in value.stories:
			if not row is Dictionary or not row.get("path") is String or not row.get("eventSourceData") is Dictionary or not row.get("tags") is Dictionary or not row.get("scan") is Dictionary or not row.get("reading") is Dictionary:
				error = "剧情条目结构无效：" + path
				writable = false
				return false
			if not row.has("eventId") or not row.get("communicationCategory") is String or row.path.is_absolute_path() or ".." in row.path.split("/") or not row.path.ends_with(".json"):
				error = "条目缺少 ID／分类或包含无效相对路径：" + str(row.path)
				writable = false
				return false
			for scan in row.scan.values():
				if not scan is Dictionary or not scan.get("valid") is bool or not scan.get("issues") is Array:
					error = "扫描状态格式错误：" + str(row.path)
					writable = false
					return false
				for issue in scan.issues:
					if not issue is String:
						error = "扫描诊断必须为文字：" + str(row.path)
						writable = false
						return false
			if seen.has(row.path):
				error = "剧情路径重复：" + str(row.path)
				writable = false
				return false
			for kind in ["category","character","unit"]:
				if not row.tags.get(kind) is Array:
					error = "标签必须是字符串数组：" + str(row.path)
					writable = false
					return false
				for tag in row.tags[kind]:
					if not tag is String:
						error = "标签必须是字符串：" + str(row.path)
						writable = false
						return false
			seen[row.path] = true
		for inventory in value.roots.values():
			if not inventory is Dictionary or not inventory.get("files") is Array:
				error = "资源目录索引格式错误：" + path
				writable = false
				return false
			for file_path in inventory.files:
				if not file_path is String:
					error = "资源索引路径必须为文字：" + path
					writable = false
					return false
		data = value
	_reindex()
	return true

func _reindex() -> void:
	by_path.clear()
	for row in data.get("stories",[]):
		by_path[row.path] = row

func ensure(path_value: String, metadata: Dictionary = {}) -> Dictionary:
	if by_path.has(path_value):
		return by_path[path_value]
	var source: Dictionary = metadata.get("source",{}).duplicate(true)
	if metadata.has("title") and not source.has("eventTitle"):
		source.eventTitle = metadata.title
	var row := {"eventId":path_value.get_file().get_basename(),"communicationCategory":path_value.get_base_dir(),"path":path_value,"group":metadata.get("group",""),"eventSourceData":source,"tags":{"category":[],"character":[],"unit":[]},"tagsInitialized":false,"userAnnotated":false,"scan":{},"reading":{}}
	data.stories.append(row)
	by_path[path_value] = row
	return row

func metadata(row: Dictionary) -> Dictionary:
	var source: Dictionary = row.eventSourceData
	if source.is_empty():
		return {}
	return {"source":source,"title":str(source.get("eventTitle","")),"group":str(row.get("group",""))}

func save() -> bool:
	if not writable:
		return false
	error = JsonStore.write_json(path,data)
	return error.is_empty()

func import_commulist(assets: Node) -> void:
	if not writable:
		return
	_build_disk_index(assets.external("json"))
	_repair_paths()
	if data.get("commuListImported",false):
		return
	var complete := true
	for group in ["card","idol","events"]:
		var original := JsonStore.read_json(assets.fork("assets/data/CommuList_%s.json" % group))
		if not original.ok or not original.data is Array:
			complete = false
			continue
		for item in original.data:
			if not item is Dictionary or not item.has("eventId") or not item.get("eventSourceData") is Dictionary:
				continue
			var source: Dictionary = item.eventSourceData
			var category := "game_event_communications" if group == "events" else "produce_events"
			if group == "idol":
				category = str(source.get("communicationCategory",category))
			var id := str(item.eventId).trim_suffix(".0")
			var actual := _resolve_path(category.path_join(id+".json"))
			if actual.is_empty():
				continue
			var row := ensure(actual,{"source":source,"group":group})
			_merge_metadata(row, {"eventSourceData":source, "group":group})
	for kind in ["playlists","favorites"]:
		var filename := "playlist" if kind == "playlists" else "favorites"
		var result := JsonStore.read_json(assets.fork("assets/data/CommuList_%s.json" % filename))
		if result.ok and result.data is Array and data[kind].is_empty():
			data[kind] = result.data
	data.commuListImported = complete
	save()

func _build_disk_index(root: String) -> void:
	_disk_root = root
	_disk_index.clear()
	_index_folder("")

func _index_folder(relative: String) -> void:
	var dir := DirAccess.open(_disk_root.path_join(relative))
	if dir == null:
		return
	for folder in dir.get_directories():
		if not folder.begins_with(".") and not dir.is_link(folder):
			_index_folder(relative.path_join(folder))
	for file in dir.get_files():
		if file.ends_with(".json"):
			if not _disk_index.has(file):
				_disk_index[file] = []
			_disk_index[file].append(relative.path_join(file))

func _resolve_path(original: String) -> String:
	if FileAccess.file_exists(_disk_root.path_join(original)):
		return original
	var candidates: Array = _disk_index.get(original.get_file(), [])
	# An ambiguous ID never creates a guessed path.
	return str(candidates[0]) if candidates.size() == 1 else ""

func _merge_metadata(target: Dictionary, incoming: Dictionary) -> void:
	for key in incoming.get("eventSourceData", {}):
		if not target.eventSourceData.has(key) or target.eventSourceData[key] == null or str(target.eventSourceData[key]).is_empty():
			target.eventSourceData[key] = incoming.eventSourceData[key]
	if str(target.get("group", "")).is_empty():
		target.group = incoming.get("group", "")
	for key in incoming.get("reading", {}):
		if not target.reading.has(key) or incoming.reading[key] == "已读":
			target.reading[key] = incoming.reading[key]
	if incoming.get("userAnnotated", false) and not target.get("userAnnotated", false):
		target.tags = incoming.tags.duplicate(true)
		target.userAnnotated = true
		target.eventSourceData.merge(incoming.eventSourceData, true)

func _repair_paths() -> void:
	if _disk_index.is_empty():
		return
	var previous := data
	var updated := data.duplicate(true)
	var redirects := {}
	var retained: Array = []
	var archived: Array = []
	var resolved := {}
	var changed := false
	# Prefer existing real-path records before merging aliases or archives.
	for row in updated.stories:
		if FileAccess.file_exists(_disk_root.path_join(row.path)):
			resolved[row.path] = row
	var candidates: Array = updated.stories.duplicate()
	candidates.append_array(updated.get("unresolvedStories", []))
	for index in candidates.size():
		var row: Dictionary = candidates[index]
		var was_archived: bool = index >= updated.stories.size()
		var actual := _resolve_path(row.path)
		if actual.is_empty():
			archived.append(row)
			changed = changed or not was_archived
			continue
		changed = changed or was_archived or actual != row.path
		if actual != row.path:
			redirects[row.path] = actual
		if resolved.has(actual):
			if resolved[actual] != row:
				_merge_metadata(resolved[actual], row)
		else:
			row.path = actual
			row.communicationCategory = actual.get_base_dir()
			resolved[actual] = row
	for row in resolved.values():
		retained.append(row)
	if not changed:
		return
	# Preserve the original catalog, including conflicting annotations, permanently.
	if FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".before-path-repair.bak"):
		if DirAccess.copy_absolute(path, path + ".before-path-repair.bak") != OK:
			error = "路径修复备份失败"
			return
	data = updated
	data.stories = retained
	data.unresolvedStories = archived
	for list in data.playlists:
		if list is Array:
			for i in list.size():
				list[i] = redirects.get(str(list[i]), list[i])
	for i in data.favorites.size():
		var favorite: Variant = data.favorites[i]
		if favorite is String:
			data.favorites[i] = redirects.get(favorite, favorite)
		elif favorite is Dictionary and favorite.has("path"):
			favorite.path = redirects.get(favorite.path, favorite.path)
	_reindex()
	if not save():
		data = previous
		_reindex()
