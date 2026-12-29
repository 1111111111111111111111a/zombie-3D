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
	# ———————— 骨盆 ————————
	pelvis = _node(root_visual, Vector3(0.0, 0.90, 0.0))
	_cbox(pelvis, Vector3(0.35, 0.19, 0.245), Vector3(0.0, 0.0, 0.0), p["pants_dark"], 0.035)

	# ———————— 躯干（枢轴在腰 y=1.00）————————
	torso = _node(root_visual, Vector3(0.0, 1.00, 0.0))
	_cbox(torso, Vector3(0.345, 0.20, 0.235), Vector3(0.0, 0.11, 0.0), p["shirt_dark"], 0.03)      # 腰腹
	_cbox(torso, Vector3(0.455, 0.33, 0.265), Vector3(0.0, 0.34, 0.0), p["shirt"], 0.05)          # 胸
	_cbox(torso, Vector3(0.40, 0.10, 0.265), Vector3(0.0, 0.475, 0.0), p["shirt"], 0.03)          # 肩轭
	_cbox(torso, Vector3(0.155, 0.125, 0.245), Vector3(-0.275, 0.475, 0.0), p["shirt_light"], 0.035)  # 肩垫
	_cbox(torso, Vector3(0.155, 0.125, 0.245), Vector3(0.275, 0.475, 0.0), p["shirt_light"], 0.035)
	# 领子（后领 + 两片翻领）
	_cbox(torso, Vector3(0.27, 0.075, 0.07), Vector3(0.0, 0.545, 0.10), p["shirt_light"], 0.02)
	_cbox(torso, Vector3(0.075, 0.10, 0.035), Vector3(-0.078, 0.525, -0.13), p["shirt_light"], 0.012, 0.0, 0.9, Vector3(0.0, 0.0, -0.32))
	_cbox(torso, Vector3(0.075, 0.10, 0.035), Vector3(0.078, 0.525, -0.13), p["shirt_light"], 0.012, 0.0, 0.9, Vector3(0.0, 0.0, 0.32))
	# 拉链 + 胸袋
	_cbox(torso, Vector3(0.032, 0.36, 0.016), Vector3(0.0, 0.33, -0.132), p["shirt_dark"], 0.006)
	_cbox(torso, Vector3(0.11, 0.10, 0.016), Vector3(0.115, 0.36, -0.135), p["shirt_dark"], 0.008)
	# 腰带 + 带扣 + 腰包
	_cbox(torso, Vector3(0.375, 0.075, 0.255), Vector3(0.0, 0.03, 0.0), p["belt"], 0.02)
	_cbox(torso, Vector3(0.075, 0.06, 0.03), Vector3(0.0, 0.03, -0.128), p["metal"], 0.012, 0.5, 0.45)
	_cbox(torso, Vector3(0.10, 0.115, 0.085), Vector3(0.165, -0.02, -0.06), p["pack_dark"], 0.025)

	# ———————— 头（枢轴在颈根，torso 局部 y=0.58）————————
	head = _node(torso, Vector3(0.0, 0.58, 0.0))
	head.scale = Vector3(1.12, 1.12, 1.12)
	_cbox(head, Vector3(0.125, 0.11, 0.125), Vector3(0.0, 0.02, 0.0), p["skin_dark"], 0.02)       # 脖子
	_cbox(head, Vector3(0.255, 0.255, 0.25), Vector3(0.0, 0.175, 0.0), p["skin"], 0.045)          # 头
	# 头发：顶盖 + 后脑 + 鬓角 + 刘海
	_cbox(head, Vector3(0.275, 0.105, 0.27), Vector3(0.0, 0.305, 0.005), p["hair"], 0.035)
	_cbox(head, Vector3(0.275, 0.17, 0.075), Vector3(0.0, 0.225, 0.115), p["hair"], 0.025)
	_cbox(head, Vector3(0.035, 0.10, 0.06), Vector3(-0.128, 0.235, -0.045), p["hair"], 0.01)
	_cbox(head, Vector3(0.035, 0.10, 0.06), Vector3(0.128, 0.235, -0.045), p["hair"], 0.01)
	_cbox(head, Vector3(0.22, 0.05, 0.05), Vector3(-0.012, 0.285, -0.118), p["hair"], 0.012)
	# 耳朵
	_cbox(head, Vector3(0.03, 0.075, 0.055), Vector3(-0.14, 0.175, 0.005), p["skin_dark"], 0.01)
	_cbox(head, Vector3(0.03, 0.075, 0.055), Vector3(0.14, 0.175, 0.005), p["skin_dark"], 0.01)
	# 眉毛 / 眼白 / 瞳孔 / 鼻子 / 嘴 / 下巴胡茬
	_cbox(head, Vector3(0.065, 0.02, 0.02), Vector3(-0.062, 0.224, -0.128), p["hair"], 0.0, 0.0, 0.9, Vector3(0.0, 0.0, -0.14))
	_cbox(head, Vector3(0.065, 0.02, 0.02), Vector3(0.062, 0.224, -0.128), p["hair"], 0.0, 0.0, 0.9, Vector3(0.0, 0.0, 0.14))
	_cbox(head, Vector3(0.058, 0.042, 0.016), Vector3(-0.062, 0.187, -0.124), p["eye_white"], 0.0)
	_cbox(head, Vector3(0.058, 0.042, 0.016), Vector3(0.062, 0.187, -0.124), p["eye_white"], 0.0)
	_cbox(head, Vector3(0.03, 0.036, 0.016), Vector3(-0.058, 0.184, -0.13), p["eye"], 0.0)
	_cbox(head, Vector3(0.03, 0.036, 0.016), Vector3(0.058, 0.184, -0.13), p["eye"], 0.0)
	_cbox(head, Vector3(0.04, 0.065, 0.035), Vector3(0.0, 0.152, -0.132), p["skin_dark"], 0.012)
	_cbox(head, Vector3(0.09, 0.02, 0.016), Vector3(0.0, 0.09, -0.126), p["mouth"], 0.0)
	_cbox(head, Vector3(0.17, 0.035, 0.016), Vector3(0.0, 0.055, -0.124), p["skin_dark"], 0.0)

	# ———————— 左臂（卷袖 + 露前臂 + 腕带）————————
	arm_l = _node(torso, Vector3(-0.30, 0.46, 0.0))
	_cbox(arm_l, Vector3(0.12, 0.26, 0.125), Vector3(0.0, -0.15, 0.0), p["sleeve"], 0.03)
	_cbox(arm_l, Vector3(0.14, 0.055, 0.145), Vector3(0.0, -0.28, 0.0), p["sleeve_light"], 0.02)     # 卷起的袖口
	fore_l = _node(arm_l, Vector3(0.0, -0.30, 0.0))
	_cbox(fore_l, Vector3(0.125, 0.07, 0.13), Vector3(0.0, -0.03, 0.0), p["sleeve_light"], 0.02)
	_cbox(fore_l, Vector3(0.095, 0.19, 0.10), Vector3(0.0, -0.15, 0.0), p["skin"], 0.025)
	_cbox(fore_l, Vector3(0.105, 0.07, 0.11), Vector3(0.0, -0.245, 0.0), p["wrap"], 0.02)            # 腕带
	_cbox(fore_l, Vector3(0.095, 0.09, 0.105), Vector3(0.0, -0.315, -0.005), p["skin"], 0.025)       # 手
	_cbox(fore_l, Vector3(0.04, 0.055, 0.05), Vector3(0.058, -0.30, -0.03), p["skin"], 0.015)        # 拇指

	# ———————— 右臂 + 手 + 柴刀 ————————
	arm_r = _node(torso, Vector3(0.30, 0.46, 0.0))
	_cbox(arm_r, Vector3(0.12, 0.26, 0.125), Vector3(0.0, -0.15, 0.0), p["sleeve"], 0.03)
	_cbox(arm_r, Vector3(0.14, 0.055, 0.145), Vector3(0.0, -0.28, 0.0), p["sleeve_light"], 0.02)
	fore_r = _node(arm_r, Vector3(0.0, -0.30, 0.0))
	_cbox(fore_r, Vector3(0.125, 0.07, 0.13), Vector3(0.0, -0.03, 0.0), p["sleeve_light"], 0.02)
	_cbox(fore_r, Vector3(0.095, 0.19, 0.10), Vector3(0.0, -0.15, 0.0), p["skin"], 0.025)
	_cbox(fore_r, Vector3(0.105, 0.07, 0.11), Vector3(0.0, -0.245, 0.0), p["wrap"], 0.02)
	_cbox(fore_r, Vector3(0.095, 0.09, 0.105), Vector3(0.0, -0.315, -0.005), p["skin"], 0.025)
	_cbox(fore_r, Vector3(0.04, 0.055, 0.05), Vector3(-0.058, -0.30, -0.03), p["skin"], 0.015)
	var hand_r := _node(fore_r, Vector3(0.0, -0.31, 0.0))
	weapon = _node(hand_r, Vector3(0.0, -0.02, 0.0))
	_cbox(weapon, Vector3(0.054, 0.055, 0.078), Vector3(0.0, 0.135, 0.0), p["grip"], 0.015)          # 柄尾
	_cbox(weapon, Vector3(0.05, 0.21, 0.058), Vector3(0.0, 0.025, 0.0), p["grip"], 0.018)            # 握柄
	for gy in [-0.03, 0.03, 0.09]:
		_cbox(weapon, Vector3(0.056, 0.022, 0.064), Vector3(0.0, gy, 0.0), p["wrap"], 0.008)          # 缠带
	_cbox(weapon, Vector3(0.048, 0.042, 0.155), Vector3(0.0, -0.085, 0.0), p["metal"], 0.015, 0.5, 0.45)  # 护手
	var blade := MeshInstance3D.new()
	blade.mesh = ModelKit.extrude_polygon(PackedVector2Array([
		Vector2(0.05, 0.0), Vector2(0.056, -0.44), Vector2(0.03, -0.60), Vector2(-0.04, -0.665),
		Vector2(-0.085, -0.60), Vector2(-0.10, -0.44), Vector2(-0.088, -0.22), Vector2(-0.062, -0.03), Vector2(-0.055, 0.0),
	]), 0.026)
	blade.material_override = _mat(p["blade"], 0.30, 0.65)
	blade.rotation.y = PI * 0.5
	blade.position = Vector3(0.0, -0.105, 0.0)
	weapon.add_child(blade)

	# ———————— 腿 + 靴子 ————————
	for side in [-1, 1]:
		var leg := _node(root_visual, Vector3(0.11 * side, 0.90, 0.0))
		_cbox(leg, Vector3(0.175, 0.42, 0.19), Vector3(0.0, -0.21, 0.0), p["pants"], 0.04)
		_cbox(leg, Vector3(0.05, 0.14, 0.14), Vector3(0.088 * side, -0.25, 0.0), p["pants_dark"], 0.015)     # 工装侧袋
		_cbox(leg, Vector3(0.172, 0.10, 0.188), Vector3(0.0, -0.40, -0.006), p["pants_dark"], 0.035)         # 膝部补强
		var shin := _node(leg, Vector3(0.0, -0.42, 0.0))
		_cbox(shin, Vector3(0.15, 0.30, 0.16), Vector3(0.0, -0.145, 0.0), p["pants"], 0.035)
		_cbox(shin, Vector3(0.166, 0.05, 0.176), Vector3(0.0, -0.262, 0.0), p["boots_light"], 0.018)         # 靴口
		_cbox(shin, Vector3(0.158, 0.14, 0.168), Vector3(0.0, -0.35, 0.0), p["boots"], 0.03)                 # 靴筒
		_cbox(shin, Vector3(0.162, 0.105, 0.275), Vector3(0.0, -0.412, -0.058), p["boots"], 0.032)           # 鞋面
		_cbox(shin, Vector3(0.15, 0.08, 0.085), Vector3(0.0, -0.418, -0.175), p["boots_light"], 0.028)       # 鞋头
		_cbox(shin, Vector3(0.172, 0.034, 0.29), Vector3(0.0, -0.468, -0.058), p["sole"], 0.012)             # 鞋底
		if side < 0:
			leg_l = leg
			shin_l = shin
		else:
			leg_r = leg
			shin_r = shin

	# ———————— 背包 ————————
	_cbox(torso, Vector3(0.34, 0.42, 0.20), Vector3(0.0, 0.27, 0.215), p["pack"], 0.045)
	_cbox(torso, Vector3(0.365, 0.095, 0.225), Vector3(0.0, 0.495, 0.215), p["pack_dark"], 0.03)          # 顶盖
	_cbox(torso, Vector3(0.24, 0.17, 0.075), Vector3(0.0, 0.16, 0.335), p["pack_dark"], 0.025)           # 后袋
	_cbox(torso, Vector3(0.06, 0.22, 0.14), Vector3(-0.195, 0.20, 0.22), p["pack_dark"], 0.02)           # 左侧袋
	_cbox(torso, Vector3(0.06, 0.22, 0.14), Vector3(0.195, 0.20, 0.22), p["pack_dark"], 0.02)            # 右侧袋
	# 睡袋卷横绑在背包顶上 + 两道绑带
	for i in 3:
		var cyl_mesh := CylinderMesh.new()
		var rad := 0.075 if i == 0 else 0.079
		cyl_mesh.top_radius = rad
		cyl_mesh.bottom_radius = rad
		cyl_mesh.height = 0.46 if i == 0 else 0.04
		cyl_mesh.radial_segments = 10
		cyl_mesh.rings = 1
		var mi := MeshInstance3D.new()
		mi.mesh = cyl_mesh
		mi.material_override = _mat(p["roll"] if i == 0 else p["pack_dark"], 0.95)
		mi.rotation.z = PI * 0.5
		mi.position = Vector3(0.0 if i == 0 else (-0.13 if i == 1 else 0.13), 0.60, 0.215)
		torso.add_child(mi)
	# 肩带（过肩 + 胸前竖带 + 卡扣）
	_cbox(torso, Vector3(0.06, 0.05, 0.30), Vector3(-0.125, 0.56, 0.03), p["pack_dark"], 0.018)
	_cbox(torso, Vector3(0.06, 0.05, 0.30), Vector3(0.125, 0.56, 0.03), p["pack_dark"], 0.018)
	_cbox(torso, Vector3(0.055, 0.32, 0.022), Vector3(-0.125, 0.40, -0.136), p["pack_dark"], 0.01)
	_cbox(torso, Vector3(0.055, 0.32, 0.022), Vector3(0.125, 0.40, -0.136), p["pack_dark"], 0.01)
	_cbox(torso, Vector3(0.062, 0.04, 0.03), Vector3(-0.125, 0.33, -0.14), p["metal"], 0.01, 0.5, 0.5)
	_cbox(torso, Vector3(0.062, 0.04, 0.03), Vector3(0.125, 0.33, -0.14), p["metal"], 0.01, 0.5, 0.5)
	# 水壶（挂在右侧）
	var can_mesh := CylinderMesh.new()
	can_mesh.top_radius = 0.048
	can_mesh.bottom_radius = 0.048
	can_mesh.height = 0.15
	can_mesh.radial_segments = 10
	can_mesh.rings = 1
	var canteen := MeshInstance3D.new()
	canteen.mesh = can_mesh
	canteen.material_override = _mat(p["metal"], 0.45, 0.55)
	canteen.position = Vector3(0.24, 0.13, 0.245)
	torso.add_child(canteen)
	_cbox(torso, Vector3(0.04, 0.035, 0.04), Vector3(0.24, 0.222, 0.245), p["pack_dark"], 0.012)


