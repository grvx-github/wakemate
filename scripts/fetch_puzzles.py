#!/usr/bin/env python3
"""Builds WakeMate/Resources/puzzles.csv from the Lichess puzzle database (CC0).

Streams the ~300 MB compressed file, keeps well-rated, popular puzzles, and samples
PER_BUCKET puzzles from each 100-point rating band (400-2799), so every level is covered.

    pip install zstandard
    python scripts/fetch_puzzles.py [per_bucket]      # default 80 -> ~1900 puzzles, ~300 KB
"""
import csv, io, pathlib, random, sys, urllib.request

try:
    import zstandard
except ImportError:
    sys.exit("Missing dependency. Run: pip install zstandard")

URL = "https://database.lichess.org/lichess_db_puzzle.csv.zst"
OUT = pathlib.Path(__file__).resolve().parent.parent / "WakeMate" / "Resources" / "puzzles.csv"
PER_BUCKET = int(sys.argv[1]) if len(sys.argv) > 1 else 80
random.seed(7)

buckets, seen, header = {}, {}, None
req = urllib.request.Request(URL, headers={"User-Agent": "WakeMate-puzzle-fetch/1.0"})
with urllib.request.urlopen(req) as resp:
    text = io.TextIOWrapper(zstandard.ZstdDecompressor().stream_reader(resp), encoding="utf-8", newline="")
    reader = csv.reader(text)
    header = next(reader)
    for row in reader:                       # reservoir sampling per rating band
        if len(row) < 8:
            continue
        try:
            rating, popularity, plays = int(row[3]), int(row[5]), int(row[6])
        except ValueError:
            continue
        if popularity < 85 or plays < 1000 or not 400 <= rating < 2800 or len(row[2].split()) < 2:
            continue
        b = rating // 100
        seen[b] = seen.get(b, 0) + 1
        bucket = buckets.setdefault(b, [])
        if len(bucket) < PER_BUCKET:
            bucket.append(row)
        else:
            j = random.randrange(seen[b])
            if j < PER_BUCKET:
                bucket[j] = row

OUT.parent.mkdir(parents=True, exist_ok=True)
with open(OUT, "w", newline="", encoding="utf-8") as f:
    w = csv.writer(f, lineterminator="\n")
    w.writerow(header)
    for b in sorted(buckets):
        w.writerows(buckets[b])
print(f"Wrote {sum(len(v) for v in buckets.values())} puzzles to {OUT}")
