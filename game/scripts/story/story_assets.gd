extends Node
signal diagnostic(message: String)
const Resolver := preload("res://game/scripts/assets/external_asset_resolver.gd")
const Materials := preload("res://game/scripts/spine/spine_materials.gd")
const MODIFIED_ROOT := "res://game/assets/story_spine_modified"
var fork_root := "S:/ShinyColorsDB-EventViewer"
var resolver = Resolver.new()
var modified_resolver = Resolver.new()
var textures: Dictionary = {}
var fonts: Dictionary = {}
var missing: Dictionary = {}

func _init() -> void:
	var configured := OS.get_environment("SC_EVENT_VIEWER_ROOT")
	if not configured.is_empty():
		fork_root = configured.replace("\\", "/")
	modified_resolver.converted_spine_root = MODIFIED_ROOT

func _ready() -> void:
	add_child(resolver)
	add_child(modified_resolver)

func external(relative: String) -> String:
	return resolver.resolve_external_path(relative)

func fork(relative: String) -> String:
	return fork_root.path_join(relative)

func story_path(path: String) -> String:
	if path.is_absolute_path():
		return path
	return external("json/" + path.replace("\\", "/").trim_prefix("json/"))

func json_file(path: String, fallback: Variant = null) -> Variant:
	if not FileAccess.file_exists(path):
		return fallback
	var parsed := JSON.new()
	if parsed.parse(FileAccess.get_file_as_string(path)) != OK:
		report("无效 JSON: " + path)
		return fallback
	return parsed.data

func texture(path: String) -> Texture2D:
	if textures.has(path):
		return textures[path]
	if not FileAccess.file_exists(path):
		report("缺图片: " + path)
		return null
	var picture := Image.load_from_file(path)
	if picture == null or picture.is_empty():
		report("图片解码失败: " + path)
		return null
	var result := ImageTexture.create_from_image(picture)
	textures[path] = result
	return result

func font(kind: String = "jp") -> Font:
	if fonts.has(kind):
		return fonts[kind]
	var name_map := {"jp": "HummingStd-E.otf", "zh": "maoken_xiuyayuan.ttf", "title": "MonuTitl-0.95CnBd.ttf"}
	var file := fork("assets/" + str(name_map.get(kind, name_map.jp)))
	var result: Font = ThemeDB.fallback_font
	if FileAccess.file_exists(file):
		var dynamic := FontFile.new()
		if dynamic.load_dynamic_font(file) == OK:
			result = dynamic
	fonts[kind] = result
	return result

func create_spine(base: String) -> Dictionary:
	var chosen = resolver
	var modified_archive := MODIFIED_ROOT.path_join(base.trim_prefix("spine/") + ".zip")
	if FileAccess.file_exists(modified_archive):
		chosen = modified_resolver
	elif FileAccess.file_exists(fork("assets/spine_modified/" + base.trim_prefix("spine/") + "/data.json")):
		report("修改版缺转换，回退正式 ZIP: " + base)
	var staged: Dictionary = chosen.stage_spine_base_path(base)
	if not staged.get("ok", false):
		report(str(staged.get("error", base)))
		return {}
	var files: Dictionary = staged.staged_files
	var skeleton: Object = ClassDB.instantiate("SpineSkeletonFileResource")
	var atlas: Object = ClassDB.instantiate("SpineAtlasResource")
	var data: Object = ClassDB.instantiate("SpineSkeletonDataResource")
	if skeleton == null or atlas == null or data == null:
		report("Spine runtime 不可用")
		return {}
	if skeleton.call("load_from_file", files["runtime.json"]) != OK or atlas.call("load_from_atlas_file", files["data.atlas"]) != OK:
		report("Spine 解析失败: " + base)
		return {}
	data.set("skeleton_file_res", skeleton)
	data.set("atlas_res", atlas)
	data.set("default_mix", 0.3)
	data.call("update_skeleton_data")
	if not data.call("is_skeleton_data_loaded"):
		report("Spine 未加载: " + base)
		return {}
	var sprite: Node2D = ClassDB.instantiate("SpineSprite")
	sprite.set("skeleton_data_res", data)
	Materials.apply_straight_alpha_materials(sprite)
	return {"sprite": sprite, "data": data, "json": json_file(files["runtime.json"], {})}

func report(message: String) -> void:
	if missing.has(message):
		return
	missing[message] = true
	diagnostic.emit(message)

func clear_session() -> void:
	textures.clear()
	missing.clear()
	resolver.cleanup_spine_temp_files()
	modified_resolver.cleanup_spine_temp_files()
