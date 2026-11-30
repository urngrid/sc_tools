"""Prepare a Catalog date audit from game timestamps, without changing the database.

Repeated gasha names are never sufficient to identify a pool: use an existing
game ID, or a unique name plus opening date / featured-card match.
"""

import argparse
from collections import defaultdict
from contextlib import closing
from datetime import datetime, timedelta, timezone
import io
import json
from pathlib import Path
import re
import sqlite3
import unicodedata
import zipfile

import catalog_update as catalog


JST = timezone(timedelta(hours=9))


def game_date(timestamp):
    return datetime.fromtimestamp(int(timestamp), JST).date().isoformat()


def normalized_name(value):
    value = unicodedata.normalize("NFKC", value)
    return re.sub(r"[\W_]+", "", value).casefold()


def summary_groups(text):
    match = re.search(r"// === 新卡池 ===\s*", text)
    if not match:
        return []
    groups, _ = json.JSONDecoder().raw_decode(text[match.end():].lstrip())
    return groups


def collect_resources(source_root):
    """Keep game metadata only; never export account fields from captures."""
    observations = defaultdict(list)

    def collect(rows, reference):
        for row in rows:
            if not isinstance(row, dict) or not row.get("id") or not row.get("openAt"):
                continue
            if not row.get("closeAt") or not row.get("name"):
                continue
            if int(row["closeAt"]) < int(row["openAt"]):
                continue
            rid = str(row["id"])
            observations[rid].append({
                "id": rid, "name": row["name"],
                "openAt": int(row["openAt"]), "closeAt": int(row["closeAt"]),
                "idol_ids": sorted({str(item["idolId"]) for item in row.get("gashaGroupIdols", [])
                                    if item.get("idolId")}),
                "source": reference,
            })

    json_root = source_root / "log/json"
    history = source_root / "log/recent_update/history"
    for path in sorted([*json_root.glob("gashahash*.json"), *history.glob("gashahash*.json")]):
        rows = json.loads(path.read_text(encoding="utf-8-sig"))
        if isinstance(rows, list):
            collect(rows, str(path))
    recent = source_root / "log/recent_update"
    for path in sorted(recent.rglob("*Summary.txt")):
        collect(summary_groups(path.read_text(encoding="utf-8-sig")), str(path))
    for path in sorted(history.glob("*Summary.zip")):
        with zipfile.ZipFile(path) as archive:
            for name in sorted(archive.namelist()):
                if name.endswith("Summary.txt"):
                    collect(summary_groups(archive.read(name).decode("utf-8-sig")), f"{path}!{name}")

    resources, conflicts = {}, []
    for rid, rows in observations.items():
        periods = {(row["openAt"], row["closeAt"]) for row in rows}
        names = {normalized_name(row["name"]) for row in rows}
        if len(periods) > 1 or len(names) > 1:
            conflicts.append({"id": rid, "observations": rows})
            continue
        best = max(rows, key=lambda row: len(row["idol_ids"]))
        resources[rid] = {**best, "sources": sorted({row["source"] for row in rows})}
    return resources, conflicts


def featured_ids(pool, records):
    return {str(records[("card", entry["card_id"])]["enza_id"])
            for entry in pool["entries"]
            if entry.get("card_id") and ("card", entry["card_id"]) in records
            and records[("card", entry["card_id"])].get("enza_id")}


