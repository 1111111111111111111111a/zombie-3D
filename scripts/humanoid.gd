class_name Humanoid
extends Node3D
## 程序化低模人形：用方盒拼出躯干/头/四肢，关节为 Node3D 枢轴，动作全靠代码驱动。
## 模型正面朝 -Z（与 Godot 的 look_at 一致）：肩膀旋转 x 为正 = 手臂向前摆。

var kind := "player"        # player / walker / brute
var mats: Array = []        # 本角色独占材质，用于死亡淡出
var root_visual: Node3D
var pelvis: Node3D
var torso: Node3D
var head: Node3D
var arm_l: Node3D
var arm_r: Node3D
var fore_l: Node3D
var fore_r: Node3D
var leg_l: Node3D
var leg_r: Node3D
var shin_l: Node3D
var shin_r: Node3D
var weapon: Node3D

var run_ratio := 0.0
var run_phase := 0.0
var attack_t := -1.0
var attack_dur := 0.42
var hit_t := -1.0
var dead := false
var _dead_t := 0.0
var _t := 0.0
var hunch := 0.0
var _rng := RandomNumberGenerator.new()


func build(k: String) -> void:
	kind = k
	_rng.seed = hash(k) + 17
	var p := _palette(k)
	hunch = 0.0 if k == "player" else 0.30

	root_visual = Node3D.new()
	root_visual.name = "Visual"
	add_child(root_visual)

	if k == "player":
		_build_player(p)
	else:
		_build_zombie(p)


func _build_zombie(p: Dictionary) -> void:
	# 骨盆
	pelvis = _node(root_visual, Vector3(0.0, 0.90, 0.0))
	_box(pelvis, Vector3(0.36, 0.20, 0.24), Vector3(0.0, 0.0, 0.0), p["pants_dark"])

	# 躯干（枢轴在腰）
	torso = _node(root_visual, Vector3(0.0, 1.00, 0.0))
	_box(torso, Vector3(0.44, 0.50, 0.26), Vector3(0.0, 0.28, 0.0), p["shirt"])
	_box(torso, Vector3(0.40, 0.09, 0.25), Vector3(0.0, 0.05, 0.0), p["belt"])
	_box(torso, Vector3(0.50, 0.11, 0.27), Vector3(0.0, 0.50, 0.0), p["shirt"])

	# 头
	head = _node(torso, Vector3(0.0, 0.58, 0.0))
	_box(head, Vector3(0.26, 0.27, 0.26), Vector3(0.0, 0.15, 0.0), p["skin"])
	_box(head, Vector3(0.285, 0.09, 0.285), Vector3(0.0, 0.285, 0.0), p["hair"])
	_box(head, Vector3(0.285, 0.17, 0.055), Vector3(0.0, 0.20, 0.13), p["hair"])
	var eye_col: Color = p["eye"]
	var eye_em: Color = p.get("eye_glow", Color(0, 0, 0))
	_box(head, Vector3(0.05, 0.04, 0.02), Vector3(-0.062, 0.16, -0.132), eye_col, 0.0, 0.9, eye_em)
	_box(head, Vector3(0.05, 0.04, 0.02), Vector3(0.062, 0.16, -0.132), eye_col, 0.0, 0.9, eye_em)
	_box(head, Vector3(0.11, 0.035, 0.02), Vector3(0.0, 0.065, -0.132), p["mouth"])

	# 左臂（丧尸左袖撕烂，露出皮肤）
	arm_l = _node(torso, Vector3(-0.30, 0.46, 0.0))
	var sleeve_l: Color = p["sleeve"] if kind == "player" else p["skin"]
	_box(arm_l, Vector3(0.12, 0.30, 0.12), Vector3(0.0, -0.15, 0.0), sleeve_l)
	fore_l = _node(arm_l, Vector3(0.0, -0.30, 0.0))
	_box(fore_l, Vector3(0.11, 0.26, 0.11), Vector3(0.0, -0.13, 0.0), sleeve_l)
	_box(fore_l, Vector3(0.10, 0.12, 0.10), Vector3(0.0, -0.32, 0.0), p["skin"])

	# 右臂 + 手
	arm_r = _node(torso, Vector3(0.30, 0.46, 0.0))
	_box(arm_r, Vector3(0.12, 0.30, 0.12), Vector3(0.0, -0.15, 0.0), p["sleeve"])
	fore_r = _node(arm_r, Vector3(0.0, -0.30, 0.0))
	_box(fore_r, Vector3(0.11, 0.26, 0.11), Vector3(0.0, -0.13, 0.0), p["sleeve"])
	_box(fore_r, Vector3(0.10, 0.12, 0.10), Vector3(0.0, -0.32, 0.0), p["skin"])

	# 腿
	leg_l = _node(root_visual, Vector3(-0.11, 0.90, 0.0))
	_box(leg_l, Vector3(0.155, 0.42, 0.17), Vector3(0.0, -0.21, 0.0), p["pants"])
	shin_l = _node(leg_l, Vector3(0.0, -0.42, 0.0))
	_box(shin_l, Vector3(0.135, 0.36, 0.145), Vector3(0.0, -0.18, 0.0), p["pants"])
	_box(shin_l, Vector3(0.145, 0.12, 0.26), Vector3(0.0, -0.42, -0.045), p["boots"])

	leg_r = _node(root_visual, Vector3(0.11, 0.90, 0.0))
	_box(leg_r, Vector3(0.155, 0.42, 0.17), Vector3(0.0, -0.21, 0.0), p["pants"])
	shin_r = _node(leg_r, Vector3(0.0, -0.42, 0.0))
	_box(shin_r, Vector3(0.135, 0.36, 0.145), Vector3(0.0, -0.18, 0.0), p["pants"])
	_box(shin_r, Vector3(0.145, 0.12, 0.26), Vector3(0.0, -0.42, -0.045), p["boots"])

	# 丧尸：胸口血渍 + 破布条
	_box(torso, Vector3(0.22, 0.16, 0.022), Vector3(-0.06, 0.30, -0.135), p["blood"])
	_box(torso, Vector3(0.10, 0.12, 0.022), Vector3(0.14, 0.18, -0.135), p["blood"])
	_box(torso, Vector3(0.12, 0.20, 0.022), Vector3(0.02, 0.40, 0.135), p["blood"])
	if kind == "walker":
		# 破烂下摆
		_box(torso, Vector3(0.20, 0.16, 0.02), Vector3(-0.10, 0.02, -0.135), p["shirt_dark"])
		_box(torso, Vector3(0.14, 0.10, 0.02), Vector3(0.12, 0.03, 0.135), p["shirt_dark"])


