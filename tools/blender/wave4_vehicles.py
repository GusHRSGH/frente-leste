"""Builds all 22 Wave 4 Eastern Front vehicles (11 German + 11 Soviet) as articulated HQ GLBs
+ Cycles-baked PBR textures (_col/_nrm/_orm.webp) + dark WWII chiaroscuro 2D portraits (.jpg).

Usage:
  blender -b --factory-startup -P tools/blender/wave4_vehicles.py -- all
  blender -b --factory-startup -P tools/blender/wave4_vehicles.py -- de
  blender -b --factory-startup -P tools/blender/wave4_vehicles.py -- su
  blender -b --factory-startup -P tools/blender/wave4_vehicles.py -- kv2 puma bm13_katyusha
"""
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.append(HERE)

import lib  # noqa: E402
import tank_finish  # noqa: E402
from wave2_vehicles import OUT_VEH, render_portrait  # noqa: E402
import wave4_de as de  # noqa: E402
import wave4_su as su  # noqa: E402

VEHICLES = [
    # Germany (11)
    ("kubelwagen",    "de", de.build_kubelwagen),
    ("horch70",       "de", de.build_horch70),
    ("sdkfz250",      "de", de.build_sdkfz250),
    ("puma",          "de", de.build_puma),
    ("sdkfz251_9",    "de", de.build_sdkfz251_9),
    ("sdkfz251_2",    "de", de.build_sdkfz251_2),
    ("sdkfz251_16",   "de", de.build_sdkfz251_16),
    ("sdkfz7_1",      "de", de.build_sdkfz7_1),
    ("wirbelwind",    "de", de.build_wirbelwind),
    ("brummbar",      "de", de.build_brummbar),
    ("panzerwerfer",  "de", de.build_panzerwerfer),
    # Soviet Union (11)
    ("gaz67",         "su", su.build_gaz67),
    ("ba64",          "su", su.build_ba64),
    ("m3_scout",      "su", su.build_m3_scout),
    ("m3_halftrack",  "su", su.build_m3_halftrack),
    ("studebaker",    "su", su.build_studebaker),
    ("gaz_aaa_4m",    "su", su.build_gaz_aaa_4m),
    ("zsu37",         "su", su.build_zsu37),
    ("kv2",           "su", su.build_kv2),
    ("isu152",        "su", su.build_isu152),
    ("bm13_katyusha", "su", su.build_bm13_katyusha),
    ("ot34",          "su", su.build_ot34),
]


def main():
    argv = sys.argv
    wanted = argv[argv.index("--") + 1:] if "--" in argv else ["all"]
    if not wanted or wanted == ["all"]:
        targets = VEHICLES
    elif wanted == ["de"]:
        targets = [v for v in VEHICLES if v[1] == "de"]
    elif wanted == ["su"]:
        targets = [v for v in VEHICLES if v[1] == "su"]
    else:
        targets = [v for v in VEHICLES if v[0] in wanted]

    os.makedirs(OUT_VEH, exist_ok=True)
    ok = 0
    for vid, side, fn in targets:
        out_glb = os.path.join(OUT_VEH, vid + ".glb")
        stem = os.path.splitext(out_glb)[0]
        print("================ BUILDING WAVE 4 %s (%s) ================" % (vid, side), flush=True)
        lib.reset()
        fn()
        tank_finish.finish(out_glb, size=1024, seed=float(sum(map(ord, vid)) % 40))
        lib.export(out_glb)
        render_portrait(vid, side, stem)
        ok += 1
    print("WAVE4_BLENDER_DONE COUNT=%d" % ok, flush=True)


if __name__ == "__main__":
    main()
