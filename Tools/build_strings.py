#!/usr/bin/env python3
"""Membuat Resources/Localizable.xcstrings dari kunci L("...") di kode Swift
dan terjemahan Inggris di Tools/strings_en.json.

Pakai:  python3 Tools/build_strings.py          (menulis berkas)
        python3 Tools/build_strings.py --check  (hanya periksa, gagal bila ada kunci tanpa terjemahan)
Bahasa sumber: Indonesia (kunci = teks Indonesia). Tambah terjemahan di strings_en.json.
"""
import glob
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
PATTERN = re.compile(r'\bLF?\(\s*"((?:[^"\\]|\\.)*)"')


def unescape(s):
    return s.replace('\\"', '"').replace("\\\\", "\\").replace("\\n", "\n")


def scan_keys():
    keys = []
    for path in sorted(glob.glob(os.path.join(ROOT, "**", "*.swift"), recursive=True)):
        rel = os.path.relpath(path, ROOT)
        if rel.startswith("Tests" + os.sep):
            continue
        with open(path, encoding="utf-8") as f:
            text = f.read()
        for m in PATTERN.finditer(text):
            k = unescape(m.group(1))
            if k not in keys:
                keys.append(k)
    return keys


def main():
    check_only = "--check" in sys.argv
    with open(os.path.join(ROOT, "Tools", "strings_en.json"), encoding="utf-8") as f:
        en = json.load(f)
    scanned = scan_keys()
    missing = [k for k in scanned if k not in en]
    for k in missing:
        print("TANPA TERJEMAHAN:", repr(k))
    all_keys = sorted(set(scanned) | set(en.keys()))
    strings = {}
    for k in all_keys:
        entry = {"extractionState": "manual"}
        if k in en:
            entry["localizations"] = {"en": {"stringUnit": {"state": "translated", "value": en[k]}}}
        strings[k] = entry
    catalog = {"sourceLanguage": "id", "strings": strings, "version": "1.0"}
    print("%d kunci, %d tanpa terjemahan" % (len(all_keys), len(missing)))
    if check_only:
        sys.exit(1 if missing else 0)
    out = os.path.join(ROOT, "Resources", "Localizable.xcstrings")
    with open(out, "w", encoding="utf-8") as f:
        json.dump(catalog, f, ensure_ascii=False, indent=2)
        f.write("\n")
    print("Ditulis:", out)


if __name__ == "__main__":
    main()
