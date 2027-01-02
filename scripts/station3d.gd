extends Node3D
## v0.79 工作台（照《明日之后》工作台口径：按类型分台 + 制作时台上有动作）
## 只负责 3D 造型、制作动画 + 状态数据（level / queue），制作推进与出货由 main.gd 统一走 _update_stations。
const StationData := preload("res://scripts/stations3d.gd")

var kind := "gear"
var level := 1
var queue: Array = []          # [{idx:int, k:int(份数), d:int(已完成份数), t:float(当前份已用时间), total:float(单份时长)}]
var interact_r := 2.9
var working := false           # 队列非空 = 正在制作，台上有动作
var work_t := 0.0
var _anim: Dictionary = {}
var _sparks: CPUParticles3D = null
# v0.79.1 制作完成提示：台子头顶悬浮一个半透明的绿勾，向上轻飘并淡出
const DONE_SHOW := 2.0
var _done_mark: Node3D = null
var _done_mat: StandardMaterial3D = null
var _done_t := -1.0
var _done_base_y := 2.55


func setup(k: String, yaw: float = 0.0) -> void:
	kind = k
	rotation.y = yaw
	_build()


func set_working(on: bool) -> void:
	if working == on:
		return
	working = on
	if _sparks != null:
		_sparks.emitting = on


## 出货瞬间调用：头顶冒出半透明勾
func flash_done() -> void:
	if _done_mark == null:
		return
	_done_t = 0.0
	_done_mark.visible = true


func _update_done_mark(delta: float) -> void:
	if _done_mark == null or _done_t < 0.0:
		return
	_done_t += delta
	var p: float = _done_t / DONE_SHOW
	if p >= 1.0:
		_done_t = -1.0
		_done_mark.visible = false
		return
	var a_in: float = clampf(p / 0.12, 0.0, 1.0)
	var a_out: float = 1.0 - smoothstep(0.55, 1.0, p)
	_done_mat.albedo_color = Color(0.62, 0.97, 0.68, 0.80 * a_in * a_out)
	var pop: float = 1.0 - pow(1.0 - clampf(p / 0.2, 0.0, 1.0), 2.0)
	var sc: float = 1.8 * (0.72 + 0.28 * pop)
	# 手动画板朝向相机（不用材质 billboard：billboard 会把两笔画成竖条）
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var b := Basis.IDENTITY
	if cam != null:
		b = cam.global_basis.orthonormalized()
	_done_mark.global_transform = Transform3D(b.scaled(Vector3.ONE * sc), Vector3(global_position.x, _done_base_y + 0.26 * p, global_position.z))


func _build_done_mark() -> void:
	_done_mark = Node3D.new()
	_done_mark.name = "DoneMark"
	_done_mark.top_level = true
	_done_mark.position = Vector3(global_position.x, _done_base_y, global_position.z)
	_done_mark.visible = false
	add_child(_done_mark)
	_done_mat = StandardMaterial3D.new()
	_done_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_done_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_done_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_done_mat.no_depth_test = true
	_done_mat.albedo_color = Color(0.62, 0.97, 0.68, 0.80)
	# 两笔拼成一个 ✓：短笔（左下→底）40°，长笔（底→右上）-40°
	var a := MeshInstance3D.new()
	var am := BoxMesh.new()
	am.size = Vector3(0.072, 0.185, 0.012)
	a.mesh = am
	a.material_override = _done_mat
	a.position = Vector3(-0.082, -0.032, 0.0)
	a.rotation_degrees = Vector3(0.0, 0.0, 40.0)
	_done_mark.add_child(a)
	var b := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.078, 0.315, 0.012)
	b.mesh = bm
	b.material_override = _done_mat
	b.position = Vector3(0.062, 0.018, 0.0)
	b.rotation_degrees = Vector3(0.0, 0.0, -40.0)
	_done_mark.add_child(b)


