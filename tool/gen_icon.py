"""Draws the launcher icon from the Material phone glyph.

Usage: python3 tool/gen_icon.py <MaterialIcons-Regular.otf>   (needs Pillow)
"""
import os, sys
from PIL import Image, ImageDraw, ImageFont

GLYPH, BLUE = chr(0xE126), (59, 108, 180, 255)  # Icons.call
RES = 'android/app/src/main/res'

def draw(size, glyph_part, back):
    big = size * 4
    img = Image.new('RGBA', (big, big), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    if back:
        d.ellipse((0, 0, big - 1, big - 1), fill=BLUE)
    font = ImageFont.truetype(sys.argv[1], int(big * glyph_part))
    d.text((big / 2, big / 2), GLYPH, font=font, fill='white', anchor='mm')
    return img.resize((size, size), Image.LANCZOS)

for name, scale in dict(mdpi=1, hdpi=1.5, xhdpi=2, xxhdpi=3, xxxhdpi=4).items():
    folder = f'{RES}/mipmap-{name}'
    os.makedirs(folder, exist_ok=True)
    draw(int(48 * scale), 0.6, True).save(f'{folder}/ic_launcher.png')
    draw(int(108 * scale), 0.42, False).save(f'{folder}/ic_launcher_foreground.png')
os.makedirs(f'{RES}/mipmap-anydpi-v26', exist_ok=True)
with open(f'{RES}/mipmap-anydpi-v26/ic_launcher.xml', 'w') as f:
    f.write('''<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background"/>
    <foreground android:drawable="@mipmap/ic_launcher_foreground"/>
    <monochrome android:drawable="@mipmap/ic_launcher_foreground"/>
</adaptive-icon>
''')
with open(f'{RES}/values/ic_launcher_background.xml', 'w') as f:
    f.write('''<?xml version="1.0" encoding="utf-8"?>
<resources>
    <color name="ic_launcher_background">#3B6CB4</color>
</resources>
''')

# Play Store icon (square, Google rounds it), website icon, feature graphic.
os.makedirs('store', exist_ok=True)
square = Image.new('RGBA', (512, 512), BLUE)
glyph = draw(512, 0.58, False)
square.alpha_composite(glyph)
square.save('store/icon-512.png')
draw(192, 0.6, True).save('docs/icon.png')
banner = Image.new('RGBA', (1024, 500), BLUE)
banner.alpha_composite(draw(300, 0.8, False), (70, 100))
fonts = os.path.dirname(sys.argv[1])
d = ImageDraw.Draw(banner)
d.text((400, 205), 'NoteDial', font=ImageFont.truetype(f'{fonts}/Roboto-Medium.ttf', 110), fill='white', anchor='lm')
d.text((404, 305), 'Calls, notes and chat', font=ImageFont.truetype(f'{fonts}/Roboto-Regular.ttf', 48), fill='white', anchor='lm')
banner.convert('RGB').save('store/feature-1024x500.png')
