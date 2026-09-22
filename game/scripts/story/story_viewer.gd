extends Control
## Module composition root. No EventBus, simulation, cards, or desktop state.
const Assets := preload("res://game/scripts/story/story_assets.gd")
const Runner := preload("res://game/scripts/story/story_runner.gd")
const Stage := preload("res://game/scripts/story/story_stage.gd")
const Library := preload("res://game/scripts/story/story_library.gd")
const TranslationService := preload("res://game/scripts/story/story_translation.gd")
const Selector := preload("res://game/scripts/story/story_selector.gd")
const RecordCatalog := preload("res://game/scripts/story/story_record_catalog.gd")
const RecordTable := preload("res://game/scripts/story/story_record_table.gd")
const UI := preload("res://app/tool_theme.gd")
var records = RecordCatalog.new()
var record_table: PanelContainer
var assets = Assets.new()
var runner = Runner.new()
var stage = Stage.new()
var library = Library.new()
var translation = TranslationService.new()
var selector: Control
var tool_page: Control
var current_path := ""
var settings := ConfigFile.new()
var diagnostics: Array[String] = []
var _menu := PanelContainer.new()
var _debug := RichTextLabel.new()
var _pause: Button
var _seek := SpinBox.new()
var _settings_asset := LineEdit.new()
var _settings_fork := LineEdit.new()
var initialization_phase := "加载设置"

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	UI.background(self)
	settings.load("user://story_viewer.cfg")
	assets.fork_root = str(settings.get_value("paths", "fork", assets.fork_root))
	assets.resolver.asset_root_override = str(settings.get_value("paths", "assets", ""))
	assets.modified_resolver.asset_root_override = assets.resolver.asset_root_override
	add_child(assets)
	add_child(translation)
	add_child(runner)
	initialization_phase = "加载目录"
	theme = UI.create()
	library.load_library(assets)
	if not library.store.error.is_empty():
		diagnostics.append(library.store.error)
	if records.history_path == "user://story_viewer/reading_history.cfg":
		records.store = library.store
	add_child(records)
	records.start_scan(assets.external("json"), library.by_path)
	records.scan_finished.connect(func() -> void:
		library.rebuild()
		if is_instance_valid(selector):
			selector._filter())
	records.edited.connect(func() -> void:
		library.rebuild()
		if selector != null:
			selector._filter())
	initialization_phase = "创建演出层"
	add_child(stage)
	# The cinematic canvas retains the original rendering and dialogue styles.
	stage.theme = Theme.new()
	stage.theme.default_font = assets.font("zh")
	stage.theme.default_font_size = 18
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.setup(assets, translation)
	stage.portrait = bool(settings.get_value("player", "portrait", true))
	stage.language = int(settings.get_value("player", "language", 2))
	stage.media.volume = float(settings.get_value("player", "volume", 0.1))
	stage.update_layout()
	stage.advance_requested.connect(_advance)
	stage.choice_requested.connect(_choose)
	stage.auto_requested.connect(_toggle_auto)
	stage.language_requested.connect(_toggle_language)
	stage.layout_requested.connect(_toggle_layout)
	stage.menu_requested.connect(_toggle_menu)
	stage.media.media_ready.connect(runner.media_ready)
	stage.media.diagnostic.connect(_diagnostic)
	assets.diagnostic.connect(_diagnostic)
	translation.diagnostic.connect(_diagnostic)
	runner.track_requested.connect(stage.apply_track)
	runner.dialogue_changed.connect(stage.set_dialogue)
	runner.choices_changed.connect(stage.show_choices)
	runner.reset_requested.connect(stage.reset)
	runner.diagnostic.connect(_diagnostic)
	runner.ended.connect(stage.show_end)
	runner.state_changed.connect(_state_changed)
	_build_menu()
	show_selector()
	initialization_phase = "就绪"
	var debug_panel := get_node_or_null("DebugOverlay/DebugPanel")
	if debug_panel != null:
		debug_panel.hide()
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--story="):
			open_story(arg.trim_prefix("--story="))
		elif arg.begins_with("--track="):
			runner.seek_to_track(int(arg.trim_prefix("--track=")))
		elif arg == "--landscape":
			stage.set_portrait(false)
		elif arg == "--japanese":
			stage.set_language(0)

