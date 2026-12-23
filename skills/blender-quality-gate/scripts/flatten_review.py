"""Flatten transparent review renders for the judge: material/clay on neutral grey, wire on white,
and with --emissive also material on near-black.  python flatten_review.py REVIEW_DIR OUT_DIR [--emissive]"""
import os, sys
from PIL import Image

rv, flat = sys.argv[1], sys.argv[2]
em = "--emissive" in sys.argv[3:]
os.makedirs(flat, exist_ok=True)
for dp, _, fs in os.walk(rv):
    for f in fs:
        if not f.endswith(".png"):
            continue
        im = Image.open(os.path.join(dp, f)).convert("RGBA")
        bgs = [("", (255, 255, 255) if f.startswith("wire") else (150, 152, 156))]
        if em and f.startswith("material"):
            bgs.append(("_dark", (18, 20, 28)))
        for suf, c in bgs:
            bg = Image.new("RGBA", im.size, c + (255,))
            bg.alpha_composite(im)
            bg.convert("RGB").save(os.path.join(flat, f[:-4] + suf + ".png"))
