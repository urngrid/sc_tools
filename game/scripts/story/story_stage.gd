extends Control
signal advance_requested()
signal choice_requested(index: int)
signal auto_requested()
signal language_requested()
signal layout_requested()
signal menu_requested()
const Actor := preload("res://game/scripts/story/story_actor.gd")
const Media := preload("res://game/scripts/story/story_media.gd")
const COVERED := ["000202", "000221", "001741", "002341", "002681", "000481", "003861", "004731", "004741", "006361", "008331", "009951", "011231", "002871"]
const FG_COLOR := {"001921": Color(0.698,0.518,0.376,0.83), "001922": Color(0.612,0.349,0.157,0.45), "001923": Color(0.541,0.541,0.541,0.72), "004521": Color(0.973,0.973,0.973,0.74), "002921": Color(0.392,0.314,0.353,0.6), "007611": Color(0,0,0,0.84)}
const OVERLAY_SHADER := """shader_type canvas_item;
uniform vec4 overlay : source_color = vec4(0.0);
uniform float boundary = 1.0;
uniform float top_boundary = 0.0;
void fragment() {
 vec4 pixel = texture(TEXTURE, UV) * COLOR;
 if (SCREEN_UV.y > boundary || SCREEN_UV.y < top_boundary) {
  pixel.rgb = mix(pixel.rgb, overlay.rgb, overlay.a * pixel.a);
 }
 COLOR = pixel;
}
"""
var assets: Node
var translation: Node
var canvas := Node2D.new()
var layers: Dictionary = {}
var actors: Dictionary = {}
var effects: Dictionary = {}
var media = Media.new()
var video := VideoStreamPlayer.new()
var portrait := true
var language := 0
var auto_play := false
var dialogue: Dictionary = {}
var _choices: Array = []
var _tweens: Array[Tween] = []
var _foreground := ""
var _frame := TextureRect.new()
var _speaker := Label.new()
var _text := RichTextLabel.new()
var _notes := Label.new()
var _cover := ColorRect.new()
var _title := Label.new()
var _auto := TextureButton.new()
var _lang := TextureButton.new()
var _layout := Button.new()
var _menu := Button.new()
var _start := TextureButton.new()
var _hidden := true
var _pressed := false
var _hold := 0.0
var _long_pressed := false
var _paused := false
var _typing := 0.0
var _tint_materials: Dictionary = {}

func setup(source: Node, translations: Node) -> void:
	assets = source
	translation = translations
	mouse_filter = Control.MOUSE_FILTER_STOP
	clip_contents = true
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	black.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(black)
	add_child(canvas)
	for key in ["bg", "middleFg", "actors", "cover", "fg", "still", "dialogue", "choices", "effects", "movie", "notes", "buttons"]:
		var layer := Node2D.new()
		layer.z_index = layers.size() * 200
		canvas.add_child(layer)
		layers[key] = layer
	_cover.color = Color.BLACK
	_cover.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_cover.size = Vector2(1136, 1920)
	layers.cover.add_child(_cover)
	_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layers.dialogue.add_child(_frame)
	_speaker.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layers.dialogue.add_child(_speaker)
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_text.bbcode_enabled = true
	_text.scroll_active = false
	_text.size = Vector2(950, 320)
	layers.dialogue.add_child(_text)
	_notes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_notes.add_theme_font_override("font", assets.font("zh"))
	_notes.add_theme_font_size_override("font_size", 24)
	_notes.add_theme_color_override("font_color", Color(0.8, 0.8, 0.8))
	layers.notes.add_child(_notes)
	_title.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_title.add_theme_font_override("font", assets.font("title"))
	_title.add_theme_font_size_override("font_size", 32)
	_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title.size = Vector2(900, 150)
	layers.notes.add_child(_title)
	video.expand = true
	video.size = Vector2(1136,640)
	video.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layers.movie.add_child(video)
	video.hide()
	add_child(media)
	media.setup(assets, video)
	media.voice_ended.connect(_voice_ended)
	for button in [_auto, _lang, _start]:
		button.focus_mode = Control.FOCUS_NONE
		layers.buttons.add_child(button)
	_auto.position = Vector2(1041,16)
	_lang.position = Vector2(1041,96)
	_auto.pressed.connect(func() -> void: auto_requested.emit())
	_lang.pressed.connect(func() -> void: language_requested.emit())
	for button in [_layout, _menu]:
		button.flat = true
		button.focus_mode = Control.FOCUS_NONE
		button.add_theme_font_override("font", assets.font("zh"))
		button.add_theme_font_size_override("font_size", 24)
		button.size = Vector2(100,60)
		layers.buttons.add_child(button)
	_layout.position = Vector2(1012,185)
	_menu.position = Vector2(1012,255)
	_menu.text = "菜单"
	_layout.pressed.connect(func() -> void: layout_requested.emit())
	_menu.pressed.connect(func() -> void: menu_requested.emit())
	_start.texture_normal = assets.texture(assets.fork("assets/touchToStart.png"))
	_start.pressed.connect(func() -> void:
		_start.hide()
		_title.hide()
		advance_requested.emit())
	resized.connect(update_layout)
	translation.changed.connect(refresh_text)
	update_buttons()
	reset()

