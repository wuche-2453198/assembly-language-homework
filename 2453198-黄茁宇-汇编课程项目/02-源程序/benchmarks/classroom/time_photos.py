"""Time the four marked photographs in isolation, one process per file."""
import argparse
import json
from pathlib import Path
import subprocess

parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("bench", type=Path)
parser.add_argument("dest", type=Path)
parser.add_argument("inputs", type=Path, nargs=4, metavar="JPEG")
args = parser.parse_args()
args.dest.mkdir(exist_ok=True, parents=True)
regions = json.loads(Path(__file__).with_name("regions.json").read_text())
for row, photo in zip([r for r in regions if "corners" in r], args.inputs):
    print(row["id"], flush=True)
    with (args.dest / (row["id"] + ".csv")).open("x") as f:
        subprocess.run([args.bench, "--stages", photo, "--corners",
                        ",".join(map(str, row["corners"]))], stdout=f, check=True)
