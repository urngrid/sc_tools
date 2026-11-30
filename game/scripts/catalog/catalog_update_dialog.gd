extends ConfirmationDialog

const KINDS := {"calendar_update": "定例更新", "pool": "卡池", "card": "卡牌", "event": "活动", "asset": "素材"}
const STATUSES := {"add": "新增", "update": "修改", "skip": "跳过", "conflict": "冲突"}
const TEMPLATE := "res://sc_catalog/update-example.json"
const ToolTheme := preload("res://app/tool_theme.gd")

var editor := TextEdit.new()
var _preview := Button.new()
var _status := Label.new()
var _rows := ItemList.new()
var _diff := RichTextLabel.new()
var _backend: Node
var _token := ""
var _checked_text := ""
var _result_rows: Array = []

func setup(backend: Node) -> void:
	_backend = backend
	_backend.completed.connect(_on_completed)
	theme = ToolTheme.create()
	theme.set_stylebox("panel", "AcceptDialog", ToolTheme.panel(ToolTheme.PAPER, 0))
	title = "全局更新"
	ok_button_text = "提交整批"
	cancel_button_text = "关闭"
	dialog_hide_on_ok = false
	get_ok_button().disabled = true
	confirmed.connect(_submit)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 8)
	add_child(column)
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	column.add_child(actions)
	var copy := Button.new()
	copy.text = "复制 JSON 模板"
	copy.pressed.connect(_copy_template)
	actions.add_child(copy)
	_preview.text = "预检"
	_preview.pressed.connect(_preflight)
	actions.add_child(_preview)
	_status.text = "粘贴 AI 生成的 JSON，预检后确认提交。"
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	_status.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	actions.add_child(_status)
	var split := HSplitContainer.new()
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	split.add_theme_constant_override("separation", 10)
	column.add_child(split)
	editor.name = "BatchInput"
	editor.placeholder_text = "粘贴批次 JSON"
	editor.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	editor.custom_minimum_size = Vector2(272, 290)
	editor.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	editor.text_changed.connect(_invalidate)
	split.add_child(editor)
	var results := VBoxContainer.new()
	results.custom_minimum_size.x = 285
	results.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	split.add_child(results)
	_rows.custom_minimum_size.y = 110
	_rows.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_rows.item_selected.connect(_show_row)
	results.add_child(_rows)
	_diff.custom_minimum_size.y = 130
	_diff.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_diff.selection_enabled = true
	_diff.add_theme_font_size_override("normal_font_size", 13)
	_diff.add_theme_stylebox_override("normal", ToolTheme.panel())
	results.add_child(_diff)

func _copy_template() -> void:
	if FileAccess.file_exists(TEMPLATE):
		DisplayServer.clipboard_set(FileAccess.get_file_as_string(TEMPLATE))
		_status.text = "模板已复制，示例值需替换为已核实的资料。"

func _invalidate() -> void:
	_token = ""
	_checked_text = ""
	get_ok_button().disabled = true
	_result_rows.clear()
	_rows.clear()
	_diff.clear()
	_status.text = "输入已修改，请预检。"

func _preflight() -> void:
	_invalidate()
	if editor.text.strip_edges().is_empty():
		_status.text = "请粘贴批次 JSON。"
		return
	if _backend.request("preview", editor.text):
		_checked_text = editor.text
		_set_busy(true, "正在预检…")
	else:
		_status.text = "资料库正在读取，请稍后预检。"

func _submit() -> void:
	if _token.is_empty() or editor.text != _checked_text:
		return
	if _backend.request("apply", _checked_text, _token):
		_token = ""
		_set_busy(true, "正在提交…")

func _set_busy(busy: bool, status: String) -> void:
	editor.editable = not busy
	_preview.disabled = busy
	get_ok_button().disabled = busy or _token.is_empty()
	_status.text = status

func _on_completed(action: String, result: Dictionary) -> void:
	if action == "list":
		return
	_rows.clear()
	_diff.clear()
	_result_rows = result.get("rows", [])
	if result.has("error"):
		_set_busy(false, "请检查批次")
		_diff.add_text(str(result.error))
		return
	var counts := {"add": 0, "update": 0, "skip": 0, "conflict": 0}
	for row: Dictionary in _result_rows:
		counts[row.status] += 1
		var identity: String = row.get("title", row.id)
		_rows.add_item("%s　%s　%s" % [STATUSES[row.status], KINDS.get(row.kind, ""), identity])
		_rows.set_item_tooltip(_rows.item_count - 1, str(row.id))
	if not _result_rows.is_empty():
		_rows.select(0)
		_show_row(0)
	if action == "preview" and result.get("ok", false) and editor.text == _checked_text:
		_token = result.get("token", "")
	var summary := "新增 %d　修改 %d　跳过 %d　冲突 %d" % [counts.add, counts.update, counts.skip, counts.conflict]
	if result.get("duplicate", false):
		summary = "此批次已提交。　" + summary
	elif result.get("applied", false):
		summary = "已提交。　" + summary
	_set_busy(false, summary)

func _show_row(index: int) -> void:
	var row: Dictionary = _result_rows[index]
	_diff.clear()
	_diff.add_text("%s / %s\n" % [row.kind, row.id])
	if row.has("message"):
		_diff.add_text(str(row.message) + "\n")
	if row.status == "skip" or not row.has("after"):
		return
	var before: Dictionary = row.before if row.before is Dictionary else {}
	var after: Dictionary = row.after
	var keys: Array = after.keys()
	for field: String in before:
		if not after.has(field):
			keys.append(field)
	keys.sort()
	for field: String in keys:
		if before.get(field) == after.get(field):
			continue
		_diff.add_text("\n%s\n" % field)
		if before.has(field):
			_diff.add_text("− %s\n" % JSON.stringify(before[field]))
		if after.has(field):
			_diff.add_text("+ %s\n" % JSON.stringify(after[field]))
