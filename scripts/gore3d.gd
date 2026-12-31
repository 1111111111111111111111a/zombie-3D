class_name Gore3D
extends RefCounted
## v0.57 命中爆浆 / 断肢 / 飞头 / 子弹穿身 特效工具集（《废土孤影》zombie-3D）。
## 全部为即时生成的程序化低模 + 粒子：伤口叠片（斜劈血口 / 弹孔 / 断口血桩）、地面血泊与喷溅、
## 断肢与飞头刚体（GoreGib3D）、碎肉骨渣脑浆块。材质会登记进 model.mats（或 gib._mats）随死亡淡出。

const COL_POOL_DARK := Color(0.20, 0.013, 0.019)
const COL_POOL := Color(0.30, 0.018, 0.026)
const COL_POOL_BRIGHT := Color(0.40, 0.024, 0.032)
const COL_SPLAT := Color(0.33, 0.020, 0.028)
const COL_WOUND_LIP := Color(0.26, 0.018, 0.024)
const COL_WOUND_FLESH := Color(0.50, 0.036, 0.046)
const COL_WOUND_DEEP := Color(0.055, 0.006, 0.009)
const COL_BONE := Color(0.82, 0.76, 0.60)
const COL_BONE_DARK := Color(0.58, 0.52, 0.40)
const COL_BRAIN := Color(0.68, 0.44, 0.44)
const COL_FLESH_CHUNK := Color(0.42, 0.07, 0.075)

static var _rng := RandomNumberGenerator.new()
static var _seed_init := false


static func _rng_ready() -> RandomNumberGenerator:
	if not _seed_init:
		_seed_init = true
		_rng.randomize()
	return _rng


static func _decal_mat(col: Color, rough: float = 0.36) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic_specular = 0.55
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


# —— 贴片网格：XY 平面上的椭圆/圆形薄片，中心沿 +Z 拱起（dome>0 鼓，dome<0 凹成洞） ——
static func _lens_mesh(rx: float, ry: float, dome: float, segs: int = 16, wob: float = 0.16) -> ArrayMesh:
	var r := _rng_ready()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ph1: float = r.randf() * TAU
	var ph2: float = r.randf() * TAU
	var pts: Array = []
	for i in segs:
		var a: float = TAU * float(i) / float(segs)
		var w: float = 1.0 + wob * sin(2.0 * a + ph1) + wob * 0.55 * cos(3.0 * a + ph2)
		pts.append(Vector3(cos(a) * rx * w, sin(a) * ry * w, 0.0))
	var c := Vector3(0.0, 0.0, dome)
	for i in segs:
		var p0: Vector3 = pts[i]
		var p1: Vector3 = pts[(i + 1) % segs]
		st.set_normal(Vector3(0.0, 0.0, 1.0))
		st.add_vertex(c)
		st.set_normal(Vector3(0.0, 0.0, 1.0))
		st.add_vertex(p0)
		st.set_normal(Vector3(0.0, 0.0, 1.0))
		st.add_vertex(p1)
	return st.commit()


# 贴片局部坐标：X=宽、Y=长（沿切线）、Z=法线朝外
static func _basis_from_normal(normal: Vector3, tangent: Vector3) -> Basis:
	var z := normal.normalized() if normal.length() > 0.0001 else Vector3.UP
	var t := tangent - z * tangent.dot(z)
	if t.length() < 0.0001:
		t = Vector3.RIGHT - z * Vector3.RIGHT.dot(z)
		if t.length() < 0.0001:
			t = Vector3.FORWARD - z * Vector3.FORWARD.dot(z)
	var y := t.normalized()
	var x := y.cross(z).normalized()
	y = z.cross(x).normalized()
	return Basis(x, y, z)


static func _add_decal(part: Node3D, mats: Array, pos: Vector3, basis: Basis, mesh: Mesh, col: Color, rough: float = 0.36) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	var mat := _decal_mat(col, rough)
	mi.material_override = mat
	mi.transform = Transform3D(basis, pos)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	part.add_child(mi)
	if mats != null:
		mats.append(mat)
	return mi


