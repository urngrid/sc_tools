extends RefCounted
## Parsed source is never edited by the runner or presentation adapters.
var tracks: Array[Dictionary] = []
var labels: Dictionary = {}
var source_path := ""
var error := ""

func parse(value: Variant, path: String = "") -> bool:
	tracks.clear()
	labels.clear()
	error = ""
	source_path = path
	if not value is Array or value.is_empty():
		error = "剧情必须是非空 track 数组"
		return false
	for index in value.size():
		if not value[index] is Dictionary:
			error = "track %d 不是对象" % index
			return false
		var track: Dictionary = value[index].duplicate(true)
		if track.has("label"):
			var key := str(track.label)
			if labels.has(key):
				error = "重复 label: %s (track %d)" % [key, index]
				return false
			labels[key] = index
		tracks.append(track)
	return true

func read(path: String) -> bool:
	if not FileAccess.file_exists(path):
		error = "剧情文件不存在: " + path
		return false
	var parser := JSON.new()
	if parser.parse(FileAccess.get_file_as_string(path)) != OK:
		error = "JSON line %d: %s" % [parser.get_error_line(), parser.get_error_message()]
		return false
	return parse(parser.data, path)