func _process(delta: float) -> void:
	_update_done_mark(delta)
	if working:
		work_t += delta
	elif work_t > 0.0:
		work_t = maxf(0.0, work_t - delta * 0.6)
	match kind:
		"gear":
			var hp: Node3D = _anim.get("hammer", null)
			if hp == null:
				return
			if working:
				var ph: float = fmod(work_t, 0.46) / 0.46
				var ang := -0.55
				if ph < 0.52:
					ang = lerpf(-0.55, -0.98, ph / 0.52)          # 举锤
				elif ph < 0.64:
					ang = lerpf(-0.98, 0.16, (ph - 0.52) / 0.12)   # 急落砸下
				else:
					ang = lerpf(0.16, -0.55, (ph - 0.64) / 0.36)   # 回手
				hp.rotation.x = ang
			else:
				hp.rotation.x = lerpf(hp.rotation.x, -0.55, minf(1.0, delta * 8.0))
		"ammo":
			var lp: Node3D = _anim.get("lever", null)
			if lp == null:
				return
			if working:
				var ph2: float = fmod(work_t, 0.52) / 0.52
				var a2 := 0.0
				if ph2 < 0.62:
					a2 = lerpf(0.0, 0.62, ph2 / 0.62)              # 压杆压下
				else:
					a2 = lerpf(0.62, 0.0, (ph2 - 0.62) / 0.38)      # 弹回
				lp.rotation.x = a2
			else:
				lp.rotation.x = lerpf(lp.rotation.x, 0.0, minf(1.0, delta * 8.0))
		"medic":
			var roll: Node3D = _anim.get("roll", null)
			if roll != null and working:
				roll.rotate_object_local(Vector3.UP, delta * 3.6)   # 绷带卷在滚
			var stick: Node3D = _anim.get("stick", null)
			if stick != null:
				if working:
					stick.rotation.x = sin(work_t * 5.2) * 0.32     # 搅拌/捣药
					stick.rotation.z = cos(work_t * 2.6) * 0.12
				else:
					stick.rotation.x = lerpf(stick.rotation.x, 0.0, minf(1.0, delta * 8.0))
		"repair":
			var wheel: Node3D = _anim.get("wheel", null)
			if wheel != null and working:
				wheel.rotate_object_local(Vector3.UP, delta * 11.0)  # 砂轮飞转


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


