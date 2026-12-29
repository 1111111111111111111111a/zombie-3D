class_name ResourceNode3D
extends Node3D
## 3D 可采集物（v0.15 采集框架）：
##   树：砍 3 下（每下 0.8s，重、慢、有累积感）→ 树冠抖 + 木屑/落叶 + 闷响 + 砍痕累积 → 第 3 下倾倒 →
##       0.5s 后碎裂掉 2~3 个木材（弹出落地 → 飞向角色拾取）+ 树桩留 3s 后消失 → 刷新倒计时重生。
##   石头：挖 4 下（每下 0.6s，脆、快、有敲击感）→ 碎石 + 火星 + 金属脆响 + 裂纹累积 → 第 4 下崩裂掉 1~2 个石头
##       （15% 概率伴生 1 个稀有矿）→ 消失 → 刷新倒计时重生。
## 进度：目标头顶进度条；被中断（移动/受击）时进度保留 50%（砍痕/裂纹也回退到对应数量）。

signal collected(kind: String, amount: int, pos: Vector3)
signal impact(pos: Vector3, strength: float)

const HITS_TREE := 3
const HITS_ROCK := 4
const FALL_TIME := 0.55
const SHATTER_DELAY := 0.5
const STUMP_TIME := 3.0
const RESPAWN_TREE := 26.0
const RESPAWN_ROCK := 24.0
const RARE_CHANCE := 0.15

static var _snd_cache := {}

var kind := "tree"
var max_hp := HITS_TREE
var hits := 0
var dead := false
var respawn_time := 0.0

var _pivot: Node3D
var _body: StaticBody3D
var _mats: Array = []
var _rng := RandomNumberGenerator.new()
var _t := 0.0
var _shake := 1.0
var _dead_t := 0.0
var _fall_yaw := 0.0
var _opacity := 1.0
var _marks: Array = []          # 已加上的砍痕 / 裂纹
var _bar_root: Node3D
var _bar_fill: MeshInstance3D
var _bar_bg_mat: StandardMaterial3D
var _stump: MeshInstance3D
var _trunk: MeshInstance3D
var _canopy: Array = []
var _stump_t := -1.0
var _did_fall := false
var _did_shatter := false
var _did_break := false
var _sfx: AudioStreamPlayer
var _sfx2: AudioStreamPlayer


static func _stream(name_: String) -> AudioStream:
	if not _snd_cache.has(name_):
		_snd_cache[name_] = load("res://assets/audio/%s.wav" % name_)
	return _snd_cache[name_]


func setup(k: String, seed_val: int = 0, size_scale: float = 1.0) -> void:
	kind = k
	_rng.seed = seed_val * 7919 + 13
	max_hp = HITS_TREE if kind == "tree" else HITS_ROCK
	respawn_time = RESPAWN_TREE if kind == "tree" else RESPAWN_ROCK
	hits = 0
	dead = false
	add_to_group("resources")

	_pivot = Node3D.new()
	_pivot.name = "Pivot"
	add_child(_pivot)
	_body = StaticBody3D.new()
	add_child(_body)

	scale = Vector3.ONE * size_scale
	if kind == "tree":
		_build_tree()
	else:
		_build_rock()
	_build_bar()
	_build_sfx()


