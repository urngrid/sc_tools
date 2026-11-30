extends RefCounted

const SLOTS := 6.0 # Two units per ten-day column.
const ROW_HEIGHT := 40
const ROW_GAP_HEIGHT := 8
const CONTENT_HEIGHT := ROW_HEIGHT - ROW_GAP_HEIGHT
const MAIN_HEIGHT := CONTENT_HEIGHT
const MAIN_GAP := 0
const SECONDARY_SLOT_HEIGHT := 8
const SECONDARY_TRACK_INSET := 1
const SECONDARY_BAR_HEIGHT := SECONDARY_SLOT_HEIGHT - 2 * SECONDARY_TRACK_INSET
const SECONDARY_LABEL_HEIGHT := 12
const SECONDARY_LABEL_NUDGE_Y := -3
const SECONDARY_FONT_SIZE := 10
const MAIN_TITLE_HEIGHT := 22
const MONTH_WIDTH := 42

static func month_number(date: String) -> int:
	return date.substr(0, 4).to_int() * 12 + date.substr(5, 2).to_int() - 1

static func month_key(month: int) -> String:
	@warning_ignore("integer_division")
	var year: int = month / 12
	return "%04d-%02d" % [year, month % 12 + 1]

static func update_edge(update: Dictionary) -> float:
	var slot := ["early", "mid", "late"].find(str(update.slot))
	return month_number(update.month) * SLOTS + slot * 2.0

static func boundary(date: String, _is_end: bool, updates: Array = []) -> float:
	# The schedule is independent of pools and survives all catalog filters.
	var previous: Dictionary = {}
	for update: Dictionary in updates:
		if not update.has("date") or update.date > date:
			continue
		if previous.is_empty() or update.date > previous.date:
			previous = update
	if not previous.is_empty():
		return update_edge(previous) + (0.0 if date == previous.date else 1.0)
	# Dates before the first recorded update use civil-calendar slots.
	var month := month_number(date)
	var day := date.substr(8, 2).to_int()
	var slot := mini(2, floori((day - 1) / 10.0))
	return month * SLOTS + slot * 2.0 + (0.0 if day in [1, 11, 21] else 1.0)

static func main_slot_boundary(start_date: String, _end_date: String, updates: Array = []) -> float:
	# A long-running main pool stays in its opening update's single cell.
	return floorf(boundary(start_date, false, updates) / 2.0) * 2.0

static func main_month(start_date: String, end_date: String, updates: Array = []) -> int:
	return floori(main_slot_boundary(start_date, end_date, updates) / SLOTS)

static func main_last_month(start_date: String, end_date: String, updates: Array = []) -> int:
	return main_month(start_date, end_date, updates)

static func main_span(start_date: String, _end_date: String, updates: Array = []) -> Vector2:
	var start := boundary(start_date, false, updates)
	return Vector2(start, floorf(start / 2.0) * 2.0 + 2.0)

static func spans(pools: Array, updates: Array = []) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for pool: Dictionary in pools:
		if pool.get("empty_slot", false):
			continue
		var start: float
		var end: float
		if pool.tier == "main":
			var main_interval := main_span(pool.start, pool.end, updates)
			start = main_interval.x
			end = main_interval.y
		else:
			start = boundary(pool.start, false, updates)
			end = boundary(pool.end, true, updates)
		if start == end:
			start -= 0.45
			end += 0.45
		result.append({"pool": pool, "start": start, "end": end})
	result.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if a.start != b.start:
			return a.start < b.start
		if a.end != b.end:
			return a.end > b.end
		return a.pool.id < b.pool.id
	)
	return result

static func calendar(pools: Array, first: int, last: int, updates: Array = []) -> Dictionary:
	var months: Dictionary = {}
	var secondary_ends: Array[float] = []
	for span: Dictionary in spans(pools, updates):
		var is_secondary: bool = span.pool.tier == "secondary"
		var lane := 0
		if is_secondary:
			while lane < secondary_ends.size() and secondary_ends[lane] > span.start:
				lane += 1
			if lane == secondary_ends.size():
				secondary_ends.append(span.end)
			else:
				secondary_ends[lane] = span.end
		var start_month := floori(span.start / SLOTS)
		var end_month := ceili(span.end / SLOTS) - 1
		for month in range(maxi(first, start_month), mini(last, end_month) + 1):
			if not months.has(month):
				months[month] = {"main": [], "secondary": []}
			var origin := month * SLOTS
			var part := {
				"pool": span.pool, "start": maxf(0.0, span.start - origin), "end": minf(SLOTS, span.end - origin),
				"before": is_secondary and start_month != end_month and month > start_month,
				"after": is_secondary and start_month != end_month and month < end_month, "lane": lane,
			}
			months[month][span.pool.tier].append(part)
	return months

