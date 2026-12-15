#!/usr/bin/env python3
"""Build one offline HTML file using the production compiler, runtime and review projects.

python3 Browser/build.py <destination.html>
"""
import argparse
import base64
import hashlib
import json
import re
from pathlib import Path

HERE = Path(__file__).resolve().parent


def encode(data):
    return base64.b64encode(data).decode("ascii")


def inline_json(value):
    return json.dumps(value, ensure_ascii=False, separators=(",", ":")).replace("<", r"\u003c")


def read(path):
    return path.read_text(encoding="utf-8")


def build(destination):
    project = HERE.parent
    public = project.parents[1] / "public"
    examples = project.parent / "family-ios" / "Review"
    content = project / "TrialApp" / "Content"
    # Use stable names only for the featured order and scene-specific details.
    # New examples (and any subset of these) also work without HTML changes.
    featured = ("Current", "Bakery", "Loom", "Reef", "Moon", "Color", "CloudPost")
    paths = sorted((examples / "Originals").glob("*.json"),
                   key=lambda p: (featured.index(p.stem) if p.stem in featured else len(featured), p.name))
    if not paths:
        raise ValueError("At least one review project is required")
    projects = [dict(json.loads(read(path)), slug=path.stem) for path in paths]
    revision_path = examples / "Revisions" / "Whale.json"
    base = next((project for project in projects if project["slug"] == "CloudPost"), None)
    revision = json.loads(read(revision_path)) if base and revision_path.exists() else None
    if revision:
        before, after = base["manuscript"]["pages"], revision["manuscript"]["pages"]
        if (len(before) != 4 or before[:3] != after[:3] or len(after) != 4
                or before[-1]["script"] == after[-1]["script"]
                or any(base["brief"][k] != revision["brief"][k] for k in ("kind", "sound", "length"))):
            raise ValueError("The follow-up must change only the Cloud Post finale")
    current = [pair["entry"] for pair in json.loads(read(content / "TrialPairs.json"))]
    earlier = json.loads(read(content / "StudioShowcase.json"))
    trial = json.loads(read(project / "fixtures" / "results.json"))
    if any(len(rows) != 50 for rows in (current, earlier, trial["rows"])):
        raise ValueError("The two shelves must have the same 50 requests")
    for a, b, c in zip(current, earlier, trial["rows"]):
        if (a["id"] != b["id"] or a["id"] != c["id"] or a["brief"] != b["brief"]
                or a["category"] != b["category"] or c["final"]["status"] != "clear"
                or c["title"] != a["manuscript"]["title"]):
            raise ValueError("Different requests or results at " + a["id"])
    assets = {
        "FONT_TITLE": encode((public / "fonts/baloo2.woff2").read_bytes()),
        "FONT_BODY": encode((public / "fonts/nunito.woff2").read_bytes()),
        "ICON": encode((public / "icon-192.png").read_bytes()),
        "CATALOG": inline_json(json.loads(read(public / "studio-catalog.json"))),
        "PROJECTS": inline_json(projects),
        "COLLECTION": inline_json(current),
        "TRIAL": inline_json(trial),
        "EARLIER": inline_json(earlier),
        "REVISION": inline_json(revision),
        "SCRIPT": read(public / "studio-script.js"),
        "ORIGINAL": read(public / "studio-original.js"),
    }
    for key in ("SCRIPT", "ORIGINAL"):
        if "</script" in assets[key].lower():
            raise ValueError("Unsafe inline script delimiter in " + key)
    html = re.sub(r"@@([A-Z_]+)@@", lambda m: assets[m.group(1)], read(HERE / "originals-preview.html"))
    # Only these exact scripts may run. Custom scene source is never HTML or JS.
    hashes = ["'sha256-" + encode(hashlib.sha256(s.encode("utf-8")).digest()) + "'"
              for s in re.findall(r"<script>(.*?)</script>", html, flags=re.DOTALL)]
    if len(hashes) != 3:
        raise ValueError("Expected three bundled scripts")
    html = html.replace("%SCRIPT_HASHES%", " ".join(hashes))
    destination.parent.mkdir(parents=True, exist_ok=True)
    destination.write_bytes(html.encode("utf-8"))
    print("Built", destination, destination.stat().st_size, "bytes")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("destination", type=Path)
    build(parser.parse_args().destination)