func _mat(col: Color, rough: float = 0.95, vcol: bool = false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.vertex_color_use_as_albedo = vcol
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	_mats.append(m)
	return m


func _part(parent: Node3D, mesh: Mesh, col: Color, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO, scale_: Vector3 = Vector3.ONE, rough: float = 0.96) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(col, rough)
	mi.position = pos
	mi.rotation = rot
	mi.scale = scale_
	parent.add_child(mi)
	return mi


func _build_tree() -> void:
	# —— 树干：根部外扩 + 干身微斜的平滑放样（砍痕位置 y≈1.24~1.5 处半径仍≈0.24）——
	var bark := Color(0.29, 0.22, 0.15)
	var bark_dk := Color(0.22, 0.16, 0.11)
	var bark_lt := Color(0.36, 0.28, 0.19)
	_trunk = MeshInstance3D.new()
	_trunk.mesh = ModelKit.loft([
		Vector4(0.0, 0.0, -0.02, 0.0),
		Vector4(0.37, 0.35, 0.0, 0.0),
		Vector4(0.305, 0.295, 0.20, 0.0),
		Vector4(0.262, 0.252, 0.58, 0.0),
		Vector4(0.242, 0.236, 1.18, 0.0),
		Vector4(0.234, 0.228, 1.72, 0.0),
		Vector4(0.205, 0.200, 2.26, 0.0),
		Vector4(0.0, 0.0, 2.66, 0.0),
	], 12)
	_trunk.material_override = _mat(bark, 0.97)
	_trunk.rotation = Vector3(_rng.randf_range(-0.035, 0.035), 0.0, _rng.randf_range(-0.035, 0.035))
	_pivot.add_child(_trunk)

	# 板状根（5 条，贴地向外撑开）
	for i in 5:
		var a := TAU * float(i) / 5.0 + _rng.randf_range(-0.22, 0.22)
		_part(_pivot, ModelKit.bone(0.095, 0.020, _rng.randf_range(0.52, 0.70), 8, false, false), bark_dk,
			Vector3(sin(a) * 0.20, 0.25, cos(a) * 0.20), Vector3(-1.18 - _rng.randf_range(0.0, 0.12), a, 0.0),
			Vector3(1.0, 1.0, 0.72), 0.98)

	# 斜伸出去托树冠的 3 根大枝
	for i in 3:
		var a2 := TAU * float(i) / 3.0 + _rng.randf_range(-0.35, 0.35) + 0.4
		_part(_pivot, ModelKit.bone(0.095, 0.048, _rng.randf_range(0.85, 1.05), 8, false, false), bark,
			Vector3(sin(a2) * 0.10, 2.16 - float(i) * 0.10, cos(a2) * 0.10), Vector3(-2.32 - _rng.randf_range(0.0, 0.22), a2, 0.0),
			Vector3.ONE, 0.97)
	# 树干疤节
	_part(_pivot, FX3D.faceted_sphere(0.12, 5, 3, 0.2), bark_dk, Vector3(0.20, 1.02, 0.08), Vector3(0.4, 1.2, 0.0), Vector3(0.7, 1.25, 0.8), 0.98)
	_part(_pivot, FX3D.faceted_sphere(0.09, 5, 3, 0.2), bark_dk, Vector3(-0.14, 1.66, -0.17), Vector3(0.2, 2.0, 0.4), Vector3(0.8, 1.15, 0.7), 0.98)

	# —— 树冠：6 团大小不一的簇叠在一起（外层亮、内层暗），每团随机压扁/偏转 ——
	var g := _rng.randf_range(-0.03, 0.03)
	var cols := [
		Color(0.13 + g, 0.26 + g, 0.12 + g),
		Color(0.17 + g, 0.31 + g, 0.14 + g),
		Color(0.215 + g, 0.365 + g, 0.16 + g),
		Color(0.255 + g, 0.415 + g, 0.19 + g),
	]
	var puffs := [
		[Vector3(0.0, 2.80, 0.0), 1.38, 1, 0.86],
		[Vector3(0.80, 2.56, 0.34), 1.00, 1, 0.80],
		[Vector3(-0.84, 2.66, -0.28), 1.02, 2, 0.82],
		[Vector3(0.12, 2.96, -0.82), 0.92, 2, 0.80],
		[Vector3(-0.34, 2.46, 0.84), 0.92, 1, 0.78],
		[Vector3(0.38, 3.48, 0.12), 0.80, 3, 0.84],
		[Vector3(-0.62, 3.24, 0.42), 0.62, 3, 0.82],
	]
	for i in puffs.size():
		var pf: Array = puffs[i]
		var mi := MeshInstance3D.new()
		mi.mesh = FX3D.faceted_sphere(float(pf[1]), 7, 4, 0.24)
		mi.material_override = _mat(cols[int(pf[2])], 0.95)
		var base_p: Vector3 = pf[0]
		mi.position = Vector3(base_p.x + _rng.randf_range(-0.08, 0.08), base_p.y + _rng.randf_range(-0.08, 0.08), base_p.z + _rng.randf_range(-0.08, 0.08))
		var sc: float = float(pf[3]) * _rng.randf_range(0.94, 1.06)
		mi.scale = Vector3(1.0, sc, _rng.randf_range(0.92, 1.06))
		mi.rotation = Vector3(_rng.randf_range(-0.18, 0.18), _rng.randf_range(0.0, TAU), _rng.randf_range(-0.18, 0.18))
		_pivot.add_child(mi)
		_canopy.append(mi)

	# 树桩（砍倒碎裂后留在原地，3s 后消失；带浅色锯面）
	_stump = MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.26
	sm.bottom_radius = 0.30
	sm.height = 0.30
	sm.radial_segments = 7
	sm.rings = 1
	_stump.mesh = sm
	_stump.material_override = _mat(Color(0.31, 0.23, 0.15), 0.95)
	_stump.position = Vector3(0.0, 0.15, 0.0)
	_stump.visible = false
	add_child(_stump)
	var cut := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.25
	cm.bottom_radius = 0.25
	cm.height = 0.02
	cm.radial_segments = 7
	cm.rings = 1
	cut.mesh = cm
	cut.material_override = _mat(Color(0.68, 0.54, 0.34), 0.9)
	cut.position = Vector3(0.0, 0.155, 0.0)
	_stump.add_child(cut)

	# 碰撞
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.34
	cyl.height = 2.4
	var cs := CollisionShape3D.new()
	cs.shape = cyl
	cs.position = Vector3(0.0, 1.2, 0.0)
	_body.add_child(cs)


func _build_rock() -> void:
	# —— 岩石：一块主石 + 靠着的副石 + 脚下碎石堆 + 苔藓顶（主石尺寸与旧版一致，保证裂纹位置对得上）——
	var gr := _rng.randf_range(-0.03, 0.03)
	var c_lt := Color(0.40 + gr, 0.395 + gr, 0.375 + gr)
	var c_md := Color(0.33 + gr, 0.33 + gr, 0.315 + gr)
	var c_dk := Color(0.255 + gr, 0.255 + gr, 0.25 + gr)
	var moss := Color(0.22 + gr, 0.31 + gr, 0.165 + gr)
	var specs := [
		[Vector3(0.0, 0.40, 0.0), 0.86, Vector3(1.12, 0.74, 1.0), c_md, 7, 4],
		[Vector3(-0.68, 0.26, 0.26), 0.58, Vector3(0.92, 0.66, 0.84), c_lt, 6, 3],
		[Vector3(0.60, 0.18, -0.32), 0.40, Vector3(0.95, 0.60, 0.86), c_md, 6, 3],
		[Vector3(0.30, 0.11, 0.62), 0.28, Vector3(0.95, 0.55, 0.85), c_dk, 5, 3],
		[Vector3(-0.28, 0.09, -0.58), 0.24, Vector3(0.95, 0.55, 0.85), c_dk, 5, 3],
		[Vector3(0.16, 0.06, 0.28), 0.16, Vector3(1.1, 0.5, 0.9), c_lt, 5, 2],
	]
	for sp in specs:
		var mi := MeshInstance3D.new()
		var r: float = sp[1]
		mi.mesh = FX3D.faceted_sphere(r, int(sp[4]), int(sp[5]), 0.27)
		mi.material_override = _mat(sp[3], 0.98)
		mi.position = sp[0]
		mi.scale = sp[2]
		mi.rotation = Vector3(_rng.randf_range(-0.25, 0.25), _rng.randf_range(0.0, TAU), _rng.randf_range(-0.25, 0.25))
		_pivot.add_child(mi)
	# 苔藓（主石顶 + 副石顶各一片贴伏的绿斑）
	_part(_pivot, FX3D.faceted_sphere(0.42, 6, 2, 0.22), moss, Vector3(0.06, 0.90, 0.02), Vector3(0.0, 0.5, 0.0), Vector3(1.1, 0.22, 1.0), 1.0)
	_part(_pivot, FX3D.faceted_sphere(0.22, 5, 2, 0.22), moss, Vector3(-0.70, 0.60, 0.26), Vector3(0.0, 1.4, 0.0), Vector3(1.0, 0.25, 0.9), 1.0)

	var sph := SphereShape3D.new()
	sph.radius = 0.72
	var cs := CollisionShape3D.new()
	cs.shape = sph
	cs.position = Vector3(0.0, 0.42, 0.0)
	_body.add_child(cs)


func _build_sfx() -> void:
	_sfx = AudioStreamPlayer.new()
	_sfx.volume_db = -2.0
	add_child(_sfx)
	_sfx2 = AudioStreamPlayer.new()
	_sfx2.volume_db = -1.0
	add_child(_sfx2)


# —— 头顶进度条：深色底 + 类型色填充（砍树=木色、挖矿=石色），始终朝向镜头，不被树冠遮挡 ——
func _build_bar() -> void:
	_bar_root = Node3D.new()
	_bar_root.position = Vector3(0.0, 4.30 if kind == "tree" else 1.78, 0.0)
	_bar_root.visible = false
	add_child(_bar_root)
	var bg := MeshInstance3D.new()
	var qb := QuadMesh.new()
	qb.size = Vector2(1.20, 0.175)
	bg.mesh = qb
	var mb := StandardMaterial3D.new()
	mb.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mb.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mb.billboard_keep_scale = true
	mb.albedo_color = Color(0.05, 0.05, 0.045, 0.80)
	mb.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mb.no_depth_test = true
	mb.render_priority = 1
	mb.disable_receive_shadows = true
	bg.material_override = mb
	bg.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bar_root.add_child(bg)
	_bar_bg_mat = mb

	_bar_fill = MeshInstance3D.new()
	var qf := QuadMesh.new()
	qf.size = Vector2(1.10, 0.105)
	qf.center_offset = Vector3(0.55, 0.0, 0.0)   # 左对齐缩放
	_bar_fill.mesh = qf
	var mf := StandardMaterial3D.new()
	mf.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mf.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	mf.billboard_keep_scale = true
	mf.albedo_color = Color(0.86, 0.72, 0.42) if kind == "tree" else Color(0.80, 0.84, 0.90)
	mf.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mf.no_depth_test = true
	mf.render_priority = 2
	mf.disable_receive_shadows = true
	_bar_fill.material_override = mf
	_bar_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bar_fill.position = Vector3(-0.55, 0.0, 0.0)
	_bar_root.add_child(_bar_fill)
	_bar_root.visible = false


func _update_bar() -> void:
	if _bar_root == null:
		return
	var ratio := clampf(float(hits) / float(max_hp), 0.0, 1.0)
	_bar_fill.scale.x = maxf(0.001, ratio)
	_bar_root.visible = hits > 0 and not dead


# —— 进度保留 50%：被中断时把已砍的进度砍半，砍痕/裂纹也回退到对应数量 ——
func soften_progress() -> void:
	if dead or hits <= 0:
		return
	hits = int(float(hits) * 0.5)
	while _marks.size() > hits * _marks_per_hit():
		var m: Node3D = _marks.pop_back()
		if is_instance_valid(m):
			m.queue_free()
	_update_bar()


func _marks_per_hit() -> int:
	return 1 if kind == "tree" else 3


# —— 砍痕（树干上的楔形缺口）/ 裂纹（石面上的深色细缝），每下累积 ——
func _clear_marks() -> void:
	for m in _marks:
		if is_instance_valid(m):
			m.queue_free()
	_marks.clear()


func _add_marks(dir_local: Vector3) -> void:
	var ang := atan2(dir_local.x, dir_local.z) if Vector2(dir_local.x, dir_local.z).length() > 0.01 else 0.0
	if kind == "tree":
		# 楔形缺口：深色内凹 + 上方新鲜木色断口；每下略有上下错位
		var y := 1.24 + float(hits - 1) * 0.11
		var r := 0.245
		var notch := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.17, 0.085, 0.11)
		notch.mesh = bm
		var nm := StandardMaterial3D.new()
		nm.albedo_color = Color(0.16, 0.11, 0.07)
		nm.roughness = 1.0
		notch.material_override = nm
		notch.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		notch.position = Vector3(sin(ang) * r, y, cos(ang) * r)
		notch.rotation = Vector3(0.0, ang, 0.0)
		_pivot.add_child(notch)
		_marks.append(notch)
		var lip := MeshInstance3D.new()
		var lm := BoxMesh.new()
		lm.size = Vector3(0.185, 0.028, 0.115)
		lip.mesh = lm
		var lmat := StandardMaterial3D.new()
		lmat.albedo_color = Color(0.62, 0.48, 0.30)
		lmat.roughness = 0.9
		lip.material_override = lmat
		lip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		lip.position = Vector3(sin(ang) * (r + 0.006), y + 0.058, cos(ang) * (r + 0.006))
		lip.rotation = Vector3(0.0, ang, 0.0)
		_pivot.add_child(lip)
		_marks.append(lip)
	else:
		# 裂纹：3 条深色细缝，沿受击方向散开
		for i in 3:
			var mi := MeshInstance3D.new()
			var bm2 := BoxMesh.new()
			bm2.size = Vector3(0.022, 0.020, 0.34 + 0.10 * float(i))
			mi.mesh = bm2
			var cm := StandardMaterial3D.new()
			cm.albedo_color = Color(0.10, 0.10, 0.095)
			cm.roughness = 1.0
			mi.material_override = cm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var yaw := ang + _rng.randf_range(-0.9, 0.9) + float(i - 1) * 0.55
			var elev := _rng.randf_range(-0.45, 0.35)
			# 放在石块朝向玩家的表面上（局部坐标：主石 x≈1.12,y≈0.74,z≈1.0，中心 y=0.40）
			var rr := 0.80
			var py := 0.40 + sin(elev) * rr * 0.62
			var hz := cos(elev) * rr * 0.94
			mi.position = Vector3(dir_local.x * hz * 0.96, py, dir_local.z * hz * 0.96)
			mi.rotation = Vector3(elev + _rng.randf_range(-0.5, 0.5), yaw, _rng.randf_range(-0.6, 0.6))
			_pivot.add_child(mi)
			_marks.append(mi)


