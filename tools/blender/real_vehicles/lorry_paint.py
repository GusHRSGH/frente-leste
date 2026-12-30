"""Vidro, grade do radiador, faróis, frestas e rodas do Opel Blitz e do ZiS-5, pintados na textura já assada.

    python tools/blender/real_vehicles/lorry_paint.py [opel_blitz zis5]      (Python comum: numpy e Pillow)

O modelo livre veio com essas partes fechadas e na cor da lataria. Cada ponto da textura sabe onde fica no caminhão
(metros do modelo, -Z frente), então o desenho é feito nas medidas do caminhão e segue a curva da chapa.
Rode UMA vez depois de assar a textura de novo, depois `--import` e refaça os retratos (`tools/unit_portraits.gd`).
"""
import json, os, struct, sys
import numpy as np
from PIL import Image

HERE = os.path.dirname(os.path.abspath(__file__)); DIR = os.path.join(HERE, "..", "..", "..", "assets", "models", "vehicles")


def surface(name, n):
    """Para cada texel: posição, normal e de que peça é (0 = nada)."""
    raw = open(os.path.join(DIR, name + ".glb"), "rb").read(); L = struct.unpack("<I", raw[12:16])[0]; j = json.loads(raw[20:20 + L]); b = raw[28 + L:]
    def rd(i):
        a = j["accessors"][i]; v = j["bufferViews"][a["bufferView"]]; w = {"SCALAR": 1, "VEC2": 2, "VEC3": 3}[a["type"]]; t = {5126: "<f4", 5123: "<u2", 5125: "<u4"}[a["componentType"]]
        return np.frombuffer(b, t, a["count"] * w, v.get("byteOffset", 0) + a.get("byteOffset", 0)).reshape(-1, w)
    pos = np.zeros((n, n, 3), np.float32); nor = np.zeros((n, n, 3), np.float32); part = np.zeros((n, n), np.uint8); names = {"Hull": 1, "FrontWheel": 2, "Wheel": 3}
    for x in j["nodes"]:
        if x.get("name") not in names: continue
        for p in j["meshes"][x["mesh"]]["primitives"]:
            idx = rd(p["indices"]).reshape(-1); P = rd(p["attributes"]["POSITION"])[idx].reshape(-1, 3, 3); U = rd(p["attributes"]["TEXCOORD_0"])[idx].reshape(-1, 3, 2) * n
            for t, u in zip(P, U):
                lo = np.floor(u.min(0)).astype(int) - 1; hi = np.ceil(u.max(0)).astype(int) + 1; lo = np.maximum(lo, 0); hi = np.minimum(hi, n - 1)
                D = (u[1, 1] - u[2, 1]) * (u[0, 0] - u[2, 0]) + (u[2, 0] - u[1, 0]) * (u[0, 1] - u[2, 1])
                if abs(D) < 1e-6 or (hi < lo).any(): continue
                gx, gy = np.meshgrid(np.arange(lo[0], hi[0] + 1) + .5, np.arange(lo[1], hi[1] + 1) + .5)
                a = ((u[1, 1] - u[2, 1]) * (gx - u[2, 0]) + (u[2, 0] - u[1, 0]) * (gy - u[2, 1])) / D; c = ((u[2, 1] - u[0, 1]) * (gx - u[2, 0]) + (u[0, 0] - u[2, 0]) * (gy - u[2, 1])) / D; d = 1 - a - c
                e = 1.2 / max(4.0, np.sqrt(abs(D)))  # one texel of margin round each piece
                m = (a > -e) & (c > -e) & (d > -e); s = np.s_[lo[1]:hi[1] + 1, lo[0]:hi[0] + 1]
                q = np.cross(t[1] - t[0], t[2] - t[0]); q = q / (np.linalg.norm(q) + 1e-12)
                pos[s][m] = (a[..., None] * t[0] + c[..., None] * t[1] + d[..., None] * t[2])[m]; nor[s][m] = q; part[s][m] = names[x["name"]]
    return pos, nor, part


