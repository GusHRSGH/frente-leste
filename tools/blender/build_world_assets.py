"""Single entry point to run the modular Blender 4.3 Asset Factory for Frente Leste 1941.
Usage:
  blender -b -P tools/blender/build_world_assets.py
"""
import os
import sys

ROOT = os.path.dirname(os.path.abspath(__file__))
PROJECT = os.path.dirname(os.path.dirname(ROOT))
for sub in ("buildings", "props", "infrastructure"):
    p = os.path.join(ROOT, sub)
    if p not in sys.path:
        sys.path.insert(0, p)

import generate_modular_kit
import generate_rural_props
import generate_infra_props


def main():
    base_out = os.path.join(PROJECT, "assets", "models", "modular")
    generate_modular_kit.build_all(os.path.join(base_out, "buildings"))
    generate_rural_props.build_all(os.path.join(base_out, "props"))
    generate_infra_props.build_all(os.path.join(base_out, "infrastructure"))
    print(f"[AssetFactory] ALL modular world assets generated into {base_out}")


if __name__ == "__main__":
    main()
