extends RefCounted
## Shared UTF-8 JSON persistence. Keep a previous copy and never truncate live data.
static func read_json(path: String) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {"ok":false,"missing":true,"error":"文件不存在：" + path}
	var parser := JSON.new()
	var error := parser.parse(FileAccess.get_file_as_string(path))
	if error != OK:
		return {"ok":false,"missing":false,"error":"%s:%d %s" % [path,parser.get_error_line(),parser.get_error_message()]}
	return {"ok":true,"data":parser.data}

static func write_json(path: String, value: Variant) -> String:
	var error := DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	if error != OK:
		return "无法创建目录：" + error_string(error)
	var temporary := path + ".tmp"
	var file := FileAccess.open(temporary,FileAccess.WRITE)
	if file == null:
		return "无法保存：" + path
	file.store_string(JSON.stringify(value,"\t",false) + "\n")
	file.flush()
	error = file.get_error()
	file.close()
	if error != OK:
		return "写入失败：" + error_string(error)
	if FileAccess.file_exists(path):
		error = DirAccess.copy_absolute(path,path + ".bak")
		if error != OK:
			return "无法备份原文件：" + error_string(error)
	error = DirAccess.rename_absolute(temporary,path)
	return "" if error == OK else "无法替换 JSON：" + error_string(error)
