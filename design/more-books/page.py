#!/usr/bin/env python3
"""Writes the page Rachel reads: every line, its asked word marked.  python3 page.py out.html"""
import html, json, re, sys
from pathlib import Path
books = json.loads((Path(__file__).parent / 'books.json').read_text())
names = dict(P='P', M='M', N='N', T='T', D='D', V='V', J='J', THV='TH, as in “this”')
col = dict(P='#e8517a', M='#6c55c9', N='#0a7d74', T='#d9480f', D='#1864ab', V='#8a3ab9', J='#b3570a', THV='#2b7a3d')
def mark(p):
    return re.sub(r"(?<![A-Za-z'])(%s)(?![A-Za-z])" % re.escape(p['key']), r'<b>\1</b>', html.escape(p['text'], quote=False), count=1, flags=re.I)
out = []
for s in names:
    mine = [b for b in books if b['sound'] == s]
    cards = ''.join('<article><h3>%s</h3><ol>%s</ol></article>' % (html.escape(b['title'], quote=False), ''.join('<li>%s</li>' % mark(p) for p in b['pages'])) for b in mine)
    out.append(f'<section id="sound-{s.lower()}" style="--c:{col[s]}"><h2>{names[s]}</h2><div class="g">{cards}</div></section>')
nav = ''.join(f'<a href="#sound-{s.lower()}" style="--c:{col[s]}">{"TH" if s=="THV" else s}</a>' for s in names)
Path(sys.argv[1]).write_text(f'''<!DOCTYPE html><html lang="en"><head><meta charset="utf-8"><title>48 new Sona books</title>
<meta name="claude:search" content="A reading page with the words of 48 short picture books for speech practice, six for each of eight sounds. The one word a child is asked to say on every page is highlighted. Colored headings, a row of sound buttons at the top, book cards below.">
<meta name="viewport" content="width=device-width,initial-scale=1">
<link rel="stylesheet" href="https://fonts.googleapis.com/css2?family=Baloo+2:wght@700;800&family=Nunito:wght@400;600;800&display=swap">
<style>body{{color-scheme:light}}*{{box-sizing:border-box;min-width:0}}html{{scroll-padding-top:84px}}
body{{margin:0;background:#fff;color:#27233a;font:17px/1.5 Nunito,system-ui,sans-serif;overflow-x:clip}}
header{{background:#0a6b70;color:#fff;padding:44px 20px 36px}}header>div,main{{max-width:1160px;margin:auto}}
h1,h2,h3{{font-family:"Baloo 2",Nunito,sans-serif;line-height:1.05;margin:0}}h1{{font-size:clamp(34px,6vw,52px)}}
header p{{max-width:62ch;margin:14px 0 0}}header ul{{max-width:62ch;margin:10px 0 0;padding-left:22px}}
nav{{position:sticky;top:0;background:#fff;display:flex;gap:8px;overflow-x:auto;padding:12px 20px;border-bottom:1px solid #e5e1ec;z-index:2}}
nav a{{flex:none;min-width:48px;height:48px;padding:0 12px;border-radius:14px;background:var(--c);color:#fff;font:800 20px/48px "Baloo 2",sans-serif;text-align:center;text-decoration:none}}
nav a:focus-visible{{outline:3px solid #27233a;outline-offset:2px}}
section{{padding:36px 20px 8px}}h2{{font-size:44px;color:var(--c)}}.g{{display:grid;grid-template-columns:repeat(auto-fit,minmax(min(100%,330px),1fr));gap:30px 36px;margin:18px 0 0}}
h3{{font-size:24px}}ol{{margin:8px 0 0;padding-left:26px}}li{{margin:5px 0}}li::marker{{color:#6d6780;font-size:14px}}
b{{color:var(--c);font-weight:800;text-decoration:underline;text-decoration-thickness:2px;text-underline-offset:3px}}</style></head><body>
<header><div><h1>48 new Sona books</h1><p>For Rachel to check before any pictures are made. Each book has 8 pages. The underlined word is the one Echo asks the child to say.</p>
<ul><li>Is each underlined word a good one for that sound?</li><li>Longer words such as “vegetables”, “pajamas” and “dinosaur”: keep or swap?</li><li>TH words are little words such as “the” and “then”. Are those fine to say on their own?</li><li>Some other words on a page have the sound in the middle or at the end. Is that okay?</li></ul></div></header>
<nav aria-label="Sounds">{nav}</nav><main>{"".join(out)}</main></body></html>''')
