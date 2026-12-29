class_name FoliageConfig
extends RefCounted
## Centralized configuration for organic terrain shading (anti-tiling, macro warp, micro LOD)
## and GPU-instanced alpha-cutout foliage-card trees (4 species, spherical normals, wind, shadows).

# --- ONDE TROCAR POR ASSETS EXTERNOS (.png / .glb de Poly Haven / Sketchfab CC0) ---
## 1) Textura externa de ramo com folhas recortadas (PNG com canal Alpha real):
const EXTERNAL_LEAF_CLUSTER_TEX := "res://assets/textures/tree_leaf_cluster.png"
## 2) Textura externa de ramos de pinheiro/conífera (PNG com canal Alpha real):
const EXTERNAL_PINE_CLUSTER_TEX := "res://assets/textures/pine_branch_cluster.png"
## 3) Modelos 3D externos de árvores (.glb/.gltf) opcionais por arquétipo:
const EXTERNAL_TREE_GLBS := {
	"broadleaf_wide": "res://assets/models/foliage/custom_oak.glb",
	"broadleaf_slim": "res://assets/models/foliage/custom_birch.glb",
	"conifer":        "res://assets/models/foliage/custom_pine.glb",
	"bare_autumn":    "res://assets/models/foliage/custom_bare.glb",
}
# -----------------------------------------------------------------------------------

# --- 1. Terrain Organic Shader Tuning ---
const MACRO_NOISE_SCALE := 0.011       # low-frequency organic field patches
const MACRO_WARP_STRENGTH := 18.0      # domain warp meters
const MICRO_GRAIN_STRENGTH := 0.14     # high-frequency grass grain seen from above
const MICRO_FADE_NEAR := 90.0          # full micro-detail below 90 m
const MICRO_FADE_FAR := 380.0          # attenuated micro-detail above 380 m (no aliasing)
const UNDERGROWTH_BLEND := 0.78        # dark earth + leaf litter under trees & hedgerows

# --- 2. Tree Foliage Cards & Wind ---
const ALPHA_CUTOUT_THRESHOLD := 0.45
const WIND_STRENGTH := 0.11
const WIND_SPEED := 1.15
const SSS_STRENGTH := 0.5             # soft warm backlight translucency

# --- 3. Seasonal Canopy Palettes (muted realistic military diorama, zero neon) ---
const AUTUMN_CANOPY_COLORS := [
	Color(0.22, 0.34, 0.14),  # lush forest green
	Color(0.36, 0.44, 0.16),  # sunlit moss olive
	Color(0.68, 0.54, 0.15),  # warm autumn mustard
	Color(0.84, 0.64, 0.16),  # sunlit golden yellow
	Color(0.78, 0.38, 0.12),  # rich autumn rust orange
	Color(0.56, 0.44, 0.18),  # golden ochre
]
const SUMMER_CANOPY_COLORS := [
	Color(0.15, 0.25, 0.11),
	Color(0.21, 0.32, 0.14),
	Color(0.27, 0.37, 0.16),
	Color(0.18, 0.28, 0.12),
]
const WINTER_CANOPY_COLORS := [
	Color(0.14, 0.20, 0.17),  # deep boreal pine-slate (legible in overcast shade)
	Color(0.18, 0.24, 0.21),  # grim frost-bitten spruce
	Color(0.22, 0.27, 0.28),  # cold storm-slate evergreen
	Color(0.23, 0.21, 0.18),  # bleak weathered winter oak-umber
]
const DESERT_CANOPY_COLORS := [
	Color(0.30, 0.34, 0.17),
	Color(0.42, 0.40, 0.21),
	Color(0.36, 0.35, 0.19),
]

const CONIFER_COLORS := [
	Color(0.11, 0.20, 0.11),
	Color(0.15, 0.24, 0.13),
	Color(0.13, 0.22, 0.14),
]

# Species mix proportions in forests vs hedgerows
const FOREST_WEIGHTS := {"broadleaf_wide": 0.42, "broadleaf_slim": 0.20, "conifer": 0.28, "bare_autumn": 0.10}
const HEDGE_WEIGHTS  := {"broadleaf_wide": 0.28, "broadleaf_slim": 0.50, "conifer": 0.08, "bare_autumn": 0.14}
