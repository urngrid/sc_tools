from pathlib import Path
import sys
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import rename_media_by_date as renamer


class EventMediaDateTests(unittest.TestCase):
    def test_reviewed_posters_use_confirmed_event_start(self):
        for body, start, end, title, kind in [
            ("event-event_promo_image250.jpeg", "2021-12-10", "2021-12-22", "感光注意報", "scenario"),
            ("event-event_promo_image424.png", "2024-02-28", "2024-03-11", "タイム・オブ・グッバイズ", "scenario"),
            ("event-fes_image427.jpeg", "2024-02-19", "2024-02-28", "ウィンター・フェスティバル", "fes"),
            ("event-training_image429.png", "2024-03-11", "2024-03-21", "春のアイドル強化週間", "training"),
        ]:
            with self.subTest(image=body):
                row = {"official_post_date": "", "event_record": "event-1",
                       "event_title": title, "event_start": start, "event_end": end}
                records = {("event", "event-1"): {"title": title, "start": start, "end": end, "event_type": kind}}
                name = renamer.media_name(Path("undated_" + body), row, records)
                identity = body.rsplit("_", 1)[1]
                self.assertEqual(name, f"{start}_event-{kind}_{identity}")
                self.assertEqual(renamer.media_name(Path(name), row, records), name)
                self.assertEqual(row["official_post_date"], "")

    def test_publication_date_keeps_priority(self):
        row = {"official_post_date": "2024-02-16", "event_start": "2024-02-19"}
        self.assertEqual(renamer.media_name(Path("event-fes_image.png"), row, {}),
                         "2024-02-16_event-fes_image.png")

    def test_unlinked_date_is_not_sufficient(self):
        self.assertEqual(renamer.media_name(Path("undated_event.png"), {"event_start": "2024-02-19"}, {}),
                         "undated_event.png")

    def test_conflicting_event_is_rejected(self):
        row = {"event_record": "event-1", "event_title": "First run",
               "event_start": "2024-02-19", "event_end": "2024-02-28"}
        for records in [{}, {("event", "event-1"): {"title": "Rerun", "start": "2025-02-19", "end": "2025-02-28"}}]:
            with self.subTest(records=records), self.assertRaises(ValueError):
                renamer.media_name(Path("undated_event.png"), row, records)

    def test_specific_wrong_types_and_collaboration_are_corrected(self):
        for old, kind in [("fes", "box"), ("fes_tours", "box"), ("training", "box"),
                          ("training", "scenario"), ("collab_fes", "collaboration")]:
            with self.subTest(old=old, kind=kind):
                row = {"event_record": "event-1", "event_title": "Verified title",
                       "event_start": "2024-02-19", "event_end": "2024-02-28"}
                event = {"title": row["event_title"], "start": row["event_start"],
                         "end": row["event_end"], "event_type": kind}
                self.assertEqual(renamer.media_name(Path(f"2024-02-16_event-{old}_image1.png"), row,
                                                   {("event", "event-1"): event}),
                                 f"2024-02-16_event-{kind}_image1.png")

    def test_login_bonus_keeps_post_identity_and_date(self):
        self.assertEqual(renamer.media_name(Path("2025-03-28_event-promo_1905500349374628245_banner.png"),
                                           {"category": "login_bonus"}, {}),
                         "2025-03-28_event-login_bonus_1905500349374628245_banner.png")


if __name__ == "__main__":
    unittest.main()
