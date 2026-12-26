"""Puts all pictures of a folder on one sheet: sheet.py <folder> <columns> <scale>"""
import sys
from pathlib import Path
from PIL import Image

folder, columns, scale = Path(sys.argv[1]), int(sys.argv[2]), float(sys.argv[3])
pictures = [Image.open(f).convert("RGB") for f in sorted(folder.glob("[0-9]*.png"))]
w, h = (int(n * scale) for n in pictures[0].size)
rows = (len(pictures) + columns - 1) // columns
sheet = Image.new("RGB", (columns * (w + 6), rows * (h + 6)), (60, 60, 60))
for i, p in enumerate(pictures):
    sheet.paste(p.resize((w, h), Image.LANCZOS), (i % columns * (w + 6), i // columns * (h + 6)))
sheet.save(folder / "sheet.png")
print(folder / "sheet.png")