# —— 伤口贴片 ——
# kind = "gash"（斜劈/砸伤长血口）：暗红翻边 → 亮血肉 → 深缝；"hole"（弹孔/贯穿洞）：撕裂边 → 黑洞
static func add_wound(part: Node3D, mats: Array, pos: Vector3, normal: Vector3, tangent: Vector3, length: float, width: float, kind: String = "gash") -> void:
	if part == null or not is_instance_valid(part):
		return
	var bas := _basis_from_normal(normal, tangent)
	var n := bas.z
	if kind == "hole":
		_add_decal(part, mats, pos + n * 0.0015, bas, _lens_mesh(width * 0.70, length * 0.70, 0.004, 14, 0.30), COL_WOUND_LIP, 0.42)
		_add_decal(part, mats, pos + n * 0.004, bas, _lens_mesh(width * 0.60, length * 0.60, 0.002, 14, 0.24), COL_WOUND_FLESH, 0.30)
		_add_decal(part, mats, pos + n * 0.006, bas, _lens_mesh(width * 0.36, length * 0.36, -0.010, 12, 0.18), COL_WOUND_DEEP, 0.55)
		# 撕裂甩出来的几点血
		var r := _rng_ready()
		for i in 2:
			var ang: float = r.randf() * TAU
			var d: float = width * r.randf_range(0.95, 1.5)
			_add_decal(part, mats, pos + bas.x * cos(ang) * d + bas.y * sin(ang) * d + n * 0.001, bas, _lens_mesh(width * 0.16, width * 0.22, 0.003, 7, 0.2), COL_WOUND_FLESH, 0.34)
		return
	# 斜劈/钝击长血口
	_add_decal(part, mats, pos + n * 0.0012, bas, _lens_mesh(width * 0.78, length * 0.50, 0.004, 16, 0.22), COL_WOUND_LIP, 0.44)
	_add_decal(part, mats, pos + n * 0.0035, bas, _lens_mesh(width * 0.52, length * 0.44, 0.005, 16, 0.20), COL_WOUND_FLESH, 0.30)
	_add_decal(part, mats, pos + n * 0.006, bas, _lens_mesh(width * 0.20, length * 0.40, 0.004, 14, 0.16), COL_WOUND_DEEP, 0.60)
	var r2 := _rng_ready()
	for i in 3:
		var off := bas.x * r2.randf_range(-width * 0.9, width * 0.9) + bas.y * r2.randf_range(-length * 0.46, length * 0.46)
		_add_decal(part, mats, pos + off + n * 0.001, bas, _lens_mesh(width * 0.14, width * 0.2, 0.003, 7, 0.2), COL_WOUND_FLESH, 0.34)


# —— 断口血桩（脖子断口 / 断臂肩口）：外圈烂肉 + 亮血芯 + 伸出的白骨茬 ——
static func add_stump(part: Node3D, mats: Array, pos: Vector3, normal: Vector3, radius: float, bone_stub: bool = true) -> void:
	if part == null or not is_instance_valid(part):
		return
	var bas := _basis_from_normal(normal, Vector3.FORWARD if absf(normal.normalized().y) > 0.7 else Vector3.UP)
	var n := bas.z
	_add_decal(part, mats, pos + n * 0.004, bas, _lens_mesh(radius * 1.0, radius * 1.0, radius * 0.55, 16, 0.24), COL_WOUND_LIP, 0.42)
	_add_decal(part, mats, pos + n * (0.004 + radius * 0.25), bas, _lens_mesh(radius * 0.74, radius * 0.74, radius * 0.42, 14, 0.26), COL_WOUND_FLESH, 0.28)
	_add_decal(part, mats, pos + n * (0.004 + radius * 0.55), bas, _lens_mesh(radius * 0.40, radius * 0.40, radius * 0.24, 12, 0.22), COL_WOUND_DEEP, 0.5)
	if bone_stub:
		var mi := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = radius * 0.15
		cm.bottom_radius = radius * 0.20
		cm.height = radius * 1.05
		cm.radial_segments = 7
		cm.rings = 1
		mi.mesh = cm
		var bm := _decal_mat(COL_BONE, 0.6)
		mi.material_override = bm
		var bs := _basis_from_normal(n, bas.x)
		# 圆柱默认沿 Y 轴：转到法线方向
		mi.transform = Transform3D(Basis(bs.x, bs.z, -bs.y), pos + n * (radius * 0.35))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		part.add_child(mi)
		if mats != null:
			mats.append(bm)


