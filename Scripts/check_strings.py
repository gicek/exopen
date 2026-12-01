#!/usr/bin/env python3
"""Checks the string catalogs against the strings the compiler extracted from the code.

Run after a Debug build (make check does both). Fails when a string in the code has no entry in its
target's catalog, or an entry has no zh-Hans translation (unless marked "Don't translate"). Lists
catalog entries the code no longer uses, without failing.

    Scripts/check_strings.py [derived-data-path]
"""
import glob
import json
import sys
from pathlib import Path

root = Path(__file__).resolve().parent.parent
derived = Path(sys.argv[1]) if len(sys.argv) > 1 else root / "build/DerivedData"
intermediates = derived / "Build/Intermediates.noindex/Exopen.build/Debug"
targets = {
    "Exopen": root / "Exopen/Resources/Localizable.xcstrings",
    "ExopenFinderExtension": root / "FinderExtension/Localizable.xcstrings",
}
languages = ["zh-Hans"]

failed = False
for target, catalog_path in targets.items():
    files = glob.glob(str(intermediates / f"{target}.build/**/*.stringsdata"), recursive=True)
    if not files:
        sys.exit(f"error: no extracted strings for {target}; build the Debug app first (make build)")
    used = set()
    for file in files:
        for entries in json.load(open(file)).get("tables", {}).values():
            used.update(entry["key"] for entry in entries)

    catalog = json.load(open(catalog_path))["strings"]
    for key in sorted(used):
        entry = catalog.get(key)
        if entry is None:
            print(f"error: {target}: {key!r} is missing from {catalog_path.relative_to(root)}")
            failed = True
        elif entry.get("shouldTranslate") is not False:
            for language in languages:
                unit = entry.get("localizations", {}).get(language, {}).get("stringUnit", {})
                if unit.get("state") != "translated":
                    print(f"error: {target}: {key!r} has no {language} translation")
                    failed = True
    for key in sorted(set(catalog) - used):
        print(f"warning: {target}: {key!r} is no longer used")

if failed:
    sys.exit(1)
print("==> String catalogs are complete")
