extends RefCounted
## Read-only grouping and artwork mapping, shared by selector and reading records.
const GROUP_LABELS := {"produce": "Produce 卡剧情", "support": "Support 卡剧情", "idol": "角色剧情", "events": "活动剧情", "skills": "支援技能剧情", "other": "其他剧情"}
const SCENARIOS := {"wing":"W.I.N.G.", "fan_meeting":"ファン感謝祭", "3rd_produce_area":"G.R.A.D.", "4th_produce_area":"Landing Point", "5th_produce_area":"S.T.E.P.", "6th_produce_area":"Say Halo", "common":"共通交流", "awake":"觉醒剧情"}
const UNIT_NAMES := {"001":"illumination STARS", "002":"L'Antica", "003":"放課後クライマックスガールズ", "004":"ALSTROEMERIA", "005":"Straylight", "006":"noctchill", "007":"SHHis", "008":"CoMETIK"}

const CHARACTER_NAMES := {"001":"櫻木真乃", "002":"風野灯織", "003":"八宮めぐる", "004":"月岡恋鐘", "005":"田中摩美々", "006":"白瀬咲耶", "007":"三峰結華", "008":"幽谷霧子", "009":"小宮果穂", "010":"園田智代子", "011":"西城樹里", "012":"杜野凛世", "013":"有栖川夏葉", "014":"大崎甘奈", "015":"大崎甜花", "016":"桑山千雪", "017":"芹沢あさひ", "018":"黛冬優子", "019":"和泉愛依", "020":"浅倉透", "021":"樋口円香", "022":"福丸小糸", "023":"市川雛菜", "024":"七草にちか", "025":"緋田美琴", "026":"斑鳩ルカ", "027":"鈴木羽那", "028":"郁田はるき", "091":"七草はづき", "801":"ルビー", "802":"有馬かな", "803":"MEMちょ", "804":"黒川あかね"}
const FAMILIES := {"produce_communications":"Morning Commu", "produce_communications_promises":"约定提出", "produce_communication_promise_results":"约定结果", "produce_communication_auditions":"试镜后交流", "produce_communication_cheers":"试镜前交流", "produce_communication_judges":"审查员交流", "produce_communication_televisions":"TV 出演后交流", "support_skills":"约定 Follow", "business_unit_communication":"组合营业交流", "mypage_communications":"主页季节交流", "special_communications":"特别交流"}

static func character_id(path: String) -> String:
	var id := path.get_file().get_basename()
	var folder := path.get_slice("/", 0)
	if folder == "support_skills":
		return path.get_slice("/", 1)
	if folder in FAMILIES and folder.begins_with("produce_communication") and id.is_valid_int() and id.length() in [11, 12]:
		return id.substr(1, 3)
	if folder == "produce_events" and id.is_valid_int():
		if id.length() == 9 and id.left(1) in ["1", "2", "3", "6", "7"]:
			return id.substr(1, 3)
		if id.length() == 10 and id.begins_with("2000"):
			return id.substr(4, 3)
		if id.length() == 10 and id.left(1) == "1":
			return id.substr(1, 3)
	if folder == "mypage_communications":
		if id.begins_with("halloween2019_"):
			return id.trim_prefix("halloween2019_").left(3)
		if id.length() == 9 and id.begins_with("490"):
			return "0" + id.right(2)
	return ""

static func family_for(entry: Dictionary) -> String:
	var path := str(entry.path)
	var folder := path.get_slice("/", 0)
	if FAMILIES.has(folder):
		return FAMILIES[folder]
	if folder == "produce_events":
		var id := path.get_file().get_basename()
		if id.length() == 10 and id.begins_with("2000"):
			return "觉醒剧情"
		if id.length() == 10 and id.begins_with("1") and id.substr(4, 5) == "00307":
			return "G.R.A.D."
		return scenario_for(entry)
	return scenario_for(entry) if entry.group == "idol" else path.get_base_dir()

