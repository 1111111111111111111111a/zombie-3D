extends Node3D
## v0.55 地面尸体：被啃烂的血腥尸体（去完好马甲、胸腹凹坑掏空腹腔+外露断肋骨+内脏+撕烂衣襟、瘫软横陈姿势）
## 地面大面积不规则血泊 + 拖曳血痕 + 放射状喷溅血点 + 碎肉骨渣；chest_world() 对齐胸腔烂洞中心供丧尸埋头/双手撕扯。

var body: Humanoid = null
var _chest_local := Vector3(0.0, 0.33, 0.27)
var _body_base_pos := Vector3.ZERO
var _jostle_t := -1.0
var _jostle_dir := Vector3.ZERO
var _rng := RandomNumberGenerator.new()

# 胸腔被啃开的凹坑参数（torso 局部坐标：+Y 朝头，-Z 为胸腔前表面朝外）
const PIT_CX := 0.0
const PIT_CY := 0.27
const PIT_RX := 0.165
const PIT_RY := 0.20
const PIT_DEPTH := 0.15
const CHEST_FRONT_Z := -0.18


func setup(cpos: Vector3, yaw_rad: float, seed_v: int = 0) -> void:
	_rng.seed = 9217 + seed_v * 131
	position = Vector3(cpos.x, 0.0, cpos.z)
	rotation.y = yaw_rad

	body = Humanoid.new()
	body.name = "Body"
	add_child(body)
	body.hide_backpack = true
	body.build("player")
	if body.weapon != null:
		body.weapon.visible = false

	# 摘去尸体上干净完整的战术马甲（否则盖在胸口外面，看起来像完好无损的 survivor）
	for ch in body.skin_rig.get_children():
		if "vest" in str(ch.name).to_lower():
			ch.visible = false

	# 尸体横陈：头歪向一侧（不是直挺挺脸朝天像睡着）、双臂瘫软外甩摊开、双腿松散微分
	var flip := 1.0 if (seed_v % 2 == 0) else -1.0
	var pose: Array = [
		0.04, 0.05 * flip, -0.05,
		0.26, 0.62 * flip, 0.38 * flip,
		0.06, 0.05, -0.56 - 0.08 * flip, 0.28,
		0.08, -0.05, 0.60 - 0.10 * flip, 0.36,
		0.03, -0.15, 0.06,
		-0.04, 0.20, 0.14,
		0.085, 0.0, 0.04 * flip, 0.02, 0.03, 0.0,
	]
	var q: Quaternion = body._lie_q(true, -0.16 + 0.05 * flip)
	body._zpose_apply(pose, q)
	body.set_process(false)
	body.set_physics_process(false)
	if body.skin_rig != null:
		body.skin_rig._process(0.0)
		body.skin_rig._process(0.0)

	# 刚体网格配平贴地（新增烂肉肋骨在配平之后挂到 torso 下，不参与贴地高度计算，也不影响原躯干网格）
	var boxes: Array = []
	_collect_boxes(body, boxes)
	var min_y := 0.0
	if boxes.size() > 0:
		min_y = (boxes[0] as AABB).position.y
		for b in boxes:
			min_y = minf(min_y, (b as AABB).position.y)
	body.position.y += (0.016 - min_y)
	body.position.z -= 0.96

	# 先给胸腔挖出凹坑，再把撕咬锚点设在血坑中心上方
	_carve_chest_cavity()
	var gore_root := Node3D.new()
	gore_root.name = "Gore"
	body.torso.add_child(gore_root)
	_build_cavity_gore(gore_root)
	_build_cloth_and_face_gore()
	_lay_arms_flat_on_ground()

	if body.torso != null:
		var cw := body.torso.to_global(Vector3(0.0, PIT_CY, -0.11))
		_chest_local = to_local(cw)

	_body_base_pos = body.position
	_build_blood_and_stains()
	_build_dropped_pack()


func chest_world() -> Vector3:
	return global_transform * _chest_local


func _collect_boxes(n: Node, out: Array) -> void:
	if n is MeshInstance3D and n.is_visible_in_tree():
		if not ("/SkinRig/" in str(n.get_path())) and not (body.weapon != null and body.weapon.is_ancestor_of(n)):
			var b: AABB = (global_transform.affine_inverse() * n.global_transform) * n.get_aabb()
			out.append(b)
	for c in n.get_children():
		_collect_boxes(c, out)


