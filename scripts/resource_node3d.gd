class_name ResourceNode3D
extends Node3D
## 3D 可采集物（v0.15 采集框架）：
##   树：固定砍中 5 刀才倒（只计武器命中次数，与伤害/效率无关）→ 树冠抖 + 木屑/落叶 + 闷响 + 砍痕逐刀累积、第 4 刀前倾欲倒 →
##       第 5 刀慢起加速倾倒 1.35s → 落地扬尘 0.6s 后碎裂掉 2~3 个木材（弹出落地 → 飞向角色拾取）+ 树桩留 3s 后消失 → 刷新倒计时重生。
##   石头：固定挖中 5 下才碎（只计武器命中次数，与伤害/效率无关）→ 碎石 + 火星 + 金属脆响 + 裂纹逐下累积 → 第 5 下崩裂掉 1~2 个石头
##       （15% 概率伴生 1 个稀有矿）→ 消失 → 刷新倒计时重生。
## 进度：目标头顶进度条；被中断（移动/受击）时进度保留 50%（砍痕/裂纹也回退到对应数量）。

signal collected(kind: String, amount: int, pos: Vector3)
signal impact(pos: Vector3, strength: float)

const HITS_TREE := 5
const HITS_ROCK := 5
const FALL_TIME := 1.35
const SHATTER_DELAY := 0.6
const STUMP_TIME := 3.0
const RESPAWN_TREE := 26.0
const RESPAWN_ROCK := 24.0
const RARE_CHANCE := 0.15
const HITS_HEMP := 2.0
const RESPAWN_HEMP := 18.0

# 美术定稿模型（GLB：原点 y=0、线性顶点色；树橡树 v9 / 松树 v7，石矿 v4）
const TREE_OAK_GREEN := "res://assets/models/env/env_tree_v9_green.glb"
const TREE_OAK_AMBER := "res://assets/models/env/env_tree_v9_amber.glb"
const TREE_OAK_HALFDEAD := "res://assets/models/env/env_tree_v9_halfdead.glb"
const TREE_OAK_DEAD := "res://assets/models/env/env_tree_v9_dead.glb"
const TREE_PINE := "res://assets/models/env/env_tree_pine_v7.glb"
const TREE_PINE_HALFDEAD := "res://assets/models/env/env_tree_pine_halfdead_v7.glb"
const TREE_PINE_DEAD := "res://assets/models/env/env_tree_pine_dead_v7.glb"
const TREE_STUMP := "res://assets/models/env/env_tree_stump_v9.glb"
const ROCK_ORE := "res://assets/models/env/env_rock_ore_v4.glb"
const ROCK_VEINED := "res://assets/models/env/env_rock_veined_v4.glb"
const ROCK_SHADER := "res://shaders/rock_surface.gdshader"

static var _snd_cache := {}

var kind := "tree"
var max_hp := HITS_TREE
var hits := 0
var eff_hits := 0.0   # 浮点采集进度（不同工具效率系数不同，如石斧伐木 1.6/刀、石镐挖矿 1.5/镐）
var live_prog := -1.0  # v0.74 采集中「缓慢走条」的连续显示进度（>=0 时进度条/HUD 弧按它连续填充，-1 用 eff_hits）
var dead := false
var respawn_time := 0.0

var _pivot: Node3D
var _body: StaticBody3D
var _mats: Array = []
var _rng := RandomNumberGenerator.new()
var _t := 0.0
var _shake := 1.0
var _hit_yaw := 0.0
var _dead_t := 0.0
var _fall_yaw := 0.0
var _opacity := 1.0
var _marks: Array = []          # 已加上的砍痕 / 裂纹
var _bar_root: Node3D
var _bar_fill: MeshInstance3D
var _bar_bg_mat: StandardMaterial3D
var _stump: Node3D
var _bar_top_y := 0.0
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
	max_hp = HITS_TREE if kind == "tree" else (HITS_HEMP if kind == "hemp" else HITS_ROCK)
	respawn_time = RESPAWN_TREE if kind == "tree" else (RESPAWN_HEMP if kind == "hemp" else RESPAWN_ROCK)
	hits = 0
	eff_hits = 0.0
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
	elif kind == "hemp":
		_build_hemp()
		# 麻丛是软草本，不设硬碰撞挡玩家走位，贴近即可采
		_body.collision_layer = 0
		_body.collision_mask = 0
		for ch in _body.get_children():
			if ch is CollisionShape3D:
				ch.disabled = true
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


# 实例化 GLB 并把它的 MeshInstance3D 统一换成给定材质（保留各自局部变换，绕 Y 随机转向由容器旋转承担）
func _attach_model(path: String, parent: Node3D, mat: Material) -> Node3D:
	var ps := load(path) as PackedScene
	if ps == null:
		push_warning("ResourceNode3D: missing model " + path)
		return null
	var inst := ps.instantiate() as Node3D
	if inst == null:
		return null
	inst.rotation.y = _rng.randf_range(0.0, TAU)
	parent.add_child(inst)
	if inst is MeshInstance3D:
		(inst as MeshInstance3D).material_override = mat
	for n in inst.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).material_override = mat
	return inst


