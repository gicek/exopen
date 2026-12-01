#!/usr/bin/env python3
"""Checks the string catalogs against the strings the compiler extracted from the code.

Run after a Debug build (make check does both). Fails when a string in the code has no entry in its
target's catalog, an entry lacks a translation into one of the languages in Scripts/languages.py
(unless marked "Don't translate"), or a catalog isn't written the way Xcode writes it. Lists catalog entries the code no
longer uses, without failing.

    Scripts/check_strings.py [--fix] [derived-data-path]

--fix rewrites the catalogs in Xcode's format first, so that a catalog edited by a script and then
opened in Xcode doesn't turn into a diff of the whole file.
"""
import glob
import json
import sys
from pathlib import Path

sys.dont_write_bytecode = True
root = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(root / "Scripts"))
from languages import LANGUAGES as languages  # noqa: E402

args = sys.argv[1:]
fix = "--fix" in args
args = [arg for arg in args if arg != "--fix"]
derived = Path(args[0]) if args else root / "build/DerivedData"
intermediates = derived / "Build/Intermediates.noindex/Exopen.build/Debug"
targets = {
    "Exopen": root / "Exopen/Resources/Localizable.xcstrings",
    "ExopenFinderExtension": root / "FinderExtension/Localizable.xcstrings",
}
catalogs = [*targets.values(), root / "Exopen/Resources/InfoPlist.xcstrings"]


def xcode_json(value, level=0):
    """JSON as Xcode writes a string catalog: keys sorted, two-space indent, `"key" : value`, an empty
    object as `{`, a blank line and `}`, and no newline at the end. Checked byte for byte against the
    output of `xcrun xcstringstool sync`."""
    pad = "  " * level
    if isinstance(value, dict):
        if not value:
            return "{\n\n" + pad + "}"
        items = [f"{pad}  {json.dumps(key, ensure_ascii=False)} : {xcode_json(item, level + 1)}"
                 for key, item in sorted(value.items())]
        return "{\n" + ",\n".join(items) + "\n" + pad + "}"
    if isinstance(value, list):
        if not value:
            return "[\n\n" + pad + "]"
        return "[\n" + ",\n".join(pad + "  " + xcode_json(item, level + 1) for item in value) + "\n" + pad + "]"
    return json.dumps(value, ensure_ascii=False)


failed = False
for catalog_path in catalogs:
    text = catalog_path.read_text(encoding="utf-8")
    formatted = xcode_json(json.loads(text))
    if text == formatted:
        continue
    name = catalog_path.relative_to(root)
    if fix:
        catalog_path.write_text(formatted, encoding="utf-8")
        print(f"==> Rewrote {name} in Xcode's format")
    else:
        print(f"error: {name} isn't in Xcode's format; run Scripts/check_strings.py --fix")
        failed = True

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