func _build_player(p: Dictionary) -> void:
	# ———————— 骨盆（裤腰/胯，平滑放样）————————
	pelvis = _node(root_visual, Vector3(0.0, 0.90, 0.0))
	_smooth(pelvis, ModelKit.loft([
		Vector4(0.0, 0.0, -0.175, 0.0),
		Vector4(0.125, 0.100, -0.145, 0.0),
		Vector4(0.170, 0.122, -0.05, 0.0),
		Vector4(0.176, 0.126, 0.03, 0.0),
		Vector4(0.162, 0.118, 0.085, 0.0),
		Vector4(0.0, 0.0, 0.105, 0.0),
	], 16), p["pants"])

	# ———————— 躯干（一整块平滑放样：腰→胸→肩→颈）————————
	torso = _node(root_visual, Vector3(0.0, 1.00, 0.0))
	_smooth(torso, ModelKit.loft([
		Vector4(0.0, 0.0, -0.055, 0.0),
		Vector4(0.150, 0.112, -0.03, 0.0),
		Vector4(0.172, 0.124, 0.06, 0.0),
		Vector4(0.190, 0.132, 0.17, 0.0),
		Vector4(0.218, 0.143, 0.30, 0.0),
		Vector4(0.238, 0.146, 0.40, 0.0),
		Vector4(0.236, 0.138, 0.455, 0.0),
		Vector4(0.190, 0.118, 0.505, 0.0),
		Vector4(0.112, 0.092, 0.545, 0.0),
		Vector4(0.068, 0.068, 0.575, 0.0),
		Vector4(0.064, 0.064, 0.61, 0.0),
		Vector4(0.0, 0.0, 0.625, 0.0),
	], 18), p["shirt"])
	# 腰带（一圈鼓起的带子）+ 带扣 + 右腰小包
	_smooth(torso, ModelKit.loft([
		Vector4(0.0, 0.0, 0.005, 0.0),
		Vector4(0.172, 0.124, 0.02, 0.0),
		Vector4(0.190, 0.140, 0.05, 0.0),
		Vector4(0.186, 0.136, 0.085, 0.0),
		Vector4(0.168, 0.122, 0.10, 0.0),
		Vector4(0.0, 0.0, 0.112, 0.0),
	], 18), p["belt"], Vector3.ZERO, 0.85)
	_cbox(torso, Vector3(0.06, 0.05, 0.026), Vector3(0.0, 0.052, -0.143), p["metal"], 0.012, 0.5, 0.45)
	_cbox(torso, Vector3(0.085, 0.10, 0.068), Vector3(0.152, -0.01, -0.055), p["pack_dark"], 0.03)
	# 拉链
	_cbox(torso, Vector3(0.026, 0.34, 0.018), Vector3(0.0, 0.30, -0.133), p["shirt_dark"], 0.006)
	# 立领（贴脖子的窄领，里面露出脖子）
	_smooth(torso, ModelKit.loft([
		Vector4(0.088, 0.086, 0.520, 0.004),
		Vector4(0.099, 0.094, 0.540, 0.004),
		Vector4(0.099, 0.094, 0.566, 0.006),
		Vector4(0.090, 0.085, 0.584, 0.006),
	], 18), p["shirt_light"], Vector3.ZERO, 0.9)

	# ———————— 脖子（露出衣领的一小段，平滑放样）————————
	_smooth(torso, ModelKit.loft([
		Vector4(0.0, 0.0, 0.560, 0.0),
		Vector4(0.056, 0.056, 0.580, 0.0),
		Vector4(0.057, 0.057, 0.625, 0.0),
		Vector4(0.060, 0.060, 0.660, 0.0),
		Vector4(0.0, 0.0, 0.678, 0.0),
	], 14), p["skin"], Vector3.ZERO, 0.85)

	# ———————— 头（圆润的蛋形头：颧骨略宽、下颌圆收，平滑放样）————————
	head = _node(torso, Vector3(0.0, 0.605, 0.0))
	_smooth(head, ModelKit.loft([
		Vector4(0.0, 0.0, 0.006, -0.004),
		Vector4(0.060, 0.068, 0.028, -0.018),
		Vector4(0.096, 0.100, 0.070, -0.008),
		Vector4(0.116, 0.118, 0.122, -0.002),
		Vector4(0.123, 0.127, 0.185, 0.002),
		Vector4(0.118, 0.123, 0.240, 0.006),
		Vector4(0.100, 0.108, 0.288, 0.010),
		Vector4(0.060, 0.066, 0.314, 0.010),
		Vector4(0.0, 0.0, 0.323, 0.010),
	], 18), p["skin"])
	# 头发：贴合头型的一顶发壳（绕发旋轴前高后低、略偏分，露额头）+ 后脑发团 + 鬓角
	var hair_top := _node(head, Vector3(0.0, 0.268, 0.008))
	hair_top.rotation = Vector3(0.17, 0.0, 0.05)
	_smooth(hair_top, ModelKit.loft([
		Vector4(0.126, 0.134, -0.030, -0.002),
		Vector4(0.127, 0.136, -0.002, 0.000),
		Vector4(0.114, 0.124, 0.030, 0.002),
		Vector4(0.078, 0.086, 0.056, 0.004),
		Vector4(0.0, 0.0, 0.076, 0.004),
	], 18), p["hair"], Vector3.ZERO, 0.95)
	_smooth(head, ModelKit.loft([
		Vector4(0.0, 0.0, 0.055, 0.088),
		Vector4(0.074, 0.042, 0.085, 0.090),
		Vector4(0.121, 0.066, 0.140, 0.088),
		Vector4(0.124, 0.070, 0.195, 0.086),
		Vector4(0.116, 0.068, 0.250, 0.082),
		Vector4(0.086, 0.058, 0.292, 0.070),
		Vector4(0.0, 0.0, 0.310, 0.060),
	], 18), p["hair"], Vector3.ZERO, 0.95)
	_smooth(head, ModelKit.ellipsoid(0.015, 0.042, 0.030, Vector3(-0.114, 0.234, -0.016), 5, 10), p["hair"], Vector3.ZERO, 0.95)
	_smooth(head, ModelKit.ellipsoid(0.015, 0.042, 0.030, Vector3(0.114, 0.234, -0.016), 5, 10), p["hair"], Vector3.ZERO, 0.95)
	# 耳朵（贴在头两侧，露出耳廓）
	_smooth(head, ModelKit.ellipsoid(0.020, 0.038, 0.028, Vector3(-0.121, 0.183, 0.008), 6, 12), p["skin"])
	_smooth(head, ModelKit.ellipsoid(0.020, 0.038, 0.028, Vector3(0.121, 0.183, 0.008), 6, 12), p["skin"])
	_smooth(head, ModelKit.ellipsoid(0.009, 0.022, 0.014, Vector3(-0.133, 0.182, 0.004), 4, 8), p["skin_shade"])
	_smooth(head, ModelKit.ellipsoid(0.009, 0.022, 0.014, Vector3(0.133, 0.182, 0.004), 4, 8), p["skin_shade"])
	# 眉毛（两段：主眉 + 外侧下垂眉尾，读起来是自然的弧形眉）
	_cbox(head, Vector3(0.044, 0.0105, 0.014), Vector3(-0.042, 0.232, -0.110), p["brow"], 0.004, 0.0, 0.9, Vector3(0.0, 0.0, 0.02))
	_cbox(head, Vector3(0.044, 0.0105, 0.014), Vector3(0.042, 0.232, -0.110), p["brow"], 0.004, 0.0, 0.9, Vector3(0.0, 0.0, -0.02))
	_cbox(head, Vector3(0.026, 0.009, 0.012), Vector3(-0.069, 0.228, -0.099), p["brow"], 0.004, 0.0, 0.9, Vector3(0.0, 0.0, 0.14))
	_cbox(head, Vector3(0.026, 0.009, 0.012), Vector3(0.069, 0.228, -0.099), p["brow"], 0.004, 0.0, 0.9, Vector3(0.0, 0.0, -0.14))
	# 眼窝阴影（在眼睛周围垫一层略深的肤色，让眼睛不“浮”在脸上）
	_smooth(head, ModelKit.ellipsoid(0.029, 0.020, 0.008, Vector3(-0.047, 0.202, -0.111), 5, 12), p["skin_mid"])
	_smooth(head, ModelKit.ellipsoid(0.029, 0.020, 0.008, Vector3(0.047, 0.202, -0.111), 5, 12), p["skin_mid"])
	# 眼白 + 棕色虹膜 + 瞳孔 + 高光（两眼同高、瞳孔居中，正视前方）
	_smooth(head, ModelKit.ellipsoid(0.0195, 0.0135, 0.010, Vector3(-0.047, 0.199, -0.1135), 6, 12), p["eye_white"], Vector3.ZERO, 0.78)
	_smooth(head, ModelKit.ellipsoid(0.0195, 0.0135, 0.010, Vector3(0.047, 0.199, -0.1135), 6, 12), p["eye_white"], Vector3.ZERO, 0.78)
	_smooth(head, ModelKit.ellipsoid(0.0124, 0.0120, 0.0080, Vector3(-0.0468, 0.1990, -0.1186), 5, 10), p["iris"], Vector3.ZERO, 0.62)
	_smooth(head, ModelKit.ellipsoid(0.0124, 0.0120, 0.0080, Vector3(0.0468, 0.1990, -0.1186), 5, 10), p["iris"], Vector3.ZERO, 0.62)
	_smooth(head, ModelKit.ellipsoid(0.0068, 0.0078, 0.005, Vector3(-0.0468, 0.1990, -0.1212), 4, 8), p["eye"], Vector3.ZERO, 0.5)
	_smooth(head, ModelKit.ellipsoid(0.0068, 0.0078, 0.005, Vector3(0.0468, 0.1990, -0.1212), 4, 8), p["eye"], Vector3.ZERO, 0.5)
	_smooth(head, ModelKit.ellipsoid(0.0026, 0.0026, 0.0022, Vector3(-0.0498, 0.2020, -0.1235), 4, 8), p["eye_white"], Vector3.ZERO, 0.75)
	_smooth(head, ModelKit.ellipsoid(0.0026, 0.0026, 0.0022, Vector3(0.0438, 0.2020, -0.1235), 4, 8), p["eye_white"], Vector3.ZERO, 0.75)
	# 上眼睑线（细细一条深肤色弧线，压住眼白上缘）
	_cbox(head, Vector3(0.042, 0.006, 0.013), Vector3(-0.047, 0.212, -0.112), p["brow"], 0.003, 0.0, 0.9, Vector3(0.0, 0.0, -0.06))
	_cbox(head, Vector3(0.042, 0.006, 0.013), Vector3(0.047, 0.212, -0.112), p["brow"], 0.003, 0.0, 0.9, Vector3(0.0, 0.0, 0.06))
	# 鼻子：鼻梁 + 鼻头 + 两侧鼻翼（同肤色略深，靠光照出立体，不再有一块发白的圆球）
	_smooth(head, ModelKit.ellipsoid(0.0105, 0.034, 0.015, Vector3(0.0, 0.180, -0.115), 6, 10), p["skin_shade"])
	_smooth(head, ModelKit.ellipsoid(0.0155, 0.0135, 0.015, Vector3(0.0, 0.151, -0.121), 6, 12), p["skin_shade"])
	_smooth(head, ModelKit.ellipsoid(0.0085, 0.0080, 0.010, Vector3(-0.0135, 0.145, -0.118), 4, 8), p["skin_shade"])
	_smooth(head, ModelKit.ellipsoid(0.0085, 0.0080, 0.010, Vector3(0.0135, 0.145, -0.118), 4, 8), p["skin_shade"])
	# 嘴：上唇 + 唇线 + 下唇（贴近肤色，只留一点唇形）
	_smooth(head, ModelKit.ellipsoid(0.027, 0.0062, 0.010, Vector3(0.0, 0.107, -0.110), 5, 12), p["lip"])
	_smooth(head, ModelKit.ellipsoid(0.030, 0.0028, 0.008, Vector3(0.0, 0.1025, -0.1140), 4, 12), p["mouth"])
	_smooth(head, ModelKit.ellipsoid(0.022, 0.0065, 0.010, Vector3(0.0, 0.095, -0.109), 5, 12), p["lip_light"])

	# ———————— 左臂（肩球 + 圆头袖管 + 肘球 + 卷袖口 + 前臂 + 手 + 拇指）————————
	arm_l = _node(torso, Vector3(-0.234, 0.446, 0.0))
	_smooth(arm_l, ModelKit.ellipsoid(0.062, 0.058, 0.070, Vector3(0.0, -0.002, 0.0)), p["shirt"])
	_smooth(arm_l, ModelKit.bone(0.062, 0.054, 0.27, 12), p["sleeve"])
	fore_l = _node(arm_l, Vector3(0.0, -0.27, 0.0))
	_smooth(fore_l, ModelKit.ellipsoid(0.054, 0.053, 0.057, Vector3.ZERO), p["sleeve"])
	_smooth(fore_l, ModelKit.loft([
		Vector4(0.0, 0.0, 0.060, 0.0),
		Vector4(0.052, 0.052, 0.046, 0.0),
		Vector4(0.064, 0.064, 0.018, 0.0),
		Vector4(0.064, 0.064, -0.012, 0.0),
		Vector4(0.050, 0.050, -0.038, 0.0),
		Vector4(0.0, 0.0, -0.050, 0.0),
	], 12), p["sleeve_light"])
	_smooth(fore_l, ModelKit.bone(0.050, 0.040, 0.22, 12), p["skin"])
	_smooth(fore_l, ModelKit.ellipsoid(0.042, 0.055, 0.050, Vector3(0.0, -0.262, -0.008), 6, 12), p["skin"])
	_smooth(fore_l, ModelKit.ellipsoid(0.020, 0.032, 0.024, Vector3(0.042, -0.245, -0.030), 5, 8), p["skin"])

	# ———————— 右臂 + 手 + 柴刀 ————————
	arm_r = _node(torso, Vector3(0.234, 0.446, 0.0))
	_smooth(arm_r, ModelKit.ellipsoid(0.062, 0.058, 0.070, Vector3(0.0, -0.002, 0.0)), p["shirt"])
	_smooth(arm_r, ModelKit.bone(0.062, 0.054, 0.27, 12), p["sleeve"])
	fore_r = _node(arm_r, Vector3(0.0, -0.27, 0.0))
	_smooth(fore_r, ModelKit.ellipsoid(0.054, 0.053, 0.057, Vector3.ZERO), p["sleeve"])
	_smooth(fore_r, ModelKit.loft([
		Vector4(0.0, 0.0, 0.060, 0.0),
		Vector4(0.052, 0.052, 0.046, 0.0),
		Vector4(0.064, 0.064, 0.018, 0.0),
		Vector4(0.064, 0.064, -0.012, 0.0),
		Vector4(0.050, 0.050, -0.038, 0.0),
		Vector4(0.0, 0.0, -0.050, 0.0),
	], 12), p["sleeve_light"])
	_smooth(fore_r, ModelKit.bone(0.050, 0.040, 0.22, 12), p["skin"])
	_smooth(fore_r, ModelKit.ellipsoid(0.042, 0.055, 0.050, Vector3(0.0, -0.262, -0.008), 6, 12), p["skin"])
	_smooth(fore_r, ModelKit.ellipsoid(0.020, 0.032, 0.024, Vector3(-0.042, -0.245, -0.030), 5, 8), p["skin"])
	var hand_r := _node(fore_r, Vector3(0.0, -0.262, 0.0))
	weapon = _node(hand_r, Vector3(0.0, -0.05, 0.0))
	_cbox(weapon, Vector3(0.054, 0.055, 0.078), Vector3(0.0, 0.135, 0.0), p["grip"], 0.015)
	_cbox(weapon, Vector3(0.05, 0.21, 0.058), Vector3(0.0, 0.025, 0.0), p["grip"], 0.018)
	for gy in [-0.03, 0.03, 0.09]:
		_cbox(weapon, Vector3(0.056, 0.022, 0.064), Vector3(0.0, gy, 0.0), p["wrap"], 0.008)
	_cbox(weapon, Vector3(0.048, 0.042, 0.155), Vector3(0.0, -0.085, 0.0), p["metal"], 0.015, 0.5, 0.45)
	var blade := MeshInstance3D.new()
	blade.mesh = ModelKit.extrude_polygon(PackedVector2Array([
		Vector2(0.05, 0.0), Vector2(0.056, -0.44), Vector2(0.03, -0.60), Vector2(-0.04, -0.665),
		Vector2(-0.085, -0.60), Vector2(-0.10, -0.44), Vector2(-0.088, -0.22), Vector2(-0.062, -0.03), Vector2(-0.055, 0.0),
	]), 0.026)
	blade.material_override = _mat(p["blade"], 0.30, 0.65)
	blade.rotation.y = PI * 0.5
	blade.position = Vector3(0.0, -0.105, 0.0)
	weapon.add_child(blade)

	# ———————— 腿（圆头大腿 + 膝球 + 小腿 + 放样靴子 + 靴口 + 鞋底）————————
	for side in [-1, 1]:
		var leg := _node(root_visual, Vector3(0.10 * side, 0.90, 0.0))
		leg.rotation.y = -0.10 * side  # 玩家脚尖微微外八（左腿 side=-1 → +0.10）
		_smooth(leg, ModelKit.bone(0.102, 0.076, 0.40, 14), p["pants"])
		_smooth(leg, ModelKit.ellipsoid(0.079, 0.076, 0.082, Vector3(0.0, -0.40, 0.0), 6, 12), p["pants_dark"])
		var shin := _node(leg, Vector3(0.0, -0.40, 0.0))
		_smooth(shin, ModelKit.bone(0.074, 0.068, 0.22, 14), p["pants"])
		# 靴身（靴筒 → 脚背 → 鞋头）
		_smooth(shin, ModelKit.loft([
			Vector4(0.0, 0.0, -0.150, 0.0),
			Vector4(0.070, 0.076, -0.172, 0.0),
			Vector4(0.082, 0.088, -0.225, 0.0),
			Vector4(0.080, 0.088, -0.285, -0.004),
			Vector4(0.080, 0.100, -0.345, -0.018),
			Vector4(0.082, 0.126, -0.400, -0.040),
			Vector4(0.084, 0.148, -0.440, -0.055),
			Vector4(0.078, 0.150, -0.466, -0.057),
			Vector4(0.058, 0.128, -0.482, -0.055),
			Vector4(0.0, 0.0, -0.488, -0.053),
		], 14), p["boots"])
		# 靴口卷边
		_smooth(shin, ModelKit.loft([
			Vector4(0.0, 0.0, -0.168, 0.0),
			Vector4(0.078, 0.084, -0.180, 0.0),
			Vector4(0.094, 0.100, -0.196, 0.0),
			Vector4(0.094, 0.100, -0.214, 0.0),
			Vector4(0.080, 0.086, -0.230, 0.0),
			Vector4(0.0, 0.0, -0.242, 0.0),
		], 14), p["boots_light"])
		# 鞋底
		_smooth(shin, ModelKit.loft([
			Vector4(0.0, 0.0, -0.452, -0.058),
			Vector4(0.068, 0.138, -0.462, -0.058),
			Vector4(0.088, 0.154, -0.476, -0.058),
			Vector4(0.088, 0.154, -0.494, -0.058),
			Vector4(0.080, 0.144, -0.503, -0.057),
			Vector4(0.0, 0.0, -0.507, -0.056),
		], 14), p["sole"])
		if side < 0:
			leg_l = leg
			shin_l = shin
		else:
			leg_r = leg
			shin_r = shin

	# ———————— 背包（贴着后背，倒角方盒 + 圆柱）————————
	_cbox(torso, Vector3(0.32, 0.40, 0.19), Vector3(0.0, 0.27, 0.185), p["pack"], 0.055)
	_cbox(torso, Vector3(0.345, 0.10, 0.21), Vector3(0.0, 0.48, 0.185), p["pack_dark"], 0.04)
	_cbox(torso, Vector3(0.22, 0.16, 0.06), Vector3(0.0, 0.17, 0.30), p["pack_dark"], 0.03)
	_cbox(torso, Vector3(0.055, 0.20, 0.12), Vector3(-0.185, 0.20, 0.19), p["pack_dark"], 0.025)
	_cbox(torso, Vector3(0.055, 0.20, 0.12), Vector3(0.185, 0.20, 0.19), p["pack_dark"], 0.025)
	for i in 3:
		var cyl_mesh := CylinderMesh.new()
		var rad := 0.070 if i == 0 else 0.074
		cyl_mesh.top_radius = rad
		cyl_mesh.bottom_radius = rad
		cyl_mesh.height = 0.42 if i == 0 else 0.04
		cyl_mesh.radial_segments = 14
		cyl_mesh.rings = 1
		var mi := MeshInstance3D.new()
		mi.mesh = cyl_mesh
		mi.material_override = _mat(p["roll"] if i == 0 else p["pack_dark"], 0.95)
		mi.rotation.z = PI * 0.5
		mi.position = Vector3(0.0 if i == 0 else (-0.12 if i == 1 else 0.12), 0.575, 0.185)
		torso.add_child(mi)
	_cbox(torso, Vector3(0.055, 0.045, 0.28), Vector3(-0.115, 0.535, 0.02), p["pack_dark"], 0.018)
	_cbox(torso, Vector3(0.055, 0.045, 0.28), Vector3(0.115, 0.535, 0.02), p["pack_dark"], 0.018)
	_cbox(torso, Vector3(0.048, 0.30, 0.022), Vector3(-0.112, 0.385, -0.130), p["pack_dark"], 0.01)
	_cbox(torso, Vector3(0.048, 0.30, 0.022), Vector3(0.112, 0.385, -0.130), p["pack_dark"], 0.01)
	_cbox(torso, Vector3(0.056, 0.036, 0.03), Vector3(-0.112, 0.31, -0.134), p["metal"], 0.01, 0.5, 0.5)
	_cbox(torso, Vector3(0.056, 0.036, 0.03), Vector3(0.112, 0.31, -0.134), p["metal"], 0.01, 0.5, 0.5)
	var can_mesh := CylinderMesh.new()
	can_mesh.top_radius = 0.046
	can_mesh.bottom_radius = 0.046
	can_mesh.height = 0.14
	can_mesh.radial_segments = 12
	can_mesh.rings = 1
	var canteen := MeshInstance3D.new()
	canteen.mesh = can_mesh
	canteen.material_override = _mat(p["metal"], 0.45, 0.55)
	canteen.position = Vector3(0.228, 0.12, 0.205)
	torso.add_child(canteen)
	_cbox(torso, Vector3(0.04, 0.035, 0.04), Vector3(0.228, 0.205, 0.205), p["pack_dark"], 0.012)