static func month_blocks(row: Dictionary) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	var main: Array = row.get("main", [])
	var secondary: Array = row.get("secondary", [])
	for slot in range(3):
		var start := float(slot * 2)
		var slot_secondary: Array[Dictionary] = []
		for part: Dictionary in secondary:
			if part.start < start + 2 and part.end > start:
				slot_secondary.append(part)
		var parts: Array[Dictionary] = []
		var lane_ends: Array[float] = []
		for part: Dictionary in main:
			if part.start >= start + 2 or part.end <= start:
				continue
			var lane := 0
			while lane < lane_ends.size() and lane_ends[lane] > part.start:
				lane += 1
			if lane == lane_ends.size():
				lane_ends.append(part.end)
			else:
				lane_ends[lane] = part.end
			var local := part.duplicate()
			local.lane = lane
			parts.append(local)
		var cell_groups := _overlap_groups(parts, start, start + 2)
		for group: Array in cell_groups:
			var left := start + 2.0
			var right := start
			for part: Dictionary in group:
				left = minf(left, maxf(start, part.start))
				right = maxf(right, minf(start + 2, part.end))
			var block := _block(group[0], left, right, 0, CONTENT_HEIGHT)
			block.pools.clear()
			for part: Dictionary in group:
				block.pools.append(part.pool)
			_append_joined(result, block)
		if not slot_secondary.is_empty():
			for group: Array in _overlap_groups(slot_secondary, start, start + 2):
				var left := start + 2.0
				var right := start
				for part: Dictionary in group:
					left = minf(left, maxf(start, part.start))
					right = maxf(right, minf(start + 2, part.end))
				if left >= right:
					continue
				var block := _block(group[0], left, right, CONTENT_HEIGHT + SECONDARY_TRACK_INSET, SECONDARY_BAR_HEIGHT)
				block.label_top = CONTENT_HEIGHT - (SECONDARY_LABEL_HEIGHT - SECONDARY_SLOT_HEIGHT) / 2
				block.pools.clear()
				for part: Dictionary in group:
					block.pools.append(part.pool)
					block.before = block.before or (part.before and left == 0.0)
					block.after = block.after or (part.after and right == SLOTS)
				_append_joined(result, block)
	return result

static func _overlap_groups(parts: Array, slot_start: float, slot_end: float) -> Array:
	var pending: Array[Dictionary] = []
	for part: Dictionary in parts:
		if part.start < slot_end and part.end > slot_start:
			pending.append(part)
	var groups: Array = []
	while not pending.is_empty():
		var group: Array[Dictionary] = [pending.pop_front()]
		var changed := true
		while changed:
			changed = false
			var index := 0
			while index < pending.size():
				var candidate: Dictionary = pending[index]
				var overlaps := group.any(func(member: Dictionary) -> bool:
					return member.start < candidate.end and member.end > candidate.start
				)
				if overlaps:
					group.append(candidate)
					pending.remove_at(index)
					changed = true
				else:
					index += 1
		groups.append(group)
	return groups

static func _append_joined(result: Array[Dictionary], block: Dictionary) -> void:
	for prior: Dictionary in result:
		if prior.end == block.start and prior.pools == block.pools and prior.top == block.top and prior.height == block.height:
			prior.end = block.end
			prior.after = block.after
			return
	result.append(block)

static func _block(part: Dictionary, start: float, end: float, top: int, height: int) -> Dictionary:
	return {
		"pools": [part.pool], "start": start, "end": end, "top": top, "height": height,
		"before": part.before and start == 0.0, "after": part.after and end == SLOTS,
	}

static func _group_overlaps(parts: Array, lane: int, left: float, right: float, top: int, height: int) -> Array[Dictionary]:
	var blocks: Array[Dictionary] = []
	for part: Dictionary in parts:
		var start := maxf(left, part.start)
		var end := minf(right, part.end)
		if part.lane < lane or start >= end:
			continue
		if blocks.size() and blocks[-1].end > start:
			var last: Dictionary = blocks[-1]
			last.end = maxf(last.end, end)
			last.pools.append(part.pool)
			last.before = last.before or (part.before and start == 0.0)
			last.after = last.after or (part.after and end == SLOTS)
		else:
			blocks.append(_block(part, start, end, top, height))
	return blocks
