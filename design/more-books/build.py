#!/usr/bin/env python3
"""Checks books.txt and writes books.json.  python3 build.py   (pip install cmudict)

Every page has one key: the word Echo asks for. It is a whole word on its page,
used once per run of the checker's eye, that starts with the book's sound before
a vowel, by a pronouncing dictionary and never by its spelling."""
import cmudict, json, re, sys, collections
from pathlib import Path
here = Path(__file__).parent
D = cmudict.dict()
T = dict(P='P', M='M', N='N', T='T', D='D', V='V', J='JH', THV='DH')
VOW = re.compile('^[AEIOU]')
EXTRA = {'wiggly': 'W IH G L IY', 'soggy': 'S AA G IY', 'screech': 'S K R IY CH', 'splat': 'S P L AE T', 'oops':'UW P S'}
def say(w):
    w = w.lower()
    for k in (w, re.sub("'s$", '', w), re.sub("s$", '', w)):
        if k in EXTRA: return [EXTRA[k].split()]
        if D.get(k): return [[re.sub(r'\d', '', p) for p in x] for x in D[k]]
    return None
def words(t): return [w.strip("'").lower() for w in re.split(r"[^A-Za-z']+", t) if w.strip("'")]
books, bad, seen, blends, inside = [], [], {}, collections.Counter(), collections.Counter()
for line in (here / 'books.txt').read_text().split('\n'):
    if not line.strip(): continue
    if line.startswith('=='):
        s, t = [x.strip() for x in line[2:].split('|')]
        slug = re.sub(r'[^a-z0-9]+', '-', t.lower().replace("'", '')).strip('-')
        books.append(dict(id=slug, title=t, sound=s, pages=[])); continue
    text, rest = [x.strip() for x in line.split(' | ', 1)]
    m = re.match(r'-(\w+)-\s+(.*)', rest)
    if m: rest, text = m[1], m[2]
    b = books[-1]; p = T[b['sound']]; at = f"{b['title']} p{len(b['pages'])+1}"
    ph = say(rest)
    if rest not in words(text): bad.append(f'{at}: key "{rest}" is not on the page')
    if not ph or not any(x[0] == p and VOW.match(x[1]) for x in ph): bad.append(f'{at}: key "{rest}" does not start with {b["sound"]} and a vowel {ph}')
    if len(text) > 80: bad.append(f'{at}: {len(text)} letters')
    for w in words(text):
        q = say(w)
        if not q: bad.append(f'{at}: "{w}" is not in the dictionary'); continue
        if q[0][0] == p and len(q[0]) > 1 and not VOW.match(q[0][1]): blends[f"{b['sound']}: {w}"] += 1
        if b['sound'] == 'THV' and 'TH' in q[0]: bad.append(f'{at}: "{w}" has the other th')
        if p in q[0][1:]: inside[b['sound']] += 1
    b['pages'].append(dict(text=text, key=rest))
for b in books:
    if len(b['pages']) != 8: bad.append(f"{b['title']}: {len(b['pages'])} pages")
n = collections.Counter(b['sound'] for b in books)
ids = [b['id'] for b in books]
if len(set(ids)) != len(ids): bad.append('two books share a name')
(here / 'books.json').write_text(json.dumps(books, indent=1, ensure_ascii=False) + '\n')
print(len(books), 'books', dict(n), sum(len(b['pages']) for b in books), 'pages')
print('blends with the sound:', dict(blends)); print('words with the sound inside or at the end:', dict(inside))
print('\n'.join(bad) or 'every key word is right'); sys.exit(bool(bad))