def soft(d, w=.004): return np.clip(.5 - d / w, 0, 1)       # 1 inside (d < 0), a smooth edge w metres wide
def poly(x, y, pts):
    """Distância com sinal até um polígono convexo (negativa por dentro)."""
    pts = np.array(pts, float); area = np.sum(pts[:, 0] * np.roll(pts[:, 1], -1) - np.roll(pts[:, 0], -1) * pts[:, 1]); pts = pts if area > 0 else pts[::-1]; d = np.full(x.shape, -9.0)
    for a, b in zip(pts, np.roll(pts, -1, 0)): e = (b - a) / np.linalg.norm(b - a); d = np.maximum(d, (x - a[0]) * e[1] - (y - a[1]) * e[0])
    return d
def noise(x, y, z, f): return .5 + .5 * np.sin(x * f + 1.7 * np.sin(y * f * .7 + z * f * .4)) * np.sin(y * f * 1.3 + 1.1 * np.sin(z * f * .9 + x * f * .3))


class Paint:
    def __init__(s, name):
        s.name = name; op = lambda k: np.array(Image.open(os.path.join(DIR, f"{name}_{k}.webp")).convert("RGB")).astype(np.float32) / 255
        s.col, s.orm, s.nrm = op("col"), op("orm"), op("nrm"); s.pos, s.nor, s.part = surface(name, s.col.shape[0]); s.x, s.y, s.z = np.moveaxis(s.pos, 2, 0)
    def put(s, k, c, rough=None, metal=None, ao=None, flat=False):
        k = k[..., None]; c = np.asarray(c, np.float32); s.col = s.col * (1 - k) + (c if c.ndim > 1 else c[None, None]) * k
        for i, v in ((1, rough), (2, metal), (0, ao)):
            if v is not None: s.orm[..., i:i + 1] = s.orm[..., i:i + 1] * (1 - k) + v * k
        if flat: s.nrm = s.nrm * (1 - k) + np.array([.5, .5, 1.], np.float32) * k
    def glass(s, on, d, u, v, h):
        """d = distância até a borda; u, v = no plano do vidro; h = altura do vidro (0 embaixo, 1 em cima)."""
        s.put(on * soft(d - .016), (.035, .036, .036), .85, 0, .8, True)                     # rubber seal
        sky = np.clip(h, 0, 1) ** 1.6; band = np.exp(-((u * .75 + v - np.round((u * .75 + v) / .62) * .62) / .055) ** 2)
        c = np.stack([.040 + .085 * sky + .05 * band, .050 + .100 * sky + .055 * band, .056 + .115 * sky + .06 * band], -1)
        dirt = np.clip(1 - h * 3.2, 0, 1) * .55 + .35 * np.clip(1 + d / .05, 0, 1) * noise(u, v, u * 0, 41); c = c * (1 - dirt[..., None] * .6) + np.array([.24, .215, .165]) * dirt[..., None] * .6
        s.put(on * soft(d + .004), c, np.clip(.10 + dirt * .55, 0, 1)[..., None], 0, 1.0, True)
    def line(s, on, d, w=.006, dark=.35): s.put(on * np.exp(-(d / w) ** 2) * .85, s.col * dark, .8, 0, .45)
    def save(s):
        for k, a, q in (("col", s.col, 92), ("orm", s.orm, 92), ("nrm", s.nrm, 94)): Image.fromarray((np.clip(a, 0, 1) * 255 + .5).astype(np.uint8)).save(os.path.join(DIR, f"{s.name}_{k}.webp"), quality=q, method=5)


