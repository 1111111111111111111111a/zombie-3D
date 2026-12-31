extends Node3D
## v0.61 废弃车（程序化低模，俯视角可用）：按样式建 5 种车 —— 锈蚀四门轿车 / 褪色两厢小车 / 皮卡 / 厢式货车 / 烧毁车壳。
## 车漆走 shaders/car_wreck.gdshader（褪色+锈斑+落灰+流痕/烧黑），车身是沿 Z 放样的圆角梯形截面（不是方盒拼的）；
## setup_car(seed_val, style=-1) 生成；自带 StaticBody 碰撞；地面散落碎玻璃/油渍/散胎。

var car_style := 0
var car_kind := "sedan"
var _rs := RandomNumberGenerator.new()
var _shell: Node3D
var _hw := 0.90
var _length := 4.46
var _broken_spots: Array = []     # 碎玻璃散落点（局部坐标）
var _stain_radius := 1.5

var _m_paint: ShaderMaterial
var _m_rubber: StandardMaterial3D
var _m_rim: StandardMaterial3D
var _m_glass: StandardMaterial3D
var _m_arch: StandardMaterial3D
var _m_interior: StandardMaterial3D
var _m_seat: StandardMaterial3D
var _m_trim: StandardMaterial3D
var _m_void: StandardMaterial3D
var _m_rust: StandardMaterial3D
var _m_lens: StandardMaterial3D
var _m_tail: StandardMaterial3D
var _m_steel: StandardMaterial3D
var _m_block: StandardMaterial3D
var _m_wood: StandardMaterial3D
var _m_glass_dk: StandardMaterial3D


func setup_car(seed_val: int = 0, style: int = -1) -> void:
	_rs.seed = int(seed_val) * 7919 + 31
	car_style = (abs(style) if style >= 0 else posmod(seed_val, 5)) % 5
	car_kind = ["sedan", "hatch", "pickup", "van", "burnt"][car_style]
	_shell = Node3D.new()
	_shell.name = "Shell"
	add_child(_shell)
	_make_common_mats()
	match car_style:
		1: _build_hatch()
		2: _build_pickup()
		3: _build_van()
		4: _build_burnt()
		_: _build_sedan()
	_add_collision(Vector3(_hw * 2.0 + 0.06, 1.45, _length), Vector3(0.0, 0.72, 0.0))
	_add_ground_debris()


# ———————————————————————— 材质 ————————————————————————

func _paint_mat(col: Color, rust: float, fade: float, soot: float = 0.0, dirt: float = 0.8, rough: float = 0.64, metal: float = 0.20) -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = load("res://shaders/car_wreck.gdshader")
	sm.set_shader_parameter("paint", col)
	sm.set_shader_parameter("rust_amt", rust)
	sm.set_shader_parameter("fade_amt", fade)
	sm.set_shader_parameter("soot_amt", soot)
	sm.set_shader_parameter("dirt_amt", dirt)
	sm.set_shader_parameter("roughness_v", rough)
	sm.set_shader_parameter("metallic_v", metal)
	sm.set_shader_parameter("bump_strength", 0.020)
	return sm


