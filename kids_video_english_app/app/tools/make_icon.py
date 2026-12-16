"""Sinh ảnh nguồn icon app "Bé Vui Tiếng Anh Video" từ linh vật Momo.

Cách dùng (trong thư mục app/):
    python tools/make_icon.py
    dart run flutter_launcher_icons

Ghi ra tools/icon/:
    app_icon.png             1024x1024: nền xanh ngọc + vầng sáng + Momo + huy hiệu nút Play (icon thường)
    app_icon_background.png  1024x1024: nền xanh ngọc (adaptive background)
    app_icon_foreground.png  1024x1024: trong suốt, Momo + Play nằm trong vùng an toàn adaptive (~66%)
"""
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "assets" / "images" / "common" / "momo_wave.png"
OUT = ROOT / "tools" / "icon"
SIZE = 1024

TOP = (64, 196, 214)      # xanh ngọc sáng
BOTTOM = (26, 128, 170)   # xanh biển
GLOW = (255, 247, 205)
PLAY_BG = (255, 112, 87)  # cam san hô
WHITE = (255, 255, 255)


def background() -> Image.Image:
    bg = Image.new("RGB", (SIZE, SIZE))
    px = bg.load()
    for y in range(SIZE):
        t = y / (SIZE - 1)
        c = tuple(round(TOP[i] + (BOTTOM[i] - TOP[i]) * t) for i in range(3))
        for x in range(SIZE):
            px[x, y] = c
    bg = bg.convert("RGBA")
    glow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    d = ImageDraw.Draw(glow)
    r = int(SIZE * 0.36)
    cx, cy = SIZE // 2, int(SIZE * 0.47)
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=GLOW + (150,))
    glow = glow.filter(ImageFilter.GaussianBlur(SIZE * 0.06))
    return Image.alpha_composite(bg, glow)


def momo(scale: float) -> Image.Image:
    src = Image.open(SRC).convert("RGBA")
    src = src.crop(src.getchannel("A").getbbox())
    h = int(SIZE * scale)
    w = round(src.width * h / src.height)
    return src.resize((w, h), Image.LANCZOS)


def play_badge(diameter: int) -> Image.Image:
    ss = 4  # supersample để viền mịn
    D = diameter * ss
    im = Image.new("RGBA", (D, D), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.ellipse((0, 0, D - 1, D - 1), fill=WHITE + (255,))
    b = int(D * 0.07)
    d.ellipse((b, b, D - 1 - b, D - 1 - b), fill=PLAY_BG + (255,))
    # tam giác Play, lệch phải nhẹ cho cân thị giác
    cx, cy, s = D * 0.54, D / 2, D * 0.24
    d.polygon([(cx - s * 0.8, cy - s), (cx - s * 0.8, cy + s), (cx + s, cy)], fill=WHITE + (255,))
    return im.resize((diameter, diameter), Image.LANCZOS)


def compose(canvas: Image.Image, momo_scale: float, badge_frac: float, badge_center: tuple) -> Image.Image:
    m = momo(momo_scale)
    canvas.alpha_composite(m, ((SIZE - m.width) // 2, (SIZE - m.height) // 2 - int(SIZE * 0.02)))
    bd = int(SIZE * badge_frac)
    badge = play_badge(bd)
    shadow = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    bx, by = int(SIZE * badge_center[0] - bd / 2), int(SIZE * badge_center[1] - bd / 2)
    ImageDraw.Draw(shadow).ellipse((bx + 8, by + 14, bx + bd + 8, by + bd + 14), fill=(0, 0, 0, 70))
    canvas.alpha_composite(shadow.filter(ImageFilter.GaussianBlur(10)))
    canvas.alpha_composite(badge, (bx, by))
    return canvas


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    full = compose(background(), 0.80, 0.30, (0.76, 0.76))
    full.convert("RGB").save(OUT / "app_icon.png")
    background().convert("RGB").save(OUT / "app_icon_background.png")
    fg = Image.new("RGBA", (SIZE, SIZE), (0, 0, 0, 0))
    compose(fg, 0.56, 0.21, (0.67, 0.67)).save(OUT / "app_icon_foreground.png")
    print("Icon written to", OUT)


if __name__ == "__main__":
    main()
