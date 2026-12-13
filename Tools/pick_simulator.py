#!/usr/bin/env python3
"""Memilih simulator iPhone terbaru yang tersedia. Mencetak UDID ke stdout."""
import json
import re
import subprocess
import sys

raw = subprocess.check_output(["xcrun", "simctl", "list", "devices", "available", "-j"])
data = json.loads(raw)
best = None
for runtime, devices in data.get("devices", {}).items():
    m = re.search(r"iOS-(\d+)-(\d+)", runtime)
    if not m:
        continue
    version = (int(m.group(1)), int(m.group(2)))
    for d in devices:
        name = d.get("name", "")
        if not name.startswith("iPhone"):
            continue
        if not d.get("isAvailable", True):
            continue
        plain = re.match(r"^iPhone \d+$", name) is not None
        key = (version, 1 if plain else 0, name)
        if best is None or key > best[0]:
            best = (key, d["udid"], name, runtime)

if best is None:
    print("Tidak ada simulator iPhone yang tersedia", file=sys.stderr)
    sys.exit(1)

print("Simulator terpilih: %s (%s)" % (best[2], best[3]), file=sys.stderr)
print(best[1])