# ———————— 胸腔凹坑挖洞（直接改尸体自身 torso 普通网格顶点，新建独立 ArrayMesh 不影响活人主角） ————————
func _pit_rr(x: float, y: float) -> float:
	var u := (x - PIT_CX) / PIT_RX
	var w := (y - PIT_CY) / PIT_RY
	var r := sqrt(u * u + w * w)
	if r < 0.001:
		return 0.0
	var a := atan2(w, u)
	var wob := 1.0 + 0.13 * sin(a * 5.0 + 0.7) + 0.08 * sin(a * 9.0 + 2.1)
	return r / wob


func _pit_surf_z(x: float, y: float) -> float:
	var rr := clampf(_pit_rr(x, y), 0.0, 1.0)
	return CHEST_FRONT_Z + PIT_DEPTH * pow(maxf(0.0, 1.0 - rr * rr), 0.85)


func _carve_chest_cavity() -> void:
	for ch in body.torso.get_children():
		if not (ch is MeshInstance3D):
			continue
		var mi := ch as MeshInstance3D
		if not (mi.mesh is ArrayMesh):
			continue
		# 主躯干放样网格：在 torso 局部高度覆盖约 0.65m
		var la := mi.get_aabb()
		if la.size.y < 0.55 or la.size.y > 0.80:
			continue
		var am := mi.mesh as ArrayMesh
		var nm := ArrayMesh.new()
		for s in range(am.get_surface_count()):
			var arr := am.surface_get_arrays(s)
			var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			for i in range(vs.size()):
				var v := vs[i]
				if v.z < -0.05:
					var rr := _pit_rr(v.x, v.y)
					if rr < 1.0:
						# 向内压陷（z 从 -0.18 推到 -0.03），并在边缘加一点撕扯不齐的起伏
						v.z += PIT_DEPTH * pow(maxf(0.0, 1.0 - rr * rr), 0.85)
						vs[i] = v
			arr[Mesh.ARRAY_VERTEX] = vs
			arr[Mesh.ARRAY_NORMAL] = _calc_normals(vs, arr[Mesh.ARRAY_INDEX])
			nm.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			var mat := mi.get_active_material(s)
			if mat != null:
				nm.surface_set_material(s, mat)
		mi.mesh = nm


# 双臂贴地数值解：让手掌心落在身体两侧地面附近（body 局部 y≈0.075），不再悬空举手像木偶
func _lay_arms_flat_on_ground() -> void:
	var cz := _chest_local.z if _chest_local != Vector3.ZERO else 0.28
	# 先暂用 torso 估计胸口 z（_chest_local 此时尚未赋值）
	cz = to_local(body.torso.to_global(Vector3(0.0, PIT_CY, 0.0))).z
	_solve_arm_ground(true, Vector3(-0.56, 0.072, cz - 0.10))
	_solve_arm_ground(false, Vector3(0.58, 0.072, cz - 0.16))


func _palm_body_pos(fore: Node3D, palm_l: Vector3) -> Vector3:
	return body.to_local(fore.to_global(palm_l))


func _solve_arm_ground(is_left: bool, target: Vector3) -> void:
	var arm: Node3D = body.arm_l if is_left else body.arm_r
	var fore: Node3D = body.fore_l if is_left else body.fore_r
	var palm_local := Vector3(0.0, -0.29, -0.02)
	var cur_ax: float = arm.rotation.x
	var cur_az: float = arm.rotation.z
	var cur_fx: float = fore.rotation.x
	var best_err := 999.0
	for step_sz in [0.20, 0.09, 0.04, 0.015]:
		var improved := true
		var guard := 0
		while improved and guard < 8:
			improved = false
			guard += 1
			for da in [-1.0, 0.0, 1.0]:
				for dz in [-1.0, 0.0, 1.0]:
					for df in [-1.0, 0.0, 1.0]:
						if da == 0.0 and dz == 0.0 and df == 0.0:
							continue
						var nax: float = cur_ax + da * float(step_sz)
						var naz: float = cur_az + dz * float(step_sz)
						var nfx: float = clampf(cur_fx + df * float(step_sz), -0.1, 1.2)
						arm.rotation = Vector3(nax, 0.0, naz)
						fore.rotation = Vector3(nfx, 0.0, 0.0)
						var err := _palm_body_pos(fore, palm_local).distance_squared_to(target)
						if err < best_err - 0.00001:
							best_err = err
							cur_ax = nax
							cur_az = naz
							cur_fx = nfx
							improved = true
		arm.rotation = Vector3(cur_ax, 0.0, cur_az)
		fore.rotation = Vector3(cur_fx, 0.0, 0.0)


