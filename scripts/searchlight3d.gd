extends Node3D
## v0.62 探照灯（废土孤影）
## 木架瞭望塔 + 可回转灯头：SpotLight3D 实光 + 加色体积光锥 + 镜片光晕 + 地面光斑 + 光束里飘的浮尘
## 用法：SearchLight3D.new() → add_child → setup(pos, 朝向中心角度, seed)
## 朝向角同 Node3D.rotation.y：0 = 灯头朝 -Z，180 = 朝 +Z（南）。

const BEAM_SHADER := preload("res://shaders/beam_cone.gdshader")
const GLOW_SHADER := preload("res://shaders/light_glow.gdshader")

# —— 可调参数 ——
var tower_scale := 0.90       # 塔身整体缩放（0.9 后灯头离地约 3.92m，俯视角下灯头刚好整只在画面里）
var lamp_h := 4.36            # 灯头离塔底高度（缩放前的建模高度）
var pitch_deg := 46.0         # 灯光俯角（往下压多少）
var sweep_center_deg := 180.0 # 摆动中心朝向
var sweep_half_deg := 40.0    # 左右各摆多少度
var sweep_period := 9.6       # 一个来回多少秒
var sweep_phase := 0.0
var beam_angle_deg := 11.5    # 聚光锥半角（SpotLight3D.spot_angle）
var beam_range := 26.0
var beam_energy := 34.0
var beam_color := Color(0.74, 0.87, 1.0)
var beam_intensity := 0.46    # 体积光锥亮度
var pool_intensity := 0.34    # 地面光斑亮度
var lens_intensity := 0.95    # 镜片光晕亮度
var flicker_on := true
var cast_shadow := false

var pivot: Node3D      # 回转座（只绕 Y 转：叉臂 + 转盘 + 底座）
var head: Node3D       # 俯仰灯头（只绕 X 俯仰：大灯筒 + 镜片 + 光锥 + 实光）
const LENS_Z := -0.60  # 镜片面在灯头局部坐标里的 z（出光口）
const CONE_Z := -0.58  # 光锥/实光起点
var beam: SpotLight3D
var cone: MeshInstance3D
var lens_glow: MeshInstance3D
var pool: MeshInstance3D
var motes: CPUParticles3D
var beam_mat: ShaderMaterial
var lens_mat: ShaderMaterial
var pool_mat: ShaderMaterial

var _t := 0.0
var _beam_len := 8.0
var _built := false
var _mats := {}
var _troot: Node3D


func setup(pos: Vector3, yaw_center_deg: float = 180.0, seed_v: int = 1, sweep_half: float = 40.0, period: float = 9.6) -> void:
	position = pos
	sweep_center_deg = yaw_center_deg
	sweep_half_deg = sweep_half
	sweep_period = period
	sweep_phase = float(abs(seed_v) % 13) * 0.61
	if not _built:
		_built = true
		_beam_len = lamp_h / sin(deg_to_rad(pitch_deg))   # 灯头枢轴 → 地面落点（灯头局部单位，塔整体另外缩放）
		_build_tower()
		_build_lamp()
	pivot.rotation = Vector3(0.0, deg_to_rad(sweep_center_deg), 0.0)
	head.rotation = Vector3(deg_to_rad(-pitch_deg), 0.0, 0.0)
	_update_aim(0.0)


func _mat(col: Color, rough: float = 0.95, metal: float = 0.0) -> StandardMaterial3D:
	var key := "%s|%s|%s" % [col.to_html(false), rough, metal]
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.roughness = rough
		m.metallic = metal
		_mats[key] = m
	return _mats[key]


func _box(parent: Node3D, size: Vector3, col: Color, pos: Vector3, rot: Vector3 = Vector3.ZERO, rough: float = 0.95) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(col, rough)
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _cyl(parent: Node3D, r_top: float, r_bot: float, h: float, col: Color, pos: Vector3, rot: Vector3 = Vector3.ZERO, rough: float = 0.8, metal: float = 0.15, segs: int = 16) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = segs
	cm.rings = 1
	mi.mesh = cm
	mi.material_override = _mat(col, rough, metal)
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _beam_between(parent: Node3D, a: Vector3, b: Vector3, thick: float, col: Color, rough: float = 0.95) -> MeshInstance3D:
	var d := b - a
	var length := d.length()
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(thick, length, thick)
	mi.mesh = bm
	mi.material_override = _mat(col, rough)
	mi.position = (a + b) * 0.5
	mi.quaternion = Quaternion(Vector3.UP, d.normalized())
	parent.add_child(mi)
	return mi


