"""Verify bundled JSON assets satisfy the runtime contracts assumed by Sources/.

Run with: python3 -m unittest discover -s Tests -p 'test_*.py'
"""
import json
import math
from pathlib import Path
import unittest

ASSETS_DIR = Path(__file__).resolve().parents[1] / "Assets"

# Force-unwrapped in Sources/Plumage.swift (FieldBird.form) and Sources/Birds.swift (Watch.scientific).
REQUIRED_BIRD_FORMS = (
    "Alcedo atthis",
    "Anas zonorhyncha",
    "Hirundo rustica",
    "Motacilla alba",
    "Motacilla grandis",
    "Passer montanus",
    "Periparus ater",
    "Sitta europaea",
    "Zosterops japonicus",
)


FLOAT32_MAX = 3.4028234663852886e38
INT64_MIN = -(1 << 63)
INT64_MAX = (1 << 63) - 1


def is_finite_number(value: object) -> bool:
    if not isinstance(value, (int, float)) or isinstance(value, bool):
        return False
    try:
        return math.isfinite(float(value))
    except OverflowError:
        return False


def is_float32_number(value: object) -> bool:
    return is_finite_number(value) and abs(float(value)) <= FLOAT32_MAX


def is_int(value: object) -> bool:
    return isinstance(value, int) and not isinstance(value, bool) and INT64_MIN <= value <= INT64_MAX