# —— 椭球表面落点（局部坐标）：从 part 中心 center（局部）沿世界方向 toward_world_dir 打到表面 ——
static func surface_point(part: Node3D, center: Vector3, radii: Vector3, toward_world_dir: Vector3, height_bias: float = 0.0) -> Dictionary:
	var inv: Basis = part.global_transform.basis.orthonormalized().inverse()
	var ld: Vector3 = inv * toward_world_dir
	if ld.length() < 0.0001:
		ld = Vector3(0.0, 0.0, -1.0)
	ld = ld.normalized()
	ld.y += height_bias
	var k: float = 1.0 / sqrt(pow(ld.x / radii.x, 2.0) + pow(ld.y / radii.y, 2.0) + pow(ld.z / radii.z, 2.0))
	var p: Vector3 = center + ld * k
	var n: Vector3 = Vector3(ld.x / (radii.x * radii.x), ld.y / (radii.y * radii.y), ld.z / (radii.z * radii.z)).normalized()
	return {"pos": p, "normal": n}


# 丧尸躯干放样轮廓表 [y, rx, rz, cz]（与 Humanoid._build_zombie 的 ModelKit.loft 截面一致）
const TORSO_PROFILE_WALKER := [
	[-0.02, 0.146, 0.102, 0.0],
	[0.10, 0.146, 0.102, -0.006],
	[0.21, 0.170, 0.114, -0.024],
	[0.32, 0.210, 0.132, -0.046],
	[0.40, 0.235, 0.150, -0.058],
	[0.465, 0.258, 0.168, -0.048],
	[0.525, 0.264, 0.170, -0.056],
	[0.568, 0.212, 0.148, -0.068],
	[0.612, 0.108, 0.086, -0.094],
	[0.640, 0.040, 0.032, -0.094],
]
const TORSO_PROFILE_BRUTE := [
	[-0.02, 0.245, 0.185, 0.0],
	[0.13, 0.305, 0.245, -0.030],
	[0.26, 0.335, 0.250, -0.035],
	[0.40, 0.375, 0.235, -0.050],
	[0.52, 0.415, 0.215, -0.075],
	[0.60, 0.250, 0.170, -0.085],
	[0.66, 0.150, 0.130, -0.090],
	[0.710, 0.040, 0.034, -0.090],
]


static func torso_profile_at(brute: bool, y: float) -> Vector3:
	var tbl: Array = TORSO_PROFILE_BRUTE if brute else TORSO_PROFILE_WALKER
	var y_min: float = float(tbl[0][0])
	var last: Array = tbl[tbl.size() - 1]
	var y_max: float = float(last[0])
	if y <= y_min:
		return Vector3(float(tbl[0][1]), float(tbl[0][2]), float(tbl[0][3]))
	if y >= y_max:
		return Vector3(float(last[1]), float(last[2]), float(last[3]))
	for i in tbl.size() - 1:
		var a: Array = tbl[i]
		var b: Array = tbl[i + 1]
		if y <= float(b[0]):
			var f: float = (y - float(a[0])) / maxf(float(b[0]) - float(a[0]), 0.0001)
			return Vector3(lerpf(float(a[1]), float(b[1]), f), lerpf(float(a[2]), float(b[2]), f), lerpf(float(a[3]), float(b[3]), f))
	return Vector3(float(last[1]), float(last[2]), float(last[3]))


