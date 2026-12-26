#!/usr/bin/env python3
"""Build Resources/dictionary.tsv from McBopomofo (MIT) source data.

Sources (downloaded from github.com/openvanilla/McBopomofo, MIT License):
  - Source/Data/BPMFBase.txt     single-character readings
  - Source/Data/BPMFMappings.txt phrase readings
  - Source/Data/phrase.occ       word occurrence counts (word frequency)

Output format (UTF-8, tab-separated):
  word<TAB>reading (syllables separated by a single space)<TAB>frequency

Entries sharing a reading are written in descending frequency order, so the
keyboard can use file order as the candidate ranking (and apply the user's
learned-frequency boost on top at query time).

Usage:
  python3 Tools/build_dictionary.py [--data-dir DIR] [--out PATH]
Files not found in --data-dir are downloaded from GitHub raw.
"""
import argparse
import os
import sys
import urllib.request
from collections import defaultdict

RAW = "https://raw.githubusercontent.com/openvanilla/McBopomofo/master/Source/Data/"
FILES = ["BPMFBase.txt", "BPMFMappings.txt", "phrase.occ"]
ZHUYIN = set("ㄅㄆㄇㄈㄉㄊㄋㄌㄍㄎㄏㄐㄑㄒㄓㄔㄕㄖㄗㄘㄙ"
             "ㄧㄨㄩㄚㄛㄜㄝㄞㄟㄠㄡㄢㄣㄤㄥㄦˊˇˋ˙")


def valid_syllable(s: str) -> bool:
    return bool(s) and all(c in ZHUYIN for c in s)


def fetch(name: str, data_dir: str) -> str:
    path = os.path.join(data_dir, name)
    if not os.path.exists(path):
        os.makedirs(data_dir, exist_ok=True)
        print(f"downloading {name} ...", file=sys.stderr)
        urllib.request.urlretrieve(RAW + name, path)
    return path


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--data-dir", default=os.environ.get("MCBOPOMOFO_DATA", ".mcbopomofo-data"))
    ap.add_argument("--out", default=os.path.join("Resources", "dictionary.tsv"))
    args = ap.parse_args()

    occ = {}
    with open(fetch("phrase.occ", args.data_dir), encoding="utf-8") as f:
        for line in f:
            parts = line.rstrip("\n").rsplit(" ", 1)
            if len(parts) == 2:
                try:
                    occ[parts[0]] = int(parts[1])
                except ValueError:
                    pass

    entries = {}  # (word, reading) -> freq

    with open(fetch("BPMFBase.txt", args.data_dir), encoding="utf-8") as f:
        for line in f:
            fields = line.rstrip("\n").split(" ")
            if len(fields) < 2:
                continue
            word, reading = fields[0], fields[1]
            if word.isascii() or all(c in ZHUYIN for c in word):
                continue  # bopomofo symbols themselves / latin: not candidates
            if not valid_syllable(reading):
                continue
            entries.setdefault((word, reading), occ.get(word, 0))

    with open(fetch("BPMFMappings.txt", args.data_dir), encoding="utf-8") as f:
        for line in f:
            fields = line.rstrip("\n").split(" ")
            if len(fields) < 3 or not all(valid_syllable(s) for s in fields[1:]):
                continue
            word, reading = fields[0], " ".join(fields[1:])
            entries.setdefault((word, reading), occ.get(word, 0))

    by_reading = defaultdict(list)
    for (word, reading), freq in entries.items():
        by_reading[reading].append((word, freq))

    os.makedirs(os.path.dirname(os.path.abspath(args.out)), exist_ok=True)
    written = 0
    with open(args.out, "w", encoding="utf-8", newline="\n") as out:
        for reading in sorted(by_reading):
            ranked = sorted(by_reading[reading], key=lambda wf: -wf[1])
            for word, freq in ranked:
                out.write(f"{word}\t{reading}\t{freq}\n")
                written += 1
    print(f"wrote {written} entries ({len(by_reading)} distinct readings) -> {args.out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
