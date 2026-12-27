"""Sinh biểu tượng app TNP Vision cho Android: con mắt vàng có ba vạch âm thanh trên nền đen.

Chạy lại khi muốn đổi biểu tượng: python tool/tao_bieu_tuong.py
- mipmap-*/ic_launcher.png: biểu tượng kiểu cũ (Android 7 trở xuống), vuông bo góc.
- mipmap-*/ic_launcher_foreground.png + mipmap-anydpi-v26/ic_launcher.xml: biểu tượng thích ứng
  (Android 8 trở lên), launcher tự cắt hình tròn / vuông bo góc theo máy.
Hình do script tự vẽ nên không vướng bản quyền.
"""
from pathlib import Path

from PIL import Image, ImageDraw

RES = Path(__file__).resolve().parent.parent / "android" / "app" / "src" / "main" / "res"
YELLOW = (255, 214, 10, 255)  # #FFD60A
INK = (11, 11, 15, 255)  # #0B0B0F, trùng ic_launcher_background trong values/colors.xml
S = 1024  # vẽ lớn rồi thu nhỏ cho mịn

# Hình gốc vẽ trên khung 100x100: viền mắt là bốn đoạn cong Bezier bậc ba.
EYE = [
    ((6, 50), (20, 27), (34, 18), (50, 18)),
    ((50, 18), (66, 18), (80, 27), (94, 50)),
    ((94, 50), (80, 73), (66, 82), (50, 82)),
    ((50, 82), (34, 82), (20, 73), (6, 50)),
]
BARS = [((33, 44), (33, 56)), ((50, 35), (50, 65)), ((67, 44), (67, 56))]


def bezier(p0, p1, p2, p3, n: int = 400):
    for i in range(n + 1):
        t = i / n
        a, b, c, d = (1 - t) ** 3, 3 * t * (1 - t) ** 2, 3 * t * t * (1 - t), t ** 3
        yield tuple(a * w + b * x + c * y + d * z for w, x, y, z in zip(p0, p1, p2, p3))


def glyph(draw: ImageDraw.ImageDraw, size: float) -> None:
    """Vẽ hình mắt vào giữa khung S, cạnh khung 100x100 thu về `size` điểm ảnh."""
    k, o = size / 100, (S - size) / 2

    def dot(p, width):
        x, y, r = o + p[0] * k, o + p[1] * k, width * k / 2
        draw.ellipse([x - r, y - r, x + r, y + r], fill=YELLOW)

    for curve in EYE:
        for p in bezier(*curve):
            dot(p, 9)
    for (x, top), (_, bottom) in BARS:
        for i in range(201):
            dot((x, top + (bottom - top) * i / 200), 10)


def legacy(size: int) -> Image.Image:
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(im)
    d.rounded_rectangle([0, 0, S - 1, S - 1], radius=230, fill=INK)
    glyph(d, S * 0.74)
    return im.resize((size, size), Image.LANCZOS)


def foreground(size: int) -> Image.Image:
    # Khung 108dp, vùng an toàn là hình tròn 66dp ở giữa: 0,61 thì hai khóe mắt vẫn nằm trong.
    im = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    glyph(ImageDraw.Draw(im), S * 0.61)
    return im.resize((size, size), Image.LANCZOS)


DENSITIES = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}
for name, f in DENSITIES.items():
    folder = RES / f"mipmap-{name}"
    folder.mkdir(parents=True, exist_ok=True)
    legacy(int(48 * f)).save(folder / "ic_launcher.png")
    foreground(int(108 * f)).save(folder / "ic_launcher_foreground.png")

(RES / "mipmap-anydpi-v26").mkdir(exist_ok=True)
(RES / "mipmap-anydpi-v26" / "ic_launcher.xml").write_text(
    """<?xml version="1.0" encoding="utf-8"?>
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@mipmap/ic_launcher_foreground" />
    <monochrome android:drawable="@mipmap/ic_launcher_foreground" />
</adaptive-icon>
""",
    encoding="utf-8",
)
legacy(512).save(Path(__file__).resolve().parent.parent / "docs" / "anh-giao-dien" / "bieu-tuong.png")
print("Đã ghi biểu tượng vào", RES)