# 躯干表面落点：沿世界方向从躯干内部射线步进打到放样曲面（贴合干瘪胸廓，贴片不埋进衣服里）
static func torso_hit_point(z, toward_world_dir: Vector3, height_bias: float = 0.0) -> Dictionary:
	var brute: bool = String(z.kind) == "brute"
	var torso: Node3D = z.model.torso
	var inv: Basis = torso.global_transform.basis.orthonormalized().inverse()
	var ld: Vector3 = inv * toward_world_dir
	if ld.length() < 0.0001:
		ld = Vector3(0.0, 0.0, -1.0)
	ld = ld.normalized()
	ld.y += height_bias
	ld = ld.normalized()
	var tbl: Array = TORSO_PROFILE_BRUTE if brute else TORSO_PROFILE_WALKER
	var y_min: float = float(tbl[0][0])
	var y_max: float = float(tbl[tbl.size() - 1][0])
	var c := Vector3(0.0, 0.30, -0.03)
	var hit := c
	var t := 0.02
	while t <= 0.62:
		var p: Vector3 = c + ld * t
		var e := 9.0
		if p.y >= y_min and p.y <= y_max:
			var prof: Vector3 = torso_profile_at(brute, p.y)
			e = pow(p.x / prof.x, 2.0) + pow((p.z - prof.z) / prof.y, 2.0)
		if e >= 1.0:
			var lo := maxf(t - 0.012, 0.0)
			var hi := t
			for i in 5:
				var mid: float = 0.5 * (lo + hi)
				var pm: Vector3 = c + ld * mid
				var em := 9.0
				if pm.y >= y_min and pm.y <= y_max:
					var pr: Vector3 = torso_profile_at(brute, pm.y)
					em = pow(pm.x / pr.x, 2.0) + pow((pm.z - pr.z) / pr.y, 2.0)
				if em >= 1.0:
					hi = mid
				else:
					lo = mid
			hit = c + ld * hi
			break
		hit = p
		t += 0.012
	var prof2: Vector3 = torso_profile_at(brute, hit.y)
	var n := Vector3(hit.x / (prof2.x * prof2.x), 0.0, (hit.z - prof2.z) / (prof2.y * prof2.y))
	if n.length() < 0.0001:
		n = Vector3(0.0, 0.0, -1.0)
	return {"pos": hit, "normal": n.normalized()}


static func pelvis_hit_point(z, toward_world_dir: Vector3) -> Dictionary:
	var w: float = 1.32 if String(z.kind) == "brute" else 1.0
	var center := Vector3(0.0, 0.0, 0.0)
	var radii := Vector3(0.195 * w, 0.11, 0.128 * w)
	return surface_point(z.model.pelvis, center, radii, toward_world_dir, 0.0)


static func head_hit_point(z, toward_world_dir: Vector3, height_bias: float = 0.0) -> Dictionary:
	var s: float = 0.94 if String(z.kind) == "brute" else 1.02
	var center := Vector3(0.0, 0.12, -0.01)
	var radii := Vector3(0.105 * s, 0.125 * s, 0.115 * s)
	return surface_point(z.model.head, center, radii, toward_world_dir, height_bias)


