"""Check survey pairing and reconstruction without requiring macOS."""
import contextlib
import csv
import importlib.util
import io
from pathlib import Path
import tempfile
import unittest


ROOT = Path(__file__).resolve().parents[1] / "Research" / "DailyLife"
DATA = ROOT / "observations"
spec = importlib.util.spec_from_file_location("satoyama_survey", ROOT / "summarize.py")
survey = importlib.util.module_from_spec(spec)
spec.loader.exec_module(survey)


class FieldSummaryTests(unittest.TestCase):
    def setUp(self):
        directory = tempfile.TemporaryDirectory()
        self.addCleanup(directory.cleanup)
        self.temp = Path(directory.name)

    def write(self, name, rows):
        path = self.temp / name
        with path.open("w", newline="", encoding="utf-8") as stream:
            out = csv.DictWriter(stream, fieldnames=survey.COLUMNS)
            out.writeheader()
            out.writerows(rows)
        return path

    def test_reported_units(self):
        for version, returnees, over, missing, pct in [
            (12, 273, 772, 3689, "17.4748"),
            (13, 860, 1473, 93, "1.3011"),
        ]:
            with self.subTest(version=version):
                values = survey.read([DATA / f"five-years-v{version}.csv"])
                t = survey.totals(values)
                self.assertEqual((len(values), t["days"]), (60, 108540))
                self.assertEqual(t["returned"], returnees)
                self.assertEqual(t["noAddressOrOver"], over + missing)
                self.assertEqual(t["noContact30Pct"], pct)
                self.assertEqual(t["nightWorkPct"], "-")
                self.assertEqual(t["peakDisplaced"], max(v["peakDisplaced"] for v in values.values()))

    def test_pairing_uses_village_identity(self):
        previous = survey.read([DATA / "year-v12.csv"])
        current = survey.read([DATA / "year-v13.csv"])
        rows = list(reversed(list(current.values())))
        parts = [self.write(f"{i}.csv", rows[i::3]) for i in range(3)]
        regrouped = survey.read(parts)
        self.assertEqual(current, regrouped)
        with contextlib.redirect_stdout(io.StringIO()) as table:
            survey.compare(previous, regrouped)
        results = {r["metric"]: r for r in csv.DictReader(io.StringIO(table.getvalue()))}
        self.assertEqual(results["nightWork"]["villages_lower"], "20")
        self.assertEqual(results["dayWork"]["higher"], "20")
        self.assertEqual(results["overCapacity"]["equal"], "3")
        self.assertEqual(results["nightWorkPct"]["new"], "0.2624")

    def test_incomplete_and_impossible_data(self):
        rows = list(survey.read([DATA / "year-v13.csv"]).values())
        for bad in (rows + rows[:1], rows[1:], [dict(rows[0], returned=1000)] + rows[1:],
                    [dict(rows[0], night=-1)] + rows[1:], [dict(rows[0], noFish=366)] + rows[1:],
                    [dict(rows[0], version=12)] + rows[1:]):
            with self.assertRaises(ValueError):
                survey.read([self.write("bad.csv", bad)])
        with self.assertRaises(ValueError):
            survey.compare(survey.read([DATA / "year-v13.csv"]),
                           survey.read([DATA / "five-years-v13.csv"]))


if __name__ == "__main__":
    unittest.main()
