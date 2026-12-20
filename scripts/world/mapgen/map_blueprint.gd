class_name MapBlueprint
extends RefCounted
## Pure serializable data contract produced by MapBlueprintGen.
## Both the 2D Topographic Preview and the 3D In-Game Diorama Loader read 1:1 from this object.

static var active_blueprint: MapBlueprint = null

var code := ""
var map_name := "KOROSTEN"
var summary := ""
var params: Dictionary = {}

var grid_res := 96
var size_m := 540.0
var half_m := 270.0
var max_elev_m := 16.0

# Grid layers (grid_res * grid_res)
var heightmap := PackedFloat32Array()      # meters (can be negative inside river bed)
var river_mask := PackedFloat32Array()     # 0..1 water depth/presence
var woods_mask := PackedFloat32Array()     # 0..1 forest density
var exclusion_mask := PackedByteArray()    # bitmask: 1=road, 2=water, 4=urban, 8=spawn

# Vector & structured features (in world meters [-half_m, +half_m])
var rivers: Array = []        # Array of PackedVector2Array (centerlines)
var bridges: Array = []       # Array of {pos: Vector2, dir: Vector2, width: float}
var settlements: Array = []   # Array of {kind: "city"|"town"|"industry", center: Vector2, radius: float, yaw: float, name: String}
var buildings: Array = []     # Array of {pos: Vector2, yaw: float, size: Vector2, kind: "house"|"civic"|"barn"|"factory"}
var roads: Array = []         # Array of {tier: int (1=main, 2=secondary), pts: PackedVector2Array}
var field_lots: Array = []    # Array of {rect: Rect2, yaw: float, crop: String, furrow_along_x: bool}
var field_hedges: Array = []  # Array of {a: Vector2, b: Vector2} (bocage/hedge lines with gaps)
var spawns: Array = []        # Array of {team: int, pos: Vector2, facing: float}
var objectives: Array = []    # Array of {letter: String, name: String, pos: Vector2}

var valid := true
var attempts := 1


func idx(gx: int, gz: int) -> int:
	return clampi(gz, 0, grid_res - 1) * grid_res + clampi(gx, 0, grid_res - 1)


func world_to_grid(wx: float, wz: float) -> Vector2:
	var u := (wx + half_m) / maxf(1.0, size_m)
	var v := (wz + half_m) / maxf(1.0, size_m)
	return Vector2(clampf(u * float(grid_res - 1), 0.0, float(grid_res - 1)),
		clampf(v * float(grid_res - 1), 0.0, float(grid_res - 1)))


func grid_to_world(gx: float, gz: float) -> Vector2:
	var u := gx / float(grid_res - 1)
	var v := gz / float(grid_res - 1)
	return Vector2(-half_m + u * size_m, -half_m + v * size_m)


func sample_height(wx: float, wz: float) -> float:
	if heightmap.is_empty():
		return 0.0
	var g := world_to_grid(wx, wz)
	var x0 := int(floor(g.x))
	var z0 := int(floor(g.y))
	var x1 := mini(x0 + 1, grid_res - 1)
	var z1 := mini(z0 + 1, grid_res - 1)
	var fx := g.x - float(x0)
	var fz := g.y - float(z0)
	var h00 := heightmap[idx(x0, z0)]
	var h10 := heightmap[idx(x1, z0)]
	var h01 := heightmap[idx(x0, z1)]
	var h11 := heightmap[idx(x1, z1)]
	return lerpf(lerpf(h00, h10, fx), lerpf(h01, h11, fx), fz)


func sample_river(wx: float, wz: float) -> float:
	if river_mask.is_empty():
		return 0.0
	var g := world_to_grid(wx, wz)
	return river_mask[idx(int(round(g.x)), int(round(g.y)))]


func sample_woods(wx: float, wz: float) -> float:
	if woods_mask.is_empty():
		return 0.0
	var g := world_to_grid(wx, wz)
	return woods_mask[idx(int(round(g.x)), int(round(g.y)))]


## Returns the BSP agricultural lot dictionary at (wx, wz), or empty Dictionary if none.
func sample_lot(wx: float, wz: float) -> Dictionary:
	for lot in field_lots:
		var yaw: float = float(lot["yaw"])
		var ca := cos(-yaw); var sa := sin(-yaw)
		var lp := Vector2(wx * ca - wz * sa, wx * sa + wz * ca)
		if (lot["rect"] as Rect2).has_point(lp):
			return lot
	return {}
