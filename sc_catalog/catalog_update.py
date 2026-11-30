"""Read, preview, and atomically apply SC Catalog JSON batches."""

import argparse
from contextlib import closing
from datetime import date
import hashlib
import json
from pathlib import Path
import re
import sqlite3
import sys
from urllib.parse import urlsplit


ROOT = Path(__file__).resolve().parent
DEFAULT_DB = ROOT / "local" / "data" / "catalog.sqlite3"
ID_PATTERN = re.compile(r"[A-Za-z0-9][A-Za-z0-9_.:-]{0,127}\Z")
FES_PAIR_OPPOSITES = {"left": "right", "right": "left", "top": "bottom", "bottom": "top"}
FIELDS = {
    "calendar_update": {"title", "date", "month", "slot", "sources", "tags"},
    "pool": {"title", "start", "end", "tier", "entries", "tags", "sources", "filter_only", "empty_slot",
             "gasha_id", "banner_path", "alternate_banner_paths", "catchphrase", "type_tags", "character_tags"},
    "card": {"title", "character", "type", "released", "enza_id", "tags", "sources",
             "same_theme_card_id", "fes_pair_side"},
    "event": {"title", "start", "end", "reward_card_ids", "tags", "sources", "event_type",
              "calendar_month", "calendar_slot", "banner_path", "is_rerun"},
    "asset": {"title", "event_id", "local_path", "image_url", "tags", "sources"},
}
OPTIONAL = {
    "calendar_update": {"tags"},
    "pool": {"tier", "tags", "filter_only", "empty_slot", "gasha_id", "banner_path", "catchphrase",
             "alternate_banner_paths", "type_tags", "character_tags"},
    "card": {"enza_id", "released", "tags", "same_theme_card_id", "fes_pair_side"},
    "event": {"reward_card_ids", "tags", "event_type", "calendar_month", "calendar_slot", "banner_path", "is_rerun"},
    "asset": {"event_id", "local_path", "image_url", "tags"},
}


def require(condition, message):
    if not condition:
        raise ValueError(message)


def object_fields(value, required, allowed, label):
    require(isinstance(value, dict), f"{label} 必须是对象")
    missing = required - value.keys()
    extra = value.keys() - allowed
    require(not missing, f"{label} 缺少字段 {', '.join(sorted(missing))}")
    require(not extra, f"{label} 有未知字段 {', '.join(sorted(extra))}")


def string(value, label):
    require(isinstance(value, str) and value.strip(), f"{label} 必须是非空文本")
    return value.strip()


def identifier(value, label):
    require(isinstance(value, str) and ID_PATTERN.fullmatch(value), f"{label} 不是有效 ID")
    return value


def iso_date(value, label):
    require(isinstance(value, str) and re.fullmatch(r"[0-9]{4}-[0-9]{2}-[0-9]{2}", value),
            f"{label} 必须使用 YYYY-MM-DD")
    try:
        parsed = date.fromisoformat(value)
    except ValueError as exc:
        raise ValueError(f"{label} 日期无效：{value}") from exc
    require(1900 <= parsed.year <= 9999, f"{label} 年份须为 1900–9999")
    return value


def url(value, label):
    value = string(value, label)
    parsed = urlsplit(value)
    require(parsed.scheme in {"http", "https"} and parsed.hostname and not parsed.username
            and not parsed.password and not any(char.isspace() for char in value),
            f"{label} 必须是 HTTP(S) 链接")
    return value


def strings(value, label, validate=string):
    require(isinstance(value, list), f"{label} 必须是数组")
    return sorted({validate(item, label) for item in value})


def sources(value):
    require(isinstance(value, list) and value, "sources 至少需要一项来源")
    result = []
    for item in value:
        object_fields(item, {"label"}, {"label", "url", "reference"}, "sources 项")
        source = {"label": string(item["label"], "来源名称")}
        if "url" in item:
            source["url"] = url(item["url"], "来源链接")
        if "reference" in item:
            source["reference"] = string(item["reference"], "来源位置")
        require(len(source) > 1, "来源须含 url 或 reference")
        result.append(source)
    return result