func _make_sparks(parent: Node3D, pos: Vector3, dir: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	p.amount = 20
	p.lifetime = 0.42
	p.local_coords = true
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
	p.emission_sphere_radius = 0.05
	p.direction = dir
	p.spread = 48.0
	p.gravity = Vector3(0.0, -7.5, 0.0)
	p.initial_velocity_min = 1.1
	p.initial_velocity_max = 2.5
	p.scale_amount_min = 0.45
	p.scale_amount_max = 1.0
	var qm := QuadMesh.new()
	qm.size = Vector2(0.045, 0.045)
	p.mesh = qm
	var grad := Gradient.new()
	grad.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	grad.colors = PackedColorArray([Color(1.0, 0.92, 0.55, 1.0), Color(1.0, 0.62, 0.20, 1.0), Color(0.9, 0.25, 0.08, 0.0)])
	p.color_ramp = grad
	var sm := StandardMaterial3D.new()
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	sm.billboard_keep_scale = true
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.vertex_color_use_as_albedo = true
	sm.albedo_color = Color(1.0, 0.86, 0.5, 1.0)
	p.material_override = sm
	p.position = pos
	p.emitting = false
	parent.add_child(p)
	return p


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
	var top_col := Color(0.30, 0.32, 0.34) if is_repair else (Color(0.29, 0.27, 0.21) if kind == "ammo" else Color(0.34, 0.26, 0.18))
	var top_y := 0.88
	# 台面 + 四条腿 + 下层搁板（工作台正面朝 +Z）
	_box(body, Vector3(1.62, 0.11, 0.86), Vector3(0.0, top_y, 0.0), top_col, Vector3.ZERO, 0.45 if is_repair else 0.0)
	_box(body, Vector3(1.66, 0.035, 0.90), Vector3(0.0, top_y + 0.075, 0.0), top_col.lightened(0.05), Vector3.ZERO, 0.35 if is_repair else 0.0)
	for lx in [-0.72, 0.72]:
		for lz in [-0.34, 0.34]:
			_box(body, Vector3(0.12, top_y, 0.12), Vector3(lx, top_y * 0.5, lz), wood_dk)
	_box(body, Vector3(1.46, 0.055, 0.70), Vector3(0.0, 0.30, 0.0), wood)
	_box(body, Vector3(1.62, 0.07, 0.06), Vector3(0.0, top_y + 0.17, -0.40), Color(0.30, 0.22, 0.15))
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
		"ammo":
			_build_ammo(body, top_y, wood, wood_dk, wood_lt, steel, steel_dk, rust)
		"medic":
			_build_medic(body, top_y, wood, wood_dk, wood_lt, steel, steel_dk, rust)
		"repair":
			_build_repair(body, top_y, wood, wood_dk, wood_lt, steel, steel_dk, rust)
	_build_done_mark()


# 装备/工具制作台：后立工具挂板（柴刀 / 石斧 / 石镐剪影）+ 台钳 + 铁砧；制作时锤子一起一落敲铁砧、火星四溅
func _build_gear(body: Node3D, ty: float, wood: Color, wood_dk: Color, wood_lt: Color, steel: Color, steel_dk: Color, rust: Color) -> void:
	_box(body, Vector3(1.50, 0.86, 0.05), Vector3(0.0, ty + 0.56, -0.39), wood_dk)
	_box(body, Vector3(1.54, 0.06, 0.09), Vector3(0.0, ty + 1.02, -0.39), wood)
	for px in [-0.70, 0.70]:
		_box(body, Vector3(0.09, 1.10, 0.09), Vector3(px, ty + 0.42, -0.42), wood_dk)
	# 挂板上的工具剪影：柴刀 / 石斧 / 石镐
	_box(body, Vector3(0.075, 0.52, 0.028), Vector3(-0.45, ty + 0.60, -0.355), steel, Vector3(0.0, 0.0, 9.0), 0.8)
	_box(body, Vector3(0.06, 0.17, 0.05), Vector3(-0.50, ty + 0.30, -0.355), wood_dk, Vector3(0.0, 0.0, 9.0))
	_box(body, Vector3(0.045, 0.40, 0.04), Vector3(0.05, ty + 0.56, -0.35), wood_lt, Vector3(0.0, 0.0, 14.0))
	_box(body, Vector3(0.20, 0.14, 0.045), Vector3(0.11, ty + 0.80, -0.35), steel, Vector3(0.0, 0.0, 14.0), 0.8)
	_box(body, Vector3(0.045, 0.42, 0.04), Vector3(0.42, ty + 0.58, -0.35), wood_lt, Vector3(0.0, 0.0, -12.0))
	_box(body, Vector3(0.32, 0.07, 0.045), Vector3(0.43, ty + 0.80, -0.35), steel, Vector3(0.0, 0.0, -12.0), 0.8)
	# 台面前沿台钳（金属）
	_box(body, Vector3(0.20, 0.16, 0.20), Vector3(0.58, ty + 0.19, 0.26), steel_dk, Vector3.ZERO, 0.85)
	_box(body, Vector3(0.10, 0.10, 0.26), Vector3(0.58, ty + 0.30, 0.26), steel, Vector3.ZERO, 0.85)
	_cyl(body, 0.025, 0.34, Vector3(0.58, ty + 0.24, 0.48), rust, Vector3(90.0, 0.0, 0.0), -1.0, 0.6)
	# 铁砧
	_box(body, Vector3(0.34, 0.13, 0.22), Vector3(-0.42, ty + 0.145, 0.18), steel_dk, Vector3.ZERO, 0.85)
	_box(body, Vector3(0.18, 0.08, 0.15), Vector3(-0.42, ty + 0.06, 0.18), steel_dk, Vector3.ZERO, 0.85)
	# 铁锤（挂在转轴上，制作时自动抡起落下）
	var hp := Node3D.new()
	hp.name = "HammerPivot"
	hp.position = Vector3(-0.42, ty + 0.30, -0.10)
	hp.rotation.x = -0.55
	body.add_child(hp)
	_box(hp, Vector3(0.05, 0.05, 0.40), Vector3(0.0, 0.0, 0.16), wood_lt)
	_box(hp, Vector3(0.17, 0.11, 0.11), Vector3(0.0, 0.0, 0.36), steel, Vector3.ZERO, 0.85)
	_anim["hammer"] = hp
	_sparks = _make_sparks(body, Vector3(-0.42, ty + 0.22, 0.18), Vector3(0.2, 0.9, 0.35))
	# 零件木箱（右后）+ 台下木料垛
	_box(body, Vector3(0.42, 0.20, 0.30), Vector3(0.20, ty + 0.185, -0.16), wood, Vector3(0.0, -8.0, 0.0))
	_box(body, Vector3(0.46, 0.035, 0.34), Vector3(0.20, ty + 0.30, -0.16), wood_dk, Vector3(0.0, -8.0, 0.0))
	_box(body, Vector3(0.10, 0.06, 0.08), Vector3(0.14, ty + 0.33, -0.14), steel, Vector3(0.0, 20.0, 0.0), 0.8)
	_box(body, Vector3(0.08, 0.05, 0.10), Vector3(0.27, ty + 0.32, -0.18), rust, Vector3(0.0, -14.0, 12.0), 0.5)
	_box(body, Vector3(0.70, 0.06, 0.24), Vector3(-0.36, 0.36, 0.08), wood_lt, Vector3(0.0, 4.0, 0.0))
	_box(body, Vector3(0.62, 0.06, 0.22), Vector3(-0.38, 0.42, 0.10), wood, Vector3(0.0, -6.0, 0.0))


# 弹药工作台：军绿弹药箱 + 手压装填机（杠杆来回压）+ 台面一排弹壳 + 火药罐
func _build_ammo(body: Node3D, ty: float, wood: Color, wood_dk: Color, wood_lt: Color, steel: Color, steel_dk: Color, rust: Color) -> void:
	# 弹药箱（左后，绿漆 + 搭扣 + 露出几发弹壳）
	_box(body, Vector3(0.56, 0.28, 0.34), Vector3(-0.42, ty + 0.225, -0.16), Color(0.25, 0.30, 0.19), Vector3(0.0, 4.0, 0.0))
	_box(body, Vector3(0.58, 0.045, 0.36), Vector3(-0.42, ty + 0.39, -0.17), Color(0.30, 0.35, 0.22), Vector3(-10.0, 4.0, 0.0))
	_box(body, Vector3(0.10, 0.06, 0.03), Vector3(-0.42, ty + 0.31, 0.012), steel_dk, Vector3(0.0, 4.0, 0.0), 0.8)
	for i in 3:
		_cyl(body, 0.022, 0.085, Vector3(-0.56 + float(i) * 0.06, ty + 0.345, 0.005), Color(0.78, 0.62, 0.28), Vector3(8.0, 0.0, 0.0), -1.0, 0.6)
	# 手压装填机：底座 + 立杆 + 压杆（转轴，制作时上下压）
	_box(body, Vector3(0.26, 0.09, 0.22), Vector3(0.36, ty + 0.12, 0.16), steel_dk, Vector3.ZERO, 0.8)
	_box(body, Vector3(0.10, 0.26, 0.10), Vector3(0.26, ty + 0.27, 0.16), steel_dk, Vector3.ZERO, 0.8)
	_box(body, Vector3(0.08, 0.12, 0.08), Vector3(0.36, ty + 0.19, 0.16), steel, Vector3.ZERO, 0.85)
	var lp := Node3D.new()
	lp.name = "LeverPivot"
	lp.position = Vector3(0.26, ty + 0.40, 0.16)
	body.add_child(lp)
	_box(lp, Vector3(0.055, 0.055, 0.56), Vector3(0.0, 0.02, 0.22), steel, Vector3.ZERO, 0.8)
	_box(lp, Vector3(0.09, 0.09, 0.10), Vector3(0.0, 0.02, 0.50), steel_dk, Vector3.ZERO, 0.7)
	_anim["lever"] = lp
	# 台面前沿一排弹壳（立着）+ 几颗散落
	for i in 4:
		_cyl(body, 0.020, 0.075, Vector3(-0.10 + float(i) * 0.075, ty + 0.09, 0.30), Color(0.80, 0.64, 0.30), Vector3(0.0, 0.0, 0.0), -1.0, 0.65)
	_cyl(body, 0.020, 0.075, Vector3(0.18, ty + 0.10, 0.31), Color(0.80, 0.64, 0.30), Vector3(90.0, 24.0, 0.0), -1.0, 0.65)
	# 火药罐（暗铁圆罐 + 木塞）
	_cyl(body, 0.085, 0.20, Vector3(0.62, ty + 0.175, 0.12), Color(0.28, 0.27, 0.25), Vector3.ZERO, -1.0, 0.5)
	_cyl(body, 0.055, 0.05, Vector3(0.62, ty + 0.30, 0.12), wood_dk)
	# 台下：零件箱 + 弹药箱
	_box(body, Vector3(0.46, 0.24, 0.28), Vector3(-0.40, 0.45, 0.04), Color(0.27, 0.32, 0.20), Vector3(0.0, 6.0, 0.0))
	_box(body, Vector3(0.42, 0.22, 0.26), Vector3(0.40, 0.44, 0.02), wood, Vector3(0.0, -5.0, 0.0))


# 医药台：后立木架挂布条 + 台面绷带卷（制作时会滚）+ 洗药盆与搅拌棒（来回搅）+ 剪刀 + 药草
func _build_medic(body: Node3D, ty: float, wood: Color, wood_dk: Color, wood_lt: Color, steel: Color, steel_dk: Color, rust: Color) -> void:
	# 后立挂架 + 两条挂着的消毒布条
	for px in [-0.62, 0.62]:
		_box(body, Vector3(0.08, 1.02, 0.08), Vector3(px, ty + 0.42, -0.38), wood_dk)
	_box(body, Vector3(1.36, 0.06, 0.08), Vector3(0.0, ty + 0.94, -0.38), wood)
	_box(body, Vector3(0.24, 0.52, 0.02), Vector3(-0.34, ty + 0.62, -0.34), Color(0.60, 0.58, 0.50), Vector3(0.0, 0.0, 2.0))
	_box(body, Vector3(0.22, 0.44, 0.02), Vector3(0.30, ty + 0.68, -0.34), Color(0.54, 0.52, 0.45), Vector3(0.0, 0.0, -2.0))
	# 洗药盆（浅圆盆）+ 里面的水
	_cyl(body, 0.21, 0.11, Vector3(0.36, ty + 0.125, 0.14), Color(0.44, 0.46, 0.44), Vector3.ZERO, -1.0, 0.4)
	_cyl(body, 0.185, 0.02, Vector3(0.36, ty + 0.175, 0.14), Color(0.32, 0.44, 0.42))
	# 搅拌棒（转轴在盆沿，制作时来回搅水）
	var st := Node3D.new()
	st.name = "StickPivot"
	st.position = Vector3(0.36, ty + 0.28, 0.14)
	body.add_child(st)
	_box(st, Vector3(0.035, 0.40, 0.035), Vector3(0.0, -0.14, 0.03), wood_lt, Vector3.ZERO)
	_anim["stick"] = st
	# 绷带卷（制作时会绕轴滚）+ 摊开的布头
	var roll := Node3D.new()
	roll.name = "RollPivot"
	roll.position = Vector3(-0.18, ty + 0.20, 0.22)
	roll.rotation_degrees = Vector3(0.0, 18.0, 90.0)
	body.add_child(roll)
	var rc := _cyl(roll, 0.085, 0.22, Vector3.ZERO, Color(0.62, 0.59, 0.51))
	_cyl(roll, 0.03, 0.235, Vector3.ZERO, wood_dk)
	_anim["roll"] = roll
	_box(body, Vector3(0.30, 0.02, 0.12), Vector3(-0.02, ty + 0.095, 0.30), Color(0.60, 0.58, 0.50), Vector3(0.0, -12.0, 0.0))
	# 剪刀（两片交叉刀身）+ 药草束
	_box(body, Vector3(0.24, 0.015, 0.03), Vector3(-0.50, ty + 0.095, 0.26), steel, Vector3(0.0, 20.0, 0.0), 0.85)
	_box(body, Vector3(0.24, 0.015, 0.03), Vector3(-0.48, ty + 0.095, 0.30), steel, Vector3(0.0, -16.0, 0.0), 0.85)
	for i in 3:
		_box(body, Vector3(0.05, 0.16, 0.04), Vector3(-0.58 + float(i) * 0.055, ty + 0.15, -0.18), Color(0.32, 0.44, 0.24), Vector3(0.16, float(i) * 20.0, float(i - 1) * 14.0))
	# 台下：麻袋 + 干净布匹叠
	_box(body, Vector3(0.50, 0.18, 0.36), Vector3(-0.36, 0.39, 0.04), Color(0.56, 0.54, 0.47), Vector3(0.0, 4.0, 0.0))
	_box(body, Vector3(0.46, 0.16, 0.34), Vector3(-0.36, 0.56, 0.05), Color(0.50, 0.48, 0.42), Vector3(0.0, -4.0, 0.0))
	_box(body, Vector3(0.40, 0.32, 0.30), Vector3(0.42, 0.48, 0.02), Color(0.52, 0.44, 0.30), Vector3(0.0, -7.0, 0.0))


# 修理台：钢台面 + 砂轮架（制作时砂轮飞转、火花四溅）+ 油壶 + 工具箱 + 扳手
func _build_repair(body: Node3D, ty: float, wood: Color, wood_dk: Color, wood_lt: Color, steel: Color, steel_dk: Color, rust: Color) -> void:
	_box(body, Vector3(0.10, 0.58, 0.10), Vector3(-0.50, ty + 0.35, -0.24), steel_dk, Vector3.ZERO, 0.7)
	var wheel := Node3D.new()
	wheel.name = "WheelPivot"
	wheel.position = Vector3(-0.50, ty + 0.66, -0.24)
	body.add_child(wheel)
	_cyl(wheel, 0.21, 0.075, Vector3.ZERO, Color(0.52, 0.50, 0.46), Vector3(0.0, 0.0, 90.0), -1.0, 0.2)
	_cyl(wheel, 0.06, 0.11, Vector3.ZERO, steel, Vector3(0.0, 0.0, 90.0), -1.0, 0.8)
	_box(wheel, Vector3(0.035, 0.04, 0.34), Vector3(0.0, 0.0, 0.0), steel_dk, Vector3.ZERO, 0.7)
	_anim["wheel"] = wheel
	_box(body, Vector3(0.05, 0.05, 0.28), Vector3(-0.36, ty + 0.70, -0.12), wood_dk, Vector3(-24.0, 0.0, 0.0))
	_sparks = _make_sparks(body, Vector3(-0.46, ty + 0.48, -0.10), Vector3(0.55, 0.5, 0.65))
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