# 四条塔腿在高度 y 处的角点
func _leg_pt(sx: float, sz: float, y: float) -> Vector3:
	var k := clampf(y / 3.42, 0.0, 1.0)
	var sp := lerpf(0.82, 0.56, k)
	return Vector3(sx * sp, y, sz * sp)


# —————————————————— 木架瞭望塔 ——————————————————
func _build_tower() -> void:
	var wood := Color(0.36, 0.27, 0.19)
	var wood_dk := Color(0.25, 0.19, 0.135)
	var wood_lt := Color(0.45, 0.35, 0.24)
	var wood_gy := Color(0.33, 0.30, 0.25)
	var rust := Color(0.34, 0.20, 0.14)
	var steel_dk := Color(0.17, 0.18, 0.17)
	var sand_c := Color(0.40, 0.35, 0.25)
	_troot = Node3D.new()
	_troot.name = "Tower"
	_troot.scale = Vector3.ONE * tower_scale
	add_child(_troot)

	# 四条腿（略微收分）+ 底脚垫石
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_beam_between(_troot, _leg_pt(sx, sz, 0.0), _leg_pt(sx, sz, 3.50), 0.15, wood_dk)
			_box(_troot, Vector3(0.42, 0.13, 0.42), Color(0.36, 0.35, 0.33), Vector3(sx * 0.84, 0.055, sz * 0.84), Vector3(0.0, 0.2 * sx * sz, 0.0), 1.0)

	# 四面交叉斜撑：下段满 X，上段随机断一根（旧塔）
	var sides := [[-1.0, -1.0, -1.0, 1.0], [-1.0, -1.0, 1.0, -1.0], [1.0, -1.0, 1.0, 1.0], [-1.0, 1.0, 1.0, 1.0]]
	var sd := 0
	for s in sides:
		var ax := float(s[0]); var az := float(s[1]); var bx := float(s[2]); var bz := float(s[3])
		# 下段 X（0.30 → 1.92）
		_beam_between(_troot, _leg_pt(ax, az, 0.30), _leg_pt(bx, bz, 1.92), 0.06, wood)
		_beam_between(_troot, _leg_pt(bx, bz, 0.30), _leg_pt(ax, az, 1.92), 0.06, wood_dk)
		# 上段 X（1.92 → 3.30）：每面缺一根/歪一根
		if sd != 2:
			_beam_between(_troot, _leg_pt(ax, az, 1.92), _leg_pt(bx, bz, 3.30), 0.06, wood_dk)
		else:
			# 断掉垂挂的半截
			var p0 := _leg_pt(ax, az, 1.92)
			var p1 := _leg_pt(bx, bz, 2.55)
			_beam_between(_troot, p0, p1, 0.06, wood)
		if sd != 0:
			_beam_between(_troot, _leg_pt(bx, bz, 1.92), _leg_pt(ax, az, 3.30), 0.06, wood_gy)
		# 横档：中段 + 平台下
		_beam_between(_troot, _leg_pt(ax, az, 1.92), _leg_pt(bx, bz, 1.92), 0.065, wood)
		_beam_between(_troot, _leg_pt(ax, az, 3.34), _leg_pt(bx, bz, 3.34), 0.085, wood_dk)
		sd += 1

	# 平台：框梁 + 5 块木板。前缘（灯头一侧 local -Z）收短到 -0.60，让灯头的光锥从平台前沿以外射出去（不照亮自家甲板）
	_box(_troot, Vector3(1.72, 0.10, 0.10), wood_dk, Vector3(0.0, 3.35, -0.62))
	_box(_troot, Vector3(1.72, 0.10, 0.10), wood_dk, Vector3(0.0, 3.35, 0.81))
	_box(_troot, Vector3(0.10, 0.10, 1.52), wood_dk, Vector3(-0.81, 3.35, 0.095))
	_box(_troot, Vector3(0.10, 0.10, 1.52), wood_dk, Vector3(0.81, 3.35, 0.095))
	var plank_cols := [wood_lt, wood, wood_gy, wood, wood_lt]
	for i in 5:
		var pz := -0.45 + float(i) * 0.30
		_box(_troot, Vector3(1.66, 0.06, 0.295), plank_cols[i], Vector3(0.0, 3.42 + 0.006 * float(i % 2), pz), Vector3(0.0, 0.0, 0.012 * float(i - 2)))

	# 护栏：4 根角柱 + 左右/后排横杆；正面（灯头这面）护栏早就没了，只剩左前角一根断桩
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			_box(_troot, Vector3(0.075, 0.92, 0.075), wood_dk, Vector3(sx * 0.78, 3.88, sz * 0.78), Vector3(0.03 * sx, 0.0, -0.03 * sz))
	_point_rail(false, 0.78, 0.0, 0.86, 0.0, wood, wood_dk)    # 右（沿 Z）
	_point_rail(false, -0.78, 0.0, 0.86, 0.0, wood_lt, wood)   # 左（沿 Z）
	_point_rail(true, 0.0, -0.78, 0.86, 0.0, wood, wood_dk)    # 背面（沿 X，local -Z 一侧）
	# 朝灯头这一面（local +Z，正对镜头）早已没有护栏：只在两根角柱上留两小截断桩，别挡灯头
	_beam_between(_troot, Vector3(-0.78, 3.93, 0.78), Vector3(-0.52, 3.86, 0.755), 0.065, wood_dk)
	_beam_between(_troot, Vector3(0.78, 4.31, 0.78), Vector3(0.58, 4.22, 0.765), 0.07, wood)
	# 前沿两侧码着的沙袋（让开中间的光锥通道）+ 弹药箱
	for i in 3:
		_box(_troot, Vector3(0.30, 0.17, 0.26), sand_c, Vector3(-0.60, 3.55 + float(i) * 0.165, -0.44 + float(i % 2) * 0.04), Vector3(0.02 * float(i - 1), 0.12 * float(i), 0.04 * float(i - 1)))
	for i in 2:
		_box(_troot, Vector3(0.30, 0.16, 0.25), sand_c.darkened(0.08), Vector3(0.60, 3.55 + float(i) * 0.16, -0.44 - float(i % 2) * 0.04), Vector3(0.0, 0.18 * float(i), -0.03 + 0.05 * float(i)))
	_box(_troot, Vector3(0.44, 0.24, 0.28), Color(0.24, 0.26, 0.18), Vector3(-0.46, 3.57, 0.34), Vector3(0.0, 0.35, 0.0), 0.85)
	_box(_troot, Vector3(0.46, 0.03, 0.30), Color(0.20, 0.22, 0.16), Vector3(-0.46, 3.70, 0.34), Vector3(0.0, 0.35, 0.0), 0.85)

	# 木梯（背面 local -Z，靠在平台边；镜头在南侧，梯子放背面不挡灯）
	var l0 := Vector3(0.0, 0.06, -1.16)
	var l1 := Vector3(0.0, 3.52, -0.80)
	for sx in [-1.0, 1.0]:
		_beam_between(_troot, l0 + Vector3(sx * 0.24, 0.0, 0.0), l1 + Vector3(sx * 0.24, 0.0, 0.0), 0.065, wood_dk)
	for r in 9:
		var u := (float(r) + 0.55) / 9.6
		var p := l0.lerp(l1, u)
		_beam_between(_troot, p + Vector3(-0.24, 0.0, 0.0), p + Vector3(0.24, 0.0, 0.0), 0.05, wood)

	# 灯座：立在平台南沿（local +Z）外挑的钢垫板上，灯头整只探出甲板边，光锥不扫自家甲板
	_box(_troot, Vector3(1.02, 0.05, 0.44), Color(0.22, 0.23, 0.22), Vector3(0.0, 3.455, 0.83))
	_cyl(_troot, 0.28, 0.32, 0.05, rust, Vector3(0.0, 3.485, 0.52), Vector3.ZERO, 0.85, 0.2, 18)
	_cyl(_troot, 0.20, 0.215, 0.24, steel_dk, Vector3(0.0, 3.58, 0.52), Vector3.ZERO, 0.6, 0.32, 18)


