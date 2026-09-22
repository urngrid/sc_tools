extends Control
signal back_requested()
const Actor := preload("res://game/scripts/story/story_actor.gd")
const Media := preload("res://game/scripts/story/story_media.gd")
const Widgets := preload("res://game/scripts/story/story_selector.gd")
var assets: Node
var media = Media.new()
var actor: Node2D
var _panel := VBoxContainer.new()
var _character := OptionButton.new()
var _category := OptionButton.new()
var _costume := OptionButton.new()
var _skin := OptionButton.new()
var _reaction := OptionButton.new()
var _animation_controls: Array[OptionButton] = []
var _caption := Label.new()
var _status := Label.new()
var _idol_rows: Array = []
var _costumes: Array = []
var _records: Array[Dictionary] = []
var _paths: Array[String] = []
var _chibi := false
var _head := true

func setup(source: Node, _catalog: RefCounted, _translation: Node, _path: String) -> void:
	assets = source
	_idol_rows = assets.json_file(assets.fork("assets/data/idolReaction.json"), [])
	_costumes = assets.json_file(assets.fork("assets/data/costumehash.json"), [])
	var video := VideoStreamPlayer.new()
	video.hide()
	add_child(video)
	add_child(media)
	media.setup(assets, video)
	media.diagnostic.connect(func(message: String) -> void: _status.text = message)
	media.voice_ended.connect(func(_label: String) -> void:
		if actor != null:
			actor.stop_lip()
		_caption.text = "")
	var shell := PanelContainer.new()
	shell.position = Vector2(20,20)
	shell.custom_minimum_size.x = 290
	add_child(shell)
	shell.add_child(_panel)
	Widgets.button(_panel,"⬅ 返回剧情选择",func() -> void: back_requested.emit())
	var toggle := CheckButton.new()
	toggle.text = "Q版模式（关闭为标准模式）"
	_panel.add_child(toggle)
	toggle.toggled.connect(func(enabled: bool) -> void:
		_chibi = enabled
		_categories())
	for row in _idol_rows:
		if row is Dictionary and row.has("idolId"):
			_character.add_item(str(row.idolId), int(row.idolId))
	_panel.add_child(_character)
	_character.item_selected.connect(func(_index: int) -> void: _fill_costumes())
	_panel.add_child(_category)
	_category.item_selected.connect(func(_index: int) -> void: _fill_costumes())
	_panel.add_child(_costume)
	_costume.item_selected.connect(func(_index: int) -> void: _load_actor())
	_panel.add_child(_skin)
	_skin.item_selected.connect(func(index: int) -> void:
		if actor != null:
			actor.sprite.call("get_skeleton").call("set_skin_by_name",_skin.get_item_text(index))
			actor.sprite.call("get_skeleton").call("set_slots_to_setup_pose"))
	var head := CheckButton.new()
	head.text = "头身比调整"
	head.button_pressed = true
	_panel.add_child(head)
	head.toggled.connect(func(enabled: bool) -> void:
		_head = enabled
		if actor != null:
			actor.head_enabled = enabled
			actor.set_portrait(not _chibi))
	for channel in 5:
		var option := OptionButton.new()
		option.tooltip_text = "动画轨道 %d" % (channel + 1)
		option.custom_minimum_size.x = 280
		_panel.add_child(option)
		_animation_controls.append(option)
		option.item_selected.connect(func(index: int) -> void:
			if actor != null and index > 0:
				actor.play_animation(option.get_item_text(index),true,channel))
	_panel.add_child(_reaction)
	_reaction.item_selected.connect(_play_reaction)
	Widgets.button(_panel,"重置动画",_load_actor)
	_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_status.custom_minimum_size.x = 280
	_panel.add_child(_status)
	_caption.add_theme_font_override("font",assets.font("jp"))
	_caption.add_theme_font_size_override("font_size",24)
	_caption.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(_caption)
	resized.connect(_layout)
	_categories()

func _categories() -> void:
	_category.clear()
	for item in (["cb","cb_costume"] if _chibi else ["stand","stand_costume","stand_jersey","stand_silhouette"]):
		_category.add_item(item)
	_fill_costumes()

