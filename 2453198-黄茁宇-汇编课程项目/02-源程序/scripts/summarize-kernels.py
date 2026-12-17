"""Check and summarize paired ScanLite --stages CSVs without external packages."""
import csv
from pathlib import Path
from statistics import median
import sys

STAGES = ("rolling", "columns", "pairs", "neon")


def summarize(path):
    with path.open(newline="") as f:
        rows = list(csv.DictReader(f))
    if len(rows) != 200:
        raise ValueError(f"{path}: expected 50 rounds with four stages each")
    for field in ("width", "height", "channels", "output_width", "output_height",
                  "background", "window", "k", "R", "gray_fnv64", "enhanced_fnv64", "binary_fnv64"):
        if len({row[field] for row in rows}) != 1:
            raise ValueError(f"{path}: {field} changed")
    if len({rows[0][k + "_fnv64"] for k in ("gray", "enhanced", "binary")}) == 1:
        raise ValueError(f"{path}: identical stages, check image decoding")
    for i in range(50):
        group = rows[4*i:4*i+4]
        if ({r["backend"] for r in group} != set(STAGES) or
                any(int(r["round"]) != i+1 or int(r["order"]) != j+1 for j, r in enumerate(group))):
            raise ValueError(f"{path}: incomplete round {i+1}")
    print(path.name, rows[0]["output_width"], "x", rows[0]["output_height"])
    print("stage     detect    warp  correct  binary   total     p95   vs.prev    speedup")
    for index, name in enumerate(STAGES):
        samples = [r for r in rows if r["backend"] == name]
        def times(field):
            return sorted(int(r[field + "_ns"]) / 1e6 for r in samples)
        values = [median(times(k)) for k in ("detect", "warp_gray", "compensate", "binary", "total")]
        total = values[-1]
        if index == 0:
            baseline = previous = total
        print(f"{name:8}", *(f"{v:7.3f}" for v in values), f"{times('total')[47]:7.3f}",
              f"{(1-total/previous):+9.2%}", f"{baseline/total:9.3f}x")
        previous = total


if __name__ == "__main__":
    for file in sys.argv[1:] or sorted(Path("benchmarks/archive/classroom/timing").glob("*.csv")):
        summarize(Path(file))
