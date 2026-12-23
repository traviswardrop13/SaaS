#!/usr/bin/env python3
"""Build one offline HTML file using the production compiler, runtime and review projects.

python3 build-originals-preview.py <sona-studio-web directory> <destination.html> [--collection FOLDER] [--journey-home | --imagine-home]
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


def load_collection(folder):
    """Keep the public fixture contract narrow. Do not bundle request logs."""
    if not folder:
        return []
    result = []
    for number in range(1, 51):
        identifier = f"{number:02d}"
        path = folder / (identifier + ".json")
        if not path.is_file() or path.stat().st_size > 128 * 1024:
            raise ValueError(f"Expected a project up to 128 KB at {path}")
        item = json.loads(read(path))
        if (not isinstance(item, dict) or set(item) != {"id", "category", "brief", "manuscript"}
                or str(item["id"]).zfill(2) != identifier
                or item["category"] not in ("game", "book", "coloring")):
            raise ValueError(f"Expected id {identifier}, category, brief and manuscript in {path}")
        brief, manuscript = item["brief"], item["manuscript"]
        is_book = item["category"] == "book"
        if (not isinstance(brief, dict) or set(brief) != {"kind", "sound", "length", "idea"}
                or brief["kind"] != ("book" if is_book else "game")
                or type(brief["length"]) is not int or brief["length"] not in (4, 6)
                or not isinstance(brief["sound"], str) or not isinstance(brief["idea"], str)):
            raise ValueError(f"Invalid brief in {path}")
        count = 2 * brief["length"] - 2 if is_book else brief["length"]
        if (not isinstance(manuscript, dict) or set(manuscript) != {"title", "left", "right", "pages"}
                or not all(isinstance(manuscript[key], str) for key in ("title", "left", "right"))
                or not isinstance(manuscript["pages"], list) or len(manuscript["pages"]) != count
                or any(not isinstance(page, dict) or set(page) != {"text", "script"}
                       or not all(isinstance(value, str) for value in page.values())
                       for page in manuscript["pages"])):
            raise ValueError(f"Invalid manuscript in {path}")
        result.append(dict(item, id=identifier))
    return result


def load_episodes():
    files = sorted((HERE / "Journey").glob("*.json"))
    if len(files) != 3:
        raise ValueError("Expected three numbered Lantern Bay episodes")
    episodes = []
    for i, path in enumerate(files):
        if path.name != f"{i+1:02}.json" or path.stat().st_size > 128 * 1024:
            raise ValueError("Invalid episode file")
        row = json.loads(read(path))
        kind = "book" if i == 1 else "game"
        if (not isinstance(row, dict) or set(row) != {"id", "category", "brief", "manuscript"}
                or row["category"] != kind or row["brief"]["kind"] != kind
                or not all("put hero " in page["script"] or page["script"] == "="
                           for page in row["manuscript"]["pages"])):
            raise ValueError("Invalid episode in " + path.name)
        episodes.append(row)
    return episodes


def build(webroot, destination, collection=None, journey_home=False, imagine_home=False):
    public = webroot / "public"
    # Use stable names only for the featured order and scene-specific details.
    # New examples (and any subset of these) also work without HTML changes.
    featured = ("Current", "Bakery", "Loom", "Reef", "Moon", "Color", "CloudPost")
    paths = sorted((HERE / "Originals").glob("*.json"),
                   key=lambda p: (featured.index(p.stem) if p.stem in featured else len(featured), p.name))
    if not paths:
        raise ValueError("At least one review project is required")
    projects = [dict(json.loads(read(path)), slug=path.stem) for path in paths]
    revision_path = HERE / "Revisions" / "Whale.json"
    base = next((project for project in projects if project["slug"] == "CloudPost"), None)
    revision = json.loads(read(revision_path)) if base and revision_path.exists() else None
    if revision:
        before, after = base["manuscript"]["pages"], revision["manuscript"]["pages"]
        if (len(before) != 4 or before[:3] != after[:3] or len(after) != 4
                or before[-1]["script"] == after[-1]["script"]
                or any(base["brief"][k] != revision["brief"][k] for k in ("kind", "sound", "length"))):
            raise ValueError("The follow-up must change only the Cloud Post finale")
    assets = {
        "FONT_TITLE": encode((public / "fonts/baloo2.woff2").read_bytes()),
        "FONT_BODY": encode((public / "fonts/nunito.woff2").read_bytes()),
        "ICON": encode((public / "icon-192.png").read_bytes()),
        "CATALOG": inline_json(json.loads(read(public / "studio-catalog.json"))),
        "PROJECTS": inline_json(projects),
        "COLLECTION": inline_json(load_collection(collection)),
        "REVISION": inline_json(revision),
        "JOURNEY_HOME": inline_json(journey_home),
        "EPISODES": inline_json(load_episodes()),
        "JOURNEY_HTML": read(HERE / "journey.html"),
        "JOURNEY_CSS": read(HERE / "journey.css"),
        "JOURNEY_JS": read(HERE / "journey-rules.js") + "\n" + read(HERE / "journey.js"),
        "SCRIPT": read(public / "studio-script.js"),
        "ORIGINAL": read(public / "studio-original.js"),
    }
    # Keep the legacy review independently reproducible. Creator code shares
    # the same CSP hash and page closure as the shelf and the journey player.
    assets["IMAGINE_JS"] = assets["IMAGINE_HTML"] = assets["IMAGINE_CSS"] = ""
    if imagine_home:
        assets["IMAGINE_HTML"] = read(HERE / "imagine-panel.html")
        assets["IMAGINE_CSS"] = read(HERE / "imagine-panel.css")
        assets["IMAGINE_JS"] = "\n;\n".join(
            read(HERE / (stem + ".js")) for stem in (
                "imagine-art", "imagine-game", "imagine-book", "imagine", "imagine-panel"))
    for key in ("SCRIPT", "ORIGINAL", "JOURNEY_JS", "IMAGINE_JS"):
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
    parser.add_argument("webroot", type=Path)
    parser.add_argument("destination", type=Path)
    parser.add_argument("--collection", type=Path, help="Directory of 01.json through 50.json")
    start = parser.add_mutually_exclusive_group()
    start.add_argument("--imagine-home", action="store_true", help="Open the conversational creator at launch")
    start.add_argument("--journey-home", action="store_true", help="Open Lantern Bay at launch")
    args = parser.parse_args()
    build(args.webroot, args.destination, args.collection, args.journey_home, args.imagine_home)
