extends Node

const DEFAULT_ASSET_ROOT := "S:/shinycolors-assets-downloader/assets"
const ASSET_ROOT_ENV := "SC_ASSET_ROOT"
const CONVERTED_SPINE_ROOT := "res://game/assets/converted_spine"
const TEMP_SPINE_ROOT_DIR := "sc_minigame_project_spine"
const SPINE_FILE_NAMES: Array[String] = ["data.json", "data.atlas", "data.png"]
const SPINE_FILE_NAME_SET := {
	"data.json": true,
	"data.atlas": true,
	"data.png": true,
}
const SPINE_RUNTIME_TARGET_VERSION := "4.2.11"
const SPINE_RUNTIME_SKELETON_FILE := "data.%s.spine-json" % SPINE_RUNTIME_TARGET_VERSION
const SPINE_CONVERTER_PATH := "res://tools/vendor/SpineSkeletonDataConverter/SpineSkeletonDataConverter.exe"
const COSTUME_STAND_ICON_PATH := "images/content/idols/costume_stand_icon"
const BACKGROUND_IMAGE_EXTENSIONS: Array[String] = ["png", "jpg", "jpeg", "webp", "bmp", "tga"]
const BACKGROUND_VIDEO_EXTENSIONS: Array[String] = ["mp4", "webm", "ogv", "ogg", "avi", "mov", "mkv"]

var _spine_temp_session_root := ""
## Optional per-instance archive root; the global resolver retains its defaults.
var converted_spine_root := CONVERTED_SPINE_ROOT
var asset_root_override := ""

func _exit_tree() -> void:
	cleanup_spine_temp_files()

func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE:
		cleanup_spine_temp_files()

func cleanup_spine_temp_files() -> void:
	if _spine_temp_session_root == "":
		return
	var temp_root := _spine_temp_session_root
	_spine_temp_session_root = ""
	_remove_directory_recursive(temp_root)

func get_asset_root() -> String:
	if not asset_root_override.is_empty():
		return _normalize_absolute_path(asset_root_override)
	var env_root := OS.get_environment(ASSET_ROOT_ENV).strip_edges()
	if env_root != "":
		return _normalize_absolute_path(env_root)
	return _normalize_absolute_path(DEFAULT_ASSET_ROOT)

func resolve_external_path(relative_path: String) -> String:
	var clean_relative := _normalize_relative_path(relative_path)
	var absolute_path := get_asset_root() if clean_relative == "" else "%s/%s" % [get_asset_root(), clean_relative]
	if not _is_external_path_inside_root(absolute_path):
		push_error("External asset path escapes read-only root: %s" % absolute_path)
		return ""
	return absolute_path

func build_spine_base_path(mode: StringName, category: StringName, full_id: String) -> String:
	var raw_id := full_id.strip_edges()
	var is_awake := raw_id.ends_with("_awake")
	var pure_id := raw_id.substr(0, raw_id.length() - 6) if is_awake else raw_id
	var is_evolution := pure_id.length() == 12
	var category_text := String(category)

	if mode == &"chibi":
		return "spine/idols/%s/%s" % [category_text, pure_id]
	if is_awake:
		return "spine/awake_idols/%s/%s" % [category_text, pure_id]
	if is_evolution:
		return "spine/idol_evolution_skins/%s/%s" % [category_text, pure_id]
	return "spine/idols/%s/%s" % [category_text, pure_id]

func external_spine_triplet(mode: StringName, category: StringName, full_id: String) -> Dictionary:
	var base_path := build_spine_base_path(mode, category, full_id)
	var files: Dictionary = {}
	for file_name in SPINE_FILE_NAMES:
		files[file_name] = resolve_external_path("%s/%s" % [base_path, file_name])
	return {
		"base_path": base_path,
		"files": files,
		"archive": _converted_spine_archive_res_path(base_path),
	}