def card_type(value):
    require(value in ("P", "S"), "type 必须是 P 或 S")
    return value


def pool_entries(value):
    require(isinstance(value, list) and value, "entries 至少需要一项卡牌")
    entries = []
    for item in value:
        object_fields(item, {"type", "character"}, {"type", "character", "card_id"}, "entries 项")
        entry = {"type": card_type(item["type"]), "character": string(item["character"], "character")}
        if "card_id" in item:
            entry["card_id"] = identifier(item["card_id"], "card_id")
        require(entry not in entries, "entries 包含重复项")
        entries.append(entry)
    return entries


def validate(kind, record):
    object_fields(record, FIELDS[kind] - OPTIONAL[kind], FIELDS[kind], kind)
    record["title"] = string(record["title"], "title")
    record["sources"] = sources(record["sources"])
    record["tags"] = strings(record.get("tags", []), "tags")
    if kind == "calendar_update":
        record["date"] = iso_date(record["date"], "date")
        month = record["month"]
        require(isinstance(month, str) and re.fullmatch(r"[0-9]{4}-[0-9]{2}", month),
                "month 必须使用 YYYY-MM")
        iso_date(month + "-01", "month")
        require(record["slot"] in ("early", "mid", "late"), "slot 必须是 early、mid 或 late")
    if kind in ("pool", "event"):
        for field in ("start", "end"):
            record[field] = iso_date(record[field], field)
        require(record["start"] <= record["end"], "end 早于 start")
    if kind == "pool":
        empty_slot = record.get("empty_slot", False)
        require(isinstance(empty_slot, bool), "empty_slot 必须是布尔值")
        if empty_slot:
            require(record.get("tier") == "main", "空旬的 tier 必须是 main")
            require(record["entries"] == [], "空旬的 entries 必须为空数组")
            require(not record.get("filter_only", False), "空旬不能设为 filter_only")
        else:
            record["entries"] = pool_entries(record["entries"])
        for field in ("gasha_id", "catchphrase"):
            if field in record:
                record[field] = string(record[field], field)
        if "banner_path" in record:
            path = string(record["banner_path"], "banner_path").replace("\\", "/")
            if path != "unknown":
                require(not any(part in ("", ".", "..") for part in path.split("/")) and ":" not in path,
                        "banner_path 必须是相对路径或 unknown")
            record["banner_path"] = path
        if "alternate_banner_paths" in record:
            paths = record["alternate_banner_paths"]
            require(isinstance(paths, list), "alternate_banner_paths 必须是数组")
            normalized = []
            for item in paths:
                path = string(item, "alternate_banner_paths 项").replace("\\", "/")
                require(path != "unknown" and not any(part in ("", ".", "..") for part in path.split("/"))
                        and ":" not in path, "alternate_banner_paths 项必须是相对路径")
                require(path not in normalized, "alternate_banner_paths 含重复路径")
                normalized.append(path)
            record["alternate_banner_paths"] = normalized
        for field in ("type_tags", "character_tags"):
            if field in record:
                record[field] = strings(record[field], field)
        if "tier" in record:
            require(record["tier"] in ("main", "secondary"), "tier 必须是 main 或 secondary")
        if "filter_only" in record:
            require(isinstance(record["filter_only"], bool), "filter_only 必须是布尔值")
    if kind == "card":
        record["type"] = card_type(record["type"])
        record["character"] = string(record["character"], "character")
        if "released" in record:
            record["released"] = iso_date(record["released"], "released")
        if "enza_id" in record:
            record["enza_id"] = identifier(record["enza_id"], "enza_id")
        require(("same_theme_card_id" in record) == ("fes_pair_side" in record),
                "同主题卡需要同时填写 same_theme_card_id 和 fes_pair_side")
        if "same_theme_card_id" in record:
            require(record["type"] == "P", "Fes 拼图仅适用于 P 卡")
            record["same_theme_card_id"] = identifier(record["same_theme_card_id"], "same_theme_card_id")
            require(record["fes_pair_side"] in tuple(FES_PAIR_OPPOSITES),
                    "fes_pair_side 必须是 left、right、top 或 bottom")
    if kind == "event":
        record["reward_card_ids"] = strings(record.get("reward_card_ids", []), "reward_card_ids", identifier)
        if "event_type" in record:
            record["event_type"] = string(record["event_type"], "event_type")
        require(isinstance(record.get("is_rerun", False), bool), "is_rerun 必须是布尔值")
        if "calendar_month" in record or "calendar_slot" in record:
            require("calendar_month" in record and "calendar_slot" in record,
                    "活动旬位必须同时填写 calendar_month 和 calendar_slot")
            month = record["calendar_month"]
            require(isinstance(month, str) and re.fullmatch(r"[0-9]{4}-[0-9]{2}", month),
                    "calendar_month 必须使用 YYYY-MM")
            iso_date(month + "-01", "calendar_month")
            require(record["calendar_slot"] in ("early", "mid", "late"), "calendar_slot 必须是 early、mid 或 late")
        if "banner_path" in record:
            path = string(record["banner_path"], "banner_path").replace("\\", "/")
            require(path == "unknown" or (":" not in path and not any(part in ("", ".", "..") for part in path.split("/"))),
                    "活动 banner_path 必须是相对路径")
            record["banner_path"] = path
    if kind == "asset":
        if "event_id" in record:
            record["event_id"] = identifier(record["event_id"], "event_id")
        if "local_path" in record:
            path = string(record["local_path"], "local_path").replace("\\", "/")
            require(not any(part in ("", ".", "..") for part in path.split("/")) and ":" not in path,
                    "local_path 必须是相对路径")
            record["local_path"] = path
        if "image_url" in record:
            record["image_url"] = url(record["image_url"], "image_url")
        require("local_path" in record or "image_url" in record, "素材须有 local_path 或 image_url")
    return record


