"""Rebuild the offline 2025 competition index from the OpenIPF bulk ZIP.

Source https://openpowerlifting.gitlab.io/opl-csv/bulk-csv.html (2026-12-25)
Public domain https://gitlab.com/openpowerlifting/opl-data/-/blob/main/LICENSE-DATA
Tested=Yes identifies the category, never an individual drug test.
"""
import csv
import hashlib
import io
import json
import sys
import zipfile
from pathlib import Path

archive = Path(sys.argv[1])
if hashlib.sha256(archive.read_bytes()).hexdigest() != "368e646ff5041f1b5adba867c0b2a7b0a133389e56d048fdb5492d7727eca438":
    sys.exit("Expected the OpenIPF a3d94123 archive")
target = Path(__file__).resolve().parents[1] / "Packages/BioCoachAnalytics/Sources/BioCoachAnalytics/OpenIPF.json"
records = []
# One performance can be listed in multiple divisions. Use names only in memory
# to collapse repeated submissions from the same meet before removing identity.
seen = set()
with zipfile.ZipFile(archive) as source:
    csv_file = next(name for name in source.namelist() if name.endswith("-a3d94123.csv"))
    rows = csv.DictReader(io.TextIOWrapper(source.open(csv_file), encoding="utf-8"))
    for row in rows:
        if not (row["Date"].startswith("2025-") and row["ParentFederation"] == "IPF"
                and row["Event"] == "SBD" and row["Equipment"] == "Raw"
                and row["Sanctioned"] == row["Tested"] == "Yes" and row["Place"].isdigit()
                and row["Sex"] in ("M", "F") and row["Age"].isdigit() and int(row["Age"]) >= 18
                and row["WeightClassKg"] and row["AgeClass"] and row["MeetName"]):
            continue
        amounts = [float(row[key] or 0) for key in
                   ("BodyweightKg", "Best3SquatKg", "Best3BenchKg", "Best3DeadliftKg")]
        if min(amounts) <= 0 or abs(sum(amounts[1:]) - float(row["TotalKg"] or 0)) > 0.01:
            continue
        key = (row["Name"], row["Date"], row["Federation"], row["MeetName"],
               row["Sex"], row["Age"], row["WeightClassKg"], *amounts)
        if key in seen:
            continue
        seen.add(key)
        records.append(dict(date=row["Date"], meet=row["Federation"] + " " + row["MeetName"],
                            sex=row["Sex"], age=int(row["Age"]), band=row["AgeClass"],
                            category=row["WeightClassKg"], weight=amounts[0], squat=amounts[1],
                            bench=amounts[2], deadlift=amounts[3]))
records.sort(key=lambda result: result["date"])
with target.open("w", encoding="utf-8") as output:
    output.write("[\n" + ",\n".join(json.dumps(r, separators=(",", ":")) for r in records) + "\n]\n")