func update_layout() -> void:
	var logical := Vector2(1136, 1920 if portrait else 640)
	var ratio := minf(size.x / logical.x, size.y / logical.y)
	canvas.scale = Vector2.ONE * ratio
	canvas.position = (size - logical * ratio) * 0.5
	for key in ["bg", "middleFg", "fg", "still", "choices", "effects", "movie"]:
		layers[key].position.y = 440 if portrait else 0
	_start.position = Vector2(568, logical.y * 0.4) - _start.size * 0.5
	_title.position = Vector2(118, 440 if portrait else 160)
	_notes.position = Vector2(80, 390 if portrait else 400)
	_layout.text = "横屏" if portrait else "纵屏"
	for actor in actors.values():
		actor.set_portrait(portrait)
	for item in layers.fg.get_children():
		_adjust_fg(item)
	refresh_text()
	update_buttons()

func set_portrait(value: bool) -> void:
	portrait = value
	update_layout()

func update_buttons() -> void:
	_auto.texture_normal = assets.texture(assets.fork("assets/%s.png" % ("autoOn" if auto_play else "autoOff")))
	_lang.texture_normal = assets.texture(assets.fork("assets/%s.png" % ["jpOn", "zhOn", "zhJPOn"][language]))
	for button in [_auto, _lang, _layout, _menu]:
		button.modulate.a = 0 if portrait and _hidden else 1
	_layout.modulate.a = 0 if _hidden else 1
	_menu.modulate.a = 0 if _hidden else 1
	_lang.visible = portrait or not translation.table.is_empty()

func show_start(title: String = "") -> void:
	_start.show()
	_title.text = title
	_title.visible = not title.is_empty()

func show_end() -> void:
	media.stop()
	_start.hide()
	_title.hide()
	dialogue.clear()
	refresh_text()
	_clear_layer("choices")
	var logo := TextureRect.new()
	logo.texture = assets.texture(assets.fork("assets/title.png"))
	logo.mouse_filter = Control.MOUSE_FILTER_IGNORE
	logo.position = Vector2(650, 430)
	logo.scale = Vector2.ONE * 0.5
	layers.choices.add_child(logo)
	for index in 2:
		var button := Button.new()
		button.text = ["重播", "下一个"][index]
		button.flat = true
		button.position = Vector2(380 if index == 0 else 700, 480)
		button.add_theme_font_override("font", assets.font("title"))
		button.add_theme_font_size_override("font_size", 39)
		button.pressed.connect(func() -> void: choice_requested.emit(-1 - index))
		layers.choices.add_child(button)

func apply_track(track: Dictionary, _index: int, silent: bool, epoch: int, operation: int) -> void:
	media.apply_track(track, silent, epoch, operation)
	for key in ["bg", "middleFg", "fg"]:
		if track.has(key):
			_change_image(key, str(track[key]), str(track.get(key + "Effect", "")), float(track.get(key + "EffectTime", 1000)), silent)
	if track.has("charLabel"):
		_change_actor(track, silent)
	if track.has("still") or (track.has("stillType") and track.has("stillId")):
		var path := ""
		if track.has("still"):
			if str(track.still) != "off":
				path = "images/event/still/%s.jpg" % str(track.still)
		else:
			path = "images/content/%s/card/%s.jpg" % [str(track.stillType), str(track.stillId)]
		_clear_layer("still")
		if not path.is_empty():
			var picture := _picture(assets.external(path))
			if picture != null:
				layers.still.add_child(picture)
	if track.has("stillCtrl"):
		layers.still.visible = str(track.stillCtrl) != "off"
	if track.has("effectLabel"):
		_effect(track, silent)
	var note: String = translation.note("voice", str(track.get("voice", "")))
	if note.is_empty():
		note = translation.note("still", str(track.get("still", track.get("stillId", ""))))
	if not note.is_empty():
		_notes.text = note if language != 0 else ""
	_update_actors()