func _play(name_: String, pitch_lo: float = 0.94, pitch_hi: float = 1.06, second: bool = false) -> void:
	var pl := _sfx2 if second else _sfx
	if pl == null:
		return
	var st := _stream(name_)
	if st == null:
		return
	pl.stream = st
	pl.pitch_scale = _rng.randf_range(pitch_lo, pitch_hi)
	pl.play()


# —— 被砍/被挖一下：返回是否已枯竭 ——
func hit(dir: Vector3) -> bool:
	if dead:
		return false
	hits += 1
	_shake = 1.0
	var d := Vector3(dir.x, 0.0, dir.z)
	if d.length() < 0.01:
		d = Vector3(0.0, 0.0, -1.0)
	d = d.normalized()
	var ld := (_pivot.global_transform.basis.inverse() * d).normalized()
	_add_marks(ld)
	_update_bar()
	if kind == "tree":
		# 每下：木屑飞溅 + 树冠抖落叶子 + 木质闷响
		var p := global_position + Vector3(0.0, 1.42, 0.0) + d * 0.30
		FX3D.burst(get_parent(), p, Color(0.52, 0.37, 0.22), 14, 4.4, 0.06, 0.55, -11.0, (d + Vector3(0.0, 0.5, 0.0)).normalized(), 70.0)
		FX3D.burst(get_parent(), global_position + Vector3(0.0, 2.9, 0.0), Color(0.22, 0.36, 0.16), 10, 3.2, 0.075, 0.9, -5.0, Vector3.UP, 120.0)
		_play("chop_hit")
	else:
		# 每镐：碎石飞溅 + 火星 + 金属/石质脆响
		var p2 := global_position + Vector3(0.0, 0.68, 0.0) + d * 0.62
		FX3D.burst(get_parent(), p2, Color(0.54, 0.54, 0.52), 14, 4.6, 0.06, 0.45, -11.0, (d + Vector3(0.0, 0.6, 0.0)).normalized(), 75.0)
		FX3D.burst(get_parent(), p2, Color(1.0, 0.86, 0.42), 10, 6.0, 0.032, 0.26, -5.0, (d + Vector3(0.0, 0.8, 0.0)).normalized(), 55.0)
		_play("mine_hit")
	if hits >= max_hp:
		_die(d)
	return dead


