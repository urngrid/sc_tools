extends Control
const UI := preload("res://app/tool_theme.gd")

const DEFAULT_MODE := &"stand"
const DEFAULT_CATEGORY := &"stand"
const DEFAULT_FULL_ID := "1930010010"
const DEFAULT_ANIMATION := "wait"
const LANDSCAPE_ORIENTATION := &"landscape"
const PORTRAIT_ORIENTATION := &"portrait"
const BACKGROUND_ROTATION_NONE := &"none"
const BACKGROUND_ROTATION_LEFT := &"left"
const BACKGROUND_ROTATION_RIGHT := &"right"
const DEFAULT_BROWSER_PATH := "images/bg"
const SpineMaterials := preload("res://game/scripts/spine/spine_materials.gd")
const SCALE_STEP := 1.08
const MIN_SPINE_SCALE := 0.05
const MAX_SPINE_SCALE := 2.0
const ANIMATION_MIX := 0.3
const RELAY_EVENT_NAME := "relay"
const LOOP_EVENT_NAME := "loop_start"
const LANDSCAPE_WINDOW_SIZE := Vector2i(1320, 820)
const PORTRAIT_WINDOW_SIZE := Vector2i(760, 980)

var mode: StringName = DEFAULT_MODE
var category: StringName = DEFAULT_CATEGORY
var full_id: String = DEFAULT_FULL_ID
var staged_files: Dictionary = {}
var external_files: Dictionary = {}
var spine_load_errors: Array[String] = []
var browser_entries: Array[Dictionary] = []
var all_animation_names: Array[String] = []
var main_animation_names: Array[String] = []
var sub_animation_names: Array[String] = []
var sub_animation_checkboxes: Dictionary = {}
var browser_relative_path := DEFAULT_BROWSER_PATH
var current_background_relative_path := ""
var current_background_media_type := ""
var preview_orientation: StringName = LANDSCAPE_ORIENTATION
var browser_overlay_visible := false
var animation_overlay_visible := false
var background_rotation_mode: StringName = BACKGROUND_ROTATION_NONE
var spine_node: Node
var spine_default_scale := 0.25
var spine_scale_multiplier := 1.0
var spine_position_ratio := Vector2(0.5, 0.72)
var applied_skin_name := ""
var user_moved_spine := false
var is_dragging_spine := false
var drag_last_position := Vector2.ZERO
var browser_overlay_user_positioned := false
var animation_overlay_user_positioned := false
var overlay_drag_target: Control
var overlay_drag_offset := Vector2.ZERO
var active_main_animation := ""
var active_main_relay_animation := ""
var active_main_loop_start_time := -1.0
var active_main_waiting_for_click := false
var active_main_tail_loop_restart_pending := false
var spine_click_candidate := false
var spine_click_moved := false

var root: VBoxContainer
var body: Control
var browser_panel: VBoxContainer
var browser_overlay: PanelContainer
var animation_panel: VBoxContainer
var animation_overlay: PanelContainer
var preview_column: VBoxContainer
var status_label: RichTextLabel
var mode_option: OptionButton
var category_option: OptionButton
var full_id_edit: LineEdit
var animation_option: OptionButton
var load_button: Button
var play_button: Button
var browser_toggle_button: Button
var animation_toggle_button: Button
var main_animation_loop_checkbox: CheckBox
var browser_path_edit: LineEdit
var browser_item_list: ItemList
var animation_item_list: ItemList
var sub_animation_scroll: ScrollContainer
var sub_animation_list: VBoxContainer
var preview_frame_host: Control
var preview_frame: Control
var background_layer: Control
var background_texture_rect: TextureRect
var background_video_player: VideoStreamPlayer
var spine_layer: Control
var orientation_toggle_button: Button
var rotate_background_button: Button
var reset_view_button: Button

func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	theme = UI.create()
	UI.background(self)
	_build_ui()
	_sync_controls_from_state()
	_browse_to(DEFAULT_BROWSER_PATH)
	call_deferred("_resize_window_for_orientation")
	call_deferred("_load_current_spine")

func _build_ui() -> void:
	root = VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 4)
	root.offset_left = 8
	root.offset_top = 8
	root.offset_right = -8
	root.offset_bottom = -8
	add_child(root)

	var header := HFlowContainer.new()
	header.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_theme_constant_override("h_separation", 4)
	header.add_theme_constant_override("v_separation", 4)
	root.add_child(header)

	var back_button := Button.new()
	back_button.text = "<"
	back_button.pressed.connect(_go_back)
	header.add_child(back_button)

	var title := Label.new()
	title.text = "Spine"
	header.add_child(title)

	mode_option = OptionButton.new()
	mode_option.add_item("stand")
	mode_option.add_item("chibi")
	mode_option.item_selected.connect(_on_mode_selected)
	header.add_child(mode_option)

	category_option = OptionButton.new()
	category_option.item_selected.connect(_on_category_selected)
	header.add_child(category_option)

	full_id_edit = LineEdit.new()
	full_id_edit.custom_minimum_size = Vector2(112, 0)
	full_id_edit.text_submitted.connect(func (_text: String) -> void: _load_current_spine())
	header.add_child(full_id_edit)

	load_button = Button.new()
	load_button.text = "Load"
	load_button.pressed.connect(_load_current_spine)
	header.add_child(load_button)

	browser_toggle_button = Button.new()
	browser_toggle_button.text = "Assets"
	browser_toggle_button.toggle_mode = true
	browser_toggle_button.button_pressed = browser_overlay_visible
	browser_toggle_button.pressed.connect(_toggle_browser_panel)
	header.add_child(browser_toggle_button)

	orientation_toggle_button = Button.new()
	orientation_toggle_button.text = "16:9"
	orientation_toggle_button.pressed.connect(_toggle_preview_orientation)
	header.add_child(orientation_toggle_button)

	animation_toggle_button = Button.new()
	animation_toggle_button.text = "Anim"
	animation_toggle_button.toggle_mode = true
	animation_toggle_button.button_pressed = animation_overlay_visible
	animation_toggle_button.pressed.connect(_toggle_animation_panel)
	header.add_child(animation_toggle_button)

	play_button = Button.new()
	play_button.text = "Play"
	play_button.pressed.connect(_play_selected_animation)
	header.add_child(play_button)

	reset_view_button = Button.new()
	reset_view_button.text = "Reset"
	reset_view_button.pressed.connect(_reset_spine_view)
	header.add_child(reset_view_button)

	rotate_background_button = Button.new()
	rotate_background_button.text = "BG None"
	rotate_background_button.pressed.connect(_cycle_background_rotation)
	header.add_child(rotate_background_button)

	animation_option = OptionButton.new()
	animation_option.item_selected.connect(_on_animation_selected)
	# This legacy selection model is hidden but must have a lifecycle owner.
	animation_option.hide()
	add_child(animation_option)

	body = Control.new()
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(body)

	_build_preview_panel()
	_build_browser_panel()
	_build_animation_panel()
	_build_status_panel()
	_build_spine_overlay_layer()
	_apply_browser_panel_visibility()
	_apply_animation_panel_visibility()

