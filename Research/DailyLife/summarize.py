"""Pair the field.py surveys by map, start date and seed before comparing them."""
import argparse
import csv
import itertools
from pathlib import Path

COLUMNS = (
    "version,north,seed,origin,days,night,nightWork,nightRest,nightGoingHome,daytime,dayWork,"
    "personDays,noContact30,noFish,noAddress,overCapacity,waterBelow10,emptyDuringDay,foodBelow10,"
    "endPopulation,displaced,temporarilyHousedDays,residentsAtReopening,returned,peakDisplaced,"
    "overWithVacancy,overWhileShort,dryFarmDays"
).split(",")


def read(paths):
    rows = {}
    for path in paths:
        with path.open(newline="", encoding="utf-8") as stream:
            reader = csv.DictReader(stream)
            if reader.fieldnames != COLUMNS:
                raise ValueError(f"{path} does not contain a survey header")
            for line, values in enumerate(reader, 2):
                if None in values or None in values.values():
                    raise ValueError(f"Truncated or extra fields in {path}, row {line}")
                row = {k: int(v) for k, v in values.items()}
                key = row["north"], row["origin"], row["seed"]
                if key in rows:
                    raise ValueError(f"Duplicate village {key} in {path}")
                if (min(row.values()) < 0 or row["returned"] > row["residentsAtReopening"]
                        or row["residentsAtReopening"] > row["displaced"]
                        or row["noContact30"] > row["personDays"]
                        or row["noAddress"] + row["overCapacity"] > row["personDays"]
                        or max(row["overWhileShort"], row["overWithVacancy"]) > row["overCapacity"]
                        or max(row["noFish"], row["waterBelow10"], row["emptyDuringDay"],
                               row["foodBelow10"]) > row["days"]
                        or row["peakDisplaced"] > row["displaced"]
                        or row["nightWork"] + row["nightRest"] + row["nightGoingHome"] > row["night"]
                        or row["dayWork"] > row["daytime"]):
                    raise ValueError(f"Impossible counts in {path}, row {line}")
                rows[key] = row
    if len({(r["version"], r["days"]) for r in rows.values()}) != 1:
        raise ValueError("Supply one complete run with one version and observation period")
    days = next(iter(rows.values()))["days"]
    seeds = {365: [81, 13, 37, 5, 10], 1809: [*range(1, 13), 81, 13, 37]}.get(days)
    if not seeds:
        raise ValueError("Unknown observation period")
    expected = set(itertools.product([0, 1], [1797224400, 1781413200], seeds))
    schedules = ("night", "nightWork", "nightRest", "nightGoingHome", "daytime", "dayWork")
    if days == 1809 and any(r[k] for r in rows.values() for k in schedules):
        raise ValueError("The five-year run does not collect hourly observations")
    if set(rows) != expected:
        raise ValueError(f"Missing or unexpected villages {sorted(expected ^ set(rows))}")
    return rows


def totals(rows):
    out = {k: sum(r[k] for r in rows.values()) for k in COLUMNS[4:]}
    out["peakDisplaced"] = max(r["peakDisplaced"] for r in rows.values())
    out["villageWithFishGap"] = sum(r["noFish"] > 0 for r in rows.values())
    out["noAddressOrOver"] = out["noAddress"] + out["overCapacity"]
    for label, base in [("nightWork", "night"), ("nightRest", "night"), ("nightGoingHome", "night"),
                        ("dayWork", "daytime"), ("noContact30", "personDays"),
                        ("returned", "residentsAtReopening"), ("noAddressOrOver", "personDays")]:
        out[label + "Pct"] = f"{100 * out[label] / out[base]:.4f}" if out[base] else "-"
    return out


def compare(old, new):
    if old.keys() != new.keys():
        raise ValueError("The two surveys use different cohorts")
    print("metric,old,new,villages_lower,equal,higher")
    first, second = totals(old), totals(new)
    for key in first:
        if key not in COLUMNS[4:] or key == "peakDisplaced":
            print(f"{key},{first[key]},{second[key]},-,-,-")
            continue
        diffs = [new[k][key] - old[k][key] for k in old]
        print(key, first[key], second[key], sum(d < 0 for d in diffs),
              diffs.count(0), sum(d > 0 for d in diffs), sep=",")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--old", type=Path, nargs="+", required=True)
    parser.add_argument("--new", type=Path, nargs="+", required=True)
    args = parser.parse_args()
    try:
        compare(read(args.old), read(args.new))
    except (ValueError, OSError) as error:
        parser.error(str(error))
