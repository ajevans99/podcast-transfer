#!/bin/bash
# Verify the actual distributable app contains all localized string tables.
set -euo pipefail

app_path="${1:?Usage: check-localizations.sh /path/to/Podcast Transfer.app}"
catalog="$(cd "$(dirname "$0")/.." && pwd)/App/Resources/Localizable.xcstrings"
python3 - "$app_path" "$catalog" <<'PY'
import json
import pathlib
import plistlib
import subprocess
import sys

app, catalog = map(pathlib.Path, sys.argv[1:])
strings = json.loads(catalog.read_text())["strings"]
for lang in ("es", "de", "fr", "ja", "zh-Hans"):
    table = app / "Contents" / "Resources" / f"{lang}.lproj" / "Localizable.strings"
    if not table.is_file():
        raise SystemExit(f"Missing compiled table: {table}")
    actual = plistlib.loads(subprocess.check_output(["plutil", "-convert", "xml1", "-o", "-", str(table)]))
    for key, entry in strings.items():
        expected = entry["localizations"][lang]["stringUnit"]["value"]
        if actual.get(key) != expected:
            raise SystemExit(f"{lang}: missing or incorrect compiled translation for {key!r}")
    print(f"{lang}: {len(strings)} compiled translations verified")
PY
