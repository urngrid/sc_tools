extends Node2D
## position/scale on this node are canonical script-space transforms. The child
## renderer alone receives the portrait mapping, never feeding it back.
const HEAD := {"mano": 0.92, "hiori": 0.91, "meguru": 0.91, "kogane": 0.91, "mamimi": 0.92, "sakuya": 0.90, "yuika": 0.89, "kiriko": 0.90, "kaho": 0.89, "chiyoko": 0.90, "juri": 0.90, "rinze": 0.93, "natsuha": 0.89, "amana": 0.89, "tenka": 0.89, "chiyuki": 0.90, "asahi": 0.89, "fuyuko": 0.92, "mei": 0.93, "toru": 0.93, "madoka": 0.94, "koito": 0.93, "hinana": 0.91, "nichika": 0.92, "mikoto": 0.91, "luca": 0.92, "hana": 0.93, "haruki": 0.91, "hazuki": 0.89, "ruby": 0.93, "kana": 0.91, "mem": 0.92, "akane": 0.90}
const POSITIONS := [[1,568,568,1.6,180],[1,310,310,1.5,120],[1,796,826,1.5,120],[1,200,200,1.5,120],[1,936,936,1.5,120],[2,310,310,1.5,200],[2,796,826,1.5,200],[2,568,568,1.5,200],[2,200,200,1.5,200],[2,936,936,1.5,200],[3,568,568,1.2,40],[3,200,200,1.2,40],[3,936,936,1.2,40],[4,150,150,1.2,-20],[4,420,420,1.2,-20],[4,686,686,1.2,-20],[4,986,986,1.2,-20],[5,100,100,1.0,-80],[5,302,334,1.0,-80],[5,568,568,1.0,-80],[5,836,802,1.0,-80],[5,1036,1036,1.0,-80]]
var character := ""
var base_path := ""
var sprite: Node2D
var skeleton_data: Object
var animations: Dictionary = {}
var skins: Array[String] = []
var logical_visible := true
var portrait := true
var head_enabled := true
var crowd := 1
var covered := false
var anchor_x := 568.0
var _neck: Object
var _neck_x := 1.0
var _neck_y := 1.0
var _lip_name := ""
var _lip_remaining := -1.0
var _paused := false
var _assets: Node

func setup(assets: Node, path: String, label: String) -> bool:
	_assets = assets
	base_path = path
	character = label
	var loaded: Dictionary = assets.create_spine(path)
	if loaded.is_empty():
		return false
	sprite = loaded.sprite
	skeleton_data = loaded.data
	animations = loaded.json.get("animations", {})
	add_child(sprite)
	var skeleton: Object = sprite.call("get_skeleton")
	for skin in skeleton_data.call("get_skins"):
		skins.append(str(skin.call("get_name")))
	if skins.has("normal"):
		skeleton.call("set_skin_by_name", "normal")
	_neck = skeleton_data.call("find_bone", "neck")
	if _neck != null:
		_neck_x = float(_neck.call("get_scale_x"))
		_neck_y = float(_neck.call("get_scale_y"))
	sprite.connect("animation_completed", _completed)
	position = Vector2(568, 640)
	set_portrait(portrait)
	return true

func apply_track(track: Dictionary) -> void:
	if track.has("charPosition"):
		var p: Dictionary = track.charPosition
		position = Vector2(float(p.get("x", position.x)), float(p.get("y", position.y)))
		anchor_x = position.x
		z_index = int(p.get("order", 0))
	if track.has("charScale"):
		scale = Vector2.ONE * float(track.charScale)
	for i in 5:
		var key := "charAnim%d" % (i + 1)
		if track.has(key):
			play_animation(str(track[key]), bool(track.get(key + "Loop", true)), i)
	if track.has("charLipAnim"):
		var lip: Variant = track.charLipAnim
		if lip is String:
			_lip_name = lip
		if (lip is String or (lip is bool and lip)) and not _lip_name.is_empty():
			play_animation(_lip_name, true, 5)
			_lip_remaining = float(track.get("lipAnimDuration", -1))
	map_layout()

