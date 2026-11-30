"""Build the reward-event calendar from Wiki records and the user's month grid.

Read-only preparation: emits a review report and a normal Catalog update batch.
"""

import argparse
from collections import defaultdict, Counter
from contextlib import closing
import csv
from datetime import date, datetime, timezone, timedelta
import hashlib
import html
import json
from pathlib import Path
import re
import unicodedata

import catalog_update as catalog


ROOT = Path(__file__).resolve().parent.parent
DEFAULT_SOURCE = ROOT / "sc_catalog/local/source/20261118-event-calendar"
WIKI = "https://wikiwiki.jp/shinycolors/イベント情報"
SLOTS = ("early", "mid", "late")


def normalized(text):
    return re.sub(r"[\W_]+", "", unicodedata.normalize("NFKC", text)).casefold()


def plain(text):
    text = re.sub(r"\[\[([^\]]+)\]\]", lambda m: m[1].split(">", 1)[0], text)
    text = re.sub(r"&color\([^)]*\)\{(.*?)\};?", r"\1", text)
    text = re.sub(r"\(\(.*?\)\)", "", text)
    return html.unescape(text).replace("&br;", " ").replace("''", "").strip()


def parse_wiki(path):
    period = None
    rows = []
    for line_number, line in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        if not line.startswith("|") or line.endswith(("|c", "|h", "|f")):
            continue
        cells = line.strip("|").split("|")
        if len(cells) != 4:
            continue
        found = re.findall(r"20\d{2}/\d{1,2}/\d{1,2}", plain(cells[0]))
        if len(found) >= 2:
            period = tuple(date(*map(int, day.split("/"))).isoformat() for day in found[:2])
        elif cells[0] != "~":
            period = None
        if not period:
            continue
        title, kind = plain(cells[1]), plain(cells[2])
        links = re.findall(r"\[\[([^\]]+)\]\]", cells[3])
        rewards = [plain(link.split(">")[-1]) for link in links
                   if re.match(r"^【.+】[^#]+$", plain(link.split(">")[-1]))]
        link = re.search(r"\[\[([^\]]+)\]\]", cells[1])
        page = link[1].split(">")[-1].replace("&br;", "") if link else title
        rows.append({"title": title, "kind": kind, "start": period[0], "end": period[1],
                     "rewards": rewards, "page": page, "raw": line, "line": line_number,
                     "source": path.name,
                     "url": WIKI + ("/開催情報log01" if "log01" in path.name else "/開催情報log02" if "log02" in path.name else "")})
    return rows


def reference_grid(path, character_names):
    result = {}
    year = None
    for row in json.loads(path.read_text(encoding="utf-8")):
        for cell, value in row.items():
            if cell.startswith("BV") and str(value).isdigit():
                year = 2000 + int(value) if int(value) < 100 else int(value)
        month = next((int(value) for cell, value in row.items() if cell.startswith("BW") and str(value).isdigit()), None)
        if not year or not month:
            continue
        number = int(next(iter(row)).lstrip("ABCDEFGHIJKLMNOPQRSTUVWXYZ"))
        for index, col in enumerate(("BX", "BY", "BZ")):
            raw = row.get(f"{col}{number}", "").strip()
            if raw:
                result[(f"{year:04d}-{month:02d}", SLOTS[index])] = {
                    "cell": f"{col}{number}", "text": raw,
                    "names": sorted(name for name in character_names if name in raw),
                    "excluded": "复刻" in raw or raw == "-",
                }
    return result


def event_type(value):
    for japanese, kind in [("コラボフェス", "collab_fes"), ("フェスツアーズ", "fes_tours"),
                           ("シナリオ", "scenario"), ("ボックス", "box"),
                           ("育成", "training"), ("フェス", "fes")]:
        if japanese in value:
            return kind
    return "other"