func _calc_normals(vs: PackedVector3Array, idx: Variant) -> PackedVector3Array:
	var ns := PackedVector3Array()
	ns.resize(vs.size())
	var count := (idx as PackedInt32Array).size() if idx != null and (idx is PackedInt32Array) else vs.size()
	for t in range(0, count - 2, 3):
		var i0 := int(idx[t]) if idx != null and idx is PackedInt32Array else t
		var i1 := int(idx[t + 1]) if idx != null and idx is PackedInt32Array else t + 1
		var i2 := int(idx[t + 2]) if idx != null and idx is PackedInt32Array else t + 2
		var n := (vs[i1] - vs[i0]).cross(vs[i2] - vs[i0])
		ns[i0] += n
		ns[i1] += n
		ns[i2] += n
	for i in range(ns.size()):
		ns[i] = ns[i].normalized() if ns[i].length() > 0.00001 else Vector3(0, 0, -1)
	return ns


# ———————— 凹坑里的血肉内脏、外露断肋骨、撕烂衣襟（全部挂在 torso 局部，随尸体拉扯一起抖动） ————————
func _build_cavity_gore(gore: Node3D) -> void:
	var blood_deep := _gloss_mat(Color(0.29, 0.015, 0.022), 0.22)
	var blood_wet := _gloss_mat(Color(0.46, 0.035, 0.045), 0.16)
	var meat_dark := _gloss_mat(Color(0.33, 0.03, 0.04), 0.25)
	var meat_red := _gloss_mat(Color(0.52, 0.06, 0.07), 0.20)
	var meat_brown := _gloss_mat(Color(0.25, 0.04, 0.035), 0.30)
	var bone_mat := _std_mat(Color(0.68, 0.61, 0.49))
	bone_mat.roughness = 0.72

	# 1) 贴坑底的暗红血肉衬底（凹面三角扇，略凸出凹坑布面避免穿插）
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n_seg := 28
	var ring: Array = []
	for i in range(n_seg):
		var a := TAU * float(i) / float(n_seg)
		var wob := 1.0 + 0.10 * sin(a * 5.0 + 0.7) + 0.06 * sin(a * 9.0)
		ring.append(Vector2(cos(a) * PIT_RX * 0.97 * wob + PIT_CX, sin(a) * PIT_RY * 0.97 * wob + PIT_CY))
	var center_l := Vector3(PIT_CX, PIT_CY, _pit_surf_z(PIT_CX, PIT_CY) - 0.012)
	for i in range(n_seg):
		var p1: Vector2 = ring[i]
		var p2: Vector2 = ring[(i + 1) % n_seg]
		# 三顶点法线朝 -Z（朝天空）
		var v0 := Vector3(p1.x, p1.y, _pit_surf_z(p1.x, p1.y) - 0.012)
		var v2 := Vector3(p2.x, p2.y, _pit_surf_z(p2.x, p2.y) - 0.012)
		_add_tri(st, center_l, v2, v0)
	st.generate_normals()
	var liner := MeshInstance3D.new()
	liner.mesh = st.commit()
	var lm := blood_deep.duplicate() as StandardMaterial3D
	lm.cull_mode = BaseMaterial3D.CULL_DISABLED
	liner.material_override = lm
	liner.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gore.add_child(liner)

	# 2) 血坑内鲜红血丝/血泊高光湿面（几块亮一点的不规则血块）
	for k in range(4):
		var lx := _rng.randf_range(-0.07, 0.07)
		var ly := PIT_CY + _rng.randf_range(-0.11, 0.10)
		_ellipsoid(gore, Vector3(lx, ly, _pit_surf_z(lx, ly) - 0.022), Vector3(0.055, 0.045, 0.018), blood_wet, _rng.randf() * PI)

	# 3) 内脏肠团块（在肋骨下方的血坑里露出暗红/酱红色脏器）
	var organ_specs := [
		[-0.045, 0.17, 0.048, 0.040], [0.042, 0.175, 0.052, 0.042], [0.0, 0.21, 0.058, 0.038],
		[-0.055, 0.26, 0.046, 0.040], [0.052, 0.265, 0.050, 0.042], [-0.02, 0.31, 0.052, 0.042],
		[0.045, 0.34, 0.042, 0.036], [-0.04, 0.37, 0.045, 0.036], [0.0, 0.38, 0.040, 0.034],
	]
	var o_mats := [meat_dark, meat_red, meat_brown]
	for i in range(organ_specs.size()):
		var o: Array = organ_specs[i]
		var ox := float(o[0])
		var oy := float(o[1])
		_ellipsoid(gore, Vector3(ox, oy, _pit_surf_z(ox, oy) - 0.032), Vector3(float(o[2]), float(o[3]), 0.028), o_mats[i % 3], _rng.randf() * PI)

	# 4) 4 根弧形外露肋骨（弧拱横跨血坑上方；第 2、4 根有被啃断的缺口，断口染血）
	var rib_ys := [0.16, 0.228, 0.296, 0.362]
	for ri in range(rib_ys.size()):
		var yr := float(rib_ys[ri])
		var pts: Array = []
		var n_sub := 7
		for j in range(n_sub + 1):
			var t := float(j) / float(n_sub)
			var x := lerpf(-0.118, 0.118, t)
			var y := yr - 0.022 * absf(2.0 * t - 1.0)
			var z_edge := _pit_surf_z(x, y) - 0.018
			var z := lerpf(z_edge, -0.118, sin(PI * t))
			pts.append(Vector3(x, y, z))
		for j in range(n_sub):
			# 被啃断缺口：跳过某些骨段
			if (ri == 1 and (j == 3 or j == 4)) or (ri == 3 and j == 2) or (ri == 2 and j == 0):
				# 断端染血点
				_ellipsoid(gore, pts[j], Vector3(0.014, 0.014, 0.014), blood_wet, 0.0)
				continue
			_cyl_between(gore, pts[j], pts[j + 1], 0.0135, bone_mat)

	# 5) 中央脊椎骨节（半埋在血污里，露出一排惨白骨块）
	for k in range(5):
		var vy := 0.16 + float(k) * 0.055
		var vz := _pit_surf_z(0.005, vy) - 0.024
		_box_on(gore, Vector3(0.03, 0.034, 0.024), Vector3(0.005, vy, vz), bone_mat, Vector3(0.0, 0.2 * sin(k), 0.1))

	# 6) 沿凹坑外沿一圈碎肉凸起边 + 撕烂染血衣襟布片（打破规则的椭圆轮廓，像衣服皮肉被撕扯开）
	for i in range(16):
		var a := TAU * float(i) / 16.0 + 0.08
		var wob := 1.0 + 0.12 * sin(a * 5.0 + 0.7) + 0.08 * sin(a * 9.0 + 2.1)
		var rx_e := PIT_CX + cos(a) * PIT_RX * wob
		var ry_e := PIT_CY + sin(a) * PIT_RY * wob
		var rz_e := _pit_surf_z(rx_e, ry_e) - 0.012
		# 边缘碎肉血块
		_ellipsoid(gore, Vector3(rx_e, ry_e, rz_e), Vector3(0.026 + 0.01 * (i % 2), 0.022, 0.018), o_mats[i % 3], a)

	# 撕烂衣服布片（三角楔形布片，血浸染色的衣料色，正反两面都可见）
	var cloth_st := SurfaceTool.new()
	cloth_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var cloth_cols := [Color(0.30, 0.11, 0.11), Color(0.38, 0.23, 0.21), Color(0.27, 0.25, 0.22), Color(0.22, 0.06, 0.07)]
	for i in range(14):
		var a0 := TAU * float(i) / 14.0 + 0.05
		var a1 := a0 + 0.24
		var am := (a0 + a1) * 0.5
		var wob := 1.06 + 0.10 * sin(am * 5.0 + 0.7) + 0.06 * sin(am * 9.0 + 2.1)
		var p0 := Vector3(cos(a0) * PIT_RX * wob, PIT_CY + sin(a0) * PIT_RY * wob, CHEST_FRONT_Z + 0.008)
		var p1 := Vector3(cos(a1) * PIT_RX * wob, PIT_CY + sin(a1) * PIT_RY * wob, CHEST_FRONT_Z + 0.008)
		# 布片尖端有的向外搭在胸口上，有的向内翻进血坑
		var reach := 1.0 if i % 3 != 0 else 0.65
		var dir_out := Vector3(cos(am), sin(am), 0.0).normalized()
		var tip := (p0 + p1) * 0.5 + dir_out * (0.035 * reach)
		tip.z = CHEST_FRONT_Z - 0.022 if reach > 0.9 else -0.135
		var cc: Color = cloth_cols[i % cloth_cols.size()]
		cloth_st.set_color(cc)
		_add_tri(cloth_st, p0, p1, tip)
		cloth_st.set_color(cc.darkened(0.25))
		_add_tri(cloth_st, p1, p0, tip)
	cloth_st.generate_normals()
	var flaps := MeshInstance3D.new()
	flaps.mesh = cloth_st.commit()
	var fmat := StandardMaterial3D.new()
	fmat.vertex_color_use_as_albedo = true
	fmat.roughness = 0.92
	fmat.cull_mode = BaseMaterial3D.CULL_DISABLED
	flaps.material_override = fmat
	flaps.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gore.add_child(flaps)


