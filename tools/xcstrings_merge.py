#!/usr/bin/env python3
"""
Add newly introduced UI strings — with their translations — to a String Catalog
from the command line, the way Xcode's editor would on its next build.

Why this exists: `xcodebuild` never writes extracted strings back into
`Localizable.xcstrings` (only the Xcode IDE does), so strings added by a
headless/agent session silently ship English-only and then trip
`StringCatalogCoverageTests` once Xcode syncs them. This script closes that gap.

How it works
  1. The Swift compiler emits a `.stringsdata` file per source file (because
     SWIFT_EMIT_LOC_STRINGS = YES). After a normal `xcodebuild build`, those
     live under <derived-data>/Build/Intermediates.noindex/.
  2. `xcrun xcstringstool sync` merges them into a *temporary copy* of the
     catalog, which tells us exactly which keys are new (and carries over each
     key's comment and positional-argument English value).
  3. Translations from a JSON file are merged onto those new keys, and the real
     catalog is rewritten in Xcode's own formatting so the diff stays minimal.

Usage
  tools/xcstrings_merge.py list  --derived-data DD [--target Politica] [--catalog PATH]
      Print the new keys (and their English values) as a JSON skeleton to fill in.

  tools/xcstrings_merge.py apply --derived-data DD translations.json [--allow-missing]
      Merge. translations.json maps each key to {locale: value, ...}; a key may
      instead map to {"shouldTranslate": false} to exempt it (debug-only text),
      or carry "manual": true to add a key that is only ever looked up
      dynamically and so never shows up in the build's .stringsdata.
      Fails, changing nothing, if any new key lacks a shipped locale.

  tools/xcstrings_merge.py fill translations.json
      Add/overwrite translations for keys that are *already* in the catalog
      (e.g. back-filling gaps) without consulting any build products.

Placeholders: keys with two or more arguments use positional specifiers in
values (%1$@, %2$lld …) — copy them from the English value `list` prints.
"""

import argparse
import json
import locale
import pathlib
import shutil
import subprocess
import sys
import tempfile

REPO = pathlib.Path(__file__).resolve().parent.parent
DEFAULT_CATALOG = REPO / "EagleEye" / "Localizable.xcstrings"
# Keep in step with `StringCatalogCoverageTests.shippedLocales`.
SHIPPED_LOCALES = ["de", "es", "fr", "fr-CA", "nb", "nl", "pt-BR", "sv"]


def load(path):
    return json.loads(pathlib.Path(path).read_text(encoding="utf-8"))


def dump(catalog, path):
    """Write in the exact shape Xcode does: 2-space indent, ' : ' separators,
    and empty objects spread over three lines."""
    text = json.dumps(catalog, indent=2, ensure_ascii=False, separators=(",", " : "))
    lines = []
    for line in text.split("\n"):
        if line.endswith(": {}") or line.endswith(": {},"):
            indent = line[: len(line) - len(line.lstrip())]
            tail = "}," if line.endswith(",") else "}"
            lines += [line[: line.rindex("{") + 1], "", indent + tail]
        else:
            lines.append(line)
    pathlib.Path(path).write_text("\n".join(lines), encoding="utf-8")


def synced_new_entries(catalog_path, derived_data, target):
    """Entries `xcstringstool sync` would add, keyed by string key."""
    build_dir = pathlib.Path(derived_data) / "Build" / "Intermediates.noindex"
    stringsdata = [
        p for p in build_dir.rglob("*.stringsdata")
        if f"{target}.build" in p.parts
    ]
    if not stringsdata:
        sys.exit(f"No .stringsdata for target '{target}' under {build_dir} — build first.")

    with tempfile.TemporaryDirectory() as tmp:
        # The tool matches tables by file name, so the copy must keep its name.
        copy = pathlib.Path(tmp) / pathlib.Path(catalog_path).name
        shutil.copy(catalog_path, copy)
        command = ["xcrun", "xcstringstool", "sync", str(copy), "--skip-marking-strings-stale"]
        for path in stringsdata:
            command += ["--stringsdata", str(path)]
        subprocess.run(command, check=True, capture_output=True)
        synced = load(copy)["strings"]

    existing = load(catalog_path)["strings"]
    return {key: entry for key, entry in synced.items() if key not in existing}


def sort_key(text):
    # Xcode orders keys with a case-insensitive, locale-aware comparison.
    return (locale.strxfrm(text.casefold()), text)


