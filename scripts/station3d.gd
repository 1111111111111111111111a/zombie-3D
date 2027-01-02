extends Node3D
## v0.78 工作台（照《明日之后》工作台口径：摆在场上的制作设施，靠近可打开制作面板）
## 只负责 3D 造型 + 状态数据（level / queue），制作推进与出货由 main.gd 统一走 _update_stations。
const StationData := preload("res://scripts/stations3d.gd")

var kind := "gear"
var level := 1
var queue: Array = []          # [{idx:int, k:int(份数), d:int(已完成份数), t:float(当前份已用时间), total:float(单份时长)}]
var interact_r := 2.9


func setup(k: String, yaw: float = 0.0) -> void:
	kind = k
	rotation.y = yaw
	_build()


func _mat(col: Color, rough: float = 0.86, metal: float = 0.0) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	m.metallic_specular = 0.35 if metal < 0.5 else 0.6
	return m


func _box(parent: Node3D, size: Vector3, pos: Vector3, col: Color, rot_deg: Vector3 = Vector3.ZERO, metal: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(col, 0.9 - 0.25 * metal, metal)
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _cyl(parent: Node3D, r: float, h: float, pos: Vector3, col: Color, rot_deg: Vector3 = Vector3.ZERO, r_top: float = -1.0, metal: float = 0.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.bottom_radius = r
	cm.top_radius = r if r_top < 0.0 else r_top
	cm.height = h
	cm.radial_segments = 10
	mi.mesh = cm
	mi.material_override = _mat(col, 0.9 - 0.25 * metal, metal)
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _torus(parent: Node3D, inner: float, outer: float, pos: Vector3, col: Color, rot_deg: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = inner
	tm.outer_radius = outer
	tm.rings = 8
	tm.ring_segments = 10
	mi.mesh = tm
	mi.material_override = _mat(col)
	mi.position = pos
	mi.rotation_degrees = rot_deg
	parent.add_child(mi)
	return mi


func _build() -> void:
	var wood := Color(0.37, 0.28, 0.19)
	var wood_dk := Color(0.25, 0.18, 0.12)
	var wood_lt := Color(0.46, 0.36, 0.25)
	var steel := Color(0.40, 0.42, 0.44)
	var steel_dk := Color(0.24, 0.26, 0.28)
	var rust := Color(0.40, 0.24, 0.15)
	var body := Node3D.new()
	body.name = "Body"
	add_child(body)

	var is_repair := kind == "repair"
	var top_col := Color(0.30, 0.32, 0.34) if is_repair else wood_lt
	var top_y := 0.88
	# 台面 + 四条腿 + 下层横撑（玩家站面前时面朝 -Z，台面在 z=0）
	_box(body, Vector3(1.62, 0.11, 0.86), Vector3(0.0, top_y, 0.0), top_col, Vector3.ZERO, 0.45 if is_repair else 0.0)
	_box(body, Vector3(1.66, 0.035, 0.90), Vector3(0.0, top_y + 0.075, 0.0), top_col.lightened(0.08), Vector3.ZERO, 0.35 if is_repair else 0.0)
	for lx in [-0.72, 0.72]:
		for lz in [-0.34, 0.34]:
			_box(body, Vector3(0.12, top_y, 0.12), Vector3(lx, top_y * 0.5, lz), wood_dk)
	# 下层搁板
	_box(body, Vector3(1.46, 0.055, 0.70), Vector3(0.0, 0.30, 0.0), wood)
	box_side_guard(body, top_y)
	# 碰撞（可挡人，不能穿过去）
	var sb := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = Vector3(1.66, 1.3, 0.9)
	cs.shape = shape
	cs.position = Vector3(0.0, 0.65, 0.0)
	sb.add_child(cs)
	add_child(sb)

	match kind:
		"gear":
			_build_gear(body, top_y, wood, wood_dk, wood_lt, steel, steel_dk, rust)
		"bench":
			_build_bench(body, top_y, wood, wood_dk, wood_lt, steel, steel_dk, rust)
		"repair":
			_build_repair(body, top_y, wood, wood_dk, wood_lt, steel, steel_dk, rust)


func box_side_guard(body: Node3D, top_y: float) -> void:
	# 台面后沿挡沿（防止小件滑落）
	_box(body, Vector3(1.62, 0.07, 0.06), Vector3(0.0, top_y + 0.17, -0.40), Color(0.30, 0.22, 0.15))


# 装备制作台：后立工具挂板（柴刀 / 石斧 / 石镐剪影）+ 台钳 + 零件木箱 + 铁砧块
func _build_gear(body: Node3D, ty: float, wood: Color, wood_dk: Color, wood_lt: Color, steel: Color, steel_dk: Color, rust: Color) -> void:
	# 挂板 + 两根立柱
	_box(body, Vector3(1.50, 0.86, 0.05), Vector3(0.0, ty + 0.56, -0.39), wood_dk)
	_box(body, Vector3(1.54, 0.06, 0.09), Vector3(0.0, ty + 1.02, -0.39), wood)
	for px in [-0.70, 0.70]:
		_box(body, Vector3(0.09, 1.10, 0.09), Vector3(px, ty + 0.42, -0.42), wood_dk)
	# 挂板上的工具剪影：柴刀 / 石斧 / 石镐
	_box(body, Vector3(0.075, 0.52, 0.028), Vector3(-0.45, ty + 0.60, -0.355), steel, Vector3(0.0, 0.0, 9.0), 0.8)      # 柴刀刀身
	_box(body, Vector3(0.06, 0.17, 0.05), Vector3(-0.50, ty + 0.30, -0.355), wood_dk, Vector3(0.0, 0.0, 9.0))              # 刀柄
	_box(body, Vector3(0.045, 0.40, 0.04), Vector3(0.05, ty + 0.56, -0.35), wood_lt, Vector3(0.0, 0.0, 14.0))             # 斧柄
	_box(body, Vector3(0.20, 0.14, 0.045), Vector3(0.11, ty + 0.80, -0.35), steel, Vector3(0.0, 0.0, 14.0), 0.8)          # 斧头
	_box(body, Vector3(0.045, 0.42, 0.04), Vector3(0.42, ty + 0.58, -0.35), wood_lt, Vector3(0.0, 0.0, -12.0))           # 镐柄
	_box(body, Vector3(0.32, 0.07, 0.045), Vector3(0.43, ty + 0.80, -0.35), steel, Vector3(0.0, 0.0, -12.0), 0.8)         # 镐头
	# 台面前沿台钳（金属）
	_box(body, Vector3(0.20, 0.16, 0.20), Vector3(0.58, ty + 0.19, 0.26), steel_dk, Vector3.ZERO, 0.85)
	_box(body, Vector3(0.10, 0.10, 0.26), Vector3(0.58, ty + 0.30, 0.26), steel, Vector3.ZERO, 0.85)
	_cyl(body, 0.025, 0.34, Vector3(0.58, ty + 0.24, 0.48), rust, Vector3(90.0, 0.0, 0.0), -1.0, 0.6)
	# 小铁砧块
	_box(body, Vector3(0.30, 0.12, 0.20), Vector3(-0.42, ty + 0.14, 0.18), steel_dk, Vector3.ZERO, 0.85)
	_box(body, Vector3(0.16, 0.08, 0.14), Vector3(-0.42, ty + 0.06, 0.18), steel_dk, Vector3.ZERO, 0.85)
	# 零件木箱（台面右后，敞口 + 零件）
	_box(body, Vector3(0.42, 0.20, 0.30), Vector3(0.20, ty + 0.185, -0.16), wood, Vector3(0.0, -8.0, 0.0))
	_box(body, Vector3(0.46, 0.035, 0.34), Vector3(0.20, ty + 0.30, -0.16), wood_dk, Vector3(0.0, -8.0, 0.0))
	_box(body, Vector3(0.10, 0.06, 0.08), Vector3(0.14, ty + 0.33, -0.14), steel, Vector3(0.0, 20.0, 0.0), 0.8)
	_box(body, Vector3(0.08, 0.05, 0.10), Vector3(0.27, ty + 0.32, -0.18), rust, Vector3(0.0, -14.0, 12.0), 0.5)
	# 台下搁板：木料垛
	_box(body, Vector3(0.70, 0.06, 0.24), Vector3(-0.36, 0.36, 0.08), wood_lt, Vector3(0.0, 4.0, 0.0))
	_box(body, Vector3(0.62, 0.06, 0.22), Vector3(-0.38, 0.42, 0.10), wood, Vector3(0.0, -6.0, 0.0))


# 建材工作台：台面码木板 + 弹药箱（军绿）+ 绷带卷 + 麻绳圈 + 台钳
func _build_bench(body: Node3D, ty: float, wood: Color, wood_dk: Color, wood_lt: Color, steel: Color, steel_dk: Color, rust: Color) -> void:
	# 木板垛（左前，3 层错缝）
	_box(body, Vector3(0.76, 0.055, 0.24), Vector3(-0.34, ty + 0.115, 0.16), wood_lt, Vector3(0.0, 3.0, 0.0))
	_box(body, Vector3(0.72, 0.055, 0.22), Vector3(-0.35, ty + 0.175, 0.15), wood, Vector3(0.0, -5.0, 0.0))
	_box(body, Vector3(0.66, 0.055, 0.22), Vector3(-0.33, ty + 0.235, 0.17), wood_lt, Vector3(0.0, 6.0, 0.0))
	# 军绿弹药箱（右后）+ 箱盖微开
	_box(body, Vector3(0.46, 0.26, 0.32), Vector3(0.46, ty + 0.215, -0.16), Color(0.25, 0.30, 0.19), Vector3(0.0, 6.0, 0.0))
	_box(body, Vector3(0.48, 0.045, 0.34), Vector3(0.46, ty + 0.37, -0.17), Color(0.30, 0.35, 0.22), Vector3(-14.0, 6.0, 0.0))
	_box(body, Vector3(0.10, 0.05, 0.03), Vector3(0.46, ty + 0.24, 0.005), steel_dk, Vector3(0.0, 6.0, 0.0), 0.8)
	# 绷带卷（白，2 卷）
	_cyl(body, 0.075, 0.20, Vector3(0.06, ty + 0.125, 0.20), Color(0.86, 0.84, 0.78), Vector3(0.0, 0.0, 90.0))
	_cyl(body, 0.070, 0.18, Vector3(0.02, ty + 0.125, 0.34), Color(0.82, 0.80, 0.74), Vector3(0.0, 18.0, 90.0))
	# 麻绳圈（左后）
	_torus(body, 0.12, 0.205, Vector3(-0.46, ty + 0.115, -0.20), Color(0.58, 0.47, 0.30))
	_torus(body, 0.11, 0.195, Vector3(-0.46, ty + 0.165, -0.20), Color(0.52, 0.42, 0.26))
	# 台钳
	_box(body, Vector3(0.18, 0.16, 0.18), Vector3(-0.03, ty + 0.19, -0.08), steel_dk, Vector3.ZERO, 0.85)
	_box(body, Vector3(0.09, 0.11, 0.24), Vector3(-0.03, ty + 0.30, -0.08), steel, Vector3.ZERO, 0.85)
	# 台下：麻袋 + 碎木料
	_box(body, Vector3(0.42, 0.34, 0.32), Vector3(-0.42, 0.50, 0.06), Color(0.52, 0.44, 0.30), Vector3(0.0, 6.0, 0.0))
	_box(body, Vector3(0.36, 0.34, 0.30), Vector3(0.46, 0.50, 0.04), Color(0.47, 0.39, 0.26), Vector3(0.0, -8.0, 0.0))


# 修理台：钢台面 + 砂轮架 + 油壶 + 工具箱 + 扳手
func _build_repair(body: Node3D, ty: float, wood: Color, wood_dk: Color, wood_lt: Color, steel: Color, steel_dk: Color, rust: Color) -> void:
	# 后立砂轮架 + 立式砂轮
	_box(body, Vector3(0.10, 0.58, 0.10), Vector3(-0.50, ty + 0.35, -0.24), steel_dk, Vector3.ZERO, 0.7)
	_cyl(body, 0.21, 0.075, Vector3(-0.50, ty + 0.66, -0.24), Color(0.52, 0.50, 0.46), Vector3(0.0, 0.0, 90.0), -1.0, 0.2)
	_cyl(body, 0.06, 0.11, Vector3(-0.50, ty + 0.66, -0.24), steel, Vector3(0.0, 0.0, 90.0), -1.0, 0.8)
	_box(body, Vector3(0.05, 0.05, 0.28), Vector3(-0.36, ty + 0.70, -0.12), wood_dk, Vector3(-24.0, 0.0, 0.0))
	# 工具箱（暗红铁皮，右侧）
	_box(body, Vector3(0.50, 0.24, 0.28), Vector3(0.40, ty + 0.20, -0.14), Color(0.36, 0.17, 0.13), Vector3(0.0, -4.0, 0.0), 0.5)
	_box(body, Vector3(0.52, 0.035, 0.30), Vector3(0.40, ty + 0.33, -0.14), Color(0.42, 0.20, 0.15), Vector3(0.0, -4.0, 0.0), 0.5)
	_box(body, Vector3(0.16, 0.03, 0.03), Vector3(0.40, ty + 0.37, -0.14), steel_dk, Vector3(0.0, -4.0, 0.0), 0.8)
	# 油壶（细颈壶）
	_cyl(body, 0.09, 0.16, Vector3(0.03, ty + 0.16, 0.20), Color(0.44, 0.38, 0.22), Vector3.ZERO, 0.07)
	_cyl(body, 0.022, 0.18, Vector3(0.03, ty + 0.30, 0.20), Color(0.50, 0.42, 0.24), Vector3(0.0, 0.0, 22.0), 0.03)
	# 扳手 + 螺丝刀（台面前沿）
	_box(body, Vector3(0.36, 0.03, 0.055), Vector3(-0.16, ty + 0.095, 0.30), steel, Vector3(0.0, 14.0, 0.0), 0.9)
	_box(body, Vector3(0.10, 0.035, 0.09), Vector3(-0.35, ty + 0.095, 0.345), steel, Vector3(0.0, 14.0, 0.0), 0.9)
	_cyl(body, 0.018, 0.16, Vector3(0.20, ty + 0.095, 0.32), rust, Vector3(0.0, 0.0, 90.0), -1.0, 0.5)
	_cyl(body, 0.028, 0.09, Vector3(0.09, ty + 0.095, 0.32), wood_dk, Vector3(0.0, 0.0, 90.0))
	# 台下：备用铁料 + 木箱
	_box(body, Vector3(0.56, 0.10, 0.26), Vector3(0.34, 0.38, 0.06), steel_dk, Vector3(0.0, 6.0, 0.0), 0.7)
	_box(body, Vector3(0.46, 0.10, 0.24), Vector3(0.32, 0.48, 0.08), steel, Vector3(0.0, -4.0, 0.0), 0.7)
	_box(body, Vector3(0.38, 0.30, 0.30), Vector3(-0.40, 0.48, 0.04), wood, Vector3(0.0, 8.0, 0.0))
