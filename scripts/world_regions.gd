class_name WorldRegions
extends RefCounted
## v0.89 世界地图数据：1024×1024m 世界划成 32×32 格（每格 32m），框选连通格形成区域。
## 区域 0 固定为现有「营地·周边」128×128m；其余区域由玩家划分并选择地形类型，按种子生成局部地图。

const WORLD_W := 1024.0
const WORLD_H := 1024.0
const CELL := 32.0
const GRID := 32                     # 32×32 格
const HALF := Vector2(WORLD_W * 0.5, WORLD_H * 0.5)
const MAX_CELLS := 16                # 单边最多 16 格 = 512m

# 地形类型（顺序即 UI 顺序）
const BIOME_ORDER := ["wasteland", "woods", "town", "industrial", "river"]
const BIOMES := {
	"camp": {"name": "营地", "color": Color(0.24, 0.44, 0.30), "ground": Color(0.80, 0.84, 0.74), "desc": "初始营地与周边"},
	"wasteland": {"name": "荒野", "color": Color(0.52, 0.46, 0.34), "ground": Color(0.68, 0.63, 0.52), "desc": "碎石枯草，零散丧尸"},
	"woods": {"name": "林地", "color": Color(0.17, 0.36, 0.22), "ground": Color(0.44, 0.52, 0.40), "desc": "密林与伐木点，树多视野差"},
	"town": {"name": "城镇", "color": Color(0.58, 0.48, 0.36), "ground": Color(0.72, 0.68, 0.62), "desc": "断墙残屋与街道，物资多"},
	"industrial": {"name": "工业区", "color": Color(0.40, 0.45, 0.50), "ground": Color(0.72, 0.74, 0.76), "desc": "水泥场、集装箱与铁桶"},
	"river": {"name": "河岸", "color": Color(0.22, 0.42, 0.55), "ground": Color(0.62, 0.62, 0.52), "desc": "南侧河滩与浅水，视野开阔"},
}

# 供 HUD 直接取用的扁平表
const BIOME_NAMES := {"camp": "营地", "wasteland": "荒野", "woods": "林地", "town": "城镇", "industrial": "工业区", "river": "河岸"}
const BIOME_COLORS := {"camp": Color(0.24, 0.44, 0.30), "wasteland": Color(0.52, 0.46, 0.34), "woods": Color(0.17, 0.36, 0.22), "town": Color(0.58, 0.48, 0.36), "industrial": Color(0.40, 0.45, 0.50), "river": Color(0.22, 0.42, 0.55)}
const BIOME_GROUND := {"camp": Color(0.80, 0.84, 0.74), "wasteland": Color(0.68, 0.63, 0.52), "woods": Color(0.44, 0.52, 0.40), "town": Color(0.58, 0.55, 0.50), "industrial": Color(0.58, 0.60, 0.63), "river": Color(0.50, 0.52, 0.42)}
const BIOME_DESCS := {"wasteland": "碎石枯草，零散丧尸", "woods": "密林与伐木点，树多视野差", "town": "断墙残屋与街道，物资多", "industrial": "水泥场、集装箱与铁桶", "river": "南侧河滩与浅水，视野开阔"}

var regions: Array = []              # 每项：{id:int, name:String, biome:String, cx:int, cz:int, cw:int, ch:int, seed:int}
var _next_id := 1


func _init() -> void:
	_setup_default()


func _setup_default() -> void:
	# 营地 128×128m 居中：世界中心 (0,0) → 格坐标 14..17
	regions = [{
		"id": 0, "name": "营地·周边", "biome": "camp",
		"cx": int((HALF.x - 64.0) / CELL), "cz": int((HALF.y - 64.0) / CELL), "cw": 4, "ch": 4, "seed": 20260601,
	}]
	_next_id = 1


func biome_name(key: String) -> String:
	return String((BIOMES.get(key, BIOMES["wasteland"]) as Dictionary).get("name", key))


func biome_color(key: String) -> Color:
	return (BIOMES.get(key, BIOMES["wasteland"]) as Dictionary).get("color", Color(0.4, 0.4, 0.4))


func biome_ground(key: String) -> Color:
	return (BIOMES.get(key, BIOMES["wasteland"]) as Dictionary).get("ground", Color(0.75, 0.75, 0.7))


func biome_desc(key: String) -> String:
	return String((BIOMES.get(key, BIOMES["wasteland"]) as Dictionary).get("desc", ""))


func region_by_id(id: int) -> Dictionary:
	for r in regions:
		if int(r.get("id", -1)) == id:
			return r
	return {}


func region_rect_cells(r: Dictionary) -> Rect2i:
	return Rect2i(int(r.get("cx", 0)), int(r.get("cz", 0)), int(r.get("cw", 1)), int(r.get("ch", 1)))