func _picture(path: String) -> TextureRect:
	var texture: Texture2D = assets.texture(path)
	if texture == null:
		return null
	var picture := TextureRect.new()
	picture.texture = texture
	picture.size = Vector2(1136,640)
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return picture

func _change_image(key: String, value: String, effect: String, duration_ms: float, silent: bool) -> void:
	if key == "fg":
		_foreground = value if value not in ["off", "fade_out"] else ""
	if value in ["off", "fade_out"]:
		if value == "fade_out" and not silent:
			for child in layers[key].get_children():
				var tween := _tween()
				tween.tween_property(child, "modulate:a", 0.0, 1.0)
				tween.tween_callback(child.queue_free)
		else:
			_clear_layer(key)
		return
	var folder := "bg" if key == "bg" else "fg"
	var extension := "jpg" if key == "bg" else "png"
	var picture := _picture(assets.external("images/event/%s/%s.%s" % [folder,value,extension]))
	if picture == null:
		return
	picture.set_meta("image_id", value)
	var previous: Array[Node] = layers[key].get_children()
	layers[key].add_child(picture)
	if key != "bg":
		_adjust_fg(picture)
	if not effect.is_empty() and not silent:
		picture.modulate.a = 0
		var tween := _tween()
		var duration := maxf(0.01, duration_ms / 1000.0 * (0.666 if key == "bg" else 1.0))
		tween.tween_property(picture, "modulate:a", 1.0, duration)
		tween.tween_callback(func() -> void:
			for child in previous:
				if is_instance_valid(child):
					child.queue_free())
	else:
		for child in previous:
			child.queue_free()

func _adjust_fg(picture: TextureRect) -> void:
	var key := str(picture.get_meta("image_id", ""))
	picture.scale = Vector2.ONE
	picture.position = Vector2.ZERO
	if portrait:
		picture.scale.y = float({"001331":1.8,"000481":1.33,"002681":0.833,"003861":1.025}.get(key,1.0))
		picture.position.y = float({"002681":2,"003861":-16}.get(key,0))
		if key in ["001921","001922","001923","004521"]:
			picture.size.y = 639
	else:
		picture.size.y = 640

func _change_actor(track: Dictionary, silent: bool) -> void:
	var label := str(track.charLabel)
	if track.has("charId"):
		var category := str(track.get("charCategory", "stand")).replace("_fix", "").replace("_flex", "")
		var base := "spine/%s/%s/%s" % [str(track.get("charType", "idols")), category, str(track.charId)]
		if not actors.has(label) or actors[label].base_path != base:
			if actors.has(label):
				actors[label].queue_free()
				actors.erase(label)
			var actor := Actor.new()
			actor.portrait = portrait
			layers.actors.add_child(actor)
			if not actor.setup(assets, base, label):
				actor.queue_free()
				return
			actors[label] = actor
	if not actors.has(label):
		return
	var actor: Node2D = actors[label]
	actor.apply_track(track)
	if track.has("charEffect"):
		var value: Dictionary = track.charEffect
		if value.has("alpha"):
			actor.logical_visible = float(value.alpha) > 0 if str(value.get("type", "to")) == "to" else float(value.alpha) < 1
		_animate(actor, value, silent, true)
	elif track.has("charId"):
		actor.logical_visible = true
	actor.set_paused(_paused)

func _effect(track: Dictionary, silent: bool) -> void:
	var key := str(track.effectLabel)
	if not effects.has(key):
		var target: Dictionary = track.get("effectTarget", {}) if track.get("effectTarget") is Dictionary else {}
		if str(target.get("type", "")) != "rect":
			assets.report("未支持特效: " + key)
			return
		var rectangle := ColorRect.new()
		rectangle.color = Color.from_string(str(target.get("color", "000000")), Color.BLACK)
		rectangle.size = Vector2(float(target.get("width",1136)),float(target.get("height",640)))
		rectangle.mouse_filter = Control.MOUSE_FILTER_IGNORE
		rectangle.set_meta("base_size", rectangle.size)
		layers.effects.add_child(rectangle)
		effects[key] = rectangle
	var rectangle: ColorRect = effects[key]
	if portrait and (key.contains("black") or key.contains("white")):
		rectangle.size.y = 1540
		rectangle.position.y = -60
	else:
		rectangle.size = rectangle.get_meta("base_size")
	_animate(rectangle, track.get("effectValue", {}), silent)

