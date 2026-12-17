"""Run the full-frame comparison on the 14 photographs in regions.json order."""
import argparse
from hashlib import sha256
import json
from pathlib import Path
import subprocess
from tempfile import TemporaryDirectory

from PIL import Image

METHODS = ("gray", "enhanced", "otsu", "sauvola", "binary")


def digest(path):
    return sha256(path.read_bytes()).hexdigest()


def evaluate(cli, photo, item, output):
    case = output / item["id"]
    case.mkdir()
    item["source_sha256"] = digest(photo)
    with TemporaryDirectory() as folder:
        root = Path(folder)
        def run(backend, target, *flags):
            return subprocess.run([cli, photo, target, "--format", "pgm", "--save-gray",
                                   "--backend", backend, *flags], capture_output=True, text=True)
        auto = run("neon", root / "auto", "--corners", "auto")
        if auto.returncode and "no page detected" not in auto.stderr:
            auto.check_returncode()
        item["auto"] = auto.returncode == 0
        item["hashes"] = {}
        for backend in ("rolling", "neon"):
            run(backend, root / backend).check_returncode()
            item["hashes"][backend] = {m: digest(root / backend / (m + ".pgm")) for m in METHODS}
        if item["hashes"]["rolling"] != item["hashes"]["neon"]:
            raise ValueError("Output mismatch on " + item["id"])
        for m in METHODS:
            with Image.open(root / "neon" / (m + ".pgm")) as im:
                if list(im.size) != item["size"]:
                    raise ValueError("Unexpected input size on " + item["id"])
                if m == "gray" and im.getextrema()[0] == im.getextrema()[1]:
                    raise ValueError("Empty JPEG decode on " + item["id"])
                im.crop(item["box"]).save(case / (m + ".png"))
                im.save(case / (m + "-full.png"), compress_level=2)
        if "corners" in item:
            run("neon", root / "fixed", "--corners", ",".join(map(str, item["corners"]))).check_returncode()
            with Image.open(root / "fixed" / "enhanced.pgm") as im:
                im.save(case / "rectified.png", compress_level=2)
    return [case / (m + ".png") for m in METHODS]


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("cli", type=Path)
    parser.add_argument("ocr", type=Path)
    parser.add_argument("output", type=Path)
    parser.add_argument("photos", type=Path, nargs=14, metavar="JPEG")
    args = parser.parse_args()
    regions = json.loads(Path(__file__).with_name("regions.json").read_text())
    args.output.mkdir(parents=True)
    paths = []
    for item, photo in zip(regions, args.photos):
        paths.extend(evaluate(args.cli, photo, item, args.output))
        print(item["id"], "auto:", item["auto"], "five matches", flush=True)
    raw = subprocess.run([args.ocr, "zh-Hans"], text=True, check=True, stdout=subprocess.PIPE,
                         input="".join(str(p.resolve()) + "\n" for p in paths))
    lines = raw.stdout.splitlines()
    if len(lines) != len(paths):
        raise ValueError("Incomplete OCR response")
    for i, item in enumerate(regions):
        item["prediction"] = dict(zip(METHODS, map(json.loads, lines[i*5:i*5+5])))
    (args.output / "results.json").write_text(json.dumps(regions, ensure_ascii=False, indent=2) + "\n")


if __name__ == "__main__":
    main()
