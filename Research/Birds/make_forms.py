"""Derive scale inputs only from *recorded* Aves on two shipped sites.

Run with Python 3.10+, openpyxl 3.1.5 and the files named in README.
No network access, location records, illustrations or generated bird meshes.
"""
from collections import Counter
import argparse, hashlib, json, math
from pathlib import Path
from openpyxl import load_workbook

BAYS = ("Hiroshima", "Hakodate")
AVONET_SHA = "eb645e83dddb40f1654a3e8d721998dbca76eff540231b7b809267c1e96f8d3e"
JP_SHA = "893495f9f7429fb7e4152f6c87b8227266de1eda8a5f76113b687b3bb1552e0e"
# Split/lumped concepts cannot be resolved from a binomial alone.
UNRESOLVED = {
    "Anas poecilorhyncha": "No exact Japanese checklist species. Never replace with A. zonorhyncha.",
    "Emberiza personata": "No exact eBird row. Do not copy E. spodocephala.",
    "Emberiza spodocephala": "Concept differs with respect to E. personata.",
    "Larus argentatus": "No exact Japanese checklist species. Never replace with L. vegae.",
    "Larus vegae": "No exact eBird summary. Do not copy L. argentatus.",
    "Parus cinereus": "The eBird table separates P. minor. Cannot treat P. cinereus as a local P. minor.",
}

def load(path):
    return json.loads(path.read_text(encoding="utf8"))

def output(path, entries):
    text = json.dumps(entries, sort_keys=True, indent=2, ensure_ascii=False, allow_nan=False) + "\n"
    path.write_text(text, encoding="utf8")
    print(path.name, len(entries), hashlib.sha256(text.encode()).hexdigest())

def checked(path, digest):
    if hashlib.sha256(path.read_bytes()).hexdigest() != digest:
        raise ValueError(f"Unexpected content for {path.name}. Recheck taxonomy and provenance before updating.")
    return load_workbook(path, read_only=True, data_only=True)

def names(workbook, targets):
    result = {}
    for r in workbook["リスト"].values:
        if r[2] != "種" or r[5].strip() not in targets:
            continue
        key = r[5].strip()
        # Example: the same name for Z. japonicus in Parts A and B.
        if key in result and result[key] != r[7].strip():
            raise ValueError(f"Conflicting names for {key}")
        result[key] = r[7].strip()
    workbook.close()
    return result

def measurements(workbook, targets):
    data = {}
    rows = workbook["AVONET2_eBird"].values
    header = next(rows)
    i = header.index("Species2")
    for values in rows:
        key = values[i]
        if key not in targets:
            continue
        if key in data:
            raise ValueError(f"Repeated eBird taxon {key}")
        data[key] = dict(zip(header, values))
    workbook.close()
    return data

def limits(record, field):
    value = record.get(field)
    if value is None:
        return None, None
    pair = value if isinstance(value, list) else [value, value]
    if len(pair) != 2 or not all(isinstance(t, (int, float)) and t > 0 and math.isfinite(t) for t in pair) or pair[0] > pair[1]:
        raise ValueError(field)
    return (pair[0]+pair[1])/2, pair

def get_species(assets):
    names = {}
    for site in BAYS:
        for entry in load(assets / (site + "Species.json")):
            if entry["group"] != "Aves":
                continue
            n = entry["name"]
            item = names.setdefault(n, {"colID": entry["id"], "sites": []})
            if item["colID"] != entry["id"] or site in item["sites"]:
                raise ValueError(f"Ambiguous site or checklist ID for {n}")
            item["sites"].append(site)
    if len({entry["colID"] for entry in names.values()}) != len(names):
        raise ValueError("Species keys must be unique")
    return names

def build(assets, avonet, checklist, base, dest):
    records = get_species(assets)
    keep = records.keys() - UNRESOLVED.keys()
    jp = names(checked(checklist, JP_SHA), keep)
    eb = measurements(checked(avonet, AVONET_SHA), keep)
    design = load(base)
    if not design.keys() <= keep:
        raise ValueError(f"Unexpected entries in length table {design.keys() - keep}")
    data, excluded = {}, {}
    for key, info in records.items():
        if key in UNRESOLVED:
            excluded[key] = dict(**info, reason=UNRESOLVED[key])
            continue
        if key not in eb or key not in jp:
            raise ValueError(f"Check species match manually for {key}")
        row = eb[key]
        inferred = row["Traits.inferred"]
        if row["Inference"] != "NO" and (key, inferred) != ("Corvus corone", "Beak Nares"):
            raise ValueError(f"Verify inferred measurements {key}")
        d = design.get(key, {})
        length, lr = limits(d, "total")
        span, sr = limits(d, "span")
        result = {
            **info, "ja": jp[key], "avibase": row["Avibase.ID2"],
            "specimens": row["Total.individuals"], "complete": row["Complete.measures"],
            "culmenMM": row["Beak.Length_Culmen"], "naresMM": None if inferred == "Beak Nares" else row["Beak.Length_Nares"],
            "billWidthMM": row["Beak.Width"], "billDepthMM": row["Beak.Depth"],
            "tarsusMM": row["Tarsus.Length"], "wingMM": row["Wing.Length"],
            "tailMM": row["Tail.Length"], "kippMM": row["Kipps.Distance"],
            "lengthMM": length, "spanMM": span, "lengthBoundsMM": lr, "spanBoundsMM": sr,
            "sexLengthMFMM": d.get("mf"), "sexSpanMFMM": d.get("smf"), "lengthSource": d.get("url"),
        }
        for field, value in result.items():
            if field.endswith("MM") and value is not None and not isinstance(value, list):
                if not isinstance(value, (int, float)) or not 0 < value < 5000 or not math.isfinite(value):
                    raise ValueError((key, field))
        if result["specimens"] < 1 or not 0 <= result["complete"] <= result["specimens"]:
            raise ValueError(key)
        if (d.get("mf") and sorted(d["mf"]) != lr) or (d.get("smf") and sorted(d["smf"]) != sr):
            raise ValueError("Sex-specific range mismatch")
        if length and length <= result["tailMM"]+result["culmenMM"]:
            raise ValueError("Impossible axial lengths for "+key)
        if span and not 2 * result["wingMM"] < span:
            raise ValueError("Check full spread vs folded wing "+key)
        data[key] = result
    if data.keys() | excluded.keys() != records.keys() or data.keys() & excluded.keys():
        raise ValueError("Non-exhaustive result")
    dest.mkdir(exist_ok=True)
    output(dest / "BirdForm.json", data)
    output(dest / "Excluded.json", excluded)
    print("Lengths", sum(v["lengthMM"] is not None for v in data.values()), "spans", sum(v["spanMM"] is not None for v in data.values()))
    print("Recorded", Counter(site for e in records.values() for site in e["sites"]))
    print("Matched", Counter(site for e in data.values() for site in e["sites"]))

if __name__ == "__main__":
    cli = argparse.ArgumentParser()
    cli.add_argument("assets", type=Path)
    cli.add_argument("avonet", type=Path)
    cli.add_argument("checklist", type=Path)
    cli.add_argument("output", type=Path)
    args = cli.parse_args()
    build(args.assets, args.avonet, args.checklist, Path(__file__).with_name("proportions.json"), args.output)
