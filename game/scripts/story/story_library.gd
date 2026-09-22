extends RefCounted
const Store := preload("res://game/scripts/story/story_catalog_store.gd")
const Presentation := preload("res://game/scripts/story/story_presentation.gd")
var store = Store.new()
var entries: Array[Dictionary] = []
var by_path: Dictionary = {}
var playlists: Array = []
var favorites: Array = []

func load_library(assets: Node) -> void:
	if not store.load_file():
		assets.report(store.error)
		return
	store.import_commulist(assets)
	if not store.error.is_empty():
		assets.report(store.error)
	rebuild()

func rebuild() -> void:
	entries.clear()
	by_path.clear()
	for row in store.data.get("stories",[]):
		var source: Dictionary = row.eventSourceData
		var group := Presentation.group_for(row.path, source, str(row.get("group", "")))
		var owner := Presentation.owner(row.path, source, group)
		var entry := {"path":str(row.path),"id":str(row.eventId),"title":str(source.get("eventTitle","未命名剧情")),"group":group,"character":"、".join(row.tags.character) if not row.tags.character.is_empty() else str(source.get("name",source.get("cardName",""))),"image":Presentation.artwork(row.path, source),"source":source,"owner_key":owner.key,"owner_title":owner.title}
		entry.character = Presentation.character_for(entry)
		entries.append(entry)
		entry.title = Presentation.title_for(row.path, source)
		by_path[row.path] = entry
	playlists = store.data.get("playlists",[])
	favorites = store.data.get("favorites",[])

func search(query: String, group: String = "") -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var needle := query.to_lower().strip_edges()
	for entry in entries:
		if not group.is_empty() and group != entry.group and not (group == "card" and entry.group in ["produce", "support"]):
			continue
		if needle.is_empty() or (entry.title + " " + entry.id + " " + entry.character + " " + entry.owner_title + " " + entry.path).to_lower().contains(needle):
			result.append(entry)
	return result

func adjacent(path: String, direction: int) -> String:
	for playlist in playlists:
		if not playlist is Array:
			continue
		var index: int = playlist.find(path)
		if index >= 0:
			var next := index + direction
			return str(playlist[next]) if next >= 0 and next < playlist.size() else ""
	return ""
