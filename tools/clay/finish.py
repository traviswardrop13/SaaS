"""finish.py <folder of drawn .png> <out folder>: brightens each picture a little and saves it at the app's size (.webp)."""
import sys
from pathlib import Path
from PIL import Image, ImageEnhance
o = Path(sys.argv[2]); o.mkdir(parents=True, exist_ok=True)
for f in sorted(Path(sys.argv[1]).glob('*.png')):
    i = Image.open(f).convert('RGB').resize((768, 768), Image.LANCZOS)
    ImageEnhance.Color(ImageEnhance.Brightness(i).enhance(1.07)).enhance(1.12).save(o / (f.stem + '.webp'), quality=86, method=6)