func _std(col: Color, rough: float = 0.9, metal: float = 0.0, cull_off: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metal
	if cull_off:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


func _make_common_mats() -> void:
	_m_rubber = _std(Color(0.048, 0.046, 0.043), 0.95)
	_m_rim = _std(Color(0.34, 0.33, 0.31), 0.55, 0.55)
	_m_glass = _std(Color(0.065, 0.085, 0.095), 0.16, 0.35, true)
	_m_glass_dk = _std(Color(0.11, 0.13, 0.13), 0.34, 0.25, true)
	_m_arch = _std(Color(0.028, 0.028, 0.028), 1.0)
	_m_interior = _std(Color(0.085, 0.08, 0.075), 0.96)
	_m_seat = _std(Color(0.17, 0.145, 0.12), 0.95)
	_m_trim = _std(Color(0.105, 0.105, 0.105), 0.82)
	_m_void = _std(Color(0.022, 0.021, 0.02), 1.0)
	_m_rust = _std(Color(0.27, 0.145, 0.075), 0.95)
	_m_lens = _std(Color(0.68, 0.65, 0.52), 0.30, 0.10)
	_m_tail = _std(Color(0.38, 0.065, 0.05), 0.35, 0.10)
	_m_steel = _std(Color(0.40, 0.39, 0.36), 0.48, 0.65)
	_m_block = _std(Color(0.40, 0.39, 0.36), 0.97)
	_m_wood = _std(Color(0.34, 0.26, 0.17), 0.95)


# ———————————————————————— 网格小工具 ————————————————————————

func _mi(mesh: Mesh, mat: Material, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	mi.scale = scl
	_shell.add_child(mi)
	return mi


func _box(size: Vector3, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var bm := BoxMesh.new()
	bm.size = size
	return _mi(bm, mat, pos, rot)


func _cbox(size: Vector3, bevel: float, pos: Vector3, mat: Material, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	return _mi(ModelKit.chamfer_box(size, bevel), mat, pos, rot)


func _cyl(r: float, h: float, pos: Vector3, rot: Vector3, mat: Material, segs: int = 16, scl: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = h
	cm.radial_segments = segs
	cm.rings = 1
	return _mi(cm, mat, pos, rot, scl)


## 两点之间拉一根方杆（立柱/梁）：长轴沿 a→b
func _beam(a: Vector3, b: Vector3, w: float, t: float, mat: Material) -> MeshInstance3D:
	var d := b - a
	var l := d.length()
	var mi := _mi(BoxMesh.new(), mat)
	(mi.mesh as BoxMesh).size = Vector3(w, t, l)
	mi.transform = Transform3D(Basis.looking_at(d / l, Vector3.UP), (a + b) * 0.5)
	return mi


## 四角面片（玻璃/洞）：p0 p1 为下沿左右，p2 p3 为上沿（p0→p3 左边，p1→p2 右边）
func _quad(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, mat: Material) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := (p1 - p0).cross(p3 - p0).normalized()
	var ctr := (p0 + p1 + p2 + p3) * 0.25
	var out_ref := Vector3(signf(ctr.x) if absf(ctr.x) > 0.05 else 0.0, 0.35, signf(ctr.z - 0.2) * 0.3 if absf(ctr.z) > 1.1 else 0.0)
	if n.dot(out_ref) < 0.0:
		n = -n
	for v in [p0, p1, p2, p0, p2, p3]:
		st.set_normal(n)
		st.add_vertex(v)
	return _mi(st.commit(), mat)


## 沿 Z 放样的车身壳：sections 每项 [z, y0, y1, 底半宽 wb, 顶半宽 wt]，截面为超椭圆圆角梯形（n_exp 越大越方）
func _loft(sections: Array, mat: Material, segs: int = 20, n_exp: float = 4.2) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := sections.size()
	for s in sections:
		for i in segs:
			var th := TAU * float(i) / float(segs)
			var ct := cos(th)
			var sn := sin(th)
			var u: float = signf(ct) * pow(absf(ct), 2.0 / n_exp)
			var v: float = signf(sn) * pow(absf(sn), 2.0 / n_exp)
			var f: float = (v + 1.0) * 0.5
			var hw: float = lerpf(float(s[3]), float(s[4]), f)
			var yy: float = lerpf(float(s[1]), float(s[2]), f)
			st.add_vertex(Vector3(u * hw, yy, float(s[0])))
	for r in n - 1:
		for i in segs:
			var i2 := (i + 1) % segs
			var a0 := r * segs + i
			var a1 := r * segs + i2
			var b0 := (r + 1) * segs + i
			var b1 := (r + 1) * segs + i2
			st.add_index(a0); st.add_index(b0); st.add_index(b1)
			st.add_index(a0); st.add_index(b1); st.add_index(a1)
	st.generate_normals()
	return _mi(st.commit(), mat)


## 一只车轮 + 黑色轮眉拱：x=±半宽侧，z=轴位；flat 亏气(压扁沉下去)，missing 只剩锈刹车鼓
func _wheel(x: float, z: float, r: float, w: float, flat: bool, missing: bool) -> void:
	var sx := signf(x)
	# 轮眉拱（黑，略凸出车身侧面一点，俯视角形成一圈黑边）
	_cyl(r + 0.10, w + 0.13, Vector3(sx * (_hw - 0.18), r * 0.94, z), Vector3(0.0, 0.0, PI * 0.5), _m_arch, 18)
	if missing:
		_cyl(r * 0.56, 0.09, Vector3(sx * (_hw - 0.16), r * 0.36, z), Vector3(0.0, 0.0, PI * 0.5), _m_rust, 12)
		_cyl(r * 0.22, 0.12, Vector3(sx * (_hw - 0.14), r * 0.36, z), Vector3(0.0, 0.0, PI * 0.5), _m_steel, 10)
		# 垫在轴下的水泥砖
		_block_stack(Vector3(sx * (_hw - 0.26), 0.0, z), r * 0.30)
		return
	var k: float = 0.70 if flat else 1.0
	var ty: float = r * k
	var tx: float = sx * (_hw - 0.12)
	_cyl(r, w, Vector3(tx, ty, z), Vector3(0.0, 0.0, PI * 0.5), _m_rubber, 18, Vector3(k, 1.0, 1.0))
	_cyl(r * 0.53, w + 0.025, Vector3(tx + sx * 0.008, ty, z), Vector3(0.0, 0.0, PI * 0.5), _m_rim, 12, Vector3(k, 1.0, 1.0))
	_cyl(r * 0.20, w + 0.045, Vector3(tx + sx * 0.012, ty, z), Vector3(0.0, 0.0, PI * 0.5), _m_steel, 10, Vector3(k, 1.0, 1.0))


func _block_stack(pos: Vector3, top_y: float) -> void:
	var n: int = 2
	for i in n:
		_box(Vector3(0.20, 0.20, 0.40), pos + Vector3(0.0, 0.10 + 0.21 * float(i), 0.0), _m_block, Vector3(0.0, 0.15 * float(i) - 0.1, 0.0))


## 敞开的车门：在 z_hinge 处铰接（车头方向为关，侧向甩开 ang 弧度），side=-1 左 / +1 右
func _open_door(side: float, z_hinge: float, length: float, y_belt: float, ang: float, paint: Material, with_glass: bool = true) -> void:
	# 车身侧面的黑洞（门洞）
	_box(Vector3(0.035, 0.54, length * 0.9), Vector3(side * (_hw + 0.006), y_belt - 0.31, z_hinge + length * 0.5), _m_void)
	var piv := Node3D.new()
	piv.position = Vector3(side * _hw, y_belt, z_hinge)
	piv.rotation.y = side * ang
	_shell.add_child(piv)
	var parts: Array = []
	var d1 := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.055, 0.60, length)
	d1.mesh = bm
	d1.material_override = _m_seat
	d1.position = Vector3(side * 0.02, -0.30, length * 0.5)
	piv.add_child(d1)
	# 门外板（薄壳）
	var d2 := MeshInstance3D.new()
	var bm2 := BoxMesh.new()
	bm2.size = Vector3(0.022, 0.58, length - 0.04)
	d2.mesh = bm2
	d2.material_override = paint
	d2.position = Vector3(side * 0.045, -0.30, length * 0.5)
	piv.add_child(d2)
	# 窗框上沿 + 后竖框
	for sp in [[Vector3(0.05, 0.05, length), Vector3(side * 0.02, 0.375, length * 0.5)], [Vector3(0.05, 0.40, 0.05), Vector3(side * 0.02, 0.185, length - 0.03)], [Vector3(0.05, 0.36, 0.05), Vector3(side * 0.02, 0.17, 0.04)]]:
		var fr := MeshInstance3D.new()
		var fb := BoxMesh.new()
		fb.size = sp[0]
		fr.mesh = fb
		fr.material_override = paint
		fr.position = sp[1]
		piv.add_child(fr)
	if with_glass:
		var gl := MeshInstance3D.new()
		var gb := BoxMesh.new()
		gb.size = Vector3(0.018, 0.33, length - 0.14)
		gl.mesh = gb
		gl.material_override = _m_glass
		gl.position = Vector3(side * 0.02, 0.175, length * 0.5)
		piv.add_child(gl)


## 发火/烧毁后车顶塌陷：把车顶 loft 拆两段并倾斜
func _seat_row(xs: Array, z: float, mat_seat: Material) -> void:
	for sx in xs:
		_box(Vector3(0.46, 0.44, 0.14), Vector3(sx, 0.92, z), mat_seat, Vector3(-0.16, 0.0, 0.0))
		_box(Vector3(0.46, 0.12, 0.48), Vector3(sx, 0.70, z - 0.20), mat_seat)
		_box(Vector3(0.22, 0.16, 0.10), Vector3(sx, 1.18, z + 0.02), mat_seat)


func _dash(z: float, y: float, mat: Material) -> void:
	_box(Vector3(_hw * 1.72, 0.16, 0.30), Vector3(0.0, y, z), mat)


func _steering(x: float, y: float, z: float, mat: Material) -> void:
	var tm := TorusMesh.new()
	tm.inner_radius = 0.11
	tm.outer_radius = 0.15
	tm.rings = 12
	tm.ring_segments = 6
	_mi(tm, mat, Vector3(x, y, z), Vector3(-1.05, 0.0, 0.0))


# ———————————————————————— 样式 0：锈蚀四门轿车 ————————————————————————

func _build_sedan() -> void:
	_hw = 0.90
	_length = 4.46
	var c: Color = [Color(0.36, 0.125, 0.10), Color(0.30, 0.17, 0.11), Color(0.19, 0.25, 0.30)][_rs.randi() % 3]
	_m_paint = _paint_mat(c, 0.50, 0.55, 0.0, 0.72, 0.66, 0.18)
	var secs := [
		[-2.23, 0.50, 0.66, 0.58, 0.52],
		[-2.16, 0.40, 0.78, 0.80, 0.74],
		[-1.98, 0.32, 0.87, 0.89, 0.83],
		[-1.50, 0.30, 0.92, 0.90, 0.85],
		[-0.92, 0.28, 0.96, 0.90, 0.86],
		[-0.10, 0.28, 0.97, 0.90, 0.86],
		[0.95, 0.28, 0.97, 0.90, 0.86],
		[1.55, 0.30, 0.95, 0.90, 0.86],
		[2.02, 0.34, 0.90, 0.88, 0.83],
		[2.18, 0.42, 0.78, 0.80, 0.74],
		[2.23, 0.52, 0.64, 0.58, 0.52],
	]
	_loft(secs, _m_paint)
	# 车顶
	_loft([
		[-0.34, 1.33, 1.395, 0.64, 0.62],
		[-0.26, 1.32, 1.435, 0.74, 0.70],
		[0.10, 1.32, 1.445, 0.755, 0.715],
		[0.55, 1.32, 1.445, 0.755, 0.715],
		[0.88, 1.32, 1.435, 0.74, 0.70],
		[0.96, 1.33, 1.39, 0.64, 0.62],
	], _m_paint)
	# 立柱
	for s in [-1.0, 1.0]:
		_beam(Vector3(s * 0.84, 0.96, -0.88), Vector3(s * 0.69, 1.36, -0.29), 0.085, 0.09, _m_paint)
		_beam(Vector3(s * 0.85, 0.95, 0.04), Vector3(s * 0.71, 1.37, 0.04), 0.09, 0.09, _m_paint)
		_beam(Vector3(s * 0.85, 0.96, 0.95), Vector3(s * 0.70, 1.36, 0.90), 0.105, 0.12, _m_paint)
		_box(Vector3(0.06, 0.05, 1.20), Vector3(s * 0.715, 1.325, 0.32), _m_paint)
	# 玻璃：前挡（裂/碎）、后挡、侧窗（按随机破一两块）
	var glass_front: Material = _m_glass_dk if _rs.randf() < 0.5 else null
	if glass_front != null:
		_quad(Vector3(-0.78, 0.975, -0.92), Vector3(0.78, 0.975, -0.92), Vector3(0.66, 1.335, -0.30), Vector3(-0.66, 1.335, -0.30), glass_front)
	else:
		_broken_spots.append(Vector3(0.0, 0.0, -1.05))
	var glass_rear: bool = _rs.randf() < 0.45
	if glass_rear:
		_quad(Vector3(-0.76, 0.965, 1.50), Vector3(0.76, 0.965, 1.50), Vector3(0.65, 1.335, 0.93), Vector3(-0.65, 1.335, 0.93), _m_glass_dk)
	else:
		_broken_spots.append(Vector3(0.0, 0.0, 1.42))
	for s in [-1.0, 1.0]:
		for wz in [[-0.86, -0.03], [0.08, 0.86]]:
			if _rs.randf() < 0.62:
				var gmat: Material = _m_glass if _rs.randf() < 0.4 else _m_glass_dk
				_quad(Vector3(s * 0.845, 0.975, wz[0]), Vector3(s * 0.845, 0.975, wz[1]),
					Vector3(s * 0.705, 1.33, wz[1] - 0.04), Vector3(s * 0.705, 1.33, wz[0] + 0.04), gmat)
			else:
				_broken_spots.append(Vector3(s * 1.0, 0.0, (wz[0] + wz[1]) * 0.5))
	# 内饰
	_dash(-0.72, 0.94, _m_interior)
	_seat_row([-0.36, 0.36], -0.12, _m_seat)
	_box(Vector3(1.28, 0.44, 0.14), Vector3(0.0, 0.93, 0.62), _m_seat, Vector3(-0.16, 0.0, 0.0))
	_box(Vector3(1.28, 0.12, 0.48), Vector3(0.0, 0.70, 0.42), _m_seat)
	_steering(-0.36, 1.02, -0.56, _m_interior)
	# 保险杠/灯/格栅/牌照
	_cbox(Vector3(1.84, 0.20, 0.16), 0.035, Vector3(0.0, 0.46, -2.25), _m_trim)
	_cbox(Vector3(1.84, 0.20, 0.16), 0.035, Vector3(0.0, 0.46, 2.25), _m_trim)
	_box(Vector3(0.56, 0.13, 0.06), Vector3(0.0, 0.73, -2.215), _m_trim)
	var hl_off: float = -1.0 if _rs.randf() < 0.5 else 1.0
	for s in [-1.0, 1.0]:
		if s == hl_off:
			_box(Vector3(0.33, 0.12, 0.05), Vector3(s * 0.58, 0.80, -2.19), _m_void)
		else:
			_box(Vector3(0.34, 0.13, 0.06), Vector3(s * 0.58, 0.80, -2.19), _m_lens)
		_box(Vector3(0.32, 0.12, 0.05), Vector3(s * 0.60, 0.82, 2.19), _m_tail)
	_box(Vector3(0.34, 0.11, 0.02), Vector3(0.0, 0.60, 2.245), _m_wood)
	# 后视镜（可能掉一只）
	for s in [-1.0, 1.0]:
		if not (s == -hl_off and _rs.randf() < 0.6):
			_box(Vector3(0.15, 0.09, 0.06), Vector3(s * 0.97, 1.00, -0.74), _m_trim)
	# 机盖翘起（加一块盖板 + 暗缝）
	if _rs.randf() < 0.7:
		_box(Vector3(1.46, 0.012, 1.02), Vector3(0.0, 0.935, -1.48), _m_void)
		var hp := Node3D.new()
		hp.position = Vector3(0.0, 0.955, -0.94)
		hp.rotation.x = 0.16 + 0.06 * _rs.randf()
		_shell.add_child(hp)
		var hmi := MeshInstance3D.new()
		var hbm := BoxMesh.new()
		hbm.size = Vector3(1.46, 0.05, 1.06)
		hmi.mesh = hbm
		hmi.material_override = _m_paint
		hmi.position = Vector3(0.0, 0.0, -0.50)
		hp.add_child(hmi)
	else:
		_box(Vector3(1.42, 0.014, 0.03), Vector3(0.0, 0.945, -0.94), _m_void)
	# 车门：一扇甩开
	var side: float = -1.0 if _rs.randf() < 0.5 else 1.0
	_open_door(side, -0.86, 0.90, 0.97, 0.95 + 0.25 * _rs.randf(), _m_paint, _rs.randf() < 0.5)
	# 车轮：一只亏气（随机轮位）
	var flat_i: int = _rs.randi() % 4
	var wi := 0
	for z in [-1.42, 1.42]:
		for s in [-1.0, 1.0]:
			_wheel(s * _hw, z, 0.32, 0.24, wi == flat_i, false)
			wi += 1
	_stain_radius = 1.7


# ———————————————————————— 样式 1：褪色两厢小车 ————————————————————————

func _build_hatch() -> void:
	_hw = 0.85
	_length = 3.86
	var c: Color = [Color(0.20, 0.34, 0.36), Color(0.42, 0.33, 0.16), Color(0.25, 0.30, 0.22)][_rs.randi() % 3]
	_m_paint = _paint_mat(c, 0.42, 0.62, 0.0, 0.7, 0.62, 0.2)
	_loft([
		[-1.93, 0.48, 0.64, 0.55, 0.50],
		[-1.86, 0.38, 0.78, 0.76, 0.70],
		[-1.70, 0.32, 0.86, 0.84, 0.79],
		[-1.25, 0.30, 0.92, 0.85, 0.81],
		[-0.88, 0.28, 0.95, 0.85, 0.82],
		[0.90, 0.28, 0.96, 0.85, 0.82],
		[1.45, 0.30, 0.95, 0.85, 0.82],
		[1.80, 0.34, 0.92, 0.83, 0.79],
		[1.90, 0.42, 0.82, 0.75, 0.70],
		[1.93, 0.50, 0.68, 0.54, 0.50],
	], _m_paint)
	_loft([
		[-0.32, 1.33, 1.39, 0.62, 0.60],
		[-0.24, 1.32, 1.435, 0.70, 0.665],
		[0.30, 1.32, 1.45, 0.71, 0.675],
		[0.95, 1.32, 1.445, 0.70, 0.665],
		[1.20, 1.32, 1.43, 0.68, 0.64],
		[1.26, 1.33, 1.38, 0.60, 0.58],
	], _m_paint)
	for s in [-1.0, 1.0]:
		_beam(Vector3(s * 0.80, 0.95, -0.84), Vector3(s * 0.655, 1.36, -0.27), 0.08, 0.085, _m_paint)
		_beam(Vector3(s * 0.80, 0.94, 0.02), Vector3(s * 0.665, 1.37, 0.02), 0.085, 0.085, _m_paint)
		_beam(Vector3(s * 0.80, 0.96, 1.22), Vector3(s * 0.655, 1.36, 1.18), 0.10, 0.11, _m_paint)
		_box(Vector3(0.055, 0.05, 1.30), Vector3(s * 0.67, 1.325, 0.46), _m_paint)
	# 车顶行李架
	for s in [-1.0, 1.0]:
		_box(Vector3(0.04, 0.04, 1.22), Vector3(s * 0.52, 1.515, 0.46), _m_steel)
		for rz in [-0.05, 0.45, 0.95]:
			_box(Vector3(0.05, 0.09, 0.05), Vector3(s * 0.52, 1.465, rz), _m_steel)
	for rz2 in [0.0, 0.92]:
		_box(Vector3(1.08, 0.035, 0.045), Vector3(0.0, 1.525, rz2), _m_steel)
	# 前挡玻璃（裂/脏）
	_quad(Vector3(-0.75, 0.965, -0.86), Vector3(0.75, 0.965, -0.86), Vector3(0.64, 1.33, -0.28), Vector3(-0.64, 1.33, -0.28), _m_glass_dk)
	# 侧窗
	var side_open: float = -1.0 if _rs.randf() < 0.5 else 1.0
	for s in [-1.0, 1.0]:
		for wz in [[-0.80, 0.02], [0.10, 0.90]]:
			if _rs.randf() < 0.55:
				_quad(Vector3(s * 0.80, 0.965, wz[0]), Vector3(s * 0.80, 0.965, wz[1]),
					Vector3(s * 0.665, 1.33, wz[1] - 0.05), Vector3(s * 0.665, 1.33, wz[0] + 0.04), _m_glass)
			else:
				_broken_spots.append(Vector3(s * 0.95, 0.0, (wz[0] + wz[1]) * 0.5))
	# 掀起的后尾门（整体往上抬，露出黑洞 + 后窗玻璃）
	_box(Vector3(1.34, 1.00, 0.03), Vector3(0.0, 1.24, 1.885), _m_void)
	_quad(Vector3(-0.56, 1.30, 1.93), Vector3(0.56, 1.30, 1.93), Vector3(0.52, 1.86, 1.93), Vector3(-0.52, 1.86, 1.93), _m_void)
	var hp := Node3D.new()
	hp.position = Vector3(0.0, 1.40, 1.24)
	hp.rotation.x = -0.72
	_shell.add_child(hp)
	var hpanel := MeshInstance3D.new()
	var hbm := BoxMesh.new()
	hbm.size = Vector3(1.28, 0.055, 0.74)
	hpanel.mesh = hbm
	hpanel.material_override = _m_paint
	hpanel.position = Vector3(0.0, 0.0, 0.38)
	hp.add_child(hpanel)
	for s in [-1.0, 1.0]:
		var rail := MeshInstance3D.new()
		var rb := BoxMesh.new()
		rb.size = Vector3(0.06, 0.07, 0.74)
		rail.mesh = rb
		rail.material_override = _m_paint
		rail.position = Vector3(s * 0.61, 0.0, 0.38)
		hp.add_child(rail)
	var hglass := MeshInstance3D.new()
	var hgb := BoxMesh.new()
	hgb.size = Vector3(1.06, 0.025, 0.50)
	hglass.mesh = hgb
	hglass.material_override = _m_glass_dk if _rs.randf() < 0.5 else _m_glass
	hglass.position = Vector3(0.0, 0.035, 0.34)
	hp.add_child(hglass)
	# 内饰
	_dash(-0.68, 0.93, _m_interior)
	_seat_row([-0.34, 0.34], -0.10, _m_seat)
	_box(Vector3(1.18, 0.44, 0.14), Vector3(0.0, 0.93, 0.58), _m_seat, Vector3(-0.18, 0.0, 0.0))
	_box(Vector3(1.18, 0.12, 0.46), Vector3(0.0, 0.70, 0.40), _m_seat)
	_steering(-0.34, 1.01, -0.52, _m_interior)
	# 保险杠/灯
	_cbox(Vector3(1.74, 0.19, 0.15), 0.035, Vector3(0.0, 0.45, -1.95), _m_trim)
	_cbox(Vector3(1.74, 0.19, 0.15), 0.035, Vector3(0.0, 0.45, 1.95), _m_trim)
	for s in [-1.0, 1.0]:
		_box(Vector3(0.30, 0.13, 0.06), Vector3(s * 0.55, 0.79, -1.89), _m_lens)
		_box(Vector3(0.24, 0.20, 0.05), Vector3(s * 0.62, 0.82, 1.89), _m_tail)
	# 一扇门甩开
	_open_door(side_open, -0.80, 0.84, 0.965, 0.85 + 0.35 * _rs.randf(), _m_paint, _rs.randf() < 0.5)
	# 车轮：一只没了（砖垫着），一只亏气
	var miss_i: int = _rs.randi() % 4
	var flat_i: int = (miss_i + 1 + _rs.randi() % 3) % 4
	var wi := 0
	for z in [-1.22, 1.22]:
		for s in [-1.0, 1.0]:
			_wheel(s * _hw, z, 0.30, 0.22, wi == flat_i, wi == miss_i)
			wi += 1
	_stain_radius = 1.6


# ———————————————————————— 样式 2：皮卡 ————————————————————————

func _build_pickup() -> void:
	_hw = 0.95
	_length = 5.15
	var c: Color = [Color(0.38, 0.19, 0.13), Color(0.28, 0.33, 0.21), Color(0.50, 0.45, 0.31)][_rs.randi() % 3]
	_m_paint = _paint_mat(c, 0.52, 0.5, 0.0, 0.75, 0.64, 0.2)
	_loft([
		[-2.57, 0.58, 0.76, 0.62, 0.56],
		[-2.48, 0.48, 0.90, 0.86, 0.80],
		[-2.28, 0.40, 1.02, 0.94, 0.88],
		[-1.90, 0.38, 1.10, 0.95, 0.90],
		[-1.28, 0.36, 1.15, 0.95, 0.90],
		[-0.60, 0.36, 1.16, 0.95, 0.90],
		[0.55, 0.36, 1.16, 0.95, 0.90],
		[0.72, 0.38, 1.12, 0.94, 0.89],
		[0.80, 0.44, 1.04, 0.90, 0.86],
	], _m_paint)
	# 货斗：底板 + 两侧板 + 前挡板，尾门放下当坡
	_box(Vector3(1.76, 0.08, 1.74), Vector3(0.0, 0.80, 1.68), _m_paint)
	for s in [-1.0, 1.0]:
		_box(Vector3(0.09, 0.50, 1.74), Vector3(s * 0.855, 1.05, 1.68), _m_paint)
		_box(Vector3(0.11, 0.06, 1.76), Vector3(s * 0.855, 1.32, 1.68), _m_paint)
		# 货斗侧面的轮眉
		_cyl(0.50, 0.24, Vector3(s * (_hw - 0.14), 0.40, 1.56), Vector3(0.0, 0.0, PI * 0.5), _m_arch, 18)
	_box(Vector3(1.76, 0.50, 0.08), Vector3(0.0, 1.05, 0.85), _m_paint)
	var tg := Node3D.new()
	tg.position = Vector3(0.0, 0.92, 2.57)
	tg.rotation.x = 1.32
	_shell.add_child(tg)
	var tgm := MeshInstance3D.new()
	var tgb := BoxMesh.new()
	tgb.size = Vector3(1.66, 0.06, 0.48)
	tgm.mesh = tgb
	tgm.material_override = _m_paint
	tgm.position = Vector3(0.0, 0.0, 0.25)
	tg.add_child(tgm)
	# 车顶
	_loft([
		[-0.66, 1.68, 1.74, 0.74, 0.71],
		[-0.58, 1.67, 1.795, 0.80, 0.765],
		[0.05, 1.67, 1.81, 0.805, 0.77],
		[0.52, 1.67, 1.795, 0.80, 0.765],
		[0.62, 1.68, 1.735, 0.72, 0.69],
	], _m_paint)
	for s in [-1.0, 1.0]:
		_beam(Vector3(s * 0.89, 1.155, -1.24), Vector3(s * 0.745, 1.70, -0.62), 0.09, 0.10, _m_paint)
		_beam(Vector3(s * 0.90, 1.14, -0.02), Vector3(s * 0.765, 1.71, -0.02), 0.09, 0.09, _m_paint)
		_beam(Vector3(s * 0.90, 1.15, 0.58), Vector3(s * 0.745, 1.70, 0.56), 0.095, 0.11, _m_paint)
		_box(Vector3(0.06, 0.05, 1.16), Vector3(s * 0.77, 1.675, 0.0), _m_paint)
	# 玻璃
	_quad(Vector3(-0.82, 1.16, -1.26), Vector3(0.82, 1.16, -1.26), Vector3(0.73, 1.675, -0.62), Vector3(-0.73, 1.675, -0.62), _m_glass_dk if _rs.randf() < 0.6 else _m_glass)
	_quad(Vector3(-0.80, 1.16, 0.76), Vector3(0.80, 1.16, 0.76), Vector3(0.70, 1.675, 0.61), Vector3(-0.70, 1.675, 0.61), _m_glass_dk if _rs.randf() < 0.4 else _m_glass)
	for s in [-1.0, 1.0]:
		for wz in [[-1.18, -0.10], [0.02, 0.56]]:
			if _rs.randf() < 0.6:
				_quad(Vector3(s * 0.895, 1.16, wz[0]), Vector3(s * 0.895, 1.16, wz[1]),
					Vector3(s * 0.775, 1.67, wz[1] - 0.05), Vector3(s * 0.775, 1.67, wz[0] + 0.05), _m_glass)
			else:
				_broken_spots.append(Vector3(s * 1.02, 0.0, (wz[0] + wz[1]) * 0.5))
	# 内饰
	_dash(-1.02, 1.13, _m_interior)
	_seat_row([-0.38, 0.38], -0.28, _m_seat)
	_box(Vector3(1.32, 0.44, 0.14), Vector3(0.0, 1.10, 0.44), _m_seat, Vector3(-0.15, 0.0, 0.0))
	_steering(-0.38, 1.21, -0.82, _m_interior)
	# 斗里的货：苫布包 + 油桶 + 木箱 + 平放的备胎
	_mi(ModelKit.ellipsoid(0.56, 0.24, 0.46, Vector3.ZERO, 5, 10), _std(Color(0.19, 0.21, 0.15), 0.98), Vector3(-0.18, 1.04, 1.45), Vector3(0.0, 0.4, 0.0))
	_box(Vector3(0.20, 0.42, 0.34), Vector3(0.58, 1.06, 1.05), _std(Color(0.32, 0.30, 0.15), 0.8))
	_cbox(Vector3(0.44, 0.34, 0.44), 0.03, Vector3(0.52, 1.02, 1.95), _m_wood, Vector3(0.0, 0.22, 0.0))
	_cyl(0.30, 0.22, Vector3(-0.42, 0.96, 2.10), Vector3.ZERO, _m_rubber, 16)
	_cyl(0.15, 0.23, Vector3(-0.42, 0.96, 2.10), Vector3.ZERO, _m_rim, 12)
	# 机盖翘起
	if _rs.randf() < 0.65:
		_box(Vector3(1.50, 0.012, 1.00), Vector3(0.0, 1.085, -1.80), _m_void)
		var hp := Node3D.new()
		hp.position = Vector3(0.0, 1.13, -1.27)
		hp.rotation.x = 0.42 + 0.15 * _rs.randf()
		_shell.add_child(hp)
		var hmi := MeshInstance3D.new()
		var hbm := BoxMesh.new()
		hbm.size = Vector3(1.56, 0.055, 1.04)
		hmi.mesh = hbm
		hmi.material_override = _m_paint
		hmi.position = Vector3(0.0, 0.0, -0.50)
		hp.add_child(hmi)
	# 保险杠/灯/格栅
	_cbox(Vector3(1.92, 0.24, 0.18), 0.04, Vector3(0.0, 0.56, -2.57), _m_trim)
	_cbox(Vector3(1.90, 0.20, 0.16), 0.04, Vector3(0.0, 0.62, 2.60), _m_trim)
	_box(Vector3(0.72, 0.20, 0.06), Vector3(0.0, 0.88, -2.52), _m_trim)
	for s in [-1.0, 1.0]:
		_box(Vector3(0.34, 0.16, 0.07), Vector3(s * 0.62, 0.94, -2.50), _m_lens)
		_box(Vector3(0.30, 0.14, 0.06), Vector3(s * 0.64, 0.98, 2.55), _m_tail)
	# 一扇门甩开（驾驶侧）
	_open_door(-1.0 if _rs.randf() < 0.5 else 1.0, -1.20, 0.92, 1.16, 0.9 + 0.3 * _rs.randf(), _m_paint, _rs.randf() < 0.5)
	# 车轮：大胎，一只亏气
	var flat_i: int = _rs.randi() % 4
	var wi := 0
	for z in [-1.62, 1.56]:
		for s in [-1.0, 1.0]:
			_wheel(s * _hw, z, 0.39, 0.28, wi == flat_i, false)
			wi += 1
	_stain_radius = 2.0


# ———————————————————————— 样式 3：厢式货车 ————————————————————————

func _build_van() -> void:
	_hw = 0.97
	_length = 4.86
	var c: Color = [Color(0.58, 0.58, 0.54), Color(0.52, 0.56, 0.58), Color(0.46, 0.46, 0.40)][_rs.randi() % 3]
	_m_paint = _paint_mat(c, 0.40, 0.42, 0.0, 0.8, 0.66, 0.16)
	_loft([
		[-2.43, 0.52, 0.72, 0.64, 0.58],
		[-2.35, 0.42, 0.90, 0.88, 0.82],
		[-2.10, 0.38, 1.06, 0.95, 0.90],
		[-1.72, 0.38, 1.18, 0.97, 0.92],
		[-1.26, 0.38, 1.96, 0.97, 0.88],
		[-0.90, 0.38, 2.05, 0.97, 0.87],
		[0.60, 0.38, 2.07, 0.97, 0.87],
		[2.10, 0.40, 2.05, 0.97, 0.87],
		[2.34, 0.46, 1.99, 0.95, 0.85],
		[2.43, 0.54, 1.88, 0.84, 0.76],
	], _m_paint, 20, 5.0)
	# 车顶行李架纵梁 + 横杆 + 顶通风盖
	for s in [-1.0, 1.0]:
		_box(Vector3(0.05, 0.05, 2.3), Vector3(s * 0.62, 2.11, 0.55), _m_steel)
	for rz in [-0.35, 0.55, 1.45]:
		_box(Vector3(1.28, 0.035, 0.045), Vector3(0.0, 2.115, rz), _m_steel)
	_cbox(Vector3(0.56, 0.09, 0.56), 0.03, Vector3(0.0, 2.11, 0.74), _m_paint)
	# 前挡玻璃（完整但脏）
	_quad(Vector3(-0.86, 1.19, -1.70), Vector3(0.86, 1.19, -1.70), Vector3(0.80, 1.95, -1.27), Vector3(-0.80, 1.95, -1.27), _m_glass_dk)
	# 驾驶室侧窗（门） + 侧滑门敞开（黑洞 + 滑到后面的门板）
	var side: float = -1.0 if _rs.randf() < 0.5 else 1.0
	for s in [-1.0, 1.0]:
		_quad(Vector3(s * 0.96, 1.26, -1.60), Vector3(s * 0.96, 1.26, -0.62), Vector3(s * 0.885, 1.88, -0.66), Vector3(s * 0.885, 1.88, -1.48), _m_glass if _rs.randf() < 0.5 else _m_glass_dk)
		_box(Vector3(0.05, 1.42, 0.07), Vector3(s * 0.955, 1.20, -0.56), _m_paint)   # 门框立柱
	# 侧滑门开口（黑洞）+ 滑开的门板挂在外侧
	_box(Vector3(0.04, 0.92, 1.10), Vector3(side * 0.965, 1.06, 0.0), _m_void)
	_box(Vector3(0.045, 1.38, 1.16), Vector3(side * 1.03, 1.13, 0.74), _m_paint)
	_box(Vector3(0.05, 0.40, 0.86), Vector3(side * 1.035, 1.56, 0.74), _m_glass)
	# 车头/尾细节
	_cyl(0.16, 0.16, Vector3(-0.40, 0.92, -0.70), Vector3(-1.0, 0.0, 0.0), _m_interior, 12)
	_dash(-1.46, 1.12, _m_interior)
	_seat_row([-0.42, 0.42], -0.62, _m_seat)
	_steering(-0.42, 1.22, -1.12, _m_interior)
	_cbox(Vector3(1.94, 0.24, 0.18), 0.04, Vector3(0.0, 0.52, -2.42), _m_trim)
	_cbox(Vector3(1.94, 0.22, 0.18), 0.04, Vector3(0.0, 0.54, 2.44), _m_trim)
	for s in [-1.0, 1.0]:
		_box(Vector3(0.34, 0.16, 0.07), Vector3(s * 0.64, 0.86, -2.36), _m_lens)
		_box(Vector3(0.24, 0.36, 0.06), Vector3(s * 0.78, 1.02, 2.40), _m_tail)
	# 后门：右半扇敞开，露出黑车厢
	_box(Vector3(0.86, 1.16, 0.03), Vector3(0.44, 1.32, 2.405), _m_void)
	var rp := Node3D.new()
	rp.position = Vector3(0.88, 1.32, 2.43)
	rp.rotation.y = 1.18
	_shell.add_child(rp)
	var rd := MeshInstance3D.new()
	var rdb := BoxMesh.new()
	rdb.size = Vector3(0.86, 1.20, 0.05)
	rd.mesh = rdb
	rd.material_override = _m_paint
	rd.position = Vector3(-0.44, 0.0, 0.0)
	rp.add_child(rd)
	var rdg := MeshInstance3D.new()
	var rdb2 := BoxMesh.new()
	rdb2.size = Vector3(0.62, 0.40, 0.02)
	rdg.mesh = rdb2
	rdg.material_override = _m_glass
	rdg.position = Vector3(-0.44, 0.32, 0.035)
	rp.add_child(rdg)
	# 车轮：前轮一只亏气
	var flat_i: int = _rs.randi() % 4
	var wi := 0
	for z in [-1.50, 1.55]:
		for s in [-1.0, 1.0]:
			_wheel(s * _hw, z, 0.36, 0.26, wi == flat_i, false)
			wi += 1
	_stain_radius = 2.1


# ———————————————————————— 样式 4：烧毁车壳 ————————————————————————

func _build_burnt() -> void:
	_hw = 0.88
	_length = 4.30
	_m_paint = _paint_mat(Color(0.16, 0.14, 0.13), 0.30, 0.15, 1.0, 0.9, 0.85, 0.0)
	_shell.position.y = -0.135   # 没轮子，车身趴在残轴上
	_loft([
		[-2.15, 0.50, 0.66, 0.56, 0.50],
		[-2.08, 0.40, 0.78, 0.78, 0.72],
		[-1.92, 0.32, 0.87, 0.87, 0.81],
		[-1.46, 0.30, 0.92, 0.88, 0.83],
		[-0.90, 0.28, 0.96, 0.88, 0.84],
		[-0.10, 0.28, 0.97, 0.88, 0.84],
		[0.92, 0.28, 0.97, 0.88, 0.84],
		[1.50, 0.30, 0.95, 0.88, 0.84],
		[1.94, 0.34, 0.90, 0.86, 0.81],
		[2.10, 0.42, 0.78, 0.78, 0.72],
		[2.15, 0.52, 0.64, 0.56, 0.50],
	], _m_paint)
	# 塌陷的车顶：前后两段、中间豁开、整体压低
	var rp1 := Node3D.new()
	rp1.position = Vector3(0.0, 1.27, -0.10)
	rp1.rotation.x = 0.05
	_shell.add_child(rp1)
	var rf := MeshInstance3D.new()
	rf.mesh = _loft_mesh([
		[-0.24, 1.33, 1.38, 0.60, 0.58],
		[-0.16, 1.32, 1.41, 0.72, 0.685],
		[0.30, 1.32, 1.415, 0.735, 0.695],
	], 18, 4.2)
	rf.material_override = _m_paint
	rp1.add_child(rf)
	var rp2 := Node3D.new()
	rp2.position = Vector3(0.0, 1.24, 0.34)
	rp2.rotation.x = -0.10
	rp2.rotation.z = 0.05
	_shell.add_child(rp2)
	var rr := MeshInstance3D.new()
	rr.mesh = _loft_mesh([
		[0.0, 1.32, 1.40, 0.72, 0.685],
		[0.42, 1.32, 1.41, 0.735, 0.695],
		[0.62, 1.33, 1.37, 0.62, 0.60],
	], 18, 4.2)
	rr.material_override = _m_paint
	rp2.add_child(rr)
	# 烧空的窗洞 + 立柱（熏黑）
	for s in [-1.0, 1.0]:
		_beam(Vector3(s * 0.82, 0.96, -0.86), Vector3(s * 0.68, 1.30, -0.28), 0.085, 0.09, _m_paint)
		_beam(Vector3(s * 0.83, 0.95, 0.34), Vector3(s * 0.70, 1.31, 0.34), 0.09, 0.09, _m_paint)
		_beam(Vector3(s * 0.83, 0.96, 0.94), Vector3(s * 0.69, 1.30, 0.90), 0.10, 0.12, _m_paint)
		_box(Vector3(0.05, 0.03, 1.2), Vector3(s * 0.70, 1.31, 0.32), _m_paint)
	# 烧焦内饰：座架/方向盘残骸
	_box(Vector3(1.24, 0.07, 0.09), Vector3(0.0, 0.92, 0.10), _m_rust, Vector3(-0.1, 0.0, 0.0))
	_box(Vector3(0.42, 0.08, 0.46), Vector3(-0.36, 0.72, -0.10), _m_rust)
	_box(Vector3(0.42, 0.08, 0.46), Vector3(0.36, 0.72, -0.10), _m_rust)
	_box(Vector3(1.2, 0.08, 0.14), Vector3(0.0, 0.95, -0.70), _m_rust)
	_steering(-0.36, 1.00, -0.56, _m_rust)
	# 机盖没了：露出熏黑的机舱 + 烧剩的发动机块
	_box(Vector3(1.34, 0.012, 1.02), Vector3(0.0, 0.945, -1.44), _m_void)
	_cbox(Vector3(0.60, 0.26, 0.56), 0.04, Vector3(0.0, 0.99, -1.40), _m_rust)
	_box(Vector3(0.34, 0.16, 0.30), Vector3(0.20, 1.10, -1.24), _m_steel)
	# 烧变形的保险杠 + 烧空灯座
	_cbox(Vector3(1.80, 0.19, 0.16), 0.035, Vector3(0.0, 0.44, -2.17), _m_paint, Vector3(0.10, 0.06, 0.0))
	_cbox(Vector3(1.78, 0.18, 0.16), 0.035, Vector3(0.0, 0.46, 2.18), _m_paint, Vector3(-0.06, -0.05, 0.0))
	for s in [-1.0, 1.0]:
		_box(Vector3(0.32, 0.12, 0.05), Vector3(s * 0.57, 0.80, -2.11), _m_void)
		_box(Vector3(0.30, 0.11, 0.05), Vector3(s * 0.59, 0.82, 2.11), _m_void)
	# 车门：一扇烧掉只剩洞，一扇歪挂着
	var side: float = -1.0 if _rs.randf() < 0.5 else 1.0
	_box(Vector3(0.035, 0.56, 0.86), Vector3(side * (_hw + 0.006), 0.64, 0.42), _m_void)
	_open_door(-side, -0.86, 0.90, 0.97, 0.55 + 0.3 * _rs.randf(), _m_paint, false)
	# 四轮全没：只剩锈刹车鼓 + 砖墩
	for z in [-1.38, 1.36]:
		for s in [-1.0, 1.0]:
			_wheel(s * _hw, z, 0.31, 0.23, false, true)
	_stain_radius = 2.0
	_broken_spots.append(Vector3(0.0, 0.0, -0.9))
	_broken_spots.append(Vector3(0.0, 0.0, 1.4))


func _loft_mesh(sections: Array, segs: int = 20, n_exp: float = 4.2) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := sections.size()
	for s in sections:
		for i in segs:
			var th := TAU * float(i) / float(segs)
			var ct := cos(th)
			var sn := sin(th)
			var u: float = signf(ct) * pow(absf(ct), 2.0 / n_exp)
			var v: float = signf(sn) * pow(absf(sn), 2.0 / n_exp)
			var f: float = (v + 1.0) * 0.5
			var hw: float = lerpf(float(s[3]), float(s[4]), f)
			var yy: float = lerpf(float(s[1]), float(s[2]), f)
			st.add_vertex(Vector3(u * hw, yy, float(s[0])))
	for r in n - 1:
		for i in segs:
			var i2 := (i + 1) % segs
			var a0 := r * segs + i
			var a1 := r * segs + i2
			var b0 := (r + 1) * segs + i
			var b1 := (r + 1) * segs + i2
			st.add_index(a0); st.add_index(b0); st.add_index(b1)
			st.add_index(a0); st.add_index(b1); st.add_index(a1)
	st.generate_normals()
	return st.commit()


# ———————————————————————— 碰撞 + 地面碎玻璃/油渍/散胎 ————————————————————————

func _add_collision(size: Vector3, center: Vector3) -> void:
	var body := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	body.add_child(cs)
	body.position = center
	add_child(body)


func _add_ground_debris() -> void:
	# 油渍/焦痕（贴地暗斑，两层椭圆）
	for i in 2:
		var cm := PlaneMesh.new()
		cm.size = Vector2(1.0, 1.0)
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		mat.albedo_color = Color(0.045, 0.035, 0.028, 0.42 if car_style == 4 else 0.30)
		mat.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
		var pm := MeshInstance3D.new()
		pm.mesh = cm
		pm.material_override = mat
		var rr: float = _stain_radius * (1.0 if i == 0 else 0.55) * _rs.randf_range(0.8, 1.15)
		pm.scale = Vector3(rr * 1.55, 1.0, rr * 2.4)
		pm.position = Vector3(_rs.randf_range(-0.4, 0.4) + (0.3 if i == 1 else 0.0), 0.012 + 0.003 * float(i), _rs.randf_range(-0.3, 0.5) + (0.7 if i == 1 else 0.0))
		pm.rotation.y = _rs.randf_range(-0.5, 0.5)
		pm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(pm)
	# 碎玻璃：破窗旁的浅青灰小碎片
	var glass_mat := _std(Color(0.47, 0.54, 0.57), 0.24, 0.15)
	for sp in _broken_spots:
		var np: int = 3 + _rs.randi() % 3
		for i in np:
			var ang := _rs.randf_range(0.0, TAU)
			var rr2 := _rs.randf_range(0.15, 0.60)
			var p := Vector3(sp.x + signf(sp.x if absf(sp.x) > 0.01 else 1.0) * cos(ang) * rr2 * (0.9 if absf(sp.x) > 0.01 else 1.5), 0.015, sp.z + sin(ang) * rr2)
			var sh := _box(Vector3(_rs.randf_range(0.03, 0.075), 0.012, _rs.randf_range(0.025, 0.06)), p, glass_mat, Vector3(0.0, _rs.randf_range(0.0, TAU), 0.0))
			sh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# 散落的车身碎片/锈块
	for i in 4:
		var p2 := Vector3(_rs.randf_range(-_hw * 1.6, _hw * 1.6), 0.04, _rs.randf_range(-_length * 0.5, _length * 0.55))
		_box(Vector3(_rs.randf_range(0.06, 0.16), 0.05, _rs.randf_range(0.05, 0.14)), p2, _m_rust if _rs.randf() < 0.6 else _m_trim, Vector3(_rs.randf_range(-0.2, 0.2), _rs.randf_range(0.0, TAU), _rs.randf_range(-0.2, 0.2)))
	# 一只卸下来平放的轮胎（五成概率）
	if _rs.randf() < 0.55 and car_style != 4:
		var tx: float = (_hw + 0.55) * (-1.0 if _rs.randf() < 0.5 else 1.0)
		var tz: float = _rs.randf_range(-0.6, 0.9)
		_cyl(0.31, 0.22, Vector3(tx, 0.11, tz), Vector3(0.06, 0.0, 0.05), _m_rubber, 16)
		_cyl(0.15, 0.225, Vector3(tx, 0.11, tz), Vector3(0.06, 0.0, 0.05), _m_rim, 12)