func _point_rail(along_x: bool, x: float, z: float, half: float, y_off: float, col_top: Color, col_mid: Color) -> void:
	# 护栏顶杆 + 中杆：along_x = true 时沿 X 走向（前后两侧），否则沿 Z 走向（左右两侧）
	if along_x:
		_box(_troot, Vector3(half * 2.0, 0.075, 0.065), col_top, Vector3(x, 4.30 + y_off, z))
		_box(_troot, Vector3(half * 2.0, 0.065, 0.06), col_mid, Vector3(x, 3.90 + y_off, z))
	else:
		_box(_troot, Vector3(0.065, 0.075, half * 2.0), col_top, Vector3(x, 4.30 + y_off, z))
		_box(_troot, Vector3(0.06, 0.065, half * 2.0), col_mid, Vector3(x, 3.90 + y_off, z))


# —————————————————— 灯头 / 灯光 / 光锥 ——————————————————
# v0.62.1 改成真正的“防空探照灯”造型：粗长大圆筒灯身（前喇叭口 + 大玻璃镜片 + 遮光罩 + 尾部散热筋 + 吊环提手），
# 架在两侧带耳轴的重型 U 形叉臂 + 蜗轮箱 + 转盘 + 螺栓底座上——不是细杆小圆灯（那样像舞台帕灯）
func _build_lamp() -> void:
	var steel := Color(0.37, 0.38, 0.36)
	var steel_dk := Color(0.25, 0.26, 0.24)
	var steel_lt := Color(0.46, 0.47, 0.44)
	var rust := Color(0.40, 0.24, 0.16)
	var bolt := Color(0.30, 0.31, 0.30)

	pivot = Node3D.new()
	pivot.name = "LampPivot"
	pivot.position = Vector3(0.0, lamp_h, 0.52)
	_troot.add_child(pivot)

	# ———— 回转座（黄转）：转盘 + 螺栓底板 + 重型 U 形叉臂 + 蜗轮箱 ————
	_cyl(pivot, 0.44, 0.44, 0.055, steel, Vector3(0.0, -0.645, 0.0), Vector3.ZERO, 0.62, 0.35, 26)   # 底座法兰
	for i in 8:
		var ba := TAU * float(i) / 8.0 + 0.2
		_cyl(pivot, 0.028, 0.028, 0.035, bolt, Vector3(cos(ba) * 0.385, -0.615, sin(ba) * 0.385), Vector3.ZERO, 0.5, 0.5, 8)
	_cyl(pivot, 0.28, 0.30, 0.11, steel_dk, Vector3(0.0, -0.575, 0.0), Vector3.ZERO, 0.6, 0.35, 22)  # 转盘
	_box(pivot, Vector3(1.16, 0.10, 0.42), steel_dk, Vector3(0.0, -0.485, 0.02), Vector3.ZERO, 0.7)  # 叉臂横梁
	_box(pivot, Vector3(0.36, 0.26, 0.22), steel, Vector3(0.0, -0.42, 0.30), Vector3.ZERO, 0.65)      # 蜗轮箱
	_cyl(pivot, 0.055, 0.055, 0.08, rust, Vector3(0.25, -0.42, 0.36), Vector3(0.0, 0.0, PI * 0.5), 0.7, 0.3, 12)  # 摇把轴
	_box(pivot, Vector3(0.03, 0.20, 0.035), rust, Vector3(0.32, -0.42, 0.36), Vector3(0.0, 0.0, 0.25), 0.8)
	for sx in [-1.0, 1.0]:
		# 叉臂立板（上端圆弧耳轴座）
		_box(pivot, Vector3(0.085, 0.60, 0.36), steel_dk, Vector3(sx * 0.50, -0.17, 0.02), Vector3.ZERO, 0.65)
		_cyl(pivot, 0.155, 0.155, 0.115, steel_dk, Vector3(sx * 0.495, 0.0, 0.0), Vector3(0.0, 0.0, PI * 0.5), 0.65, 0.3, 20)
		_cyl(pivot, 0.07, 0.07, 0.15, rust, Vector3(sx * 0.51, 0.0, 0.0), Vector3(0.0, 0.0, PI * 0.5), 0.75, 0.3, 12)
		_box(pivot, Vector3(0.03, 0.30, 0.05), rust, Vector3(sx * 0.545, -0.24, 0.02), Vector3.ZERO, 0.8)
	# 侧边俯仰手轮
	_cyl(pivot, 0.105, 0.105, 0.03, rust, Vector3(0.585, -0.20, 0.12), Vector3(0.0, 0.0, PI * 0.5), 0.8, 0.25, 16)
	_cyl(pivot, 0.032, 0.032, 0.06, steel_dk, Vector3(0.585, -0.20, 0.12), Vector3(0.0, 0.0, PI * 0.5), 0.6, 0.3, 10)

	# ———— 灯头（绕耳轴俯仰）：大圆筒 ————
	head = Node3D.new()
	head.name = "LampHead"
	pivot.add_child(head)

	# 主筒身 r0.34 长 0.72（-0.38 .. +0.34）
	_cyl(head, 0.34, 0.34, 0.72, steel, Vector3(0.0, 0.0, -0.02), Vector3(PI * 0.5, 0.0, 0.0), 0.60, 0.32, 26)
	# 筒身两道箍带
	for bz in [-0.30, 0.10]:
		_cyl(head, 0.356, 0.356, 0.035, steel_dk, Vector3(0.0, 0.0, bz), Vector3(PI * 0.5, 0.0, 0.0), 0.62, 0.32, 26)
	# 前喇叭口（向出光口张开 r0.34 → 0.43）
	_cyl(head, 0.34, 0.43, 0.22, steel, Vector3(0.0, 0.0, -0.49), Vector3(PI * 0.5, 0.0, 0.0), 0.60, 0.32, 26)
	# 前口锈边框（比喇叭口略粗一圈）
	_cyl(head, 0.445, 0.445, 0.07, rust, Vector3(0.0, 0.0, -0.585), Vector3(PI * 0.5, 0.0, 0.0), 0.8, 0.22, 26)
	# 尾部散热段 + 四道散热环 + 尾盖
	_cyl(head, 0.265, 0.265, 0.30, steel_dk, Vector3(0.0, 0.0, 0.46), Vector3(PI * 0.5, 0.0, 0.0), 0.6, 0.32, 22)
	for i in 4:
		_cyl(head, 0.295, 0.295, 0.028, steel, Vector3(0.0, 0.0, 0.355 + float(i) * 0.068), Vector3(PI * 0.5, 0.0, 0.0), 0.62, 0.32, 22)
	_cyl(head, 0.15, 0.12, 0.10, steel_dk, Vector3(0.0, 0.0, 0.655), Vector3(PI * 0.5, 0.0, 0.0), 0.6, 0.3, 16)
	# 遮光罩：前伸的大顶檐 + 两侧颊板
	_box(head, Vector3(0.80, 0.032, 0.34), Color(0.30, 0.31, 0.29), Vector3(0.0, 0.405, -0.39), Vector3(-0.16, 0.0, 0.0), 0.62)
	_box(head, Vector3(0.032, 0.18, 0.30), Color(0.30, 0.31, 0.29), Vector3(-0.40, 0.28, -0.40), Vector3(-0.14, 0.0, 0.0), 0.62)
	_box(head, Vector3(0.032, 0.18, 0.30), Color(0.30, 0.31, 0.29), Vector3(0.40, 0.28, -0.40), Vector3(-0.14, 0.0, 0.0), 0.62)
	# 筒顶散热槽 + 两个吊环提手
	for i in 3:
		_box(head, Vector3(0.22, 0.03, 0.055), Color(0.10, 0.10, 0.10), Vector3(0.0, 0.335, 0.06 + float(i) * 0.09), Vector3.ZERO, 0.9)
	for hz in [-0.06, 0.22]:
		for sx in [-1.0, 1.0]:
			_box(head, Vector3(0.022, 0.085, 0.022), steel_lt, Vector3(sx * 0.085, 0.375, hz), Vector3.ZERO, 0.7)
		_box(head, Vector3(0.21, 0.026, 0.026), steel_lt, Vector3(0.0, 0.415, hz), Vector3.ZERO, 0.7)
	# 耳轴（两侧凸出的圆毂）+ 电缆盒
	for sx in [-1.0, 1.0]:
		_cyl(head, 0.10, 0.10, 0.10, steel_dk, Vector3(sx * 0.37, 0.0, 0.0), Vector3(0.0, 0.0, PI * 0.5), 0.62, 0.32, 16)
	_box(head, Vector3(0.18, 0.14, 0.16), steel_dk, Vector3(0.0, -0.34, 0.16), Vector3.ZERO, 0.65)
	_box(head, Vector3(0.035, 0.035, 0.30), Color(0.06, 0.06, 0.06), Vector3(0.05, -0.42, 0.24), Vector3(0.35, 0.0, 0.0), 0.9)
	_box(head, Vector3(0.035, 0.035, 0.26), Color(0.06, 0.06, 0.06), Vector3(-0.05, -0.44, -0.10), Vector3(-0.5, 0.0, 0.0), 0.9)

	# ———— 大镜片（不受光白热亮面）+ 两道同心玻璃环 ————
	var lens := MeshInstance3D.new()
	var lm := CylinderMesh.new()
	lm.top_radius = 0.40
	lm.bottom_radius = 0.395
	lm.height = 0.03
	lm.radial_segments = 28
	lm.rings = 1
	lens.mesh = lm
	var lens_m := StandardMaterial3D.new()
	lens_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	lens_m.albedo_color = Color(1.0, 0.955, 0.86)
	lens_m.disable_receive_shadows = true
	lens.material_override = lens_m
	lens.position = Vector3(0.0, 0.0, LENS_Z)
	lens.rotation = Vector3(PI * 0.5, 0.0, 0.0)
	lens.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	head.add_child(lens)
	var ring_m := StandardMaterial3D.new()
	ring_m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ring_m.albedo_color = Color(0.72, 0.76, 0.74)
	ring_m.disable_receive_shadows = true
	for rr in [0.255, 0.12]:
		var rg := MeshInstance3D.new()
		var rc := CylinderMesh.new()
		rc.top_radius = float(rr) + 0.012
		rc.bottom_radius = float(rr) + 0.012
		rc.height = 0.03
		rc.radial_segments = 24
		rc.rings = 1
		rg.mesh = rc
		rg.material_override = ring_m
		rg.position = Vector3(0.0, 0.0, LENS_Z - 0.012)
		rg.rotation = Vector3(PI * 0.5, 0.0, 0.0)
		rg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		head.add_child(rg)

	# ———— 镜片光晕（朝向镜头） ————
	lens_mat = ShaderMaterial.new()
	lens_mat.shader = GLOW_SHADER
	lens_mat.set_shader_parameter("glow_color", beam_color)
	lens_mat.set_shader_parameter("intensity", lens_intensity)
	lens_mat.set_shader_parameter("core_power", 5.0)
	lens_mat.set_shader_parameter("halo_mix", 0.30)
	lens_mat.set_shader_parameter("halo_power", 3.6)
	lens_mat.set_shader_parameter("aspect", 1.0)
	lens_mat.set_shader_parameter("ground_mode", 0.0)
	lens_glow = MeshInstance3D.new()
	var gq := QuadMesh.new()
	gq.size = Vector2(1.55, 1.55)
	lens_glow.mesh = gq
	lens_glow.material_override = lens_mat
	lens_glow.position = Vector3(0.0, 0.0, LENS_Z - 0.04)
	lens_glow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	head.add_child(lens_glow)

	# ———— 体积光锥 ————
	var cone_len := _beam_len + CONE_Z
	var r0 := 0.30
	var r_end := r0 + cone_len * tan(deg_to_rad(beam_angle_deg)) * 0.92
	cone = MeshInstance3D.new()
	cone.mesh = _make_cone_mesh(cone_len, r0, r_end, 26, 12)
	beam_mat = ShaderMaterial.new()
	beam_mat.shader = BEAM_SHADER
	beam_mat.set_shader_parameter("beam_color", beam_color)
	beam_mat.set_shader_parameter("intensity", beam_intensity)
	beam_mat.set_shader_parameter("wisp_scale", 1.0)
	cone.material_override = beam_mat
	cone.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	cone.position = Vector3(0.0, 0.0, CONE_Z)
	head.add_child(cone)

	# ———— 实光 ————
	beam = SpotLight3D.new()
	beam.name = "Spot"
	beam.position = Vector3(0.0, 0.0, CONE_Z)
	beam.spot_range = beam_range
	beam.spot_angle = beam_angle_deg
	beam.spot_angle_attenuation = 0.80
	beam.spot_attenuation = 1.0
	beam.light_energy = beam_energy
	beam.light_color = beam_color
	beam.light_specular = 0.55
	beam.shadow_enabled = cast_shadow
	beam.shadow_bias = 0.06
	beam.shadow_normal_bias = 1.5
	beam.shadow_blur = 1.4
	head.add_child(beam)

	# ———— 地面光斑（独立于塔，平铺在光束落点上） ————
	pool_mat = ShaderMaterial.new()
	pool_mat.shader = GLOW_SHADER
	pool_mat.set_shader_parameter("glow_color", beam_color.lerp(Color(1.0, 0.95, 0.86), 0.18))
	pool_mat.set_shader_parameter("intensity", pool_intensity)
	pool_mat.set_shader_parameter("ground_mode", 1.0)
	pool = MeshInstance3D.new()
	var pq := QuadMesh.new()
	var pr := _beam_len * tower_scale * tan(deg_to_rad(beam_angle_deg)) * 2.15
	pq.size = Vector2(pr * 2.0, pr * 2.0)
	pool.mesh = pq
	pool.material_override = pool_mat
	pool.top_level = true
	pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(pool)

	# 光束里被照亮的浮尘（跟着落点走）
	motes = CPUParticles3D.new()
	motes.name = "BeamMotes"
	motes.top_level = true
	motes.amount = 26
	motes.lifetime = 2.4
	motes.preprocess = 2.4
	motes.randomness = 0.7
	motes.local_coords = false
	motes.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	motes.emission_sphere_radius = 1.35
	motes.direction = Vector3(0.0, 1.0, 0.0)
	motes.spread = 180.0
	motes.gravity = Vector3(0.02, 0.09, 0.03)
	motes.initial_velocity_min = 0.03
	motes.initial_velocity_max = 0.16
	motes.scale_amount_min = 0.5
	motes.scale_amount_max = 1.3
	var mq := QuadMesh.new()
	mq.size = Vector2(0.055, 0.055)
	motes.mesh = mq
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.22, 0.72, 1.0])
	grad.colors = PackedColorArray([
		Color(0.85, 0.92, 1.0, 0.0),
		Color(0.88, 0.94, 1.0, 0.75),
		Color(0.88, 0.94, 1.0, 0.55),
		Color(0.85, 0.92, 1.0, 0.0),
	])
	motes.color_ramp = grad
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mm.vertex_color_use_as_albedo = true
	mm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mm.billboard_keep_scale = true
	mm.disable_receive_shadows = true
	motes.material_override = mm
	motes.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(motes)


