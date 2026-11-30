extends RefCounted

const Layout := preload("res://game/scripts/catalog/catalog_calendar_layout.gd")
const SLOTS := ["early", "mid", "late"]
const CHARACTER_ORDER := ["真乃", "灯織", "めぐる", "恋鐘", "摩美々", "咲耶", "結華", "霧子",
	"果穂", "智代子", "樹里", "凛世", "夏葉", "甘奈", "甜花", "千雪", "あさひ", "冬優子", "愛依",
	"透", "円香", "小糸", "雛菜", "にちか", "美琴", "ルカ", "羽那", "はるき", "ルビー", "かな", "MEMちょ", "あかね"]

static func eligible(event: Dictionary) -> bool:
	if event.get("is_rerun", false) or event.get("reward_card_ids", []).is_empty():
		return false
	var text := str(event.get("title", "")) + str(event.get("event_type", ""))
	for excluded in ["復刻", "再開催", "プロデューサーズカップ", "シャイニーの日", "April Fool", "エイプリル"]:
		if excluded in text:
			return false
	return true

static func names(event: Dictionary, cards: Dictionary) -> Array[String]:
	var result: Array[String] = []
	for id: String in event.get("reward_card_ids", []):
		var character := str(cards.get(id, {}).get("character", ""))
		if not character.is_empty() and character not in result:
			result.append(character)
	result.sort_custom(func(a: String, b: String) -> bool: return CHARACTER_ORDER.find(a) < CHARACTER_ORDER.find(b))
	return result

static func cell(event: Dictionary, updates: Array) -> String:
	if event.has("calendar_month") and event.get("calendar_slot", "") in SLOTS:
		return event.calendar_month + ":" + event.calendar_slot
	var position := Layout.main_slot_boundary(str(event.get("start", "")), str(event.get("end", "")), updates)
	return Layout.month_key(int(floor(position / Layout.SLOTS))) + ":" + SLOTS[posmod(int(position / 2), 3)]

static func project(events: Array, cards: Dictionary, updates: Array, event_type := "") -> Dictionary:
	var cells := {}
	var conflicts: Array[String] = []
	for event: Dictionary in events:
		if not eligible(event) or names(event, cards).is_empty():
			continue
		# Collaboration stories are an independent, explicitly selected calendar.
		if event.get("event_type", "") == "collaboration" and event_type != "collaboration":
			continue
		if not event_type.is_empty() and event.get("event_type", "") != event_type:
			continue
		var key := cell(event, updates)
		if cells.has(key):
			conflicts.append(key)
		else:
			cells[key] = event
	# An invalid external source must not silently choose one of two competing events.
	for key in conflicts:
		cells.erase(key)
	return {"cells": cells, "conflicts": conflicts}