func _palette(k: String) -> Dictionary:
	if k == "player":
		return {
			"skin": Color(0.84, 0.66, 0.49), "skin_dark": Color(0.66, 0.50, 0.36), "skin_shade": Color(0.75, 0.57, 0.42), "skin_mid": Color(0.80, 0.62, 0.46),
			"hair": Color(0.17, 0.13, 0.10),
			"shirt": Color(0.32, 0.40, 0.25), "shirt_light": Color(0.42, 0.49, 0.32), "shirt_dark": Color(0.22, 0.28, 0.18),
			"sleeve": Color(0.31, 0.385, 0.245), "sleeve_light": Color(0.40, 0.47, 0.31),
			"belt": Color(0.20, 0.15, 0.10), "pants": Color(0.30, 0.35, 0.44), "pants_dark": Color(0.21, 0.25, 0.33),
			"boots": Color(0.28, 0.20, 0.13), "boots_light": Color(0.40, 0.30, 0.20), "sole": Color(0.10, 0.085, 0.07),
			"pack": Color(0.46, 0.36, 0.24), "pack_dark": Color(0.33, 0.25, 0.16), "roll": Color(0.58, 0.30, 0.20),
			"wrap": Color(0.42, 0.36, 0.27), "metal": Color(0.62, 0.60, 0.54),
			"grip": Color(0.24, 0.16, 0.10), "blade": Color(0.80, 0.82, 0.86),
			"eye": Color(0.06, 0.05, 0.05), "eye_white": Color(0.90, 0.88, 0.83), "iris": Color(0.30, 0.20, 0.12),
			"brow": Color(0.24, 0.18, 0.13), "lip": Color(0.70, 0.47, 0.37), "lip_light": Color(0.78, 0.55, 0.42),
			"mouth": Color(0.40, 0.22, 0.18), "blood": Color(0.30, 0.06, 0.05),
		}
	if k == "brute":
		return {
			"skin": Color(0.30, 0.37, 0.27), "hair": Color(0.08, 0.08, 0.07),
			"shirt": Color(0.25, 0.23, 0.21), "sleeve": Color(0.22, 0.20, 0.18),
			"shirt_dark": Color(0.18, 0.16, 0.15),
			"belt": Color(0.10, 0.09, 0.08), "pants": Color(0.17, 0.16, 0.15),
			"pants_dark": Color(0.13, 0.12, 0.12), "boots": Color(0.10, 0.09, 0.08),
			"eye": Color(1.0, 0.30, 0.12), "eye_glow": Color(1.0, 0.25, 0.08),
			"mouth": Color(0.22, 0.04, 0.04), "blood": Color(0.26, 0.05, 0.04),
		}
	return {
		"skin": Color(0.42, 0.50, 0.34), "hair": Color(0.10, 0.09, 0.08),
		"shirt": Color(0.47, 0.44, 0.37), "sleeve": Color(0.43, 0.40, 0.34),
		"shirt_dark": Color(0.36, 0.34, 0.29),
		"belt": Color(0.14, 0.12, 0.10), "pants": Color(0.28, 0.26, 0.24),
		"pants_dark": Color(0.22, 0.20, 0.19), "boots": Color(0.16, 0.14, 0.12),
		"eye": Color(1.0, 0.32, 0.14), "eye_glow": Color(1.0, 0.28, 0.10),
		"mouth": Color(0.20, 0.04, 0.04), "blood": Color(0.32, 0.05, 0.04),
	}


