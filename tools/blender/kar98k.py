"""Karabiner 98k, 1941 production: laminated stock, hooded front sight, turned-down bolt.
Reference: docs/modelos/kar98k.md. Game frame: grip at the origin, muzzle at -Z (z = -0.76),
buttplate at z = +0.35, bore line at y = 0.02.

blender -b -P tools/blender/kar98k.py -- assets/models/weapons/kar98k.glb
"""
import os
import sys

sys.path.append(os.path.dirname(os.path.abspath(__file__)))
import lib  # noqa: E402
from lib import section  # noqa: E402

BORE = 0.02


def build(scope=False):
    lib.reset()
    wood_img = lib.wood_image("kar_laminated", (0.38, 0.21, 0.12), (0.25, 0.12, 0.07), laminated=True, seed=41)
    wood = lib.mat_textured("Wood", wood_img, 0.5)
    blued = lib.mat_metal("Blued", (0.045, 0.05, 0.06), 0.38)
    bright = lib.mat_metal("Bolt", (0.32, 0.32, 0.33), 0.3)
    worn = lib.mat_metal("Worn", (0.1, 0.1, 0.11), 0.45)
    leather = lib.mat_plain("Leather", (0.09, 0.05, 0.025), 0.6)
    black = lib.mat_plain("Slot", (0.02, 0.015, 0.01), 0.9)

    # ---- stock: butt, semi-pistol grip, the channel under the receiver, the forend
    st = lib.Part("stock")
    rings = [
        (0.348, section(0, 0.000, -0.122, 0.0205, 16, 0.55)),
        (0.30, section(0, 0.003, -0.115, 0.022, 16, 0.5)),
        (0.22, section(0, 0.001, -0.097, 0.0225, 16, 0.45)),
        (0.14, section(0, -0.002, -0.074, 0.0205, 16, 0.4)),
        (0.085, section(0, 0.000, -0.05, 0.0172, 16, 0.3)),
        (0.045, section(0, 0.004, -0.072, 0.0178, 16, 0.3)),  # the grip swells down
        (0.012, section(0, 0.008, -0.066, 0.0195, 16, 0.35)),
        (-0.025, section(0, 0.01, -0.046, 0.022, 16, 0.5)),
        (-0.10, section(0, 0.012, -0.043, 0.0225, 16, 0.55)),
        (-0.18, section(0, 0.012, -0.036, 0.0215, 16, 0.5)),
        (-0.25, section(0, 0.014, -0.031, 0.0195, 16, 0.45)),
        (-0.42, section(0, 0.016, -0.025, 0.0172, 16, 0.4)),
        (-0.615, section(0, 0.016, -0.018, 0.0148, 16, 0.4)),
    ]
    lib.loft(st, rings, wood)
    # Upper handguard over the barrel, from the rear sight to the nose cap.
    hg = [(z, section(0, BORE + 0.018, BORE - 0.004, hw, 12, 0.2)) for z, hw in
          ((-0.295, 0.0135), (-0.42, 0.0138), (-0.61, 0.013))]
    lib.loft(st, hg, wood)
    st.finish(40)

    m = lib.Part("metal")
    # Buttplate: a steel cap over the end of the butt, curling over the toe and heel.
    bp = [(0.3485, section(0, 0.002, -0.124, 0.0212, 16, 0.55)),
          (0.356, section(0, 0.002, -0.124, 0.0212, 16, 0.55))]
    lib.loft(m, bp, worn)
    lib.box(m, (0, 0.004, 0.34), (0.03, 0.006, 0.03), worn)  # heel tang
    lib.box(m, (0, -0.124, 0.335), (0.03, 0.006, 0.04), worn)  # toe
    # Stock disc on the right and the sling slot through the butt.
    lib.tube(m, (0.0222, -0.05, 0.2), (0.0236, -0.05, 0.2), 0.012, worn, seg=14)
    lib.box(m, (0, -0.088, 0.275), (0.0465, 0.012, 0.036), black)
    # Receiver: rear bridge, loading opening, front ring.
    lib.tube(m, (0, BORE, 0.025), (0, BORE, -0.015), 0.0155, blued, seg=14)
    lib.tube(m, (0, BORE - 0.004, -0.015), (0, BORE - 0.004, -0.115), 0.0145, blued, seg=14)
    lib.tube(m, (0, BORE, -0.115), (0, BORE, -0.18), 0.0175, blued, seg=16)
    lib.box(m, (0, BORE + 0.01, -0.012), (0.012, 0.012, 0.01), blued)  # stripper-clip guide
    lib.box(m, (0, 0.012, 0.05), (0.016, 0.006, 0.06), blued)  # rear tang into the wrist
    # Trigger guard with the floorplate, and the trigger.
    lib.box(m, (0, -0.046, -0.075), (0.026, 0.006, 0.11), blued)  # floorplate
    lib.path_tube(m, [(0, -0.044, -0.018), (0, -0.062, -0.012), (0, -0.068, 0.008), (0, -0.062, 0.03), (0, -0.05, 0.04)], 0.0035, blued)
    lib.path_tube(m, [(0, -0.04, -0.002), (0, -0.054, 0.0), (0, -0.06, 0.006)], 0.0025, blued, seg=6)
    # Barrel: stepped taper from the chamber to the muzzle.
    lib.tube(m, (0, BORE, -0.18), (0, BORE, -0.3), 0.0145, blued, 0.0125, seg=16)
    lib.tube(m, (0, BORE, -0.3), (0, BORE, -0.62), 0.0122, blued, 0.0102, seg=16)
    lib.tube(m, (0, BORE, -0.62), (0, BORE, -0.76), 0.0095, blued, 0.009, seg=16)
    lib.tube(m, (0, BORE, -0.758), (0, BORE, -0.761), 0.0042, lib.mat_plain("Bore", (0.01, 0.01, 0.01)), seg=10)
    # Tangent rear sight: base on the barrel, the leaf lying forward, the notch.
    lib.box(m, (0, BORE + 0.016, -0.255), (0.022, 0.012, 0.07), blued)
    lib.box(m, (0, BORE + 0.024, -0.25), (0.016, 0.004, 0.075), blued, rot_x=0.04)
    lib.box(m, (0, BORE + 0.027, -0.218), (0.018, 0.007, 0.006), blued)
    # Lower band with the sling ring on the left.
    lib.loft(m, [(-0.425, section(0, BORE + 0.02, -0.027, 0.0185, 16, 0.4)),
                 (-0.44, section(0, BORE + 0.02, -0.027, 0.0185, 16, 0.4))], blued, False, False)
    lib.path_tube(m, [(-0.02, -0.01, -0.432), (-0.028, -0.022, -0.432), (-0.026, -0.036, -0.432), (-0.018, -0.04, -0.432)], 0.0025, blued, seg=6)
    # Nose cap: the upper band and its bayonet lug, the cleaning rod's tip.
    lib.loft(m, [(-0.612, section(0, BORE + 0.0125, -0.0195, 0.0155, 16, 0.45)),
                 (-0.672, section(0, BORE + 0.0105, -0.0175, 0.0128, 16, 0.45))], blued)
    lib.box(m, (0, -0.021, -0.655), (0.01, 0.008, 0.04), blued)
    lib.tube(m, (0, -0.005, -0.67), (0, -0.005, -0.705), 0.0032, worn, seg=8)
    lib.tube(m, (0, -0.005, -0.705), (0, -0.005, -0.712), 0.0048, worn, seg=8)
    # Front sight: the ramp, the blade, and the hood over it.
    lib.box(m, (0, BORE + 0.012, -0.742), (0.014, 0.01, 0.03), blued)
    lib.box(m, (0, BORE + 0.022, -0.742), (0.002, 0.012, 0.006), blued)
    for side in (-1, 1):
        lib.box(m, (side * 0.0085, BORE + 0.022, -0.742), (0.0018, 0.022, 0.024), blued)
    lib.box(m, (0, BORE + 0.0335, -0.742), (0.019, 0.0018, 0.024), blued)
    if scope:
        lib.tube(m, (0, BORE + 0.055, 0.06), (0, BORE + 0.055, -0.2), 0.013, blued, seg=16)
        lib.tube(m, (0, BORE + 0.055, -0.2), (0, BORE + 0.055, -0.245), 0.013, blued, 0.019, seg=16)
        lib.tube(m, (0, BORE + 0.055, 0.06), (0, BORE + 0.055, 0.1), 0.017, blued, seg=16)
        lib.box(m, (0, BORE + 0.035, -0.02), (0.014, 0.03, 0.025), blued)
        lib.box(m, (0, BORE + 0.035, -0.15), (0.014, 0.03, 0.025), blued)
    m.finish(35)

    # The bolt moves on its own.
    bo = lib.Part("Bolt")
    # Bolt: body in the opening, the sleeve and wing safety behind, the turned-down handle.
    lib.tube(bo, (0, BORE + 0.003, 0.03), (0, BORE + 0.003, -0.11), 0.0098, bright, seg=12)
    lib.tube(bo, (0, BORE + 0.002, 0.025), (0, BORE + 0.002, 0.07), 0.0115, blued, 0.009, seg=12)
    lib.box(bo, (0, BORE + 0.017, 0.06), (0.004, 0.016, 0.012), blued)  # safety wing
    lib.path_tube(bo, [(0.008, BORE + 0.004, 0.012), (0.03, BORE - 0.002, 0.014), (0.046, BORE - 0.018, 0.018)], 0.0045, bright)
    lib.tube(bo, (0.046, BORE - 0.018, 0.018), (0.047, BORE - 0.03, 0.019), 0.0105, bright, seg=12)  # knob
    bo.finish(35)

    # Sling: from the slot in the butt to the band's ring, sagging on the left side.
    sl = lib.Part("sling")
    pts = []
    for k in range(9):
        t = k / 8.0
        z = 0.275 + (-0.432 - 0.275) * t
        y = -0.088 + (-0.038 + 0.088) * t - 0.022 * 4 * t * (1 - t)
        pts.append((-0.026, y, z))
    lib.strap(sl, pts, 0.028, 0.003, leather)
    sl.finish(60)


if __name__ == "__main__":
    out = lib.out_path("assets/models/weapons/kar98k.glb")
    build("zf" in os.path.basename(out))
    os.makedirs(os.path.dirname(os.path.abspath(out)), exist_ok=True)
    lib.export(os.path.abspath(out))