func _build_browser_panel() -> void:
	browser_overlay = PanelContainer.new()
	browser_overlay.custom_minimum_size = Vector2(360, 420)
	browser_overlay.visible = false
	browser_overlay.z_index = 50
	var overlay_style := StyleBoxFlat.new()
	overlay_style.bg_color = Color("faf9fcf5")
	overlay_style.border_color = UI.LINE
	overlay_style.set_border_width_all(1)
	overlay_style.set_corner_radius_all(6)
	browser_overlay.add_theme_stylebox_override("panel", overlay_style)
	preview_frame_host.add_child(browser_overlay)

	browser_panel = VBoxContainer.new()
	browser_panel.custom_minimum_size = Vector2(340, 400)
	browser_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	browser_panel.add_theme_constant_override("separation", 4)
	browser_overlay.add_child(browser_panel)

	var title_row := HBoxContainer.new()
	title_row.mouse_filter = Control.MOUSE_FILTER_STOP
	title_row.add_theme_constant_override("separation", 4)
	title_row.gui_input.connect(func (event: InputEvent) -> void: _on_overlay_title_gui_input(event, browser_overlay))
	browser_panel.add_child(title_row)

	var browser_title := Label.new()
	browser_title.text = "Assets"
	browser_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(browser_title)

	var close_button := Button.new()
	close_button.text = "X"
	close_button.pressed.connect(_toggle_browser_panel)
	title_row.add_child(close_button)

	var shortcuts := HBoxContainer.new()
	shortcuts.add_theme_constant_override("separation", 4)
	browser_panel.add_child(shortcuts)

	_add_shortcut_button(shortcuts, "Root", "")
	_add_shortcut_button(shortcuts, "BG", "images/bg")
	_add_shortcut_button(shortcuts, "Movies", "movies")
	_add_shortcut_button(shortcuts, "Spine", "spine")

	var path_row := HBoxContainer.new()
	path_row.add_theme_constant_override("separation", 4)
	browser_panel.add_child(path_row)

	var up_button := Button.new()
	up_button.text = "Up"
	up_button.pressed.connect(_browse_up)
	path_row.add_child(up_button)

	browser_path_edit = LineEdit.new()
	browser_path_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	browser_path_edit.text_submitted.connect(func (text: String) -> void: _browse_to(text))
	path_row.add_child(browser_path_edit)

	var go_button := Button.new()
	go_button.text = "Go"
	go_button.pressed.connect(func () -> void: _browse_to(browser_path_edit.text))
	path_row.add_child(go_button)

	browser_item_list = ItemList.new()
	browser_item_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	browser_item_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	browser_item_list.item_selected.connect(_on_browser_item_selected)
	browser_item_list.item_activated.connect(_on_browser_item_activated)
	browser_panel.add_child(browser_item_list)

func _build_animation_panel() -> void:
	animation_overlay = PanelContainer.new()
	animation_overlay.custom_minimum_size = Vector2(240, 320)
	animation_overlay.visible = false
	animation_overlay.z_index = 55
	var overlay_style := StyleBoxFlat.new()
	overlay_style.bg_color = Color("faf9fcf5")
	overlay_style.border_color = UI.LINE
	overlay_style.set_border_width_all(1)
	overlay_style.set_corner_radius_all(6)
	animation_overlay.add_theme_stylebox_override("panel", overlay_style)
	preview_frame_host.add_child(animation_overlay)

	animation_panel = VBoxContainer.new()
	animation_panel.custom_minimum_size = Vector2(220, 300)
	animation_panel.size_flags_vertical = Control.SIZE_EXPAND_FILL
	animation_panel.add_theme_constant_override("separation", 4)
	animation_overlay.add_child(animation_panel)

	var title_row := HBoxContainer.new()
	title_row.mouse_filter = Control.MOUSE_FILTER_STOP
	title_row.add_theme_constant_override("separation", 4)
	title_row.gui_input.connect(func (event: InputEvent) -> void: _on_overlay_title_gui_input(event, animation_overlay))
	animation_panel.add_child(title_row)

	var animation_title := Label.new()
	animation_title.text = "Animations"
	animation_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title_row.add_child(animation_title)

	var close_button := Button.new()
	close_button.text = "X"
	close_button.pressed.connect(_toggle_animation_panel)
	title_row.add_child(close_button)

	var main_label := Label.new()
	main_label.text = "Main"
	animation_panel.add_child(main_label)

	main_animation_loop_checkbox = CheckBox.new()
	main_animation_loop_checkbox.text = "Loop"
	main_animation_loop_checkbox.button_pressed = true
	main_animation_loop_checkbox.toggled.connect(func (_pressed: bool) -> void: _play_selected_animation())
	animation_panel.add_child(main_animation_loop_checkbox)

	animation_item_list = ItemList.new()
	animation_item_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	animation_item_list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	animation_item_list.item_selected.connect(_on_animation_item_selected)
	animation_item_list.item_activated.connect(_on_animation_item_activated)
	animation_panel.add_child(animation_item_list)

	var sub_label := Label.new()
	sub_label.text = "Slots"
	animation_panel.add_child(sub_label)

	sub_animation_scroll = ScrollContainer.new()
	sub_animation_scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub_animation_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	animation_panel.add_child(sub_animation_scroll)

	sub_animation_list = VBoxContainer.new()
	sub_animation_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub_animation_list.add_theme_constant_override("separation", 2)
	sub_animation_scroll.add_child(sub_animation_list)

func _build_preview_panel() -> void:
	preview_column = VBoxContainer.new()
	preview_column.set_anchors_preset(Control.PRESET_FULL_RECT)
	preview_column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_column.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_column.add_theme_constant_override("separation", 4)
	body.add_child(preview_column)

	var preview_area := Control.new()
	preview_area.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_area.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_column.add_child(preview_area)

	preview_frame_host = Control.new()
	preview_frame_host.set_anchors_preset(Control.PRESET_FULL_RECT)
	preview_frame_host.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	preview_frame_host.size_flags_vertical = Control.SIZE_EXPAND_FILL
	preview_frame_host.resized.connect(_layout_preview_frame)
	preview_area.add_child(preview_frame_host)

	preview_frame = Control.new()
	preview_frame.clip_contents = true
	preview_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_frame_host.add_child(preview_frame)

	background_layer = Control.new()
	background_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	preview_frame.add_child(background_layer)

	background_texture_rect = TextureRect.new()
	background_texture_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	background_texture_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	background_texture_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background_layer.add_child(background_texture_rect)

	background_video_player = VideoStreamPlayer.new()
	background_video_player.expand = true
	background_video_player.loop = true
	background_video_player.mouse_filter = Control.MOUSE_FILTER_IGNORE
	background_video_player.visible = false
	background_layer.add_child(background_video_player)

func _build_spine_overlay_layer() -> void:
	spine_layer = Control.new()
	spine_layer.set_anchors_preset(Control.PRESET_FULL_RECT)
	spine_layer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	spine_layer.z_index = 100
	add_child(spine_layer)

func _build_status_panel() -> void:
	status_label = RichTextLabel.new()
	status_label.custom_minimum_size = Vector2(0, 28)
	status_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	status_label.bbcode_enabled = true
	status_label.fit_content = false
	root.add_child(status_label)

func _add_shortcut_button(parent: Control, text: String, path: String) -> void:
	var button := Button.new()
	button.text = text
	button.pressed.connect(func () -> void: _browse_to(path))
	parent.add_child(button)

func _toggle_browser_panel() -> void:
	browser_overlay_visible = not browser_overlay_visible
	_apply_browser_panel_visibility()

func _toggle_animation_panel() -> void:
	animation_overlay_visible = not animation_overlay_visible
	_apply_animation_panel_visibility()

func _apply_browser_panel_visibility() -> void:
	if browser_overlay != null:
		browser_overlay.visible = browser_overlay_visible
		_layout_browser_overlay()
	if browser_toggle_button != null:
		browser_toggle_button.button_pressed = browser_overlay_visible

func _apply_animation_panel_visibility() -> void:
	if animation_overlay != null:
		animation_overlay.visible = animation_overlay_visible
		_layout_animation_overlay()
	if animation_toggle_button != null:
		animation_toggle_button.button_pressed = animation_overlay_visible