func _animate(node: CanvasItem, effect: Dictionary, silent: bool, relative: bool = false) -> void:
	var from := str(effect.get("type", "to")) == "from"
	var duration := maxf(0.001, float(effect.get("time", 0)) / 1000.0)
	var values: Dictionary = {}
	if effect.has("alpha"):
		values["modulate:a"] = float(effect.alpha)
	if effect.has("x"):
		values["position:x"] = float(effect.x) + (float(node.position.x) if relative else 0)
	if effect.has("y"):
		values["position:y"] = float(effect.y) + (float(node.position.y) if relative else 0)
	if effect.has("scale"):
		values["scale"] = Vector2.ONE * float(effect.scale)
	var tween: Tween
	if not silent:
		tween = _tween().set_parallel(true)
		var ease := str(effect.get("ease", effect.get("easing", "easeInOutQuad")))
		tween.set_trans(Tween.TRANS_LINEAR if ease == "none" else Tween.TRANS_QUAD)
		tween.set_ease(Tween.EASE_OUT if ease.contains("Out") and not ease.contains("InOut") else (Tween.EASE_IN if ease.contains("In") and not ease.contains("InOut") else Tween.EASE_IN_OUT))
	for property in values:
		var original: Variant = node.get_indexed(NodePath(property))
		var target: Variant = values[property]
		if from:
			if property == "modulate:a":
				original = 1.0 if float(target) == 0 else 0.0
			if not silent:
				node.set_indexed(NodePath(property), target)
			target = original
		if silent:
			node.set_indexed(NodePath(property), target)
		else:
			tween.tween_property(node, property, target, duration)

func _tween() -> Tween:
	var tween := create_tween()
	_tweens.append(tween)
	if _paused:
		tween.pause()
	return tween

func set_dialogue(track: Dictionary) -> void:
	dialogue = track.duplicate(true)
	_typing = 0
	refresh_text()

func refresh_text() -> void:
	if assets == null:
		return
	layers.dialogue.visible = not dialogue.is_empty()
	if dialogue.is_empty():
		return
	var jp := str(dialogue.get("text", "")).replace("\r\n", "\n")
	var zh: String = translation.translate(jp)
	var speaker := str(dialogue.get("speaker", ""))
	if speaker == "off":
		speaker = ""
	var translated_speaker: String = translation.note("speaker", speaker)
	if translated_speaker.is_empty():
		translated_speaker = speaker
	_speaker.text = speaker if language == 0 else translated_speaker
	if language == 2 and translated_speaker != speaker:
		_speaker.text += " / " + speaker
	_speaker.add_theme_font_override("font", assets.font("jp" if language == 0 else "zh"))
	_speaker.add_theme_font_size_override("font_size", (28 if language == 0 else 35) if portrait else 24)
	_speaker.add_theme_color_override("font_color", Color(0.94,0.94,0.94) if portrait else Color.BLACK)
	_speaker.position = Vector2(40,95) if portrait else Vector2(260,462)
	_text.position = Vector2(80,150) if portrait else Vector2(240,518)
	_text.add_theme_constant_override("line_separation", 8 if portrait else 0)
	_text.size = Vector2(950,290) if portrait else Vector2(650,110)
	_text.add_theme_font_override("normal_font", assets.font("jp" if language == 0 else "zh"))
	_text.add_theme_font_size_override("normal_font_size", (36 if language == 0 else 39) if portrait else 24)
	_text.add_theme_color_override("default_color", Color(0.94,0.94,0.94) if portrait else Color.BLACK)
	_text.text = _escape(jp if language == 0 else zh)
	if language == 2:
		_text.text = "[font_size=%d]%s[/font_size]\n[font_size=%d]%s[/font_size]" % [24 if portrait else 19,_escape(jp),37 if portrait else 23,_escape(zh)]
	_text.visible_characters = int(_typing * 45) if _typing < 1000 else -1
	_frame.visible = not portrait
	if not portrait:
		_frame.texture = assets.texture(assets.external("images/event/text_frame/%s.png" % str(dialogue.get("textFrame", "001"))))
		_frame.position = Vector2(100,450)
		if _frame.texture != null:
			_frame.size = _frame.texture.get_size()

static func _escape(text: String) -> String:
	return text.replace("[", "[lb]")