# 失血青灰死人面色 + 嘴角血痕（只处理尸体自身实例的头部材质，不动活人主角）
func _build_cloth_and_face_gore() -> void:
	_tint_dead_head(body.head)


# 脸部用 ShaderMaterial（uniform base_color）：复制材质给尸体换成失血青灰肤色，绝不影响活人主角
func _tint_dead_head(n: Node) -> void:
	if n is MeshInstance3D:
		var mi := n as MeshInstance3D
		# 节点级 material_override 优先级最高，直接改它
		var mo := mi.material_override
		if mo is ShaderMaterial and mo.get_shader_parameter("base_color") != null:
			var dm := mo.duplicate() as ShaderMaterial
			dm.set_shader_parameter("base_color", Color(0.40, 0.35, 0.33))
			mi.material_override = dm
		elif mo is StandardMaterial3D and mo.albedo_color.v > 0.7 and not mo.vertex_color_use_as_albedo:
			var dm2 := mo.duplicate() as StandardMaterial3D
			dm2.albedo_color = Color(mo.albedo_color.r * 0.6, mo.albedo_color.g * 0.58, mo.albedo_color.b * 0.58, mo.albedo_color.a)
			mi.material_override = dm2
	for ch in n.get_children():
		_tint_dead_head(ch)


func _add_tri(st: SurfaceTool, a: Vector3, b: Vector3, c: Vector3) -> void:
	st.add_vertex(a)
	st.add_vertex(b)
	st.add_vertex(c)