func _palette(k: String) -> Dictionary:
	if k == "player":
		return {
			"skin": Color(0.84, 0.66, 0.49), "skin_dark": Color(0.66, 0.50, 0.36),
			"hair": Color(0.17, 0.13, 0.10),
			"shirt": Color(0.32, 0.40, 0.25), "shirt_light": Color(0.42, 0.49, 0.32), "shirt_dark": Color(0.22, 0.28, 0.18),
			"sleeve": Color(0.29, 0.36, 0.23), "sleeve_light": Color(0.40, 0.47, 0.31),
			"belt": Color(0.20, 0.15, 0.10), "pants": Color(0.30, 0.35, 0.44), "pants_dark": Color(0.21, 0.25, 0.33),
			"boots": Color(0.28, 0.20, 0.13), "boots_light": Color(0.40, 0.30, 0.20), "sole": Color(0.10, 0.085, 0.07),
			"pack": Color(0.46, 0.36, 0.24), "pack_dark": Color(0.33, 0.25, 0.16), "roll": Color(0.58, 0.30, 0.20),
			"wrap": Color(0.42, 0.36, 0.27), "metal": Color(0.62, 0.60, 0.54),
			"grip": Color(0.24, 0.16, 0.10), "blade": Color(0.80, 0.82, 0.86),
			"eye": Color(0.06, 0.05, 0.05), "eye_white": Color(0.90, 0.88, 0.83),
			"mouth": Color(0.30, 0.15, 0.13), "blood": Color(0.30, 0.06, 0.05),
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

	# 腿
	leg_l.rotation.x = sw
	leg_r.rotation.x = -sw
	shin_l.rotation.x = -maxf(0.0, -sin(run_phase)) * 0.85 * r
	shin_r.rotation.x = -maxf(0.0, sin(run_phase)) * 0.85 * r

	# 身体起伏 + 呼吸
	root_visual.position.y = absf(sin(run_phase)) * 0.05 * r + sin(_t * 1.9) * 0.008
	root_visual.rotation.x = 0.0

	# 手臂基础角
	var base_x := 0.24
	if kind != "player":
		base_x = 1.15
	var a_l := base_x - sw * 0.72
	var a_r := base_x + sw * 0.72
	fore_l.rotation.x = -0.22 - maxf(0.0, sw) * 0.35
	fore_r.rotation.x = -0.30 - maxf(0.0, -sw) * 0.35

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
			arm_r.rotation = Vector3(base_x, 0.0, 0.0).lerp(Vector3(-2.15, -0.25, -0.30), q)
			fore_r.rotation.x = lerpf(-0.30, -0.55, q)
			twist = lerpf(0.0, 0.38, q)
		else:
			var q2 := smoothstep(0.34, 0.62, p)
			arm_r.rotation = Vector3(-2.15, -0.25, -0.30).lerp(Vector3(0.95, 0.25, 0.20), q2)
			fore_r.rotation.x = lerpf(-0.55, 0.15, q2)
			twist = lerpf(0.38, -0.55, q2)
		lean -= 0.16 * sin(p * PI)
	arm_l.rotation = Vector3(a_l, 0.0, 0.06)
	if attack_t <= 0.0:
		arm_r.rotation = Vector3(a_r, 0.0, -0.06)

	torso.rotation.x = lean
	torso.rotation.y = twist
	head.rotation.x = -lean * 0.55