class_name WorldMap3D
extends RefCounted
## v0.66 第一张局部地图「营地 + 周边」128×128m 的数据定义。
## 地图不写死在场景逻辑里：边界、道路、分区、出口、生成表都在这里；
## 以后加新局部地图 = 再写一份同样的定义，用出口挂点对接（或按出口按需加载邻图）。

const SIZE := 128.0
const HALF := 64.0
# 可行走范围：南边到河岸为止，其余三边到地图边缘内一点（出口处另有路障碰撞）
const BOUNDS_MIN := Vector2(-58.5, -58.5)
const BOUNDS_MAX := Vector2(58.5, 53.5)

# —— 主公路：沿用原试验场折线，向东西两端延长到地图边缘（东端 = 未开放出口）——
const ROAD_PTS: Array[Vector2] = [
	Vector2(-64.0, 12.8), Vector2(-56.0, 10.85), Vector2(-48.0, 9.0), Vector2(-34.0, 6.0), Vector2(-22.0, 3.5),
	Vector2(-11.0, 2.2), Vector2(-3.0, 1.0), Vector2(4.0, -0.8), Vector2(9.0, -5.0), Vector2(13.0, -11.0),
	Vector2(20.0, -19.0), Vector2(30.0, -27.0), Vector2(48.0, -36.0), Vector2(56.0, -40.0), Vector2(64.0, -44.0),
]
const ROAD_HALF_W := 2.85

# —— 土路支线（连接各分区）——
const TRACK_WOODS: Array[Vector2] = [Vector2(-24.0, 3.7), Vector2(-27.0, -5.0), Vector2(-32.0, -15.0), Vector2(-36.0, -24.0), Vector2(-39.0, -31.0)]
const TRACK_QUARRY: Array[Vector2] = [Vector2(20.0, -19.0), Vector2(25.0, -27.0), Vector2(30.0, -36.0), Vector2(33.0, -42.0)]
const TRACK_GAS: Array[Vector2] = [Vector2(42.0, -33.1), Vector2(45.2, -31.2), Vector2(47.6, -30.4)]
const TRACK_NORTH: Array[Vector2] = [Vector2(-4.0, -12.0), Vector2(-6.0, -24.0), Vector2(-9.0, -38.0), Vector2(-12.0, -50.0), Vector2(-12.0, -61.0)]
const TRACKS := [TRACK_WOODS, TRACK_QUARRY, TRACK_GAS, TRACK_NORTH]
const TRACK_HALF_W := 1.10

# —— 分区（地表色、生成表、演示标注）——
const CAMP_C := Vector2(0.0, -6.0)
const CAMP_R := 18.0
const WOODS_C := Vector2(-40.0, -32.0)
const WOODS_R := 16.0
const QUARRY_C := Vector2(34.0, -46.0)
const QUARRY_R := 12.0
const GAS_C := Vector2(50.6, -29.0)
const GAS_R := 11.5
# 加油站水泥台（草地/散物避让用）
const GAS_PAD_MIN := Vector2(43.8, -34.6)
const GAS_PAD_MAX := Vector2(59.4, -23.2)

# —— 河：从 RIVER_NORTH_Z 往南是水面（shader 里加噪声岸线）——
const RIVER_NORTH_Z := 52.0
const RIVER_MUD_Z := 49.6   # 从这条 z 往南开始混河滩泥色

# —— 出口挂点（以后接相邻局部图）——
const EXIT_EAST := Vector2(57.4, -40.9)
const EXIT_NORTH := Vector2(-12.0, -56.6)

# —— 常驻丧尸生成表（营地 18m 内不刷；越远越多越狠）——
const ZOMBIE_SPAWNS := [
	{"zone": "road", "kind": "walker", "pos": Vector2(-19.0, -1.8)},
	{"zone": "road", "kind": "walker", "pos": Vector2(17.0, -17.2)},
	{"zone": "woods", "kind": "walker", "pos": Vector2(-34.5, -27.5)},
	{"zone": "woods", "kind": "walker", "pos": Vector2(-43.5, -36.0)},
	{"zone": "quarry", "kind": "walker", "pos": Vector2(30.2, -42.4)},
	{"zone": "quarry", "kind": "walker", "pos": Vector2(38.6, -49.2)},
	{"zone": "gas", "kind": "walker", "pos": Vector2(45.6, -29.8)},
	{"zone": "gas", "kind": "walker", "pos": Vector2(52.9, -33.6)},
	{"zone": "gas", "kind": "walker", "pos": Vector2(55.4, -25.4)},
	{"zone": "gas", "kind": "walker", "pos": Vector2(44.8, -35.6)},
	{"zone": "gas", "kind": "brute", "pos": Vector2(52.6, -30.8)},
]


static func seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 0.00001), 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func poly_dist(pts: Array, p: Vector2) -> float:
	var best := 1e9
	for i in range(pts.size() - 1):
		best = minf(best, seg_dist(p, pts[i], pts[i + 1]))
	return best


static func dist_to_road(p: Vector2) -> float:
	return poly_dist(ROAD_PTS, p)


static func dist_to_track(p: Vector2) -> float:
	var best := 1e9
	for tr in TRACKS:
		best = minf(best, poly_dist(tr, p))
	return best


static func road_dir_at(x: float, z: float) -> Vector2:
	var p := Vector2(x, z)
	var best := 1e9
	var bdir := Vector2(0.0, -1.0)
	for i in range(ROAD_PTS.size() - 1):
		var a: Vector2 = ROAD_PTS[i]
		var b: Vector2 = ROAD_PTS[i + 1]
		var ab := b - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		if d < best:
			best = d
			bdir = ab.normalized()
	return bdir


static func in_gas_pad(p: Vector2) -> bool:
	return p.x > GAS_PAD_MIN.x and p.x < GAS_PAD_MAX.x and p.y > GAS_PAD_MIN.y and p.y < GAS_PAD_MAX.y


static func quarry_weight(p: Vector2) -> float:
	return 1.0 - smoothstep(QUARRY_R * 0.55, QUARRY_R + 0.6, p.distance_to(QUARRY_C))


static func woods_weight(p: Vector2) -> float:
	return 1.0 - smoothstep(WOODS_R * 0.42, WOODS_R + 0.8, p.distance_to(WOODS_C))


# 地表权重贴图采样（与 shaders/ground_waste.gdshader 约定一致）：r=林地苔绿 g=采石灰粉 b=河滩泥
static func ground_weights(p: Vector2) -> Vector4:
	var w := Vector4(0.0, 0.0, 0.0, 0.0)
	w.x = woods_weight(p)
	w.y = quarry_weight(p)
	w.z = smoothstep(RIVER_MUD_Z, RIVER_NORTH_Z + 1.4, p.y)
	return w