func _leaf_mat() -> StandardMaterial3D:
	var m := _mat(Color(1.0, 1.0, 1.0), 0.95, true)
	# 叶片透光：让太阳那一侧的光透一点到镜头这面的背光叶簇，俯视角下树冠不死黑
	m.backlight_enabled = true
	m.backlight = Color(0.10, 0.15, 0.045)
	return m


func _rock_mat() -> ShaderMaterial:
	var sm := ShaderMaterial.new()
	sm.shader = load(ROCK_SHADER) as Shader
	sm.set_shader_parameter("base_color", Color(1.08, 1.08, 1.08, 1.0))
	sm.set_shader_parameter("use_vertex_color", true)
	sm.set_shader_parameter("use_detail_tex", true)
	sm.set_shader_parameter("detail_tex", load("res://assets/tex/rock_stone_albedo_v1.png"))
	sm.set_shader_parameter("detail_tex_strength", 0.85)
	sm.set_shader_parameter("roughness", 0.96)
	sm.set_shader_parameter("seed", Vector3(_rng.randf_range(0.0, 40.0), _rng.randf_range(0.0, 40.0), _rng.randf_range(0.0, 40.0)))
	sm.set_shader_parameter("alpha", 1.0)
	return sm


func _build_tree() -> void:
	# —— 定稿树模型：88% 健康（橡树绿/琥珀 + 松树尖塔），7% 半枯，5% 枯树 ——
	# 树干砍痕兼容：健康橡树/松树在 y≈1.24~1.5 处主干半径≈0.24，沿用原砍痕位置
	var path := TREE_OAK_GREEN
	var r := _rng.randf()
	if r < 0.90:
		var sub := _rng.randf()
		if sub < 0.50:
			path = TREE_OAK_GREEN
		elif sub < 0.68:
			path = TREE_OAK_AMBER
		else:
			path = TREE_PINE
	elif r < 0.96:
		path = TREE_OAK_HALFDEAD if _rng.randf() < 0.6 else TREE_PINE_HALFDEAD
	else:
		path = TREE_OAK_DEAD if _rng.randf() < 0.6 else TREE_PINE_DEAD

	var tmat := _leaf_mat()
	var model := _attach_model(path, _pivot, tmat)
	_bar_top_y = 6.35 if path in [TREE_PINE, TREE_PINE_HALFDEAD, TREE_PINE_DEAD] else 4.25
	if model == null:
		_bar_top_y = 4.30

	# 树桩：砍倒碎裂后留在原地，3s 后消失（模型原点 y=0，根部贴地）
	_stump = _attach_model(TREE_STUMP, self, _mat(Color(1.0, 1.0, 1.0), 0.95, true))
	if _stump != null:
		_stump.rotation.y = 0.0
		_stump.position = Vector3(0.0, 0.0, 0.0)
		_stump.visible = false

	# 碰撞（与旧版一致）
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.34
	cyl.height = 2.4
	var cs := CollisionShape3D.new()
	cs.shape = cyl
	cs.position = Vector3(0.0, 1.2, 0.0)
	_body.add_child(cs)


func _build_rock() -> void:
	# —— 定稿石矿模型：85% 标准石矿，15% 伴生稀有矿（对应 RARE_CHANCE 出稀有矿）——
	# 主石高≈1.1m、可击面半径≈0.78~0.85、裂纹区 y≈0.25~0.62，碰撞球与裂纹逻辑保持不变
	var path := ROCK_VEINED if _rng.randf() < RARE_CHANCE else ROCK_ORE
	_attach_model(path, _pivot, _rock_mat())
	_bar_top_y = 1.85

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

