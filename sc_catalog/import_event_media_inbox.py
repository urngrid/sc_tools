"""Archive visually reviewed event inbox images and update existing event banners."""

import argparse
from collections import Counter
from contextlib import closing
from datetime import date
from html.parser import HTMLParser
import json
from pathlib import Path
import re
import shutil
import sqlite3

import catalog_update as catalog
from import_event_calendar import normalized
import rename_media_by_date as media

ROOT = media.ROOT
ARCHIVE = media.MEDIA / "events"
INBOX = ARCHIVE / "new"
MANIFEST = ARCHIVE / "media_manifest.csv"
DEFAULT_SOURCE = ROOT / "sc_catalog/local/source/20261119-event-new-import"
WIKI_TYPES = {"シナリオ": "scenario", "ボックス": "box", "育成": "training", "フェス": "fes",
              "コラボフェス": "collab_fes", "フェスツアーズ": "fes_tours", "シナリオ (コラボ)": "collaboration"}


class WikiTables(HTMLParser):
    def __init__(self):
        super().__init__()
        self.depth, self.tables, self.rows, self.cells, self.cell = 0, [], [], None, None

    def handle_starttag(self, tag, attrs):
        attrs = dict(attrs)
        if tag == "table":
            self.depth += 1
            if self.depth == 1:
                self.rows = []
        elif self.depth == 1:
            if tag == "tr":
                self.cells = []
            elif tag in ("td", "th"):
                self.cell = {"text": "", "rowspan": int(attrs.get("rowspan", 1)), "colspan": int(attrs.get("colspan", 1))}
            elif tag == "br" and self.cell is not None:
                self.cell["text"] += " "

    def handle_data(self, data):
        if self.depth == 1 and self.cell is not None:
            self.cell["text"] += data

    def handle_endtag(self, tag):
        if tag == "table":
            if self.depth == 1:
                self.tables.append(self.rows)
            self.depth -= 1
        elif self.depth == 1:
            if tag in ("td", "th") and self.cell is not None:
                self.cells.append(self.cell)
                self.cell = None
            elif tag == "tr" and self.cells is not None:
                self.rows.append(self.cells)
                self.cells = None


def wiki_rows(source):
    result = []
    for path in sorted(source.glob("events-*.html")):
        parser = WikiTables()
        parser.feed(path.read_text(encoding="utf-8"))
        for table in parser.tables:
            spans, event_table = {}, False
            for number, cells in enumerate(table, 1):
                expanded = {i: text for i, (_, text) in spans.items()}
                spans = {i: (remaining - 1, text) for i, (remaining, text) in spans.items() if remaining > 1}
                column = 0
                for cell in cells:
                    while column in expanded:
                        column += 1
                    for index in range(column, column + cell["colspan"]):
                        expanded[index] = cell["text"].strip()
                        if cell["rowspan"] > 1:
                            spans[index] = (cell["rowspan"] - 1, cell["text"].strip())
                    column += cell["colspan"]
                values = [expanded[index] for index in sorted(expanded)]
                if values == ["期間", "イベント名", "系統", "備考"]:
                    event_table = True
                    continue
                if not event_table or len(values) != 4:
                    continue
                days = re.findall(r"20\d{2}/\d{1,2}/\d{1,2}", values[0])
                if len(days) < 2:
                    continue
                start, end = (date(*map(int, day.split("/"))).isoformat() for day in days[:2])
                result.append({"start": start, "end": end, "title": values[1], "wiki_type": values[2],
                               "rewards": values[3], "snapshot": path.name, "table_row": number})
    return result


def title_key(title):
    title = re.sub(r"【第\d+回】", "", title)
    for full, short in [("イルミネーションスターズ", "イルミネ"), ("アルストロメリア", "アルスト"),
                        ("放課後クライマックスガールズ", "放クラ"), ("ストレイライト", "ストレイ")]:
        title = title.replace(full, short)
    return normalized(title)


def relative(path):
    return path.relative_to(ROOT).as_posix()


