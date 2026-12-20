class_name FrontlineConfig
extends Resource
## Centralized configuration for the continuous Steel Division / Defilade-style Frontline solver.

# --- 1. Grid & Temporal Smoothing ---
@export var grid_res := 128
@export var update_hz := 6.0                 # solver tick rate (4..8 Hz)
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
@export var diffusion_passes := 5            # separable Gaussian passes (morphological closing)

# --- 4. No-Man's-Land Threshold & Organic Terrain Warp ---
@export var frontline_threshold := 0.16      # |F| < threshold stays 100% clean no-man's-land
@export var terrain_warp_strength := 0.14    # low-freq Simplex + relief organic front curvature

# --- 5. Rendering Visuals ---
@export var blue_color := Color(0.36, 0.62, 0.96)
@export var red_color := Color(0.92, 0.44, 0.26)
@export var tint_alpha := 0.18               # 14%..22% translucent territory interior
@export var border_px := 2.2                 # constant screen-space border thickness via fwidth()


static func default_config() -> FrontlineConfig:
	return FrontlineConfig.new()