static func scenario_for(entry: Dictionary) -> String:
	var source: Dictionary = entry.get("source", {})
	var kind := str(source.get("eventType", ""))
	if SCENARIOS.has(kind):
		return SCENARIOS[kind]
	var explicit_name: Variant = source.get("eventName")
	if explicit_name != null and not str(explicit_name).strip_edges().is_empty():
		return str(explicit_name)
	# Only these nine-digit story families encode the scenario in positions 6-7.
	# Seasonal IDs and twelve-digit communication IDs follow different layouts.
	var path := str(entry.path)
	var id := path.get_file().get_basename()
	if kind.is_empty() and path.get_base_dir() in ["character_event", "concert_event", "unit_event", "season_event", "produce_events"] and id.length() == 9 and id.is_valid_int() and id.left(1) in ["1", "5", "6", "7"]:
		return {"00":"W.I.N.G.", "01":"W.I.N.G.", "02":"ファン感謝祭", "03":"G.R.A.D.", "04":"Landing Point", "05":"S.T.E.P.", "06":"Say Halo"}.get(id.substr(5, 2), "其他角色剧情")
	if kind == "birthday_event":
		return "生日剧情"
	if kind.begins_with("seasonal_") or kind.begins_with("present_event") or kind.begins_with("joke"):
		return "季节与节日剧情"
	return "其他角色剧情"

static func character_for(entry: Dictionary) -> String:
	var source: Dictionary = entry.get("source", {})
	var card := str(source.get("cardName", ""))
	if card.contains("】"):
		return card.substr(card.rfind("】") + 1).strip_edges()
	var resolved: String = CHARACTER_NAMES.get(character_id(str(entry.get("path", ""))), "")
	if not resolved.is_empty():
		return resolved
	var path := str(entry.get("path", ""))
	var id := path.get_file().get_basename()
	if path.begins_with("produce_events/") and id.length() == 9 and id.begins_with("5") and id.is_valid_int():
		return UNIT_NAMES.get(id.substr(1, 3), "组合 " + id.substr(1, 3))
	if path.begins_with("business_unit_communication/") and id.length() == 8 and id.begins_with("99") and id.is_valid_int():
		var unit_id := "%03d" % int(id.substr(2, 2))
		return UNIT_NAMES.get(unit_id, "组合 " + unit_id)
	if source.get("idolId") != null:
		var named: String = CHARACTER_NAMES.get("%03d" % int(source.idolId), "")
		if not named.is_empty():
			return named
	var name := str(source.get("name", entry.get("character", ""))).strip_edges()
	var compact := name.replace(" ", "").replace("　", "")
	var matches: Array[String] = []
	for full_name in CHARACTER_NAMES.values():
		if not compact.is_empty() and str(full_name).ends_with(compact):
			matches.append(full_name)
	if matches.size() == 1:
		return matches[0]
	return name if not name.is_empty() else str(GROUP_LABELS.get(entry.get("group", "other"), "其他剧情"))

static func episode_marker(entry: Dictionary, index: int) -> String:
	if entry.group == "events":
		var chapter := str(entry.get("source", {}).get("eventIndexName", "")).strip_edges()
		if chapter in ["オープニング", "Opening", "opening"]:
			return "Opening"
		if chapter in ["エンディング", "Ending", "ending"]:
			return "Ending"
		if chapter.begins_with("第") and chapter.ends_with("話"):
			var number := chapter.trim_prefix("第").trim_suffix("話")
			if number.is_valid_int():
				return "%02d." % int(number)
		if not chapter.is_empty():
			return chapter
		if marathon_number(str(entry.path), entry.get("source", {})) > 0:
			var chapter_id := int(str(entry.path).get_file().get_basename().right(2))
			if chapter_id > 8:
				return "EX %02d." % (chapter_id - 8)
			return "Opening" if chapter_id == 1 else ("Ending" if chapter_id == 8 else "%02d." % (chapter_id - 1))
	var suffix := str(entry.path).get_file().get_basename().right(2)
	if entry.group == "produce":
		if suffix == "11":
			return "True End"
		var source: Dictionary = entry.get("source", {})
		if suffix == "12" and str(source.get("enzaId", "")).begins_with("105"):
			return "True End 2"
	return "%02d." % (index + 1)

