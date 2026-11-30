extends RefCounted
## Add a scene here to enable a reserved tool without changing the launcher.
const TOOLS: Array[Dictionary] = [
	{"id": &"spine", "title": "Spine Viewer", "subtitle": "骨骼动画预览", "description": "查看角色、动画与背景素材", "scene": "res://game/scenes/spine_viewer.tscn", "size": Vector2i(1320, 820)},
	{"id": &"story", "title": "Story Viewer", "subtitle": "剧情查看器", "description": "浏览剧情目录，阅读与播放演出", "scene": "res://game/scenes/story_viewer.tscn", "size": Vector2i(1280, 900)},
	{"id": &"catalog", "title": "Catalog", "subtitle": "卡池与资料管理", "description": "浏览 P／S 卡池日历，批量更新资料", "scene": "res://game/scenes/catalog_viewer.tscn", "size": Vector2i(1000, 750), "min_size": Vector2i(760, 540)},
	{"id": &"reserved_2", "title": "新工具 02", "subtitle": "预留模块", "description": "为下一项工具留一个位置", "scene": ""},
	{"id": &"reserved_3", "title": "新工具 03", "subtitle": "预留模块", "description": "为下一项工具留一个位置", "scene": ""},
	{"id": &"reserved_4", "title": "新工具 04", "subtitle": "预留模块", "description": "为下一项工具留一个位置", "scene": ""},
]