def prepare(source):
    reviews = json.loads((source / "reviewed-images.json").read_text(encoding="utf-8"))
    incoming = {path.name for path in INBOX.iterdir()}
    names = [row["source_image"] for row in reviews]
    if len(set(names)) != len(names) or set(names) != incoming:
        raise ValueError("Inbox inventory differs from the visually reviewed image set")
    with closing(catalog.open_database(catalog.DEFAULT_DB, False)) as connection:
        records = catalog.read_records(connection)
    fields, rows = media.read_csv(MANIFEST)
    by_path = {row["local_path"]: row for row in rows}
    wiki = wiki_rows(source)
    moves, evidence, updates = [], [], []
    known_paths = {value for record in records.values() for field in ("banner_path", "local_path", "alternate_banner_paths")
                   for value in (record.get(field, []) if isinstance(record.get(field, []), list) else [record[field]])}
    known_paths.update(by_path)
    root_hashes = {}
    for path in ARCHIVE.iterdir():
        if path.is_file() and path.suffix.lower() in media.EXTENSIONS:
            root_hashes.setdefault(media.digest(path), []).append(path)
    new_primaries = {}
    for review in reviews:
        original = INBOX / review["source_image"]
        if original.resolve().parent != INBOX.resolve() or not original.is_file():
            raise ValueError(f"Invalid inbox source: {original}")
        match = re.search(r"_(\d{8})-\d{6}_(\d+)_photo(\.[^.]+)$", original.name)
        if not match:
            raise ValueError(f"Unrecognized original filename: {original.name}")
        stamp, post, extension = match.groups()
        post_date = date(int(stamp[:4]), int(stamp[4:6]), int(stamp[6:])).isoformat()
        rid = review["event_record"]
        event = records["event", rid]
        if (event["start"], event["end"], event["event_type"], title_key(event["title"])) != (
                review["poster_start"], review["poster_end"], review["category"], title_key(review["observed_title"])):
            raise ValueError(f"Poster disagrees with Catalog: {original.name}")
        matches = [row for row in wiki if row["start"] == event["start"]
                   and normalized(row["title"]) == normalized(event["title"])
                   and "復刻" not in row["wiki_type"]]
        if len(matches) != 1 or matches[0]["end"] != event["end"] or WIKI_TYPES.get(matches[0]["wiki_type"]) != event["event_type"]:
            raise ValueError(f"No unique confirming Wiki event row: {original.name}")
        wiki_row = matches[0]
        target = ARCHIVE / f"{post_date}_event-{event['event_type']}_{post}_banner{extension.lower()}"
        if target.exists():
            raise ValueError(f"Destination exists: {target}")
        checksum = media.digest(original)
        for duplicate in root_hashes.get(checksum, []):
            if relative(duplicate) in known_paths:
                raise ValueError(f"Image already archived; review duplicate explicitly: {duplicate}")
            # Preserve unindexed duplicate originals in the batch backup.
            moves.append({"source": relative(duplicate), "target": relative(source / "duplicate-originals" / duplicate.name),
                          "sha256": checksum, "role": "duplicate_backup"})
        moves.append({"source": relative(original), "target": relative(target), "sha256": checksum, "role": "archive"})
        old_banner = event.get("banner_path")
        old_row = by_path.get(old_banner, {})
        if not old_banner or old_banner == "unknown":
            selection = "fill_missing"
        elif review.get("poster_stage") == "launch" and (
                review.get("replace_existing_primary") or old_row.get("poster_stage") == "preview"):
            selection = "launch_replaces_preview"
        elif event["event_type"] == "training" and old_row.get("official_post_date", event["start"]) < event["start"]:
            selection = "launch_replaces_preview"
        else:
            selection = "keep_existing_primary"
        log = next((suffix for suffix in ("log01", "log02") if suffix in wiki_row["snapshot"]), None)
        page = "イベント情報" + (f"/開催情報{log}" if log else "")
        url = "https://wikiwiki.jp/shinycolors/" + page
        wiki_reference = (f"{url} · {wiki_row['snapshot']} 表格行{wiki_row['table_row']} · "
                          f"{event['start']}–{event['end']} · 系統={wiki_row['wiki_type']}")
        reviewed_on = review.get("reviewed_on", "2026-11-19")
        date.fromisoformat(reviewed_on)
        note = f"{reviewed_on} new目录逐张核对：{review['visual_note']}；图片原日期与活动起止日分别保存"
        rows.append({"source_image": original.name, "official_post_date": post_date, "category": event["event_type"],
                     "local_path": relative(target), "event_record": rid, "event_title": event["title"],
                     "event_start": event["start"], "event_end": event["end"], "classification_note": note,
                     "wiki_type": wiki_row["wiki_type"], "wiki_source": wiki_reference,
                     "poster_stage": review.get("poster_stage", "launch"),
                     "has_upcoming_marker": "false" if review.get("poster_stage") == "launch" else "",
                     "source_post_url": f"https://x.com/imassc_official/status/{post}"})
        if selection != "keep_existing_primary":
            if rid in new_primaries:
                raise ValueError(f"Multiple new primary banners: {rid}")
            new_primaries[rid] = relative(target)
        provenance = {"label": "已核对官方活动宣传图", "url": f"https://x.com/imassc_official/status/{post}",
                      "reference": f"{original.name} · {wiki_reference} · 图上标题及期间一致；{selection}"}
        patch = {"sources": event["sources"] + [provenance]}
        if rid in new_primaries:
            patch["banner_path"] = new_primaries[rid]
        updates.append({"kind": "event", "id": rid, "data": patch})
        evidence.append({**review, "title": event["title"], "target": relative(target), "sha256": checksum,
                         "official_post_date": post_date, "wiki": wiki_row, "selection": selection,
                         "previous_banner": old_banner, "primary_banner": new_primaries.get(rid, old_banner)})
    if len({row["target"].casefold() for row in moves}) != len(moves):
        raise ValueError("Duplicate move destinations")
    if len({row["id"] for row in updates}) != len(updates):
        raise ValueError("Multiple inbox images for one event require explicit primary selection")
    for field in ("image_role", "source_post_url", "poster_stage", "has_upcoming_marker", "replacement_status", "replacement_path"):
        if field not in fields:
            fields.append(field)
    all_paths = {row["local_path"]: row for row in rows}
    for row in rows:
        event = records.get(("event", row["event_record"]))
        primary = new_primaries.get(row["event_record"], event.get("banner_path") if event else None)
        row["image_role"] = ("primary" if row["local_path"] == primary else "alternate") if event else "campaign"
        if row.get("poster_stage") == "preview" and primary != row["local_path"] and all_paths.get(primary, {}).get("poster_stage") == "launch":
            row["replacement_status"] = "replaced"
            row["replacement_path"] = primary
    batch = {"version": 1, "batch_id": "event-inbox-" + catalog.fingerprint(updates)[:16], "updates": updates}
    preview = catalog.run(catalog.DEFAULT_DB, "preview", batch)
    if not preview["ok"]:
        raise ValueError(preview)
    return {"moves": moves, "evidence": evidence, "manifest_sha256": media.digest(MANIFEST),
            "manifest_text": media.csv_text(fields, rows), "batch": batch, "preview": preview,
            "summary": {"inbox_images": len(reviews), "category_counts": dict(Counter(row["category"] for row in reviews)),
                        "selection_counts": dict(Counter(row["selection"] for row in evidence)),
                        "duplicate_originals_backed_up": sum(row["role"] == "duplicate_backup" for row in moves),
                        "manifest_images_after": len(rows)}}


