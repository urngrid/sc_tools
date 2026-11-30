import copy
import json
from pathlib import Path
import sys
import unittest
from types import SimpleNamespace

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import catalog_update as catalog
import import_event_calendar as importer


class EventCalendarTests(unittest.TestCase):
    def test_wiki_alias_and_date_inheritance(self):
        text = ("|2026/11/18 ～&br;2026/11/27 11:59|[[本活动>页面]]|コラボフェス|sSR[[【そよかぜのあそび】三峰結華]]|\n"
                "|~|[[【復刻】旧活动]]|シナリオ (復刻)|[[条件>マスターズフェス【第17回】#check]]|")
        path = SimpleNamespace(name="events-current.wiki.txt", read_text=lambda **_: text)
        rows = importer.parse_wiki(path)
        self.assertEqual(rows[0]["rewards"], ["【そよかぜのあそび】三峰結華"])
        self.assertEqual(rows[1]["start"], "2026-11-18")
        self.assertEqual(rows[1]["rewards"], [])

    def test_independent_reward_grid_columns(self):
        text = json.dumps([{"BV2": "18", "BW2": "4", "BZ2": "真乃/めぐる"},
                           {"BW3": "5", "BX3": "复刻1", "BY3": "-", "BZ3": "結華"}])
        path = SimpleNamespace(read_text=lambda **_: text)
        grid = importer.reference_grid(path, ["真乃", "めぐる", "結華"])
        self.assertEqual(grid["2018-04", "late"]["names"], ["めぐる", "真乃"])
        self.assertTrue(grid["2018-05", "mid"]["excluded"])
        self.assertEqual(grid["2018-05", "late"]["names"], ["結華"])

    def test_duplicate_cycle_rejected(self):
        card = {"title": "奖励", "character": "結華", "type": "S"}
        event = {"title": "活动", "start": "2026-11-18", "end": "2026-11-27",
                 "reward_card_ids": ["card-1"], "calendar_month": "2026-11", "calendar_slot": "late"}
        records = {("card", "card-1"): card, ("event", "a"): event, ("event", "b"): copy.deepcopy(event)}
        self.assertIn("每旬最多一个活动", list(catalog.reference_errors(records))[0][2])
        records["event", "b"]["is_rerun"] = True
        self.assertEqual(list(catalog.reference_errors(records)), [])

    def test_prepared_history(self):
        source = importer.DEFAULT_SOURCE
        if not (source / "parsed-events.json").exists():
            self.skipTest("local source workbook extraction unavailable")
        events = json.loads((source / "parsed-events.json").read_text(encoding="utf-8"))
        cells = [(row["calendar_month"], row["calendar_slot"]) for row in events]
        self.assertEqual(len(events), 297)
        self.assertEqual(len(cells), len(set(cells)))
        self.assertTrue(all(row["cards"] and "復刻" not in row["title"] for row in events))
        latest = next(row for row in events if (row["calendar_month"], row["calendar_slot"]) == ("2026-11", "late"))
        self.assertEqual(latest["names"], ["結華"])
        self.assertEqual(latest["start"], "2026-11-18")
        report = json.loads((source / "parse-report.json").read_text(encoding="utf-8"))
        self.assertEqual(report["missing_reference_cells"], [])
        self.assertEqual(report["collisions"], [])

    def test_collaboration_has_an_independent_cycle(self):
        main = {"title": "定例活动", "start": "2024-08-07", "end": "2024-08-19",
                "reward_card_ids": ["card-1"], "calendar_month": "2024-08", "calendar_slot": "mid"}
        collaboration = {**main, "title": "Actors", "event_type": "collaboration", "end": "2024-08-30"}
        records = {("card", "card-1"): {}, ("event", "main"): main, ("event", "collab"): collaboration}
        self.assertEqual(list(catalog.reference_errors(records)), [])
        records["event", "second-collab"] = copy.deepcopy(collaboration)
        self.assertIn("collaboration", list(catalog.reference_errors(records))[0][2])


if __name__ == "__main__":
    unittest.main()
