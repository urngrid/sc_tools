extends Node
signal changed()
signal diagnostic(message: String)
const MASTER := "https://raw.githubusercontent.com/biuuu/ShinyColors/gh-pages/story.json"
const CSV_URL := "https://raw.githubusercontent.com/biuuu/ShinyColors/gh-pages/data/story/%s.csv"
var table: Dictionary = {}
var notes: Dictionary = {}
var _request: HTTPRequest
var _generation := 0
var _path := ""
var _assets: Node

static func csv_rows(text: String) -> Array:
	var rows: Array = []
	var row: Array[String] = []
	var field := ""
	var quoted := false
	var index := 0
	text = text.trim_prefix("\uFEFF")
	while index < text.length():
		var c := text[index]
		if c == '"':
			if quoted and index + 1 < text.length() and text[index + 1] == '"':
				field += '"'
				index += 1
			else:
				quoted = not quoted
		elif c == "," and not quoted:
			row.append(field)
			field = ""
		elif c in ["\r", "\n"] and not quoted:
			row.append(field)
			rows.append(row)
			row = []
			field = ""
			if c == "\r" and index + 1 < text.length() and text[index + 1] == "\n":
				index += 1
		else:
			field += c
		index += 1
	if not field.is_empty() or not row.is_empty():
		row.append(field)
		rows.append(row)
	return rows

static func normalize(text: String) -> String:
	return text.replace("\\n", "\n").replace("\r\n", "\n").replace("\r", "\n")

func begin(path: String, assets: Node, refresh: bool = false, remote: bool = true) -> void:
	_generation += 1
	var generation := _generation
	if _request != null:
		_request.cancel_request()
		_request.queue_free()
		_request = null
	_assets = assets
	_path = path
	table.clear()
	_load_notes()
	var local: String = assets.fork("assets/translateData_local/csv/" + path.replace(".json", ".csv"))
	var cache := "user://story_viewer/translations/" + path.sha256_text() + ".csv"
	if FileAccess.file_exists(local):
		_parse(FileAccess.get_file_as_string(local))
		return
	if FileAccess.file_exists(cache):
		_parse(FileAccess.get_file_as_string(cache))
		if not refresh:
			return
	changed.emit()
	if not remote or path.is_absolute_path():
		return
	var master := await _fetch(MASTER, generation)
	if generation != _generation:
		return
	var decoded: Variant = JSON.parse_string(master)
	if not decoded is Array:
		return
	for row in decoded:
		if row is Array and row.size() >= 2 and str(row[0]) == path:
			var content := await _fetch(CSV_URL % str(row[1]), generation)
			if generation != _generation or content.is_empty():
				return
			DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(cache.get_base_dir()))
			var file := FileAccess.open(cache, FileAccess.WRITE)
			if file != null:
				file.store_string(content)
			_parse(content)
			return

func _fetch(url: String, generation: int) -> String:
	_request = HTTPRequest.new()
	_request.timeout = 12
	add_child(_request)
	var request := _request
	if request.request(url) != OK:
		request.queue_free()
		_request = null
		return ""
	var result: Array = await request.request_completed
	if generation != _generation:
		return ""
	request.queue_free()
	_request = null
	if int(result[1]) != 200:
		diagnostic.emit("翻译未取得，保留原文")
		return ""
	return (result[3] as PackedByteArray).get_string_from_utf8()

func _parse(content: String) -> void:
	for row in csv_rows(content):
		if row.size() >= 4 and not str(row[0]).is_empty() and str(row[0]) not in ["id", "ID"]:
			var value := normalize(str(row[3]))
			if not value.is_empty():
				table[normalize(str(row[2]))] = value
	changed.emit()

func translate(text: String) -> String:
	return str(table.get(normalize(text), text))

func note(kind: String, key: String) -> String:
	return str(notes.get(kind + ":" + key, ""))

func _load_notes() -> void:
	notes.clear()
	var path: String = _assets.fork("assets/data/CommuNote.csv")
	if not FileAccess.file_exists(path):
		return
	var rows := csv_rows(FileAccess.get_file_as_string(path))
	if rows.is_empty():
		return
	var header: Array = rows[0]
	var kind_index := header.find("type")
	if kind_index < 0:
		kind_index = header.find("key")
	var value_index := header.find("value")
	var note_index := header.find("note")
	if mini(kind_index, mini(value_index, note_index)) < 0:
		return
	for row in rows.slice(1):
		if row.size() > maxi(kind_index, maxi(value_index, note_index)):
			notes[str(row[kind_index]) + ":" + str(row[value_index])] = str(row[note_index])

func cancel() -> void:
	_generation += 1
	if _request != null:
		_request.cancel_request()
		_request.queue_free()
		_request = null

func _exit_tree() -> void:
	cancel()