def wheel(s, which, tyre, nuts, r_nut, holes, r_hole, hole, cap):
    on = (s.part == which) * 1.0; P = s.pos[s.part == which]; c = (P.min(0) + P.max(0)) / 2; dy, dz = s.y - c[1], s.z - c[2]; r = np.hypot(dy, dz); a = np.arctan2(dy, dz); face = on * (np.abs(s.nor[..., 0]) > .45)
    s.put(on * soft(tyre - r, .008), (.050, .047, .044), .95, 0, .9)                          # rubber from here outwards
    tread = on * soft(tyre + .055 - r, .01); s.put(tread * (np.sin(a * 46 + np.sign(s.pos[..., 0] - c[0]) * 1.2) > .25), (.022, .021, .020), 1, 0, .45)
    s.put(on * np.exp(-((r - tyre) / .010) ** 2), (.02, .02, .02), 1, 0, .25)
    s.put(face * np.exp(-((r - tyre * .80) / .012) ** 2) * .7, s.col * .45, .9, 0, .4)         # the well of the rim
    for n, rr, size, col, m in ((holes, r_hole, hole, (.012, .012, .012), 0), (nuts, r_nut, .013, (.17, .16, .15), .5)):
        if n: da = (a - np.round(a / (2 * np.pi / n)) * 2 * np.pi / n) * rr; d = np.hypot(da * (.8 if m == 0 else 1), r - rr) - size; s.put(face * soft(d - .006) * .8, s.col * .35, .9, 0, .4); s.put(face * soft(d), col, .55 if m else 1, m, .95 if m else .1)
    s.put(face * np.exp(-((r - cap) / .008) ** 2) * .8, s.col * .35, .9, 0, .35)


def lamp(s, x0, y0, r, cover, z1):
    d = np.hypot(np.abs(s.x) - x0, s.y - y0); on = (s.part == 1) * (s.nor[..., 2] < -.35) * (s.z < z1) * (d < r * 1.2)
    s.put(on * soft(d - r), (.10, .10, .095), .5, .4, .9)
    if cover:  # blackout cloth with a slit, as on the road to the front
        s.put(on * soft(d - r * .90), (.055, .055, .052), .95, 0, .9, True); slit = np.maximum(np.abs(np.abs(s.x) - x0) - r * .52, np.abs(s.y - y0) - .013); s.put(on * soft(slit, .004), (.62, .60, .50), .15, 0, 1)
    else:
        rib = .5 + .5 * np.cos((np.abs(s.x) - x0) * 190); g = np.clip((s.y - y0) / r * .5 + .5, 0, 1); s.put(on * soft(d - r * .88), np.stack([.26 + .16 * g + .06 * rib, .27 + .17 * g + .06 * rib, .26 + .17 * g + .06 * rib], -1), .12, 0, 1, True)


def opel():
    s = Paint("opel_blitz"); hull = s.part == 1; x, y, z = s.x, s.y, s.z; nx, ny, nz = np.moveaxis(s.nor, 2, 0)
    on = hull * (nz < -.25) * (z > -1.55) * (z < -.8) * 1.0; d = poly(x, y + .075 * x * x, [(-.655, 1.545), (.655, 1.545), (.625, 1.90), (.50, 1.915), (-.50, 1.915), (-.625, 1.90)])
    s.glass(on, np.maximum(d, .016 - np.abs(x)), x, y, (y - 1.54) / .36)
    on = hull * (np.abs(nx) > .55) * (np.abs(x) < .86) * 1.0; d = poly(z, y, [(-1.15, 1.67), (-1.085, 1.572), (-.435, 1.59), (-.435, 1.915), (-.62, 1.925), (-1.07, 1.895)]); s.glass(on, d, z, y, (y - 1.57) / .35)
    door = np.maximum(np.abs(z + .795) - .385, np.abs(y - 1.37) - .565); s.line(on, door)
    s.put(on * soft(np.maximum(np.abs(z + .50) - .055, np.abs(y - 1.44) - .011)), (.10, .10, .10), .45, .7, .9)
    on = hull * (nz > .5) * (z > -.5) * (z < -.2) * 1.0; s.glass(on, np.maximum(np.abs(x) - .34, np.abs(y - 1.75) - .13), x, y, (y - 1.62) / .26)
    # radiator: thin level bars, one upright in the middle
    on = hull * (nz < -.4) * (z < -2.2) * (y > .60) * 1.0; d = poly(x, y, [(-.285, .685), (.285, .685), (.285, 1.30), (.262, 1.375), (.20, 1.415), (-.20, 1.415), (-.262, 1.375), (-.285, 1.30)]); g = on * soft(d); p = ((y / .031) % 1.0)
    s.line(on, d - .010, .007); s.put(g * (p < .52), (.012, .013, .014), 1, 0, .12); s.put(g * (p >= .52), s.col * (.75 + .55 * p[..., None]), .5, .15, .9)
    s.put(g * soft(np.abs(x) - .017), s.col * 1.12, .5, .15, 1); s.put(on * soft(np.abs(np.hypot(x, y - 1.33) - .036) - .006), (.30, .30, .29), .35, .8, 1)
    lamp(s, .655, 1.055, .112, True, -2.2)
    on = hull * (np.abs(nx) > .5) * (z > -2.22) * (z < -1.42) * 1.0; q = (z / .062) % 1.0; k = on * soft(np.maximum(np.abs(y - 1.27) - .085, np.abs(z + 1.80) - .33), .006); s.put(k * (q < .45), (.018, .018, .019), 1, 0, .15); s.put(k * (q > .82), s.col * 1.25, .6, 0, 1)
    wheel(s, 2, .335, 6, .095, 8, .215, .030, .058); wheel(s, 3, .335, 6, .095, 8, .215, .030, .058); s.save()


