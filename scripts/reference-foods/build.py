#!/usr/bin/env python3
"""Builds the offline food table from ANSES-Ciqual 2025 (CC BY 4.0).

Download "Table Ciqual 2025_ENG_2025_11_03.xlsx" from https://doi.org/10.5281/zenodo.17550133, then:
    python3 -I scripts/reference-foods/build.py <file.xlsx>

names.tsv adds Polish and Ukrainian names, and piece weights from USDA FoodData Central (public domain).
Traces count as 0. "< x" counts as half of x for protein, carbohydrates and fat, and as unknown for the rest.
Foods without energy, protein, carbohydrates or fat are left out. A few foods list iron and copper in grams
by mistake (onion has 0.00019 mg of iron), so implausibly small amounts count as unknown.
"""
from __future__ import annotations

import re
import sys
import zipfile
import xml.etree.ElementTree as ET
from pathlib import Path

HERE = Path(__file__).resolve().parent
OUTPUT = HERE.parents[1] / "Packages/SpindleSync/Sources/SpindleSync/Resources/reference-foods.tsv"
SHEET = "{http://schemas.openxmlformats.org/spreadsheetml/2006/main}"
MAIN = [
    "Energy, Regulation EU No 1169 2011 (kcal 100g)", "Protein (g 100g)",
    "Carbohydrate (g 100g)", "Fat (g 100g)",
]
NUTRIENTS = {
    "sugars": "Sugars (g 100g)", "saturates": "FA saturated (g 100g)", "monounsaturates": "FA mono (g 100g)",
    "polyunsaturates": "FA poly (g 100g)", "fiber": "Fibres (g 100g)", "salt": "Salt (g 100g)",
    "cholesterol": "Cholesterol (mg 100g)",
    "vitaminA": "Vitamin A activity, retinol equivalent (µg 100mg)",
    "vitaminB1": "Vitamin B1 or Thiamin (mg 100g)", "vitaminB2": "Vitamin B2 or Riboflavin (mg 100g)",
    "vitaminB3": "Vitamin B3 or Niacin (mg 100g)", "vitaminB5": "Vitamin B5 or Pantothenic acid (mg 100g)",
    "vitaminB6": "Vitamin B6 (mg 100g)", "folate": "Vitamin B9 or total folates (µg 100g)",
    "vitaminB12": "Vitamin B12 (µg 100g)", "vitaminC": "Vitamin C (mg 100g)",
    "vitaminD": "Vitamin D (µg 100g)", "vitaminE": "Vitamin E (mg 100g)",
    "vitaminK": "Vitamin K1 (µg 100g)",
    "calcium": "Calcium (mg 100g)", "copper": "Copper (mg 100g)", "iodine": "Iodine (µg 100g)",
    "iron": "Iron (mg 100g)", "magnesium": "Magnesium (mg 100g)", "phosphorus": "Phosphorus (mg 100g)",
    "potassium": "Potassium (mg 100g)", "selenium": "Selenium (µg 100g)", "zinc": "Zinc (mg 100g)",
}
SMALLEST_PLAUSIBLE = {"iron": 0.005, "copper": 0.001}


def read_rows(path: str) -> list[dict[str, str]]:
    with zipfile.ZipFile(path) as book:
        shared = [
            "".join(text.text or "" for text in item.iter(f"{SHEET}t"))
            for item in ET.fromstring(book.read("xl/sharedStrings.xml"))
        ]
        sheet = ET.fromstring(book.read("xl/worksheets/sheet1.xml"))
    rows = []
    for row in sheet.iter(f"{SHEET}row"):
        cells = {}
        for cell in row:
            value = cell.find(f"{SHEET}v")
            if value is not None:
                text = shared[int(value.text)] if cell.get("t") == "s" else value.text
                cells[re.match("[A-Z]+", cell.get("r")).group()] = " ".join(text.split())
        rows.append(cells)
    return rows


def number(text: str) -> float | None:
    text = text.replace(",", ".").strip()
    if text == "traces":
        return 0
    try:
        return float(text)
    except ValueError:
        return None


def main_number(text: str) -> float | None:
    limit = number(text.lstrip("< "))
    return limit / 2 if limit is not None and text.startswith("<") else limit


def nutrient(name: str, text: str) -> float | None:
    value = number(text)
    return None if value and value < SMALLEST_PLAUSIBLE.get(name, 0) else value


def main() -> None:
    header, *rows = read_rows(sys.argv[1])
    column = {title: letter for letter, title in header.items()}
    names = {}
    for line in (HERE / "names.tsv").read_text(encoding="utf-8").splitlines():
        code, polish, ukrainian, *portions = line.split("\t")
        names[code] = (f"{polish}, {ukrainian}", portions[0] if portions else "")

    lines = ["\t".join(["code", "name", "other names", "portions", "kcal protein carbs fat " + " ".join(NUTRIENTS)])]
    found = set()
    for row in rows:
        code = row.get(column["alim_code"], "")
        values = [main_number(row.get(column[title], "")) for title in MAIN]
        if not code or None in values:
            continue
        found.add(code)
        values += [nutrient(name, row.get(column[title], "")) for name, title in NUTRIENTS.items()]
        numbers = " ".join("-" if value is None else f"{value:.6g}" for value in values)
        other, portions = names.get(code, ("", ""))
        lines.append("\t".join([code, row[column["alim_nom_eng"]], other, portions, numbers]))
    missing = names.keys() - found
    if missing:
        sys.exit(f"names.tsv has foods the table lacks: {sorted(missing)}")
    OUTPUT.parent.mkdir(exist_ok=True)
    OUTPUT.write_text("\n".join(lines) + "\n", encoding="utf-8")
    print(f"Wrote {len(lines) - 1} foods to {OUTPUT.name}")


if __name__ == "__main__":
    main()