def insert_sorted(strings, additions):
    """Slot each new key in before the first existing key that sorts after it.
    Existing keys are never reordered — Xcode's exact collation of punctuation
    differs slightly from ours, and re-sorting would churn the whole file."""
    ordered = list(strings.items())
    for key in sorted(additions, key=sort_key):
        index = next(
            (i for i, (existing, _) in enumerate(ordered) if sort_key(existing) > sort_key(key)),
            len(ordered),
        )
        ordered.insert(index, (key, additions[key]))
    return dict(ordered)


def unit(value):
    return {"stringUnit": {"state": "translated", "value": value}}


def command_list(args):
    new_entries = synced_new_entries(args.catalog, args.derived_data, args.target)
    skeleton = {}
    for key, entry in new_entries.items():
        english = entry.get("localizations", {}).get("en", {}).get("stringUnit", {}).get("value", key)
        skeleton[key] = {"_en": english, "_comment": entry.get("comment", ""), **{loc: "" for loc in SHIPPED_LOCALES}}
    json.dump(skeleton, sys.stdout, ensure_ascii=False, indent=2)
    print(f"\n{len(skeleton)} new key(s).", file=sys.stderr)


def command_apply(args):
    translations = load(args.translations)
    new_entries = synced_new_entries(args.catalog, args.derived_data, args.target)

    problems = []
    additions = {}
    for key, entry in new_entries.items():
        provided = translations.get(key)
        if provided is None:
            if not args.allow_missing:
                problems.append(f"no translations supplied for new key: {key!r}")
            continue
        if provided.get("shouldTranslate") is False:
            additions[key] = {**entry, "shouldTranslate": False}
            continue
        missing = [loc for loc in SHIPPED_LOCALES if not provided.get(loc)]
        if missing:
            problems.append(f"{key!r} is missing {', '.join(missing)}")
            continue
        localizations = dict(entry.get("localizations", {}))
        for loc in SHIPPED_LOCALES:
            localizations[loc] = unit(provided[loc])
        additions[key] = {**entry, "localizations": dict(sorted(localizations.items()))}

    # Keys looked up dynamically (`String(localized: String.LocalizationValue(x))`)
    # never appear in .stringsdata; {"manual": true, ...} adds them anyway.
    existing = load(args.catalog)["strings"]
    for key, provided in translations.items():
        if key in new_entries or key in existing or not provided.get("manual"):
            continue
        missing = [loc for loc in SHIPPED_LOCALES if not provided.get(loc)]
        if missing:
            problems.append(f"{key!r} is missing {', '.join(missing)}")
            continue
        entry = {"extractionState": "manual", "localizations": {loc: unit(provided[loc]) for loc in SHIPPED_LOCALES}}
        if provided.get("comment"):
            entry = {"comment": provided["comment"], **entry}
        additions[key] = entry

    unknown = [k for k in translations if k not in new_entries and k not in additions]
    if unknown:
        print(f"note: {len(unknown)} supplied key(s) aren't new and were ignored "
              f"(use `fill` for existing keys): {unknown[:5]}", file=sys.stderr)
    if problems:
        sys.exit("Nothing written:\n  " + "\n  ".join(problems))

    catalog = load(args.catalog)
    catalog["strings"] = insert_sorted(catalog["strings"], additions)
    dump(catalog, args.catalog)
    print(f"Added {len(additions)} key(s) to {args.catalog}.")


def command_fill(args):
    translations = load(args.translations)
    catalog = load(args.catalog)
    strings = catalog["strings"]
    missing_keys = [k for k in translations if k not in strings]
    if missing_keys:
        sys.exit(f"Not in catalog (use `apply`): {missing_keys}")
    for key, provided in translations.items():
        entry = strings[key]
        localizations = dict(entry.get("localizations", {}))
        for loc in SHIPPED_LOCALES:
            if provided.get(loc):
                localizations[loc] = unit(provided[loc])
        entry["localizations"] = dict(sorted(localizations.items()))
    dump(catalog, args.catalog)
    print(f"Filled {len(translations)} key(s) in {args.catalog}.")


def main():
    try:
        locale.setlocale(locale.LC_COLLATE, "en_US.UTF-8")
    except locale.Error:
        pass

    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    sub = parser.add_subparsers(dest="command", required=True)
    for name in ("list", "apply", "fill"):
        p = sub.add_parser(name)
        p.add_argument("--catalog", default=str(DEFAULT_CATALOG))
        if name != "fill":
            p.add_argument("--derived-data", required=True)
            p.add_argument("--target", default="Politica")
        if name != "list":
            p.add_argument("translations")
        if name == "apply":
            p.add_argument("--allow-missing", action="store_true")
    args = parser.parse_args()
    {"list": command_list, "apply": command_apply, "fill": command_fill}[args.command](args)


if __name__ == "__main__":
    main()
