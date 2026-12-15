#!/usr/bin/env python3
"""Check the bundled sound models, their authorized hashes, and mixer compatibility."""
import argparse
import hashlib
import json
import struct
import sys
from pathlib import Path


def check(condition, message):
    if not condition:
        raise ValueError(message)


def check_assets(app):
    sounds = json.loads((app / "Content" / "PracticeDialogue.json").read_bytes())["sounds"]
    # These are the number of frames in the recordings used for the R/S/L audition.
    # It played those frames at 26,939 Hz. The app mixes at 24,000 Hz.
    audition_frames = {"R": 29760, "S": 23520, "L": 21360}
    heard = set()
    for sound in sounds:
        key = sound["id"]
        check(key not in heard, f"Duplicate sound {key}")
        heard.add(key)
        for role, filename in (("sound", f"{key}-sound.wav"), ("fallbackLine", f"{key}.mp3")):
            clip = sound["clips"][role]
            check(Path(clip["path"]).name == filename, f"{key} {role} references the wrong file")
            data = (app / "Audio" / filename).read_bytes()
            check(len(data) == clip["bytes"], f"{filename} has an unexpected byte count")
            check(hashlib.sha256(data).hexdigest() == clip["sha256"], f"{filename} failed its checksum")
            if role != "sound":
                continue
            check(data[:4] == b"RIFF" and data[8:16] == b"WAVEfmt " and
                  data[36:40] == b"data", f"{filename} needs the supported 44-byte PCM header")
            fmt = struct.unpack_from("<IHHIIHH", data, 16)
            check(fmt == (16, 1, 1, 24000, 48000, 2, 16), f"{filename} must be 24 kHz mono 16-bit PCM")
            size = struct.unpack_from("<I", data, 40)[0]
            check(size == len(data) - 44 and size > 0 and size % 2 == 0, f"{filename} has invalid PCM size")
            if key in audition_frames:
                expected = round(audition_frames[key] * 24000 / 26939)
                check(abs(size // 2 - expected) <= 1, f"{filename} does not match the selected audition duration")
    check(heard.issuperset(audition_frames), "The catalog is missing an auditioned sound")
    print(f"Verified {len(heard)} models, {len(heard)} fallback lines and all three audition durations.")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("app", nargs="?", type=Path, default=Path(__file__).resolve().parents[1] / "SonaNativePreview")
    try:
        check_assets(parser.parse_args().app)
    except (OSError, KeyError, ValueError, struct.error) as error:
        print(error, file=sys.stderr)
        sys.exit(1)