def canonical(value):
    return json.dumps(value, sort_keys=True, separators=(",", ":"), allow_nan=False)


def fingerprint(value):
    return hashlib.sha256(canonical(value).encode("ascii")).hexdigest()


def strict_object(pairs):
    result = {}
    for key, value in pairs:
        require(key not in result, f"JSON 含重复字段 {key}")
        result[key] = value
    return result


def reject_constant(value):
    raise ValueError(f"JSON 含无效值 {value}")


def read_batch(stream):
    batch = json.load(stream, object_pairs_hook=strict_object, parse_constant=reject_constant)
    fields = {"version", "batch_id", "updates"}
    object_fields(batch, fields, fields, "批次")
    require(type(batch["version"]) is int and batch["version"] == 1, "version 必须为 1")
    identifier(batch["batch_id"], "batch_id")
    require(isinstance(batch["updates"], list) and batch["updates"], "updates 必须是非空数组")
    return batch


def reference_errors(records):
    update_dates = {}
    update_slots = {}
    ordered_updates = []
    event_cells = {}
    for (kind, record_id), record in records.items():
        if kind != "calendar_update":
            continue
        day = record["date"]
        position = (record["month"], ("early", "mid", "late").index(record["slot"]))
        if day in update_dates:
            yield kind, record_id, f"定例更新日 {day} 与 {update_dates[day]} 重复"
        if position in update_slots:
            yield kind, record_id, f"旬位 {record['month']} {record['slot']} 与 {update_slots[position]} 重复"
        update_dates[day] = record_id
        update_slots[position] = record_id
        ordered_updates.append((day, position, record_id))
    ordered_updates.sort()
    for previous, current in zip(ordered_updates, ordered_updates[1:]):
        if current[1] <= previous[1]:
            yield "calendar_update", current[2], f"定例更新日与旬位顺序不一致：{previous[2]} → {current[2]}"
    for (kind, record_id), record in records.items():
        if kind == "card" and "same_theme_card_id" in record:
            partner_id = record["same_theme_card_id"]
            partner = records.get(("card", partner_id), {})
            opposite = FES_PAIR_OPPOSITES.get(record.get("fes_pair_side"))
            if (partner_id == record_id or partner.get("same_theme_card_id") != record_id
                    or partner.get("type") != "P" or partner.get("character") == record["character"]
                    or opposite is None or partner.get("fes_pair_side") != opposite):
                yield kind, record_id, f"同主题卡 {partner_id} 必须与本卡互相指向、角色不同且拼接位置互补"
        if kind == "pool":
            for entry in record["entries"]:
                if "card_id" not in entry:
                    continue
                card = records.get(("card", entry["card_id"]))
                if card is None or (card["type"], card["character"]) != (entry["type"], entry["character"]):
                    yield kind, record_id, f"卡牌 {entry['card_id']} 不存在，或 P/S 类型、角色与条目不符"
        if kind == "event":
            for card_id in record["reward_card_ids"]:
                if ("card", card_id) not in records:
                    yield kind, record_id, f"奖励卡牌 {card_id} 不存在"
            if record.get("reward_card_ids") and not record.get("is_rerun", False) and record.get("calendar_month"):
                scope = "collaboration" if record.get("event_type") == "collaboration" else "main"
                cell = (scope, record["calendar_month"], record["calendar_slot"])
                if cell in event_cells:
                    yield kind, record_id, f"活动日历每旬最多一个活动：{scope} {cell[1]} {cell[2]} 已有 {event_cells[cell]}"
                event_cells[cell] = record_id
        if kind == "asset" and "event_id" in record and ("event", record["event_id"]) not in records:
            yield kind, record_id, f"关联活动 {record['event_id']} 不存在"


