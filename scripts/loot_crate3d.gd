extends Node3D
## 补给箱：按 seed 轮换 4 种样式（军绿医疗木箱 / 军用弹药箱 / 原木板条箱 / 灰蓝金属货箱）。
## 不再带任何高亮（无地面光圈、无浮动信标）；走近站稳搜刮 3.2s 自动开盖，开盖后盖子敞开。

var looted := false
var loot: Array = []       # v0.86.2 开箱后留在箱子里的战利品 [{id, n}]，玩家在拾取窗口里想拿什么拿什么
var lid_open := false
var search_p := 0.0
var lid: Node3D
var crate_style := 0
var crate_kind := "medic"
var _t := 0.0
var _wear := 1.0

const STYLE_KINDS := ["medic", "ammo", "wood", "tool"]


func setup_crate(seed_val: int = 0) -> void:
	_t = float(seed_val) * 0.73
	rotation.y = float(seed_val % 5) * 0.23 - 0.42
	# 按 seed 打散样式：相邻生成点的样式不重复（(s + s/2) % 4）
	crate_style = posmod(seed_val + int(seed_val / 2.0), STYLE_KINDS.size())
	crate_kind = STYLE_KINDS[crate_style]
	# 每只箱子做一点旧化深浅差异，避免完全同色
	_wear = 0.88 + 0.16 * float(posmod(seed_val * 37, 7)) / 6.0
	match crate_style:
		1: _build_ammo()
		2: _build_wood()
		3: _build_tool()
		_: _build_medic()


func _c(col: Color, k: float = 1.0) -> Color:
	var m := _wear * k
	return Color(clampf(col.r * m, 0.0, 1.0), clampf(col.g * m, 0.0, 1.0), clampf(col.b * m, 0.0, 1.0), col.a)


func _make_lid(h: float, d: float) -> Node3D:
	# 铰链盖：轴放在箱体 +Z 后沿 (0, h, d/2)，开盖绕局部 X 正转 1.85 rad 向后上方翻开
	lid = Node3D.new()
	lid.position = Vector3(0.0, h, d * 0.5)
	add_child(lid)
	return lid


# —— 样式 0：军绿医疗木箱（白十字涂装 + 两道铁箍） ——
func _build_medic() -> void:
	var w := 0.86
	var h := 0.44
	var d := 0.62
	var olive := _c(Color(0.37, 0.42, 0.27))
	var olive_dk := _c(Color(0.28, 0.32, 0.20))
	var metal := _c(Color(0.22, 0.23, 0.23))
	var strap := _c(Color(0.26, 0.27, 0.26))
	_box(self, Vector3(w, h, d), Vector3(0.0, h * 0.5, 0.0), olive)
	# 底部泥污带
	_box(self, Vector3(w + 0.008, 0.06, d + 0.008), Vector3(0.0, 0.03, 0.0), olive.darkened(0.28), 0.95)
	# 木板横缝
	for yy in [0.14, 0.30]:
		_box(self, Vector3(w + 0.01, 0.018, d + 0.012), Vector3(0.0, yy, 0.0), olive_dk)
	# 四条角铁与两道打包铁箍
	for xx in [-0.42, 0.42]:
		_box(self, Vector3(0.05, h + 0.01, d + 0.015), Vector3(xx, h * 0.5 + 0.005, 0.0), metal)
	for xx in [-0.24, 0.24]:
		_box(self, Vector3(0.055, h + 0.01, d + 0.018), Vector3(xx, h * 0.5 + 0.005, 0.0), strap)
	# 前脸米色标签牌
	_box(self, Vector3(0.16, 0.10, 0.012), Vector3(0.09, 0.22, -d * 0.5 - 0.006), Color(0.78, 0.74, 0.60))
	# 铰链盖
	_make_lid(h, d)
	_box(lid, Vector3(w + 0.02, 0.08, d + 0.02), Vector3(0.0, 0.04, -d * 0.5), olive.lightened(0.06))
	_box(lid, Vector3(w + 0.024, 0.03, d + 0.024), Vector3(0.0, 0.012, -d * 0.5), olive_dk)
	for xx in [-0.24, 0.24]:
		_box(lid, Vector3(0.055, 0.086, d + 0.03), Vector3(xx, 0.04, -d * 0.5), strap)
	# 白十字涂装
	var white := Color(0.90, 0.91, 0.86)
	_box(lid, Vector3(0.26, 0.008, 0.085), Vector3(0.0, 0.084, -d * 0.5), white)
	_box(lid, Vector3(0.085, 0.008, 0.26), Vector3(0.0, 0.084, -d * 0.5), white)
	# 前侧黄铜锁扣
	_box(self, Vector3(0.12, 0.11, 0.03), Vector3(0.0, 0.41, -d * 0.5 - 0.01), _c(Color(0.58, 0.50, 0.28)))