def apply(plan, output):
    if media.digest(MANIFEST) != plan["manifest_sha256"]:
        raise ValueError("Manifest changed since preparation")
    for row in plan["moves"]:
        original, target = ROOT / row["source"], ROOT / row["target"]
        if media.digest(original) != row["sha256"] or target.exists():
            raise ValueError(f"Move precondition changed: {original}")
        if original.resolve().parent not in {INBOX.resolve(), ARCHIVE.resolve()}:
            raise ValueError(f"Source outside event archive: {original}")
        if target.resolve().parent not in {ARCHIVE.resolve(), (output / "duplicate-originals").resolve()}:
            raise ValueError(f"Destination outside archive or batch backup: {target}")
    shutil.copy2(MANIFEST, output / "media_manifest.before.csv")
    with sqlite3.connect(catalog.DEFAULT_DB) as original, sqlite3.connect(output / "catalog.before-import.sqlite3") as backup:
        original.backup(backup)
    moved = []
    try:
        for row in plan["moves"]:
            target = ROOT / row["target"]
            target.parent.mkdir(parents=True, exist_ok=True)
            (ROOT / row["source"]).rename(target)
            moved.append(row)
        MANIFEST.write_text(plan["manifest_text"], encoding="utf-8", newline="")
        for row in moved:
            if media.digest(ROOT / row["target"]) != row["sha256"]:
                raise ValueError(f"Image content changed: {row['target']}")
        result = catalog.run(catalog.DEFAULT_DB, "apply", plan["batch"], plan["preview"]["token"])
        if not result.get("applied") or not result["ok"]:
            raise ValueError(result)
    except Exception:
        shutil.copy2(output / "media_manifest.before.csv", MANIFEST)
        for row in reversed(moved):
            (ROOT / row["target"]).rename(ROOT / row["source"])
        raise
    (output / "apply.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    with closing(catalog.open_database(catalog.DEFAULT_DB, False)) as connection:
        records = catalog.read_records(connection)
        assert connection.execute("pragma integrity_check").fetchone()[0] == "ok"
    _, rows = media.read_csv(MANIFEST)
    assert len(rows) == plan["summary"]["manifest_images_after"]
    for row in rows:
        assert (ROOT / row["local_path"]).is_file(), row["local_path"]
    for review in plan["evidence"]:
        assert records["event", review["event_record"]]["banner_path"] == review["primary_banner"]
    assert not list(INBOX.iterdir()), "Inbox not empty after import"
    return {**plan["summary"], "new_directory_remaining": 0, "sha256_verified": len(moved), "integrity": "ok"}


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=DEFAULT_SOURCE)
    parser.add_argument("--apply", action="store_true")
    args = parser.parse_args()
    output = args.source.resolve()
    if not list(INBOX.iterdir()) and (output / "verification.json").exists():
        print(json.dumps({"status": "already_imported", "new_directory_remaining": 0}))
        raise SystemExit(0)
    if (output / "catalog.before-import.sqlite3").exists():
        raise ValueError("Existing import backup: use a new source batch directory")
    plan = prepare(output)
    (output / "plan.json").write_text(json.dumps(plan, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    result = apply(plan, output) if args.apply else plan["summary"]
    if args.apply:
        (output / "verification.json").write_text(json.dumps(result, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(result, ensure_ascii=False))