func _on_overlay_title_gui_input(event: InputEvent, overlay: Control) -> void:
	if overlay == null:
		return
	if event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
		if mouse_button.button_index == MOUSE_BUTTON_LEFT:
			if mouse_button.pressed:
				overlay_drag_target = overlay
				overlay_drag_offset = overlay.get_global_mouse_position() - overlay.global_position
				_mark_overlay_user_positioned(overlay)
			elif overlay_drag_target == overlay:
				overlay_drag_target = null
			accept_event()
	elif event is InputEventMouseMotion and overlay_drag_target == overlay:
		var next_position := overlay.get_global_mouse_position() - overlay_drag_offset - preview_frame_host.global_position
		overlay.position = _clamp_overlay_position(overlay, next_position)
		accept_event()

func _mark_overlay_user_positioned(overlay: Control) -> void:
	if overlay == browser_overlay:
		browser_overlay_user_positioned = true
	elif overlay == animation_overlay:
		animation_overlay_user_positioned = true

func _clamp_overlay_position(overlay: Control, desired_position: Vector2) -> Vector2:
	if preview_frame_host == null:
		return desired_position
	var host_size := preview_frame_host.size
	var max_position := Vector2(
		maxf(0.0, host_size.x - overlay.size.x),
		maxf(0.0, host_size.y - overlay.size.y)
	)
	return Vector2(
		clampf(desired_position.x, 0.0, max_position.x),
		clampf(desired_position.y, 0.0, max_position.y)
	)

func _sync_controls_from_state() -> void:
	_set_option_by_text(mode_option, String(mode))
	_rebuild_category_options()
	_set_option_by_text(category_option, String(category))
	full_id_edit.text = full_id
	_update_orientation_buttons()

func _rebuild_category_options() -> void:
	category_option.clear()
	if mode == &"chibi":
		category_option.add_item("cb")
		category_option.add_item("cb_costume")
		if not [StringName("cb"), StringName("cb_costume")].has(category):
			category = &"cb"
	else:
		category_option.add_item("stand")
		category_option.add_item("stand_costume")
		if not [StringName("stand"), StringName("stand_costume")].has(category):
			category = &"stand"

func _browse_to(relative_path: String) -> void:
	var result: Dictionary = ExternalAssetResolver.list_external_directory(relative_path)
	if not bool(result.get("ok", false)):
		_set_status("[color=red]%s[/color]" % String(result.get("error", "Failed to browse assets")))
		return

	browser_relative_path = String(result.get("relative_path", ""))
	browser_path_edit.text = browser_relative_path
	browser_entries = result.get("entries", [])
	browser_item_list.clear()
	for entry in browser_entries:
		var name := String(entry.get("name", ""))
		var media_type := String(entry.get("media_type", "unsupported"))
		var is_directory := bool(entry.get("is_directory", false))
		var prefix := _media_prefix(media_type) if media_type == "spine" else ("[DIR] " if is_directory else _media_prefix(media_type))
		var index := browser_item_list.add_item("%s%s" % [prefix, name])
		browser_item_list.set_item_metadata(index, entry)
		browser_item_list.set_item_tooltip(index, String(entry.get("relative_path", "")))
		if not is_directory and media_type == "unsupported":
			browser_item_list.set_item_custom_fg_color(index, Color(0.62, 0.62, 0.62))
	_update_status()

func _browse_up() -> void:
	if browser_relative_path == "":
		return
	var slash := browser_relative_path.rfind("/")
	_browse_to("" if slash == -1 else browser_relative_path.substr(0, slash))

func _on_browser_item_selected(index: int) -> void:
	if index < 0 or index >= browser_item_list.item_count:
		return
	var entry: Dictionary = browser_item_list.get_item_metadata(index)
	if bool(entry.get("is_directory", false)):
		var media_type := String(entry.get("media_type", "directory"))
		var action := "Double-click to load Spine." if media_type == "spine" else "Double-click to open."
		_set_status("%s  %s" % [String(entry.get("relative_path", "")), action])
		return
	var action_text := "Double-click to load Spine." if String(entry.get("media_type", "unsupported")) == "spine" else "Double-click to use as background."
	_set_status("%s  media: %s  %s" % [
		String(entry.get("relative_path", "")),
		String(entry.get("media_type", "unsupported")),
		action_text,
	])

func _on_browser_item_activated(index: int) -> void:
	if index < 0 or index >= browser_item_list.item_count:
		return
	var entry: Dictionary = browser_item_list.get_item_metadata(index)
	var media_type := String(entry.get("media_type", "unsupported"))
	if media_type == "spine":
		_load_spine_from_asset_entry(String(entry.get("relative_path", "")))
	elif bool(entry.get("is_directory", false)):
		_browse_to(String(entry.get("relative_path", "")))
	else:
		_set_background_from_relative_path(String(entry.get("relative_path", "")))

func _media_prefix(media_type: String) -> String:
	if media_type == "spine":
		return "[SPN] "
	if media_type == "image":
		return "[IMG] "
	if media_type == "video":
		return "[VID] "
	return "[---] "

func _set_background_from_relative_path(relative_path: String) -> void:
	var result: Dictionary = ExternalAssetResolver.resolve_background_media(relative_path)
	if not bool(result.get("ok", false)):
		_set_status("[color=red]%s[/color]" % String(result.get("error", "Failed to load background")))
		return

	var absolute_path := String(result.get("absolute_path", ""))
	var media_type := String(result.get("media_type", "unsupported"))
	if media_type == "image":
		_load_image_background(absolute_path, String(result.get("relative_path", "")))
	elif media_type == "video":
		_load_video_background(absolute_path, String(result.get("relative_path", "")))
	else:
		_set_status("[color=red]Unsupported background media: %s[/color]" % relative_path)

func _load_spine_from_asset_entry(relative_path: String) -> void:
	var base_path := ExternalAssetResolver.resolve_spine_base_path_from_entry(relative_path)
	if base_path == "":
		_set_status("[color=red]Not a complete Spine triplet: %s[/color]" % relative_path)
		return
	var inferred: Dictionary = ExternalAssetResolver.infer_spine_selection(base_path)
	if bool(inferred.get("ok", false)):
		mode = StringName(String(inferred.get("mode", String(mode))))
		category = StringName(String(inferred.get("category", String(category))))
		full_id = String(inferred.get("full_id", full_id))
		_sync_controls_from_state()

	_set_status("Loading Spine %s" % base_path)
	_load_spine_stage_result(ExternalAssetResolver.stage_spine_base_path(base_path))

func _load_image_background(absolute_path: String, relative_path: String) -> void:
	var image := Image.new()
	var err := image.load(absolute_path)
	if err != OK:
		_set_status("[color=red]Failed to load image background: %s[/color]" % error_string(err))
		return
	background_video_player.stop()
	background_video_player.visible = false
	background_video_player.stream = null
	background_texture_rect.texture = ImageTexture.create_from_image(image)
	background_texture_rect.visible = true
	current_background_relative_path = relative_path
	current_background_media_type = "image"
	_update_status()

func _load_video_background(absolute_path: String, relative_path: String) -> void:
	var stream: Variant = null
	var extension := absolute_path.get_extension().to_lower()
	if extension == "ogv" or extension == "ogg":
		stream = VideoStreamTheora.new()
		stream.set("file", absolute_path)
	elif ClassDB.class_exists("FFmpegVideoStream"):
		stream = ClassDB.instantiate("FFmpegVideoStream")
		if stream != null:
			stream.set("file", absolute_path)
	else:
		_set_status("[color=yellow]FFmpeg video plugin is not installed. Cannot play video: %s[/color]" % relative_path)
		return

	if stream == null:
		_set_status("[color=red]Failed to create video stream for: %s[/color]" % relative_path)
		return

	background_texture_rect.visible = false
	background_video_player.stream = stream
	background_video_player.visible = true
	background_video_player.play()
	current_background_relative_path = relative_path
	current_background_media_type = "video"
	_update_status()