def open_database(path, write):
    if write:
        path.parent.mkdir(parents=True, exist_ok=True)
        connection = sqlite3.connect(path, timeout=3)
    elif path.exists():
        return sqlite3.connect(path.resolve().as_uri() + "?mode=ro", uri=True, timeout=3)
    else:
        connection = sqlite3.connect(":memory:")
    try:
        connection.executescript("""
            CREATE TABLE IF NOT EXISTS records (
                kind TEXT NOT NULL, id TEXT NOT NULL, data TEXT NOT NULL, PRIMARY KEY (kind, id)
            );
            CREATE TABLE IF NOT EXISTS batches (
                id TEXT PRIMARY KEY, digest TEXT NOT NULL
            );
        """)
    except sqlite3.Error:
        connection.close()
        raise
    return connection


def read_records(connection):
    return {(kind, record_id): json.loads(data) for kind, record_id, data in
            connection.execute("SELECT kind, id, data FROM records ORDER BY kind, id")}


def snapshot(records):
    result = {kind: [] for kind in FIELDS}
    for (kind, record_id), record in records.items():
        item = {"id": record_id, **record}
        if kind == "pool" and "tier" not in item:
            has_p = any(entry["type"] == "P" for entry in item["entries"])
            item["tier"] = "main" if has_p else "secondary"
        result[kind].append(item)
    return result