func _die(d: Vector3) -> void:
	dead = true
	_dead_t = 0.0
	_did_fall = false
	_did_shatter = false
	_did_break = false
	_stump_t = -1.0
	_fall_yaw = atan2(d.x, d.z)
	_bar_root.visible = false
	if _body != null:
		_body.collision_layer = 0
		_body.collision_mask = 0
		for c in _body.get_children():
			if c is CollisionShape3D:
				c.disabled = true
	_shake = 1.6
	if kind == "tree":
		# 最后一击：树冠猛抖 + 大量落叶
		FX3D.burst(get_parent(), global_position + Vector3(0.0, 2.5, 0.0), Color(0.24, 0.38, 0.16), 30, 4.6, 0.09, 1.0, -6.0, Vector3.UP, 130.0)
	else:
		FX3D.burst(get_parent(), global_position + Vector3(0.0, 0.5, 0.0), Color(0.56, 0.56, 0.54), 20, 4.8, 0.07, 0.5, -11.0, Vector3.UP, 100.0)


func _shatter_tree() -> void:
	# 树倒 0.5s 后：崩裂成木块 + 掉木材，倒木收起，留下树桩
	var fall_pos := global_position + Vector3(sin(_fall_yaw), 0.0, cos(_fall_yaw)) * 1.6
	FX3D.burst(get_parent(), fall_pos + Vector3(0.0, 0.5, 0.0), Color(0.50, 0.36, 0.22), 26, 5.4, 0.085, 0.65, -13.0, Vector3.UP, 110.0)
	FX3D.burst(get_parent(), fall_pos + Vector3(0.0, 1.0, 0.0), Color(0.22, 0.36, 0.16), 22, 4.0, 0.09, 0.9, -5.0, Vector3.UP, 130.0)
	_play("chop_hit", 0.62, 0.72, true)
	_pivot.visible = false
	if _stump != null:
		_stump.visible = true
		_stump.scale = Vector3.ONE
	_stump_t = 0.0
	var amount := 2 + (1 if _rng.randf() < 0.5 else 0)
	collected.emit("wood", amount, fall_pos + Vector3(0.0, 0.6, 0.0))