func show_choices(options: Array) -> void:
	_choices = options.duplicate(true)
	_clear_layer("choices")
	if options.is_empty():
		return
	var shade := ColorRect.new()
	shade.position.y = -150 if portrait else 0
	shade.size = Vector2(1136,1920 if portrait else 640)
	shade.color = Color(0,0,0,0.5)
	layers.choices.add_child(shade)
	for index in options.size():
		var button := TextureButton.new()
		button.texture_normal = assets.texture(assets.external("images/event/select_frame/00%d.png" % (index + 1)))
		button.position = Vector2(568 - button.get_minimum_size().x * 0.5, 160 + index * 130)
		var text := Label.new()
		var jp := str(options[index].text)
		text.text = jp if language == 0 else translation.translate(jp)
		if language == 2:
			text.text = jp + "\n" + translation.translate(jp)
		text.add_theme_font_override("font", assets.font("jp" if language == 0 else "zh"))
		text.add_theme_font_size_override("font_size", 24)
		text.add_theme_color_override("font_color", Color(0.33,0.33,0.33))
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.mouse_filter = Control.MOUSE_FILTER_IGNORE
		text.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		button.add_child(text)
		button.pressed.connect(func() -> void: choice_requested.emit(index))
		layers.choices.add_child(button)

func set_language(value: int) -> void:
	language = value
	refresh_text()
	show_choices(_choices)
	update_buttons()

func _voice_ended(character: String) -> void:
	if actors.has(character):
		actors[character].stop_lip()

func _update_actors() -> void:
	var count := 0
	for actor in actors.values():
		if actor.logical_visible:
			count += 1
	var lowest := INF
	var jersey := false
	for actor in actors.values():
		actor.crowd = count
		actor.covered = COVERED.has(_foreground)
		actor.map_layout()
		if actor.logical_visible:
			lowest = minf(lowest, actor.bottom())
			jersey = jersey or actor.base_path.contains("jersey")
		_tint(actor)
	_cover.visible = count > 0
	# Empty stages have no finite bottom. Feeding INF to a Control corrupts its
	# offsets/size and prevents the cover from rendering even after actors load.
	_cover.position.y = 1170 if jersey else (lowest if is_finite(lowest) else 1920.0)
	if COVERED.has(_foreground):
		_cover.position.y = 1080
	if not portrait:
		_cover.position.y = 640

func _tint(actor: Node) -> void:
	if not portrait or not FG_COLOR.has(_foreground):
		actor.sprite.set("normal_material", null)
		return
	var key := actor.get_instance_id()
	if not _tint_materials.has(key):
		var shader := Shader.new()
		shader.code = OVERLAY_SHADER
		var material := ShaderMaterial.new()
		material.shader = shader
		_tint_materials[key] = material
	var material: ShaderMaterial = _tint_materials[key]
	material.set_shader_parameter("overlay", FG_COLOR[_foreground])
	var viewport_height := get_viewport_rect().size.y
	material.set_shader_parameter("boundary", (global_position.y + canvas.position.y + 1079 * canvas.scale.y) / viewport_height)
	material.set_shader_parameter("top_boundary", (global_position.y + canvas.position.y + 440 * canvas.scale.y) / viewport_height)
	actor.sprite.set("normal_material", material)

func set_paused(value: bool) -> void:
	_paused = value
	media.set_paused(value)
	for actor in actors.values():
		actor.set_paused(value)
	for tween in _tweens:
		if tween.is_valid():
			if value:
				tween.pause()
			else:
				tween.play()

func _process(delta: float) -> void:
	if assets == null:
		return
	if _pressed:
		_hold += delta
		if _hold >= 0.8:
			_long_pressed = true
			_hidden = false
			update_buttons()
	if not _paused:
		_typing += delta
		_text.visible_characters = int(_typing * 45)
	_update_actors()
	_tweens = _tweens.filter(func(tween: Tween) -> bool: return tween.is_valid())

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_pressed = true
			_hold = 0
			_long_pressed = false
		else:
			_pressed = false
			if not _long_pressed:
				_hidden = true
				update_buttons()
				if not auto_play and _choices.is_empty():
					advance_requested.emit()
		accept_event()

func _clear_layer(key: String) -> void:
	for child in layers[key].get_children():
		layers[key].remove_child(child)
		child.queue_free()

func reset() -> void:
	media.stop()
	for tween in _tweens:
		if tween.is_valid():
			tween.kill()
	_tweens.clear()
	for key in ["bg", "middleFg", "actors", "fg", "still", "choices", "effects"]:
		_clear_layer(key)
	actors.clear()
	effects.clear()
	_tint_materials.clear()
	dialogue.clear()
	_choices.clear()
	_foreground = ""
	_notes.text = ""
	_title.hide()
	_start.hide()
	_cover.hide()
	_paused = false
	_hidden = true
	update_layout()
