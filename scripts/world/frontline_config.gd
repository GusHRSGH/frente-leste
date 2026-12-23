class_name FrontlineConfig
extends Resource
## Centralized configuration for the continuous Steel Division / Defilade-style Frontline solver.

# --- 1. Grid & Temporal Smoothing ---
@export var grid_res := 64
@export var update_hz := 2.0                 # how often it is worked out again (the line itself glides)
@export var frontline_lerp_speed := 3.0      # smooth advance/retreat interpolation speed

# --- 2. Home Edge & Rear Supply Backfill ---
@export var home_edge_width := 0.26          # base edge influence reach (fraction of map width)
@export var home_edge_strength := 0.78       # strength along each side's home border
@export var backfill_weight := 0.65          # rear corridor fill behind friendly troops/sectors

# --- 3. Wide Emitters & Multi-Pass Diffusion (merges A+B and D+E into continuous fronts) ---
@export var unit_influence_radius := 0.22    # fraction of map size (18%..30% prevents tiny bubbles)
@export var sector_influence_radius := 0.30  # fraction of map size for owned capture points
@export var unit_strength := 0.26
@export var tank_strength := 0.48
@export var sector_strength := 0.88
@export var diffusion_passes := 1            # separable Gaussian passes (one at 64 cells spreads like four at 128)

# --- 4. No-Man's-Land Threshold & Organic Terrain Warp ---
@export var frontline_threshold := 0.16      # |F| < threshold stays 100% clean no-man's-land
@export var terrain_warp_strength := 0.14    # low-freq Simplex + relief organic front curvature

# --- 5. Rendering Visuals (vivid tactical colors, unaffected by distance fog) ---
@export var blue_color := Color(0.118, 0.420, 1.0)    # #1E6BFF vibrant allied blue
@export var red_color := Color(0.900, 0.145, 0.145)   # #E52525 vivid enemy red
@export var tint_alpha := 0.30                        # 0.26..0.34 clear translucent fill
@export var border_px := 2.6                          # crisp luminous outer border


static func default_config() -> FrontlineConfig:
	return FrontlineConfig.new()