func _break_rock() -> void:
	# 矿石崩裂：几块大碎片飞散 + 碎石/火星/扬尘 + 清脆破裂声
	FX3D.spawn_debris(get_parent(), global_position + Vector3(0.0, 0.45, 0.0), Color(0.44, 0.44, 0.42), 6, 0.24, 4.2)
	FX3D.burst(get_parent(), global_position + Vector3(0.0, 0.45, 0.0), Color(0.56, 0.56, 0.54), 30, 6.0, 0.075, 0.6, -12.0, Vector3.UP, 110.0)
	FX3D.burst(get_parent(), global_position + Vector3(0.0, 0.55, 0.0), Color(1.0, 0.86, 0.42), 14, 6.6, 0.032, 0.28, -4.0, Vector3.UP, 80.0)
	_play("rock_break", 0.94, 1.04, true)
	impact.emit(global_position, 0.75)
	_pivot.visible = false
	var amount := 1 + (1 if _rng.randf() < 0.55 else 0)
	collected.emit("stone", amount, global_position + Vector3(0.0, 0.5, 0.0))
	if _rng.randf() < RARE_CHANCE:
		collected.emit("crystal", 1, global_position + Vector3(0.0, 0.7, 0.0))


func _respawn() -> void:
	dead = false
	hits = 0
	_dead_t = 0.0
	_stump_t = -1.0
	_did_fall = false
	_did_shatter = false
	_did_break = false
	_clear_marks()
	_pivot.visible = true
	_pivot.rotation = Vector3.ZERO
	_pivot.scale = Vector3.ONE
	set_alpha(1.0)
	_opacity = 1.0
	for m in _mats:
		var mm: StandardMaterial3D = m
		mm.transparency = BaseMaterial3D.TRANSPARENCY_DISABLED
	if _stump != null:
		_stump.visible = false
	if _bar_root != null:
		_bar_root.visible = false
	if _body != null:
		_body.collision_layer = 1
		_body.collision_mask = 1
		for c in _body.get_children():
			if c is CollisionShape3D:
				c.disabled = false