func spine_triplet_exists(mode: StringName, category: StringName, full_id: String) -> bool:
	var triplet := external_spine_triplet(mode, category, full_id)
	return FileAccess.file_exists(ProjectSettings.globalize_path(String(triplet.get("archive", ""))))

func stage_spine_triplet(mode: StringName, category: StringName, full_id: String) -> Dictionary:
	var external := external_spine_triplet(mode, category, full_id)
	return stage_spine_base_path(String(external.get("base_path", "")), external)

func stage_spine_base_path(base_path: String, external: Dictionary = {}) -> Dictionary:
	var clean_base_path := _normalize_relative_path(base_path)
	var external_data := external
	if external_data.is_empty():
		var files: Dictionary = {}
		for file_name in SPINE_FILE_NAMES:
			files[file_name] = resolve_external_path("%s/%s" % [clean_base_path, file_name])
		external_data = {
			"base_path": clean_base_path,
			"files": files,
			"archive": _converted_spine_archive_res_path(clean_base_path),
		}

	var resolved_base_path := String(external_data.get("base_path", clean_base_path))
	var external_files: Dictionary = external_data.get("files", {})
	var archive_res_path := String(external_data.get("archive", _converted_spine_archive_res_path(resolved_base_path)))
	var staging_base := _spine_temp_path_for_base(resolved_base_path)
	var staged_files: Dictionary = {}
	if not _is_spine_staging_path(staging_base):
		return {
			"ok": false,
			"error": "Refusing non-temp Spine staging path: %s" % staging_base,
			"base_path": resolved_base_path,
			"external_files": external_files,
			"archive": archive_res_path,
			"staged_files": staged_files,
		}
	DirAccess.make_dir_recursive_absolute(staging_base)

	var archive_result := _stage_converted_spine_archive(archive_res_path, resolved_base_path, staging_base)
	if not bool(archive_result.get("ok", false)):
		return {
			"ok": false,
			"error": String(archive_result.get("error", "Failed to stage converted Spine archive")),
			"base_path": resolved_base_path,
			"external_files": external_files,
			"archive": archive_res_path,
			"staged_files": staged_files,
		}
	staged_files = archive_result.get("staged_files", {})

	var runtime_result := _prepare_runtime_spine_json(staging_base, staged_files, false)
	if not bool(runtime_result.get("ok", false)):
		return {
			"ok": false,
			"error": String(runtime_result.get("error", "Failed to prepare runtime Spine JSON")),
			"base_path": resolved_base_path,
			"external_files": external_files,
			"archive": archive_res_path,
			"staged_files": staged_files,
		}
	staged_files["runtime.json"] = String(runtime_result.get("path", ""))
	staged_files["runtime_version"] = String(runtime_result.get("version", ""))
	staged_files["runtime_label"] = String(runtime_result.get("label", "converted"))

	return {
		"ok": true,
		"error": "",
		"base_path": resolved_base_path,
		"external_files": external_files,
		"archive": archive_res_path,
		"staged_files": staged_files,
	}

