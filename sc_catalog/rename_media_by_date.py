"""Rename Catalog media with ISO dates first and update active references."""

import argparse
from contextlib import closing
import csv
from datetime import date
import hashlib
import io
import json
from pathlib import Path
import re
import shutil
import sqlite3

import catalog_update as catalog


ROOT = Path(__file__).resolve().parent.parent
MEDIA = ROOT / "sc_catalog/local/media"
EXTENSIONS = {".png", ".jpg", ".jpeg", ".webp"}
EVENT_TYPES = {"scenario", "box", "training", "fes", "collab_fes", "fes_tours", "collaboration"}


def reviewed_event(row, records):
    event = records.get(("event", row.get("event_record")))
    if event is None:
        if row.get("event_record") and row.get("event_start"):
            raise ValueError(f"Missing event: {row['event_record']}")
        return None
    expected = {"title": row.get("event_title"), "start": row.get("event_start"), "end": row.get("event_end")}
    if any(event.get(key) != value for key, value in expected.items()):
        raise ValueError(f"Event media metadata disagrees with Catalog: {row.get('source_image')}")
    if event.get("event_type") not in EVENT_TYPES:
        raise ValueError(f"Unrecognized event type: {event.get('event_type')}")
    return event


def pool_banner_name(start, record_id, extension, alternate=None):
    date.fromisoformat(start)
    catalog.identifier(record_id, "pool ID")
    ending = "_banner" + (f"_alt_{alternate:02d}" if alternate is not None else "")
    return f"{start}_{record_id}{ending}{extension.lower()}"


def media_name(source, row, records):
    event = reviewed_event(row, records)
    day = row.get("official_post_date")
    if not day:
        match = re.search(r"\d{4}-\d{2}-\d{2}", source.name)
        day = match[0] if match else None
    if not day and row.get("event_record") and row.get("event_start"):
        # The poster review already resolved its year and event identity. A
        # missing publication date must not discard that confirmed start date.
        day = row["event_start"]
    if not day:
        return source.name if source.name.startswith("undated_") else "undated_" + source.name.replace("_undated", "", 1)
    date.fromisoformat(day)
    if re.match(r"^\d{4}-\d{2}-\d{2}_", source.name):
        name = source.name
    else:
        # Remove the obsolete unknown-date marker as well as any middle date.
        body = source.name.removeprefix("undated_").replace("_undated", "", 1)
        name = day + "_" + body.replace("_" + day, "", 1)
    category = event["event_type"] if event else row.get("category")
    if category in EVENT_TYPES | {"login_bonus"}:
        match = re.fullmatch(r"(\d{4}-\d{2}-\d{2})_event-.+?_(image\d+|\d+_banner)(\.[^.]+)", name)
        if not match:
            raise ValueError(f"Unrecognized event image filename: {name}")
        name = f"{match[1]}_event-{category}_{match[2]}{match[3]}"
    return name


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def read_csv(path):
    with path.open(encoding="utf-8-sig", newline="") as stream:
        reader = csv.DictReader(stream)
        return reader.fieldnames, list(reader)


def csv_text(fields, rows):
    stream = io.StringIO(newline="")
    writer = csv.DictWriter(stream, fieldnames=fields)
    writer.writeheader()
    writer.writerows(rows)
    return stream.getvalue()