func _node(parent: Node3D, pos: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = pos
	parent.add_child(n)
	return n


func _mat(col: Color, rough: float = 0.92, metallic: float = 0.0, emission: Color = Color(0, 0, 0)) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metallic
	if emission.r + emission.g + emission.b > 0.001:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = 1.8
	mats.append(m)
	return m


func _smooth(parent: Node3D, mesh: ArrayMesh, col: Color, pos: Vector3 = Vector3.ZERO, rough: float = 0.85,
		metallic: float = 0.0, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(col, rough, metallic)
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _cbox(parent: Node3D, size: Vector3, pos: Vector3, col: Color, bevel: float = 0.03, metallic: float = 0.0, rough: float = 0.9,
		rot: Vector3 = Vector3.ZERO, emission: Color = Color(0, 0, 0)) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = ModelKit.chamfer_box(size, bevel)
	mi.material_override = _mat(col, rough, metallic, emission)
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


func _box(parent: Node3D, size: Vector3, pos: Vector3, col: Color, metallic: float = 0.0, rough: float = 0.92, emission: Color = Color(0, 0, 0)) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = _mat(col, rough, metallic, emission)
	mi.position = pos
	parent.add_child(mi)
	return mi


func play_attack(dur: float = 0.42) -> void:
	attack_t = dur
	attack_dur = dur


func play_hit() -> void:
	hit_t = 0.20


func die() -> void:
	dead = true
	_dead_t = 0.0
	attack_t = -1.0
	hit_t = 0.0


func set_alpha(a: float) -> void:
	for m in mats:
		var mm: StandardMaterial3D = m
		mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		var c := mm.albedo_color
		c.a = a
		mm.albedo_color = c


func _process(delta: float) -> void:
	if dead:
		_dead_t += delta
		var dp := clampf(_dead_t / 0.5, 0.0, 1.0)
		root_visual.rotation.x = 1.46 * (1.0 - pow(1.0 - dp, 2.0))
		root_visual.position.y = -0.06 * dp
		# 膝盖微软
		leg_l.rotation.x = -0.25 * dp
		leg_r.rotation.x = 0.18 * dp
		arm_l.rotation.x = 0.6 * dp
		arm_r.rotation.x = 0.75 * dp
		return

	_t += delta
	if run_ratio > 0.03:
		run_phase += delta * (7.0 + 5.0 * run_ratio)
	var sw := sin(run_phase) * 0.82 * run_ratio
	var r := run_ratio

	# 腿（玩家站立时左脚略前、右脚略后，配合脚尖外八）
	var leg_l_base := 0.035 if kind == "player" else 0.0
	var leg_r_base := -0.025 if kind == "player" else 0.0
	leg_l.rotation.x = sw + leg_l_base
	leg_r.rotation.x = -sw + leg_r_base
	shin_l.rotation.x = -maxf(0.0, -sin(run_phase)) * 0.85 * r
	shin_r.rotation.x = -maxf(0.0, sin(run_phase)) * 0.85 * r

	# 身体起伏 + 呼吸
	var breathe := sin(_t * 1.9)
	root_visual.position.y = absf(sin(run_phase)) * 0.05 * r + breathe * 0.008
	root_visual.rotation.x = 0.0

	# 手臂基础角（肘只能向前弯：前臂 rotation.x 为正 = 前臂向前）
	var a_l := 0.05 + breathe * 0.02
	var a_r := 0.10 + breathe * 0.02
	var f_l := 0.26
	var f_r := 0.40
	var z_l := -0.10
	var z_r := 0.12
	if kind != "player":
		a_l = 1.15
		a_r = 1.15
		f_l = -0.22
		f_r = -0.30
		z_l = 0.06
		z_r = -0.06
	a_l -= sw * 0.72
	a_r += sw * 0.72
	fore_l.rotation.x = f_l + maxf(0.0, sw) * 0.35
	fore_r.rotation.x = f_r + maxf(0.0, -sw) * 0.35

	# 躯干
	var lean := -0.12 * r - hunch
	var twist := 0.0
	if hit_t > 0.0:
		hit_t -= delta
		lean += 0.22 * sin(clampf(hit_t / 0.20, 0.0, 1.0) * PI)

	if attack_t > 0.0:
		attack_t -= delta
		var p := 1.0 - clampf(attack_t / attack_dur, 0.0, 1.0)
		if p < 0.34:
			var q := smoothstep(0.0, 0.34, p)
			arm_r.rotation = Vector3(a_r, 0.0, z_r).lerp(Vector3(-2.15, -0.25, -0.30), q)
			fore_r.rotation.x = lerpf(f_r, -0.55, q)
			twist = lerpf(0.0, 0.38, q)
		else:
			var q2 := smoothstep(0.34, 0.62, p)
			arm_r.rotation = Vector3(-2.15, -0.25, -0.30).lerp(Vector3(0.95, 0.25, 0.20), q2)
			fore_r.rotation.x = lerpf(-0.55, 0.15, q2)
			twist = lerpf(0.38, -0.55, q2)
		lean -= 0.16 * sin(p * PI)
	arm_l.rotation = Vector3(a_l, 0.0, z_l)
	if attack_t <= 0.0:
		arm_r.rotation = Vector3(a_r, 0.0, z_r)

	torso.rotation.x = lean
	torso.rotation.y = twist
	head.rotation.x = -lean * 0.55
	head.rotation.y = sin(_t * 0.55) * 0.07 if kind == "player" else 0.0