# —— 子弹分区：爆头（头球判定）/ 躯干 / 骨盆 / 腿 ——
# origin: 枪口世界坐标；dir: 子弹方向（单位向量）；dist: 到丧尸胸口中心的沿射线投影距离
static func classify_gun_hit(z, origin: Vector3, dir: Vector3, dist: float, head_r_mul: float = 1.0) -> Dictionary:
	var sf: float = float(z.scale_f)
	var p: Vector3 = origin + dir * maxf(dist, 0.0)
	var head: Node3D = z.model.head if z.model != null else null
	var head_ok: bool = head != null and head.visible and not bool(z.get("_gore_head_gone"))
	var zone := "torso"
	if head_ok:
		var head_c: Vector3 = head.to_global(Vector3(0.0, 0.11, 0.0))
		var to_h: Vector3 = head_c - origin
		var proj: float = to_h.dot(dir)
		if proj > 0.0:
			var perp: float = (to_h - dir * proj).length()
			# 头球半径按头颅+下颌/颈部上段算（俯视角 2.5D 里准星压住丧尸身体中上部即判爆头）
			if perp <= 0.30 * sf * head_r_mul:
				zone = "head"
	if zone == "torso":
		var ry: float = (p.y - z.global_position.y) / maxf(sf, 0.01)
		if ry < 0.52:
			zone = "legs"
		elif ry < 0.86:
			zone = "pelvis"
	return {"zone": zone, "point": p}


# —— 断肢 / 飞头刚体：克隆源部件网格为独立肉块，围绕 pivot_world 翻滚飞散 ——
static func make_gib_from_node(part: Node3D, parent: Node3D, vel: Vector3, spin: Vector3, radius: float, pivot_world: Vector3) -> GoreGib3D:
	if part == null or not is_instance_valid(part) or parent == null or not is_instance_valid(parent):
		return null
	var gib := GoreGib3D.new()
	parent.add_child(gib)
	gib.global_position = pivot_world
	gib.rotation = Vector3.ZERO
	gib.scale = Vector3.ONE
	var holder := Node3D.new()
	var rel_basis: Basis = gib.global_transform.basis.orthonormalized().inverse() * part.global_transform.basis
	var rel_pos: Vector3 = gib.to_local(part.global_position)
	holder.transform = Transform3D(rel_basis, rel_pos)
	gib.add_child(holder)
	_clone_meshes(part, holder, gib._mats)
	gib.vel = vel
	gib.spin = spin
	gib.radius = radius
	gib.max_life = 9.0
	gib.fade_dur = 1.8
	gib.trail_radius = radius * 0.42
	gib.trail_interval = 0.05
	gib.bleed = true
	return gib


static func _clone_meshes(src: Node, dst_parent: Node, mats: Array) -> void:
	for ch in src.get_children():
		if ch is MeshInstance3D:
			var mi := ch as MeshInstance3D
			var nm := MeshInstance3D.new()
			nm.mesh = mi.mesh
			var mo = mi.material_override
			if mo != null:
				var dm = mo.duplicate()
				nm.material_override = dm
				mats.append(dm)
			nm.transform = mi.transform
			nm.visible = mi.visible
			nm.cast_shadow = mi.cast_shadow
			dst_parent.add_child(nm)
		elif ch is Node3D:
			var nd := Node3D.new()
			nd.transform = (ch as Node3D).transform
			dst_parent.add_child(nd)
			_clone_meshes(ch, nd, mats)


# —— 碎肉块 / 骨渣 / 脑浆块 ——
static func make_chunk(parent: Node3D, pos: Vector3, vel: Vector3, size: float, col: Color, life: float = 4.0) -> GoreGib3D:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return null
	var r := _rng_ready()
	var gib := GoreGib3D.new()
	parent.add_child(gib)
	gib.global_position = pos
	var mi := MeshInstance3D.new()
	mi.mesh = FX3D.faceted_sphere(size, 5, 3, 0.34)
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = 0.42
	m.metallic_specular = 0.4
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	gib.add_child(mi)
	gib._mats.append(m)
	gib.vel = vel
	gib.spin = Vector3(r.randf_range(-9.0, 9.0), r.randf_range(-9.0, 9.0), r.randf_range(-9.0, 9.0))
	gib.radius = size * 0.62
	gib.max_life = life
	gib.fade_dur = 1.2
	gib.trail_radius = size * 0.42
	gib.trail_interval = 0.06
	gib.bleed = col.r > col.b + 0.10
	return gib