# 麻丛：一簇高挑麻秆 + 对生长叶 + 浅绿麻穗，低矮丛生便于俯视角辨识（采麻掉布料，2 布料可搓 1 绷带）
func _build_hemp() -> void:
	_bar_top_y = 1.45
	var soil := FX3D.faceted_sphere(0.42, 6, 3, 0.12)
	_part(_pivot, soil, Color(0.22, 0.19, 0.13), Vector3(0.0, 0.02, 0.0), Vector3.ZERO, Vector3(1.0, 0.16, 1.0))
	# v0.58 氛围：麻丛从荧光黄绿压到灰橄榄绿（枯旧色调）
	var stalk_col := Color(0.25, 0.30, 0.15)
	var leaf_col := Color(0.26, 0.37, 0.17)
	var leaf_hi := Color(0.35, 0.43, 0.21)
	var bud_col := Color(0.50, 0.50, 0.28)
	for i in 7:
		var a := float(i) * TAU / 7.0 + _rng.randf_range(-0.2, 0.2)
		var spread := _rng.randf_range(0.12, 0.26)
		var base := Vector3(cos(a) * spread * 0.45, 0.0, sin(a) * spread * 0.45)
		var top := Vector3(cos(a) * (spread + 0.20), _rng.randf_range(0.82, 1.12), sin(a) * (spread + 0.20))
		var dvec := top - base
		var mid := (base + top) * 0.5
		var cm := CylinderMesh.new()
		cm.top_radius = 0.011; cm.bottom_radius = 0.019; cm.height = dvec.length(); cm.radial_segments = 6
		var up := dvec.normalized()
		var bx := up.cross(Vector3.FORWARD).normalized() if absf(up.dot(Vector3.FORWARD)) < 0.99 else Vector3.RIGHT
		var bz := bx.cross(up).normalized()
		var st_basis := Basis(bx, up, bz)
		_part(_pivot, cm, stalk_col, mid, st_basis.get_euler(), Vector3.ONE, 0.9)
		# 顶部麻穗
		_part(_pivot, ModelKit.ellipsoid(0.045, 0.11, 0.045, Vector3.ZERO, 5, 8), bud_col, top + Vector3(0, 0.04, 0), Vector3(sin(a) * 0.28, 0.0, -cos(a) * 0.28))
		# 沿秆 3 对长叶（两片朝向两侧外展）
		for lv in 3:
			var frac := 0.36 + float(lv) * 0.22
			var p := base.lerp(top, frac)
			var la := a + (PI * 0.5 if lv % 2 == 0 else -PI * 0.5)
			for side in [-1, 1]:
				var dir_l := Vector3(cos(la) * side, 0.42, sin(la) * side).normalized()
				var leaf := ModelKit.ellipsoid(0.022, 0.14, 0.006, Vector3.ZERO, 4, 8)
				_part(_pivot, leaf, leaf_hi if (i + lv) % 2 == 0 else leaf_col, p + dir_l * 0.11, Vector3(0.0, -la, -dir_l.angle_to(Vector3.UP) * side * 0.0 + (1.1 * side)))
	# 低俯角叶片补几片贴地大叶子让草丛更饱满
	for i in 6:
		var ang := float(i) * TAU / 6.0 + 0.3
		_part(_pivot, ModelKit.ellipsoid(0.05, 0.20, 0.014, Vector3.ZERO, 4, 8), leaf_col,
			Vector3(cos(ang) * 0.18, 0.16, sin(ang) * 0.18), Vector3(sin(ang) * 1.05, ang, cos(ang) * 1.05))


func _build_bar() -> void:
	_bar_root = Node3D.new()
	_bar_root.position = Vector3(0.0, _bar_top_y if _bar_top_y > 0.0 else (4.30 if kind == "tree" else (1.45 if kind == "hemp" else 1.78)), 0.0)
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
	mf.albedo_color = Color(0.86, 0.72, 0.42) if kind == "tree" else (Color(0.64, 0.94, 0.48) if kind == "hemp" else Color(0.80, 0.84, 0.90))
	mf.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mf.no_depth_test = true
	mf.render_priority = 2
	mf.disable_receive_shadows = true
	_bar_fill.material_override = mf
	_bar_fill.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_bar_fill.position = Vector3(-0.55, 0.0, 0.0)
	_bar_root.add_child(_bar_fill)
	_bar_root.visible = false


# 进度条显示的进度值：采集中用连续值 live_prog（随动作缓慢走），平时用 eff_hits
func progress_display() -> float:
	return live_prog if live_prog >= 0.0 else eff_hits


# v0.74：采集进行中由 player3d 每帧写入连续进度（不再只在命中帧跳一格）
func set_live_progress(v: float) -> void:
	if live_prog >= 0.0 and absf(v - live_prog) < 0.0004:
		return
	live_prog = maxf(0.0, v)
	_update_bar()


func clear_live_progress() -> void:
	if live_prog >= 0.0:
		live_prog = -1.0
		_update_bar()


func _update_bar() -> void:
	if _bar_root == null:
		return
	var pd := progress_display()
	var ratio := clampf(pd / float(max_hp), 0.0, 1.0)
	_bar_fill.scale.x = maxf(0.001, ratio)
	_bar_root.visible = pd > 0.01 and not dead


# —— 进度保留 50%：被中断时把已砍的进度砍半，砍痕/裂纹也回退到对应数量 ——
func soften_progress() -> void:
	live_prog = -1.0
	if dead or eff_hits <= 0.01:
		return
	if kind == "hemp":
		eff_hits *= 0.5
		hits = int(floor(eff_hits + 0.001))
	else:
		hits = int(floor(float(hits) * 0.5))
		eff_hits = float(hits)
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