func _ellipsoid(parent: Node3D, pos: Vector3, rad: Vector3, mat: Material, rot_y: float = 0.0) -> void:
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 10
	sm.rings = 6
	var mi := MeshInstance3D.new()
	mi.mesh = sm
	mi.scale = rad
	mi.position = pos
	mi.rotation = Vector3(0.0, rot_y, 0.25 * sin(rot_y))
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _box_on(parent: Node3D, sz: Vector3, pos: Vector3, mat: Material, rot: Vector3) -> void:
	var bm := BoxMesh.new()
	bm.size = sz
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.position = pos
	mi.rotation = rot
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _cyl_between(parent: Node3D, a: Vector3, b: Vector3, r: float, mat: Material) -> void:
	var d := b - a
	var len_v := d.length()
	if len_v < 0.001:
		return
	var cm := CylinderMesh.new()
	cm.top_radius = r
	cm.bottom_radius = r
	cm.height = len_v
	cm.radial_segments = 8
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.position = (a + b) * 0.5
	# 圆柱默认沿 Y，旋转到 d 方向
	var y_ax := Vector3(0, 1, 0)
	var dir_v := d.normalized()
	var axis := y_ax.cross(dir_v)
	if axis.length() > 0.001:
		mi.basis = Basis(axis.normalized(), y_ax.angle_to(dir_v))
	else:
		mi.basis = Basis.IDENTITY
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _gloss_mat(col: Color, rough: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	return m


# ———————— 地面血渍：不规则大片血泊 + 卫星血滩 + 拖曳血痕 + 50+ 喷溅血点 + 地面碎肉骨渣 ————————
func _add_blob_tri(cx: float, cz: float, rx: float, rz: float, y: float, rot_y: float, col: Color, verts_out: Array = []) -> void:
	# 极坐标傅里叶平滑半径曲线：40 个角度直接采样，处处平滑无尖角，像液体血泊自然边缘
	var ph1 := _rng.randf() * TAU
	var ph2 := _rng.randf() * TAU
	var cr := cos(rot_y)
	var sr := sin(rot_y)
	var pts: Array = []
	var n_samp := 40
	for k in range(n_samp):
		var a := TAU * float(k) / float(n_samp)
		var wob := 1.0 + 0.17 * sin(2.0 * a + ph1) + 0.11 * cos(3.0 * a + ph2) + 0.05 * sin(5.0 * a + ph1)
		var lx := cos(a) * rx * wob
		var lz := sin(a) * rz * wob
		pts.append(Vector3(cx + lx * cr - lz * sr, y, cz + lx * sr + lz * cr))
	var cpos := Vector3(cx, y, cz)
	for i in range(n_samp):
		verts_out.append([cpos, col])
		verts_out.append([pts[i], col])
		verts_out.append([pts[(i + 1) % n_samp], col])


func _build_merged_tris(parent: Node3D, items: Array, rough: float, spec: float = 0.5) -> void:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for it in items:
		st.set_color(it[1] as Color)
		st.add_vertex(it[0] as Vector3)
	st.generate_normals()
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.roughness = rough
	m.metallic_specular = spec
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)