func _load_current_spine() -> void:
	full_id = full_id_edit.text.strip_edges()
	if full_id == "":
		_set_status("[color=red]fullId is required.[/color]")
		return

	_set_status("Loading %s / %s / %s" % [String(mode), String(category), full_id])
	var result := ExternalAssetResolver.stage_spine_triplet(mode, category, full_id)
	if not bool(result.get("ok", false)) and mode == &"stand":
		var fallback_category := &"stand_costume" if category == &"stand" else &"stand"
		var fallback_result := ExternalAssetResolver.stage_spine_triplet(mode, fallback_category, full_id)
		if bool(fallback_result.get("ok", false)):
			category = fallback_category
			_set_option_by_text(category_option, String(category))
			result = fallback_result

	_load_spine_stage_result(result)

func _load_spine_stage_result(result: Dictionary) -> void:
	if not bool(result.get("ok", false)):
		_clear_spine_node()
		_clear_animation_list()
		_set_status("[color=red]%s[/color]" % String(result.get("error", "Unknown load error")))
		return

	staged_files = result.get("staged_files", {})
	external_files = result.get("external_files", {})
	_populate_animation_list(String(staged_files.get("data.json", "")))
	_try_create_spine_node()
	_update_status(result)

func _try_create_spine_node() -> void:
	_clear_spine_node()
	spine_load_errors.clear()
	applied_skin_name = ""
	user_moved_spine = false
	spine_scale_multiplier = 1.0
	if not _has_spine_runtime():
		_show_static_preview(String(staged_files.get("data.png", "")))
		return

	_create_spine_instance(String(staged_files.get("runtime.json", "")))
	if spine_node != null and is_instance_valid(spine_node):
		_layout_spine_node(true)
		_play_selected_animation()

func _create_spine_instance(skeleton_res_path: String) -> void:
	if skeleton_res_path == "":
		spine_load_errors.append("Runtime Spine JSON is missing.")
		return

	var skeleton_path := ProjectSettings.globalize_path(skeleton_res_path)
	var atlas_path := ProjectSettings.globalize_path(String(staged_files.get("data.atlas", "")))
	var skeleton_file_res: Variant = ClassDB.instantiate("SpineSkeletonFileResource")
	var atlas_res: Variant = ClassDB.instantiate("SpineAtlasResource")
	var skeleton_data_res: Variant = ClassDB.instantiate("SpineSkeletonDataResource")
	var sprite: Variant = ClassDB.instantiate("SpineSprite")
	if skeleton_file_res == null or atlas_res == null or skeleton_data_res == null or sprite == null:
		spine_load_errors.append("Failed to instantiate spine-godot runtime classes.")
		return

	var skeleton_error: int = int(skeleton_file_res.call("load_from_file", skeleton_path))
	var atlas_error: int = int(atlas_res.call("load_from_atlas_file", atlas_path))
	if skeleton_error != OK or atlas_error != OK:
		spine_load_errors.append("Failed to load Spine files: skeleton=%s atlas=%s" % [error_string(skeleton_error), error_string(atlas_error)])
		return

	skeleton_data_res.set("skeleton_file_res", skeleton_file_res)
	skeleton_data_res.set("atlas_res", atlas_res)
	if skeleton_data_res.has_method("set_default_mix"):
		skeleton_data_res.call("set_default_mix", ANIMATION_MIX)
	else:
		skeleton_data_res.set("default_mix", ANIMATION_MIX)
	if skeleton_data_res.has_method("update_skeleton_data"):
		skeleton_data_res.call("update_skeleton_data")
	if skeleton_data_res.has_method("is_skeleton_data_loaded") and not bool(skeleton_data_res.call("is_skeleton_data_loaded")):
		var spine_version := ExternalAssetResolver.read_spine_version(String(staged_files.get("data.json", "")))
		if spine_version != "":
			spine_load_errors.append("Skeleton data did not load. Asset export version is %s; verify it matches the installed spine-godot runtime." % spine_version)
		else:
			spine_load_errors.append("Skeleton data did not load from staged files.")
		return

	sprite.set("skeleton_data_res", skeleton_data_res)
	SpineMaterials.apply_straight_alpha_materials(sprite)
	spine_layer.add_child(sprite)
	_apply_normal_cb_skin(sprite)
	spine_node = sprite

func _apply_normal_cb_skin(sprite: Object) -> void:
	if not _should_apply_cb_normal_skin():
		return

	var skin_names := ExternalAssetResolver.read_spine_skin_names(String(staged_files.get("data.json", "")))
	if not skin_names.has("normal"):
		return

	var applied := false
	var skeleton: Variant = null
	if sprite.has_method("set_skin_by_name"):
		sprite.call("set_skin_by_name", "normal")
		applied = true
	elif sprite.has_method("get_skeleton"):
		skeleton = sprite.call("get_skeleton")
		if skeleton != null and skeleton.has_method("set_skin_by_name"):
			skeleton.call("set_skin_by_name", "normal")
			applied = true

	if applied:
		applied_skin_name = "normal"
		_reset_spine_setup_pose(sprite, skeleton)
	else:
		spine_load_errors.append("CB Spine has a normal skin, but the current spine-godot API did not expose a skin setter.")

func _should_apply_cb_normal_skin() -> bool:
	return String(category).begins_with("cb")

func _reset_spine_setup_pose(sprite: Object, skeleton: Variant) -> void:
	if sprite.has_method("set_slots_to_setup_pose"):
		sprite.call("set_slots_to_setup_pose")
	elif skeleton != null and skeleton.has_method("set_slots_to_setup_pose"):
		skeleton.call("set_slots_to_setup_pose")
	elif sprite.has_method("set_to_setup_pose"):
		sprite.call("set_to_setup_pose")
	elif skeleton != null and skeleton.has_method("set_to_setup_pose"):
		skeleton.call("set_to_setup_pose")

func _clear_spine_node() -> void:
	_reset_main_animation_runtime_state()
	if spine_node != null and is_instance_valid(spine_node):
		spine_node.queue_free()
	spine_node = null

func _show_static_preview(path: String) -> void:
	if path == "":
		return
	var image := Image.new()
	var err := image.load(ProjectSettings.globalize_path(path))
	if err != OK:
		return
	background_video_player.stop()
	background_video_player.visible = false
	background_texture_rect.texture = ImageTexture.create_from_image(image)
	background_texture_rect.visible = true
	current_background_relative_path = "fallback: %s" % path
	current_background_media_type = "image"

func _layout_preview_frame() -> void:
	if preview_frame_host == null or preview_frame == null:
		return
	var host_size := preview_frame_host.size
	if host_size.x <= 0.0 or host_size.y <= 0.0:
		return

	var ratio := Vector2(16.0, 9.0) if preview_orientation == LANDSCAPE_ORIENTATION else Vector2(9.0, 16.0)
	var target_width := host_size.x
	var target_height := target_width * ratio.y / ratio.x
	if target_height > host_size.y:
		target_height = host_size.y
		target_width = target_height * ratio.x / ratio.y

	preview_frame.size = Vector2(target_width, target_height)
	preview_frame.position = (host_size - preview_frame.size) * 0.5
	_layout_background_layer()
	_layout_browser_overlay()
	_layout_animation_overlay()
	_layout_spine_node(false)
	_update_status()

