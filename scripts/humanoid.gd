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
var foot_l: Node3D
var foot_r: Node3D
var _gait_y := 0.0
var weapon: Node3D

var run_ratio := 0.0
var crouch_ratio := 0.0
var move_speed := 0.0   # 玩家当前实际移速（m/s），用于 speed-matched 动画速率
var turn_lean := 0.0    # 转身内倾角（rad，左倾为正；由 Player3D 按转向角速度给）
# —— v0.14 动画状态 ——
var move_input := false  # 玩家是否正按着方向（起步/停步过渡状态机用）
var move_dir := 0.0      # 相对朝向的移动方向（rad：0=正前、+左、PI=正后），给 8 方向 blend space
var turn_omega := 0.0    # 当前转身角速度（rad/s，左正）——头/肩/骨盆滞后的跟随通道
var turn_rem := 0.0      # 离目标朝向还差多少（rad）
const START_T := 0.12    # 起步过渡：3 个姿势帧，共约 0.12s（@60fps ≈ 7 帧，重心前压蹬地→前脚落步→接循环）
const STOP_T := 0.12     # 停步过渡：3 个姿势帧，收脚缓冲（并脚 + 屈膝下沉 + 微微后仰刹车）
const TOPDOWN_AMP := 1.45  # 俯视角适配：肩臂摆动 / 身体左右晃动的放大倍数（腿被上身挡住）
const BREATHE_T := 3.2   # 待机呼吸周期（v0.15 放慢：只是站立别僵硬，不是明显表演）
var _mstate := "idle"    # idle / start / move / stop
var _mtrans_t := 0.0
var _prev_u := 0.0
var _om_hist: Array = [0.0, 0.0]   # 角速度历史：_om_hist[0]=上一帧（肩滞后 1 帧）、[1]=上两帧（骨盆滞后 2 帧）
var _step_l_p: AudioStreamPlayer
var _step_r_p: AudioStreamPlayer
var _shadow: MeshInstance3D
var _shadow_mat: ShaderMaterial
var _sh_x := 0.0
var _sh_z := 0.0
var _sh_scale := 1.0
var _sh_strength := 0.5
var run_phase := 0.0
var attack_t := -1.0
var attack_dur := 0.42
var attack_mode := "slash"   # slash 战斗挥砍 / chop 横砍树 / mine 竖挖矿
var chop_loop := false       # 砍树采集循环进行中（由 player3d 每帧设置）：循环间隙保持准备站姿、不回到笔直待机
var _act_w := 0.0            # 采集动作姿势权重（平滑过渡：待机 0 ↔ 动作 1）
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
		_build_steps()
	else:
		_build_zombie(p)
	_build_shadow()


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
		Vector4(0.101, 0.097, 0.534, 0.004),
		Vector4(0.097, 0.093, 0.552, 0.005),
		Vector4(0.083, 0.080, 0.568, 0.005),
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
	_smooth(head, ModelKit.ellipsoid(0.012, 0.027, 0.024, Vector3(-0.116, 0.240, -0.010), 5, 10), p["hair"], Vector3.ZERO, 0.95)
	_smooth(head, ModelKit.ellipsoid(0.012, 0.027, 0.024, Vector3(0.116, 0.240, -0.010), 5, 10), p["hair"], Vector3.ZERO, 0.95)
	# 刘海（v0.16 按角色设定图）：从一侧斜着扫过额头的一撮 + 发缝侧的翘发，打破原来一条直线的「锅盖」发际线
	# 注意：椭球中心必须建在原点（Vector3.ZERO），再用 pos/rot 摆位——否则旋转会绕脖子原点甩飞
	_smooth(head, ModelKit.ellipsoid(0.075, 0.028, 0.028, Vector3.ZERO, 6, 14), p["hair"], Vector3(-0.030, 0.270, -0.100), 0.95, 0.0, Vector3(0.20, 0.0, 0.30))
	_smooth(head, ModelKit.ellipsoid(0.050, 0.024, 0.026, Vector3.ZERO, 6, 14), p["hair"], Vector3(-0.080, 0.252, -0.084), 0.95, 0.0, Vector3(0.15, 0.0, 0.55))
	_smooth(head, ModelKit.ellipsoid(0.046, 0.026, 0.034, Vector3.ZERO, 6, 14), p["hair"], Vector3(0.058, 0.298, -0.072), 0.95, 0.0, Vector3(-0.30, 0.0, -0.35))
	# 耳朵（贴在头两侧，露出耳廓）
	_smooth(head, ModelKit.ellipsoid(0.020, 0.038, 0.028, Vector3(-0.121, 0.183, 0.008), 6, 12), p["skin"])
	_smooth(head, ModelKit.ellipsoid(0.020, 0.038, 0.028, Vector3(0.121, 0.183, 0.008), 6, 12), p["skin"])
	_smooth(head, ModelKit.ellipsoid(0.009, 0.022, 0.014, Vector3(-0.133, 0.182, 0.004), 4, 8), p["skin_shade"])
	_smooth(head, ModelKit.ellipsoid(0.009, 0.022, 0.014, Vector3(0.133, 0.182, 0.004), 4, 8), p["skin_shade"])
	# 眉毛（两段：主眉 + 外侧眉尾，偏棕、薄贴，不画成黑杠）
	_cbox(head, Vector3(0.044, 0.011, 0.012), Vector3(-0.042, 0.2255, -0.115), p["brow"], 0.004, 0.0, 0.9, Vector3(0.0, 0.0, 0.04))
	_cbox(head, Vector3(0.044, 0.011, 0.012), Vector3(0.042, 0.2255, -0.115), p["brow"], 0.004, 0.0, 0.9, Vector3(0.0, 0.0, -0.04))
	_cbox(head, Vector3(0.026, 0.010, 0.010), Vector3(-0.069, 0.2220, -0.104), p["brow"], 0.004, 0.0, 0.9, Vector3(0.0, 0.0, 0.16))
	_cbox(head, Vector3(0.026, 0.010, 0.010), Vector3(0.069, 0.2220, -0.104), p["brow"], 0.004, 0.0, 0.9, Vector3(0.0, 0.0, -0.16))
	# 眼睛：小眼白（只在眼角露一点）+ 大棕虹膜 + 瞳孔 + 微高光；全部哑光，不再像玻璃球反光
	_smooth(head, ModelKit.ellipsoid(0.0158, 0.0100, 0.0072, Vector3(-0.047, 0.200, -0.1135), 6, 12), p["eye_white"], Vector3.ZERO, 0.95)
	_smooth(head, ModelKit.ellipsoid(0.0158, 0.0100, 0.0072, Vector3(0.047, 0.200, -0.1135), 6, 12), p["eye_white"], Vector3.ZERO, 0.95)
	_smooth(head, ModelKit.ellipsoid(0.0126, 0.0104, 0.0058, Vector3(-0.0468, 0.2000, -0.1172), 5, 10), p["iris"], Vector3.ZERO, 0.92)
	_smooth(head, ModelKit.ellipsoid(0.0126, 0.0104, 0.0058, Vector3(0.0468, 0.2000, -0.1172), 5, 10), p["iris"], Vector3.ZERO, 0.92)
	_smooth(head, ModelKit.ellipsoid(0.0060, 0.0064, 0.0038, Vector3(-0.0468, 0.2000, -0.1192), 4, 8), p["eye"], Vector3.ZERO, 0.92)
	_smooth(head, ModelKit.ellipsoid(0.0060, 0.0064, 0.0038, Vector3(0.0468, 0.2000, -0.1192), 4, 8), p["eye"], Vector3.ZERO, 0.92)
	_smooth(head, ModelKit.ellipsoid(0.0018, 0.0018, 0.0014, Vector3(-0.0490, 0.2026, -0.1196), 4, 8), p["eye_white"], Vector3.ZERO, 0.92)
	_smooth(head, ModelKit.ellipsoid(0.0018, 0.0018, 0.0014, Vector3(0.0446, 0.2026, -0.1196), 4, 8), p["eye_white"], Vector3.ZERO, 0.92)
	# 上眼睑线（细的一条压住眼睛上缘，眼神放松不瞪）
	_cbox(head, Vector3(0.038, 0.0056, 0.012), Vector3(-0.047, 0.2110, -0.1135), p["brow"], 0.002, 0.0, 0.9, Vector3(0.0, 0.0, -0.05))
	_cbox(head, Vector3(0.038, 0.0056, 0.012), Vector3(0.047, 0.2110, -0.1135), p["brow"], 0.002, 0.0, 0.9, Vector3(0.0, 0.0, 0.05))
	# 鼻子：鼻梁 + 鼻头 + 两侧鼻翼（同肤色略深，靠光照出立体，不再有一块发白的圆球）
	_smooth(head, ModelKit.ellipsoid(0.0125, 0.032, 0.018, Vector3(0.0, 0.180, -0.116), 6, 10), p["skin_shade"])
	_smooth(head, ModelKit.ellipsoid(0.0155, 0.0135, 0.015, Vector3(0.0, 0.151, -0.121), 6, 12), p["skin_shade"])
	_smooth(head, ModelKit.ellipsoid(0.0085, 0.0080, 0.010, Vector3(-0.0135, 0.145, -0.118), 4, 8), p["skin_shade"])
	_smooth(head, ModelKit.ellipsoid(0.0085, 0.0080, 0.010, Vector3(0.0135, 0.145, -0.118), 4, 8), p["skin_shade"])
	# 嘴：上唇 + 唇线 + 下唇（贴近肤色，只留一点唇形）
	_smooth(head, ModelKit.ellipsoid(0.025, 0.0056, 0.007, Vector3(0.0, 0.107, -0.1045), 5, 12), p["lip"])
	_smooth(head, ModelKit.ellipsoid(0.026, 0.0024, 0.006, Vector3(0.0, 0.1025, -0.1075), 4, 12), p["mouth"])
	_smooth(head, ModelKit.ellipsoid(0.021, 0.0058, 0.007, Vector3(0.0, 0.0955, -0.104), 5, 12), p["lip_light"])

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
	# ZYX：先绕刀身长轴(pitch/y)把刀面转平，再在水平面内偏转刀尖(z)——横砍时刀身能斜着切进树干
	weapon.rotation_order = EULER_ORDER_ZYX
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
		# 靴筒（小腿段，留在 shin 上；脚掌拆到可转动的踝关节）
		_smooth(shin, ModelKit.loft([
			Vector4(0.0, 0.0, -0.150, 0.0),
			Vector4(0.070, 0.076, -0.172, 0.0),
			Vector4(0.082, 0.088, -0.225, 0.0),
			Vector4(0.080, 0.088, -0.285, -0.004),
			Vector4(0.080, 0.100, -0.345, -0.018),
			Vector4(0.082, 0.122, -0.400, -0.038),
			Vector4(0.084, 0.132, -0.440, -0.048),
			Vector4(0.070, 0.110, -0.462, -0.048),
			Vector4(0.0, 0.0, -0.474, -0.046),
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
		# 踝关节球（脚掌转动时补缝）
		_smooth(shin, ModelKit.ellipsoid(0.084, 0.072, 0.106, Vector3(0.0, -0.408, -0.034), 6, 12), p["boots"])
		var foot := _node(shin, Vector3(0.0, -0.405, 0.0))
		# 脚掌（脚背 → 鞋头）
		_smooth(foot, ModelKit.loft([
			Vector4(0.0, 0.0, 0.052, -0.036),
			Vector4(0.074, 0.102, 0.036, -0.036),
			Vector4(0.082, 0.126, 0.000, -0.040),
			Vector4(0.084, 0.148, -0.040, -0.055),
			Vector4(0.078, 0.150, -0.066, -0.057),
			Vector4(0.058, 0.128, -0.082, -0.055),
			Vector4(0.0, 0.0, -0.088, -0.053),
		], 14), p["boots"])
		# 鞋底
		_smooth(foot, ModelKit.loft([
			Vector4(0.0, 0.0, -0.047, -0.058),
			Vector4(0.068, 0.138, -0.057, -0.058),
			Vector4(0.088, 0.154, -0.068, -0.058),
			Vector4(0.088, 0.154, -0.086, -0.058),
			Vector4(0.080, 0.144, -0.095, -0.057),
			Vector4(0.0, 0.0, -0.102, -0.056),
		], 14), p["sole"])
		if side < 0:
			leg_l = leg
			shin_l = shin
			foot_l = foot
		else:
			leg_r = leg
			shin_r = shin
			foot_r = foot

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
			"eye": Color(0.07, 0.06, 0.05), "eye_white": Color(0.79, 0.74, 0.66), "iris": Color(0.33, 0.22, 0.13),
			"brow": Color(0.28, 0.21, 0.15), "lip": Color(0.76, 0.55, 0.43), "lip_light": Color(0.80, 0.60, 0.47),
			"mouth": Color(0.47, 0.30, 0.24), "blood": Color(0.30, 0.06, 0.05),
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


# 步态关键帧（每个 Vector4 = [相位 u, 髋前摆, 膝屈曲, 踝(脚尖向上为正)]；u=0 为脚跟着地）
# 走路：脚跟着地 → 全掌踩实 → 提踵蹬地 → 屈膝收脚 → 前摆伸腿
const GAIT_WALK := [
	Vector4(0.00, 0.56, 0.10, 0.02),
	Vector4(0.08, 0.47, 0.26, -0.14),
	Vector4(0.20, 0.185, 0.16, -0.04),
	Vector4(0.36, -0.16, 0.08, 0.02),
	Vector4(0.46, -0.34, 0.10, -0.08),
	Vector4(0.55, -0.44, 0.34, -0.14),
	Vector4(0.65, -0.24, 1.02, 0.36),
	Vector4(0.75, 0.02, 0.98, 0.34),
	Vector4(0.86, 0.32, 0.58, 0.24),
	Vector4(0.94, 0.52, 0.20, 0.06),
]
# 奔跑：前脚掌/全掌落地 → 深屈缓冲 → 蹬地 → 后踢脚（脚跟踢向臀部）→ 前摆折腿
const GAIT_RUN := [
	Vector4(0.00, 0.50, 0.28, -0.06),
	Vector4(0.07, 0.395, 0.44, -0.02),
	Vector4(0.16, 0.130, 0.40, 0.16),
	Vector4(0.27, -0.21, 0.30, 0.14),
	Vector4(0.36, -0.46, 0.34, -0.16),
	Vector4(0.46, -0.34, 1.50, 0.40),
	Vector4(0.57, 0.08, 1.68, 0.32),
	Vector4(0.68, 0.48, 1.22, 0.22),
	Vector4(0.80, 0.70, 0.72, 0.10),
	Vector4(0.90, 0.66, 0.42, 0.00),
	Vector4(0.96, 0.56, 0.32, -0.06),
]

# 蹲伏潜行（v0.10）：重心压低（髋高约 0.655，比站立低约 0.25m）、小碎步、脚抬得低（≤11cm）、支撑相 0.56
# 每个 Vector4 = [相位 u, 髋前摆, 膝屈曲, 踝]；支撑脚踝角由 _stance_ankle 反解（脚掌贴地）
const GAIT_CROUCH := [
	Vector4(0.00, 1.18, 1.32, 0.10),
	Vector4(0.10, 1.12, 1.48, 0.00),
	Vector4(0.22, 1.05, 1.56, 0.00),
	Vector4(0.34, 0.97, 1.60, 0.00),
	Vector4(0.46, 0.89, 1.62, 0.00),
	Vector4(0.56, 0.83, 1.63, -0.12),
	Vector4(0.62, 0.80, 1.74, -0.26),
	Vector4(0.70, 0.84, 1.93, -0.20),
	Vector4(0.78, 0.94, 1.95, -0.06),
	Vector4(0.88, 1.06, 1.72, 0.10),
	Vector4(0.95, 1.14, 1.45, 0.12),
]
# 原地蹲伏：错步潜行站姿（不是两腿一样弯的蹲坑）——左脚在前踩实、右脚在后脚跟微抬，上身前俯
const CROUCH_IDLE_L := Vector3(1.16, 1.30, 0.14)
const CROUCH_IDLE_R := Vector3(0.80, 1.85, 0.60)
const CROUCH_DUTY := 0.56

# ———————— 采集动作（v0.12）：砍树 = 横着砍、挖矿 = 竖着挖 ————————
# 每个关键帧 = [时间(0~1), 姿势字典, 缓动]；姿势字段：
#   ar / al：右上臂 / 左上臂 rotation；fr / fl：右 / 左前臂 rotation.x
#   twist / lean / roll：躯干拧转 / 前俯 / 侧倾；ll·sl·lr·sr：左·右 大腿·小腿
#   wp：柴刀局部旋转；rx：重心左右横移；ftl / ftr：脚掌额外俯仰（0=平踩，负=脚跟抬起踮脚）；hx：头部附加俯仰
# 站立负重（v0.15 修）：主角背着背包，待机/走路不再是笔直站着——上身前倾约 6.6°、双膝微屈（腿长反解自然压低约 9mm）
const PACK_LEAN := 0.115
const IDLE_HIP_L := 0.18
const IDLE_KNEE_L := 0.30
const IDLE_HIP_R := -0.04
const IDLE_KNEE_R := 0.16
const POSE_IDLE := {
	"ar": Vector3(0.10, 0.0, 0.12), "fr": 0.40,
	"al": Vector3(0.05, 0.0, -0.10), "fl": 0.26,
	"twist": 0.0, "lean": 0.0, "roll": 0.0,
	"ll": 0.035, "sl": 0.0, "lr": -0.025, "sr": 0.0,
	"wp": Vector3.ZERO, "rx": 0.0, "ftl": 0.0, "ftr": 0.0, "hx": 0.0,
}
# 双手握刀（v0.15）：采集动作不再直接给手臂角度，而是给“右手握点 grip + 刀尖朝向 tip + 刀面法线 flat”（都在 torso 局部，
# 刀柄朝上 = -tip），由 _twohand_ik 每帧反解右臂，再让左手贴到刀柄握点 GRIP_L 上。
const GRIP_IDLE := Vector3(0.268, 0.174, -0.149)
const TIP_IDLE := Vector3(0.110, -0.871, -0.479)
const FLAT_IDLE := Vector3(0.993, 0.119, 0.012)
const POSE_IDLE_2H := {
	"grip": GRIP_IDLE, "tip": TIP_IDLE, "flat": FLAT_IDLE,
	"twist": 0.0, "lean": 0.0, "roll": 0.0,
	"ll": 0.035, "sl": 0.0, "lr": -0.025, "sr": 0.0,
	"rx": 0.0, "ftl": 0.0, "ftr": 0.0, "hx": 0.0,
}
# 砍树准备站姿（v0.15 修）：两脚前后错开、双膝屈、重心压低、上身前倾；双手把柴刀收在右腰侧放平。
# 砍树循环里每一刀的首尾都停在这个站姿（不再回到笔直待机），所以整轮砍伐都保持俯身的伐木姿态
const CHOP_READY := {
	"grip": Vector3(0.25, 0.35, -0.22), "tip": Vector3(0.76, 0.20, -0.62), "flat": Vector3(-0.16, 0.98, 0.13),
	"twist": -0.22, "lean": -0.26, "roll": 0.0,
	"ll": 0.66, "sl": -0.82, "lr": -0.30, "sr": -0.42,
	"rx": 0.02, "ftl": 0.0, "ftr": -0.28, "hx": 0.0,
}
# 砍树（双手横砍）：右腰侧蓄势（身子右拧、压到右后腿）→ 拧腰带动双臂横扫过身前，在 p=0.50 砍进树干 → 向左收势 → 回准备站姿
# 全程屈膝前倾（准备 lean 0.26 → 命中 lean 0.46，重心压低约 10cm），不再在每一刀之间站直
const CHOP_KEYS := [
	[0.00, CHOP_READY, "s"],
	[0.34, {
		# 蓄势：身子向右拧（右肩在后）、重心压到右后腿、双手把刀收到右腰侧放平（刀面水平、刀尖朝右前）
		"grip": Vector3(0.26, 0.34, -0.19), "tip": Vector3(0.79, 0.18, -0.59), "flat": Vector3(-0.16, 0.98, 0.13),
		"twist": -0.44, "lean": -0.24, "roll": 0.03,
		"ll": 0.62, "sl": -0.80, "lr": -0.34, "sr": -0.46,
		"rx": 0.04, "ftl": 0.0, "ftr": -0.32, "hx": 0.0,
	}, "s"],
	[0.43, {
		# 出刀中段：拧腰把双手和刀从右侧甩到身前（刀尖斜着带前），上身前压
		"grip": Vector3(0.21, 0.42, -0.32), "tip": Vector3(0.56, 0.27, -0.79), "flat": Vector3(-0.15, 0.96, 0.24),
		"twist": 0.05, "lean": -0.34, "roll": 0.0,
		"ll": 0.66, "sl": -0.84, "lr": -0.28, "sr": -0.42,
		"rx": 0.0, "ftl": 0.0, "ftr": -0.32, "hx": 0.0,
	}, "in"],
	[0.50, {
		# 命中：腰往前压得更低、双膝再沉一点，拧腰把双手送到身前中线、刀面放平、刀尖横着切进身前的树干
		"grip": Vector3(0.28, 0.44, -0.30), "tip": Vector3(0.43, 0.24, -0.87), "flat": Vector3(-0.11, 0.97, 0.21),
		"twist": 0.50, "lean": -0.46, "roll": 0.0,
		"ll": 0.70, "sl": -0.88, "lr": -0.26, "sr": -0.40,
		"rx": -0.02, "ftl": 0.0, "ftr": -0.34, "hx": 0.0,
	}, "in"],
	[0.64, {
		# 收势：刀继续扫到左前方，双手收到左腰前，身子还压着
		"grip": Vector3(0.20, 0.46, -0.28), "tip": Vector3(0.24, 0.30, -0.92), "flat": Vector3(-0.08, 0.95, 0.29),
		"twist": 0.72, "lean": -0.40, "roll": 0.0,
		"ll": 0.70, "sl": -0.88, "lr": -0.26, "sr": -0.40,
		"rx": -0.03, "ftl": 0.0, "ftr": -0.34, "hx": 0.0,
	}, "out"],
	[1.00, CHOP_READY, "s"],
]
# 挖矿（双手竖挖）：正对石头双手把柴刀举过头顶（略靠后）→ 上身前俯、屈膝、双臂向下劈到石头上（p=0.50）→ 顿一下 → 回位
const CHOP_DUR := 0.80
const MINE_DUR := 0.60
const MINE_KEYS := [
	[0.00, POSE_IDLE_2H, "s"],
	[0.32, {
		# 高举：双手把刀举到头顶偏后，身子略后仰
		"grip": Vector3(0.09, 0.80, -0.09), "tip": Vector3(0.17, 0.84, 0.51), "flat": Vector3(0.99, -0.14, -0.09),
		"twist": -0.18, "lean": 0.16, "roll": 0.0,
		"ll": 0.20, "sl": -0.14, "lr": -0.08, "sr": -0.10,
		"rx": 0.02, "ftl": 0.0, "ftr": -0.12, "hx": -0.10,
	}, "s"],
	[0.42, {
		# 下劈中段
		"grip": Vector3(0.08, 0.62, -0.23), "tip": Vector3(0.00, 0.53, -0.85), "flat": Vector3(1.0, 0.0, 0.0),
		"twist": -0.05, "lean": -0.20, "roll": 0.0,
		"ll": 0.28, "sl": -0.26, "lr": -0.07, "sr": -0.18,
		"rx": 0.0, "ftl": 0.0, "ftr": -0.22, "hx": -0.12,
	}, "in"],
	[0.50, {
		# 命中：腰往前折、双膝下压，双臂往下劈到石面
		"grip": Vector3(0.09, 0.36, -0.38), "tip": Vector3(0.02, -0.12, -0.99), "flat": Vector3(1.0, 0.0, 0.0),
		"twist": -0.05, "lean": -0.52, "roll": 0.0,
		"ll": 0.36, "sl": -0.40, "lr": -0.06, "sr": -0.26,
		"rx": -0.02, "ftl": 0.0, "ftr": -0.32, "hx": -0.12,
	}, "in"],
	[0.60, {
		# 砸实后的下沉：再压一点、双手随惯性压低一点
		"grip": Vector3(0.10, 0.33, -0.36), "tip": Vector3(0.02, -0.15, -0.99), "flat": Vector3(1.0, 0.0, 0.0),
		"twist": -0.05, "lean": -0.60, "roll": 0.0,
		"ll": 0.40, "sl": -0.48, "lr": -0.04, "sr": -0.30,
		"rx": -0.02, "ftl": 0.0, "ftr": -0.36, "hx": -0.14,
	}, "out"],
	[1.00, POSE_IDLE_2H, "s"],
]

# 按时间取关键帧姿势（分段平滑插值；"in" = 加速砸下，"out" = 减速收势）
func _sample_keys(keys: Array, p: float) -> Dictionary:
	var n := keys.size()
	var i := 0
	while i < n - 2 and p >= float(keys[i + 1][0]):
		i += 1
	var t0: float = keys[i][0]
	var t1: float = keys[i + 1][0]
	var q := clampf((p - t0) / maxf(0.0001, t1 - t0), 0.0, 1.0)
	var es: String = keys[i + 1][2] if keys[i + 1].size() > 2 else "s"
	if es == "in":
		q = q * q
	elif es == "out":
		q = 1.0 - (1.0 - q) * (1.0 - q)
	elif es == "l":
		pass
	else:
		q = q * q * (3.0 - 2.0 * q)
	return _lerp_pose(keys[i][1], keys[i + 1][1], q)

func _lerp_pose(a: Dictionary, b: Dictionary, t: float) -> Dictionary:
	var r := {}
	for k in a:
		var va = a[k]
		var vb = b.get(k, va)
		if va is Vector3:
			r[k] = (va as Vector3).lerp(vb as Vector3, t)
		else:
			r[k] = lerpf(float(va), float(vb), t)
	return r

# 把采集姿势套到骨架：身体高度按“腿够地”自动反解（屈膝就自然压低，脚不悬空），脚掌自动摆平（后脚按 ftr 踮起）
# two_w：动作姿势权重（0=待机站姿 → 1=完全动作姿势）：手臂 IK 混合 + 躯干前倾/拧转、双腿、重心一起混合，
#        所以采集开始时从待机平滑沉进准备站姿、结束时再平滑起身，循环中间权重一直是 1
func _apply_action_pose(ps: Dictionary, two_w: float = 0.0) -> void:
	var bw := clampf(two_w, 0.0, 1.0)
	var ll: float = lerpf(IDLE_HIP_L, float(ps["ll"]), bw)
	var sl: float = lerpf(-IDLE_KNEE_L, float(ps["sl"]), bw)
	var lr: float = lerpf(IDLE_HIP_R, float(ps["lr"]), bw)
	var sr: float = lerpf(-IDLE_KNEE_R, float(ps["sr"]), bw)
	if ps.has("grip"):
		_apply_twohand(ps, two_w)
	else:
		arm_r.rotation = ps["ar"]
		fore_r.rotation.x = ps["fr"]
		arm_l.rotation = ps["al"]
		fore_l.rotation.x = ps["fl"]
		if weapon != null:
			weapon.rotation = ps["wp"]
	torso.rotation = Vector3(lerpf(-PACK_LEAN, float(ps["lean"]), bw) - hunch, float(ps["twist"]) * bw, float(ps["roll"]) * bw)
	leg_l.rotation.x = ll
	leg_r.rotation.x = lr
	shin_l.rotation.x = sl
	shin_r.rotation.x = sr
	if foot_l != null:
		foot_l.rotation.x = -(ll + sl) + float(ps["ftl"]) * bw
		foot_r.rotation.x = -(lr + sr) + float(ps["ftr"]) * bw
	var dl := 0.40 * cos(ll) + 0.405 * cos(ll + sl) + 0.102
	var dr := 0.40 * cos(lr) + 0.405 * cos(lr + sr) + 0.102
	root_visual.position.y = (maxf(dl, dr) - 0.907) * bw
	root_visual.position.x = float(ps["rx"]) * bw
	head.rotation.x = -float(ps["lean"]) * 0.35 * bw + float(ps["hx"]) * bw
	head.rotation.y = -float(ps["twist"]) * 0.55 * bw

# 双手混合权重：起步一小段从单手待机过渡到双手，收尾前一段再放开，保证 p=0/1 与待机完全一致
func _twohand_weight(p: float) -> float:
	return smoothstep(0.0, 0.16, p) * (1.0 - smoothstep(0.82, 0.985, p))

# —— 双手握刀 IK（v0.15）——
# 手臂链：肩(arm.position) → 上臂 0.27 → 前臂 0.262 → 手 → 刀柄握点 0.05，肩到握点总长 0.582
const ARM_UPPER := 0.27
const ARM_TO_GRIP := 0.312
const GRIP_L := 0.115   # 左手在刀柄上的位置（weapon 局部 +Y，右手上方）

# 解析两骨 IK：肩到目标 → 屈肘角 + 上臂 basis（肘朝“外下方”摆，side=+1 右臂 / -1 左臂）
func _twohand_ik(shoulder: Vector3, target: Vector3, side: float) -> Array:
	var to := target - shoulder
	var dc := clampf(to.length(), absf(ARM_UPPER - ARM_TO_GRIP) + 0.02, ARM_UPPER + ARM_TO_GRIP - 0.004)
	var cf := clampf((dc * dc - ARM_UPPER * ARM_UPPER - ARM_TO_GRIP * ARM_TO_GRIP) / (2.0 * ARM_UPPER * ARM_TO_GRIP), -1.0, 1.0)
	var fr := acos(cf)
	var v := Vector3(0.0, -(ARM_UPPER + ARM_TO_GRIP * cos(fr)), -ARM_TO_GRIP * sin(fr))
	var vn := v.normalized()
	var w := to.normalized()
	var q0 := Quaternion.IDENTITY
	var axis := vn.cross(w)
	if axis.length() > 1e-6:
		q0 = Quaternion(axis.normalized(), atan2(axis.length(), vn.dot(w)))
	var e0 := q0 * Vector3(0.0, -ARM_UPPER, 0.0)
	var e0p := e0 - w * e0.dot(w)
	var des := Vector3(0.55 * side, -0.75, 0.20)
	var dp := des - w * des.dot(w)
	if dp.length() < 1e-4:
		dp = Vector3(0.0, 0.0, 1.0)
	var psi := atan2(e0p.cross(dp).dot(w), e0p.dot(dp))
	return [Basis(Quaternion(w, psi) * q0), fr]

func _apply_twohand(ps: Dictionary, w: float) -> void:
	var g: Vector3 = ps["grip"]
	var tip: Vector3 = (ps["tip"] as Vector3).normalized()
	var flat: Vector3 = ps["flat"]
	# 右臂：先解到右手握点
	var rr := _twohand_ik(arm_r.position, g, 1.0)
	var br: Basis = rr[0]
	var frr: float = rr[1]
	# 刀身朝向：X=刀面法线 flat，Y=刀柄朝上（-tip），Z=X×Y；再折算成 hand 下的局部朝向
	var h := -tip
	var bx := (flat - h * flat.dot(h)).normalized()
	var rw := Basis(bx, h, bx.cross(h))
	var rtot := br * Basis(Vector3(1, 0, 0), frr)
	var wb := rtot.transposed() * rw
	# 和单手待机姿势混合（起止一小段）
	var q_idle := Quaternion.from_euler(POSE_IDLE["ar"])
	arm_r.basis = Basis(q_idle.slerp(Quaternion(br), w))
	fore_r.rotation.x = lerpf(float(POSE_IDLE["fr"]), frr, w)
	weapon.basis = Basis(Quaternion.IDENTITY.slerp(Quaternion(wb), w))
	# 左手：贴到刀柄上（按当前实际（混合后）的右臂+刀算握点，再反解左臂）
	var grip_torso := arm_r.position + arm_r.basis * (Vector3(0.0, -0.27, 0.0) + Basis(Vector3(1, 0, 0), fore_r.rotation.x) * (Vector3(0.0, -0.262, 0.0) + weapon.basis * Vector3(0.0, GRIP_L, 0.0)))
	var rl := _twohand_ik(arm_l.position, grip_torso, -1.0)
	var bl: Basis = rl[0]
	var frl: float = rl[1]
	var ql_idle := Quaternion.from_euler(POSE_IDLE["al"])
	arm_l.basis = Basis(ql_idle.slerp(Quaternion(bl), w))
	fore_l.rotation.x = lerpf(float(POSE_IDLE["fl"]), frl, w)

# 脚下接触阴影（v0.14）：软边圆斑，随步伐微调大小/浓淡/位置（由 _process 每帧更新）
func _build_shadow() -> void:
	_shadow_mat = ShaderMaterial.new()
	_shadow_mat.shader = load("res://shaders/contact_shadow.gdshader")
	_shadow_mat.set_shader_parameter("strength", 0.52)
	_shadow = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(1.0, 1.0)
	_shadow.mesh = pm
	_shadow.material_override = _shadow_mat
	_shadow.position = Vector3(0.0, 0.022, 0.0)
	_shadow.scale = Vector3(1.28, 1.0, 1.04)
	_shadow.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_shadow)

# 脚步声（v0.14）：左右脚各一个采样（左脚沉、右脚脆），落地帧触发
func _build_steps() -> void:
	var sl: AudioStream = load("res://assets/audio/step_l.wav")
	var sr: AudioStream = load("res://assets/audio/step_r.wav")
	if sl == null or sr == null:
		return
	_step_l_p = AudioStreamPlayer.new()
	_step_l_p.stream = sl
	_step_l_p.volume_db = -10.0
	add_child(_step_l_p)
	_step_r_p = AudioStreamPlayer.new()
	_step_r_p.stream = sr
	_step_r_p.volume_db = -10.0
	add_child(_step_r_p)

func _footstep(left: bool, walk_k: float, run_k: float, ck: float) -> void:
	if kind != "player" or _step_l_p == null or _step_r_p == null:
		return
	var vol := clampf(walk_k * lerpf(0.62, 0.95, run_k), 0.0, 1.0) * lerpf(1.0, 0.42, ck)
	if vol < 0.06:
		return
	var pl := _step_l_p if left else _step_r_p
	pl.volume_db = linear_to_db(clampf(vol, 0.001, 1.0))
	pl.pitch_scale = (0.94 + 0.10 * run_k) * lerpf(1.0, 0.86, ck) * (1.0 if left else 1.035)
	pl.play()

# 8 方向 blend space：本地移动角 → 8 个方向通道权重（F/FL/L/BL/B/BR/R/FR，相邻两向按余弦分权重）
func _dir8_weights(d: float) -> Array:
	var w: Array = []
	var total := 0.0
	for i in 8:
		var a := wrapf(d - float(i) * PI * 0.25, -PI, PI)
		var wi := maxf(0.0, cos(a))
		w.append(wi)
		total += wi
	if total < 0.0001:
		return [1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	for i in 8:
		w[i] = float(w[i]) / total
	return w

# 演示/传送时把动画状态清干净
func reset_gait_state() -> void:
	_mstate = "idle"
	_mtrans_t = 0.0
	move_input = false
	move_dir = 0.0
	turn_omega = 0.0
	turn_rem = 0.0
	_om_hist = [0.0, 0.0]
	_prev_u = 0.0
	if kind == "player" and pelvis != null:
		pelvis.rotation = Vector3.ZERO

# 循环三次 Hermite 采样
func _cyc(keys: Array, u: float) -> Vector3:
	var n := keys.size()
	u = fposmod(u, 1.0)
	var i := n - 1
	for j in n:
		if u < (keys[j] as Vector4).x:
			i = j - 1
			break
	var p0: Vector4 = keys[(i - 1 + n) % n]
	var p1: Vector4 = keys[(i + n) % n]
	var p2: Vector4 = keys[(i + 1) % n]
	var p3: Vector4 = keys[(i + 2) % n]
	var u1 := p1.x
	var u2 := p2.x
	if u2 <= u1:
		u2 += 1.0
	var u0 := p0.x
	while u0 >= u1:
		u0 -= 1.0
	var u3 := p3.x
	while u3 <= u2:
		u3 += 1.0
	var uu := u
	if uu < u1:
		uu += 1.0
	var m1 := (p2 - p0) / (u2 - u0) * (u2 - u1)
	var m2 := (p3 - p1) / (u3 - u1) * (u2 - u1)
	var t := (uu - u1) / (u2 - u1)
	var t2 := t * t
	var t3 := t2 * t
	var v := p1 * (2.0 * t3 - 3.0 * t2 + 1.0) + m1 * (t3 - 2.0 * t2 + t) + p2 * (-2.0 * t3 + 3.0 * t2) + m2 * (t3 - t2)
	# 只返回三个通道：x=髋前摆、y=膝屈、z=踝（第 0 通道是相位 u，丢掉）
	return Vector3(v.y, v.z, v.w)

# 支撑脚踝：按当前身体高度反解脚掌俯仰，脚跟先着地→全掌→提踵蹬地，脚不穿地不悬空
func _stance_ankle(hip: float, knee: float, u_leg: float, duty: float, root_y_now: float) -> float:
	var ankle_y := 0.90 + root_y_now - (0.40 * cos(hip) + 0.405 * cos(hip - knee))
	var psi := 0.0
	if ankle_y > 0.104:
		if u_leg < 0.12 * duty:
			psi = 0.75 - acos(clampf(ankle_y / 0.1394, 0.0, 1.0))
		else:
			psi = acos(clampf(ankle_y / 0.2113, -1.0, 1.0)) - 1.066
			psi = clampf(psi, -1.12, 0.0)
	return clampf(psi - (hip - knee), -0.95, 0.95)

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


func play_attack(dur: float = 0.42, mode: String = "slash") -> void:
	attack_mode = mode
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
		if _shadow != null:
			_shadow.visible = false
		return

	_t += delta
	var r := run_ratio

	# —— 起步 / 停步过渡状态机（v0.14）：有方向输入才开始起步，没输入持续 0.12s 收脚 ——
	if kind == "player":
		if move_input and (_mstate == "idle" or _mstate == "stop"):
			_mstate = "start"
			_mtrans_t = 0.0
			if move_speed < 0.4:
				run_phase = 0.0
				_prev_u = 0.0
				_footstep(true, 0.45, 0.0, 0.0)   # 起步第一脚：左脚蹬地
		elif not move_input and (_mstate == "move" or _mstate == "start"):
			_mstate = "stop"
			_mtrans_t = 0.0
		_mtrans_t += delta
		if _mstate == "start" and _mtrans_t >= START_T:
			_mstate = "move"
		elif _mstate == "stop" and _mtrans_t >= STOP_T:
			_mstate = "idle"

	# 步频（v0.13）：玩家动画速率 = 当前移速 / 该步态满速（speed-matched：跑满速 1.0、走满速 0.8、蹲走满速 1.0），
	# 起步/减速时随瞬时速度按比例降下来，脚和地面对得上、不滑步
	var phase_speed := 8.5 + 9.5 * r
	if kind == "player":
		var rk0 := clampf((r - 0.45) / 0.55, 0.0, 1.0)
		var ck0 := clampf(crouch_ratio, 0.0, 1.0)
		var nominal := lerpf(lerpf(3.4, 5.8, rk0), 1.8, ck0)
		phase_speed = lerpf(lerpf(14.0, 17.5, rk0), 12.4, ck0) * clampf(move_speed / maxf(nominal, 0.1), 0.0, 1.1)
		if _mstate == "start":
			# 起步过渡前段压着步频：先蹬地前压，0.12s 后接上进循环
			phase_speed *= lerpf(0.25, 1.0, clampf(_mtrans_t / START_T, 0.0, 1.0))
			run_phase += delta * phase_speed
		elif _mstate == "stop":
			pass   # 停步：冻住循环收脚
		else:
			run_phase += delta * phase_speed
	else:
		phase_speed = 7.0 + 5.0 * r
		if r > 0.03:
			run_phase += delta * phase_speed
	var sw := sin(run_phase) * 0.82 * r
	var ph := run_phase
	# 待机微动（v0.15 收敛：用户口径「待机不需要很明显，只要站立别这么僵硬」）——
	# 3.2s 呼吸（手臂 ±0.6°）、5.4s 一次极慢的重心左右微晃；左右臂呼吸错开 0.45 rad，避免两臂一起动的机械感
	var breathe := sin(_t * TAU / BREATHE_T)
	var breathe_l := sin(_t * TAU / BREATHE_T + 0.45)
	var sway := sin(_t * TAU / 5.4)

	# 手臂基础角（肘只能向前弯：前臂 rotation.x 为正 = 前臂向前）
	var a_l := 0.05 + breathe_l * 0.010
	var a_r := 0.10 + breathe * 0.010
	var f_l := 0.26 + breathe_l * 0.014
	var f_r := 0.40 - breathe * 0.012
	var z_l := -0.10 - breathe_l * 0.012
	var z_r := 0.12 + breathe * 0.010
	var leg_l_x := 0.0
	var leg_r_x := 0.0
	var shin_l_x := 0.0
	var shin_r_x := 0.0
	var root_y := breathe * 0.003
	var run_twist := 0.0
	var run_lean := 0.0
	var torso_roll := 0.0
	var leg_l_z := 0.0
	var leg_r_z := 0.0
	var weapon_rot := Vector3.ZERO
	var root_x := 0.0
	var crouch_head := 0.0
	var pelvis_yaw := 0.0
	var pelvis_roll := 0.0

	if kind == "player":
		# walk_k：0 站 → 1 走；run_k：0 走 → 1 跑；ck：0 站 → 1 蹲伏
		var walk_k := clampf(r / 0.45, 0.0, 1.0)
		var run_k := clampf((r - 0.45) / 0.55, 0.0, 1.0)
		var ck := clampf(crouch_ratio, 0.0, 1.0)
		var u_raw := fposmod(ph / TAU, 1.0)
		# —— 8 方向 blend space：把本地移动方向分到 8 个方向通道，取加权后的前后/左右分量 ——
		var w8 := _dir8_weights(move_dir)
		var cosd: float = float(w8[0]) - float(w8[4]) + (float(w8[1]) + float(w8[7]) - float(w8[3]) - float(w8[5])) * 0.70710678
		var sind: float = float(w8[2]) - float(w8[6]) + (float(w8[1]) + float(w8[3]) - float(w8[5]) - float(w8[7])) * 0.70710678
		var back_k := clampf(-cosd, 0.0, 1.0)      # 倒走：相位错半拍 + 髋反摆
		var side_abs := absf(sind)
		var fwdc := cosd                            # 正向幅度（倒走为负：摆臂/拧身跟着反）
		var u := fposmod(u_raw + 0.5 * back_k, 1.0)
		# —— 脚步声与落地帧对齐（v0.14）：u=0 左脚脚跟着地，u=0.5 右脚着地 ——
		if _mstate != "stop":
			if _prev_u > 0.75 and u_raw < 0.25:
				_footstep(true, maxf(walk_k, ck), run_k, ck)
			elif _prev_u > 0.25 and _prev_u < 0.5 and u_raw >= 0.5:
				_footstep(false, maxf(walk_k, ck), run_k, ck)
		_prev_u = u_raw
		# 左右腿各自的走/跑关键帧姿势，站立→走→跑 逐层混合；再与蹲伏步态（原地蹲姿 ↔ 蹲走）混合
		var pl := _cyc(GAIT_WALK, u).lerp(_cyc(GAIT_RUN, u), run_k)
		var pr := _cyc(GAIT_WALK, u + 0.5).lerp(_cyc(GAIT_RUN, u + 0.5), run_k)
		pl = Vector3(IDLE_HIP_L, IDLE_KNEE_L, IDLE_KNEE_L - IDLE_HIP_L).lerp(pl, walk_k)
		pr = Vector3(IDLE_HIP_R, IDLE_KNEE_R, IDLE_KNEE_R - IDLE_HIP_R).lerp(pr, walk_k)
		if ck > 0.001:
			var cl := CROUCH_IDLE_L.lerp(_cyc(GAIT_CROUCH, u), walk_k)
			var cr := CROUCH_IDLE_R.lerp(_cyc(GAIT_CROUCH, u + 0.5), walk_k)
			pl = pl.lerp(cl, ck)
			pr = pr.lerp(cr, ck)
		# 方向混合：髋前后摆乘前后分量（侧移时前后摆收 0，倒走时反摆）
		pl.x *= cosd
		pr.x *= cosd
		# 停步收脚缓冲（v0.14）：两脚往中间并拢、双膝缓冲下压（高度由腿长反解，自然下沉一下）
		var stop_ws := 0.0
		if _mstate == "stop":
			var qs := clampf(_mtrans_t / STOP_T, 0.0, 1.0)
			var ws := 1.0 - (1.0 - qs) * (1.0 - qs)
			stop_ws = ws
			var dip := sin(PI * qs)
			pl.x = lerpf(pl.x, 0.04, ws)
			pl.y = lerpf(pl.y, 0.34 * dip + 0.02, ws)
			pr.x = lerpf(pr.x, -0.03, ws)
			pr.y = lerpf(pr.y, 0.28 * dip + 0.02, ws)
		var duty := lerpf(lerpf(0.55, 0.36, run_k), CROUCH_DUTY, ck)
		var move_k := maxf(walk_k, ck)
		var ul := u
		var ur := fposmod(u + 0.5, 1.0)
		var stance_l := ul <= duty
		var stance_r := ur <= duty
		# 身体高度：让支撑腿“腿长刚好够到地面”决定（蹲伏时自然压到约 0.655），脚跟/脚尖滚动时自然起伏；双脚腾空时抛物线弹起
		var drop_l := 0.40 * cos(pl.x) + 0.405 * cos(pl.x - pl.y) + 0.102
		var drop_r := 0.40 * cos(pr.x) + 0.405 * cos(pr.x - pr.y) + 0.102
		var target_y := breathe * 0.003
		if move_k > 0.001 or _mstate != "idle":
			var ty := -10.0
			if stance_l:
				ty = maxf(ty, drop_l - 0.907)
			if stance_r:
				ty = maxf(ty, drop_r - 0.907)
			if ty < -5.0 and duty < 0.5:
				# 腾空相：按飞行进度给一个弹起弧线
				var fl := fposmod(ul - duty, 1.0 - 2.0 * duty) / (1.0 - 2.0 * duty)
				ty = maxf(drop_l, drop_r) - 0.907 + run_k * 0.09 * 4.0 * fl * (1.0 - fl)
			elif ty < -5.0:
				ty = maxf(drop_l, drop_r) - 0.907
			target_y = lerpf(breathe * 0.008, ty, maxf(move_k, stop_ws))
		else:
			# 待机：两脚都踩地，微屈膝就自然压低一点（和走路同一套腿长反解）
			target_y = maxf(drop_l, drop_r) - 0.907 + breathe * 0.003   # 待机呼吸只有 ±3mm，几乎看不出，只是不僵
		_gait_y += (target_y - _gait_y) * (1.0 - exp(-18.0 * delta))
		root_y = _gait_y
		# 脚踝角度：支撑脚按身体高度反解（脚跟→全掌→脚尖滚；蹲伏时=脚掌贴地、胫骨前倾），摆动脚用关键帧
		var fl_a := pl.z
		var fr_a := pr.z
		if stance_l and walk_k > 0.5:
			fl_a = _stance_ankle(pl.x, pl.y, ul, duty, _gait_y)
		if stance_r and walk_k > 0.5:
			fr_a = _stance_ankle(pr.x, pr.y, ur, duty, _gait_y)
		if _mstate == "stop":
			# 收脚缓冲时脚掌直接摆平贴地
			fl_a = -(pl.x - pl.y)
			fr_a = -(pr.x - pr.y)
		leg_l_x = pl.x
		leg_r_x = pr.x
		shin_l_x = -pl.y
		shin_r_x = -pr.y
		if foot_l != null:
			foot_l.rotation.x = fl_a
			foot_r.rotation.x = fr_a
		# 躯干：前倾（跑步更大）+ 每步轻微点头 + 肩反向扭转 + 重心侧倾
		run_lean = -(0.085 + 0.075 * run_k) * walk_k - cos(2.0 * TAU * (u - 0.08)) * (0.010 + 0.022 * run_k) * walk_k
		# 背包负重（v0.15 修）：站着不再笔直——上身前倾约 6.6°（走动约 9°、跑步约 12°，蹲伏时由 crouch 的前俯接管）
		run_lean -= PACK_LEAN * (1.0 - 0.45 * walk_k) * (1.0 - ck)
		run_twist = -cos(TAU * (u - 0.03)) * (0.11 + 0.08 * run_k) * walk_k
		torso_roll = -sin(TAU * u) * (0.045 - 0.015 * run_k) * walk_k
		# 俯视角适配（v0.14）：腿被上身挡住，把肩臂摆动和身体左右晃动放大 TOPDOWN_AMP 倍
		run_twist *= 1.15
		torso_roll *= TOPDOWN_AMP
		# 摆臂相位（与对侧腿同步：左臂 −cos(u−0.06) 在 u=0 左脚跟着地时摆到后、右臂 +cos(u+0.02) 同时摆到前；
		# s>0 = 该臂前摆，s<0 = 后摆；fwdc 处理倒走反摆）
		var s_l := -cos(TAU * (u - 0.06))
		var s_r := cos(TAU * (u + 0.02))
		var sl_e := s_l * fwdc
		var sr_e := s_r * fwdc
		# —— 跑步手臂（v0.15 按口径重写）：屈肘 70–100°、矢状面大幅前后摆、前摆比后摆大（前到手到胸前/下巴、后到肘过躯干后缘）——
		# 幅度分「前摆 A_f / 后摆 A_b」两段，用 s*(mid + dif*s) 过渡（s=1 → A_f、s=−1 → −A_b，处处连续）
		# 左臂：走 前 0.52 / 后 0.44 → 跑 前 1.32 / 后 0.96 rad；右臂持刀略小：走 0.44 / 0.38 → 跑 1.10 / 0.82 rad
		var af_l := lerpf(0.52, 1.32, run_k)   # 左臂前摆幅度
		var ab_l := lerpf(0.44, 0.96, run_k)   # 左臂后摆幅度
		var af_r := lerpf(0.44, 1.10, run_k)
		var ab_r := lerpf(0.38, 0.82, run_k)
		var am_l := 0.5 * (af_l + ab_l)
		var ad_l := 0.5 * (af_l - ab_l)
		var am_r := 0.5 * (af_r + ab_r)
		var ad_r := 0.5 * (af_r - ab_r)
		a_l = lerpf(a_l, 0.02, walk_k) + sl_e * (am_l + ad_l * sl_e)
		a_r = lerpf(a_r, 0.03, walk_k) + sr_e * (am_r + ad_r * sr_e)
		# 屈肘：走 0.26–0.50（自然下垂微屈）→ 跑 1.22–1.70（70–97°）；右臂持刀 1.18–1.58（68–90°）
		var fl_walk := 0.26 + 0.24 * (0.5 + 0.5 * s_l)
		var fl_run := 1.46 + 0.24 * s_l
		f_l = lerpf(f_l, lerpf(fl_walk, fl_run, run_k), walk_k)
		var fr_walk := 0.40 + 0.16 * (0.5 + 0.5 * s_r)
		var fr_run := 1.38 + 0.20 * s_r
		f_r = lerpf(f_r, lerpf(fr_walk, fr_run, run_k), walk_k)
		# 横向内收（不随脚步放大）：肘贴肋侧，前摆时整条手臂往身前中线收（拳头到胸前中线），后摆回体侧只留一点外展
		var in_l := 0.26 + 0.18 * run_k    # 前摆内收幅度：走 0.26 rad → 跑 0.44 rad
		var in_r := 0.20 + 0.14 * run_k    # 右手持刀，幅度略小
		var z_l_move := -0.05 + 0.02 * run_k + in_l * maxf(0.0, sl_e) + 0.015 * maxf(0.0, -sl_e)
		var z_r_move := 0.06 - 0.02 * run_k - in_r * maxf(0.0, sr_e) - 0.015 * maxf(0.0, -sr_e)
		z_l = lerpf(z_l, z_l_move, walk_k)
		z_r = lerpf(z_r, z_r_move, walk_k)
		# 肩部参与（v0.15）：随同侧摆臂前后转 + 左右交替耸动（俯视角下肩线一动一静，别只剩小臂晃）
		var sh_k := walk_k * (0.45 + 0.55 * run_k)
		arm_l.position = Vector3(-0.234, 0.446 + 0.020 * sl_e * sh_k, -0.035 * sl_e * sh_k)
		arm_r.position = Vector3(0.234, 0.446 + 0.020 * sr_e * sh_k, -0.035 * sr_e * sh_k)
		# 两腿略分开（跑步更外张）
		leg_l_z = -(0.015 + 0.04 * run_k) * walk_k
		leg_r_z = (0.015 + 0.04 * run_k) * walk_k
		# 侧移：摆动腿往移动方向外展（左移时两腿依次往左迈，不是原地前后摆）
		if side_abs > 0.001:
			var wl_s := clampf((pl.y - 0.12) / 0.7, 0.0, 1.0)
			var wr_s := clampf((pr.y - 0.12) / 0.7, 0.0, 1.0)
			leg_l_z -= sind * (0.13 * wl_s + 0.03) * walk_k * 1.5
			leg_r_z -= sind * (0.13 * wr_s + 0.03) * walk_k * 1.5
		# 方向混合对躯干的影响：侧移往移动方向倾+肩略转向；倒走身子略后仰
		if side_abs > 0.001:
			torso_roll += sind * 0.11 * walk_k
			run_twist += sind * 0.17 * walk_k
			run_lean -= side_abs * 0.05 * walk_k
		if back_k > 0.001:
			run_lean += 0.07 * back_k * walk_k
		# 起步过渡（v0.14）：重心前压蹬地（额外前倾，0.12s 内从最大值回落进循环）
		if _mstate == "start":
			var qst := clampf(_mtrans_t / START_T, 0.0, 1.0)
			var wst := sin(PI * qst)
			run_lean -= 0.26 * wst
			run_twist += 0.09 * wst
		# 停步刹车：身子微后仰抵消惯性
		run_lean += 0.11 * stop_ws
		# 重心随支撑腿左右挪（左腿支撑时重心偏左）+ 俯视角放大
		root_x = -sin(TAU * u) * (0.035 - 0.02 * run_k) * walk_k * TOPDOWN_AMP
		# 骨盆摆动（v0.14）：随步伐左右倾倒（摆动侧下沉）+ 与肩反向小拧
		pelvis_roll = -sin(TAU * u) * (0.055 + 0.03 * run_k) * walk_k
		pelvis_yaw = cos(TAU * (u - 0.03)) * (0.06 + 0.05 * run_k) * walk_k
		# 柴刀随步伐滞后轻晃
		# 手腕稳定（v0.15）：走路柴刀随步轻晃，跑起来手腕收紧、柴刀不再甩（幅度随 run_k 收掉一半）
		weapon_rot = Vector3(sin(TAU * (u - 0.10)) * (0.07 + 0.01 * run_k) * walk_k, 0.0, sin(TAU * (u - 0.06)) * 0.05 * (1.0 - 0.5 * run_k) * walk_k)
		# 蹲伏潜行：上身前俯压低；手臂相对躯干回正（抵消前俯）并屈肘收在身前，左手护身、右手持刀压低；
		# 摆臂幅度收小、扭转减半、双腿略外分（蹲得稳）、步点轻
		if ck > 0.001:
			var s_lc := -cos(TAU * (u - 0.06)) * walk_k
			var s_rc := cos(TAU * (u + 0.02)) * walk_k
			run_lean -= (0.62 + 0.015 * breathe) * ck
			crouch_head = 0.20 * ck
			run_twist = run_twist * (1.0 - 0.45 * ck) + 0.24 * ck   # 侧身潜行：右肩（持刀侧）略向前，肩膀斜对前方
			torso_roll *= 1.0 - 0.30 * ck
			a_l = lerpf(a_l, 0.78 + 0.14 * s_lc, ck)
			a_r = lerpf(a_r, 0.74 + 0.08 * s_rc, ck)
			f_l = lerpf(f_l, 1.05 + 0.14 * s_lc, ck)
			f_r = lerpf(f_r, 1.24 + 0.08 * s_rc, ck)
			z_l = lerpf(z_l, -0.12, ck)
			z_r = lerpf(z_r, 0.14, ck)
			leg_l_z = lerpf(leg_l_z, -0.085, ck)
			leg_r_z = lerpf(leg_r_z, 0.085, ck)
			weapon_rot.x += 0.16 * ck
		# 待机：极慢的重心左右微晃（±1.2cm，5.4s 一个来回），骨盆先偏、躯干反向回一点；起步/蹲伏里淡出
		var idle_w := clampf(1.0 - r / 0.12, 0.0, 1.0) * (1.0 - ck)
		root_x += sway * 0.012 * idle_w
		torso_roll += sway * 0.014 * idle_w
		pelvis_roll += sway * 0.030 * idle_w
		# 接触阴影随步伐轻微变化（v0.14）：支撑相略大略实、换步/腾空略小略虚；跟着重心左右挪
		var pulse := sin(2.0 * TAU * u)
		_sh_x = root_x * 0.85
		_sh_z = -sin(TAU * u) * 0.03 * walk_k
		_sh_scale = (1.0 + 0.08 * pulse * move_k) * (1.0 - 0.05 * run_k * move_k) * (1.0 + 0.03 * ck)
		_sh_strength = 0.52 + 0.08 * pulse * move_k + 0.008 * breathe * (1.0 - move_k)
	else:
		# 丧尸：保持原来的僵硬摆臂 + 踮脚小碎步
		a_l = 1.15
		a_r = 1.15
		f_l = -0.22
		f_r = -0.30
		z_l = 0.06
		z_r = -0.06
		a_l -= sw * 0.72
		a_r += sw * 0.72
		f_l += maxf(0.0, sw) * 0.35
		f_r += maxf(0.0, -sw) * 0.35
		leg_l_x = sw
		leg_r_x = -sw
		shin_l_x = -maxf(0.0, -sin(ph)) * 0.85 * r
		shin_r_x = -maxf(0.0, sin(ph)) * 0.85 * r
		root_y = absf(sin(ph)) * 0.05 * r + breathe * 0.008
		run_lean = -0.12 * r

	# 腿（玩家的站立错步已并入关键帧，丧尸沿用直腿）
	var leg_l_base := 0.0
	var leg_r_base := 0.0
	leg_l.rotation.x = leg_l_x + leg_l_base
	leg_r.rotation.x = leg_r_x + leg_r_base
	leg_l.rotation.z = leg_l_z
	leg_r.rotation.z = leg_r_z
	shin_l.rotation.x = shin_l_x
	shin_r.rotation.x = shin_r_x
	if weapon != null:
		weapon.rotation = weapon_rot

	# 身体起伏 + 呼吸 + 转身内倾（不转时回正）
	root_visual.position.y = root_y
	root_visual.position.x = root_x
	root_visual.rotation.x = 0.0
	root_visual.rotation.z = turn_lean

	fore_l.rotation.x = f_l
	fore_r.rotation.x = f_r

	# 躯干
	var lean := run_lean - hunch
	var twist := run_twist
	if hit_t > 0.0:
		hit_t -= delta
		lean += 0.22 * sin(clampf(hit_t / 0.20, 0.0, 1.0) * PI)

	var posed := false
	if attack_t > 0.0:
		attack_t -= delta
		var p := 1.0 - clampf(attack_t / attack_dur, 0.0, 1.0)
		if attack_mode == "chop":
			# 采集循环中（chop_loop）每一刀首尾都停在准备站姿、权重保持 1，不再站直；
			# 结束/中断后处理下一刀时（chop_loop=false）按关键帧淡回待机
			var wc := 1.0 if chop_loop else _twohand_weight(p)
			_act_w = move_toward(_act_w, wc, delta / 0.14)
			_apply_action_pose(_sample_keys(CHOP_KEYS, p), _act_w)
			posed = true
		elif attack_mode == "mine":
			_act_w = move_toward(_act_w, 0.0, delta / 0.10)
			_apply_action_pose(_sample_keys(MINE_KEYS, p), _twohand_weight(p))
			posed = true
		else:
			_act_w = move_toward(_act_w, 0.0, delta / 0.10)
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
	elif chop_loop and attack_mode == "chop":
		# 采集中两刀之间的空帧：保持屈膝前倾的准备站姿，绝不停回笔直待机
		_act_w = move_toward(_act_w, 1.0, delta / 0.14)
		_apply_action_pose(CHOP_READY, _act_w)
		posed = true
	else:
		_act_w = move_toward(_act_w, 0.0, delta / 0.10)
	if not posed:
		arm_l.rotation = Vector3(a_l, 0.0, z_l)
		if attack_t <= 0.0:
			arm_r.rotation = Vector3(a_r, 0.0, z_r)

		torso.rotation.x = lean
		torso.rotation.y = twist
		torso.rotation.z = torso_roll
		head.rotation.x = -lean * 0.35 + crouch_head - sin(2.0 * ph) * 0.015 * r
		head.rotation.y = sin(_t * 0.33) * 0.018 * (1.0 - minf(1.0, r / 0.30)) - sway * 0.016 * (1.0 - minf(1.0, r / 0.30)) - twist * 0.55
		if kind == "player":
			# 转向跟随（v0.14）：头先转（当前角速度 + 剩余夹角预览），肩（躯干）晚 1 帧，骨盆晚 2 帧
			head.rotation.y += clampf(turn_rem, -0.6, 0.6) * 0.32 + turn_omega * 0.05
			torso.rotation.y += float(_om_hist[0]) * 0.06
			if pelvis != null:
				pelvis.rotation = Vector3(0.0, pelvis_yaw - float(_om_hist[1]) * 0.07, pelvis_roll)
		elif pelvis != null:
			pelvis.rotation = Vector3.ZERO

	# 接触阴影每帧更新
	if _shadow != null:
		_shadow.position = Vector3(_sh_x, 0.022, _sh_z)
		_shadow.scale = Vector3(1.28 * _sh_scale, 1.0, 1.04 * _sh_scale)
		if _shadow_mat != null:
			_shadow_mat.set_shader_parameter("strength", clampf(_sh_strength, 0.0, 1.0))

	if kind == "player":
		_om_hist[1] = _om_hist[0]
		_om_hist[0] = turn_omega
