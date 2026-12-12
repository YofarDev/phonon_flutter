#!/usr/bin/env python3
"""Downloads catalog voices as `<Name>.safetensors`, to export them in a Core
ML bundle (iOS and macOS) with:

    scripts/export_coreml.sh <checkpoint> <out> --voices <this folder>

Usage: scripts/fetch_voices.py <out_dir> <language>...   e.g. fetch_voices.py build/voices fr
"""
import json
import os
import sys
import urllib.request

REPO = "https://huggingface.co/gradium/phonon-voices/resolve/bedb08b99d9e5470eb17fc0005b0049c7e54f748"

out_dir, languages = sys.argv[1], sys.argv[2:]
os.makedirs(out_dir, exist_ok=True)
with urllib.request.urlopen(f"{REPO}/voices.jsonl", timeout=60) as r:
    rows = [json.loads(line) for line in r.read().decode().splitlines() if line.strip()]
for row in rows:
    if row["language"] not in languages:
        continue
    target = os.path.join(out_dir, f"{row['name']}.safetensors")
    if not os.path.exists(target):
        with urllib.request.urlopen(f"{REPO}/{row['filename']}", timeout=60) as r, open(target, "wb") as f:
            f.write(r.read())
    print(f"{row['name']} ({row['locale']}, {row['gender']})")
