"""Bundle the same editable projects with the iPhone and Mac review builds."""
from pathlib import Path
import json
from argparse import ArgumentParser

root = Path(__file__).resolve().parent.parent
target = root/'SonaNativePreview/Content/StudioOriginals.json'
projects = [json.loads(p.read_text()) for p in sorted((root/'Review/Originals').glob('*.json'))]
assert len(projects) >= 2 and {p['brief']['kind'] for p in projects} == {'game','book'}
assert len({p['manuscript']['title'] for p in projects}) == len(projects)
parser = ArgumentParser(description=__doc__)
parser.add_argument('--check',action='store_true')
if parser.parse_args().check:
    if json.loads(target.read_text()) != projects:
        raise SystemExit('The review projects differ. Run python3 Review/bundle-originals.py to rebuild them.')
else:
    target.write_text(json.dumps(projects,ensure_ascii=False,indent=2)+'\n')
print('Review projects match across platforms.',', '.join(p['manuscript']['title'] for p in projects))
