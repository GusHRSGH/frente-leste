"""The metal of the grand campaign's interface: counters, panels and buttons, painted plate by plate.
    ../ComfyUI_windows_portable/python_embeded/python.exe tools/campaign_ui.py        then --import  (it needs scipy)
Writes assets/campaign/ui/*.png."""
import os
import numpy as np
from PIL import Image, ImageDraw, ImageFilter
OUT = os.path.join(os.path.dirname(os.path.abspath(__file__)), "../assets/campaign/ui")
os.makedirs(OUT, exist_ok=True)
rng = np.random.default_rng(7)
Q = 4

def grain(w, h, along, across):
    a = Image.fromarray((rng.random((h, w)) * 255).astype(np.uint8)).filter(ImageFilter.BoxBlur(0))
    a = np.asarray(a, np.float32)
    k = np.ones(along) / along
    a = np.apply_along_axis(lambda r: np.convolve(r, k, "same"), 1, a)
    if across > 1: a = np.apply_along_axis(lambda r: np.convolve(r, np.ones(across) / across, "same"), 0, a)
    a -= a.mean()
    return a / (a.std() + 1e-6)

def plate(name, w, h, base, r=5, alpha=1.0, bevel=.30, worn=.0, rivets=0, line=None, scale=1, streak=.018, mid=1.0):
    """A plate of painted steel: lit from above, its edge bevelled, its paint rubbed off at the rim."""
    W, H = w * Q, h * Q
    m = Image.new("L", (W, H), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, W - 1, H - 1], r * Q, fill=255)
    y = np.linspace(0, 1, h)[:, None]
    col = np.ones((h, w, 3), np.float32) * np.array(base, np.float32)
    col *= (1.10 - .26 * y)[..., None] * mid
    g = grain(w, h, max(3, w // 3), 1)
    col *= (1 + g * streak)[..., None]
    from scipy.ndimage import distance_transform_edt, gaussian_filter
    big = np.asarray(m.resize((w, h), Image.LANCZOS), np.float32) / 255
    d = distance_transform_edt(np.pad(big > .5, 1))[1:-1, 1:-1]
    up = gaussian_filter(big, 1.0)
    gy = np.gradient(up, axis=0)
    edge = np.clip(1 - (d - 1) / 2.0, 0, 1)
    col += (np.clip(gy * 2.2, -1, 1) * bevel * edge)[..., None]
    if worn > 0:
        n = gaussian_filter(rng.standard_normal((h, w)), 1.1); n /= n.std()
        rub = np.clip((n + 2.0 * np.clip(1 - d / 5, 0, 1) - 2.15) * 1.4, 0, 1) * worn
        col = col * (1 - rub[..., None]) + np.array([.46, .45, .42]) * rub[..., None]
    if line is not None:
        k = np.clip(1 - np.abs(d - 3.4) / .9, 0, 1)[..., None]
        col = col * (1 - k * line[3]) + np.array(line[:3]) * k * line[3]
    im = Image.fromarray((np.dstack([col.clip(0, 1), big * alpha]) * 255).round().astype(np.uint8), "RGBA")
    if rivets:
        dr = ImageDraw.Draw(im)
        for x in (rivets, w - 1 - rivets):
            for yy in (rivets, h - 1 - rivets):
                dr.ellipse([x - 2, yy - 2, x + 2, yy + 2], fill=(18, 19, 20, 235))
                dr.ellipse([x - 2, yy - 2, x + 1, yy + 1], fill=(104, 106, 104, 255))
    im.save(os.path.join(OUT, name + ".png"))

amber = (.88, .57, .22)
plate("token_0", 200, 128, (.235, .300, .365), r=9, worn=.75, bevel=.5, line=(.80, .84, .86, .35), streak=.03)
plate("token_1", 200, 128, (.395, .130, .100), r=9, worn=.75, bevel=.5, line=(.92, .78, .62, .35), streak=.03)
plate("token_dark", 200, 128, (.17, .17, .165), r=9, worn=.5, bevel=.4, streak=.03)
plate("panel", 192, 192, (.078, .086, .094), r=4, alpha=.965, rivets=9, line=(.55, .56, .54, .26), bevel=.22)
plate("bar", 192, 64, (.090, .098, .106), r=3, alpha=.975, line=(.55, .56, .54, .20), bevel=.24)
plate("well", 96, 48, (.040, .044, .050), r=3, alpha=.92, bevel=-.16, streak=.008)
plate("button", 96, 48, (.150, .162, .172), r=3, bevel=.26, streak=.015)
plate("button_hot", 96, 48, (.215, .228, .236), r=3, bevel=.34, line=(*amber, .55), streak=.015)
plate("button_on", 96, 48, (.330, .205, .085), r=3, bevel=.36, line=(*amber, .95), streak=.015)
plate("button_off", 96, 48, (.085, .090, .096), r=3, bevel=.08, alpha=.8, streak=.008)
plate("strong", 96, 48, (.44, .105, .070), r=3, bevel=.36, line=(.95, .62, .40, .55), streak=.02)
plate("strong_hot", 96, 48, (.58, .150, .095), r=3, bevel=.42, line=(1.0, .75, .5, .8), streak=.02)
# the soft shade a counter throws
s = Image.new("L", (232, 160), 0)
ImageDraw.Draw(s).rounded_rectangle([20, 20, 211, 139], 10, fill=255)
s = s.filter(ImageFilter.GaussianBlur(9))
Image.merge("RGBA", [Image.new("L", s.size, 0)] * 3 + [s.point(lambda v: int(v * .72))]).save(os.path.join(OUT, "shade.png"))

def icon(name, draw):
    im = Image.new("L", (96 * Q, 96 * Q), 0)
    draw(ImageDraw.Draw(im), lambda *p: [v * Q for v in p])
    im = im.resize((96, 96), Image.LANCZOS)
    Image.merge("RGBA", [Image.new("L", im.size, 255)] * 3 + [im]).save(os.path.join(OUT, name + ".png"))

def steel(d, k):
    for x, y in ((14, 56), (50, 56), (32, 30)): d.polygon(k(x, y + 20, x + 8, y, x + 26, y, x + 34, y + 20), fill=255)
def oil(d, k):
    d.rounded_rectangle(k(24, 14, 72, 84), 8 * Q, fill=255)
    for y in (32, 62): d.rectangle(k(20, y, 76, y + 5), fill=255); d.rectangle(k(24, y + 5, 72, y + 8), fill=0)
def food(d, k):
    d.rectangle(k(46, 30, 50, 90), fill=255)
    for y in range(8, 62, 13):
        d.ellipse(k(28, y + 4, 46, y + 16), fill=255); d.ellipse(k(50, y + 4, 68, y + 16), fill=255)
    d.ellipse(k(42, 2, 54, 20), fill=255)
def men(d, k):
    d.pieslice(k(24, 8, 72, 56), 180, 360, fill=255); d.rounded_rectangle(k(16, 30, 80, 38), 4 * Q, fill=255)
    d.pieslice(k(30, 24, 66, 62), 0, 180, fill=255); d.pieslice(k(10, 62, 86, 130), 180, 360, fill=255)
def industry(d, k):
    d.polygon(k(10, 86, 10, 50, 32, 36, 32, 50, 54, 36, 54, 50, 62, 45, 64, 12, 76, 12, 80, 50, 86, 50, 86, 86), fill=255)
def train(d, k):
    d.rounded_rectangle(k(22, 10, 74, 72), 10 * Q, fill=255); d.rectangle(k(30, 20, 66, 40), fill=0)
    for x in (32, 56): d.ellipse(k(x, 54, x + 8, 62), fill=0)
    d.line(k(30, 72, 16, 90), fill=255, width=6 * Q); d.line(k(66, 72, 80, 90), fill=255, width=6 * Q); d.line(k(22, 82, 74, 82), fill=255, width=5 * Q)
def battle(d, k):
    for a, b in (((18, 14), (76, 76)), ((78, 14), (20, 76))):
        d.line(k(*a, *b), fill=255, width=9 * Q)
    d.line(k(58, 80, 80, 58), fill=255, width=7 * Q); d.line(k(38, 80, 16, 58), fill=255, width=7 * Q)
def cut(d, k):
    d.ellipse(k(10, 10, 86, 86), outline=255, width=9 * Q); d.rectangle(k(43, 24, 53, 54), fill=255); d.ellipse(k(42, 62, 54, 74), fill=255)
def idle(d, k):
    d.polygon(k(22, 10, 74, 10, 74, 20, 54, 48, 74, 76, 74, 86, 22, 86, 22, 76, 42, 48, 22, 20), fill=255)
def star(d, k):
    import math
    p = []
    for i in range(10):
        r = 42 if i % 2 == 0 else 17
        a = -math.pi / 2 + i * math.pi / 5
        p += [48 + r * math.cos(a), 50 + r * math.sin(a)]
    d.polygon(k(*p), fill=255)
def clear(d, k):
    import math
    d.ellipse(k(30, 30, 66, 66), fill=255)
    for i in range(8):
        a = i * math.pi / 4
        d.line(k(48 + 26 * math.cos(a), 48 + 26 * math.sin(a), 48 + 40 * math.cos(a), 48 + 40 * math.sin(a)), fill=255, width=6 * Q)
def cloud(d, k, y=0):
    d.ellipse(k(12, 40 + y, 48, 74 + y), fill=255); d.ellipse(k(28, 22 + y, 70, 66 + y), fill=255); d.ellipse(k(54, 38 + y, 88, 74 + y), fill=255); d.rectangle(k(30, 50 + y, 70, 74 + y), fill=255)
def rain(d, k):
    cloud(d, k, -14)
    for x in (28, 48, 68): d.line(k(x, 66, x - 8, 88), fill=255, width=5 * Q)
def storm(d, k):
    cloud(d, k, -14); d.polygon(k(52, 62, 34, 82, 46, 82, 40, 96, 62, 74, 50, 74), fill=255)
for f in (steel, oil, food, men, industry, train, battle, cut, idle, star, clear, cloud, rain, storm): icon("i_" + f.__name__, f)
def arm(d, k):
    d.rounded_rectangle(k(6, 26, 90, 70), 22 * Q, outline=255, width=8 * Q)
def foot(d, k):
    d.line(k(6, 20, 90, 76), fill=255, width=8 * Q); d.line(k(90, 20, 6, 76), fill=255, width=8 * Q)
for f in (arm, foot): icon("s_" + f.__name__, f)
def pause(d, k): d.rectangle(k(24, 16, 42, 80), fill=255); d.rectangle(k(54, 16, 72, 80), fill=255)
def tri(d, k, xs, w):
    for x in xs: d.polygon(k(x, 18, x + w, 48, x, 78), fill=255)
icon("t_0", pause); icon("t_1", lambda d, k: tri(d, k, (30,), 44)); icon("t_2", lambda d, k: tri(d, k, (16, 48), 34)); icon("t_3", lambda d, k: tri(d, k, (6, 34, 62), 29))
print(sorted(os.listdir(OUT)))
