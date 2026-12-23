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
    def parse_guild_taxa(source: str) -> dict[str, set[str]]:
        """Map taxon names special-cased in Taxon.guild to the groups of their `case`.

        Handles `name == "X" || name == "Y"` comparisons and `["X", "Y"].contains(name)`
        lists on a `case "Group", ...:` line; names are taken verbatim from the quotes.
        """
        refs: dict[str, set[str]] = {}
        for line in source.splitlines():
            match = re.match(r'\s*case\s+((?:"[^"]*"\s*,\s*)*"[^"]*")\s*:\s*return\s+(.*)', line)
            if not match:
                continue
            groups = set(re.findall(r'"([^"]*)"', match.group(1)))
            expression = match.group(2)
            names = re.findall(r'\bname\s*==\s*"([^"]*)"', expression)
            for listing in re.findall(r'\[((?:\s*"[^"]*"\s*,?)+)\s*\]\s*\.contains\(\s*name\s*\)', expression):
                names.extend(re.findall(r'"([^"]*)"', listing))
            for name in names:
                refs.setdefault(name, set()).update(groups)
        return refs

    @staticmethod
    def parse_isoya_taxa(source: str) -> set[str]:
        names: set[str] = set()
        for match in re.finditer(r'var taxon:String\s*\{([^\n]*)\}', source):
            names.update(re.findall(r'"([^"]*)"', match.group(1)))
        return names

    def assert_taxon_references_resolve(
        self,
        tables: dict[str, list[dict]],
        guild_refs: dict[str, set[str]],
        isoya_names: set[str],
    ) -> None:
        self.assertGreaterEqual(len(guild_refs), 4, f"expected at least 4 guild-specific taxa in Community.swift, got {sorted(guild_refs)}")
        self.assertGreaterEqual(len(isoya_names), 2, f"expected at least 2 Isoya taxa in BayFish.swift, got {sorted(isoya_names)}")
        known = {row["name"] for rows in tables.values() for row in rows}
        for name in sorted(set(guild_refs) | isoya_names):
            self.assertTrue(name in known, f"{name} is named in Sources/ but missing from every regional species table")
        # Taxon.guild only reaches a name comparison through its own case line, and
        # the app reads each region's row separately, so check every row per table.
        for filename, rows in tables.items():
            for row in rows:
                allowed = guild_refs.get(row["name"])
                if allowed is not None:
                    self.assertIn(
                        row["group"],
                        allowed,
                        f"{filename}: {row['name']} has group {row['group']!r}; its Taxon.guild special case needs one of {sorted(allowed)}",
                    )
        # Isoya.visible looks the taxon up in w.community.taxa for the coastal
        # (Hakodate) village and silently hides the fish when it is absent.
        north = {row["name"] for row in tables["HakodateSpecies.json"]}
        for name in sorted(isoya_names):
            self.assertTrue(name in north, f"Isoya taxon {name} must be in HakodateSpecies.json")

    def load_species_tables(self) -> dict[str, list[dict]]:
        return {
            filename: self.load_asset(filename)
            for filename in ("HiroshimaSpecies.json", "HakodateSpecies.json")
        }

    def test_species_named_in_swift_sources_exist_in_regional_tables(self) -> None:
        guild_refs = self.parse_guild_taxa((SOURCES_DIR / "Community.swift").read_text(encoding="utf-8"))
        isoya_names = self.parse_isoya_taxa((SOURCES_DIR / "BayFish.swift").read_text(encoding="utf-8"))
        self.assertEqual(
            {name: sorted(groups) for name, groups in guild_refs.items() if name in {"Karaftohelix gainesi", "Sebastes nudus"}},
            {
                "Karaftohelix gainesi": ["Cephalopoda", "Elasmobranchii", "Gastropoda", "Malacostraca", "Staurozoa"],
                "Sebastes nudus": ["unclassified"],
            },
        )
        self.assert_taxon_references_resolve(self.load_species_tables(), guild_refs, isoya_names)

    def test_swift_taxon_extraction_keeps_unusual_names_and_comparison_spacing(self) -> None:
        source = (
            'case "Gastropoda","Staurozoa":return name == "Missing species" || name=="Foo bar-baz"'
            ' || name=="Sebastes nudus sp." ? 6:5\n'
            '        case "unclassified":return [ "Alpha beta" , "Gamma delta"].contains( name ) ? 5:3\n'
            '        case "Mammalia":return 7\n'
        )
        self.assertEqual(
            self.parse_guild_taxa(source),
            {
                "Missing species": {"Gastropoda", "Staurozoa"},
                "Foo bar-baz": {"Gastropoda", "Staurozoa"},
                "Sebastes nudus sp.": {"Gastropoda", "Staurozoa"},
                "Alpha beta": {"unclassified"},
                "Gamma delta": {"unclassified"},
            },
        )
        self.assertEqual(
            self.parse_isoya_taxa('var taxon:String {self == .morid ? "Physiculus japonicus":"Sebastes nudus sp."}'),
            {"Physiculus japonicus", "Sebastes nudus sp."},
        )

    def test_taxon_reference_contract_rejects_missing_or_unreachable_taxa(self) -> None:
        tables = self.load_species_tables()
        guild_refs = self.parse_guild_taxa((SOURCES_DIR / "Community.swift").read_text(encoding="utf-8"))
        isoya_names = {"Physiculus japonicus", "Sebastes nudus"}
        self.assert_taxon_references_resolve(tables, guild_refs, isoya_names)

        def rejects(mutated: dict[str, list[dict]], refs: dict[str, set[str]] = guild_refs, isoya: set[str] = isoya_names) -> None:
            with self.assertRaises(AssertionError):
                self.assert_taxon_references_resolve(mutated, refs, isoya)

        removed = copy.deepcopy(tables)
        removed["HakodateSpecies.json"] = [
            row for row in removed["HakodateSpecies.json"] if row["name"] != "Sebastes nudus"
        ]
        rejects(removed)

        for name, bad_group in (
            ("Physiculus japonicus", "Actinopterygii"),  # outside every special branch
            ("Karaftohelix gainesi", "unclassified"),  # another special branch's group
            ("Sebastes nudus", "Gastropoda"),  # another special branch's group
        ):
            with self.subTest(name=name, group=bad_group):
                regrouped = copy.deepcopy(tables)
                for row in regrouped["HakodateSpecies.json"]:
                    if row["name"] == name:
                        row["group"] = bad_group
                rejects(regrouped)

        # A healthy row in one region must not hide a broken row for the same name in another.
        shadowed = copy.deepcopy(tables)
        good = next(row for row in shadowed["HiroshimaSpecies.json"] if row["name"] == "Armadillidium vulgare")
        shadowed["HakodateSpecies.json"].append(dict(good))
        broken = next(row for row in shadowed["HiroshimaSpecies.json"] if row["name"] == "Armadillidium vulgare")
        broken["group"] = "Aves"
        rejects(shadowed)

        moved = copy.deepcopy(tables)
        moved["HiroshimaSpecies.json"].extend(
            row for row in moved["HakodateSpecies.json"] if row["name"] == "Sebastes nudus"
        )
        moved["HakodateSpecies.json"] = [
            row for row in moved["HakodateSpecies.json"] if row["name"] != "Sebastes nudus"
        ]
        rejects(moved)

        rejects(tables, {})
        # Unregistered names with unusual spellings added to the source must be rejected.
        for extra in ("Sebastes nudus sp.", "Foo bar-baz", "Missing species"):
            with self.subTest(extra=extra):
                rejects(tables, {**guild_refs, extra: {"Gastropoda"}})
                rejects(tables, guild_refs, isoya_names | {extra})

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