def zis():
    s = Paint("zis5"); hull = s.part == 1; x, y, z = s.x, s.y, s.z; nx, ny, nz = np.moveaxis(s.nor, 2, 0)
    on = hull * (nz < -.4) * (z > -.95) * (z < -.6) * 1.0; d = np.maximum(np.abs(x) - .462, np.abs(y - 1.825) - .200); s.glass(on, np.maximum(d, .020 - np.abs(x - .195)), x, y, (y - 1.62) / .40)
    on = hull * (np.abs(nx) > .5) * (np.abs(x) < .80) * 1.0; s.glass(on, np.maximum(np.abs(z + .42) - .232, np.abs(y - 1.755) - .165), z, y, (y - 1.59) / .33); s.line(on, np.maximum(np.abs(z + .42) - .30, np.abs(y - 1.425) - .57))
    on = hull * (nz > .5) * (z > .1) * (z < .4) * 1.0; s.glass(on, np.maximum(np.abs(x) - .30, np.abs(y - 1.90) - .10), x, y, (y - 1.80) / .2)
    # the ribs of the radiator stand out in the model: what lies behind them is dark
    on = hull * (z < -1.95) * (np.abs(x) < .245) * (y > .885) * (y < 1.392) * 1.0; fr = z[on > 0]; front = np.percentile(fr, 8); deep = z - front; print("zis radiator", np.percentile(deep[on > 0], [5, 25, 50, 75, 95]).round(4))
    p = (x / .0195) % 1.0; s.put(on * np.maximum(np.clip((deep - .006) / .012, 0, 1), (p < .46) * 1.0) * .92, (.014, .015, .013), 1, 0, .15)
    lamp(s, .385, 1.11, .104, False, -2.1)
    on = hull * (np.abs(nx) > .5) * (np.abs(x) < .62) * 1.0
    for zz in np.arange(-1.752, -1.13, .0655): s.put(on * soft(np.maximum(np.abs(z - zz - .012) - .010, np.abs(y - 1.262) - .118), .005), (.018, .019, .016), 1, 0, .2)
    rim = (s.part == 3) & (s.nor[..., 0] ** 2 > .1); P = s.pos[s.part == 3]; c = (P.min(0) + P.max(0)) / 2; rr = np.hypot(y - c[1], z - c[2]); olive = np.median(s.col[(s.part == 2) & (s.col[..., 1] > s.col[..., 2] * 1.25)], 0)
    s.put(rim * soft(rr - .285), olive * (.85 + .25 * noise(x, y, z, 23)[..., None]), .8, 0)  # the rear rims were baked as rubber
    wheel(s, 2, .285, 8, .115, 8, .205, .026, .070); wheel(s, 3, .285, 8, .115, 8, .205, .026, .070); s.save()


if __name__ == "__main__":
    for n in sys.argv[1:] or ["opel_blitz", "zis5"]: {"opel_blitz": opel, "zis5": zis}[n](); print("painted", n)