static func burst_head_chunks(parent: Node3D, pos: Vector3, dir: Vector3, sf: float, count: int) -> void:
	if parent == null or not is_instance_valid(parent):
		return
	var r := _rng_ready()
	var d: Vector3 = dir.normalized() if dir.length() > 0.001 else Vector3.FORWARD
	for i in count:
		var col := COL_BONE
		var sz: float = 0.050 * sf
		var mod_i: int = i % 3
		if mod_i == 0:
			col = COL_BRAIN
			sz = 0.044 * sf
		elif mod_i == 1:
			col = COL_FLESH_CHUNK
			sz = 0.038 * sf
		else:
			col = COL_BONE.lerp(COL_BONE_DARK, r.randf_range(0.0, 0.7))
			sz = 0.050 * sf * r.randf_range(0.8, 1.3)
		var v: Vector3 = d * r.randf_range(1.4, 3.8) + Vector3(r.randf_range(-2.4, 2.4), r.randf_range(1.6, 3.9), r.randf_range(-2.4, 2.4))
		var off := Vector3(r.randf_range(-0.06, 0.06), r.randf_range(-0.05, 0.09), r.randf_range(-0.06, 0.06))
		make_chunk(parent, pos + off, v, sz, col, 4.6)


# —— 血雾喷溅粒子（自带方向），big=true 为断头/断臂大喷 ——
static func blood_burst(parent: Node, pos: Vector3, dir: Vector3, power: float = 1.0, big: bool = false) -> void:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var p3 := parent as Node3D
	if p3 == null:
		return
	var d: Vector3 = dir.normalized() if dir.length() > 0.001 else Vector3.UP
	var spd: float = 4.2 * power * (1.35 if big else 1.0)
	var cnt: int = int(round(10.0 * (1.5 if big else 1.0)))
	FX3D.burst(p3, pos, Color(0.44, 0.032, 0.04), cnt, spd, 0.052 * (1.3 if big else 1.0), 0.44, -15.0, (d + Vector3(0.0, 0.45, 0.0)).normalized(), 62.0)
	FX3D.burst(p3, pos, Color(0.56, 0.045, 0.055), int(maxf(2.0, float(cnt) * 0.6)), spd * 0.85, 0.040, 0.32, -12.0, (d + Vector3(0.0, 0.30, 0.0)).normalized(), 58.0)
	FX3D.burst(p3, pos, Color(0.64, 0.11, 0.10), 5 if big else 3, 2.3 * power, 0.105, 0.22, -4.0, d, 75.0)


# —— 地面血泊 / 喷溅（不规则多边形合并网格，一段时间后淡出）——
static func _add_blob(st: SurfaceTool, cx: float, cz: float, rx: float, rz: float, col: Color, segs: int, y: float, rng: RandomNumberGenerator, wob: float) -> void:
	var p1: float = rng.randf() * TAU
	var p2: float = rng.randf() * TAU
	var pts: Array = []
	for i in segs:
		var a: float = TAU * float(i) / float(segs)
		var w: float = 1.0 + wob * sin(2.0 * a + p1) + wob * 0.55 * cos(3.0 * a + p2)
		pts.append(Vector3(cx + cos(a) * rx * w, y, cz + sin(a) * rz * w))
	for i in segs:
		var a0: Vector3 = pts[i]
		var a1: Vector3 = pts[(i + 1) % segs]
		st.set_normal(Vector3.UP)
		st.set_color(col)
		st.add_vertex(Vector3(cx, y, cz))
		st.set_normal(Vector3.UP)
		st.set_color(col)
		st.add_vertex(a0)
		st.set_normal(Vector3.UP)
		st.set_color(col)
		st.add_vertex(a1)


static func _splat_material() -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.albedo_color = Color(1.0, 1.0, 1.0, 1.0)
	mat.roughness = 0.26
	mat.metallic_specular = 0.55
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return mat


