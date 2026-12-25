"""Render the native manuscripts as an offline, illustrated review next to the project art."""
import json
from pathlib import Path
from html import escape as esc

here = Path(__file__).resolve().parent
root = here.parent
content = root / 'SonaNativePreview/Content'
draft = json.loads((content / 'PositionBooks.json').read_text())
originals = {b['id']: b for b in json.loads((content / 'Books.json').read_text())['books']}
words = json.loads((root / 'tests/Fixtures/position-words.json').read_text())
names = {'i': 'Beginning', 'm': 'Middle', 'f': 'End'}
sounds = list(dict.fromkeys(b['sound'] for b in draft['books']))


def label(sound):
    return {'TH': 'TH · thin', 'THV': 'TH · this'}.get(sound, sound)


def image(scene, alt, size):
    path = scene['art'].replace('/assets/', '../Artwork/')
    assert (here / path).is_file() and alt
    return f'<img width="{size}" height="{size}" loading="lazy" src="{esc(path)}" alt="{esc(alt)}">'


def manuscript(book):
    s, pos = book['sound'], book['position']
    spellings = {w.lower(): w for w in words[s + pos].split()}
    art = originals[book['source']]
    cards = []
    for i, page in enumerate(book['pages'], 1):
        index = page['scene'] - 1
        scene = art['pages'][index]
        alt = scene['alt'] or draft['descriptions'][book['source']][index]
        if page['scene'] == book['coverPage']:
            cover = image(scene, alt, 64)
        word = spellings[page['key']]
        start = next(k for k, c in enumerate(word) if c.isupper())
        end = start + sum(ch.isupper() for ch in word)
        prompt = word[:start] + '<mark>' + word[start:end].lower() + '</mark>' + word[end:]
        cards.append(f'<article>{image(scene, alt, 260)}<div><small>Page {i}</small>'
                     f'<p>{esc(page["text"])}</p><strong>{prompt}</strong></div></article>')
    vocab = ' · '.join(dict.fromkeys(p['key'] for p in book['pages']))
    return (f'<details data-sound="{s}" data-pos="{pos}"><summary>{cover}<span>'
            f'<small>{label(s)} &nbsp; / &nbsp; {names[pos]}</small>'
            f'<b>{esc(book["title"])}</b><span class="vocab">{esc(vocab)}</span></span></summary>'
            f'<div class="pages">{"".join(cards)}</div>'
            f'<footer>Illustrations from <i>{esc(art["title"])}</i></footer></details>')


