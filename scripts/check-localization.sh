#!/bin/zsh
# Checks a translation against the strings the app can show:
#
#     ./scripts/check-localization.sh        # Spanish
#     ./scripts/check-localization.sh fr
#
# The compiler lists every localisable string of the sources; the script prints the
# ones `Support/<language>.lproj/Localizable.strings` lacks, and the ones it has that
# the app no longer uses. It fails when any is missing.
set -euo pipefail

language="${1:-es}"
project_root="${0:A:h:h}"
strings_path="$project_root/Support/$language.lproj/Localizable.strings"
work_path="$project_root/.build/localization"

if [[ ! -f "$strings_path" ]]; then
    print -u2 "No translation at $strings_path"
    exit 2
fi

# From scratch every time: the compiler lists the strings only of the files it
# compiles, so a build that reuses earlier work would miss the rest.
rm -rf "$work_path"
mkdir -p "$work_path/data"
cd "$project_root"
swift build --build-path "$work_path/build" \
    -Xswiftc -emit-localized-strings \
    -Xswiftc -emit-localized-strings-path -Xswiftc "$work_path/data" >/dev/null

plutil -convert json -o "$work_path/translation.json" "$strings_path"

python3 - "$work_path" <<'PYTHON'
import glob, json, re, sys

work = sys.argv[1]
used = set()
for path in glob.glob(f"{work}/data/*.stringsdata"):
    for entries in json.load(open(path)).get("tables", {}).values():
        used.update(entry["key"] for entry in entries if entry["key"])
translated = json.load(open(f"{work}/translation.json"))

def specifiers(text):
    return sorted(re.findall(r"%(?:\d+\$)?(lld|llu|ld|lf|@|d|f)", text))

missing = sorted(used - translated.keys())
unused = sorted(translated.keys() - used)
mismatched = sorted(key for key in used & translated.keys() if specifiers(key) != specifiers(translated[key]))

for title, keys in (("Missing", missing), ("No longer used", unused), ("Different placeholders", mismatched)):
    if keys:
        print(f"{title} ({len(keys)}):")
        for key in keys:
            print("  " + json.dumps(key, ensure_ascii=False))
print(f"{len(used)} strings in the app, {len(used & translated.keys())} translated.")
sys.exit(1 if missing or mismatched else 0)
PYTHON