func _fill_costumes() -> void:
	media.stop()
	_paths.clear()
	_costume.clear()
	var id := _character.get_selected_id()
	var category := _category.get_item_text(_category.selected)
	for costume in _costumes:
		if int(costume.get("characterId",0)) != id:
			continue
		var costume_id := str(costume.get("idolId",""))
		var base: String = assets.resolver.build_spine_base_path(&"chibi" if _chibi else &"stand",StringName(category),costume_id)
		var archive := "res://game/assets/converted_spine/" + base.trim_prefix("spine/") + ".zip"
		if FileAccess.file_exists(archive) and not _paths.has(base):
			_paths.append(base)
			_costume.add_item(costume_id + " " + str(costume.get("name",costume.get("comment",""))).left(22))
	# Base stand resources are not necessarily present in the costume table.
	var directory := "res://game/assets/converted_spine/idols/" + category
	for file in DirAccess.get_files_at(directory):
		if file.ends_with(".zip") and file.length() >= 10 and file.substr(3,3) == "%03d" % id:
			var base := "spine/idols/%s/%s" % [category,file.trim_suffix(".zip")]
			if not _paths.has(base):
				_paths.append(base)
				_costume.add_item(file.trim_suffix(".zip"))
	_fill_reactions(id)
	_load_actor()

func _fill_reactions(id: int) -> void:
	_records.clear()
	_reaction.clear()
	_reaction.add_item("选择角色交互…")
	for idol in _idol_rows:
		if int(idol.get("idolId",0)) != id:
			continue
		_append(idol.get("myPageComments",[]),"home")
		var groups: Variant = idol.get("topCharacterReaction",{})
		if groups is Dictionary:
			for key in groups:
				_append(groups[key],str(key))

func _append(rows: Variant, group: String) -> void:
	if not rows is Array:
		return
	for row in rows:
		if row is Dictionary:
			_records.append(row)
			_reaction.add_item(group + " · " + str(row.get("voiceName",row.get("comment",""))).left(24))

func _load_actor() -> void:
	media.stop()
	if actor != null:
		remove_child(actor)
		actor.queue_free()
		actor = null
	if _paths.is_empty():
		_status.text = "此类别尚无转换资源"
		return
	actor = Actor.new()
	actor.head_enabled = _head
	actor.portrait = not _chibi
	add_child(actor)
	move_child(actor,0)
	if not actor.setup(assets,_paths[maxi(0,_costume.selected)],"default"):
		actor.queue_free()
		actor = null
		_status.text = "角色资源加载失败，检查素材路径"
		return
	for channel in 5:
		var option := _animation_controls[channel]
		option.clear()
		option.add_item("轨道 %d" % (channel + 1))
		for animation in actor.animations:
			option.add_item(str(animation))
	_skin.clear()
	for skin in actor.skins:
		_skin.add_item(skin)
	if actor.animations.has("wait"):
		actor.play_animation("wait",true,0)
	_status.text = "%d 条交互" % _records.size()
	_layout()

func _layout() -> void:
	if actor != null:
		actor.position = Vector2(size.x * 0.67,size.y * 0.8)
		actor.anchor_x = actor.position.x
		actor.crowd = 0
		actor.scale = Vector2.ONE * minf(size.y / 1200.0,0.8)
		if actor.portrait:
			actor.position.y -= 440
	_caption.position = Vector2(size.x * 0.4,size.y * 0.82)
	_caption.size = Vector2(size.x * 0.55,110)

func _play_reaction(index: int) -> void:
	if actor == null or index <= 0:
		return
	var record: Dictionary = _records[index-1]
	for channel in 4:
		var animation := str(record.get("animation%d" % (channel+1),""))
		if not animation.is_empty():
			actor.play_animation(animation,channel > 0,channel)
	var lip := str(record.get("lip",""))
	if not lip.is_empty():
		actor.play_animation(lip,true,5)
	_caption.text = str(record.get("comment",""))
	var voice := str(record.get("voice",""))
	if not voice.is_empty():
		media.play_file(assets.external("sounds/voice/characters/%03d/%s.m4a" % [_character.get_selected_id(),voice]))

func _exit_tree() -> void:
	media.stop()