func _layout_browser_overlay() -> void:
	if browser_overlay == null or preview_frame == null:
		return
	var overlay_size := Vector2(
		minf(380.0, maxf(280.0, preview_frame.size.x * 0.42)),
		minf(480.0, maxf(280.0, preview_frame.size.y * 0.70))
	)
	browser_overlay.size = overlay_size
	if browser_overlay_user_positioned:
		browser_overlay.position = _clamp_overlay_position(browser_overlay, browser_overlay.position)
	else:
		browser_overlay.position = _clamp_overlay_position(browser_overlay, preview_frame.position + Vector2(12.0, 12.0))

func _layout_animation_overlay() -> void:
	if animation_overlay == null or preview_frame == null:
		return
	var overlay_size := Vector2(
		minf(300.0, maxf(220.0, preview_frame.size.x * 0.34)),
		minf(420.0, maxf(240.0, preview_frame.size.y * 0.62))
	)
	animation_overlay.size = overlay_size
	if animation_overlay_user_positioned:
		animation_overlay.position = _clamp_overlay_position(animation_overlay, animation_overlay.position)
	else:
		animation_overlay.position = _clamp_overlay_position(
			animation_overlay,
			preview_frame.position + Vector2(maxf(12.0, preview_frame.size.x - overlay_size.x - 12.0), 12.0)
		)

func _layout_background_layer() -> void:
	if background_layer == null or preview_frame == null:
		return
	var frame_size := preview_frame.size
	if frame_size.x <= 0.0 or frame_size.y <= 0.0:
		return

	if background_rotation_mode == BACKGROUND_ROTATION_NONE:
		background_layer.rotation = 0.0
		background_layer.position = Vector2.ZERO
		background_layer.size = frame_size
	else:
		var rotation_sign := -1.0 if background_rotation_mode == BACKGROUND_ROTATION_LEFT else 1.0
		background_layer.rotation = rotation_sign * PI * 0.5
		background_layer.size = Vector2(frame_size.y, frame_size.x)
		if background_rotation_mode == BACKGROUND_ROTATION_LEFT:
			background_layer.position = Vector2(0.0, frame_size.y)
		else:
			background_layer.position = Vector2(frame_size.x, 0.0)

	background_texture_rect.position = Vector2.ZERO
	background_texture_rect.size = background_layer.size
	background_video_player.position = Vector2.ZERO
	background_video_player.size = background_layer.size

func _layout_spine_node(reset_transform: bool) -> void:
	if spine_node == null or not is_instance_valid(spine_node) or preview_frame == null or spine_layer == null:
		return
	var frame_size := preview_frame.size
	var layer_size := spine_layer.size
	if frame_size.x <= 0.0 or frame_size.y <= 0.0 or layer_size.x <= 0.0 or layer_size.y <= 0.0:
		return
	spine_default_scale = _calculate_default_spine_scale(frame_size)
	if reset_transform:
		var preview_origin := preview_frame.get_global_rect().position - spine_layer.get_global_rect().position
		var default_position := preview_origin + frame_size * Vector2(0.5, 0.72 if mode == &"stand" else 0.76)
		spine_position_ratio = Vector2(default_position.x / layer_size.x, default_position.y / layer_size.y)
		user_moved_spine = false
	var final_scale: float = clampf(spine_default_scale * spine_scale_multiplier, MIN_SPINE_SCALE, MAX_SPINE_SCALE)
	spine_node.set("scale", Vector2.ONE * final_scale)
	spine_node.set("position", layer_size * spine_position_ratio)

func _calculate_default_spine_scale(frame_size: Vector2) -> float:
	var bounds := ExternalAssetResolver.read_spine_bounds(String(staged_files.get("data.json", "")))
	if bounds.x <= 0.0 or bounds.y <= 0.0:
		return 0.25
	var width_fit: float = frame_size.x * (0.45 if preview_orientation == LANDSCAPE_ORIENTATION else 0.75) / bounds.x
	var height_fit: float = frame_size.y * (0.80 if preview_orientation == LANDSCAPE_ORIENTATION else 0.70) / bounds.y
	var raw_scale: float = minf(width_fit, height_fit)
	if mode == &"chibi":
		return clampf(raw_scale, 0.15, 1.2)
	return clampf(raw_scale, 0.08, 0.8)

func _set_preview_orientation(orientation: StringName) -> void:
	if preview_orientation == orientation:
		return
	preview_orientation = orientation
	_update_preview_controls_layout()
	_resize_window_for_orientation()
	_layout_preview_frame()

func _update_preview_controls_layout() -> void:
	_update_orientation_buttons()

func _update_orientation_buttons() -> void:
	if orientation_toggle_button != null:
		orientation_toggle_button.text = "16:9" if preview_orientation == LANDSCAPE_ORIENTATION else "9:16"
	if rotate_background_button != null:
		rotate_background_button.text = "BG %s" % String(background_rotation_mode).capitalize()

func _toggle_preview_orientation() -> void:
	var next_orientation := PORTRAIT_ORIENTATION if preview_orientation == LANDSCAPE_ORIENTATION else LANDSCAPE_ORIENTATION
	_set_preview_orientation(next_orientation)

func _cycle_background_rotation() -> void:
	if background_rotation_mode == BACKGROUND_ROTATION_NONE:
		background_rotation_mode = BACKGROUND_ROTATION_LEFT
	elif background_rotation_mode == BACKGROUND_ROTATION_LEFT:
		background_rotation_mode = BACKGROUND_ROTATION_RIGHT
	else:
		background_rotation_mode = BACKGROUND_ROTATION_NONE
	_layout_background_layer()
	_update_orientation_buttons()
	_update_status()

func _resize_window_for_orientation() -> void:
	if OS.has_feature("headless"):
		return
	var target_size := LANDSCAPE_WINDOW_SIZE if preview_orientation == LANDSCAPE_ORIENTATION else PORTRAIT_WINDOW_SIZE
	var window := get_window()
	var host: Node = window.get_meta("tool_host", null)
	if host != null and host.has_method("request_size"):
		host.request_size(window, target_size)
	else:
		window.size = target_size

func _reset_spine_view() -> void:
	spine_scale_multiplier = 1.0
	_layout_spine_node(true)
	_update_status()

func _input(event: InputEvent) -> void:
	_handle_spine_window_input(event)

func _process(_delta: float) -> void:
	_update_main_animation_tail_loop()

func _handle_spine_window_input(event: InputEvent) -> void:
	if spine_node == null or not is_instance_valid(spine_node):
		return
	if event is InputEventMouseButton:
		var mouse_button := event as InputEventMouseButton
		if mouse_button.pressed and _is_position_inside_visible_overlay(mouse_button.position):
			return
		var local_position := _event_position_to_spine_layer(mouse_button.position)
		if mouse_button.button_index == MOUSE_BUTTON_LEFT:
			if mouse_button.pressed:
				spine_click_candidate = false
				spine_click_moved = false
				if mouse_button.double_click and _is_position_near_spine(local_position):
					_play_random_main_animation()
					is_dragging_spine = false
					return
				is_dragging_spine = _is_position_near_spine(local_position)
				spine_click_candidate = is_dragging_spine
				drag_last_position = local_position
			else:
				if spine_click_candidate and not spine_click_moved and _is_position_near_spine(local_position):
					_return_main_animation_to_wait()
				is_dragging_spine = false
				spine_click_candidate = false
		elif mouse_button.pressed and mouse_button.button_index == MOUSE_BUTTON_WHEEL_UP:
			if _is_position_near_spine(local_position):
				_scale_spine_at(local_position, SCALE_STEP)
		elif mouse_button.pressed and mouse_button.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			if _is_position_near_spine(local_position):
				_scale_spine_at(local_position, 1.0 / SCALE_STEP)
	elif event is InputEventMouseMotion and is_dragging_spine:
		var motion := event as InputEventMouseMotion
		var local_position := _event_position_to_spine_layer(motion.position)
		var delta := local_position - drag_last_position
		drag_last_position = local_position
		if delta.length() > 1.0:
			spine_click_moved = true
		var current_position: Vector2 = spine_node.get("position")
		var next_position := current_position + delta
		spine_node.set("position", next_position)
		spine_position_ratio = _safe_position_ratio(next_position)
		user_moved_spine = true
		_update_status()

