"""Build or verify the local Swift editor's copy of the offline conversation compiler."""
from pathlib import Path
import argparse
parser = argparse.ArgumentParser(description=__doc__)
parser.add_argument("--check",action="store_true")
options=parser.parse_args()
here=Path(__file__).resolve().parent
target=here.parent/"SonaNativePreview/Content/StudioImagine.txt"
data=b"\n;\n".join((here/(name+".js")).read_bytes() for name in ["imagine-art","imagine-game","imagine-book","imagine"])
if options.check:
    if not target.exists() or target.read_bytes()!=data:
        raise SystemExit("Rebuild the Swift resource with python3 Review/bundle-imagine.py")
else:
    target.write_bytes(data)
print("Verified" if options.check else "Updated",target.name,len(data),"bytes")