func show_selector() -> void:
	runner.stop()
	translation.cancel()
	stage.hide()
	_menu.hide()
	if tool_page != null:
		tool_page.queue_free()
		tool_page = null
	if selector != null:
		selector.queue_free()
	selector = Selector.new()
	selector.records = records
	add_child(selector)
	selector.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	selector.offset_left = 24
	selector.offset_top = 20
	selector.offset_right = -24
	selector.offset_bottom = -20
	selector.setup(assets, library, str(settings.get_value("player", "last_path", "produce_events/202100711.json")))
	selector.selected.connect(open_story)
	selector.back_requested.connect(_back)
	selector.reader_requested.connect(open_reader)
	selector.reactions_requested.connect(open_reactions)
	selector.records_requested.connect(show_records)
	selector.diagnostics_requested.connect(func() -> void:
		var panel := get_node_or_null("DebugOverlay/DebugPanel")
		if panel != null:
			panel.visible = not panel.visible)
	if record_table != null:
		record_table.hide()

func show_records() -> void:
	if selector == null or not selector.visible:
		return
	if record_table == null:
		var overlay := CanvasLayer.new()
		overlay.layer = 110
		add_child(overlay)
		record_table = RecordTable.new()
		record_table.assets = assets
		record_table.theme = theme
		overlay.add_child(record_table)
		record_table.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		record_table.setup(records)
		record_table.close_requested.connect(func() -> void: record_table.hide())
		record_table.play_requested.connect(open_story)
		record_table.refresh_requested.connect(func() -> void:
			library.load_library(assets)
			records.start_scan(assets.external("json"), library.by_path, true)
			selector._filter())
	record_table.show()
	record_table.refresh()

func open_story(path: String) -> void:
	diagnostics.clear()
	current_path = path
	if not runner.load_story(assets.story_path(path)):
		return
	if record_table != null:
		record_table.hide()
	if selector != null:
		selector.hide()
	if tool_page != null:
		tool_page.queue_free()
		tool_page = null
	stage.show()
	stage.auto_play = false
	runner.set_auto(false)
	stage.update_buttons()
	_menu.hide()
	_seek.max_value = runner.program.tracks.size() - 1
	settings.set_value("player", "last_path", path)
	_save()
	var entry: Dictionary = library.by_path.get(path, {})
	stage.show_start(str(entry.get("title", path)))
	translation.begin(path, assets)

func _advance() -> void:
	stage._start.hide()
	stage._title.hide()
	runner.advance()

func _choose(index: int) -> void:
	if index == -1:
		runner.replay()
	elif index == -2:
		var next: String = library.adjacent(current_path, 1)
		if not next.is_empty():
			open_story(next)
	else:
		runner.choose(index)

func _toggle_auto() -> void:
	runner.set_auto(not runner.auto_play)
	stage.auto_play = runner.auto_play
	stage.update_buttons()

func _toggle_language() -> void:
	stage.set_language((stage.language + 1) % 3)
	settings.set_value("player", "language", stage.language)
	_save()

func _toggle_layout() -> void:
	stage.set_portrait(not stage.portrait)
	settings.set_value("player", "portrait", stage.portrait)
	_save()

func _build_menu() -> void:
	add_child(_menu)
	_menu.position = Vector2(20,20)
	_menu.custom_minimum_size = Vector2(360,0)
	var column := VBoxContainer.new()
	_menu.add_child(column)
	Selector.button(column, "关闭菜单", _toggle_menu)
	_pause = Selector.button(column, "暂停", func() -> void:
		if runner.paused:
			runner.resume()
		else:
			runner.pause()
		stage.set_paused(runner.paused)
		_pause.text = "继续" if runner.paused else "暂停")
	Selector.button(column, "切换纵屏 / 原版横屏", _toggle_layout)
	Selector.button(column, "刷新翻译", func() -> void: translation.begin(current_path, assets, true))
	Selector.button(column, "重播", runner.replay)
	Selector.button(column, "上一话", func() -> void:
		var previous: String = library.adjacent(current_path, -1)
		if not previous.is_empty():
			open_story(previous))
	Selector.button(column, "下一话", func() -> void: _choose(-2))
	Selector.button(column, "剧情选择", show_selector)
	Selector.button(column, "返回主界面", _back)
	var volume := HSlider.new()
	volume.min_value = 0
	volume.max_value = 1
	volume.step = 0.01
	volume.value = stage.media.volume
	volume.tooltip_text = "音量"
	column.add_child(volume)
	volume.value_changed.connect(func(value: float) -> void:
		stage.media.volume = value
		for kind in stage.media.channels:
			stage.media.channels[kind].player.volume_linear = value * (0.3 if kind == "bgm" else 1.0)
		stage.video.volume = value
		settings.set_value("player", "volume", value)
		_save())
	var paths := [ _settings_asset, _settings_fork ]
	_settings_asset.text = assets.resolver.get_asset_root()
	_settings_fork.text = assets.fork_root
	for edit in paths:
		column.add_child(edit)
	Selector.button(column, "保存资源路径（返回选择器）", func() -> void:
		settings.set_value("paths", "assets", _settings_asset.text.strip_edges())
		settings.set_value("paths", "fork", _settings_fork.text.strip_edges())
		_save()
		runner.stop()
		translation.cancel()
		assets.clear_session()
		assets.fonts.clear()
		assets.resolver.asset_root_override = _settings_asset.text.strip_edges()
		assets.fork_root = _settings_fork.text.strip_edges()
		library.load_library(assets)
		records.start_scan(assets.external("json"), library.by_path)
		show_selector())
	column.add_child(_seek)
	Selector.button(column, "静默跳转到 track", func() -> void: runner.seek_to_track(int(_seek.value)))
	_debug.custom_minimum_size = Vector2(330,140)
	_debug.bbcode_enabled = false
	column.add_child(_debug)
	_menu.hide()

