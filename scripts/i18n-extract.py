#!/usr/bin/env python3
"""Write src/i18n/en.json from every qsTr("...") in the QML sources.

en.json lists each string the interface translates, so translators have one
file to work from and the catalog test can tell when a string is missing.
English text maps to itself, except counted strings (with %n or %Ln), which
carry their "one" and "other" forms. Existing plural forms are kept.

    scripts/i18n-extract.py          # rewrite src/i18n/en.json
    scripts/i18n-extract.py --check  # exit 1 if it is out of date
"""
import json
import pathlib
import re
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
SRC = ROOT / "src"
CATALOG = SRC / "i18n" / "en.json"
# qsTr("..."), with backslash escapes inside the literal.
PATTERN = re.compile(r'qsTr\(\s*"((?:[^"\\]|\\.)*)"')


def unescape(literal):
    return json.loads('"' + literal + '"')


def strings():
    found = set()
    for path in sorted(SRC.glob("*.qml")):
        for match in PATTERN.finditer(path.read_text(encoding="utf-8")):
            found.add(unescape(match.group(1)))
    return found


def build(existing):
    catalog = {}
    for text in sorted(strings(), key=lambda t: (t.lower(), t)):
        if "%n" in text or "%Ln" in text:
            previous = existing.get(text)
            catalog[text] = previous if isinstance(previous, dict) else {"one": text, "other": text}
        else:
            catalog[text] = text
    return catalog


def main():
    existing = json.loads(CATALOG.read_text(encoding="utf-8")) if CATALOG.exists() else {}
    catalog = build(existing)
    text = json.dumps(catalog, ensure_ascii=False, indent=2) + "\n"
    if "--check" in sys.argv:
        current = CATALOG.read_text(encoding="utf-8") if CATALOG.exists() else ""
        if current != text:
            print("src/i18n/en.json is out of date; run scripts/i18n-extract.py", file=sys.stderr)
            return 1
        return 0
    CATALOG.write_text(text, encoding="utf-8")
    print(f"{len(catalog)} strings in {CATALOG.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
