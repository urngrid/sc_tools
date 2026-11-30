extends Node

signal completed(action: String, result: Dictionary)

const SCRIPT := "res://sc_catalog/catalog_update.py"

var database_path := "" # Optional override for a separate catalog, e.g. in tests.
var _thread: Thread
var _action := ""

func request(action: String, batch: String = "", token: String = "") -> bool:
	if _thread != null:
		return false
	var executable := OS.get_environment("SC_CATALOG_PYTHON")
	if executable.is_empty():
		executable = "python.exe" if OS.get_name() == "Windows" else "python3"
	_action = action
	_thread = Thread.new()
	var error := _thread.start(_run.bind(executable, database_path, action, batch, token))
	if error != OK:
		_thread = null
		return false
	set_process(true)
	return true

func _ready() -> void:
	set_process(false)

func _process(_delta: float) -> void:
	if _thread.is_alive():
		return
	var result: Dictionary = _thread.wait_to_finish()
	_thread = null
	set_process(false)
	completed.emit(_action, result)

func _exit_tree() -> void:
	if _thread != null:
		_thread.wait_to_finish()
		_thread = null

static func _run(executable: String, database: String, action: String, batch: String, token: String) -> Dictionary:
	var args := PackedStringArray([ProjectSettings.globalize_path(SCRIPT), action])
	if not database.is_empty():
		args.append_array(["--db", ProjectSettings.globalize_path(database)])
	var input_path := ""
	if action != "list":
		var file := FileAccess.create_temp(FileAccess.WRITE, "sc-catalog", "json", true)
		if file == null:
			return {"error": "无法创建批次临时文件"}
		file.store_string(batch)
		var error := file.get_error()
		input_path = file.get_path_absolute()
		file.close()
		if error != OK:
			DirAccess.remove_absolute(input_path)
			return {"error": "无法保存批次临时文件"}
		args.append_array(["--input", input_path])
	if not token.is_empty():
		args.append_array(["--token", token])
	var output: Array = []
	var status := OS.execute(executable, args, output, true)
	if not input_path.is_empty():
		DirAccess.remove_absolute(input_path)
	var result: Variant = JSON.parse_string(str(output[0])) if not output.is_empty() else null
	if result is Dictionary:
		return result
	if status == -1:
		return {"error": "无法启动 Python 3。请检查 PATH 或 SC_CATALOG_PYTHON。"}
	return {"error": "更新脚本返回异常（退出码 %d）。\n%s" % [status, "" if output.is_empty() else str(output[0]).left(800)]}
