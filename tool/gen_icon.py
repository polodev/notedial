"""Draws the launcher icon: a note page with the Material phone glyph cut out.

Usage: python3 tool/gen_icon.py <MaterialIcons-Regular.otf>   (needs Pillow)
"""
import os, sys
from PIL import Image, ImageChops, ImageDraw, ImageFont

GLYPH, GREEN = chr(0xE126), (37, 211, 102, 255)  # Icons.call
RES = 'android/app/src/main/res'

def draw(size, part, back):
    """The page takes up [part] of the height. The background shows through the phone."""
    big = size * 4
    img = Image.new('RGBA', (big, big), (0, 0, 0, 0))
    if back:
        ImageDraw.Draw(img).ellipse((0, 0, big - 1, big - 1), fill=GREEN)
    high, wide = big * part, big * part * 0.86
    x, y = (big - wide) / 2, (big - high) / 2
    fold, gap, round_ = high * 0.24, high * 0.035, high * 0.11

    page = Image.new('L', (big, big), 0)
    d = ImageDraw.Draw(page)
    d.rounded_rectangle((x, y, x + wide, y + high), round_, fill=255)
    d.polygon([(x + wide - fold, y + high + 2), (x + wide + 2, y + high + 2),
               (x + wide + 2, y + high - fold)], fill=0)
    corner = Image.new('L', (big, big), 0)
    ImageDraw.Draw(corner).polygon([(x + wide - fold, y + high), (x + wide, y + high - fold),
                                    (x + wide - fold, y + high - fold)], fill=255)
    around = Image.new('L', (big, big), 0)
    ImageDraw.Draw(around).rectangle((x + wide - fold - gap, y + high - fold - gap, big, big), fill=255)
    page = ImageChops.lighter(ImageChops.subtract(page, around), corner)

    font = ImageFont.truetype(sys.argv[1], int(high * 0.66))
    ImageDraw.Draw(page).text((x + wide * 0.47, y + high * 0.42), GLYPH, font=font, fill=0, anchor='mm')
    img.paste(Image.new('RGBA', (big, big), 'white'), (0, 0), page)
    return img.resize((size, size), Image.LANCZOS)

for name, scale in dict(mdpi=1, hdpi=1.5, xhdpi=2, xxhdpi=3, xxxhdpi=4).items():
    folder = f'{RES}/mipmap-{name}'
    os.makedirs(folder, exist_ok=True)
    draw(int(48 * scale), 0.58, True).save(f'{folder}/ic_launcher.png')
    draw(int(108 * scale), 0.4, False).save(f'{folder}/ic_launcher_foreground.png')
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
    <color name="ic_launcher_background">#25D366</color>
</resources>
''')

# Play Store icon (square, Google rounds it), website icon, feature graphic.
os.makedirs('store', exist_ok=True)
square = Image.new('RGBA', (512, 512), GREEN)
glyph = draw(512, 0.56, False)
square.alpha_composite(glyph)
square.save('store/icon-512.png')
draw(192, 0.58, True).save('docs/icon.png')
banner = Image.new('RGBA', (1024, 500), GREEN)
banner.alpha_composite(draw(300, 0.8, False), (70, 100))
fonts = os.path.dirname(sys.argv[1])
d = ImageDraw.Draw(banner)
d.text((400, 205), 'NoteDial', font=ImageFont.truetype(f'{fonts}/Roboto-Medium.ttf', 110), fill='white', anchor='lm')
d.text((404, 305), 'Calls, notes and chat', font=ImageFont.truetype(f'{fonts}/Roboto-Regular.ttf', 48), fill='white', anchor='lm')
banner.convert('RGB').save('store/feature-1024x500.png')
