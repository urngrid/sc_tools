"""Regression checks for repeated collection names and game-day boundaries."""

from contextlib import closing, contextmanager, redirect_stdout
from datetime import datetime, timezone
import io
import json
from pathlib import Path
import sys
import shutil
import unittest
import uuid

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))
import audit_catalog_dates as audit
import catalog_update as catalog


@contextmanager
def fixture_directory():
    # Python 3.14's Windows private temp-directory ACL excludes this sandbox.
    base = Path(__file__).resolve().parents[1] / "local/data/timestamp-audit-tests"
    target = base / uuid.uuid4().hex
    target.mkdir(parents=True)
    try:
        yield target
    finally:
        resolved = target.resolve()
        if resolved != base.resolve() and resolved.is_relative_to(base.resolve()):
            shutil.rmtree(resolved)


class TimestampAuditTest(unittest.TestCase):
    def run_audit(self, start, gasha_id="unknown"):
        with fixture_directory() as temporary:
            root = Path(temporary)
            source = root / "source/log/json"
            source.mkdir(parents=True)
            groups = []
            for rid, day in [("10", "2026-01-10"), ("20", "2026-02-10")]:
                timestamp = int(datetime.fromisoformat(day + "T12:00:00+09:00").timestamp())
                groups.append({"id": rid, "name": "トワイライツコレクション",
                               "openAt": timestamp, "closeAt": timestamp + 86400})
            (source / "gashahash.json").write_text(json.dumps(groups), encoding="utf-8")
            (source / "idolcardhash.json").write_text("[]", encoding="utf-8")
            pool = {"title": "トワイライツコレクション", "start": start,
                    "end": start[:-2] + "11", "gasha_id": gasha_id,
                    "entries": [{"type": "P", "character": "めぐる"}],
                    "sources": [{"label": "fixture", "reference": "test"}]}
            database = root / "catalog.sqlite3"
            with closing(catalog.open_database(database, True)) as connection, connection:
                connection.execute("insert into records values ('pool', 'pool', ?)", (json.dumps(pool),))
            with redirect_stdout(io.StringIO()):
                return audit.audit(database, root / "source", root / "output", "test-batch")

    def test_repeated_name_uses_opening_date(self):
        report, batch = self.run_audit("2026-02-10")
        self.assertEqual(batch["updates"][0]["data"]["gasha_id"], "20")
        self.assertFalse(report["proposed_duplicate_gasha_ids"])

    def test_name_alone_does_not_assign_an_id(self):
        report, batch = self.run_audit("2026-03-10")
        self.assertIsNone(batch)
        self.assertEqual(report["rows"][0]["status"], "no_timestamp")

    def test_verified_database_produces_no_correction_batch(self):
        report, batch = self.run_audit("2026-02-10", "20")
        self.assertIsNone(batch)
        self.assertEqual(report["rows"][0]["status"], "verified")

    def test_midnight_is_interpreted_as_a_japanese_game_date(self):
        timestamp = datetime(2026, 11, 10, 15, 0, tzinfo=timezone.utc).timestamp()
        self.assertEqual(audit.game_date(timestamp), "2026-11-11")


if __name__ == "__main__":
    unittest.main()