func play_animation(animation: String, loop: bool, channel: int) -> void:
	if not animations.has(animation):
		_assets.report("缺动画: %s / %s" % [base_path, animation])
		return
	var state: Object = sprite.call("get_animation_state")
	var before: Object = state.call("get_current", channel)
	var relay := ""
	if before != null:
		var previous := str(before.call("get_animation").call("get_name"))
		for event in animations.get(previous, {}).get("events", []):
			if str(event.get("name", "")) == "relay":
				relay = str(event.get("string", ""))
	for event in animations[animation].get("events", []):
		if str(event.get("name", "")) == "lip":
			_lip_name = str(event.get("string", ""))
		if str(event.get("name", "")) == "loop_start":
			loop = false
	if not relay.is_empty() and animations.has(relay) and relay != animation:
		state.call("set_animation", relay, false, channel)
		state.call("add_animation", animation, 0.0, loop, channel)
	else:
		state.call("set_animation", animation, loop, channel)

func _completed(_sprite: Object, state: Object, entry: Object) -> void:
	var animation := str(entry.call("get_animation").call("get_name"))
	var channel := int(entry.call("get_track_index"))
	if state.call("get_current", channel) != entry:
		return
	for event in animations.get(animation, {}).get("events", []):
		if str(event.get("name", "")) == "loop_start":
			var next: Object = state.call("set_animation", animation, false, channel)
			next.call("set_track_time", float(event.get("time", 0)))

func stop_lip() -> void:
	if sprite == null:
		return
	var entry: Object = sprite.call("get_animation_state").call("get_current", 5)
	if entry != null:
		entry.call("set_track_time", 0.0)
		entry.call("set_time_scale", 0.0)
	_lip_remaining = -1

func set_portrait(value: bool) -> void:
	portrait = value
	if _neck != null:
		var name_key := character.rstrip("0123456789")
		var ratio := float(HEAD.get(name_key, 1.0)) if value and head_enabled else 1.0
		# Every actor owns a separately loaded skeleton resource; never shared.
		_neck.call("set_scale_x", _neck_x * ratio)
		_neck.call("set_scale_y", _neck_y * ratio)
		sprite.call("get_skeleton").call("find_bone", "neck").call("set_to_setup_pose")
	map_layout()

func map_layout() -> void:
	if sprite == null:
		return
	var mapped := position
	var multiplier := 1.0
	if portrait:
		mapped.y += 440
		var row: Array = []
		for candidate in POSITIONS:
			if int(candidate[0]) == crowd:
				if row.is_empty():
					row = candidate
				if is_equal_approx(float(candidate[1]), anchor_x):
					row = candidate
					break
		if not row.is_empty():
			if not covered:
				if is_equal_approx(float(row[1]), anchor_x):
					mapped.x += float(row[2]) - anchor_x
				mapped.y += float(row[4])
				multiplier = float(row[3])
			else:
				multiplier = 1.066 if head_enabled else 1.0
				if is_equal_approx(anchor_x, 796):
					mapped.x += 30
	# Cancel the parent's canonical translation, then apply presentation mapping.
	sprite.position = (mapped - position) / scale
	sprite.scale = Vector2.ONE * multiplier

func bottom() -> float:
	if sprite == null:
		return INF
	var bounds: Rect2 = sprite.call("get_skeleton").call("get_bounds")
	return position.y + sprite.position.y * scale.y + bounds.end.y * scale.y * sprite.scale.y

func set_paused(value: bool) -> void:
	_paused = value
	if sprite != null:
		sprite.call("set_time_scale", 0.0 if value else 1.0)

func _process(delta: float) -> void:
	map_layout()
	if not _paused and _lip_remaining > 0:
		_lip_remaining -= delta
		if _lip_remaining <= 0:
			stop_lip()