func _build_blood_and_stains() -> void:
	var items: Array = []
	var cz := _chest_local.z - 0.06
	# 颜色分层：暗底血泊、主血泊鲜红、湿润亮血边（俯视角清晰可见但不荧光）
	var c_dark := Color(0.22, 0.014, 0.020)
	var c_pool := Color(0.31, 0.019, 0.027)
	var c_bright := Color(0.39, 0.025, 0.034)
	var c_splat := Color(0.33, 0.020, 0.028)
	var yy := 0.011

	# 1) 主血泊大片铺开（左右都明显漫出身体轮廓，不藏死在身体底下）
	var base_blobs := [
		[0.0, cz, 0.82, 0.80, 0.0, c_dark],
		[0.42, cz + 0.10, 0.46, 0.44, 0.4, c_dark],
		[-0.44, cz - 0.12, 0.48, 0.42, -0.5, c_dark],
		[0.08, cz + 0.44, 0.40, 0.34, 0.2, c_dark],      # 头颈下血滩
		[-0.10, cz - 0.52, 0.38, 0.28, -0.3, c_dark],    # 腰腹向腿侧血渍
	]
	for b in base_blobs:
		yy += 0.0015
		_add_blob_tri(float(b[0]), float(b[1]), float(b[2]), float(b[3]), yy, float(b[4]), b[5], items)

	# 中层鲜红血泊与血光面
	var mid_blobs := [
		[0.06, cz + 0.06, 0.62, 0.58, 0.3, c_pool],
		[0.48, cz + 0.22, 0.28, 0.26, 0.7, c_pool],
		[-0.52, cz + 0.05, 0.30, 0.25, -0.4, c_pool],
		[0.10, cz + 0.52, 0.24, 0.22, 0.1, c_pool],
		[0.30, cz - 0.28, 0.30, 0.20, -0.6, c_bright],
		[-0.34, cz - 0.20, 0.26, 0.22, 0.5, c_bright],
	]
	for b in mid_blobs:
		yy += 0.0015
		_add_blob_tri(float(b[0]), float(b[1]), float(b[2]), float(b[3]), yy, float(b[4]), b[5], items)

	# 2) 周围卫星血滩（圆润小血泊）+ 3 道同向的地面拖曳血痕（顺着身体侧向拖走留下的宽抹痕，不交叉乱飞）
	for i in range(9):
		var a := TAU * float(i) / 9.0 + _rng.randf_range(-0.18, 0.18)
		var dist := _rng.randf_range(0.85, 1.18)
		var sx := cos(a) * dist
		var sz := cz + sin(a) * dist * 0.85
		yy += 0.0012
		_add_blob_tri(sx, sz, _rng.randf_range(0.10, 0.18), _rng.randf_range(0.08, 0.14), yy, _rng.randf() * PI, c_pool if i % 2 == 0 else c_dark, items)
	# 拖曳抹痕：同一侧（右侧）往外拖出的几道宽血印
	var smear_dir := Vector2(1.0, -0.32).normalized()
	var smear_ang := atan2(smear_dir.y, smear_dir.x)
	for k in range(2):
		var off := Vector2(-smear_dir.y, smear_dir.x) * (float(k) - 0.5) * 0.20
		var c0 := Vector2(0.42, cz) + off
		var c1 := c0 + smear_dir * (0.78 + 0.10 * k)
		yy += 0.0012
		_add_blob_tri((c0.x + c1.x) * 0.5, (c0.y + c1.y) * 0.5, 0.46, 0.10 - 0.02 * k, yy, smear_ang, c_pool if k == 0 else c_bright, items)

	# 3) 50+ 放射状喷溅血点（小血滴散布在血泊外 0.5~1.4m 草地，俯视角一眼看出喷溅血迹）
	for i in range(56):
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(0.62, 1.48)
		var sx := cos(a) * r
		var sz := cz + sin(a) * r * 0.92
		var rad := _rng.randf_range(0.018, 0.055)
		if i % 9 == 0:
			rad = _rng.randf_range(0.07, 0.10)   # 偶尔几滴大血点
		yy += 0.0009
		_add_blob_tri(sx, sz, rad, rad * _rng.randf_range(0.8, 1.3), yy, _rng.randf() * PI, c_splat if i % 3 != 0 else c_bright, items)

	_build_merged_tris(self, items, 0.26, 0.55)

	# 4) 地面碎肉块与断骨渣（散落在血泊边缘，像从尸体上撕下来掉在地上的）
	var scrap_mats := [_gloss_mat(Color(0.34, 0.025, 0.032), 0.25), _gloss_mat(Color(0.46, 0.04, 0.05), 0.22), _gloss_mat(Color(0.25, 0.02, 0.028), 0.32)]
	var bone_m := _std_mat(Color(0.77, 0.71, 0.58))
	for i in range(10):
		var a := _rng.randf() * TAU
		var r := _rng.randf_range(0.48, 0.95)
		var p := Vector3(cos(a) * r, 0.016, cz + sin(a) * r)
		_ellipsoid(self, p, Vector3(_rng.randf_range(0.022, 0.04), 0.016, _rng.randf_range(0.024, 0.042)), scrap_mats[i % 3], _rng.randf() * PI)
		if i % 3 == 0:
			_box_on(self, Vector3(0.062, 0.016, 0.018), p + Vector3(0.06, 0.001, 0.03), bone_m, Vector3(0.0, _rng.randf() * PI, 0.0))


