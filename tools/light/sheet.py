"""Pictures of `main.lua shots` next to each other, each with its name: sheet.py <folder> <out.png> <scale> <scene> <variant>
[<variant> ...] [x0,y0,x1,y1]. Scale 1 is the size on the phone in points; the last one, in points, takes only a part of it"""
import sys
from pathlib import Path
from PIL import Image, ImageDraw, ImageFont

folder, out, scale, scene, *variants = sys.argv[1:]
part = None
if "," in variants[-1]:
    part = [int(float(n) * 3) for n in variants.pop().split(",")]
scale = float(scale)
font = ImageFont.truetype(str(Path(__file__).resolve().parents[2] / "assets" / "SpaceGrotesk-Medium.ttf"), 14)
NAMES = {"today-1": "today", "cheap-1": "her study, no compute"}
pictures = []
for v in variants:
    p = Image.open(Path(folder) / f"{scene}-{v}.png").convert("RGB")
    if part:
        p = p.crop(part)
    pictures.append(p.resize((round(p.width * scale / 3), round(p.height * scale / 3)), Image.LANCZOS))
sheet = Image.new("RGB", (sum(p.width + 6 for p in pictures) - 6, pictures[0].height + 24), (60, 60, 60))
draw, x = ImageDraw.Draw(sheet), 0
for v, p in zip(variants, pictures):
    sheet.paste(p, (x, 24))
    draw.text((x + 6, 3), f"{scene}: {NAMES.get(v, v.replace('-', ' '))}", font=font, fill=(235, 235, 235))
    x += p.width + 6
sheet.save(out)
