# Builds the Moof app's images into OUTDIR: logo.png (the CowiOS pixel logo, 26x24) and the app icons.
import sys
from PIL import Image

out, src = sys.argv[1], sys.argv[2]   # src: site/static/img/logo.png
logo = Image.open(src).convert('RGBA')
logo.save(out + '/logo.png')
for sz, n in ((120, 'AppIcon60x60@2x.png'), (180, 'AppIcon60x60@3x.png')):
    bg = Image.new('RGBA', (sz, sz), (0, 0, 0, 255))
    k = max(1, int(sz * 0.75) // logo.width)
    l = logo.resize((logo.width * k, logo.height * k), Image.NEAREST)
    bg.alpha_composite(l, ((sz - l.width) // 2, (sz - l.height) // 2))
    bg.convert('RGB').save(out + '/' + n)