class AssetsContractTests(unittest.TestCase):
    def load_asset(self, filename: str) -> object:
        path = ASSETS_DIR / filename
        self.assertTrue(path.is_file(), f"missing asset: {path}")
        return json.loads(path.read_text(encoding="utf-8"))

    def test_climate_normals_cover_both_regions_and_all_twelve_months(self) -> None:
        climate = self.load_asset("climate.json")
        self.assertIsInstance(climate, dict)
        for region in ("hiroshima", "hakodate"):
            with self.subTest(region=region):
                self.assertIn(region, climate)
                entry = climate[region]
                self.assertIsInstance(entry, dict)
                for field in ("tmax", "tmin", "ppt"):
                    values = entry.get(field)
                    self.assertIsInstance(values, list)
                    self.assertEqual(len(values), 12, f"{region}.{field} must have 12 monthly values")
                    self.assertTrue(all(is_float32_number(v) for v in values))
                for month in range(12):
                    self.assertGreaterEqual(entry["tmax"][month], entry["tmin"][month])
                    self.assertGreaterEqual(entry["ppt"][month], 0)

    def test_region_terrain_grids_have_valid_coordinates_and_land_water_mix(self) -> None:
        for filename in ("hiroshima.json", "hakodate.json"):
            with self.subTest(filename=filename):
                region = self.load_asset(filename)
                self.assertIsInstance(region, dict)
                self.assertTrue(is_finite_number(region.get("lat")))
                self.assertTrue(-90 <= region["lat"] <= 90)
                self.assertTrue(is_finite_number(region.get("lon")))
                self.assertTrue(-180 <= region["lon"] <= 180)
                self.assertTrue(is_finite_number(region.get("width")) and region["width"] > 0)
                bounds = region.get("bounds")
                self.assertIsInstance(bounds, list)
                self.assertEqual(len(bounds), 4)
                self.assertTrue(all(is_finite_number(v) for v in bounds))
                west, south, east, north = bounds
                self.assertLess(west, east)
                self.assertLess(south, north)
                self.assertTrue(west <= region["lon"] <= east)
                self.assertTrue(south <= region["lat"] <= north)
                heights = region.get("heights")
                self.assertIsInstance(heights, list)
                self.assertGreater(len(heights), 0)
                self.assertTrue(all(is_int(h) for h in heights))
                self.assertTrue(any(h < 0 for h in heights), f"{filename} must include water (< 0)")
                self.assertTrue(any(h >= 0 for h in heights), f"{filename} must include land (>= 0)")

    def test_policy_matrices_match_five_action_scores(self) -> None:
        policy = self.load_asset("policy.json")
        self.assertIsInstance(policy, dict)
        self.assertTrue(is_int(policy.get("version")) and policy["version"] >= 1)
        for matrix_name in ("trip", "village"):
            with self.subTest(matrix=matrix_name):
                rows = policy.get(matrix_name)
                self.assertIsInstance(rows, list)
                # Policy.sample indexes scores[0]..scores[4] directly.
                self.assertEqual(len(rows), 5)
                for row in rows:
                    self.assertIsInstance(row, list)
                    self.assertEqual(len(row), 12)
                    self.assertTrue(all(is_float32_number(weight) for weight in row))

    def test_bird_forms_include_all_required_species_with_positive_dimensions(self) -> None:
        forms = self.load_asset("BirdForm.json")
        self.assertIsInstance(forms, dict)
        for species in REQUIRED_BIRD_FORMS:
            self.assertIn(species, forms, f"missing required BirdForm entry: {species}")
        for species, entry in forms.items():
            with self.subTest(species=species):
                self.assertIsInstance(species, str)
                self.assertTrue(species.strip())
                self.assertIsInstance(entry, dict)
                self.assertIsInstance(entry.get("ja"), str)
                self.assertTrue(entry["ja"].strip())
                for field in ("lengthMM", "tailMM", "culmenMM", "billWidthMM", "billDepthMM", "tarsusMM"):
                    value = entry.get(field)
                    self.assertTrue(is_float32_number(value) and value > 0, f"{species}.{field}={value!r}")
                for optional_field in ("spanMM", "naresMM"):
                    value = entry.get(optional_field)
                    if value is not None:
                        self.assertTrue(
                            is_float32_number(value) and value > 0,
                            f"{species}.{optional_field}={value!r}",
                        )

    def test_regional_species_tables_have_unique_ids_and_names(self) -> None:
        for filename in ("HiroshimaSpecies.json", "HakodateSpecies.json"):
            with self.subTest(filename=filename):
                taxa = self.load_asset(filename)
                self.assertIsInstance(taxa, list)
                self.assertGreater(len(taxa), 0)
                seen_ids: set[str] = set()
                seen_names: set[str] = set()
                for row in taxa:
                    self.assertIsInstance(row, dict)
                    for field in ("name", "id", "group", "order"):
                        value = row.get(field)
                        self.assertIsInstance(value, str)
                        self.assertTrue(value.strip(), f"{filename} has blank {field}")
                    self.assertIsInstance(row.get("marine"), bool)
                    self.assertNotIn(row["id"], seen_ids, f"duplicate species id in {filename}: {row['id']}")
                    self.assertNotIn(row["name"], seen_names, f"duplicate species name in {filename}: {row['name']}")
                    seen_ids.add(row["id"])
                    seen_names.add(row["name"])

    def test_cedar_meshes_and_shoots_have_valid_geometry_indices(self) -> None:
        for filename in ("sugi.json", "sugiFar.json"):
            with self.subTest(filename=filename):
                mesh = self.load_asset(filename)
                self.assertIsInstance(mesh, dict)
                vertices = mesh.get("vertices")
                indices = mesh.get("indices")
                self.assertIsInstance(vertices, list)
                self.assertIsInstance(indices, list)
                self.assertGreater(len(vertices), 0)
                self.assertGreater(len(indices), 0)
                self.assertEqual(len(indices) % 3, 0, f"{filename} indices must form triangles")
                for vertex in vertices:
                    self.assertIsInstance(vertex, list)
                    self.assertEqual(len(vertex), 9)
                    self.assertTrue(all(is_float32_number(v) for v in vertex))
                vertex_limit = min(len(vertices), 1 << 32)
                for idx in indices:
                    self.assertTrue(is_int(idx) and 0 <= idx < vertex_limit, f"{filename} index out of bounds: {idx}")

        shoots = self.load_asset("sugiShoots.json")
        self.assertIsInstance(shoots, list)
        self.assertGreater(len(shoots), 0)
        for row in shoots:
            self.assertIsInstance(row, list)
            self.assertEqual(len(row), 12)
            self.assertTrue(all(is_float32_number(v) for v in row))

    def test_numeric_predicates_enforce_swift_float32_and_int64_bounds(self) -> None:
        self.assertTrue(is_float32_number(FLOAT32_MAX))
        self.assertTrue(is_float32_number(-FLOAT32_MAX))
        self.assertFalse(is_float32_number(1e100))
        self.assertFalse(is_float32_number(-1e100))
        self.assertFalse(is_finite_number(10**400))
        self.assertFalse(is_float32_number(True))
        self.assertTrue(is_int(INT64_MIN))
        self.assertTrue(is_int(INT64_MAX))
        self.assertFalse(is_int(INT64_MAX + 1))
        self.assertFalse(is_int(INT64_MIN - 1))
        self.assertFalse(is_int(False))


if __name__ == "__main__":
    unittest.main()
