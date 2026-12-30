"""Draws Media/dot.tga: the small gold stud that marks the other places an item quest's item drops.
Usage: python3 -I tools/art/dot.py <output .tga> [round|diamond]     (needs Pillow)
"""
import math, sys
from PIL import Image
N, S = 16, 16      # texture size, samples per pixel across
R = 5.8            # the stud's radius (half diagonal x 0.8 for the diamond)
def lerp(a, b, t): return tuple(a[i] + (b[i] - a[i]) * t for i in range(3))
LIGHT, GOLD, DEEP, RIM = (255, 240, 170), (255, 205, 60), (190, 120, 20), (58, 32, 6)
def sample(x, y, shape):
    dist = (lambda a, b: math.hypot(a, b)) if shape == "round" else (lambda a, b: (abs(a) + abs(b)) * 0.8)
    d = dist(x, y)
    if d <= R:
        if d > R - 1.15: return RIM, 0.95
        if shape == "round":
            t = max(0, min(1, (x * 0.5 + y + R) / (2 * R)))
            c = lerp(LIGHT, GOLD, min(1, t * 2.2)) if t < 0.45 else lerp(GOLD, DEEP, (t - 0.45) / 0.55)
        else:      # four facets, lit from above left
            c = (LIGHT if x < 0 else GOLD) if y < 0 else ((235, 170, 40) if x < 0 else DEEP)
        return c, 1
    s = dist(x, y - 0.4)          # a soft shadow round it instead of a hard edge
    return (0, 0, 0), max(0, 0.5 * (1 - (s - R) / 2.0)) if s < R + 2.0 else 0
def draw(shape):
    im = Image.new("RGBA", (N, N))
    for py in range(N):
        for px in range(N):
            r = g = b = a = 0
            for i in range(S):
                for j in range(S):
                    c, k = sample(px + (i + .5) / S - N / 2, py + (j + .5) / S - N / 2, shape)
                    r += c[0] * k; g += c[1] * k; b += c[2] * k; a += k
            im.putpixel((px, py), tuple(int(v / a + .5) for v in (r, g, b)) + (int(255 * a / S / S + .5),) if a else (0, 0, 0, 0))
    return im
if __name__ == "__main__":
    draw(sys.argv[2] if len(sys.argv) > 2 else "diamond").save(sys.argv[1])