def prepare(event_reviews=None):
    with closing(catalog.open_database(catalog.DEFAULT_DB, False)) as connection:
        records = catalog.read_records(connection)
    owners = {}
    for (kind, rid), record in records.items():
        if kind != "pool":
            continue
        for field in ("banner_path", "alternate_banner_paths"):
            values = record.get(field, [])
            for value in values if isinstance(values, list) else [values]:
                if value and value != "unknown":
                    if value in owners:
                        raise ValueError(f"Image has multiple owners: {value}")
                    owners[value] = {"id": rid, "record": record, "field": field}
    manifests = {path: read_csv(path) for path in sorted(MEDIA.rglob("*manifest*.csv"))}
    event_manifest = MEDIA / "events/media_manifest.csv"
    if event_reviews:
        fields, rows = manifests[event_manifest]
        by_image = {row["source_image"]: row for row in rows}
        for review in event_reviews:
            original = by_image[review["source_image"]]
            # Reviews identify original images; paths and publication dates are
            # preserved until the normal rename plan updates all references.
            if any(key in review for key in ("local_path", "official_post_date")):
                raise ValueError("Event reviews cannot replace paths or publication dates")
            original.update(review)
            for key in review:
                if key not in fields:
                    fields.append(key)
    metadata = {}
    for _, rows in manifests.values():
        for row in rows:
            for field in ("banner_path", "alternate_banner_path", "local_path"):
                if row.get(field):
                    metadata.setdefault(row[field], row)
    mapping, files = {}, []
    for source in sorted(MEDIA.rglob("*")):
        if not source.is_file() or source.suffix.lower() not in EXTENSIONS:
            continue
        old = source.relative_to(ROOT).as_posix()
        owner = owners.get(old)
        if owner:
            alternate = None
            if owner["field"] == "alternate_banner_paths":
                match = re.search(r"_alt_(\d+)$", source.stem)
                if not match:
                    raise ValueError(f"Missing alternate number: {old}")
                alternate = int(match[1])
            name = pool_banner_name(owner["record"]["start"], owner["id"], source.suffix, alternate)
        else:
            row = metadata.get(old, {})
            # Inbox files without a manifest or Catalog owner have not been
            # reviewed yet; leave their original filenames intact.
            name = media_name(source, row, records) if row else source.name
        target = source.with_name(name)
        if source.resolve().parent != target.resolve().parent or not target.resolve().is_relative_to(MEDIA.resolve()):
            raise ValueError(f"Path outside media: {target}")
        new = target.relative_to(ROOT).as_posix()
        mapping[old] = new
        files.append({"source": old, "target": new, "sha256": digest(source),
                      "pool_id": owner["id"] if owner else None})
    targets = [row["target"].casefold() for row in files]
    if len(set(targets)) != len(targets):
        raise ValueError("Filename collision")
    for row in files:
        if row["source"] != row["target"] and (ROOT / row["target"]).exists():
            raise ValueError(f"Destination exists: {row['target']}")
    updates = []
    for (kind, rid), record in records.items():
        patch = {}
        for field in ("banner_path", "alternate_banner_paths", "local_path"):
            if field not in record:
                continue
            old = record[field]
            new = [mapping.get(value, value) for value in old] if isinstance(old, list) else mapping.get(old, old)
            if new != old:
                patch[field] = new
        if patch:
            updates.append({"kind": kind, "id": rid, "data": patch})
    # A confirmed review may also join a previously unlinked poster to an
    # existing event which has no banner yet.
    for row in manifests[event_manifest][1]:
        event = reviewed_event(row, records)
        if event and not event.get("banner_path"):
            rid = row["event_record"]
            if any(item["kind"] == "event" and item["id"] == rid for item in updates):
                raise ValueError(f"Multiple new event banners: {rid}")
            sources = event["sources"] + [{"label": "已核对活动宣传图与 Wiki 系統", "reference":
                       f"{row['source_image']} · {row['classification_note']}"}]
            updates.append({"kind": "event", "id": rid, "data":
                            {"banner_path": mapping[row["local_path"]], "sources": sources}})
    rewritten = {}
    promoted = []
    for path, (fields, rows) in manifests.items():
        result = []
        for original in rows:
            row = dict(original)
            old = next((row[key] for key in ("banner_path", "alternate_banner_path", "local_path") if row.get(key)), None)
            owner = owners.get(old)
            if path == event_manifest:
                event = reviewed_event(row, records)
                if event:
                    row["category"] = event["event_type"]
            if owner and path.name == "alternate_media_manifest.csv" and owner["field"] == "banner_path":
                record = owner["record"]
                promoted.append({"pool_id": owner["id"], "pool_title": record["title"],
                                 "start": record["start"], "end": record["end"],
                                 "source_image": row["source_image"], "banner_path": mapping[old]})
                continue
            for field in ("banner_path", "alternate_banner_path", "local_path"):
                if row.get(field) in mapping:
                    row[field] = mapping[row[field]]
            if owner:
                record = owner["record"]
                for field, value in {"pool_id": owner["id"], "pool_title": record["title"],
                                     "start": record["start"], "end": record["end"]}.items():
                    if field in row:
                        row[field] = value
            result.append(row)
        rewritten[path] = (fields, result)
    primary = MEDIA / "gasha/media_manifest.csv"
    rewritten[primary][1].extend(promoted)
    manifest_changes = [{"path": path.relative_to(ROOT).as_posix(), "sha256": digest(path),
                         "text": csv_text(fields, rows)} for path, (fields, rows) in rewritten.items()]
    batch_digest = hashlib.sha256(json.dumps(updates, sort_keys=True, ensure_ascii=False).encode("utf-8")).hexdigest()[:16]
    batch = {"version": 1, "batch_id": f"catalog-date-first-media-{batch_digest}", "updates": updates}
    preview = catalog.run(catalog.DEFAULT_DB, "preview", batch) if updates else None
    if preview and not preview["ok"]:
        raise ValueError(preview)
    return {"files": files, "manifests": manifest_changes, "batch": batch, "preview": preview}


