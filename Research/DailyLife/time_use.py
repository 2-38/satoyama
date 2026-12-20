"""Compare the Swift quarter-hour anchors to two local SBJ time-use workbooks.

Use the original XLSX files for 2021, tables 1-1 and 22-3 in that order.
The only output is the national age-by-weekday anchors and a parity check.
"""
import argparse
import re
import xml.etree.ElementTree as ET
from decimal import Decimal
from pathlib import Path
from zipfile import ZipFile

NS = "{http://schemas.openxmlformats.org/spreadsheetml/2006/main}"
PERCENTILES = (10, 25, 50, 75, 90)


def rows(path):
    with ZipFile(path) as book:
        texts = ["".join(node.itertext()) for node in ET.fromstring(book.read("xl/sharedStrings.xml"))]
        with book.open("xl/worksheets/sheet1.xml") as stream:
            for _, row in ET.iterparse(stream):
                if row.tag != NS + "row":
                    continue
                record = {}
                for cell in row.findall(NS + "c"):
                    value = cell.findtext(NS + "v", "")
                    column = cell.get("r").rstrip("0123456789")
                    record[column] = texts[int(value)] if cell.get("t") == "s" else value
                yield int(row.get("r")), record
                row.clear()


def extract(path, evening):
    bins = []
    distribution = {}
    base = (19 if evening else 3) * 4 + 3
    for i, row in rows(path):
        if i == 7:
            if row["G"] != ("1_就寝" if evening else "1_起床"):
                raise ValueError(f"unexpected activity in {path}")
            for col, heading in row.items():
                if not re.fullmatch(r"\d+_-?\d+:\d+-?", heading):
                    continue
                clock = heading.split("_")[1].strip("-")
                hours, minutes = map(int, clock.split(":"))
                if hours * 60 + minutes != (base + len(bins)) * 15 % 1440:
                    raise ValueError(f"unexpected interval {heading}")
                bins.append(col)
            if len(bins) != (34 if evening else 42):
                raise ValueError(f"incomplete header in {path}")
        if i < 10 or row.get("B") != "00_全国" or row.get("C") != "0_総数" or row.get("D") != "0_総数":
            continue
        if not re.match(r"\d+_", row["E"]):  # Exclude overlapping age subtotals.
            continue
        day, age = int(row["A"].split("_")[0]), int(row["E"].split("_")[0])
        if day not in range(1, 4) or age not in range(1, 17):
            continue
        acc, anchors = Decimal(0), []
        for j, col in enumerate(bins):
            value = row[col]
            # Percentages are published to 0.01. XLSX stores 4.10 as
            # 4.0999999999999996 in one row exactly at a quartile.
            measured = Decimal(0 if value == "-" else value)
            published = measured.quantize(Decimal("0.01"))
            if abs(measured - published) > Decimal("0.000001"):
                raise ValueError(f"unexpected precision at row {i}, column {col}")
            acc += published
            while len(anchors) < len(PERCENTILES) and acc >= PERCENTILES[len(anchors)]:
                anchors.append(base + j)
        if not 99 <= acc <= 101 or (age, day) in distribution:
            raise ValueError(f"unexpected national distribution at row {i}")
        distribution[age, day] = anchors
        if len(distribution) == 48:
            break
    if len(distribution) != 48:
        raise ValueError(f"expected 48 groups in {path}")
    return distribution


def main():
    args = argparse.ArgumentParser(description=__doc__)
    args.add_argument("waking", type=Path)
    args.add_argument("bedtime", type=Path)
    files = args.parse_args()
    groups = [extract(files.waking, False), extract(files.bedtime, True)]
    source = Path(__file__).resolve().parents[2] / "Sources" / "DailyRhythm.swift"
    text = source.read_text(encoding="utf-8").split("let quarterHours:", 1)[1].split("\n    ]", 1)[0]
    actual = [[int(n) for n in line.split(",")] for line in re.findall(r"\[([\d, ]+)\]", text)]
    expected = [[q for group in groups for day in range(1, 4) for q in group[age, day]]
                for age in range(1, 17)]
    for k, row in enumerate(expected):
        print((k + 2) * 5, *row)
    if actual != expected:
        for age, (found, wanted) in enumerate(zip(actual, expected)):
            for k, (have, want) in enumerate(zip(found, wanted)):
                if have != want:
                    print(f"age {(age + 2) * 5}, column {k}, Swift {have}, derived {want}")
        raise SystemExit("DailyRhythm.quarterHours differs from the source distributions")
    print("480 anchors match")


if __name__ == "__main__":
    main()