def audit(database, source_root, output, batch_id):
    with closing(catalog.open_database(database, False)) as connection:
        records = catalog.read_records(connection)
    resources, resource_conflicts = collect_resources(source_root)
    cards = {str(row["id"]): row for row in json.loads(
        (source_root / "log/json/idolcardhash.json").read_text(encoding="utf-8-sig"))}
    updates, rows, links = [], [], defaultdict(list)
    blocked_ids = {row["id"] for row in resource_conflicts}
    for (kind, record_id), record in records.items():
        result = {"kind": kind, "id": record_id, "title": record["title"]}
        if kind == "card":
            source = cards.get(str(record.get("enza_id")))
            if not source or not source.get("openAt"):
                result["status"] = "no_timestamp"
            else:
                released = game_date(source["openAt"])
                result.update(status="verified", before=record.get("released"), after=released,
                              openAt=source["openAt"])
                if record.get("released") != released:
                    patch = {"released": released, "sources": record["sources"] + [{
                        "label": "游戏 openAt 校对",
                        "reference": f"idolcardhash.json id {record['enza_id']}; openAt={source['openAt']}; JST {released}",
                    }]}
                    updates.append({"kind": kind, "id": record_id, "data": patch})
                    result["status"] = "correct"
        elif kind == "pool":
            if record.get("empty_slot"):
                result["status"] = "manual_empty_slot"
                rows.append(result)
                continue
            rid = record.get("gasha_id")
            if rid and rid != "unknown":
                links[rid].append(record_id)
            source = resources.get(rid)
            featured = featured_ids(record, records)
            if rid in blocked_ids:
                result.update(status="source_conflict", gasha_id=rid)
                rows.append(result)
                continue
            if source is None:
                candidates = []
                for item in resources.values():
                    if normalized_name(item["name"]) != normalized_name(record["title"]):
                        continue
                    source_cards = set(item["idol_ids"])
                    card_match = bool(featured and source_cards and featured == source_cards)
                    if game_date(item["openAt"]) == record["start"] or card_match:
                        if featured and source_cards and not featured.issubset(source_cards):
                            continue
                        candidates.append(item)
                # Known IDs without dates are not replaced based on another ID's metadata.
                if (not rid or rid == "unknown") and len(candidates) == 1:
                    source = candidates[0]
                else:
                    result.update(status="no_timestamp", gasha_id=rid,
                                  candidates=[item["id"] for item in candidates])
            if source is not None:
                source_cards = set(source["idol_ids"])
                if normalized_name(source["name"]) != normalized_name(record["title"]):
                    result.update(status="identity_conflict", gasha_id=rid, resource=source)
                elif featured and source_cards and not featured.issubset(source_cards):
                    result.update(status="featured_card_conflict", gasha_id=rid,
                                  catalog_idol_ids=sorted(featured), resource=source)
                else:
                    patch = {"gasha_id": source["id"], "start": game_date(source["openAt"]),
                             "end": game_date(source["closeAt"])}
                    result.update(status="verified", before={key: record.get(key) for key in patch},
                                  after=patch, resource=source)
                    if any(record.get(key) != value for key, value in patch.items()):
                        patch["sources"] = record["sources"] + [{
                            "label": "游戏卡池时间戳校对",
                            "reference": f"{source['source']}; id={source['id']}; "
                                         f"openAt={source['openAt']}; closeAt={source['closeAt']}; JST",
                        }]
                        updates.append({"kind": kind, "id": record_id, "data": patch})
                        result["status"] = "correct"
        else:
            continue
        rows.append(result)
    duplicates = {key: value for key, value in links.items() if len(value) > 1}
    # Also check the proposed final state, including newly resolved IDs.
    proposed_links = defaultdict(list)
    patches = {(item["kind"], item["id"]): item["data"] for item in updates}
    for key, record in records.items():
        if key[0] != "pool":
            continue
        rid = patches.get(key, {}).get("gasha_id", record.get("gasha_id"))
        if rid and rid != "unknown":
            proposed_links[rid].append(key[1])
    proposed_duplicates = {key: value for key, value in proposed_links.items() if len(value) > 1}
    batch = (catalog.read_batch(io.StringIO(json.dumps({"version": 1, "batch_id": batch_id, "updates": updates})))
             if updates else None)
    report = {"timezone": "Asia/Tokyo (game calendar)", "resource_count": len(resources),
              "source_conflicts": resource_conflicts, "existing_duplicate_gasha_ids": duplicates,
              "proposed_duplicate_gasha_ids": proposed_duplicates, "rows": rows}
    output.mkdir(parents=True, exist_ok=True)
    for filename, value in [("timestamp-audit.json", report), ("timestamp-corrections-batch.json", batch),
                            ("gasha-timestamp-evidence.json", resources)]:
        (output / filename).write_text(json.dumps(value, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    counts = defaultdict(lambda: defaultdict(int))
    for row in rows:
        counts[row["kind"]][row["status"]] += 1
    print(json.dumps({"counts": counts, "updates": len(updates), "resources": len(resources),
                      "source_conflicts": len(resource_conflicts), "proposed_duplicates": proposed_duplicates},
                     ensure_ascii=False))
    return report, batch


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--db", type=Path, default=catalog.DEFAULT_DB)
    parser.add_argument("--source-root", type=Path, default=Path("S:/shinycolors-assets-downloader"))
    parser.add_argument("--output", type=Path, default=Path(__file__).parent / "local/source/20261118-gasha-audit")
    parser.add_argument("--batch-id", default="catalog-openat-audit-20261118-v1")
    args = parser.parse_args()
    audit(args.db, args.source_root, args.output, args.batch_id)