func _toggle_menu() -> void:
	_menu.visible = not _menu.visible
	_menu.move_to_front()

func _state_changed(value: String) -> void:
	_debug.text = "track %d → %d | %s\n%s" % [runner.current_index, runner.cursor, value, "\n".join(diagnostics.slice(-8))]

func debug_snapshot() -> Dictionary:
	var phase := "剧情选择"
	if is_instance_valid(tool_page):
		phase = "工具页面"
	elif stage.visible:
		phase = "等待点击开始" if runner.state == "ready" else runner.state
	var label := ""
	if runner.current_index >= 0 and runner.current_index < runner.program.tracks.size():
		var track: Dictionary = runner.program.tracks[runner.current_index]
		label = str(track.get("label", track.get("id", "")))
		if label.ends_with(".0"):
			label = label.trim_suffix(".0")
	var wait_text := "手动推进" if is_inf(runner.remaining) else "%.2fs" % maxf(0,runner.remaining)
	return {"state": "初始化: %s | %s%s\n%s\ntrack %d → %d / %d  label: %s\n%s | 人物 %d | 等待 %s %s" % [initialization_phase,phase,"（暂停）" if runner.paused else "",current_path,runner.current_index,runner.cursor,runner.program.tracks.size(),label,"纵屏" if stage.portrait else "横屏",stage.actors.size(),wait_text,runner._pending_media], "details": "\n".join(diagnostics.slice(-20)) if not diagnostics.is_empty() else "暂无资源或脚本诊断"}

func debug_back() -> void:
	if stage.visible or is_instance_valid(tool_page):
		show_selector()
	else:
		_back()

func _diagnostic(message: String) -> void:
	diagnostics.append(message)
	_state_changed(runner.state)
	if runner.state == "error":
		_menu.show()
		_menu.move_to_front()

func _unhandled_key_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if record_table != null and record_table.visible:
			if event.keycode == KEY_ESCAPE:
				record_table.hide()
			get_viewport().set_input_as_handled()
			return
		if event.keycode == KEY_ESCAPE and stage.visible:
			_toggle_menu()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_SPACE and stage.visible and not _menu.visible:
			_advance()
			get_viewport().set_input_as_handled()

func open_reader(path: String) -> void:
	_open_tool("res://game/scripts/story/story_reader.gd", path)

func open_reactions() -> void:
	_open_tool("res://game/scripts/story/story_reactions.gd", "")

func _open_tool(script_path: String, path: String) -> void:
	runner.stop()
	translation.cancel()
	stage.hide()
	selector.hide()
	_menu.hide()
	if tool_page != null:
		tool_page.queue_free()
	tool_page = load(script_path).new()
	add_child(tool_page)
	tool_page.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	tool_page.setup(assets, library, translation, path)
	tool_page.back_requested.connect(show_selector)

func _save() -> void:
	settings.save("user://story_viewer.cfg")

func _back() -> void:
	runner.stop()
	translation.cancel()
	get_window().close_requested.emit()

func _exit_tree() -> void:
	runner.stop()
	translation.cancel()