def preview(connection, batch, records):
    batch_id = batch["batch_id"]
    digest = fingerprint(batch)
    previous = connection.execute("SELECT digest FROM batches WHERE id = ?", (batch_id,)).fetchone()
    if previous:
        if previous[0] != digest:
            raise ValueError("该 batch_id 已用于不同内容，请为新批次使用新 ID")
        return {"ok": True, "duplicate": True, "rows": [
            {"kind": item["kind"], "id": item["id"], "status": "skip", "message": "该批次已提交"}
            for item in batch["updates"]
        ]}, {}

    fields = {"kind", "id", "data"}
    changes = {}
    rows = []
    seen = set()
    for number, item in enumerate(batch["updates"], 1):
        row = {"id": f"第 {number} 项", "kind": ""}
        rows.append(row)
        try:
            object_fields(item, fields, fields, "更新项")
            kind = item["kind"]
            require(isinstance(kind, str) and kind in FIELDS, "kind 必须是 calendar_update、pool、card、event 或 asset")
            record_id = identifier(item["id"], "id")
            row.update(kind=kind, id=record_id)
            key = (kind, record_id)
            require(key not in seen, "同一批次包含重复的 kind + id")
            seen.add(key)
            patch = item["data"]
            object_fields(patch, set(), FIELDS[kind], "data")
            before = records.get(key)
            merged = {**(before or {}), **patch}
            for field in OPTIONAL[kind]:
                if field in merged and merged[field] is None:
                    del merged[field]
            after = validate(kind, merged)
            row.update(title=after["title"], before=before, after=after)
            if before == after:
                row["status"] = "skip"
                continue
            row["status"] = "add" if before is None else "update"
            changes[key] = after
        except (ValueError, TypeError) as exc:
            row.update(status="conflict", message=str(exc))

    rows_by_key = {(row["kind"], row["id"]): row for row in rows if row["status"] != "conflict"}
    for kind, record_id, message in reference_errors(records | changes):
        row = rows_by_key.get((kind, record_id))
        if row is None:
            row = {"kind": kind, "id": record_id}
            rows.append(row)
            rows_by_key[kind, record_id] = row
        row.update(status="conflict", message="；".join(filter(None, [row.get("message"), message])))

    result = {"ok": not any(row["status"] == "conflict" for row in rows), "rows": rows}
    if result["ok"]:
        revision = connection.execute("SELECT count(*) FROM batches").fetchone()[0]
        result["token"] = fingerprint([digest, revision, rows])
    return result, changes


def run(path, action, batch=None, token=None):
    with closing(open_database(path, action == "apply")) as connection, connection:
        connection.execute("BEGIN IMMEDIATE" if action == "apply" else "BEGIN")
        records = read_records(connection)
        if action == "list":
            return {"ok": True, "records": snapshot(records)}
        result, changes = preview(connection, batch, records)
        if action != "apply" or not result["ok"]:
            return result
        if not result.get("duplicate"):
            require(token == result["token"], "预检已过期，请重新预检后提交")
            connection.executemany("""
                INSERT INTO records (kind, id, data) VALUES (?, ?, ?)
                ON CONFLICT(kind, id) DO UPDATE SET data = excluded.data
            """, ((kind, record_id, canonical(data)) for (kind, record_id), data in changes.items()))
            connection.execute("INSERT INTO batches (id, digest) VALUES (?, ?)",
                               (batch["batch_id"], fingerprint(batch)))
        result.update(applied=True, records=snapshot(records | changes))
        return result


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("action", choices=("list", "preview", "apply"))
    parser.add_argument("--db", type=Path, default=DEFAULT_DB)
    parser.add_argument("--input", type=Path, help="UTF-8 batch file. Defaults to stdin.")
    parser.add_argument("--token", help="Token returned by preview")
    args = parser.parse_args()
    try:
        batch = None
        if args.action != "list":
            if args.input:
                with args.input.open(encoding="utf-8-sig") as stream:
                    batch = read_batch(stream)
            else:
                batch = read_batch(sys.stdin)
        result = run(args.db, args.action, batch, args.token)
    except (ValueError, OSError, sqlite3.Error) as exc:
        result = {"ok": False, "error": str(exc)}
    print(canonical(result))
    return 0 if result["ok"] else 1


if __name__ == "__main__":
    sys.stdin.reconfigure(encoding="utf-8-sig")
    sys.exit(main())