# —— 被砍/被挖/被采一下：返回是否已枯竭。树/矿固定 hits+1 次（严格按武器命中次数，不看伤害与 power 效率）；仅麻丛用 power 进度 ——
func hit(dir: Vector3, power: float = 1.0) -> bool:
	if dead:
		return false
	if kind == "hemp":
		eff_hits += maxf(0.05, power)
		hits = int(floor(eff_hits + 0.001))
	else:
		# 树/矿固定按武器命中次数计：每打中一下 +1 次，不看武器伤害或效率系数，满 5 下才枯竭
		hits += 1
		eff_hits = float(hits)
	_shake = 0.85 + 0.2 * clampf(float(hits) / float(maxi(1, max_hp)), 0.0, 1.0)
	var d := Vector3(dir.x, 0.0, dir.z)
	if d.length() < 0.01:
		d = Vector3(0.0, 0.0, -1.0)
	d = d.normalized()
	_hit_yaw = atan2(d.x, d.z)
	var ld := (_pivot.global_transform.basis.inverse() * d).normalized()
	if kind != "hemp":
		while _marks.size() < hits * _marks_per_hit():
			_add_marks(ld)
	_update_bar()
	if kind == "hemp":
		# 采麻：麻叶纤维飞散 + 轻微沙沙声
		var ph := global_position + Vector3(0.0, 0.55, 0.0)
		FX3D.burst(get_parent(), ph, Color(0.42, 0.68, 0.28), 16, 3.2, 0.055, 0.55, -7.0, Vector3(d.x, 0.7, d.z).normalized(), 65.0)
		FX3D.burst(get_parent(), ph + Vector3(0.0, 0.25, 0.0), Color(0.76, 0.82, 0.48), 8, 2.2, 0.04, 0.65, -4.0, Vector3.UP, 90.0)
		_play("chop_hit", 1.22, 1.38)
	elif kind == "tree":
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
	live_prog = -1.0
	_bar_root.visible = false
	if _body != null:
		_body.collision_layer = 0
		_body.collision_mask = 0
		for c in _body.get_children():
			if c is CollisionShape3D:
				c.disabled = true
	_shake = 1.6
	if kind == "hemp":
		FX3D.burst(get_parent(), global_position + Vector3(0.0, 0.5, 0.0), Color(0.44, 0.70, 0.28), 26, 4.0, 0.06, 0.6, -6.0, Vector3.UP, 90.0)
	elif kind == "tree":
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


func _break_hemp() -> void:
	_pivot.visible = false
	impact.emit(global_position, 0.35)
	var amount := 2 + (1 if _rng.randf() < 0.5 else 0)
	collected.emit("cloth", amount, global_position + Vector3(0.0, 0.35, 0.0))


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
	eff_hits = 0.0
	live_prog = -1.0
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
		if m is StandardMaterial3D:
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
		if m is StandardMaterial3D:
			var mm: StandardMaterial3D = m
			mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA if a < 0.999 else BaseMaterial3D.TRANSPARENCY_DISABLED
			var c := mm.albedo_color
			c.a = a
			mm.albedo_color = c


func set_alpha(a: float) -> void:
	for m in _mats:
		if m is StandardMaterial3D:
			var mm: StandardMaterial3D = m
			mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			var c := mm.albedo_color
			c.a = a
			mm.albedo_color = c


func _process(delta: float) -> void:
	_t += delta
	if dead:
		_dead_t += delta
		if kind == "hemp":
			if not _did_break:
				var wq := clampf(1.0 - _dead_t / 0.18, 0.0, 1.0)
				_pivot.scale = Vector3(wq, wq * 0.6, wq)
			if not _did_break and _dead_t >= 0.18:
				_did_break = true
				_break_hemp()
			if _did_break and _dead_t >= respawn_time:
				_respawn()
			return
		elif kind == "tree":
			if not _did_fall:
				var p := clampf(_dead_t / FALL_TIME, 0.0, 1.0)
				# 前段慢慢歪倒、后段受重力加速砸地，中段带轻微吱呀颤动，倒下过程完整可读
				var e := clampf(pow(p, 2.2) + sin(p * PI * 5.0) * 0.025 * (1.0 - p), 0.0, 1.0)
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
							_stump.position.y = 0.0
						if q >= 1.0:
							if _stump != null:
								_stump.visible = false
								_stump.scale = Vector3.ONE
								_stump.position.y = 0.0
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
		# 树在倒数第 1~2 刀后（>=3.5 刀进度）开始明显前倾欲倒，回退进度时前倾也随之消退
		if kind == "tree":
			var pre_lean := smoothstep(float(max_hp) - 1.5, float(max_hp) - 0.15, eff_hits) * 0.11
			if pre_lean > 0.001:
				_pivot.rotation.y = _hit_yaw
				_pivot.rotation.x += pre_lean
