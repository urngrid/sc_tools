extends VBoxContainer
signal back_requested()
const Program := preload("res://game/scripts/story/story_program.gd")
const Media := preload("res://game/scripts/story/story_media.gd")
const Widgets := preload("res://game/scripts/story/story_selector.gd")
const UI := preload("res://app/tool_theme.gd")
const SPEAKERS := {"真乃":"001","灯織":"002","めぐる":"003","恋鐘":"004","摩美々":"005","咲耶":"006","結華":"007","霧子":"008","果穂":"009","智代子":"010","樹里":"011","凛世":"012","夏葉":"013","甘奈":"014","甜花":"015","千雪":"016","あさひ":"017","冬優子":"018","愛依":"019","透":"020","円香":"021","小糸":"022","雛菜":"023","にちか":"024","美琴":"025","ルカ":"026","羽那":"027","はるき":"028","はづき":"091"}
var assets: Node
var library: RefCounted
var translation: Node
var media = Media.new()
var program = Program.new()
var path := ""
var _mode := OptionButton.new()
var _path := LineEdit.new()
var _title := Label.new()
var _rows := VBoxContainer.new()
var _scroll := ScrollContainer.new()
var _note := AcceptDialog.new()
var _status := Label.new()

func setup(source: Node, catalog: RefCounted, translations: Node, initial_path: String) -> void:
	assets = source
	library = catalog
	translation = translations
	offset_left = 24
	offset_top = 20
	offset_right = -24
	offset_bottom = -20
	add_theme_constant_override("separation", 12)
	var video := VideoStreamPlayer.new()
	video.hide()
	add_child(video)
	add_child(media)
	media.setup(assets, video)
	media.diagnostic.connect(func(message: String) -> void: _status.text = message)
	var header := HBoxContainer.new()
	add_child(header)
	Widgets.button(header, "✕ 返回剧情选择", func() -> void: back_requested.emit())
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI.heading(_title, 24)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	header.add_child(_title)
	var controls := HBoxContainer.new()
	add_child(controls)
	for name_value in ["inline", "side-by-side", "jp-only", "zh-only"]:
		_mode.add_item(name_value)
	controls.add_child(_mode)
	_mode.item_selected.connect(func(_index: int) -> void: _render())
	_path.placeholder_text = "produce_events/xxxx.json"
	_path.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	controls.add_child(_path)
	Widgets.button(controls, "跳转", func() -> void: open_path(_path.text.strip_edges()))
	Widgets.button(controls, "刷新翻译", func() -> void: translation.begin(path, assets, true))
	_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(_scroll)
	_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_scroll.add_child(_rows)
	var footer := HBoxContainer.new()
	add_child(footer)
	Widgets.button(footer, "Prev", func() -> void: _adjacent(-1))
	Widgets.button(footer, "Next", func() -> void: _adjacent(1))
	footer.add_child(_status)
	add_child(_note)
	translation.changed.connect(_render)
	open_path(initial_path if not initial_path.is_empty() else "produce_events/202100711.json")

func open_path(value: String) -> void:
	media.stop()
	path = value
	_path.text = path
	if not program.read(assets.story_path(path)):
		_status.text = program.error
		return
	var entry: Dictionary = library.by_path.get(path,{})
	_title.text = str(entry.get("title", path)) + "\n" + str(entry.get("character", ""))
	_render()
	_scroll.scroll_vertical = 0
	translation.begin(path, assets)

func _render() -> void:
	if not is_inside_tree():
		return
	var scroll_position := _scroll.scroll_vertical
	for child in _rows.get_children():
		_rows.remove_child(child)
		child.queue_free()
	var last_speaker := ""
	var count := 0
	for index in program.tracks.size():
		var track: Dictionary = program.tracks[index]
		if not track.has("text") and not track.has("select"):
			continue
		count += 1
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		_rows.add_child(row)
		var avatar := TextureRect.new()
		avatar.custom_minimum_size = Vector2(52,52)
		avatar.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		avatar.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		var speaker := str(track.get("speaker", ""))
		if speaker != last_speaker and SPEAKERS.has(speaker):
			var image_path: String = assets.external("images/content/characters/icon_circle_l/%s.png" % SPEAKERS[speaker])
			if FileAccess.file_exists(image_path):
				avatar.texture = assets.texture(image_path)
		row.add_child(avatar)
		var body := VBoxContainer.new()
		body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(body)
		if speaker != last_speaker:
			var name_label := Label.new()
			name_label.text = speaker
			body.add_child(name_label)
		var jp := str(track.get("text", track.get("select", "")))
		var zh: String = translation.translate(jp)
		var mode := _mode.selected
		if mode == 1:
			var pair := HBoxContainer.new()
			body.add_child(pair)
			_text(pair,jp,"jp")
			_text(pair,zh,"zh")
		else:
			if mode != 3:
				_text(body,jp,"jp")
			if mode != 2:
				_text(body,zh,"zh")
		var line := HBoxContainer.new()
		body.add_child(line)
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(spacer)
		if track.has("voice"):
			Widgets.button(line,"▶ %d" % index,func() -> void: media.play_file(assets.external("sounds/voice/events/%s.m4a" % str(track.voice))))
		else:
			var number := Label.new()
			number.text = str(index)
			line.add_child(number)
		var annotation: String = translation.note("voice",str(track.get("voice","")))
		if not annotation.is_empty():
			Widgets.button(line,"ⓘ",func() -> void:
				_note.dialog_text = annotation
				_note.popup_centered(Vector2i(480,180)))
		last_speaker = speaker
	_status.text = "共 %d 行" % count
	_scroll.set_deferred("scroll_vertical", scroll_position)

func _text(parent: Node, value: String, kind: String) -> void:
	var label := Label.new()
	label.text = value.replace("\r\n","\n")
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	if kind == "jp":
		label.add_theme_font_override("font", assets.font(kind))
	label.add_theme_font_size_override("font_size", 20)
	parent.add_child(label)

func _adjacent(direction: int) -> void:
	var next: String = library.adjacent(path,direction)
	if not next.is_empty():
		open_path(next)

func _exit_tree() -> void:
	media.stop()
	translation.cancel()