# —— 样式 1：军用弹药箱（扁长铁皮箱 + 黄色弹形涂装 + 双锁扣 + 侧提手） ——
func _build_ammo() -> void:
	var w := 0.96
	var h := 0.38
	var d := 0.50
	var body := _c(Color(0.30, 0.33, 0.21))
	var body_dk := _c(Color(0.22, 0.25, 0.16))
	var metal := _c(Color(0.20, 0.21, 0.21))
	var brass := _c(Color(0.55, 0.48, 0.26))
	_box(self, Vector3(w, h, d), Vector3(0.0, h * 0.5, 0.0), body, 0.66)
	# 底部泥污
	_box(self, Vector3(w + 0.008, 0.05, d + 0.008), Vector3(0.0, 0.025, 0.0), body_dk, 0.9)
	# 压筋两道（前后贯通略凸起）
	for yy in [0.12, 0.26]:
		_box(self, Vector3(w + 0.012, 0.024, d + 0.014), Vector3(0.0, yy, 0.0), body.lightened(0.07), 0.6)
	# 四角金属抱角
	for xx in [-0.455, 0.455]:
		for zz in [-0.23, 0.23]:
			_box(self, Vector3(0.055, h + 0.012, 0.06), Vector3(xx, h * 0.5 + 0.004, zz), metal, 0.55)
	# 两侧铁提手
	for xx in [-0.50, 0.50]:
		_box(self, Vector3(0.03, 0.055, 0.22), Vector3(xx, 0.255, 0.0), metal, 0.5)
	# 前脸黄色弹药涂装：并列 3 发子弹形色块（底小头尖的简化图形）
	for i in 3:
		var bx := -0.11 + 0.11 * float(i)
		_box(self, Vector3(0.036, 0.15, 0.01), Vector3(bx, 0.205, -d * 0.5 - 0.006), _c(Color(0.84, 0.68, 0.20)))
		_box(self, Vector3(0.024, 0.035, 0.01), Vector3(bx, 0.295, -d * 0.5 - 0.006), _c(Color(0.84, 0.68, 0.20)))
	# 铰链盖
	_make_lid(h, d)
	_box(lid, Vector3(w + 0.02, 0.07, d + 0.02), Vector3(0.0, 0.035, -d * 0.5), body.lightened(0.05), 0.62)
	_box(lid, Vector3(w + 0.024, 0.028, d + 0.024), Vector3(0.0, 0.010, -d * 0.5), body_dk, 0.7)
	# 盖顶黄色弹形涂装（俯视角可辨）
	for i in 3:
		var bx2 := -0.11 + 0.11 * float(i)
		_box(lid, Vector3(0.045, 0.008, 0.24), Vector3(bx2, 0.074, -d * 0.5), _c(Color(0.84, 0.68, 0.20)))
	# 前侧双金属锁扣
	for xx2 in [-0.27, 0.27]:
		_box(self, Vector3(0.11, 0.10, 0.032), Vector3(xx2, 0.355, -d * 0.5 - 0.008), brass, 0.5)


# —— 样式 2：原木板条箱（板条横缝 + 四角木立柱 + 两道麻绳捆扎） ——
func _build_wood() -> void:
	var w := 0.80
	var h := 0.50
	var d := 0.60
	var wood := _c(Color(0.42, 0.34, 0.23))
	var wood_dk := _c(Color(0.29, 0.23, 0.155))
	var wood_lt := _c(Color(0.47, 0.385, 0.26))
	var rope := _c(Color(0.56, 0.46, 0.30))
	_box(self, Vector3(w, h, d), Vector3(0.0, h * 0.5, 0.0), wood, 0.9)
	_box(self, Vector3(w + 0.008, 0.06, d + 0.008), Vector3(0.0, 0.03, 0.0), wood_dk, 0.95)
	# 板条横缝（4 道）
	for yy in [0.11, 0.22, 0.33, 0.44]:
		_box(self, Vector3(w + 0.01, 0.014, d + 0.012), Vector3(0.0, yy, 0.0), wood_dk, 0.95)
	# 前脸斜撑木条（交叉加固），做成两级台阶状近似斜条
	for k in 5:
		var sx := -0.22 + 0.11 * float(k)
		_box(self, Vector3(0.085, 0.085, 0.014), Vector3(sx, 0.12 + 0.068 * float(k), -d * 0.5 - 0.006), wood_lt, 0.92)
		_box(self, Vector3(0.085, 0.085, 0.014), Vector3(sx, 0.40 - 0.068 * float(k), -d * 0.5 - 0.006), wood_lt, 0.92)
	# 四角木立柱
	for xx in [-0.37, 0.37]:
		for zz in [-0.27, 0.27]:
			_box(self, Vector3(0.07, h + 0.012, 0.07), Vector3(xx, h * 0.5 + 0.004, zz), wood_dk, 0.92)
	# 两道麻绳竖向捆扎（前/后可见）
	for xx2 in [-0.19, 0.19]:
		_box(self, Vector3(0.055, h + 0.012, d + 0.016), Vector3(xx2, h * 0.5 + 0.005, 0.0), rope, 0.98)
	# 铰链盖
	_make_lid(h, d)
	_box(lid, Vector3(w + 0.02, 0.07, d + 0.02), Vector3(0.0, 0.035, -d * 0.5), wood_lt, 0.9)
	for k2 in 4:
		var lz := -0.06 - 0.16 * float(k2)
		_box(lid, Vector3(w + 0.012, 0.012, 0.016), Vector3(0.0, 0.072, lz), wood_dk, 0.95)
	for xx3 in [-0.19, 0.19]:
		_box(lid, Vector3(0.055, 0.076, d + 0.026), Vector3(xx3, 0.036, -d * 0.5), rope, 0.98)
	# 绳结
	_box(lid, Vector3(0.11, 0.05, 0.11), Vector3(0.19, 0.086, -d * 0.5), rope.darkened(0.12), 0.98)
	# 前侧铁搭扣
	_box(self, Vector3(0.10, 0.10, 0.028), Vector3(0.0, 0.47, -d * 0.5 - 0.008), _c(Color(0.24, 0.24, 0.23)), 0.6)