func region_world_rect(r: Dictionary) -> Rect2:
	var cx := float(r.get("cx", 0)) * CELL - HALF.x
	var cz := float(r.get("cz", 0)) * CELL - HALF.y
	return Rect2(cx, cz, float(r.get("cw", 1)) * CELL, float(r.get("ch", 1)) * CELL)


func region_size_m(r: Dictionary) -> Vector2i:
	return Vector2i(int(r.get("cw", 1)) * int(CELL), int(r.get("ch", 1)) * int(CELL))


func region_at_cell(cx: int, cz: int) -> Dictionary:
	for r in regions:
		if region_rect_cells(r).has_point(Vector2i(cx, cz)):
			return r
	return {}


func can_place(cx: int, cz: int, cw: int, ch: int) -> bool:
	if cw < 1 or ch < 1 or cw > MAX_CELLS or ch > MAX_CELLS:
		return false
	if cx < 0 or cz < 0 or cx + cw > GRID or cz + ch > GRID:
		return false
	var rr := Rect2i(cx, cz, cw, ch)
	for r in regions:
		if region_rect_cells(r).intersects(rr):
			return false
	return true


func count_biome(biome: String) -> int:
	var n := 0
	for r in regions:
		if String(r.get("biome", "")) == biome:
			n += 1
	return n


func auto_name(biome: String) -> String:
	return "%s-%02d" % [biome_name(biome), count_biome(biome) + 1]


func add_region(name: String, biome: String, cx: int, cz: int, cw: int, ch: int) -> Dictionary:
	if not can_place(cx, cz, cw, ch):
		return {}
	var nm := name.strip_edges()
	if nm == "":
		nm = auto_name(biome)
	var r := {
		"id": _next_id, "name": nm, "biome": biome, "cx": cx, "cz": cz, "cw": cw, "ch": ch,
		"seed": int(100000 + _next_id * 7919 + cx * 131 + cz * 17 + cw * 53 + ch * 97 + nm.hash() % 9973),
	}
	_next_id += 1
	regions.append(r)
	return r


func remove_region(id: int) -> bool:
	if id == 0:
		return false
	for i in regions.size():
		if int(regions[i].get("id", -1)) == id:
			regions.remove_at(i)
			return true
	return false


func rename_region(id: int, name: String) -> bool:
	var r := region_by_id(id)
	if r.is_empty():
		return false
	var nm := name.strip_edges()
	if nm == "":
		return false
	r["name"] = nm
	return true


func to_save() -> Dictionary:
	var out: Array = []
	for r in regions:
		out.append({
			"id": int(r.get("id", 0)), "name": String(r.get("name", "")), "biome": String(r.get("biome", "wasteland")),
			"cx": int(r.get("cx", 0)), "cz": int(r.get("cz", 0)), "cw": int(r.get("cw", 1)), "ch": int(r.get("ch", 1)),
			"seed": int(r.get("seed", 1)),
		})
	return {"regions": out, "next_id": _next_id}


func from_save(data) -> void:
	if typeof(data) != TYPE_DICTIONARY:
		return
	var arr = data.get("regions", [])
	if typeof(arr) != TYPE_ARRAY or arr.size() == 0:
		return
	var loaded: Array = []
	var has_camp := false
	var max_id := 0
	for it in arr:
		if typeof(it) != TYPE_DICTIONARY:
			continue
		var r := {
			"id": int(it.get("id", 0)), "name": String(it.get("name", "区域")), "biome": String(it.get("biome", "wasteland")),
			"cx": int(it.get("cx", 0)), "cz": int(it.get("cz", 0)), "cw": int(it.get("cw", 1)), "ch": int(it.get("ch", 1)),
			"seed": int(it.get("seed", 1)),
		}
		r["cx"] = clampi(int(r["cx"]), 0, GRID - 1)
		r["cz"] = clampi(int(r["cz"]), 0, GRID - 1)
		r["cw"] = clampi(int(r["cw"]), 1, GRID - int(r["cx"]))
		r["ch"] = clampi(int(r["ch"]), 1, GRID - int(r["cz"]))
		if int(r["id"]) == 0:
			# 营地固定为初始 128×128
			r["biome"] = "camp"
			r["name"] = String(r["name"]) if String(r["name"]) != "" else "营地·周边"
			has_camp = true
		loaded.append(r)
		max_id = maxi(max_id, int(r["id"]))
	if not has_camp:
		loaded.push_front({"id": 0, "name": "营地·周边", "biome": "camp", "cx": 14, "cz": 14, "cw": 4, "ch": 4, "seed": 20260601})
	regions = loaded
	_next_id = maxi(max_id + 1, int(data.get("next_id", max_id + 1)))
