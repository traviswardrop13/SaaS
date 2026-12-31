"""preview.py <picture folder> <book id> <out.png>: the whole book on one sheet, words under each picture."""
import html, json, sys
from pathlib import Path
from subprocess import run
here = Path(__file__).resolve(); d = Path(sys.argv[1]).resolve(); b = next(x for x in json.loads((here.parents[2] / 'design/more-books/books.json').read_text()) if x['id'] == sys.argv[2])
cells = [('cover', '<h1>%s</h1>' % html.escape(b['title']))] + [('p%02d' % (i + 1), '<p>%s</p>' % html.escape(p['text'], quote=False)) for i, p in enumerate(b['pages'])]
h = '<!DOCTYPE html><meta charset=utf-8><style>body{margin:0;padding:30px;width:1440px;box-sizing:border-box;background:#fff5e9;color:#272338;font:800 25px/1.3 "Nunito","Baloo 2",sans-serif;display:grid;grid-template-columns:repeat(3,1fr);gap:26px}div{background:#fff;border-radius:24px;overflow:hidden}img{width:100%;display:block}p,h1{margin:0;padding:16px 20px;min-height:66px;text-align:center;font-size:25px}h1{font-size:34px}</style>' + ''.join(f'<div><img src="file://{d}/{n}.webp">{t}</div>' for n, t in cells)
t = d / 'preview.html'; t.write_text(h)
run(['node', '-e', "const{chromium}=require('playwright');(async()=>{const b=await chromium.launch();const p=await b.newPage({viewport:{width:1440,height:900},deviceScaleFactor:1.5});await p.goto('file://'+process.argv[1]);await p.waitForTimeout(400);await p.screenshot({path:process.argv[2],fullPage:true});await b.close()})()", str(t), sys.argv[3]], check=True)