func _event_position_to_spine_layer(event_position: Vector2) -> Vector2:
	if spine_layer == null:
		return event_position
	return event_position - spine_layer.get_global_rect().position

func _is_position_inside_visible_overlay(position: Vector2) -> bool:
	if browser_overlay != null and browser_overlay.visible and browser_overlay.get_global_rect().has_point(position):
		return true
	if animation_overlay != null and animation_overlay.visible and animation_overlay.get_global_rect().has_point(position):
		return true
	return false

func _is_position_near_spine(position: Vector2) -> bool:
	if spine_node == null or not is_instance_valid(spine_node):
		return false
	var current_position: Vector2 = spine_node.get("position")
	var bounds := ExternalAssetResolver.read_spine_bounds(String(staged_files.get("data.json", "")))
	var current_scale := _current_spine_scale()
	var half_extents := Vector2(
		maxf(72.0, bounds.x * current_scale * 0.55),
		maxf(96.0, bounds.y * current_scale * 0.55)
	)
	var rect := Rect2(current_position - half_extents, half_extents * 2.0)
	return rect.has_point(position)

func _scale_spine_at(_position: Vector2, factor: float) -> void:
	spine_scale_multiplier = clampf(spine_scale_multiplier * factor, MIN_SPINE_SCALE / maxf(spine_default_scale, 0.001), MAX_SPINE_SCALE / maxf(spine_default_scale, 0.001))
	_layout_spine_node(false)
	_update_status()

func _safe_position_ratio(position: Vector2) -> Vector2:
	var layer_size := spine_layer.size if spine_layer != null else Vector2.ZERO
	if layer_size.x <= 0.0 or layer_size.y <= 0.0:
		return spine_position_ratio
	return Vector2(position.x / layer_size.x, position.y / layer_size.y)

func _clear_animation_list() -> void:
	animation_option.clear()
	animation_option.disabled = true
	all_animation_names.clear()
	main_animation_names.clear()
	sub_animation_names.clear()
	sub_animation_checkboxes.clear()
	if animation_item_list != null:
		animation_item_list.clear()
	if sub_animation_list != null:
		for child in sub_animation_list.get_children():
			child.queue_free()
	if sub_animation_scroll != null:
		sub_animation_scroll.visible = false
	if animation_toggle_button != null:
		animation_toggle_button.disabled = true
		animation_toggle_button.text = "Anim"
		animation_toggle_button.tooltip_text = ""
	if play_button != null:
		play_button.disabled = true

func _populate_animation_list(json_path: String) -> void:
	_clear_animation_list()
	var animation_names := ExternalAssetResolver.read_spine_animation_names(json_path)
	if animation_names.is_empty():
		animation_option.add_item("(no animations)")
		if animation_item_list != null:
			animation_item_list.add_item("(no animations)")
		return

	all_animation_names.assign(animation_names)
	_classify_animation_names(animation_names)
	animation_option.disabled = false
	if animation_toggle_button != null:
		animation_toggle_button.disabled = false
	play_button.disabled = false
	for animation_name in main_animation_names:
		animation_option.add_item(animation_name)
		if animation_item_list != null:
			var index := animation_item_list.add_item(animation_name)
			animation_item_list.set_item_metadata(index, animation_name)
	_populate_sub_animation_checks()
	if not _set_option_by_text(animation_option, DEFAULT_ANIMATION):
		animation_option.select(0)
	_sync_animation_item_selection()
	_update_animation_toggle_button()

func _classify_animation_names(animation_names: Array[String]) -> void:
	main_animation_names.clear()
	sub_animation_names.clear()
	if mode == &"stand":
		for animation_name in animation_names:
			if _is_sub_animation_name(animation_name):
				sub_animation_names.append(animation_name)
			else:
				main_animation_names.append(animation_name)
	else:
		main_animation_names.assign(animation_names)
	main_animation_names.sort()
	sub_animation_names.sort()
	var default_index := main_animation_names.find(DEFAULT_ANIMATION)
	if default_index > 0:
		main_animation_names.remove_at(default_index)
		main_animation_names.push_front(DEFAULT_ANIMATION)

func _is_sub_animation_name(animation_name: String) -> bool:
	return (
		animation_name.begins_with("off")
		or animation_name.begins_with("on")
		or animation_name.begins_with("arm_")
		or animation_name.begins_with("eye_")
		or animation_name.begins_with("face_")
		or animation_name.begins_with("lip_")
		or animation_name.begins_with("blank")
		or animation_name.begins_with("yes")
		or animation_name.begins_with("no")
		or animation_name.ends_with("_on")
		or animation_name.ends_with("_off")
		or animation_name.ends_with("_rtn")
		or animation_name.ends_with("_relay")
		or animation_name.contains("return")
		or animation_name.contains("cheek_red")
	)

func _populate_sub_animation_checks() -> void:
	if sub_animation_list == null or sub_animation_scroll == null:
		return
	sub_animation_scroll.visible = mode == &"stand" and not sub_animation_names.is_empty()
	for animation_name in sub_animation_names:
		var checkbox := CheckBox.new()
		checkbox.text = animation_name
		checkbox.tooltip_text = animation_name
		checkbox.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		checkbox.toggled.connect(func (pressed: bool) -> void: _on_sub_animation_toggled(animation_name, pressed))
		sub_animation_list.add_child(checkbox)
		sub_animation_checkboxes[animation_name] = checkbox

func _play_selected_animation() -> void:
	if animation_option.item_count == 0 or animation_option.disabled:
		return
	var animation_name := animation_option.get_item_text(animation_option.selected)
	if animation_name == "(no animations)" or spine_node == null or not is_instance_valid(spine_node):
		return
	var should_loop := main_animation_loop_checkbox == null or main_animation_loop_checkbox.button_pressed
	_play_main_animation_sequence(animation_name, should_loop)
	_update_status()

func _play_main_animation_sequence(animation_name: String, should_loop: bool) -> void:
	var sequence := _build_main_animation_sequence(animation_name, should_loop)
	_apply_main_animation_sequence(sequence)
	var metadata := _read_animation_transition_metadata(animation_name)
	active_main_animation = animation_name
	active_main_relay_animation = String(metadata.get("relay_animation", ""))
	active_main_loop_start_time = float(metadata.get("loop_start_time", -1.0))
	active_main_waiting_for_click = not should_loop and animation_name != DEFAULT_ANIMATION
	active_main_tail_loop_restart_pending = false

func _build_main_animation_sequence(animation_name: String, should_loop: bool) -> Array[Dictionary]:
	var sequence: Array[Dictionary] = []
	sequence.append({
		"name": animation_name,
		"loop": should_loop,
		"track": 0,
		"delay": 0.0,
		"mode": "set",
	})
	return sequence