func _make_cone_mesh(length: float, r_start: float, r_end: float, segs: int, rings: int) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(rings + 1):
		var t := float(i) / float(rings)
		var r := lerpf(r_start, r_end, pow(t, 1.15))
		var z := -t * length
		for j in range(segs + 1):
			var a := TAU * float(j) / float(segs)
			var dir := Vector3(cos(a), sin(a), 0.0)
			st.set_normal((dir * length + Vector3(0.0, 0.0, r_end - r_start)).normalized())
			st.set_uv(Vector2(float(j) / float(segs), t))
			st.add_vertex(dir * r + Vector3(0.0, 0.0, z))
	for i in range(rings):
		for j in range(segs):
			var a0 := i * (segs + 1) + j
			var a1 := a0 + 1
			var b0 := a0 + (segs + 1)
			var b1 := b0 + 1
			st.add_index(a0); st.add_index(b0); st.add_index(a1)
			st.add_index(a1); st.add_index(b0); st.add_index(b1)
	return st.commit()


# v0.63 光束扫到丧尸：锥内（按人物半径放宽角度）就点亮眩目 —— 受惊后缩 + 捂眼定身 + 冷白提亮
func _dazzle_pass() -> void:
	if head == null or not is_inside_tree():
		return
	var gt: Transform3D = head.global_transform
	var origin: Vector3 = gt.origin
	var axis: Vector3 = (-gt.basis.z).normalized()
	var half_ang: float = deg_to_rad(beam_angle_deg) + 0.02
	var zs: Array = get_tree().get_nodes_in_group("zombies")
	for z in zs:
		if z == null or not is_instance_valid(z) or not z.has_method("dazzle"):
			continue
		if bool(z.get("dead")):
			continue
		var c: Vector3 = z.global_position + Vector3(0.0, 1.15, 0.0)
		var v: Vector3 = c - origin
		var d: float = v.length()
		if d > beam_range or d < 0.6:
			continue
		var ang: float = acos(clampf(v.normalized().dot(axis), -1.0, 1.0))
		if ang < half_ang + atan(0.55 / d):
			z.dazzle(axis, 1.0)
	# 玩家同样处理：被光扫到就打亮（不改动作/战斗）
	var pl: Node = get_tree().get_first_node_in_group("player")
	if pl != null and is_instance_valid(pl) and pl.has_method("searchlight_lit"):
		var pc: Vector3 = (pl as Node3D).global_position + Vector3(0.0, 1.10, 0.0)
		var pv: Vector3 = pc - origin
		var pd: float = pv.length()
		if pd <= beam_range and pd >= 0.6:
			var pa: float = acos(clampf(pv.normalized().dot(axis), -1.0, 1.0))
			if pa < half_ang + atan(0.55 / pd):
				pl.searchlight_lit(1.0)