# —— 样式 3：灰蓝金属货箱（加强筋 + 黄黑警示条 + 双锁扣 + 顶提手） ——
func _build_tool() -> void:
	var w := 0.84
	var h := 0.42
	var d := 0.56
	var steel := _c(Color(0.24, 0.31, 0.38), 1.0)
	var steel_lt := _c(Color(0.31, 0.38, 0.45))
	var steel_dk := _c(Color(0.17, 0.20, 0.24))
	var metal := _c(Color(0.20, 0.21, 0.22))
	_box(self, Vector3(w, h, d), Vector3(0.0, h * 0.5, 0.0), steel, 0.58)
	_box(self, Vector3(w + 0.008, 0.05, d + 0.008), Vector3(0.0, 0.025, 0.0), steel_dk, 0.85)
	# 上下金属包边
	for yy in [0.04, h - 0.035]:
		_box(self, Vector3(w + 0.016, 0.04, d + 0.016), Vector3(0.0, yy, 0.0), steel_dk, 0.55)
	# 竖向加强筋（前后各两道）
	for xx in [-0.27, 0.27]:
		_box(self, Vector3(0.05, h - 0.06, d + 0.018), Vector3(xx, h * 0.5, 0.0), steel_lt, 0.55)
	# 四角金属护角
	for xx2 in [-0.40, 0.40]:
		for zz in [-0.25, 0.25]:
			_box(self, Vector3(0.06, h + 0.012, 0.07), Vector3(xx2, h * 0.5 + 0.004, zz), metal, 0.5)
	# 铰链盖
	_make_lid(h, d)
	_box(lid, Vector3(w + 0.02, 0.075, d + 0.02), Vector3(0.0, 0.0375, -d * 0.5), steel.lightened(0.05), 0.58)
	# 盖顶黄黑警示条（交替色块横贯）
	for k in 7:
		var sx := -0.30 + 0.10 * float(k)
		var scol := _c(Color(0.82, 0.66, 0.18)) if k % 2 == 0 else _c(Color(0.14, 0.15, 0.16))
		_box(lid, Vector3(0.10, 0.008, 0.30), Vector3(sx, 0.078, -d * 0.5), scol, 0.7)
	# 顶提手
	_box(lid, Vector3(0.26, 0.035, 0.055), Vector3(0.0, 0.105, -d + 0.12), metal, 0.5)
	# 前侧双锁扣
	for xx3 in [-0.22, 0.22]:
		_box(self, Vector3(0.10, 0.095, 0.03), Vector3(xx3, 0.395, -d * 0.5 - 0.008), _c(Color(0.60, 0.60, 0.58)), 0.45)


func _box(parent: Node, sz: Vector3, pos: Vector3, col: Color, rough: float = 0.86) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = sz
	mi.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = rough
	mat.metallic = 0.35 if rough < 0.62 else 0.0
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi


func _process(delta: float) -> void:
	_t += delta
	if looted:
		return
	# 开盖后保持敞开；未开盖前只有极轻微松扣晃动
	if lid != null and not lid_open:
		lid.rotation.x = 0.0 if search_p <= 0.01 else (0.025 + 0.015 * sin(_t * 28.0)) * minf(search_p * 3.0, 1.0)


func set_search_progress(p: float) -> void:
	search_p = clampf(p, 0.0, 1.0)


func open_lid() -> void:
	if lid_open:
		return
	lid_open = true
	if lid != null:
		var tw := create_tween()
		tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(lid, "rotation:x", 1.85, 0.32)


func open_up() -> void:
	if looted:
		return
	looted = true
	search_p = 1.0
	lid_open = true
	if lid != null and lid.rotation.x < 1.5:
		var tw := create_tween()
		tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		tw.tween_property(lid, "rotation:x", 1.85, 0.46)
