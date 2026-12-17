"""Check the saved results and recompute character error rates using only Python."""
import json
from pathlib import Path
import sys
import unicodedata

HERE = Path(__file__).resolve().parent
METHODS = ("gray", "enhanced", "otsu", "sauvola", "binary")


def normalize(text):
    return "".join(unicodedata.normalize("NFKC", text).split())


def edits(a, b):
    a, b = normalize(a), normalize(b)
    costs = list(range(len(b) + 1))
    for i, x in enumerate(a, 1):
        row = [i]
        for j, y in enumerate(b, 1):
            row.append(min(row[-1]+1, costs[j]+1, costs[j-1]+(x != y)))
        costs = row
    return costs[-1]


def load(path=HERE.parent / "archive/classroom/results.json"):
    rows = json.loads(path.read_text())
    plan = json.loads((HERE / "regions.json").read_text())
    if len(rows) != 14 or len(plan) != len(rows):
        raise ValueError("Incomplete data")
    for row, initial in zip(rows, plan):
        if any(row[key] != value for key, value in initial.items()):
            raise ValueError("Region or label changed")
        if (row["hashes"]["rolling"] != row["hashes"]["neon"] or
                set(row["hashes"]["rolling"]) != set(METHODS) or set(row["prediction"]) != set(METHODS)):
            raise ValueError("Missing method or backend mismatch")
    return rows


def stats(rows):
    total = sum(len(normalize(r["reference"])) for r in rows)
    errors = [sum(edits(r["reference"], r["prediction"][m]) for r in rows) for m in METHODS]
    return total, errors


if __name__ == "__main__":
    data = load(Path(sys.argv[1])) if len(sys.argv) > 1 else load()
    print("自动定位返回四角", sum(r["auto"] for r in data), "/ 14")
    print("整图 PGM 的 SHA-256 一致", len(data)*len(METHODS), "/ 70")
    print("分组 / 参考字符数 /", *METHODS)
    for name, group in [("全部", data), ("去掉重拍11", [r for r in data if r["id"] != "11"])] + [
            (k, [r for r in data if r["kind"] == k]) for k in ("印刷及投影", "手写", "数字")]:
        total, errors = stats(group)
        print(name, total, *(f"{e}({e/total:.2%})" for e in errors))
    for row in data:
        print(row["id"], row["title"], *stats([row]))