static func _schedule_fade(mi: MeshInstance3D, mat: StandardMaterial3D, delay: float, dur: float) -> void:
	var tw: Tween = mi.create_tween()
	tw.tween_interval(maxf(delay, 0.05))
	tw.tween_property(mat, "albedo_color:a", 0.0, dur)
	tw.tween_callback(mi.queue_free)


static func ground_splatter(parent: Node, pos: Vector3, radius: float, seed_v: int = 0, dir: Vector3 = Vector3.ZERO, spray_len: float = 0.0, fade_after: float = 24.0) -> Node3D:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return null
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_v * 7919 + 17
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var y0 := 0.012
	_add_blob(st, 0.0, 0.0, radius * 1.18, radius * 1.05, COL_POOL_DARK, 20, y0, rng, 0.26)
	_add_blob(st, radius * 0.08, -radius * 0.05, radius * 0.86, radius * 0.78, COL_POOL, 18, y0 + 0.0012, rng, 0.22)
	_add_blob(st, -radius * 0.04, radius * 0.04, radius * 0.55, radius * 0.50, COL_POOL_BRIGHT, 16, y0 + 0.0022, rng, 0.20)
	for i in 9:
		var a: float = rng.randf() * TAU
		var d: float = radius * rng.randf_range(1.02, 1.55)
		var r: float = radius * rng.randf_range(0.06, 0.18)
		_add_blob(st, cos(a) * d, sin(a) * d, r * rng.randf_range(0.9, 1.7), r, COL_POOL if i % 2 == 0 else COL_SPLAT, 9, y0 - 0.0006, rng, 0.30)
	for i in 26:
		var a2: float = rng.randf() * TAU
		var d2: float = radius * rng.randf_range(0.9, 2.0)
		var r2: float = radius * rng.randf_range(0.025, 0.075)
		_add_blob(st, cos(a2) * d2, sin(a2) * d2, r2 * rng.randf_range(1.0, 2.2), r2, COL_SPLAT, 6, y0 - 0.001, rng, 0.20)
	if dir.length() > 0.01 and spray_len > 0.05:
		var dn: Vector3 = Vector3(dir.x, 0.0, dir.z).normalized()
		var sd := Vector3(-dn.z, 0.0, dn.x)
		for i in 18:
			var tt: float = rng.randf()
			var dist: float = radius * 0.4 + spray_len * tt * tt
			var lat: float = rng.randf_range(-1.0, 1.0) * (0.12 + 0.5 * tt) * radius * 1.4
			var rr: float = radius * rng.randf_range(0.05, 0.16) * (1.15 - 0.55 * tt)
			var stretch: float = rng.randf_range(1.2, 2.8)
			_add_blob(st, dn.x * dist + sd.x * lat, dn.z * dist + sd.z * lat, rr * stretch, rr, COL_POOL if i % 3 != 0 else COL_POOL_BRIGHT, 8, y0 - 0.0008, rng, 0.25)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := _splat_material()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(pos.x, 0.0, pos.z)
	parent.add_child(mi)
	mi.add_to_group("gore_blood")
	_schedule_fade(mi, mat, fade_after, 2.0)
	return mi


static func splat_dot(parent: Node, pos: Vector3, radius: float, fade_after: float = 12.0) -> void:
	if parent == null or not is_instance_valid(parent) or not parent.is_inside_tree():
		return
	var r := _rng_ready()
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ry: float = 0.014 + r.randf() * 0.004
	_add_blob(st, 0.0, 0.0, radius * r.randf_range(0.85, 1.25), radius * r.randf_range(0.80, 1.15), COL_SPLAT if r.randf() < 0.6 else COL_POOL, 8, ry, r, 0.28)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var mat := _splat_material()
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(pos.x, 0.0, pos.z)
	parent.add_child(mi)
	mi.add_to_group("gore_blood")
	_schedule_fade(mi, mat, fade_after, 1.6)
