"""Draws the app icon: a stack of colorful passes on a warm gradient. Run with python3 tools/make_icon.py."""
from PIL import Image, ImageDraw, ImageFilter
import sys

S = 4  # supersample, then shrink for smooth edges
N = 1024 * S


def gradient(top, bottom):
    img = Image.new("RGB", (N, N))
    draw = ImageDraw.Draw(img)
    for y in range(N):
        t = y / (N - 1)
        draw.line([(0, y), (N, y)], fill=tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)))
    return img


def card(width, height, color, radius):
    layer = Image.new("RGBA", (width, height), (0, 0, 0, 0))
    ImageDraw.Draw(layer).rounded_rectangle([0, 0, width - 1, height - 1], radius=radius, fill=color)
    return layer


def place(base, layer, x, y, angle, shadow=True):
    rotated = layer.rotate(angle, resample=Image.BICUBIC, expand=True)
    if shadow:
        alpha = rotated.split()[3]
        soft = Image.new("RGBA", rotated.size, (20, 10, 40, 0))
        soft.putalpha(alpha.point(lambda a: int(a * 0.35)))
        soft = soft.filter(ImageFilter.GaussianBlur(18 * S))
        base.alpha_composite(soft, (x - rotated.width // 2, y - rotated.height // 2 + 24 * S))
    base.alpha_composite(rotated, (x - rotated.width // 2, y - rotated.height // 2))


base = gradient((255, 138, 92), (196, 45, 120)).convert("RGBA")
w, h, r = 560 * S, 360 * S, 56 * S
cx = N // 2

place(base, card(w, h, (83, 70, 220, 255), r), cx - 40 * S, 380 * S, 12)
place(base, card(w, h, (32, 190, 160, 255), r), cx + 10 * S, 470 * S, 4)

front = card(w, h, (255, 255, 255, 255), r)
d = ImageDraw.Draw(front)
# a notch on each side, like a ticket stub
for x in (0, w):
    d.ellipse([x - 30 * S, h * 0.42 - 30 * S, x + 30 * S, h * 0.42 + 30 * S], fill=(0, 0, 0, 0))
d.rounded_rectangle([52 * S, 52 * S, 132 * S, 132 * S], radius=22 * S, fill=(255, 120, 90, 255))
d.rounded_rectangle([160 * S, 66 * S, 400 * S, 98 * S], radius=16 * S, fill=(40, 36, 60, 255))
d.rounded_rectangle([52 * S, 200 * S, 300 * S, 228 * S], radius=14 * S, fill=(200, 198, 212, 255))
d.rounded_rectangle([52 * S, 256 * S, 230 * S, 284 * S], radius=14 * S, fill=(200, 198, 212, 255))
# a little QR-ish block
q0x, q0y, cell = 380 * S, 190 * S, 26 * S
pattern = ["1101", "1011", "0110", "1101"]
for row, bits in enumerate(pattern):
    for col, bit in enumerate(bits):
        if bit == "1":
            d.rectangle([q0x + col * cell, q0y + row * cell, q0x + (col + 1) * cell - 3 * S, q0y + (row + 1) * cell - 3 * S],
                        fill=(40, 36, 60, 255))
place(base, front, cx + 30 * S, 600 * S, -6)

icon = base.convert("RGB").resize((1024, 1024), Image.LANCZOS)
icon.save(sys.argv[1] if len(sys.argv) > 1 else "icon.png", optimize=True)