def apply(plan, output):
    for row in plan["files"]:
        if digest(ROOT / row["source"]) != row["sha256"]:
            raise ValueError(f"Source changed: {row['source']}")
    for row in plan["manifests"]:
        path = ROOT / row["path"]
        if digest(path) != row["sha256"]:
            raise ValueError(f"Manifest changed: {path}")
        backup = output / "manifests-before" / path.relative_to(MEDIA)
        backup.parent.mkdir(parents=True, exist_ok=True)
        shutil.copy2(path, backup)
    with sqlite3.connect(catalog.DEFAULT_DB) as source, sqlite3.connect(output / "catalog.before-renaming.sqlite3") as target:
        source.backup(target)
    moved = []
    result = None
    try:
        for row in plan["files"]:
            if row["source"] != row["target"]:
                (ROOT / row["source"]).rename(ROOT / row["target"])
                moved.append(row)
        for row in plan["manifests"]:
            path = ROOT / row["path"]
            temporary = path.with_suffix(".tmp")
            temporary.write_text(row["text"], encoding="utf-8", newline="")
            temporary.replace(path)
        if plan["preview"]:
            result = catalog.run(catalog.DEFAULT_DB, "apply", plan["batch"], plan["preview"]["token"])
            if not result.get("applied") or not result["ok"]:
                raise ValueError(result)
    except Exception:
        for row in reversed(moved):
            source, target = ROOT / row["target"], ROOT / row["source"]
            if source.is_file() and source.resolve().is_relative_to(MEDIA.resolve()) and not target.exists():
                source.rename(target)
        for row in plan["manifests"]:
            path = ROOT / row["path"]
            shutil.copy2(output / "manifests-before" / path.relative_to(MEDIA), path)
        raise
    if result is not None:
        (output / "apply.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    for row in plan["files"]:
        if digest(ROOT / row["target"]) != row["sha256"]:
            raise ValueError(f"Moved image differs: {row['target']}")
    with closing(catalog.open_database(catalog.DEFAULT_DB, False)) as connection:
        records = catalog.read_records(connection)
        assert connection.execute("pragma integrity_check").fetchone()[0] == "ok"
    for record in records.values():
        for field in ("banner_path", "alternate_banner_paths", "local_path"):
            values = record.get(field, [])
            for value in values if isinstance(values, list) else [values]:
                if value and value != "unknown" and value.startswith("sc_catalog/local/media/"):
                    assert (ROOT / value).is_file(), value
    for manifest in plan["manifests"]:
        _, rows = read_csv(ROOT / manifest["path"])
        for row in rows:
            for field in ("banner_path", "alternate_banner_path", "local_path"):
                if row.get(field):
                    assert (ROOT / row[field]).is_file(), row[field]
    return {"renamed": len(moved), "images_verified": len(plan["files"]),
            "database_updates": len(plan["batch"]["updates"]), "manifests_updated": len(plan["manifests"]),
            "integrity": "ok"}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--apply", action="store_true")
    parser.add_argument("--event-reviews", type=Path, help="已核对的活动类别／关联补正 JSON")
    parser.add_argument("--output", type=Path, default=ROOT / "sc_catalog/local/source/20261118-date-first-media")
    args = parser.parse_args()
    args.output.mkdir(parents=True, exist_ok=True)
    reviews = json.loads(args.event_reviews.read_text(encoding="utf-8")) if args.event_reviews else None
    plan = prepare(reviews)
    if (not plan["batch"]["updates"]
            and all(row["source"] == row["target"] for row in plan["files"])
            and all(hashlib.sha256(row["text"].encode("utf-8")).hexdigest() == row["sha256"]
                    for row in plan["manifests"])):
        # Preserve the original migration map and backups on repeat runs.
        print(json.dumps({"renamed": 0, "status": "already_date_first"}))
        raise SystemExit(0)
    (args.output / "plan.json").write_text(json.dumps(plan, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    if args.apply:
        result = apply(plan, args.output)
        (args.output / "verification.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    else:
        result = {"rename_count": sum(row["source"] != row["target"] for row in plan["files"]),
                  "database_updates": len(plan["batch"]["updates"]), "manifests": len(plan["manifests"])}
    print(json.dumps(result, ensure_ascii=False))