func _build_dropped_pack() -> void:
	# 掉在尸体旁边草地上的背包（移到血泊更外侧一点，不被血渍完全盖住）
	var root_p := Node3D.new()
	add_child(root_p)
	root_p.position = Vector3(-0.88, 0.11, _chest_local.z - 0.48)
	root_p.rotation = Vector3(0.18, 0.55, 0.28)
	var pack_c := Color(0.32, 0.29, 0.21)
	var dark_c := Color(0.23, 0.20, 0.15)
	_box_prop(root_p, Vector3(0.30, 0.18, 0.36), Vector3.ZERO, pack_c)
	_box_prop(root_p, Vector3(0.32, 0.05, 0.37), Vector3(0.0, 0.10, -0.01), dark_c)
	_box_prop(root_p, Vector3(0.045, 0.035, 0.37), Vector3(-0.09, 0.11, 0.0), dark_c)
	_box_prop(root_p, Vector3(0.045, 0.035, 0.37), Vector3(0.09, 0.11, 0.0), dark_c)


func _box_prop(parent: Node3D, sz: Vector3, pos: Vector3, col: Color) -> void:
	var bm := BoxMesh.new()
	bm.size = sz
	var mi := MeshInstance3D.new()
	mi.mesh = bm
	mi.position = pos
	mi.material_override = _std_mat(col)
	parent.add_child(mi)


func _std_mat(col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.88
	return m

# 被撕咬/扯肉时尸体轻微被扯动一下（阻尼回弹 0.3s 归位，血泊留在地面不动）
func jostle(strength: float = 1.0, from_dir: Vector3 = Vector3.ZERO) -> void:
	if body == null:
		return
	_jostle_t = 0.0
	_jostle_dir = Vector3(from_dir.x, 0.0, from_dir.z).limit_length(1.0)


func _process(delta: float) -> void:
	if body == null:
		return
	if _jostle_t >= 0.0:
		_jostle_t += delta
		if _jostle_t > 0.32:
			_jostle_t = -1.0
			body.position = _body_base_pos
			body.rotation.y = 0.0
			return
		var u := _jostle_t / 0.32
		var osc := sin(u * PI * 3.0) * exp(-u * 3.5)
		body.position = _body_base_pos + _jostle_dir * (0.018 * osc)
		body.rotation.y = 0.028 * osc
