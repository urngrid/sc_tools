"""Independent update boundaries must remain unique and chronological."""

import copy
from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import catalog_update as catalog


class CalendarUpdateTest(unittest.TestCase):
    def update(self, day="2026-11-18", slot="late"):
        return {"title": "定例更新", "date": day, "month": "2026-11", "slot": slot,
                "sources": [{"label": "fixture", "reference": "test"}]}

    def test_update_has_no_pool_or_card_requirement(self):
        value = catalog.validate("calendar_update", self.update())
        self.assertEqual(value["date"], "2026-11-18")
        self.assertFalse(list(catalog.reference_errors({("calendar_update", "nov-late"): value})))

    def test_duplicate_date_is_rejected(self):
        records = {("calendar_update", "a"): self.update(),
                   ("calendar_update", "b"): self.update(slot="mid")}
        self.assertTrue(any("更新日" in message and "重复" in message
                            for _, _, message in catalog.reference_errors(records)))

    def test_duplicate_cell_is_rejected(self):
        records = {("calendar_update", "a"): self.update(),
                   ("calendar_update", "b"): self.update(day="2026-11-19")}
        self.assertTrue(any("旬位" in message and "重复" in message
                            for _, _, message in catalog.reference_errors(records)))

    def test_date_order_cannot_reverse_the_calendar(self):
        records = {("calendar_update", "a"): self.update(day="2026-11-10"),
                   ("calendar_update", "b"): self.update(slot="mid")}
        self.assertTrue(any("顺序" in message for _, _, message in catalog.reference_errors(records)))

    def test_invalid_month_or_slot_is_rejected(self):
        for patch in [{"month": "2026-13"}, {"slot": "other"}]:
            with self.assertRaises(ValueError):
                catalog.validate("calendar_update", {**copy.deepcopy(self.update()), **patch})


if __name__ == "__main__":
    unittest.main()
