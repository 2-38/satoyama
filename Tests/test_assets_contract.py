"""Verify bundled JSON assets satisfy the runtime contracts assumed by Sources/.

Run with: python3 -m unittest discover -s Tests -p 'test_*.py'
"""
import copy
import json
import math
from pathlib import Path
import re
import unittest

REPO_DIR = Path(__file__).resolve().parents[1]
ASSETS_DIR = REPO_DIR / "Assets"
SOURCES_DIR = REPO_DIR / "Sources"

# Taxon.guild (Sources/Community.swift) only gives these groups the special
# guilds below when they are one of the named taxa, so each name must stay in
# a table with a group that reaches that branch.
SPECIAL_GUILD_GROUPS = {
    "Malacostraca", "Gastropoda", "Elasmobranchii", "Cephalopoda", "Staurozoa",
}
UNCLASSIFIED_GROUP = "unclassified"

# Fixed 288x144 grid uploaded by Sources/Atlas.swift (Atlas.tile) and indexed
# with a 288-column stride by Sources/Coast.swift (BayRelief).
TERRAIN_GRID_COLUMNS = 288
TERRAIN_GRID_ROWS = 144
TERRAIN_GRID_SIZE = TERRAIN_GRID_COLUMNS * TERRAIN_GRID_ROWS

# Selected via Sources/Birds.swift (Watch.scientific(north, 0)) and force-unwrapped
# via form.spanMM! in Mesh.riverBird.
REQUIRED_SPAN_BIRD_FORMS = (
    "Alcedo atthis",
    "Sitta europaea",
)