func _apply_main_animation_sequence(sequence: Array[Dictionary]) -> void:
	if sequence.is_empty():
		return
	_clear_spine_animation_track(0, 0.0)
	for step in sequence:
		var animation_name := String(step.get("name", ""))
		if animation_name == "":
			continue
		var track := int(step.get("track", 0))
		var should_loop := bool(step.get("loop", false))
		var mix_from := String(step.get("mix_from", ""))
		if track == 0 and mix_from == "":
			mix_from = _get_current_spine_animation_name(track)
		if mix_from != "":
			_set_spine_animation_mix(mix_from, animation_name, ANIMATION_MIX)
		if String(step.get("mode", "set")) == "set":
			_set_spine_animation_track(track, animation_name, should_loop)
		else:
			_add_spine_animation_track(track, animation_name, should_loop, float(step.get("delay", 0.0)))

func _update_main_animation_tail_loop() -> void:
	if not active_main_waiting_for_click or active_main_loop_start_time < 0.0:
		return
	var current_entry: Variant = _get_spine_track_entry(0)
	if current_entry == null or not current_entry.has_method("is_complete"):
		return
	if _get_track_entry_animation_name(current_entry) != active_main_animation:
		return
	if not bool(current_entry.call("is_complete")):
		active_main_tail_loop_restart_pending = false
		return
	if active_main_tail_loop_restart_pending:
		return
	active_main_tail_loop_restart_pending = true
	var next_entry: Variant = _set_spine_animation_track(0, active_main_animation, false)
	if next_entry != null and next_entry.has_method("set_track_time"):
		next_entry.call("set_track_time", active_main_loop_start_time)
	if next_entry != null and next_entry.has_method("set_animation_last"):
		next_entry.call("set_animation_last", active_main_loop_start_time)
	active_main_tail_loop_restart_pending = false

func _return_main_animation_to_wait() -> void:
	if not active_main_waiting_for_click:
		return
	var current_name := _get_current_spine_animation_name(0)
	if current_name == "" or current_name == DEFAULT_ANIMATION:
		_reset_main_animation_runtime_state()
		return
	if active_main_relay_animation != "" and all_animation_names.has(active_main_relay_animation):
		_set_spine_animation_mix(current_name, active_main_relay_animation, ANIMATION_MIX)
		_set_spine_animation_mix(active_main_relay_animation, DEFAULT_ANIMATION, ANIMATION_MIX)
		_set_spine_animation_track(0, active_main_relay_animation, false)
		_add_spine_animation_track(0, DEFAULT_ANIMATION, true, 0.0)
	else:
		_set_spine_animation_mix(current_name, DEFAULT_ANIMATION, ANIMATION_MIX)
		_set_spine_animation_track(0, DEFAULT_ANIMATION, true)
	_reset_main_animation_runtime_state()
	_set_option_by_text(animation_option, DEFAULT_ANIMATION)
	_sync_animation_item_selection()
	_update_animation_toggle_button()
	_update_status()

func _reset_main_animation_runtime_state() -> void:
	active_main_animation = ""
	active_main_relay_animation = ""
	active_main_loop_start_time = -1.0
	active_main_waiting_for_click = false
	active_main_tail_loop_restart_pending = false
	spine_click_candidate = false
	spine_click_moved = false

func _set_spine_animation_track(track: int, animation_name: String, loop: bool) -> Variant:
	if spine_node == null or not is_instance_valid(spine_node):
		return null
	if spine_node.has_method("get_animation_state"):
		var state: Variant = spine_node.call("get_animation_state")
		if state != null and state.has_method("set_animation"):
			return state.call("set_animation", animation_name, loop, track)
	elif track == 0 and spine_node.has_method("set_animation"):
		return spine_node.call("set_animation", animation_name, loop)
	elif track == 0 and spine_node.has_method("play_animation"):
		return spine_node.call("play_animation", animation_name, loop)
	return null

func _add_spine_animation_track(track: int, animation_name: String, loop: bool, delay: float) -> Variant:
	if spine_node == null or not is_instance_valid(spine_node):
		return null
	if spine_node.has_method("get_animation_state"):
		var state: Variant = spine_node.call("get_animation_state")
		if state != null and state.has_method("add_animation"):
			return state.call("add_animation", animation_name, delay, loop, track)
		else:
			var error_message := "Current spine-godot API did not expose add_animation; cannot queue wait."
			if not spine_load_errors.has(error_message):
				spine_load_errors.append(error_message)
	return null

func _get_spine_track_entry(track: int) -> Variant:
	if spine_node == null or not is_instance_valid(spine_node):
		return null
	if not spine_node.has_method("get_animation_state"):
		return null
	var state: Variant = spine_node.call("get_animation_state")
	if state != null and state.has_method("get_current"):
		return state.call("get_current", track)
	return null

func _get_current_spine_animation_name(track: int) -> String:
	return _get_track_entry_animation_name(_get_spine_track_entry(track))

func _get_track_entry_animation_name(track_entry: Variant) -> String:
	if track_entry == null or not track_entry.has_method("get_animation"):
		return ""
	var animation: Variant = track_entry.call("get_animation")
	if animation != null and animation.has_method("get_name"):
		return String(animation.call("get_name"))
	return ""

func _clear_spine_animation_track(track: int, mix_duration: float = 0.2) -> void:
	if spine_node == null or not is_instance_valid(spine_node):
		return
	if spine_node.has_method("get_animation_state"):
		var state: Variant = spine_node.call("get_animation_state")
		if state != null and state.has_method("set_empty_animation"):
			state.call("set_empty_animation", track, mix_duration)
		elif state != null and state.has_method("clear_track"):
			state.call("clear_track", track)

func _set_spine_animation_mix(from_animation: String, to_animation: String, duration: float) -> void:
	if from_animation == "" or to_animation == "" or from_animation == to_animation:
		return
	if not all_animation_names.has(from_animation) or not all_animation_names.has(to_animation):
		return
	var state_data: Variant = _get_spine_animation_state_data()
	if state_data != null and state_data.has_method("set_mix"):
		state_data.call("set_mix", from_animation, to_animation, duration)
		return
	if state_data != null and state_data.has_method("setMix"):
		state_data.call("setMix", from_animation, to_animation, duration)
		return
	if spine_node != null and is_instance_valid(spine_node) and spine_node.has_method("get_animation_state"):
		var state: Variant = spine_node.call("get_animation_state")
		if state != null and state.has_method("set_mix"):
			state.call("set_mix", from_animation, to_animation, duration)
			return
		elif state != null and state.has_method("setMix"):
			state.call("setMix", from_animation, to_animation, duration)
			return
	_set_spine_animation_mix_resource(from_animation, to_animation, duration)

func _set_spine_animation_mix_resource(from_animation: String, to_animation: String, duration: float) -> void:
	var skeleton_data_res: Variant = _get_spine_skeleton_data_resource()
	if skeleton_data_res == null:
		return
	var mixes: Array = []
	if skeleton_data_res.has_method("get_animation_mixes"):
		mixes = skeleton_data_res.call("get_animation_mixes")
	else:
		var mixes_variant: Variant = skeleton_data_res.get("animation_mixes")
		if typeof(mixes_variant) == TYPE_ARRAY:
			mixes = mixes_variant
	for mix_variant in mixes:
		if mix_variant == null:
			continue
		var mix_from := ""
		var mix_to := ""
		if mix_variant.has_method("get_from"):
			mix_from = String(mix_variant.call("get_from"))
		else:
			mix_from = String(mix_variant.get("from"))
		if mix_variant.has_method("get_to"):
			mix_to = String(mix_variant.call("get_to"))
		else:
			mix_to = String(mix_variant.get("to"))
		if mix_from == from_animation and mix_to == to_animation:
			if mix_variant.has_method("set_mix"):
				mix_variant.call("set_mix", duration)
			else:
				mix_variant.set("mix", duration)
			return
	if not ClassDB.class_exists("SpineAnimationMix"):
		return
	var mix: Variant = ClassDB.instantiate("SpineAnimationMix")
	if mix == null:
		return
	if mix.has_method("set_from"):
		mix.call("set_from", from_animation)
	else:
		mix.set("from", from_animation)
	if mix.has_method("set_to"):
		mix.call("set_to", to_animation)
	else:
		mix.set("to", to_animation)
	if mix.has_method("set_mix"):
		mix.call("set_mix", duration)
	else:
		mix.set("mix", duration)
	mixes.append(mix)
	if skeleton_data_res.has_method("set_animation_mixes"):
		skeleton_data_res.call("set_animation_mixes", mixes)
	else:
		skeleton_data_res.set("animation_mixes", mixes)