func set_opacity(a: float) -> void:
	# 树冠挡住玩家时的半透明（只给活着的树用）
	if kind != "tree" or dead:
		return
	if absf(a - _opacity) < 0.01:
		return
	_opacity = a
	for m in _mats:
		var mm: StandardMaterial3D = m
		mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if a < 0.999 else BaseMaterial3D.TRANSPARENCY_DISABLED
		var c := mm.albedo_color
		c.a = a
		mm.albedo_color = c


func set_alpha(a: float) -> void:
	for m in _mats:
		var mm: StandardMaterial3D = m
		mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var c := mm.albedo_color
		c.a = a
		mm.albedo_color = c


func _process(delta: float) -> void:
	_t += delta
	if dead:
		_dead_t += delta
		if kind == "tree":
			if not _did_fall:
				var p := clampf(_dead_t / FALL_TIME, 0.0, 1.0)
				var e := 1.0 - pow(1.0 - p, 2.0)
				_pivot.rotation = Vector3(1.48 * e, _fall_yaw, 0.0)
				if _dead_t >= FALL_TIME:
					_did_fall = true
					impact.emit(global_position + Vector3(sin(_fall_yaw), 0.0, cos(_fall_yaw)) * 1.5, 1.0)
					_play("tree_fall")
					FX3D.burst(get_parent(), global_position + Vector3(sin(_fall_yaw), 0.0, cos(_fall_yaw)) * 1.6 + Vector3(0.0, 0.15, 0.0), Color(0.46, 0.42, 0.34), 18, 3.4, 0.07, 0.6, -8.0, Vector3.UP, 110.0)
			elif not _did_shatter and _dead_t >= FALL_TIME + SHATTER_DELAY:
				_did_shatter = true
				_shatter_tree()
			if _did_shatter:
				if _stump_t >= 0.0:
					_stump_t += delta
					if _stump_t >= STUMP_TIME:
						# 树桩缩掉后进入刷新倒计时
						var q := clampf((_stump_t - STUMP_TIME) / 0.35, 0.0, 1.0)
						if _stump != null:
							_stump.scale = Vector3(1.0 - q, 1.0 - q * 0.6, 1.0 - q)
							_stump.position.y = 0.15 * (1.0 - q)
						if q >= 1.0:
							if _stump != null:
								_stump.visible = false
								_stump.scale = Vector3.ONE
								_stump.position.y = 0.15
							_stump_t = -1.0
							_dead_t = 1.0   # 开始刷新倒计时（重置计时起点）
				if _stump_t < 0.0 and _dead_t >= respawn_time:
					_respawn()
		else:
			if not _did_break and _dead_t >= 0.06:
				_did_break = true
				_break_rock()
			if _did_break and _dead_t >= respawn_time:
				_respawn()
		return
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - delta * 4.2)
		_pivot.rotation.z = sin(_t * 43.0) * 0.055 * _shake
		_pivot.rotation.x = sin(_t * 37.0 + 0.8) * 0.04 * _shake