static func title_for(path: String, source: Dictionary) -> String:
	if source.has("eventTitle") and not str(source.eventTitle).is_empty():
		return str(source.eventTitle)
	if path.begins_with("support_skills/"):
		var skill := path.get_file().get_basename()
		var label: String = {"promise_recover":"约定恢复", "promise_reject_recover":"约定拒绝后恢复"}.get(skill, skill)
		return str(source.get("name", CHARACTER_NAMES.get(path.get_base_dir().get_file(), "角色 " + path.get_base_dir().get_file()))) + " · " + label
	var folder := path.get_slice("/", 0)
	if FAMILIES.has(folder):
		return FAMILIES[folder] + " · " + path.get_file().get_basename()
	return "未命名剧情"

static func group_for(path: String, source: Dictionary, original: String = "") -> String:
	if path.begins_with("support_skills/"):
		return "skills"
	var id := path.get_file().get_basename()
	if original == "card" or source.has("enzaId") or path.begins_with("produce_events/"):
		if id.length() == 9 and id.begins_with("2"):
			return "produce"
		if id.length() == 9 and id.begins_with("3"):
			return "support"
	if original == "events" or source.has("albumId") or path.begins_with("game_event_communications/"):
		return "events"
	return "idol" if original == "idol" or path.begins_with("produce_events/1") else "other"

static func category_for(path: String, source: Dictionary, original: String, fallback: String) -> String:
	var group := group_for(path, source, original)
	return str(GROUP_LABELS[group]) if group in ["produce", "support", "skills"] else fallback

static func marathon_number(path: String, source: Dictionary) -> int:
	var id := path.get_file().get_basename()
	if not str(source.get("eventType", "")).is_empty() and source.eventType != "produce_marathon":
		return 0
	if path.get_base_dir() == "game_event_communications" and id.length() == 9 and id.begins_with("4001") and id.is_valid_int() and int(id.right(2)) in range(1, 100):
		return int(id.substr(4, 3))
	return 0

static func artwork(path: String, source: Dictionary) -> String:
	if source.has("enzaId"):
		var folder := "support_idols" if group_for(path, source) == "support" else "idols"
		return "images/content/%s/icon/%s.png" % [folder, str(source.enzaId).trim_suffix(".0")]
	# albumId is only unique inside an event type; specialEvents may reuse it.
	if source.has("albumId") and source.get("eventType", "") == "produce_marathon":
		return "images/content/produce_marathons/album_banner/%05d.png" % int(source.albumId)
	return str(source.get("eventIcon", ""))

static func owner(path: String, source: Dictionary, group: String) -> Dictionary:
	var marathon := marathon_number(path, source)
	if marathon > 0:
		return {"key":"marathon:%03d" % marathon, "title":str(source.get("eventAlbumName", "活动 %03d" % marathon))}
	if source.has("enzaId"):
		return {"key":group + ":" + str(source.enzaId), "title":str(source.get("cardName", "卡牌 " + str(source.enzaId)))}
	if source.has("albumId"):
		return {"key":"album:" + str(source.get("eventType", "")) + ":" + str(source.albumId), "title":str(source.get("eventAlbumName", "活动 " + str(source.albumId)))}
	if group == "skills":
		return {"key":"support_skills", "title":"支援技能剧情"}
	if group == "idol":
		var character := str(source.get("name", "未标注角色"))
		return {"key":"idol:" + character, "title":character}
	var fallback := "未关联的 " + str(GROUP_LABELS[group]) if group in ["produce", "support"] else path.get_base_dir()
	return {"key":group + ":category:" + path.get_base_dir(), "title":str(source.get("ownerTitle", fallback))}

static func thumbnail(assets: Node, relative: String, bounds: Vector2i = Vector2i(320, 100)) -> Texture2D:
	if relative.is_empty():
		return null
	var path: String = assets.external(relative.trim_prefix("/"))
	if not FileAccess.file_exists(path):
		return null
	var key := "ui_thumb:" + path + ":" + str(bounds)
	if assets.textures.has(key):
		return assets.textures[key]
	var picture := Image.load_from_file(path)
	if picture == null or picture.is_empty():
		return null
	var ratio := minf(float(bounds.x) / picture.get_width(), float(bounds.y) / picture.get_height())
	if ratio < 1:
		picture.resize(maxi(1, int(picture.get_width() * ratio)), maxi(1, int(picture.get_height() * ratio)), Image.INTERPOLATE_LANCZOS)
	var texture := ImageTexture.create_from_image(picture)
	assets.textures[key] = texture
	return texture