func _process(delta: float) -> void:
	if not _built or pivot == null:
		return
	_t += delta
	_update_aim(delta)


func _update_aim(_delta: float) -> void:
	_dazzle_pass()
	var ph := _t * TAU / sweep_period + sweep_phase
	var s := sin(ph)
	s = signf(s) * pow(absf(s), 0.72)   # 两端略停、中段快扫：像老机械回转
	var yaw := sweep_center_deg + sweep_half_deg * s + 0.35 * sin(_t * 2.3)
	var pitch := pitch_deg + 0.55 * sin(_t * 1.31 + 0.6)
	pivot.rotation = Vector3(0.0, deg_to_rad(yaw), 0.0)
	head.rotation = Vector3(deg_to_rad(-pitch), 0.0, 0.0)
	# 亮度：老灯电流微颤 + 每隔 7 秒多一次瞬间压暗
	var fl := 1.0
	if flicker_on:
		fl = 1.0 + 0.035 * sin(_t * 19.0) + 0.028 * sin(_t * 7.1 + 1.3) + 0.02 * sin(_t * 41.0)
		var c := fposmod(_t + sweep_phase, 7.4)
		fl *= 1.0 - 0.42 * exp(-pow(c - 4.6, 2.0) * 30.0)
	if beam != null:
		beam.light_energy = beam_energy * fl
	if beam_mat != null:
		beam_mat.set_shader_parameter("flicker", fl)
	if lens_mat != null:
		lens_mat.set_shader_parameter("flicker", fl)
	if pool_mat != null:
		pool_mat.set_shader_parameter("flicker", fl)
	var gp: Vector3 = head.global_transform * Vector3(0.0, 0.0, -_beam_len)
	if pool != null:
		pool.global_position = Vector3(gp.x, 0.045, gp.z)
		pool.rotation = Vector3(-PI * 0.5, 0.0, deg_to_rad(yaw))
	if motes != null:
		motes.global_position = Vector3(gp.x, 0.30, gp.z)