html = """<!doctype html>
<html lang="en"><meta charset="utf-8">
<meta name="viewport" content="width=device-width,initial-scale=1">
<title>Sona · Word position books</title>
<style>
*{box-sizing:border-box}
body{margin:0;background:#fff7ed;color:#292238;font:16px/1.5 ui-rounded,"Avenir Next",system-ui,sans-serif}
main{max-width:1180px;margin:auto;padding:clamp(16px,4vw,54px)}
small,label{display:block;color:#086b68;font-weight:750;font-size:.79rem;letter-spacing:.055em;text-transform:uppercase}
header small{letter-spacing:.12em}
h1{font:700 clamp(32px,5vw,52px)/1.12 Georgia,serif;margin:.3em 0}
p{margin:0 0 .6em}
header p{max-width:740px;color:#585566}
nav{display:flex;gap:16px;flex-wrap:wrap;align-items:center;padding:18px 0;margin-top:8px}
select{font:inherit;font-weight:700;color:inherit;border:1px solid #d6d0c8;border-radius:14px;background:white;padding:10px 14px;min-width:145px;max-width:100%}
aside{background:#e0f3e9;color:#245551;border-radius:16px;padding:14px 18px;margin-bottom:24px}
aside span{font-size:.92rem}
details{box-shadow:0 2px 6px #4936210a;border:1px solid #ece4d7;border-radius:22px;background:#fff;margin-bottom:16px;overflow:hidden}
summary{cursor:pointer;list-style:none;display:grid;grid-template-columns:70px 1fr auto;gap:16px;padding:20px;align-items:center}
summary::-webkit-details-marker{display:none}
summary:focus-visible{outline-offset:-4px}
summary::after{content:"+";font-size:24px;color:#096c6a}
details[open] summary::after{content:"−"}
summary b{display:block;font-size:1.3rem;line-height:1.25;margin:.12em 0}
.vocab,footer{color:#736678;font-size:.92rem}
img{display:block;object-fit:cover;border-radius:14px}
.pages{display:grid;grid-template-columns:repeat(4,minmax(0,1fr));gap:20px 15px;padding:0 20px}
article{display:flex;flex-direction:column;background:#f9f7f2;border-radius:16px;overflow:hidden}
article img{width:100%;height:auto;aspect-ratio:1;object-fit:contain;background:#f6efe6}
article div{display:flex;flex-direction:column;align-items:start;flex-grow:1;padding:14px}
article p{margin:5px 0 15px}
article strong{font-size:1.25rem;margin-top:auto}
mark{background:#ffdfc2;color:#8c3308;border-radius:4px}
footer{padding:12px 20px 18px}
[hidden]{display:none!important}
@media(max-width:900px){.pages{grid-template-columns:repeat(2,minmax(0,1fr))}}
@media(max-width:540px){.pages{grid-template-columns:1fr;padding:0 12px}summary{grid-template-columns:52px 1fr auto;gap:10px;padding:14px}summary img{width:52px;height:52px}summary b{font-size:1.1rem}select{min-width:120px}nav{gap:12px}}
@media print{main{padding:0}nav,header,aside,details:not([open]){display:none}.pages{grid-template-columns:repeat(4,1fr);gap:8px;padding:0}article{break-inside:avoid}article div{padding:6px}article p{font-size:12px}details{break-before:page;border:none}summary{padding:8px}}
</style>
<main><header><small>Sona &nbsp; / &nbsp; Build 20 &nbsp; / &nbsp; Draft for review</small>
<h1>Word position stories</h1>
<p>Check the picture, the read-aloud line and the practice word on each page. The highlight shows the letters emphasized in the prompt. When practice is on, the reader asks for the word twice.</p></header>
<nav><div><label for="sound">Sound</label><select id="sound">"""
for sound in sounds:
    selected = ' selected' if sound == 'S' else ''
    html += f'<option value="{sound}"{selected}>{label(sound)}</option>'
html += """</select></div><div><label for="pos">Word position</label><select id="pos"><option value="">All positions</option>
<option value="i">Beginning</option><option value="m">Middle</option><option value="f">End</option>
</select></div><output id="count" aria-live="polite"></output></nav><aside id="existing">"""
for s in sounds:
    titles = [esc(b['title']) for b in originals.values() if b['id'] in draft['initialIDs']
              and b['sound'] == s and not b.get('season') and not b.get('opens')]
    html += f'<span data-initial="{s}"><b>Existing beginning books for {label(s)}</b><br>{" · ".join(titles)}</span>'
html += '</aside>\n' + '\n'.join(manuscript(b) for b in draft['books'])
html += """
</main><script>
const sound = document.querySelector('#sound'), position = document.querySelector('#pos');
const books = [...document.querySelectorAll('details')];
function display() {
  const visible = books.filter(b => b.dataset.sound === sound.value && (!position.value || b.dataset.pos === position.value));
  books.forEach(b => { b.hidden = !visible.includes(b); b.open = b === visible[0]; });
  const existing = document.querySelector('#existing');
  existing.hidden = !!position.value && position.value !== 'i';
  existing.querySelectorAll('span').forEach(s => s.hidden = s.dataset.initial !== sound.value);
  document.querySelector('#count').textContent = visible.length === 0 ? 'Beginning books are already on the shelf.' :
    visible.length + (visible.length === 1 ? ' new story' : ' new stories') + ' · ' + visible.length * 8 + ' pages';
}
sound.onchange = position.onchange = display;
display();
</script></html>"""
(here / 'PositionBooks.html').write_text(html)
print(f"Rendered {len(draft['books'])} stories for {len(sounds)} sounds.")
