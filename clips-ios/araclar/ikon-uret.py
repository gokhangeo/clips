#!/usr/bin/env python3
"""Clips uygulama ikonlarını üretir (yalnızca Pillow gerekir: pip install pillow).
Ana ikon + 3 alternatif ikon, 1024x1024, saydamlıksız PNG -> Clips/Resources/Assets.xcassets/*.appiconset
Tasarım araclar/ikon.svg ile aynıdır: geçişli arka plan + beyaz, -24° eğik ataç.
Kullanım (Windows/Linux/macOS):  python araclar/ikon-uret.py"""
import json, math, os
from PIL import Image, ImageDraw, ImageFilter

KOK = os.path.join(os.path.dirname(os.path.abspath(__file__)), "..")
ASSETS = os.path.join(KOK, "Clips", "Resources", "Assets.xcassets")
S = 4  # süper örnekleme
N = 1024 * S

IKONLAR = {
    "AppIcon": ("#8A5CFF", "#3D7BFF"),
    "AppIcon-Gece": ("#2A2F5C", "#0B0D1A"),
    "AppIcon-Gunes": ("#FFB020", "#FF3D7F"),
    "AppIcon-Nane": ("#2BC48A", "#0FA3A3"),
}


def renk(h):
    h = h.lstrip("#")
    return tuple(int(h[i:i + 2], 16) for i in (0, 2, 4))


def gecis(c1, c2):
    a, b = renk(c1), renk(c2)
    kucuk = Image.new("RGB", (256, 256))
    px = kucuk.load()
    for y in range(256):
        for x in range(256):
            t = (x + y) / 510
            px[x, y] = tuple(int(a[i] + (b[i] - a[i]) * t) for i in range(3))
    img = kucuk.resize((N, N), Image.BICUBIC)
    # sol üstte yumuşak parıltı
    parilti = Image.new("L", (N, N), 0)
    ImageDraw.Draw(parilti).ellipse((-N * 0.3, -N * 0.4, N * 0.9, N * 0.75), fill=70)
    parilti = parilti.filter(ImageFilter.GaussianBlur(N * 0.12))
    beyaz = Image.new("RGB", (N, N), (255, 255, 255))
    return Image.composite(beyaz, img, parilti)


def atac(renk_, kalinlik):
    """SVG'deki yol: M452 650 L452 330 A60 L572 720 A90 L392 290 A120 L632 640"""
    k = Image.new("L", (N, N), 0)
    d = ImageDraw.Draw(k)
    w = kalinlik * S
    r = w / 2

    def p(v):
        return v * S

    def cizgi(x1, y1, x2, y2):
        d.line((p(x1), p(y1), p(x2), p(y2)), fill=255, width=int(w))
        for x, y in ((x1, y1), (x2, y2)):
            d.ellipse((p(x) - r, p(y) - r, p(x) + r, p(y) + r), fill=255)

    def yay(cx, cy, rad, ust):
        bbox = (p(cx - rad) - r, p(cy - rad) - r, p(cx + rad) + r, p(cy + rad) + r)
        bas, son = (180, 360) if ust else (0, 180)
        d.arc(bbox, bas, son, fill=255, width=int(w))

    cizgi(452, 650, 452, 330)
    yay(512, 330, 60, True)
    cizgi(572, 330, 572, 720)
    yay(482, 720, 90, False)
    cizgi(392, 720, 392, 290)
    yay(512, 290, 120, True)
    cizgi(632, 290, 632, 640)
    return k.rotate(24, resample=Image.BICUBIC, center=(N / 2, N / 2))


def uret(ad, c1, c2):
    img = gecis(c1, c2)
    maske = atac((255, 255, 255), 50)
    golge = maske.filter(ImageFilter.GaussianBlur(10 * S))
    golge_kay = Image.new("L", (N, N), 0)
    golge_kay.paste(golge, (10 * S, 18 * S))
    img = Image.composite(Image.new("RGB", (N, N), (0, 0, 0)), img, golge_kay.point(lambda v: int(v * 0.22)))
    img = Image.composite(Image.new("RGB", (N, N), (255, 255, 255)), img, maske)
    img = img.resize((1024, 1024), Image.LANCZOS)
    klasor = os.path.join(ASSETS, ad + ".appiconset")
    os.makedirs(klasor, exist_ok=True)
    img.save(os.path.join(klasor, "icon-1024.png"), optimize=True)
    json.dump({"images": [{"filename": "icon-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"}],
               "info": {"author": "xcode", "version": 1}}, open(os.path.join(klasor, "Contents.json"), "w"), indent=2)
    print(ad, "tamam")


if __name__ == "__main__":
    for ad, (c1, c2) in IKONLAR.items():
        uret(ad, c1, c2)