func read_spine_animation_names(staged_json_path: String) -> Array[String]:
	if not _is_spine_staging_path(staged_json_path):
		push_error("Refusing to read animations outside temp Spine staging: %s" % staged_json_path)
		return []
	if not FileAccess.file_exists(staged_json_path):
		return []

	var json_text := FileAccess.get_file_as_string(staged_json_path)
	var parsed: Variant = JSON.parse_string(json_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return []

	var data: Dictionary = parsed
	var animations_variant: Variant = data.get("animations", {})
	if typeof(animations_variant) != TYPE_DICTIONARY:
		return []

	var names: Array[String] = []
	var animations: Dictionary = animations_variant
	for animation_name in animations.keys():
		names.append(String(animation_name))
	names.sort()
	return names

func read_spine_skin_names(staged_json_path: String) -> Array[String]:
	if not _is_spine_staging_path(staged_json_path):
		push_error("Refusing to read skins outside temp Spine staging: %s" % staged_json_path)
		return []
	if not FileAccess.file_exists(staged_json_path):
		return []

	var json_text := FileAccess.get_file_as_string(staged_json_path)
	var parsed: Variant = JSON.parse_string(json_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return []

	var data: Dictionary = parsed
	var skins_variant: Variant = data.get("skins", {})
	var names: Array[String] = []
	if typeof(skins_variant) == TYPE_DICTIONARY:
		var skins_dictionary: Dictionary = skins_variant
		for skin_name in skins_dictionary.keys():
			names.append(String(skin_name))
	elif typeof(skins_variant) == TYPE_ARRAY:
		var skins_array: Array = skins_variant
		for skin_variant in skins_array:
			if typeof(skin_variant) == TYPE_DICTIONARY:
				var skin: Dictionary = skin_variant
				var skin_name := String(skin.get("name", ""))
				if skin_name != "":
					names.append(skin_name)
	names.sort()
	return names

func read_spine_version(staged_json_path: String) -> String:
	if not _is_spine_staging_path(staged_json_path):
		push_error("Refusing to read Spine version outside temp Spine staging: %s" % staged_json_path)
		return ""
	if not FileAccess.file_exists(staged_json_path):
		return ""

	var json_text := FileAccess.get_file_as_string(staged_json_path)
	var parsed: Variant = JSON.parse_string(json_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return ""

	var data: Dictionary = parsed
	var skeleton_variant: Variant = data.get("skeleton", {})
	if typeof(skeleton_variant) != TYPE_DICTIONARY:
		return ""

	var skeleton: Dictionary = skeleton_variant
	return String(skeleton.get("spine", ""))

func read_spine_bounds(staged_json_path: String) -> Vector2:
	var bounds := read_spine_bounds_rect(staged_json_path)
	return bounds.size

func read_spine_bounds_rect(staged_json_path: String) -> Rect2:
	if not _is_spine_staging_path(staged_json_path):
		push_error("Refusing to read Spine bounds outside temp Spine staging: %s" % staged_json_path)
		return Rect2(Vector2.ZERO, Vector2.ZERO)
	if not FileAccess.file_exists(staged_json_path):
		return Rect2(Vector2.ZERO, Vector2.ZERO)

	var json_text := FileAccess.get_file_as_string(staged_json_path)
	var parsed: Variant = JSON.parse_string(json_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return Rect2(Vector2.ZERO, Vector2.ZERO)

	var data: Dictionary = parsed
	var skeleton_variant: Variant = data.get("skeleton", {})
	if typeof(skeleton_variant) != TYPE_DICTIONARY:
		return Rect2(Vector2.ZERO, Vector2.ZERO)

	var skeleton: Dictionary = skeleton_variant
	return Rect2(
		Vector2(float(skeleton.get("x", 0.0)), float(skeleton.get("y", 0.0))),
		Vector2(float(skeleton.get("width", 0.0)), float(skeleton.get("height", 0.0)))
	)

func read_spine_root_scale(staged_json_path: String) -> Vector2:
	if not _is_spine_staging_path(staged_json_path):
		push_error("Refusing to read Spine root scale outside temp Spine staging: %s" % staged_json_path)
		return Vector2.ONE
	if not FileAccess.file_exists(staged_json_path):
		return Vector2.ONE

	var json_text := FileAccess.get_file_as_string(staged_json_path)
	var parsed: Variant = JSON.parse_string(json_text)
	if typeof(parsed) != TYPE_DICTIONARY:
		return Vector2.ONE

	var data: Dictionary = parsed
	var bones_variant: Variant = data.get("bones", [])
	if typeof(bones_variant) != TYPE_ARRAY:
		return Vector2.ONE

	var fallback_scale := Vector2.ONE
	for bone_variant in bones_variant:
		if typeof(bone_variant) != TYPE_DICTIONARY:
			continue
		var bone: Dictionary = bone_variant
		var bone_scale := Vector2(
			float(bone.get("scaleX", 1.0)),
			float(bone.get("scaleY", 1.0))
		)
		if fallback_scale == Vector2.ONE:
			fallback_scale = bone_scale
		if String(bone.get("name", "")) == "root":
			return bone_scale
	return fallback_scale

func list_external_directory(relative_path: String) -> Dictionary:
	var clean_relative := _normalize_relative_path(relative_path)
	var absolute_path := resolve_external_path(clean_relative)
	if absolute_path == "" or not DirAccess.dir_exists_absolute(absolute_path):
		return {
			"ok": false,
			"error": "External directory not found: %s" % absolute_path,
			"relative_path": clean_relative,
			"absolute_path": absolute_path,
			"entries": [],
		}

	var dir := DirAccess.open(absolute_path)
	if dir == null:
		return {
			"ok": false,
			"error": "Failed to open external directory: %s" % absolute_path,
			"relative_path": clean_relative,
			"absolute_path": absolute_path,
			"entries": [],
		}

	var entries: Array[Dictionary] = []
	var directories := dir.get_directories()
	directories.sort()
	for directory_name in directories:
		if directory_name.begins_with("."):
			continue
		var entry_relative := _join_relative_path(clean_relative, directory_name)
		var directory_media_type := "spine" if _is_external_spine_triplet_directory(entry_relative) else "directory"
		entries.append({
			"name": directory_name,
			"relative_path": entry_relative,
			"absolute_path": resolve_external_path(entry_relative),
			"is_directory": true,
			"media_type": directory_media_type,
		})

	var files := dir.get_files()
	files.sort()
	for file_name in files:
		if file_name.begins_with("."):
			continue
		var entry_relative := _join_relative_path(clean_relative, file_name)
		var file_media_type := "spine" if _is_external_spine_triplet_file(entry_relative) else _get_background_media_type(entry_relative)
		entries.append({
			"name": file_name,
			"relative_path": entry_relative,
			"absolute_path": resolve_external_path(entry_relative),
			"is_directory": false,
			"media_type": file_media_type,
		})

	return {
		"ok": true,
		"error": "",
		"relative_path": clean_relative,
		"absolute_path": absolute_path,
		"entries": entries,
	}

func list_external_image_files(relative_path: String, max_count: int = 0) -> Dictionary:
	var clean_relative := _normalize_relative_path(relative_path)
	var absolute_path := resolve_external_path(clean_relative)
	if absolute_path == "" or not DirAccess.dir_exists_absolute(absolute_path):
		return {
			"ok": false,
			"error": "External image directory not found: %s" % absolute_path,
			"relative_path": clean_relative,
			"absolute_path": absolute_path,
			"entries": [],
			"available_count": 0,
		}

	var dir := DirAccess.open(absolute_path)
	if dir == null:
		return {
			"ok": false,
			"error": "Failed to open external image directory: %s" % absolute_path,
			"relative_path": clean_relative,
			"absolute_path": absolute_path,
			"entries": [],
			"available_count": 0,
		}

	var files := dir.get_files()
	files.sort()
	var entries: Array[Dictionary] = []
	var available_count := 0
	for file_name in files:
		if file_name.begins_with("."):
			continue
		var extension := file_name.get_extension().to_lower()
		if not BACKGROUND_IMAGE_EXTENSIONS.has(extension):
			continue
		available_count += 1
		if max_count > 0 and entries.size() >= max_count:
			continue
		var entry_relative := _join_relative_path(clean_relative, file_name)
		entries.append({
			"name": file_name,
			"relative_path": entry_relative,
			"absolute_path": resolve_external_path(entry_relative),
			"is_directory": false,
			"media_type": "image",
		})

	return {
		"ok": true,
		"error": "",
		"relative_path": clean_relative,
		"absolute_path": absolute_path,
		"entries": entries,
		"available_count": available_count,
	}

func resolve_background_media(relative_path: String) -> Dictionary:
	var clean_relative := _normalize_relative_path(relative_path)
	var absolute_path := resolve_external_path(clean_relative)
	var media_type := _get_background_media_type(clean_relative)
	if absolute_path == "" or not FileAccess.file_exists(absolute_path):
		return {
			"ok": false,
			"error": "Background file not found: %s" % absolute_path,
			"relative_path": clean_relative,
			"absolute_path": absolute_path,
			"media_type": media_type,
		}
	if media_type == "unsupported":
		return {
			"ok": false,
			"error": "Unsupported background media: %s" % clean_relative,
			"relative_path": clean_relative,
			"absolute_path": absolute_path,
			"media_type": media_type,
		}
	return {
		"ok": true,
		"error": "",
		"relative_path": clean_relative,
		"absolute_path": absolute_path,
		"media_type": media_type,
	}

func is_supported_background_media(relative_path: String) -> bool:
	return _get_background_media_type(relative_path) != "unsupported"

func resolve_spine_base_path_from_entry(relative_path: String) -> String:
	var clean_relative := _normalize_relative_path(relative_path)
	if _is_external_spine_triplet_directory(clean_relative):
		return clean_relative
	if _is_external_spine_triplet_file(clean_relative):
		var slash := clean_relative.rfind("/")
		if slash != -1:
			return clean_relative.substr(0, slash)
	return ""

func infer_spine_selection(base_path: String) -> Dictionary:
	var clean_base_path := _normalize_relative_path(base_path)
	var parts := clean_base_path.split("/", false)
	var result := {
		"ok": false,
		"mode": "",
		"category": "",
		"full_id": "",
	}
	if parts.size() < 4 or String(parts[0]) != "spine":
		return result

	var collection := String(parts[1])
	var category_text := String(parts[2])
	var id_text := String(parts[3])
	var inferred_mode := "chibi" if category_text.begins_with("cb") else "stand"

	if collection == "idols" or collection == "idol_evolution_skins":
		result["ok"] = true
		result["mode"] = inferred_mode
		result["category"] = category_text
		result["full_id"] = id_text
	elif collection == "awake_idols":
		result["ok"] = true
		result["mode"] = inferred_mode
		result["category"] = category_text
		result["full_id"] = "%s_awake" % id_text
	return result

func _stage_converted_spine_archive(archive_res_path: String, base_path: String, staging_base: String) -> Dictionary:
	var staged_files: Dictionary = {}
	if archive_res_path == "":
		return {
			"ok": false,
			"error": "Invalid converted Spine archive path for %s" % base_path,
			"staged_files": staged_files,
		}
	if not _is_converted_spine_archive_path(archive_res_path):
		return {
			"ok": false,
			"error": "Refusing non-converted Spine archive path: %s" % archive_res_path,
			"staged_files": staged_files,
		}

	var archive_absolute_path := ProjectSettings.globalize_path(archive_res_path)
	if not FileAccess.file_exists(archive_absolute_path):
		return {
			"ok": false,
			"error": "Missing converted Spine archive: %s" % archive_res_path,
			"staged_files": staged_files,
		}

	var zip_reader := ZIPReader.new()
	var open_error := zip_reader.open(archive_absolute_path)
	if open_error != OK:
		return {
			"ok": false,
			"error": "Failed to open converted Spine archive %s: %s" % [archive_res_path, error_string(open_error)],
			"staged_files": staged_files,
		}

	var zip_files := zip_reader.get_files()
	var archive_stem := _archive_stem_from_base_path(base_path)
	var archive_files_result := _collect_spine_archive_file_names(zip_reader, zip_files, archive_stem)
	if not bool(archive_files_result.get("ok", false)):
		zip_reader.close()
		return {
			"ok": false,
			"error": String(archive_files_result.get("error", "Failed to inspect converted Spine archive")),
			"staged_files": staged_files,
		}
	var archive_file_names: Array[String] = archive_files_result.get("file_names", [])
	for file_name in archive_file_names:
		var zip_entry := _find_spine_archive_entry(zip_files, archive_stem, file_name)
		if zip_entry == "":
			zip_reader.close()
			return {
				"ok": false,
				"error": "Converted Spine archive missing %s: %s" % [file_name, archive_res_path],
				"staged_files": staged_files,
			}
		var target_res_path := "%s/%s" % [staging_base, file_name]
		if not _is_spine_staging_path(target_res_path):
			zip_reader.close()
			return {
				"ok": false,
				"error": "Refusing non-temp Spine staging path: %s" % target_res_path,
				"staged_files": staged_files,
			}
		var write_error := _write_bytes_to_res_path(target_res_path, zip_reader.read_file(zip_entry))
		if write_error != OK:
			zip_reader.close()
			return {
				"ok": false,
				"error": "Failed to extract %s from converted Spine archive: %s" % [file_name, error_string(write_error)],
				"staged_files": staged_files,
			}
		staged_files[file_name] = target_res_path
	zip_reader.close()

	return {
		"ok": true,
		"error": "",
		"staged_files": staged_files,
	}

func _prepare_runtime_spine_json(staging_base: String, staged_files: Dictionary, allow_conversion: bool = true) -> Dictionary:
	var source_res_path := String(staged_files.get("data.json", ""))
	var source_version := read_spine_version(source_res_path)
	if source_version == "":
		return {
			"ok": false,
			"error": "Failed to read Spine export version from %s" % source_res_path,
			"path": "",
			"version": "",
		}

	var target_res_path := "%s/%s" % [staging_base, SPINE_RUNTIME_SKELETON_FILE]
	if not _is_spine_staging_path(target_res_path):
		return {
			"ok": false,
			"error": "Refusing non-temp runtime Spine path: %s" % target_res_path,
			"path": "",
			"version": source_version,
		}

	if source_version.begins_with("4.2"):
		var copy_error := DirAccess.copy_absolute(_globalize_path(source_res_path), _globalize_path(target_res_path))
		if copy_error != OK:
			return {
				"ok": false,
				"error": "Failed to prepare .spine-json runtime copy: %s" % error_string(copy_error),
				"path": "",
				"version": source_version,
			}
		return {
			"ok": true,
			"error": "",
			"path": target_res_path,
			"version": source_version,
			"label": "source",
		}

	if not allow_conversion:
		return {
			"ok": false,
			"error": "Converted Spine archive is version %s, expected 4.2 runtime data." % source_version,
			"path": "",
			"version": source_version,
		}

	var converter_path := ProjectSettings.globalize_path(SPINE_CONVERTER_PATH)
	if not FileAccess.file_exists(converter_path):
		return {
			"ok": false,
			"error": "Spine converter is missing: %s" % converter_path,
			"path": "",
			"version": source_version,
		}

	var temp_json_res_path := "%s/data.%s.json" % [staging_base, SPINE_RUNTIME_TARGET_VERSION]
	var output: Array = []
	var exit_code := OS.execute(converter_path, [
		_globalize_path(source_res_path),
		_globalize_path(temp_json_res_path),
		"-v",
		SPINE_RUNTIME_TARGET_VERSION,
	], output, true, false)
	if exit_code != 0:
		return {
			"ok": false,
			"error": "Spine conversion failed (%s): %s" % [exit_code, "\n".join(output)],
			"path": "",
			"version": source_version,
		}

	var copy_error := DirAccess.copy_absolute(_globalize_path(temp_json_res_path), _globalize_path(target_res_path))
	if copy_error != OK:
		return {
			"ok": false,
			"error": "Failed to copy converted Spine JSON to .spine-json: %s" % error_string(copy_error),
			"path": "",
			"version": source_version,
		}

	return {
		"ok": true,
		"error": "",
		"path": target_res_path,
		"version": SPINE_RUNTIME_TARGET_VERSION,
		"label": "converted",
	}

func _converted_spine_archive_res_path(base_path: String) -> String:
	var clean_base_path := _normalize_relative_path(base_path)
	if clean_base_path == "" or not clean_base_path.begins_with("spine/"):
		return ""
	return "%s/%s.zip" % [converted_spine_root, clean_base_path.substr(6)]

func _spine_temp_path_for_base(base_path: String) -> String:
	var clean_base_path := _normalize_relative_path(base_path)
	if clean_base_path == "":
		return _get_spine_temp_session_root()
	return "%s/%s" % [_get_spine_temp_session_root(), clean_base_path]

func _get_spine_temp_session_root() -> String:
	if _spine_temp_session_root == "":
		var root := "%s/%s" % [_normalize_absolute_path(OS.get_temp_dir()), TEMP_SPINE_ROOT_DIR]
		var session_name := "%s_%s" % [OS.get_process_id(), Time.get_ticks_usec()]
		_spine_temp_session_root = "%s/%s" % [root, session_name]
	return _spine_temp_session_root

func _globalize_path(path: String) -> String:
	var normalized := path.replace("\\", "/")
	if normalized.begins_with("res://") or normalized.begins_with("user://"):
		return ProjectSettings.globalize_path(normalized)
	return _normalize_absolute_path(normalized)

func _archive_stem_from_base_path(base_path: String) -> String:
	var clean_base_path := _normalize_relative_path(base_path)
	var slash := clean_base_path.rfind("/")
	if slash == -1:
		return clean_base_path
	return clean_base_path.substr(slash + 1)

func _collect_spine_archive_file_names(zip_reader: ZIPReader, zip_files: PackedStringArray, archive_stem: String) -> Dictionary:
	var atlas_entry := _find_spine_archive_entry(zip_files, archive_stem, "data.atlas")
	if atlas_entry == "":
		return {
			"ok": false,
			"error": "Converted Spine archive missing data.atlas",
			"file_names": [],
		}
	var page_result := _parse_spine_atlas_page_names(zip_reader.read_file(atlas_entry).get_string_from_utf8())
	if not bool(page_result.get("ok", false)):
		return page_result
	var file_names: Array[String] = SPINE_FILE_NAMES.duplicate()
	var page_names: Array[String] = page_result.get("page_names", [])
	for page_name in page_names:
		if not file_names.has(page_name):
			file_names.append(page_name)
	return {
		"ok": true,
		"error": "",
		"file_names": file_names,
	}

func _parse_spine_atlas_page_names(atlas_text: String) -> Dictionary:
	var page_names: Array[String] = []
	for raw_line in atlas_text.split("\n"):
		var line := String(raw_line).strip_edges()
		if line == "" or line.find(":") != -1 or not line.to_lower().ends_with(".png"):
			continue
		if line.get_file() != line or line.find("\\") != -1 or line.find("..") != -1:
			return {
				"ok": false,
				"error": "Unsafe Spine atlas page path: %s" % line,
				"page_names": [],
			}
		if not page_names.has(line):
			page_names.append(line)
	if page_names.is_empty():
		return {
			"ok": false,
			"error": "Converted Spine atlas does not declare a PNG page",
			"page_names": [],
		}
	return {
		"ok": true,
		"error": "",
		"page_names": page_names,
	}

func _find_spine_archive_entry(zip_files: PackedStringArray, archive_stem: String, file_name: String) -> String:
	var stem_candidate := "%s/%s" % [archive_stem, file_name]
	for entry in zip_files:
		var normalized_entry := String(entry).replace("\\", "/")
		if normalized_entry == stem_candidate:
			return String(entry)
	for entry in zip_files:
		var normalized_entry := String(entry).replace("\\", "/")
		if normalized_entry == file_name:
			return String(entry)
	for entry in zip_files:
		var normalized_entry := String(entry).replace("\\", "/")
		if normalized_entry.ends_with("/%s" % file_name):
			return String(entry)
	return ""

func _write_bytes_to_res_path(target_res_path: String, bytes: PackedByteArray) -> int:
	var target_absolute_path := _globalize_path(target_res_path)
	var file := FileAccess.open(target_absolute_path, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_buffer(bytes)
	file.close()
	return OK

func _remove_directory_recursive(path: String) -> void:
	var normalized_path := _normalize_absolute_path(path)
	if not _is_inside_spine_temp_root(normalized_path):
		push_error("Refusing to clean path outside Spine temp root: %s" % normalized_path)
		return
	var dir := DirAccess.open(normalized_path)
	if dir == null:
		return
	for file_name in dir.get_files():
		DirAccess.remove_absolute("%s/%s" % [normalized_path, file_name])
	for directory_name in dir.get_directories():
		_remove_directory_recursive("%s/%s" % [normalized_path, directory_name])
	DirAccess.remove_absolute(normalized_path)

func _is_inside_spine_temp_root(path: String) -> bool:
	var temp_root := _normalize_absolute_path("%s/%s" % [OS.get_temp_dir(), TEMP_SPINE_ROOT_DIR])
	var normalized_path := _normalize_absolute_path(path)
	return normalized_path == temp_root or normalized_path.begins_with(temp_root + "/")

func _normalize_absolute_path(path: String) -> String:
	var normalized := path.replace("\\", "/").strip_edges()
	while normalized.ends_with("/") and normalized.length() > 3:
		normalized = normalized.substr(0, normalized.length() - 1)
	return normalized

func _normalize_relative_path(path: String) -> String:
	var normalized := path.replace("\\", "/").strip_edges()
	while normalized.begins_with("/"):
		normalized = normalized.substr(1)
	if normalized.find("..") != -1:
		push_error("External asset relative path cannot contain '..': %s" % path)
		return ""
	return normalized

func _is_external_path_inside_root(path: String) -> bool:
	var root := get_asset_root().to_lower()
	var normalized_path := _normalize_absolute_path(path).to_lower()
	return normalized_path == root or normalized_path.begins_with(root + "/")

func _is_spine_staging_path(path: String) -> bool:
	var temp_root := _normalize_absolute_path(_get_spine_temp_session_root())
	var normalized := _normalize_absolute_path(_globalize_path(path))
	return normalized == temp_root or normalized.begins_with(temp_root + "/")

func _is_converted_spine_archive_path(path: String) -> bool:
	var normalized := path.replace("\\", "/")
	return normalized.begins_with(converted_spine_root + "/") and not normalized.contains("..") and normalized.ends_with(".zip")

func _join_relative_path(base_path: String, child_name: String) -> String:
	if base_path == "":
		return child_name
	return "%s/%s" % [base_path, child_name]

func _get_background_media_type(relative_path: String) -> String:
	var extension := relative_path.get_extension().to_lower()
	if BACKGROUND_IMAGE_EXTENSIONS.has(extension):
		return "image"
	if BACKGROUND_VIDEO_EXTENSIONS.has(extension):
		return "video"
	return "unsupported"

func _is_external_spine_triplet_file(relative_path: String) -> bool:
	var clean_relative := _normalize_relative_path(relative_path)
	var file_name := clean_relative.get_file()
	if not SPINE_FILE_NAME_SET.has(file_name):
		return false
	var slash := clean_relative.rfind("/")
	if slash == -1:
		return false
	return _is_external_spine_triplet_directory(clean_relative.substr(0, slash))

func _is_external_spine_triplet_directory(relative_path: String) -> bool:
	var clean_relative := _normalize_relative_path(relative_path)
	if clean_relative == "":
		return false
	var archive_res_path := _converted_spine_archive_res_path(clean_relative)
	return archive_res_path != "" and FileAccess.file_exists(ProjectSettings.globalize_path(archive_res_path))