func _get_spine_skeleton_data_resource() -> Variant:
	if spine_node == null or not is_instance_valid(spine_node):
		return null
	if spine_node.has_method("get_skeleton_data_res"):
		return spine_node.call("get_skeleton_data_res")
	return spine_node.get("skeleton_data_res")

func _get_spine_animation_state_data() -> Variant:
	if spine_node == null or not is_instance_valid(spine_node):
		return null
	if spine_node.has_method("get_animation_state_data"):
		return spine_node.call("get_animation_state_data")
	if spine_node.has_method("get_state_data"):
		return spine_node.call("get_state_data")
	if spine_node.has_method("get_animation_state"):
		var state: Variant = spine_node.call("get_animation_state")
		if state != null and state.has_method("get_data"):
			return state.call("get_data")
	return null

func _read_animation_transition_metadata(animation_name: String) -> Dictionary:
	var result := {
		"relay_animation": "",
		"loop_start_time": -1.0,
	}
	var json_path := String(staged_files.get("data.json", ""))
	if json_path == "" or not FileAccess.file_exists(json_path):
		return result
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(json_path))
	if typeof(parsed) != TYPE_DICTIONARY:
		return result
	var data: Dictionary = parsed
	var animations_variant: Variant = data.get("animations", {})
	if typeof(animations_variant) != TYPE_DICTIONARY:
		return result
	var animations: Dictionary = animations_variant
	var animation_variant: Variant = animations.get(animation_name, {})
	if typeof(animation_variant) != TYPE_DICTIONARY:
		return result
	var animation: Dictionary = animation_variant
	var events_variant: Variant = animation.get("events", [])
	if typeof(events_variant) != TYPE_ARRAY:
		return result
	var events: Array = events_variant
	for event_variant in events:
		if typeof(event_variant) != TYPE_DICTIONARY:
			continue
		var event: Dictionary = event_variant
		var event_name := String(event.get("name", ""))
		if event_name == RELAY_EVENT_NAME:
			result["relay_animation"] = String(event.get("string", ""))
		elif event_name == LOOP_EVENT_NAME:
			result["loop_start_time"] = float(event.get("time", -1.0))
	return result

func _on_sub_animation_toggled(animation_name: String, pressed: bool) -> void:
	var track := _sub_animation_track(animation_name)
	if pressed:
		_set_spine_animation_track(track, animation_name, true)
	else:
		_clear_spine_animation_track(track)
	_update_status()

func _sub_animation_track(animation_name: String) -> int:
	if animation_name.begins_with("face_"):
		return 1
	if animation_name.begins_with("yes") or animation_name.begins_with("no") or animation_name.begins_with("mask"):
		return 2
	if animation_name.begins_with("eye_"):
		return 3
	if animation_name.begins_with("lip_"):
		return 5
	return 4

func _sync_animation_item_selection() -> void:
	if animation_item_list == null or animation_option.item_count == 0:
		return
	animation_item_list.deselect_all()
	var selected_animation := animation_option.get_item_text(animation_option.selected)
	for i in range(animation_item_list.item_count):
		if animation_item_list.get_item_text(i) == selected_animation:
			animation_item_list.select(i)
			animation_item_list.ensure_current_is_visible()
			return

func _update_animation_toggle_button() -> void:
	if animation_toggle_button == null:
		return
	if animation_option.item_count == 0 or animation_option.disabled:
		animation_toggle_button.text = "Anim"
		animation_toggle_button.tooltip_text = ""
		return
	animation_toggle_button.text = "Anim"
	animation_toggle_button.tooltip_text = animation_option.get_item_text(animation_option.selected)

func _on_animation_item_selected(index: int) -> void:
	if index < 0 or index >= animation_item_list.item_count:
		return
	_set_option_by_text(animation_option, animation_item_list.get_item_text(index))
	_update_animation_toggle_button()
	_play_selected_animation()

func _on_animation_item_activated(index: int) -> void:
	_on_animation_item_selected(index)
	animation_overlay_visible = false
	_apply_animation_panel_visibility()

func _play_random_main_animation() -> void:
	if main_animation_names.is_empty() or animation_option.disabled:
		return
	var random_index := randi_range(0, main_animation_names.size() - 1)
	var animation_name := main_animation_names[random_index]
	_set_option_by_text(animation_option, animation_name)
	_sync_animation_item_selection()
	_update_animation_toggle_button()
	_play_selected_animation()

func _on_mode_selected(index: int) -> void:
	mode = StringName(mode_option.get_item_text(index))
	_rebuild_category_options()
	_set_option_by_text(category_option, String(category))

func _on_category_selected(index: int) -> void:
	category = StringName(category_option.get_item_text(index))

func _on_animation_selected(_index: int) -> void:
	_sync_animation_item_selection()
	_update_animation_toggle_button()
	_play_selected_animation()

func _go_back() -> void:
	get_window().close_requested.emit()

func _update_status(load_result: Dictionary = {}) -> void:
	if status_label == null:
		return
	var status_parts: Array[String] = []
	status_parts.append("%s/%s/%s" % [String(mode), String(category), full_id])
	if animation_option != null and animation_option.item_count > 0 and not animation_option.disabled:
		status_parts.append("anim %s" % animation_option.get_item_text(animation_option.selected))
		status_parts.append("loop %s" % ("on" if main_animation_loop_checkbox == null or main_animation_loop_checkbox.button_pressed else "off"))
	status_parts.append("%s %dx%d" % [
		String(preview_orientation),
		int(preview_frame.size.x) if preview_frame != null else 0,
		int(preview_frame.size.y) if preview_frame != null else 0,
	])
	status_parts.append("scale %.3f" % _current_spine_scale())
	if applied_skin_name != "":
		status_parts.append("skin %s" % applied_skin_name)
	if current_background_relative_path != "":
		status_parts.append("bg %s" % current_background_relative_path.get_file())
	status_parts.append("bg rot %s" % String(background_rotation_mode))
	if browser_relative_path != "":
		status_parts.append("assets %s (%d)" % [browser_relative_path, browser_entries.size()])
	for error in spine_load_errors:
		status_parts.append("[color=red]%s[/color]" % error)
	status_label.text = "  |  ".join(status_parts)

func _current_spine_scale() -> float:
	return clampf(spine_default_scale * spine_scale_multiplier, MIN_SPINE_SCALE, MAX_SPINE_SCALE)

func _set_status(text: String) -> void:
	status_label.text = text.replace("\n", "  ")

func _set_option_by_text(option: OptionButton, text: String) -> bool:
	for i in range(option.item_count):
		if option.get_item_text(i) == text:
			option.select(i)
			return true
	return false

func _has_spine_runtime() -> bool:
	return (
		ClassDB.class_exists("SpineSprite")
		and ClassDB.class_exists("SpineSkeletonFileResource")
		and ClassDB.class_exists("SpineAtlasResource")
		and ClassDB.class_exists("SpineSkeletonDataResource")
	)