def build(source):
    with closing(catalog.open_database(catalog.DEFAULT_DB, False)) as connection:
        existing = catalog.read_records(connection)
    characters = {}
    document = (ROOT / "project_knowledge/project-identifiers-and-resources.md").read_text(encoding="utf-8")
    for cid, full, short in re.findall(r"\| `(\d{3})` \| ([^|]+) \| ([^|]+) \|", document):
        characters[cid] = short.strip()
    grid = reference_grid(source / "reward-character-columns.json", characters.values())
    metadata = json.loads(Path("S:/shinycolors-assets-downloader/log/json/idolcardhash.json").read_text(encoding="utf-8-sig"))
    by_name = defaultdict(list)
    for card in metadata:
        by_name[normalized(card["name"])].append(card)
    updates = sorted([record for (kind, _), record in existing.items() if kind == "calendar_update"], key=lambda row: row["date"])
    index_by_cell = {(row["month"], row["slot"]): row for row in updates}
    candidates, excluded, unresolved = [], [], []
    unique = set()
    for path in sorted(source.glob("events-*.wiki.txt")):
        for row in parse_wiki(path):
            key = (row["start"], row["title"], row["kind"])
            if key in unique:
                continue
            unique.add(key)
            reason = None
            if any(word in row["title"] + row["kind"] for word in ("復刻", "再開催", "プロデューサーズカップ", "シャイニーの日", "エイプリル", "April Fool")):
                reason = "复刻或用户排除的特别活动／Produce Cup"
            elif not row["rewards"]:
                reason = "无奖励偶像卡"
            elif event_type(row["kind"]) == "other":
                reason = "非定例奖励活动"
            if reason:
                excluded.append({**row, "reason": reason})
                continue
            resolved = []
            for title in row["rewards"]:
                matches = by_name.get(normalized(title), [])
                if len(matches) == 1:
                    resolved.append(matches[0])
                else:
                    unresolved.append({"event": row["title"], "start": row["start"], "reward": title,
                                       "matches": [card["id"] for card in matches]})
            if len(resolved) != len(row["rewards"]):
                continue
            names = sorted({characters[str(card.get("characterId", card["id"][3:6])).zfill(3)] for card in resolved})
            previous = [update for update in updates if update["date"] <= row["start"]]
            if not previous:
                unresolved.append({"event": row["title"], "start": row["start"], "reason": "无更新日定位"})
                continue
            update = previous[-1]
            cell = (update["month"], update["slot"])
            reference = grid.get(cell)
            # Resolve historical one-day date differences with the named-cell source.
            if not reference or reference["names"] != names:
                near = [(target, ref) for target, ref in grid.items() if ref["names"] == names
                        and target in index_by_cell and abs((date.fromisoformat(index_by_cell[target]["date"]) - date.fromisoformat(row["start"])).days) <= 4]
                if len(near) == 1:
                    cell, reference = near[0]
            candidates.append({**row, "cards": resolved, "names": names, "calendar_month": cell[0],
                               "calendar_slot": cell[1], "reference": reference})
    grouped = defaultdict(list)
    for row in candidates:
        grouped[(row["calendar_month"], row["calendar_slot"])].append(row)
    selected, collisions, mismatches = [], [], []
    for cell, rows in sorted(grouped.items()):
        reference = grid.get(cell)
        if reference and reference["excluded"]:
            excluded.extend({**row, "reason": "角色一览将此旬标为复刻或空位"} for row in rows)
            continue
        matching = [row for row in rows if reference and row["names"] == reference["names"]]
        if len(matching) == 1:
            chosen = matching[0]
        elif len(rows) == 1:
            chosen = rows[0]
            if reference and reference["names"] != chosen["names"]:
                mismatches.append({"cell": cell, "reference": reference, "wiki": chosen["names"], "event": chosen["title"]})
        else:
            # Do not invent a second event or silently discard a competing source.
            collisions.append({"cell": cell, "reference": reference,
                               "candidates": [{"title": row["title"], "start": row["start"], "names": row["names"]} for row in rows]})
            continue
        selected.append(chosen)
        excluded.extend({**row, "reason": "同旬重叠，按角色一览选取定例主活动"} for row in rows if row is not chosen)
    (source / "parsed-events.json").write_text(json.dumps(selected, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    report = {"selected": len(selected), "excluded": len(excluded), "unresolved": unresolved,
              "collisions": collisions, "reference_mismatches": mismatches,
              "kinds": dict(Counter(event_type(row["kind"]) for row in selected)),
              "excluded_records": excluded}
    present = {(row["calendar_month"], row["calendar_slot"]) for row in selected}
    report["missing_reference_cells"] = [{"cell": cell, **reference} for cell, reference in grid.items()
                                         if reference["names"] and cell not in present and cell[0] <= "2026-11"]
    (source / "parse-report.json").write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({key: value for key, value in report.items() if key != "excluded_records"}, ensure_ascii=False))
    return selected, report


def prepare_batch(source, selected):
    """Use only visually reviewed poster joins; keep workbook originals untouched."""
    with closing(catalog.open_database(catalog.DEFAULT_DB, False)) as connection:
        existing = catalog.read_records(connection)
    reviewed = json.loads((source / "reviewed-images.json").read_text(encoding="utf-8"))
    with (ROOT / "sc_catalog/local/media/events/media_manifest.csv").open(encoding="utf-8-sig", newline="") as stream:
        media = list(csv.DictReader(stream))
    images = defaultdict(list)
    for image in reviewed:
        # Review snapshots retain historical filenames. Resolve current paths
        # by original image/post identity and the reviewed event, so a later
        # category/date rename cannot reintroduce a stale banner reference.
        identity = re.search(r"_(image\d+|\d+_banner)\.[^.]+$", image["path"])
        if identity:
            matches = [row for row in media if row["event_start"] == image["start"]
                       and normalized(row["event_title"]) == normalized(image["title"])
                       and re.search(r"_" + re.escape(identity[1]) + r"\.[^.]+$", row["local_path"])]
            if len(matches) != 1:
                raise ValueError(f"Reviewed image has no unique current manifest entry: {image['path']}")
            image = {**image, "path": matches[0]["local_path"]}
        if not (ROOT / image["path"]).is_file():
            raise FileNotFoundError(image["path"])
        images[(image["start"], image["title"])].append(image)
    changes, new_cards, links = [], {}, []
    for row in selected:
        kind = event_type(row["kind"])
        record_id = f"event-{row['start']}-{kind}-{hashlib.sha256(row['title'].encode()).hexdigest()[:8]}"
        sources = [{"label": "ShinyColors Wiki 活动记录", "url": row["url"],
                    "reference": f"{row['source']}:{row['line']} · {row['raw']}"}]
        if row["reference"]:
            sources.append({"label": "奖励角色月份一览", "reference":
                            f"Q:/Documents/!PSSR轮次2604.xlsx · 工作表 1 · {row['reference']['cell']}={row['reference']['text']}；奖励卡角色以游戏卡牌资料与 Wiki 为准"})
        reward_ids = []
        for card in row["cards"]:
            card_id = "card-" + card["id"]
            reward_ids.append(card_id)
            if ("card", card_id) in existing or card_id in new_cards:
                continue
            released = (datetime.fromtimestamp(int(card["openAt"]), timezone(timedelta(hours=9))).date().isoformat()
                        if card.get("openAt") else row["start"])
            full_name = re.sub(r"^【.*】", "", card["name"]).replace(" ", "")
            character = next(name for name in row["names"] if name in full_name)
            new_cards[card_id] = {"title": card["name"], "character": character,
                                  "type": "P" if card["id"].startswith("1") else "S",
                                  "enza_id": card["id"], "released": released,
                                  "tags": ["活动奖励", "SSR" if card["id"][1:3] == "04" else "SR"],
                                  "sources": sources[:1] + [{"label": "游戏卡牌资源索引", "reference":
                                     f"idolcardhash.json · {card['id']} · " + ("openAt=" + str(card["openAt"]) if card.get("openAt") else "无 openAt；登场日期取 Wiki 首次活动开始日")} ]}
        data = {"title": row["title"], "start": row["start"], "end": row["end"],
                "event_type": kind, "calendar_month": row["calendar_month"], "calendar_slot": row["calendar_slot"],
                "is_rerun": False, "reward_card_ids": reward_ids,
                "tags": ["活动奖励", row["kind"]], "sources": sources}
        posters = images.get((row["start"], row["title"]), [])
        if posters:
            current = existing.get(("event", record_id), {})
            current_path = current.get("banner_path")
            current_review = next((item for item in media if item["event_record"] == record_id
                                   and item["local_path"] == current_path and item.get("image_role") == "primary"), None)
            # Later inbox reviews may promote a launch poster over the old
            # preview. Regenerating the historical batch must keep that choice.
            data["banner_path"] = current_path if current_review else posters[0]["path"]
            for poster in posters:
                sources.append({"label": "已核对活动宣传图", "reference": poster["reference"]})
                links.append({**poster, "event_record": record_id, "end": row["end"]})
        else:
            current = existing.get(("event", record_id), {})
        for previous in current.get("sources", []):
            if previous.get("label") == "已核对官方活动宣传图" and previous not in sources:
                sources.append(previous)
        changes.append({"kind": "event", "id": record_id, "data": data})
    batch = {"version": 1, "batch_id": "event-calendar-20261118-v1", "updates":
             [{"kind": "card", "id": key, "data": card} for key, card in sorted(new_cards.items())] + changes}
    batch["batch_id"] = "event-calendar-" + hashlib.sha256(json.dumps(batch["updates"], ensure_ascii=False, sort_keys=True).encode()).hexdigest()[:16]
    (source / "import-batch.json").write_text(json.dumps(batch, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    (source / "verified-media-links.json").write_text(json.dumps(links, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(json.dumps({"events": len(changes), "new_reward_cards": len(new_cards), "events_with_banner": len({item['event_record'] for item in links}), "linked_images": len(links)}, ensure_ascii=False))
    return batch


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--source", type=Path, default=DEFAULT_SOURCE)
    parser.add_argument("--batch", action="store_true", help="生成使用已目视核对图片关联的 Catalog 批次")
    args = parser.parse_args()
    selected, report = build(args.source)
    if args.batch:
        if report["unresolved"] or report["collisions"]:
            raise ValueError("须先解决未确认奖励卡与旬位冲突")
        prepare_batch(args.source, selected)
