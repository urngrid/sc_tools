"""Prepare the Oshi no Ko story calendar, separate from regular reward events."""

from contextlib import closing
from datetime import datetime, timezone, timedelta
import hashlib
import json
from pathlib import Path
import re

import catalog_update as catalog
from import_event_calendar import ROOT, DEFAULT_SOURCE, normalized, parse_wiki

OUTPUT = ROOT / "sc_catalog/local/source/20261119-event-continuous-collaboration"
POSTERS = {
    "Belles of three.Stray match": ("sc_catalog/local/media/events/2023-07-10_event-collaboration_image367.png", "竖排卡池!L190/L191/L192"),
    "Actors": ("sc_catalog/local/media/events/2024-08-07_event-collaboration_image459.png", "竖排卡池!J229"),
}


def build():
    with closing(catalog.open_database(catalog.DEFAULT_DB, False)) as connection:
        existing = catalog.read_records(connection)
    updates = sorted((row for (kind, _), row in existing.items() if kind == "calendar_update"), key=lambda r: r["date"])
    metadata = json.loads(Path("S:/shinycolors-assets-downloader/log/json/idolcardhash.json").read_text(encoding="utf-8-sig"))
    by_name = {}
    for card in metadata:
        by_name.setdefault(normalized(card["name"]), []).append(card)
    document = (ROOT / "project_knowledge/project-identifiers-and-resources.md").read_text(encoding="utf-8")
    characters = {cid: short.strip() for cid, _, short in re.findall(r"\| `(\d{3})` \| ([^|]+) \| ([^|]+) \|", document)}
    changes, seen = [], set()
    for path in sorted(DEFAULT_SOURCE.glob("events-*.wiki.txt")):
        for row in parse_wiki(path):
            if row["title"] not in POSTERS or row["title"] in seen or "復刻" in row["kind"] + row["title"]:
                continue
            seen.add(row["title"])
            resolved = []
            for name in row["rewards"]:
                matches = by_name.get(normalized(name), [])
                if len(matches) != 1:
                    raise ValueError(f"奖励卡无法唯一匹配：{name}")
                resolved.append(matches[0])
            if not resolved:
                raise ValueError(f"没有奖励卡：{row['title']}")
            sources = [{"label": "ShinyColors Wiki 联动剧情活动", "url": row["url"],
                        "reference": f"{path.name}:{row['line']} · {row['raw']}"}]
            for card in resolved:
                card_id = "card-" + card["id"]
                if ("card", card_id) in existing:
                    continue
                released = (datetime.fromtimestamp(int(card["openAt"]), timezone(timedelta(hours=9))).date().isoformat()
                            if card.get("openAt") else row["start"])
                changes.append({"kind": "card", "id": card_id, "data": {
                    "title": card["name"], "character": characters[str(card.get("characterId", card["id"][3:6])).zfill(3)],
                    "type": "P" if card["id"].startswith("1") else "S", "enza_id": card["id"], "released": released,
                    "tags": ["活动奖励", "联动活动", "【推しの子】", "SSR"],
                    "sources": sources + [{"label": "游戏卡牌资源索引", "reference": f"idolcardhash.json · {card['id']} · " +
                        ("openAt=" + str(card["openAt"]) if card.get("openAt") else "无 openAt；日期取 Wiki 首次活动开始日")}],
                }})
            update = [item for item in updates if item["date"] <= row["start"]][-1]
            poster, location = POSTERS[row["title"]]
            if not (ROOT / poster).is_file():
                raise FileNotFoundError(poster)
            sources += [{"label": "卡池历史活动宣传图", "reference":
                         f"Q:/shinycolors/xls/卡池历史_本地.xlsx · {location} · {poster}；已核对标题与图上日期"},
                        {"label": "独立联动视图", "reference": "2026-11-19 用户指定：联动活动仅在选择该类型时显示，不占用主视图旬位"}]
            record_id = f"event-{row['start']}-collaboration-{hashlib.sha256(row['title'].encode()).hexdigest()[:8]}"
            changes.append({"kind": "event", "id": record_id, "data": {
                "title": row["title"], "start": row["start"], "end": row["end"], "event_type": "collaboration",
                "calendar_month": update["month"], "calendar_slot": update["slot"], "is_rerun": False,
                "reward_card_ids": ["card-" + card["id"] for card in resolved], "banner_path": poster,
                "tags": ["联动活动", "剧情活动", "【推しの子】"], "sources": sources,
            }})
    if seen != POSTERS.keys():
        raise ValueError("联动剧情来源不齐")
    batch = {"version": 1, "batch_id": "oshi-story-calendar-20261119-" + catalog.fingerprint(changes)[:12], "updates": changes}
    OUTPUT.mkdir(parents=True, exist_ok=True)
    (OUTPUT / "import-batch.json").write_text(json.dumps(batch, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    return batch


if __name__ == "__main__":
    batch = build()
    print(json.dumps({"batch_id": batch["batch_id"], "changes": len(batch["updates"]), "output": str(OUTPUT)}, ensure_ascii=False))