# Force-unwrapped in Sources/Plumage.swift (FieldBird.form) and Sources/Birds.swift (Watch.scientific).
REQUIRED_BIRD_FORMS = REQUIRED_SPAN_BIRD_FORMS + (
    "Anas zonorhyncha",
    "Hirundo rustica",
    "Motacilla alba",
    "Motacilla grandis",
    "Passer montanus",
    "Periparus ater",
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

    def assert_region_terrain_valid(self, region: object, filename: str) -> None:
        self.assertIsInstance(region, dict, f"{filename} must be a JSON object")
        self.assertTrue(is_finite_number(region.get("lat")), f"{filename}.lat must be finite")
        self.assertTrue(-90 <= region["lat"] <= 90, f"{filename}.lat out of range")
        self.assertTrue(is_finite_number(region.get("lon")), f"{filename}.lon must be finite")
        self.assertTrue(-180 <= region["lon"] <= 180, f"{filename}.lon out of range")
        self.assertTrue(
            is_finite_number(region.get("width")) and region["width"] > 0,
            f"{filename}.width must be positive",
        )
        bounds = region.get("bounds")
        self.assertIsInstance(bounds, list, f"{filename}.bounds must be a list")
        self.assertEqual(len(bounds), 4, f"{filename}.bounds must have 4 elements")
        self.assertTrue(all(is_finite_number(v) for v in bounds), f"{filename}.bounds must be finite")
        west, south, east, north = bounds
        self.assertLess(west, east, f"{filename}.bounds west must be < east")
        self.assertLess(south, north, f"{filename}.bounds south must be < north")
        self.assertTrue(west <= region["lon"] <= east, f"{filename}.lon outside bounds")
        self.assertTrue(south <= region["lat"] <= north, f"{filename}.lat outside bounds")
        heights = region.get("heights")
        self.assertIsInstance(heights, list, f"{filename}.heights must be a list")
        self.assertEqual(
            len(heights),
            TERRAIN_GRID_SIZE,
            f"{filename}.heights must have {TERRAIN_GRID_COLUMNS}x{TERRAIN_GRID_ROWS} ({TERRAIN_GRID_SIZE}) entries",
        )
        self.assertTrue(all(is_int(h) for h in heights), f"{filename}.heights must contain Int64 integers")
        self.assertTrue(any(h < 0 for h in heights), f"{filename} must include water (< 0)")
        self.assertTrue(any(h >= 0 for h in heights), f"{filename} must include land (>= 0)")

    def test_region_terrain_grids_have_valid_coordinates_and_land_water_mix(self) -> None:
        for filename in ("hiroshima.json", "hakodate.json"):
            with self.subTest(filename=filename):
                self.assert_region_terrain_valid(self.load_asset(filename), filename)

    def test_region_terrain_contract_rejects_wrong_grid_dimensions(self) -> None:
        for filename in ("hiroshima.json", "hakodate.json"):
            base = self.load_asset(filename)
            self.assertIsInstance(base, dict)
            for case, heights in (
                ("truncated land/water pair", [-1, 0]),
                ("one short", base["heights"][:-1]),
                ("one extra", [*base["heights"], 0]),
            ):
                with self.subTest(filename=filename, case=case):
                    mutated = dict(base)
                    mutated["heights"] = heights
                    with self.assertRaises(AssertionError):
                        self.assert_region_terrain_valid(mutated, filename)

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

    def assert_bird_forms_valid(self, forms: object) -> None:
        self.assertIsInstance(forms, dict)
        for species in REQUIRED_BIRD_FORMS:
            self.assertIn(species, forms, f"missing required BirdForm entry: {species}")
        for species, entry in forms.items():
            self.assertIsInstance(species, str)
            self.assertTrue(species.strip(), "BirdForm species key must be non-blank")
            self.assertIsInstance(entry, dict, f"{species} entry must be an object")
            ja = entry.get("ja")
            self.assertIsInstance(ja, str, f"{species}.ja must be a string")
            self.assertTrue(ja.strip(), f"{species}.ja must be non-blank")
            for field in ("lengthMM", "tailMM", "culmenMM", "billWidthMM", "billDepthMM", "tarsusMM"):
                value = entry.get(field)
                self.assertTrue(is_float32_number(value) and value > 0, f"{species}.{field}={value!r}")
            span = entry.get("spanMM")
            if species in REQUIRED_SPAN_BIRD_FORMS or span is not None:
                self.assertTrue(
                    is_float32_number(span) and span > 0,
                    f"{species}.spanMM={span!r}",
                )
            nares = entry.get("naresMM")
            if nares is not None:
                self.assertTrue(
                    is_float32_number(nares) and nares > 0,
                    f"{species}.naresMM={nares!r}",
                )

    def test_bird_forms_include_all_required_species_with_positive_dimensions(self) -> None:
        self.assert_bird_forms_valid(self.load_asset("BirdForm.json"))

    def test_bird_form_contract_requires_span_for_watch_species_only(self) -> None:
        base = self.load_asset("BirdForm.json")
        self.assertIsInstance(base, dict)
        missing = object()
        for species in REQUIRED_SPAN_BIRD_FORMS:
            for case, value in (
                ("missing spanMM", missing),
                ("null spanMM", None),
                ("non-positive spanMM", 0),
                ("non-finite spanMM", float("nan")),
                ("out-of-range float32 spanMM", 1e100),
            ):
                with self.subTest(species=species, case=case):
                    mutated = copy.deepcopy(base)
                    if value is missing:
                        mutated[species].pop("spanMM", None)
                    else:
                        mutated[species]["spanMM"] = value
                    with self.assertRaises(AssertionError):
                        self.assert_bird_forms_valid(mutated)

        # Species whose rendering paths have a fallback retain optional spanMM handling.
        for case, value in (("missing spanMM", missing), ("null spanMM", None)):
            with self.subTest(species="Passer montanus", case=case):
                mutated = copy.deepcopy(base)
                if value is missing:
                    mutated["Passer montanus"].pop("spanMM", None)
                else:
                    mutated["Passer montanus"]["spanMM"] = value
                self.assert_bird_forms_valid(mutated)

        with self.subTest(species="Passer montanus", case="non-positive spanMM"):
            mutated = copy.deepcopy(base)
            mutated["Passer montanus"]["spanMM"] = 0
            with self.assertRaises(AssertionError):
                self.assert_bird_forms_valid(mutated)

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

    @staticmethod
    def swift_taxon_literals(filename: str, *patterns: str) -> set[str]:
        source = (SOURCES_DIR / filename).read_text(encoding="utf-8")
        names: set[str] = set()
        for pattern in patterns:
            for match in re.finditer(pattern, source):
                names.update(re.findall(r'"([A-Z][a-z]+ [a-z]+)"', match.group(0)))
        return names

    def assert_taxon_references_resolve(
        self, tables: dict[str, list[dict]], guild_names: set[str], isoya_names: set[str]
    ) -> None:
        self.assertGreaterEqual(len(guild_names), 4, f"expected at least 4 guild-specific taxa in Community.swift, got {sorted(guild_names)}")
        self.assertGreaterEqual(len(isoya_names), 2, f"expected at least 2 Isoya taxa in BayFish.swift, got {sorted(isoya_names)}")
        by_name = {
            row["name"]: (filename, row)
            for filename, rows in tables.items()
            for row in rows
        }
        for name in sorted(guild_names | isoya_names):
            self.assertTrue(name in by_name, f"{name} is named in Sources/ but missing from every regional species table")
        for name in sorted(guild_names):
            row = by_name[name][1]
            self.assertIn(
                row["group"],
                SPECIAL_GUILD_GROUPS | {UNCLASSIFIED_GROUP},
                f"{name} has group {row['group']!r}, so its Taxon.guild special case is unreachable",
            )
        # Isoya.visible looks the taxon up in w.community.taxa for the coastal
        # (Hakodate) village and silently hides the fish when it is absent.
        north = {row["name"] for row in tables["HakodateSpecies.json"]}
        for name in sorted(isoya_names):
            self.assertTrue(name in north, f"Isoya taxon {name} must be in HakodateSpecies.json")

    def test_species_named_in_swift_sources_exist_in_regional_tables(self) -> None:
        tables = {
            filename: self.load_asset(filename)
            for filename in ("HiroshimaSpecies.json", "HakodateSpecies.json")
        }
        guild_names = self.swift_taxon_literals(
            "Community.swift",
            r'name==\"[^"]+\"(?:\s*\|\|\s*name==\"[^"]+\")*',
            r'\[(?:"[^"]+",?)+\]\.contains\(name\)',
        )
        isoya_names = self.swift_taxon_literals("BayFish.swift", r'var taxon:String \{[^\n]*\}')
        self.assert_taxon_references_resolve(tables, guild_names, isoya_names)

    def test_taxon_reference_contract_rejects_missing_or_unreachable_taxa(self) -> None:
        tables = {
            filename: self.load_asset(filename)
            for filename in ("HiroshimaSpecies.json", "HakodateSpecies.json")
        }
        guild_names = {"Karaftohelix gainesi", "Armadillidium vulgare", "Sebastes nudus", "Physiculus japonicus"}
        isoya_names = {"Physiculus japonicus", "Sebastes nudus"}
        self.assert_taxon_references_resolve(tables, guild_names, isoya_names)

        removed = copy.deepcopy(tables)
        removed["HakodateSpecies.json"] = [
            row for row in removed["HakodateSpecies.json"] if row["name"] != "Sebastes nudus"
        ]
        with self.assertRaises(AssertionError):
            self.assert_taxon_references_resolve(removed, guild_names, isoya_names)

        regrouped = copy.deepcopy(tables)
        for row in regrouped["HakodateSpecies.json"]:
            if row["name"] == "Physiculus japonicus":
                row["group"] = "Actinopterygii"
        with self.assertRaises(AssertionError):
            self.assert_taxon_references_resolve(regrouped, guild_names, isoya_names)

        moved = copy.deepcopy(tables)
        moved["HiroshimaSpecies.json"].extend(
            row for row in moved["HakodateSpecies.json"] if row["name"] == "Sebastes nudus"
        )
        moved["HakodateSpecies.json"] = [
            row for row in moved["HakodateSpecies.json"] if row["name"] != "Sebastes nudus"
        ]
        with self.assertRaises(AssertionError):
            self.assert_taxon_references_resolve(moved, guild_names, isoya_names)

        with self.assertRaises(AssertionError):
            self.assert_taxon_references_resolve(tables, set(), isoya_names)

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
