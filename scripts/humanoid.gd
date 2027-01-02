class_name Humanoid
extends Node3D

const FaceMesh = preload("res://scripts/face_mesh.gd")
const HairMesh = preload("res://scripts/hair_mesh.gd")
const FX3D = preload("res://scripts/fx3d.gd")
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
var skin_rig: SkinRig       # v0.39 蒙皮骨架层：把上面这些关节节点镜像成 Skeleton3D，供蒙皮服装挂接
var _gait_y := 0.0
var weapon: Node3D
# —— 枪械装备与持枪姿势（v0.34）：machete 柴刀（默认）/ rifle 双手步枪 / pistol 双手手枪 ——
var weapon_kind := "machete"
var machete_node: Node3D
var rifle_node: Node3D
var shotgun_node: Node3D
# —— 方案 B 新增武器节点：UZI 冲锋枪 + 6 类近战/工具（撬棍/工兵铲/火把/石斧/石镐；unarmed 无模型）——
var uzi_node: Node3D
var crowbar_node: Node3D
var shovel_node: Node3D
var torch_node: Node3D
var stone_axe_node: Node3D
var stone_pickaxe_node: Node3D
var _uzi_sup_hand: Node3D
var _uzi_flash: Node3D
var _uzi_bolt_node: Node3D
var _uzi_bolt_base := Vector3.ZERO
var _torch_flame_node: Node3D
var _torch_tongues: Array = []
var _torch_light: OmniLight3D
var _all_tool_nodes: Array = []

const GUN_KINDS := ["rifle", "pistol", "shotgun", "uzi"]
const VALID_KINDS := ["machete", "rifle", "pistol", "shotgun", "uzi", "stone_axe", "stone_pickaxe", "crowbar", "shovel", "torch", "unarmed"]
const WEAPON_CN := {
	"machete": "柴刀", "rifle": "步枪", "pistol": "手枪", "shotgun": "土制猎枪", "uzi": "乌兹冲锋枪",
	"stone_axe": "石斧", "stone_pickaxe": "石镐", "crowbar": "撬棍", "shovel": "工兵铲", "torch": "火把", "unarmed": "徒手",
}
const UZI_MAG_MAX := 32
var _sg_flash: Node3D
var _sg_bolt_node: Node3D
var _sg_bolt_base := Vector3.ZERO
var _sg_sup_hand: Node3D
var _sg_bolt_hand: Node3D
var _bolt_t := -1.0
var _bolt_wrist_gloc := Vector3.ZERO
var _bolt_dur := 0.66
var _bolt_flags := 0
var _shells: Array = []
var pistol_node: Node3D
var _rifle_flash: Node3D
var _pistol_flash: Node3D
var gun_aim_target := 0.0      # 目标瞄准权重：0=低位持枪戒备，1=举枪瞄准（抵肩/双手据枪）
var _gun_aim := 0.0
var _gun_w := 0.0              # 持枪姿势覆盖权重（换枪/收枪平滑过渡）
var _gun_cd := 0.0
var _gun_recoil := 0.0         # 后坐力弹性余量（0~1）
var _gun_flash_t := 0.0
var _gun_kick_roll := 0.0
# v0.68 后坐弹簧：p = 枪身后顶位移(m)、pt = 枪口上跳(rad)，欠阻尼——急顶→上跳→回落过冲一次→稳住
var _gs_p := 0.0
var _gs_v := 0.0
var _gs_pt := 0.0
var _gs_pv := 0.0
var _gun_rng := RandomNumberGenerator.new()
# —— 弹药 / 换弹 / 切枪（v0.37）——
signal notice(text: String)
const RIFLE_MAG_MAX := 30
const PISTOL_MAG_MAX := 12
const SHOTGUN_MAG_MAX := 6
var mag_ammo := {"rifle": 30, "pistol": 12, "shotgun": 6, "uzi": 32}
var reserve_ammo := {"ammo": 300}   # v0.80 统一弹药池：所有枪械共用一种「弹药」（明日之后弹药箱口径）
var _reload_t := -1.0
var _reload_dur := 2.05
var _reload_kind := ""
var _reload_flags := 0
var _switch_to := ""
var _switch_elapsed := -1.0
var _switch_swapped := false
var _switch_dip := 0.0
var _rifle_mag_node: Node3D
var _rifle_mag_base := Vector3.ZERO
var _rifle_bolt_node: Node3D
var _rifle_bolt_base := Vector3.ZERO
var _pistol_mag_node: Node3D
var _pistol_mag_base := Vector3.ZERO
var _pistol_slide_node: Node3D
var _pistol_slide_base := Vector3.ZERO
var _held_rifle_mag: Node3D
var _held_pistol_mag: Node3D
var _dropped_mags: Array = []
var _sfx_pool: Array = []
var _sfx_idx := 0
var _tracers: Array = []
var _left_palm_meshes: Array = []
var _skin_col := Color(0.76, 0.56, 0.40)
var hair_locks: Array = []   # v0.17 发束/发片枢轴（发尾滞后摆动用）
var _hair_lag := 0.0
var _hair_lag_z := 0.0

var run_ratio := 0.0
var crouch_ratio := 0.0
var move_speed := 0.0   # 玩家当前实际移速（m/s），用于 speed-matched 动画速率
var turn_lean := 0.0    # 转身内倾角（rad，左倾为正；由 Player3D 按转向角速度给）
# —— v0.14 动画状态 ——
var move_input := false  # 玩家是否正按着方向（起步/停步过渡状态机用）
var move_dir := 0.0      # 相对朝向的移动方向（rad：0=正前、+左、PI=正后），给 8 方向 blend space
var turn_omega := 0.0    # 当前转身角速度（rad/s，左正）——头/肩/骨盆滞后的跟随通道
var turn_rem := 0.0      # 离目标朝向还差多少（rad）
var pivot_w := 0.0       # v0.71 转身迈步权重 0~1（Player3D 给：输入方向与朝向夹角大时 → 腿走正向迈步循环带转身）
const START_T := 0.12    # 起步过渡：3 个姿势帧，共约 0.12s（@60fps ≈ 7 帧，重心前压蹬地→前脚落步→接循环）
const STOP_T := 0.12     # 停步过渡：3 个姿势帧，收脚缓冲（并脚 + 屈膝下沉 + 微微后仰刹车）
const RUN_HEAD_DOWN := 0.16   # 跑时头往下压（rad，约 9°）：原来头靠 -lean*0.35 一直抬平，俯视角下像平着头跑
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
var slash_v := 0          # v0.17 挥砍变体序号（单手 竖劈/横扫/反斜劈 + 双手 大砍刀/长刀/大锤）
var z_atk_v := 0        # v0.26 丧尸攻击变体序号（每次出手随机换一招，不连续重复）
var _z_atk_last := -1
var _slash_gap := 9.0     # 距上次挥砍的时间（>1.6s 重新从第一套开始）
var hold_theta := 0.0   # v0.17 拿刀：手腕相对前臂的角度——站立自然下垂 0°，跑动时约 45°（刀与前臂成 45°）
var attack_t := -1.0
var attack_dur := 0.42
var attack_mode := "slash"   # slash 战斗挥砍 / chop 横砍树 / mine 竖挖矿
var chop_loop := false       # 砍树采集循环进行中（由 player3d 每帧设置）：循环间隙保持准备站姿、不回到笔直待机
var _dig_toss_done := false
var pluck_active := false       # 徒手拔采麻丛循环（由 player3d 采集状态每帧驱动，抄《明日之后》采麻）
var pluck_target: Node3D = null # 当前采麻目标麻丛
var pluck_phase := -1.0            # v0.74 采麻相位（秒，由 player3d 按这一记的挥动时间写入；-1 时回退自由累加的 _pluck_t）
const PLUCK_PERIOD := 1.17         # v0.75 采麻一记周期（与 Player3D.PLUCK_DUR 一致：3 记连续拔完一丛麻≈3.0s）
var _pluck_t := 0.0
var _pluck_w := 0.0
var loot_active := false         # 蹲下翻找补给箱（由 main 搜刮状态每帧驱动）
var loot_target: Node3D = null   # 翻找目标木箱（世界坐标换算手部伸入方向）
var heal_anim_kind := ""         # 治疗动作："" / "bandage"（低头缠绕左前臂） / "food"（举罐头进食）
var heal_anim_progress := 0.0    # 治疗读条进度 0..1（缠绕圈数与绷带圈增长跟读条精确同步）
var _loot_w := 0.0
var _heal_w := 0.0
var _loot_t := 0.0
var _heal_time := 0.0
var _bandage_roll: Node3D = null
var _bandage_sleeve: MeshInstance3D = null
var _food_can: Node3D = null
var _bandage_strip: MeshInstance3D = null
var _bandage_anchor: Node3D = null
var _act_w := 0.0            # 采集动作姿势权重（平滑过渡：待机 0 ↔ 动作 1）
var _prev_gather_loop: bool = false
var hit_t := -1.0
var stagger_t := -1.0     # v0.18 敌人被踢中后的趔趄后仰计时（秒，>0 时覆盖上肢/腿做踉跄）
var stagger_dur := 0.70
var dead := false
var _dead_t := 0.0
# v0.30 丧尸倒地/趴地起身
var _down_state := ""        # "" / "fall" / "lie" / "getup"
var _down_mode := "supine"   # supine 仰躺 / prone 趴地
var _down_t := 0.0
var _down_dur := 0.70
var _lie_seed := 0.0
var _t := 0.0
var hunch := 0.0
# v0.53 丧尸去木偶收势 + 吃尸体
var hide_backpack := false
# v0.73 穿戴装备：slot = "vest" / "shorts"，id = ""（空）或 "hemp_vest" / "hemp_shorts"
var gear_worn := {"vest": "", "shorts": ""}
var _gear_nodes := {}        # slot -> Array[Node3D] 本次穿上的网格实例（脱下时释放）
var _gear_mats := {}         # slot -> Array[Material]
var _base_shorts_mis: Array = []   # 素体白短裤的网格（穿上短裤装备时隐藏）
var _hemp_shader: Shader
const HEMP_SHADER_PATH := "res://shaders/hemp_cloth.gdshader"
# v0.72 主角素体：纯肉色 + 白短裤（方便后续叠加装备）；三种纯色肤色可选（黄/白/黑），build("player") 前设置或命令行 --skin white|yellow|black
var skin_tone := "yellow"
const SKIN_TONES := {
	"yellow": {"skin": Color(0.88, 0.69, 0.50), "skin_dark": Color(0.66, 0.49, 0.34), "skin_shade": Color(0.79, 0.59, 0.42), "skin_mid": Color(0.84, 0.64, 0.46),
		"lip": Color(0.80, 0.60, 0.49), "lip_light": Color(0.83, 0.64, 0.52)},
	"white": {"skin": Color(0.82, 0.71, 0.56), "skin_dark": Color(0.64, 0.53, 0.41), "skin_shade": Color(0.75, 0.64, 0.50), "skin_mid": Color(0.80, 0.69, 0.54),
		"lip": Color(0.82, 0.64, 0.56), "lip_light": Color(0.84, 0.66, 0.58)},
	"black": {"skin": Color(0.47, 0.34, 0.25), "skin_dark": Color(0.30, 0.205, 0.145), "skin_shade": Color(0.39, 0.27, 0.19), "skin_mid": Color(0.44, 0.31, 0.22),
		"lip": Color(0.42, 0.28, 0.23), "lip_light": Color(0.46, 0.31, 0.26)},
}
var z_feeding := false
var feed_corpse: Node3D = null
var _z_feed_w := 0.0
var _z_feed_t := 0.0
var _z_feed_event := false
var _meat_chunk: Node3D = null
const Z_FEED_PERIOD := 3.0
var _z_rec_t := -1.0
var _z_rec_dur := 1.08
var _z_rec_ph := 0.0
# —— v0.65 Mixamo 驱动丧尸（行走/追击/攻击）：离线重定向好的关节角曲线，见 assets/mixamo/zombie_motion.json ——
const ZM_PATH := "res://assets/mixamo/zombie_motion.json"
static var _zm_bank: Dictionary = {}
var _zm_ph_w := 0.0
var _zm_ph_c := 0.0
# —— v0.69 主角走/跑 Mixamo 重定向曲线（assets/mixamo/player_motion.json，由 tools/mixamo/retarget_player.py 离线生成）——
const PM_PATH := "res://assets/mixamo/player_motion.json"
static var _pm_bank: Dictionary = {}
var _pm_w := 0.0               # Mixamo 步态权重：0=程序步态 → 1=Mixamo 曲线（平滑过渡）
# 丧尸站立/行走（v0.21）：不对称拖步、卡顿节奏、站↔走缓冲
var _z_init := false
var _z_asym := 1.0
var _z_seed := 0.0
var _z_phase := 0.0
var _z_move := 0.0
var _z_stutter_t := 0.0
var _z_stutter_cd := 3.0
var chase_target := 0.0    # 追人权重（Zombie3D 每帧写：闲逛 0 / 追击 1）
var ground_speed := 0.0    # 当前实际水平移速（Zombie3D 每帧写）：用来把步频对到移速上，脚不打滑
var _z_chase := 0.0
var _rng := RandomNumberGenerator.new()


# —— v0.26 丧尸攻击多招（不再固定一招）：每行 [p, armR x/y/z, armL x/y/z, foreR, foreL, lean+, twist+, headPitch+, headRoll+, legL+, legR+, shinL+, shinR+, rootZ+]，首尾自动接回待机 ——
const Z_ATK_WALKER := [
	# 0 扑咬抓：收身张爪 → 右爪斜抓 + 低头前探咬 → 左爪补抓
	[
		[0.20, 1.30, -0.10, 0.95, 1.25, 0.15, -0.90, -0.55, -0.45, 0.14, 0.40, 0.30, 0.10, 0.06, -0.18, 0.00, -0.24, 0.08],
		[0.44, 1.05, 0.55, -0.25, 1.45, 0.05, -1.00, 0.95, -0.30, -0.36, -0.55, -0.50, -0.12, 0.44, -0.38, 0.28, -0.20, -0.32],
		[0.60, 1.45, -0.05, 0.95, 1.08, -0.55, 0.30, -0.30, 0.95, -0.28, 0.48, -0.34, 0.14, 0.38, -0.30, 0.22, -0.14, -0.26],
		[0.74, 0.90, 0.05, 0.15, 0.85, -0.05, -0.10, 0.35, 0.45, -0.14, 0.08, -0.12, 0.04, 0.18, -0.14, 0.08, -0.06, -0.08],
	],
	# 1 单手连挠：右爪高高举起 → 左上往右下连抓两下，头跟着侧咬
	[
		[0.16, 1.55, -0.25, 0.90, 0.85, 0.15, -0.55, -0.40, -0.10, 0.10, 0.46, 0.24, 0.10, 0.06, -0.16, 0.00, -0.22, 0.06],
		[0.32, 1.00, 0.55, -0.35, 1.20, -0.10, -0.40, 0.95, 0.15, -0.26, -0.42, -0.34, -0.10, 0.30, -0.30, 0.20, -0.16, -0.20],
		[0.46, 1.50, -0.15, 0.80, 1.30, -0.15, -0.45, -0.35, 0.30, -0.22, 0.26, -0.30, 0.06, 0.42, -0.32, 0.24, -0.18, -0.24],
		[0.60, 1.02, 0.58, -0.32, 1.35, -0.20, -0.50, 1.00, 0.30, -0.36, -0.52, -0.48, -0.10, 0.40, -0.34, 0.24, -0.16, -0.28],
		[0.76, 0.90, 0.10, 0.15, 0.85, -0.05, -0.15, 0.40, 0.45, -0.16, 0.12, -0.12, 0.02, 0.18, -0.14, 0.08, -0.06, -0.08],
	],
	# 2 双爪夹头咬：双手向前抓向玩家肩/头 → 合拢往里拉 + 低头狠咬
	[
		[0.20, 1.75, -0.35, 0.35, 1.70, 0.35, -0.35, -0.30, -0.30, 0.08, 0.16, 0.18, 0.06, 0.05, -0.15, 0.00, -0.20, 0.08],
		[0.44, 1.35, 0.70, -0.05, 1.30, -0.70, 0.05, 0.95, 0.95, -0.34, -0.10, -0.56, -0.06, 0.40, -0.34, 0.26, -0.18, -0.32],
		[0.60, 1.05, 0.45, -0.10, 1.00, -0.45, 0.10, 0.85, 0.85, -0.26, 0.04, -0.36, 0.04, 0.34, -0.28, 0.20, -0.12, -0.24],
		[0.76, 0.80, 0.10, 0.10, 0.78, -0.10, -0.10, 0.45, 0.45, -0.14, 0.04, -0.12, 0.02, 0.16, -0.12, 0.08, -0.05, -0.08],
	],
	# 3 侧身斜咬：身体侧扭、脖子斜探出去叼一口，单手抓空回拉
	[
		[0.20, 0.90, -0.20, 0.70, 1.20, 0.15, -0.45, -0.25, -0.20, 0.10, 0.62, 0.24, 0.24, 0.04, -0.14, 0.00, -0.20, 0.06],
		[0.46, 1.20, 0.30, 0.55, 0.65, 0.10, -0.30, 0.45, 0.20, -0.34, -0.72, -0.54, -0.26, 0.40, -0.34, 0.26, -0.18, -0.30],
		[0.60, 1.35, 0.55, -0.20, 0.80, -0.05, 0.15, 0.75, 0.35, -0.30, -0.48, -0.22, -0.18, 0.34, -0.28, 0.20, -0.14, -0.24],
		[0.76, 0.85, 0.10, 0.15, 0.80, 0.00, -0.10, 0.40, 0.40, -0.14, -0.10, -0.10, -0.04, 0.16, -0.12, 0.08, -0.06, -0.08],
	],
]
const Z_ATK_BRUTE := [
	# 0 扑咬抓（张爪前扑低头罩住玩家咬）
	[
		[0.20, 1.30, -0.10, 0.95, 1.25, 0.15, -0.90, -0.55, -0.45, 0.14, 0.40, 0.30, 0.10, 0.06, -0.18, 0.00, -0.24, 0.08],
		[0.44, 1.05, 0.55, -0.25, 1.45, 0.05, -1.00, 0.95, -0.30, -0.36, -0.55, -0.50, -0.12, 0.44, -0.38, 0.28, -0.20, -0.32],
		[0.60, 1.45, -0.05, 0.95, 1.08, -0.55, 0.30, -0.30, 0.95, -0.28, 0.48, -0.34, 0.14, 0.38, -0.30, 0.22, -0.14, -0.26],
		[0.74, 0.90, 0.05, 0.15, 0.85, -0.05, -0.10, 0.35, 0.45, -0.14, 0.08, -0.12, 0.04, 0.18, -0.14, 0.08, -0.06, -0.08],
	],
	# 1 单臂横抡大爪：侧身把一只粗爪抡圆了扫过来，躯干大幅扭转
	[
		[0.22, 1.35, -0.45, 0.95, 1.10, 0.30, -0.60, -0.40, -0.25, 0.10, 0.78, 0.22, 0.10, 0.06, -0.16, 0.00, -0.22, 0.06],
		[0.46, 1.05, 0.95, -0.45, 1.25, 0.10, -0.70, 0.80, -0.20, -0.34, -0.85, -0.40, -0.14, 0.36, -0.32, 0.24, -0.16, -0.30],
		[0.62, 0.90, 0.35, -0.10, 1.40, -0.25, 0.55, 0.70, -0.30, -0.28, -0.30, -0.18, 0.10, 0.30, -0.26, 0.18, -0.12, -0.24],
		[0.78, 0.80, 0.10, 0.12, 0.85, -0.05, 0.10, 0.40, 0.40, -0.14, -0.06, -0.10, 0.02, 0.16, -0.12, 0.08, -0.06, -0.08],
	],
	# 2 双爪夹头咬
	[
		[0.20, 1.75, -0.35, 0.35, 1.70, 0.35, -0.35, -0.30, -0.30, 0.08, 0.16, 0.18, 0.06, 0.05, -0.15, 0.00, -0.20, 0.08],
		[0.44, 1.35, 0.70, -0.05, 1.30, -0.70, 0.05, 0.95, 0.95, -0.34, -0.10, -0.56, -0.06, 0.40, -0.34, 0.26, -0.18, -0.32],
		[0.60, 1.05, 0.45, -0.10, 1.00, -0.45, 0.10, 0.85, 0.85, -0.26, 0.04, -0.36, 0.04, 0.34, -0.28, 0.20, -0.12, -0.24],
		[0.76, 0.80, 0.10, 0.10, 0.78, -0.10, -0.10, 0.45, 0.45, -0.14, 0.04, -0.12, 0.02, 0.16, -0.12, 0.08, -0.05, -0.08],
	],
]

func set_skin_tone(t: String) -> void:
	if SKIN_TONES.has(t):
		skin_tone = t


func build(k: String) -> void:
	kind = k
	# v0.72 命令行覆盖肤色：--skin white / --skin=black（仅主角）
	if k == "player":
		var args := OS.get_cmdline_user_args()
		for i in args.size():
			var a: String = args[i]
			if a == "--skin" and i + 1 < args.size():
				set_skin_tone(args[i + 1])
			elif a.begins_with("--skin="):
				set_skin_tone(a.substr(7))
	_rng.seed = hash(k) + 17
	var p := _palette(k)
	_pal = p
	_pal_style.clear()
	if k == "player":
		# v0.43 材质分层：按配色键登记每个颜色用什么程序化材质（0 布料 / 1 皮革 / 2 金属 / 3 皮肤）
		for kn in ["shirt", "shirt_light", "shirt_dark", "sleeve", "sleeve_light", "pants", "pants_dark", "pack", "pack_dark", "roll", "wrap", "shorts", "shorts_band"]:
			_pal_style[p[kn]] = 0
		for kn in ["belt", "boots", "boots_light", "sole", "grip"]:
			_pal_style[p[kn]] = 1
		for kn in ["metal", "blade"]:
			_pal_style[p[kn]] = 2
		for kn in ["skin", "skin_dark", "skin_shade", "skin_mid"]:
			_pal_style[p[kn]] = 3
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


func _sglow(parent: Node3D, mesh: ArrayMesh, col: Color, pos: Vector3, em: Color, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(col, 0.55, 0.0, em)
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	return mi


# ———————— v0.19 丧尸建模（走尸 / 冲撞者）：平滑放样有机体，替掉旧的方盒拼 ————————
# 骨架/枢轴与旧版一致：pelvis(root_visual 0,0.90,0) · torso(root_visual 0,1.00,0) · head(torso 0,0.58,0)
# · arm_l/r(torso ∓0.30,0.46,0) · fore(arm 0,-0.30,0) · leg_l/r(root_visual ∓0.11,0.90,0) · shin(leg 0,-0.42,0)
func _build_zombie(p: Dictionary) -> void:
	var skin: Color = p["skin"]
	var skin_dk := skin.darkened(0.30)
	var skin_lt := skin.lightened(0.10)
	var shirt: Color = p["shirt"]
	var shirt_dk: Color = p["shirt_dark"]
	var pants: Color = p["pants"]
	var pants_dk: Color = p["pants_dark"]
	var boots: Color = p["boots"]
	var blood: Color = p["blood"]
	var eye: Color = p["eye"]
	var eye_em: Color = p.get("eye_glow", Color(0, 0, 0))
	var bone := Color(0.74, 0.68, 0.54)
	var brute := kind == "brute"
	var w := 1.32 if brute else 1.0     # 体型系数：走尸瘦削干瘪、冲撞者粗壮臃肿

	# —— 骨盆（loft 胯部 + 腰带）——
	pelvis = _node(root_visual, Vector3(0.0, 0.90, 0.0))
	_smooth(pelvis, ModelKit.loft([
		Vector4(0.0, 0.0, -0.115, 0.0),
		Vector4(0.165 * w, 0.115 * w, -0.07, 0.0),
		Vector4(0.200 * w, 0.132 * w, 0.0, 0.0),
		Vector4(0.182 * w, 0.122 * w, 0.07, 0.0),
		Vector4(0.0, 0.0, 0.115, 0.0),
	], 14), pants_dk)
	_smooth(pelvis, ModelKit.ellipsoid(0.200 * w, 0.030, 0.128 * w, Vector3(0.0, 0.070, 0.0), 5, 14), p["belt"])
	if brute:
		# 冲撞者：腰胯挂着破布片
		_smooth(pelvis, ModelKit.ellipsoid(0.085, 0.150, 0.040, Vector3.ZERO, 5, 10), shirt_dk, Vector3(-0.12, -0.05, -0.155), 0.95, 0.0, Vector3(0.0, 0.25, 0.18))

	# —— 躯干（腰→胸→肩整块放样；上端前探，配合 hunch 的驼背）——
	torso = _node(root_visual, Vector3(0.0, 1.00, 0.0))
	if brute:
		# 巨型冲撞者：桶状身躯、宽肩高斜方肌、鼓肚腩；光着上身带破布肩带
		_smooth(torso, ModelKit.loft([
			Vector4(0.0, 0.0, -0.06, 0.0),
			Vector4(0.245, 0.185, 0.0, 0.0),
			Vector4(0.305, 0.245, 0.13, -0.03),
			Vector4(0.335, 0.250, 0.26, -0.035),
			Vector4(0.375, 0.235, 0.40, -0.05),
			Vector4(0.415, 0.215, 0.52, -0.075),
			Vector4(0.250, 0.170, 0.60, -0.085),
			Vector4(0.150, 0.130, 0.66, -0.09),
			Vector4(0.0, 0.0, 0.71, -0.09),
		], 16), skin_dk)
		# 鼓起来的肚腩 + 胸肌块
		_smooth(torso, ModelKit.ellipsoid(0.265, 0.215, 0.195, Vector3(0.0, 0.150, -0.095), 7, 14), skin)
		for sx in [-1.0, 1.0]:
			_smooth(torso, ModelKit.ellipsoid(0.150, 0.135, 0.080, Vector3(sx * 0.155, 0.415, -0.205), 5, 12), skin)
		# 斜挎肩带 + 腰封（破布条）
		_smooth(torso, ModelKit.ellipsoid(0.375, 0.070, 0.255, Vector3.ZERO, 5, 14), shirt_dk, Vector3(0.02, 0.475, -0.045), 0.95, 0.0, Vector3(0.0, 0.0, 0.42))
		_smooth(torso, ModelKit.ellipsoid(0.300, 0.050, 0.225, Vector3(0.0, 0.085, -0.020), 5, 14), shirt_dk)
		# 胸口烂肉/血口 + 腹侧血渍
		_smooth(torso, ModelKit.ellipsoid(0.105, 0.080, 0.045, Vector3(-0.145, 0.365, -0.245), 5, 10), blood)
		_smooth(torso, ModelKit.ellipsoid(0.075, 0.020, 0.030, Vector3(0.110, 0.205, -0.265), 4, 8), blood)
		# 背上的骨刺（三根，朝后上方）
		for i in 3:
			_smooth(torso, ModelKit.bone(0.050, 0.010, 0.17, 10, true, false), bone,
				Vector3(-0.19 + i * 0.19, 0.42 - absf(i - 1) * 0.03, 0.195), 0.9, 0.0, Vector3(-2.55 - absf(i - 1) * 0.10, 0.0, (i - 1) * -0.28))
		# 肩头鼓包（烂肉增生）
		for sx in [-1.0, 1.0]:
			_smooth(torso, ModelKit.ellipsoid(0.095, 0.075, 0.095, Vector3(sx * 0.355, 0.545, -0.055), 5, 10), skin_dk)
		# 粗脖颈（前探接住头颅）
		_smooth(torso, ModelKit.ellipsoid(0.105, 0.095, 0.130, Vector3(0.0, 0.630, -0.155), 6, 12), skin_dk)
	else:
		# 游荡丧尸：干瘪驼背，破旧长袖衬衫罩着骨架，左胸破开露出肋骨
		_smooth(torso, ModelKit.loft([
			Vector4(0.0, 0.0, -0.07, 0.0),
			Vector4(0.146, 0.102, 0.00, 0.0),
			Vector4(0.146, 0.102, 0.10, -0.006),   # 窄腰（干瘪）
			Vector4(0.170, 0.114, 0.21, -0.024),
			Vector4(0.210, 0.132, 0.32, -0.046),   # 肋廓
			# v0.31：驼背不再用单独的椭球贴在后背（会露出一个圆球），改成把驼峰做进放样轮廓里（前胸位置基本不变、后背往上鼓）
			Vector4(0.235, 0.150, 0.400, -0.058),
			Vector4(0.258, 0.168, 0.465, -0.048),  # 驼峰（上背最鼓处）
			Vector4(0.264, 0.170, 0.525, -0.056),  # 前探的宽肩
			Vector4(0.212, 0.148, 0.568, -0.068),  # 塌斜方肌（往脖子收）
			Vector4(0.108, 0.086, 0.612, -0.094),
			Vector4(0.0, 0.0, 0.640, -0.094),
		], 16), shirt)
		# 脖子：细、前探（原来头直接插在躯干上，像个套头木偶）
		_smooth(torso, ModelKit.bone(0.048, 0.060, 0.125, 10), skin_dk, Vector3(0.0, 0.700, -0.088), 0.9, 0.0, Vector3(-0.18, 0.0, 0.05))
		# 脖子上青紫勒痕/尸斑
		_smooth(torso, ModelKit.ellipsoid(0.052, 0.012, 0.056, Vector3.ZERO, 4, 10), Color(0.20, 0.15, 0.20), Vector3(0.0, 0.618, -0.092), 0.95, 0.0, Vector3(-0.18, 0.0, 0.10))
		# 衬衫上的污渍：肩头灰泥印、背后血抹痕、腰侧油渍（v0.41 按放样表面重新贴合，不再浮在衣服外面/埋在里面）
		_smooth(torso, ModelKit.ellipsoid(0.044, 0.030, 0.010, Vector3.ZERO, 4, 8), shirt_dk, Vector3(0.150, 0.480, -0.1925), 0.98, 0.0, Vector3(0.0, 0.0, -0.46))
		_smooth(torso, ModelKit.ellipsoid(0.032, 0.055, 0.012, Vector3.ZERO, 4, 8), shirt_dk, Vector3(-0.105, 0.120, 0.0703), 0.98, 0.0, Vector3(0.10, 0.3, 0.2))
		_smooth(torso, ModelKit.ellipsoid(0.040, 0.028, 0.010, Vector3.ZERO, 4, 8), shirt_dk, Vector3(0.040, 0.185, -0.1328), 0.98, 0.0, Vector3(0.0, 0.0, 0.35))
		# 左胸破洞（v0.41）：原来整块皮肉/肋骨放在 z≈-0.14，实际胸口放样表面在 z≈-0.18，整个被衬衫包在里面看不见；
		# 改成三片贴着胸廓曲面的窄贴片 + 沿曲面走的肋骨，真正露出来
		_smooth(torso, ModelKit.ellipsoid(0.031, 0.072, 0.011, Vector3(-0.112, 0.355, -0.1738), 4, 10), skin_dk)
		_smooth(torso, ModelKit.ellipsoid(0.031, 0.074, 0.011, Vector3(-0.075, 0.355, -0.1848), 4, 10), skin_dk)
		_smooth(torso, ModelKit.ellipsoid(0.031, 0.070, 0.011, Vector3(-0.038, 0.355, -0.1910), 4, 10), skin_dk)
		for rb in [
			[Vector3(-0.126, 0.392, -0.1808), Vector3(-0.094, 0.392, -0.1905), Vector3(-0.062, 0.392, -0.1939), Vector3(-0.030, 0.392, -0.1989)],
			[Vector3(-0.126, 0.355, -0.1826), Vector3(-0.094, 0.355, -0.1925), Vector3(-0.062, 0.355, -0.1970), Vector3(-0.030, 0.355, -0.2007)],
			[Vector3(-0.126, 0.318, -0.1808), Vector3(-0.094, 0.318, -0.1905), Vector3(-0.062, 0.318, -0.1939), Vector3(-0.030, 0.318, -0.1989)],
		]:
			for ri in 3:
				_fseg(torso, rb[ri], rb[ri + 1], 0.0125, 0.0105, bone.darkened(0.18))
		# 破洞边翻起的布边（三小片贴着胸廓下沿）+ 破洞下沿渗出的暗血
		_smooth(torso, ModelKit.ellipsoid(0.022, 0.020, 0.010, Vector3.ZERO, 4, 8), shirt_dk, Vector3(-0.112, 0.262, -0.1351), 0.95, 0.0, Vector3(0.0, 0.0, 0.22))
		_smooth(torso, ModelKit.ellipsoid(0.024, 0.022, 0.010, Vector3.ZERO, 4, 8), shirt_dk, Vector3(-0.075, 0.262, -0.1488), 0.95, 0.0, Vector3(0.0, 0.0, 0.10))
		_smooth(torso, ModelKit.ellipsoid(0.022, 0.020, 0.010, Vector3.ZERO, 4, 8), shirt_dk, Vector3(-0.038, 0.262, -0.1564), 0.95, 0.0, Vector3(0.0, 0.0, -0.06))
		var blood_dk := blood.darkened(0.42)
		_smooth(torso, ModelKit.ellipsoid(0.024, 0.018, 0.009, Vector3.ZERO, 4, 8), blood_dk, Vector3(-0.070, 0.238, -0.140), 0.9, 0.0, Vector3(0.0, 0.0, 0.18))
		# 右肋到腰侧的血渍（v0.41）：压暗、压扁、拆成主渍 + 两道流痕 + 溅点，不再是一整块凸起的红补丁
		_smooth(torso, ModelKit.ellipsoid(0.048, 0.060, 0.009, Vector3.ZERO, 4, 10), blood_dk, Vector3(0.088, 0.230, -0.1246), 0.88, 0.0, Vector3(0.0, 0.0, 0.14))
		_smooth(torso, ModelKit.ellipsoid(0.013, 0.042, 0.008, Vector3.ZERO, 4, 8), blood_dk, Vector3(0.076, 0.166, -0.107), 0.88, 0.0, Vector3(0.0, 0.0, 0.06))
		_smooth(torso, ModelKit.ellipsoid(0.008, 0.024, 0.007, Vector3(0.104, 0.134, -0.0833), 4, 8), blood_dk, Vector3.ZERO, 0.88)
		_smooth(torso, ModelKit.ellipsoid(0.014, 0.010, 0.006, Vector3(0.112, 0.286, -0.1374), 4, 8), blood_dk, Vector3.ZERO, 0.88)
		# 下摆撕烂的布条（正面两片 + 背面两片，长短不一；v0.41 贴着胯部/下摆曲面，上端收进衣摆里）
		_smooth(torso, ModelKit.ellipsoid(0.070, 0.095, 0.020, Vector3.ZERO, 5, 10), shirt_dk, Vector3(-0.092, -0.020, -0.082), 0.95, 0.0, Vector3(0.0, 0.0, 0.20))
		_smooth(torso, ModelKit.ellipsoid(0.060, 0.080, 0.020, Vector3.ZERO, 5, 10), shirt_dk, Vector3(0.082, -0.012, -0.076), 0.95, 0.0, Vector3(0.0, 0.0, -0.16))
		_smooth(torso, ModelKit.ellipsoid(0.045, 0.082, 0.020, Vector3.ZERO, 5, 10), shirt_dk, Vector3(0.026, -0.006, 0.094), 0.95, 0.0, Vector3(0.0, 0.0, -0.12))
		_smooth(torso, ModelKit.ellipsoid(0.036, 0.062, 0.020, Vector3.ZERO, 5, 10), shirt_dk, Vector3(-0.048, -0.016, 0.086), 0.95, 0.0, Vector3(0.0, 0.0, 0.14))
		# 右肩衣服磨破露肩（颜色贴近肤色，不再是一块棕垫肩）
		_smooth(torso, ModelKit.ellipsoid(0.052, 0.045, 0.052, Vector3(0.228, 0.515, -0.098), 5, 10), skin.darkened(0.12))

	# —— 头 ——
	head = _node(torso, Vector3(0.0, 0.610, -0.096) if not brute else Vector3(0.0, 0.585, 0.0))
	_build_zombie_head(head, p, 0.94 if brute else 1.02, brute)
	if brute:
		head.position = Vector3(0.0, 0.67, -0.225)   # 冲撞者：头颅前探出胸口、压在双肩之间，俯视角能看清脸

	# —— 双臂：破袖 + 裸露前臂 + 爪手 ——
	for side in [-1.0, 1.0]:
		var is_l: bool = side < 0.0
		var arm := _node(torso, Vector3(side * 0.30 * 1.14, 0.46, -0.02) if brute else Vector3(side * 0.252, 0.495, -0.080))
		if is_l:
			arm_l = arm
		else:
			arm_r = arm
		var r_up := 0.132 if brute else 0.078
		var r_fo := 0.135 if brute else 0.060
		var fore := _node(arm, Vector3(0.0, -0.30, 0.0))
		if is_l:
			fore_l = fore
		else:
			fore_r = fore
		if brute:
			# 冲撞者：两条粗胳膊光着，肩上挂着一圈撕烂的袖箍
			_smooth(arm, ModelKit.bone(r_up, r_up * 0.86, 0.30, 12), skin, Vector3.ZERO)
			_smooth(arm, ModelKit.ellipsoid(r_up * 1.10, 0.060, r_up * 1.05, Vector3(0.0, -0.045, 0.0), 5, 12), shirt_dk)
			_smooth(fore, ModelKit.bone(r_fo, r_fo * 0.80, 0.26, 12), skin_dk, Vector3.ZERO)
			_smooth(fore, ModelKit.ellipsoid(r_fo * 0.95, 0.130, r_fo * 0.95, Vector3(0.0, -0.105, 0.0), 5, 12), skin)
			# 大拳头（厚掌 + 四指指节 + 拇指）
			_smooth(fore, ModelKit.ellipsoid(0.135, 0.120, 0.130, Vector3(0.0, -0.305, -0.010), 6, 12), skin_dk)
			for fi in 4:
				var fx := -0.070 + fi * 0.046
				_fseg(fore, Vector3(fx, -0.355, -0.085), Vector3(fx, -0.375, -0.130), 0.030, 0.024, skin)
			_fseg(fore, Vector3(-side * 0.105, -0.285, -0.055), Vector3(-side * 0.125, -0.345, -0.095), 0.034, 0.026, skin)
		else:
			# 走尸（v0.28.1 手臂）：纯放样塑形（不用贴片椭球/外露筋线），左臂裸臂干瘦带肌肉起伏与弯度，右臂松垮烂长袖
			if is_l:
				# 肩头撕开的残袖边（包住肩峰的一小圈布，斜搭）
				_smooth(arm, ModelKit.loft([
					Vector4(0.0, 0.0, 0.030, 0.0),
					Vector4(0.076, 0.080, 0.006, 0.0),
					Vector4(0.086, 0.088, -0.024, 0.004),
					Vector4(0.076, 0.078, -0.058, 0.008),
					Vector4(0.062, 0.064, -0.070, 0.010),
					Vector4(0.0, 0.0, -0.074, 0.010),
				], 12), shirt_dk)
				# 上臂：三角肌峰→肱二头前鼓→肘上细→肘尖后凸（cz 偏移做弯）
				_smooth(arm, ModelKit.loft([
					Vector4(0.0, 0.0, 0.052, 0.0),
					Vector4(0.056, 0.060, 0.026, 0.0),
					Vector4(0.072, 0.076, -0.016, -0.002),
					Vector4(0.076, 0.078, -0.048, -0.006),
					Vector4(0.068, 0.070, -0.098, -0.010),
					Vector4(0.056, 0.058, -0.162, -0.006),
					Vector4(0.045, 0.046, -0.226, 0.002),
					Vector4(0.047, 0.046, -0.278, 0.011),
					Vector4(0.036, 0.036, -0.312, 0.008),
					Vector4(0.0, 0.0, -0.326, 0.008),
				], 12), skin_dk)
				# 肘尖小骨包（同色、大半埋进上臂里）
				_smooth(arm, ModelKit.ellipsoid(0.024, 0.028, 0.022, Vector3(0.0, -0.289, 0.032), 5, 8), skin_dk)
				# 前臂：肘下肌腹最粗→腕部收细成骨腕，整体向前弯
				_smooth(fore, ModelKit.loft([
					Vector4(0.0, 0.0, 0.026, 0.0),
					Vector4(0.040, 0.040, 0.008, 0.0),
					Vector4(0.047, 0.048, -0.012, -0.004),
					Vector4(0.052, 0.052, -0.052, -0.008),
					Vector4(0.046, 0.046, -0.104, -0.013),
					Vector4(0.036, 0.036, -0.162, -0.016),
					Vector4(0.030, 0.031, -0.214, -0.016),
					Vector4(0.028, 0.028, -0.244, -0.014),
					Vector4(0.033, 0.031, -0.266, -0.011),
					Vector4(0.024, 0.023, -0.284, -0.008),
					Vector4(0.0, 0.0, -0.290, -0.008),
				], 12), skin_dk)
			else:
				# 长袖：肩峰鼓包→松垮布褶鼓缩交替→下摆外翻毛边，整体略向后垂
				_smooth(arm, ModelKit.loft([
					Vector4(0.0, 0.0, 0.062, 0.0),
					Vector4(0.064, 0.066, 0.032, 0.0),
					Vector4(0.084, 0.086, 0.004, 0.002),
					Vector4(0.095, 0.093, -0.026, 0.006),
					Vector4(0.087, 0.087, -0.074, 0.008),
					Vector4(0.092, 0.089, -0.116, 0.004),
					Vector4(0.081, 0.081, -0.158, 0.000),
					Vector4(0.090, 0.087, -0.200, 0.002),
					Vector4(0.079, 0.078, -0.244, 0.006),
					Vector4(0.088, 0.084, -0.278, 0.010),
					Vector4(0.076, 0.072, -0.296, 0.012),
					Vector4(0.0, 0.0, -0.300, 0.012),
				], 12), shirt)
				# 袖口下露出的肘部皮肉
				_smooth(arm, ModelKit.ellipsoid(0.045, 0.048, 0.044, Vector3(0.0, -0.288, 0.006), 5, 10), skin_dk)
				# 前臂：挂着半截烂袖筒（前端松口），袖筒以下裸皮直至腕骨
				_smooth(fore, ModelKit.loft([
					Vector4(0.0, 0.0, 0.018, 0.0),
					Vector4(0.054, 0.052, 0.004, 0.0),
					Vector4(0.058, 0.056, -0.044, -0.004),
					Vector4(0.050, 0.050, -0.080, -0.006),
					Vector4(0.042, 0.042, -0.090, -0.006),
					Vector4(0.0, 0.0, -0.094, -0.006),
				], 12), shirt_dk)
				_smooth(fore, ModelKit.loft([
					Vector4(0.0, 0.0, -0.066, -0.004),
					Vector4(0.042, 0.043, -0.082, -0.006),
					Vector4(0.048, 0.049, -0.108, -0.009),
					Vector4(0.042, 0.043, -0.146, -0.012),
					Vector4(0.034, 0.035, -0.190, -0.014),
					Vector4(0.029, 0.030, -0.228, -0.014),
					Vector4(0.032, 0.030, -0.258, -0.012),
					Vector4(0.024, 0.023, -0.282, -0.008),
					Vector4(0.0, 0.0, -0.290, -0.008),
				], 12), skin_dk)
			# 爪手：枯瘦薄掌（略内扣），四指两节、并拢些、明显弯向掌心，指尖细+暗甲
			_fine_mottle = true   # 手部小件同样用细腐斑
			_smooth(fore, ModelKit.loft([
				Vector4(0.0, 0.0, -0.274, -0.008),
				Vector4(0.030, 0.022, -0.286, -0.012),
				Vector4(0.038, 0.027, -0.312, -0.014),
				Vector4(0.040, 0.026, -0.338, -0.020),
				Vector4(0.033, 0.021, -0.354, -0.026),
				Vector4(0.0, 0.0, -0.360, -0.028),
			], 10), skin_dk)
			for fi in 4:
				var fx2 := -0.027 + fi * 0.018
				var l1 := 0.046 if fi == 1 or fi == 2 else 0.038
				var l2 := 0.044 if fi == 1 or fi == 2 else 0.034
				var b0 := Vector3(fx2, -0.350, -0.024)
				var b1 := b0 + Vector3((fi - 1.5) * 0.006, -l1, -0.026)
				var b2 := b1 + Vector3((fi - 1.5) * 0.002, -l2 * 0.52, -l2 * 0.86)
				_fseg(fore, b0, b1, 0.0115, 0.0095, skin_dk)
				_fseg(fore, b1, b2, 0.0095, 0.0055, skin_dk)
				_smooth(fore, ModelKit.ellipsoid(0.0050, 0.009, 0.004, Vector3.ZERO, 3, 6), Color(0.15, 0.13, 0.10),b2 + Vector3(0.0, -0.003, -0.003), 0.75, 0.0, Vector3(0.7, 0.0, 0.0))
			# 拇指：两节，从掌根侧面向内下扣
			var tb := Vector3(-side * 0.032, -0.298, -0.016)
			var tm := tb + Vector3(-side * 0.032, -0.030, -0.024)
			var tt := tm + Vector3(-side * 0.010, -0.028, -0.030)
			_fseg(fore, tb, tm, 0.0130, 0.0105, skin_dk)
			_fseg(fore, tm, tt, 0.0105, 0.0065, skin_dk)
			_fine_mottle = false

	# —— 双腿：破裤 + 膝/小腿裸露 + 脚 ——
	for side in [-1.0, 1.0]:
		var is_l: bool = side < 0.0
		var leg := _node(root_visual, Vector3(side * 0.114 * w, 0.90, 0.0))
		if is_l:
			leg_l = leg
		else:
			leg_r = leg
		var shin := _node(leg, Vector3(0.0, -0.42, 0.0))
		var foot := _node(shin, Vector3(0.0, -0.405, 0.0))   # 脚踝枢轴（起身 IK 用来把鞋底压平贴地）
		if is_l:
			shin_l = shin
			foot_l = foot
		else:
			shin_r = shin
			foot_r = foot
		if brute:
			# 冲撞者：粗腿 + 破裤衩 + 大赤脚（脚趾分明）
			_smooth(leg, ModelKit.bone(0.142, 0.120, 0.42, 12), pants_dk, Vector3.ZERO)
			_smooth(shin, ModelKit.bone(0.118, 0.102, 0.36, 12), pants, Vector3.ZERO)
			_smooth(shin, ModelKit.ellipsoid(0.098, 0.060, 0.120, Vector3(0.0, -0.145, 0.0), 5, 10), shirt_dk)
			_smooth(foot, ModelKit.ellipsoid(0.095, 0.075, 0.170, Vector3(0.0, 0.020, -0.050), 6, 12), skin_dk)
			for ti in 4:
				_fseg(foot, Vector3(-0.052 + ti * 0.034, -0.020, -0.185), Vector3(-0.056 + ti * 0.036, -0.025, -0.235), 0.024, 0.018, skin)
		else:
			# 走尸：左腿裤管撕到膝下露小腿，右腿裤管完整；左脚烂靴、右脚赤脚
			_smooth(leg, ModelKit.bone(0.098, 0.084, 0.42, 12, true, false), pants, Vector3.ZERO)
			# 裤子上的泥渍
			_smooth(leg, ModelKit.ellipsoid(0.070, 0.050, 0.030, Vector3(0.010, -0.260, -0.060), 4, 8), Color(0.15, 0.12, 0.09), Vector3.ZERO, 0.98)
			if is_l:
				# 撕烂的裤脚边：一圈外翻布边 + 贴着裤管垂下的一小条布丝
				_smooth(leg, ModelKit.bone(0.098, 0.090, 0.050, 12, false, false), pants_dk, Vector3(0.0, -0.330, 0.0))
				_smooth(leg, ModelKit.bone(0.026, 0.010, 0.065, 6), pants_dk, Vector3(0.060, -0.345, -0.038), 0.95, 0.0, Vector3(0.10, 0.0, -0.12))
				_smooth(shin, ModelKit.bone(0.068, 0.056, 0.36, 12, true, false), skin_dk, Vector3.ZERO)
				# 突出的膝盖骨（贴着小腿顶端）
				_smooth(shin, ModelKit.ellipsoid(0.042, 0.046, 0.028, Vector3(0.0, 0.006, -0.046), 5, 10), skin_dk)
				# 赤脚 + 脚趾
				_smooth(foot, ModelKit.ellipsoid(0.060, 0.045, 0.135, Vector3(0.0, 0.017, -0.045), 5, 12), skin_dk)
				for ti in 4:
					_fseg(foot, Vector3(-0.036 + ti * 0.024, 0.0, -0.150), Vector3(-0.038 + ti * 0.025, -0.003, -0.185), 0.016, 0.012, skin_dk)
			else:
				_smooth(shin, ModelKit.bone(0.076, 0.062, 0.36, 12, true, false), pants, Vector3.ZERO)
				_smooth(shin, ModelKit.ellipsoid(0.086, 0.042, 0.090, Vector3(0.0, -0.330, 0.0), 5, 12), pants_dk)
				# 裤脚磨破露一截小腿皮 + 血痕
				_smooth(shin, ModelKit.ellipsoid(0.036, 0.046, 0.022, Vector3(-0.022, -0.320, -0.046), 4, 8), skin_dk)
				_smooth(shin, ModelKit.ellipsoid(0.018, 0.030, 0.012, Vector3(-0.022, -0.322, -0.062), 4, 8), p["blood"])
				# 烂靴（靴筒跟小腿、靴身跟脚踝枢轴）
				_smooth(shin, ModelKit.ellipsoid(0.066, 0.072, 0.075, Vector3(0.0, -0.330, 0.0), 5, 12), boots)
				_smooth(foot, ModelKit.ellipsoid(0.070, 0.052, 0.145, Vector3(0.0, 0.013, -0.048), 5, 12), boots)



func _build_zombie_head(parent: Node3D, p: Dictionary, s: float, brute: bool) -> void:
	var skin: Color = p["skin"]
	var skin_dk := skin.darkened(0.32)
	var hair: Color = p["hair"]
	var eye: Color = p["eye"]
	var eye_em: Color = p.get("eye_glow", Color(0, 0, 0))
	var mouth: Color = p["mouth"]
	var blood: Color = p["blood"]
	var bone := Color(0.76, 0.70, 0.56)
	_fine_mottle = true   # 头部小件用更细更淡的腐斑（原来按躯干频率调，脸上是大块黑斑）
	# 颅骨放样（下颌 → 嘴 → 颧骨 → 眉弓 → 额 → 颅顶；上端略后收，不再宽扁）
	_smooth(parent, ModelKit.loft(([
		Vector4(0.0, 0.0, 0.0, -0.016),
		Vector4(0.060 * s, 0.072 * s, 0.024, -0.020),
		Vector4(0.084 * s, 0.098 * s, 0.070, -0.022),
		Vector4(0.098 * s, 0.110 * s, 0.120, -0.015),
		Vector4(0.102 * s, 0.114 * s, 0.166, -0.005),
		Vector4(0.098 * s, 0.110 * s, 0.216, 0.006),
		Vector4(0.068 * s, 0.080 * s, 0.256, 0.013),
		Vector4(0.0, 0.0, 0.276, 0.017),
	] if brute else [
		# 走尸：窄下巴、颧骨外突、太阳穴收窄（干瘪骷髅脸）
		Vector4(0.0, 0.0, -0.002, -0.020),
		Vector4(0.050 * s, 0.070 * s, 0.022, -0.026),
		Vector4(0.074 * s, 0.094 * s, 0.068, -0.024),
		Vector4(0.104 * s, 0.106 * s, 0.114, -0.014),
		Vector4(0.096 * s, 0.113 * s, 0.162, -0.004),
		Vector4(0.096 * s, 0.109 * s, 0.214, 0.007),
		Vector4(0.066 * s, 0.080 * s, 0.254, 0.013),
		Vector4(0.0, 0.0, 0.274, 0.017),
	]), 14), skin)
	# 眉弓：左右两道独立的眉棱（贴着脸面，不再是一条横贯的“帽檐”）
	for sx in [-1.0, 1.0]:
		if brute:
			_smooth(parent, ModelKit.ellipsoid(0.040 * s, 0.016 * s, 0.026 * s, Vector3.ZERO, 5, 10), skin_dk, Vector3(sx * 0.046 * s, 0.172 * s, -0.096 * s), 0.9, 0.0, Vector3(0.0, 0.0, sx * -0.18))
		else:
			# 走尸：眉骨向鼻梁压成 V 字（皱着眉、凶），左低右高不对称
			var by: float = (0.163 if sx < 0.0 else 0.171) * s
			_smooth(parent, ModelKit.ellipsoid(0.042 * s, 0.013 * s, 0.020 * s, Vector3.ZERO, 5, 10), skin_dk, Vector3(sx * 0.045 * s, by, -0.094 * s), 0.9, 0.0, Vector3(0.0, 0.0, sx * 0.30))
	# 眼窝（深色凹坑）+ 发光眼珠
	if brute:
		for sx in [-1.0, 1.0]:
			_smooth(parent, ModelKit.ellipsoid(0.036 * s, 0.026 * s, 0.020 * s, Vector3(sx * 0.046 * s, 0.142 * s, -0.098 * s), 5, 10), Color(0.025, 0.02, 0.02))
			_sglow(parent, ModelKit.ellipsoid(0.016 * s, 0.011 * s, 0.010 * s, Vector3.ZERO, 5, 10), eye, Vector3(sx * 0.046 * s, 0.141 * s, -0.112 * s), eye_em)
	else:
		# 走尸：深凹眼窝；左眼浑浊发白（死鱼眼，灰黄翳+偏斜暗瞳），右眼窝里只剩一点将熄的余烬
		for sx in [-1.0, 1.0]:
			# 顺着怒眉压出来的狭长眼裂（不是两个圆黑窟窿）
			_smooth(parent, ModelKit.ellipsoid(0.030 * s, 0.013 * s, 0.015 * s, Vector3.ZERO, 5, 10), Color(0.035, 0.028, 0.026), Vector3(sx * 0.046 * s, 0.139 * s, -0.099 * s), 0.95, 0.0, Vector3(0.0, 0.0, sx * 0.26))
			# 眼窝下缘的暗影（疲惫浮肿的青紫眼袋）
			_smooth(parent, ModelKit.ellipsoid(0.028 * s, 0.009 * s, 0.014 * s, Vector3(sx * 0.046 * s, 0.121 * s, -0.094 * s), 4, 8), Color(0.20, 0.17, 0.22))
		# 左眼：眼裂里一点浑浊灰白的死眼珠（暗淡无光，不发光）
		_smooth(parent, ModelKit.ellipsoid(0.011 * s, 0.007 * s, 0.007 * s, Vector3(-0.046 * s, 0.138 * s, -0.111 * s), 5, 8), Color(0.48, 0.47, 0.38), Vector3.ZERO, 0.55)
		# 右眼：眼裂深处一点暗红余烬（v0.41：再压小压扁、降亮度，像快熄的炭火而不是 LED 灯珠）
		_sglow(parent, ModelKit.ellipsoid(0.0075 * s, 0.0042 * s, 0.0055 * s, Vector3.ZERO, 5, 8), eye.darkened(0.12), Vector3(0.047 * s, 0.137 * s, -0.1085 * s), eye_em)
		var eg := parent.get_child(parent.get_child_count() - 1)
		if eg is MeshInstance3D:
			var egm = eg.material_override
			if egm is StandardMaterial3D:
				(egm as StandardMaterial3D).emission_energy_multiplier = 0.28
			elif egm is ShaderMaterial:
				(egm as ShaderMaterial).set_shader_parameter("emission_energy", 0.28)
	# 鼻梁 + 塌鼻头 + 两个鼻孔
	_smooth(parent, ModelKit.ellipsoid(0.017 * s, 0.038 * s, 0.020 * s, Vector3(0.0, 0.114 * s, -0.106 * s), 5, 10), skin_dk)
	_smooth(parent, ModelKit.ellipsoid(0.020 * s, 0.016 * s, 0.018 * s, Vector3(0.0, 0.094 * s, -0.116 * s), 5, 10), skin_dk)
	if brute:
		# 嘴：上唇 / 黑口 / 下唇 / 上排牙（嘴略张）
		_smooth(parent, ModelKit.ellipsoid(0.050 * s, 0.011 * s, 0.020 * s, Vector3(0.0, 0.066 * s, -0.094 * s), 5, 10), skin_dk)
		_smooth(parent, ModelKit.ellipsoid(0.046 * s, 0.026 * s, 0.018 * s, Vector3(0.0, 0.047 * s, -0.090 * s), 5, 10), mouth)
		for i in 4:
			_box(parent, Vector3(0.014 * s, 0.020 * s, 0.010 * s), Vector3((-0.027 + i * 0.018) * s, 0.054 * s, -0.104 * s), bone)
		_smooth(parent, ModelKit.ellipsoid(0.048 * s, 0.014 * s, 0.020 * s, Vector3(0.0, 0.028 * s, -0.090 * s), 5, 10), skin_dk)
		# 下巴 / 下颌
		_smooth(parent, ModelKit.ellipsoid(0.050 * s, 0.028 * s, 0.044 * s, Vector3(0.0, 0.006 * s, -0.042 * s), 5, 10), skin_dk)
	else:
		# 走尸嘴（v0.41）：下颌耷拉合不上，黑口腔大张；牙改成圆头小牙、牙根压在上下唇沿和牙床后面，
		# 不再是一颗颗悬在嘴外的方糖；上排缺正门牙
		var tooth_y := Color(0.46, 0.41, 0.29)
		var tooth_r := Color(0.35, 0.29, 0.19)
		var gum := Color(0.18, 0.045, 0.04)
		_smooth(parent, ModelKit.ellipsoid(0.040 * s, 0.027 * s, 0.014 * s, Vector3.ZERO, 6, 12), Color(0.075, 0.02, 0.02), Vector3(-0.003 * s, 0.048 * s, -0.101 * s), 0.95, 0.0, Vector3(0.0, 0.0, 0.14))
		# 上牙床（暗红牙龈）+ 上唇干缩（压在牙根前面）
		_smooth(parent, ModelKit.ellipsoid(0.030 * s, 0.006 * s, 0.008 * s, Vector3.ZERO, 4, 8), gum, Vector3(0.0, 0.0715 * s, -0.112 * s), 0.9, 0.0, Vector3(0.0, 0.0, 0.05))
		_smooth(parent, ModelKit.ellipsoid(0.036 * s, 0.009 * s, 0.016 * s, Vector3.ZERO, 4, 8), skin_dk, Vector3(0.0, 0.081 * s, -0.103 * s), 0.9, 0.0, Vector3(0.0, 0.0, 0.06))
		# 上排 4 颗（缺正门牙）：圆头小牙嵌在唇后，只露下半截
		var ut_x := [-0.0235, -0.0118, 0.0122, 0.0236]
		for ui in ut_x.size():
			var uw: float = (0.0062 if ui == 0 else 0.0056) * s
			var uh: float = (0.0090 if ui == 0 else 0.0080) * s
			_smooth(parent, ModelKit.ellipsoid(uw, uh, 0.0042 * s, Vector3.ZERO, 4, 8), tooth_y if ui < 3 else tooth_r, Vector3((ut_x[ui] + 0.0005) * s, (0.0655 + 0.0008 * (ui % 2)) * s, -0.116 * s), 0.78, 0.0, Vector3(0.0, 0.0, (0.07 if ui == 0 else -0.04)))
		# 耷拉的下颌骨（往下、略微歪斜）+ 下巴
		_smooth(parent, ModelKit.ellipsoid(0.048 * s, 0.026 * s, 0.044 * s, Vector3.ZERO, 5, 12), skin_dk, Vector3(0.005 * s, -0.012 * s, -0.050 * s), 0.9, 0.0, Vector3(0.14, 0.0, -0.10))
		_smooth(parent, ModelKit.ellipsoid(0.032 * s, 0.020 * s, 0.028 * s, Vector3(0.008 * s, -0.030 * s, -0.068 * s), 5, 10), skin_dk)
		# 下唇沿 + 下排 4 颗小牙（发黄歪斜，从下唇上沿探出，牙根压在下唇后面）
		_smooth(parent, ModelKit.ellipsoid(0.030 * s, 0.007 * s, 0.011 * s, Vector3.ZERO, 4, 8), skin_dk, Vector3(0.003 * s, 0.004 * s, -0.088 * s), 0.9, 0.0, Vector3(0.0, 0.0, -0.07))
		var lt_x := [-0.018, -0.006, 0.006, 0.018]
		for li in lt_x.size():
			_smooth(parent, ModelKit.ellipsoid(0.0054 * s, 0.0076 * s, 0.0038 * s, Vector3.ZERO, 4, 8), tooth_r if li == 1 else tooth_y, Vector3((lt_x[li] + 0.004) * s, (0.0110 + 0.0012 * (li % 2)) * s, -0.094 * s), 0.78, 0.0, Vector3(0.0, 0.0, (-0.10 if li < 2 else 0.06)))
	# 面颊凹陷（颧骨下方暗块）
	for sx in [-1.0, 1.0]:
		_smooth(parent, ModelKit.ellipsoid(0.022 * s, 0.036 * s, 0.032 * s, Vector3(sx * 0.068 * s, 0.094 * s, -0.056 * s), 4, 8), skin_dk)
	# 耳朵
	for sx in [-1.0, 1.0]:
		_smooth(parent, ModelKit.ellipsoid(0.012 * s, 0.032 * s, 0.022 * s, Vector3(sx * 0.100 * s, 0.130 * s, 0.008), 4, 8), skin_dk)
	# 稀疏乱发（v0.41）：沿颅骨轮廓的一层贴皮薄发壳 + 一绺绺细发丝
	# （原来 5 块彼此分离的黑椭球：正脸像黑瓦片、俯视像贝雷帽、背面像两块蘑菇饼）
	var hair_dk := hair.darkened(0.20)
	_smooth(parent, ModelKit.loft([
		Vector4(0.088 * s, 0.092 * s, 0.192 * s, 0.024),
		Vector4(0.096 * s, 0.103 * s, 0.212 * s, 0.022),
		Vector4(0.094 * s, 0.100 * s, 0.238 * s, 0.020),
		Vector4(0.070 * s, 0.078 * s, 0.256 * s, 0.022),
		Vector4(0.042 * s, 0.048 * s, 0.268 * s, 0.024),
		Vector4(0.0, 0.0, 0.277 * s, 0.024),
	], 14), hair, Vector3.ZERO, 0.96)
	var strands: Array = [] if brute else [
		# [根点, 方向, 长度, 根粗, 梢粗, 暗色?]：额前两缕垂发 + 发际线两撮斜出的碎发 + 后颈两缕垂发
		# （都做成贴着额头/鬓角曲面的短发丝，直锥形长发丝会像帽檐/黑叶子一样翘出去）
		[Vector3(0.020, 0.252, -0.074), Vector3(0.25, -0.60, -0.76), 0.045, 0.0115, 0.0032, 0],
		[Vector3(-0.036, 0.250, -0.070), Vector3(-0.22, -0.58, -0.78), 0.040, 0.0100, 0.0030, 0],
		[Vector3(0.040, 0.262, -0.050), Vector3(0.42, -0.52, -0.74), 0.040, 0.0095, 0.0028, 1],
		[Vector3(-0.046, 0.258, -0.044), Vector3(-0.44, -0.50, -0.74), 0.040, 0.0095, 0.0028, 0],
		[Vector3(0.030, 0.202, 0.110), Vector3(0.10, -0.96, 0.16), 0.052, 0.0105, 0.0030, 1],
		[Vector3(-0.034, 0.198, 0.108), Vector3(-0.12, -0.96, 0.14), 0.046, 0.0100, 0.0030, 1],
	]
	for st in strands:
		var sd: Vector3 = (st[1] as Vector3).normalized()
		var stn := _smooth(parent, ModelKit.bone(st[3] * s, st[4] * s, st[2] * s, 5, true, true), hair_dk if st[5] == 1 else hair, (st[0] as Vector3) * s, 0.96)
		stn.basis = Basis(Quaternion(Vector3(0, 1, 0), -sd))
	# 嘴角血渍（留在嘴边，不垂到脖子上；v0.41 贴合脸面）
	_smooth(parent, ModelKit.ellipsoid(0.013 * s, 0.008 * s, 0.008 * s, Vector3(0.030 * s, 0.046 * s, -0.094 * s), 4, 8), Color(0.18, 0.032, 0.028))
	_smooth(parent, ModelKit.ellipsoid(0.007 * s, 0.020 * s, 0.007 * s, Vector3(0.032 * s, 0.016 * s, -0.070 * s), 4, 8), Color(0.18, 0.032, 0.028))
	if not brute:
		# —— 走尸脸部追加：左脸颊撕开露牙的血口、下巴滴血、额角旧疤、右耳缺上半截 ——
		# v0.41：全部按脸面实际曲率重新贴合（原来好几片悬在脸前 2~4cm，像红辣椒/八字胡）
		_smooth(parent, ModelKit.ellipsoid(0.020 * s, 0.026 * s, 0.009 * s, Vector3.ZERO, 5, 10), Color(0.17, 0.040, 0.035), Vector3(-0.064 * s, 0.068 * s, -0.068 * s), 0.9, 0.0, Vector3(0.0, -0.22, 0.10))
		_smooth(parent, ModelKit.ellipsoid(0.0060 * s, 0.0075 * s, 0.0040 * s, Vector3(-0.064 * s, 0.062 * s, -0.072 * s), 4, 8), Color(0.46, 0.41, 0.29), Vector3.ZERO, 0.78)
		_smooth(parent, ModelKit.ellipsoid(0.0056 * s, 0.0070 * s, 0.0040 * s, Vector3(-0.066 * s, 0.047 * s, -0.070 * s), 4, 8), Color(0.34, 0.28, 0.19), Vector3.ZERO, 0.78)
		_smooth(parent, ModelKit.ellipsoid(0.012 * s, 0.024 * s, 0.009 * s, Vector3.ZERO, 4, 8), blood.darkened(0.25), Vector3(-0.050 * s, 0.040 * s, -0.066 * s), 0.86, 0.0, Vector3(0.0, 0.0, 0.10))
		_smooth(parent, ModelKit.ellipsoid(0.010 * s, 0.012 * s, 0.008 * s, Vector3(0.022 * s, -0.024 * s, -0.090 * s), 4, 8), blood.darkened(0.25), Vector3.ZERO, 0.86)
		_smooth(parent, ModelKit.ellipsoid(0.022 * s, 0.006 * s, 0.007 * s, Vector3.ZERO, 4, 8), Color(0.26, 0.22, 0.20), Vector3(-0.040 * s, 0.212 * s, -0.090 * s), 0.9, 0.0, Vector3(0.0, 0.0, 0.42))
		_smooth(parent, ModelKit.ellipsoid(0.012 * s, 0.010 * s, 0.016 * s, Vector3(0.100 * s, 0.152 * s, 0.010), 4, 8), Color(0.22, 0.08, 0.07))
		# 脸部尸斑/瘀青：右额、左颧、鼻梁侧几块暗紫绿斑（打破一整片均匀绿皮）
		_smooth(parent, ModelKit.ellipsoid(0.022 * s, 0.014 * s, 0.007 * s, Vector3.ZERO, 4, 8), Color(0.34, 0.36, 0.30), Vector3(0.046 * s, 0.212 * s, -0.086 * s), 0.95, 0.0, Vector3(0.0, 0.0, -0.25))
		_smooth(parent, ModelKit.ellipsoid(0.018 * s, 0.020 * s, 0.007 * s, Vector3.ZERO, 4, 8), Color(0.33, 0.35, 0.29), Vector3(0.062 * s, 0.088 * s, -0.084 * s), 0.95, 0.0, Vector3(0.0, 0.0, 0.20))
		_smooth(parent, ModelKit.ellipsoid(0.012 * s, 0.026 * s, 0.007 * s, Vector3.ZERO, 4, 8), Color(0.26, 0.30, 0.24), Vector3(-0.030 * s, 0.176 * s, -0.104 * s), 0.95, 0.0, Vector3(0.0, 0.0, 0.30))
	if brute:
		# 冲撞者：眉骨更厚、下颌更宽突
		_smooth(parent, ModelKit.ellipsoid(0.098 * s, 0.028 * s, 0.044 * s, Vector3(0.0, 0.176 * s, -0.090 * s), 5, 12), skin_dk)
		_smooth(parent, ModelKit.ellipsoid(0.070 * s, 0.034 * s, 0.056 * s, Vector3(0.0, 0.022 * s, -0.070 * s), 5, 10), skin_dk)
	_fine_mottle = false


func _build_player(p: Dictionary) -> void:
	# ———————— v0.72 素体（纯肉色 + 一条白短裤，方便后续叠穿装备）————————
	# 骨盆 = 白短裤裤身（胯部平滑放样）+ 顶部松紧腰头
	_base_shorts_mis.clear()
	pelvis = _node(root_visual, Vector3(0.0, 0.90, 0.0))
	_base_shorts_mis.append(_smooth(pelvis, ModelKit.loft([
		Vector4(0.0, 0.0, -0.175, 0.0),
		Vector4(0.156, 0.120, -0.145, 0.0),
		Vector4(0.206, 0.142, -0.060, 0.0),
		Vector4(0.230, 0.148, -0.015, 0.0),
		Vector4(0.226, 0.146, 0.030, 0.0),
		Vector4(0.202, 0.134, 0.085, 0.0),
		Vector4(0.0, 0.0, 0.105, 0.0),
	], 16), p["shorts"]))
	# 松紧腰头（一圈略鼓的白色腰边）
	_base_shorts_mis.append(_smooth(pelvis, ModelKit.loft([
		Vector4(0.0, 0.0, 0.052, 0.0),
		Vector4(0.224, 0.144, 0.062, 0.0),
		Vector4(0.222, 0.143, 0.086, 0.0),
		Vector4(0.210, 0.138, 0.104, 0.0),
		Vector4(0.0, 0.0, 0.114, 0.0),
	], 16), p["shorts_band"], Vector3.ZERO, 0.85))

	# ———————— 躯干（v0.72 裸上身素体：腰→胸→肩→颈 一整块平滑放样，纯肤色，胸宽腰窄倒三角）————————
	torso = _node(root_visual, Vector3(0.0, 1.00, 0.0))
	_smooth(torso, ModelKit.loft([
		Vector4(0.0, 0.0, -0.062, 0.0),
		Vector4(0.176, 0.146, -0.050, 0.0),
		Vector4(0.190, 0.158, -0.012, 0.0),
		Vector4(0.184, 0.152, 0.028, 0.0),
		Vector4(0.204, 0.166, 0.095, 0.0),
		Vector4(0.230, 0.180, 0.190, 0.0),
		Vector4(0.250, 0.190, 0.300, 0.0),
		Vector4(0.258, 0.192, 0.400, 0.0),
		Vector4(0.254, 0.184, 0.455, 0.0),
		Vector4(0.198, 0.142, 0.505, 0.0),
		Vector4(0.108, 0.098, 0.548, 0.0),
		Vector4(0.076, 0.074, 0.578, 0.0),
		Vector4(0.066, 0.066, 0.610, 0.0),
		Vector4(0.0, 0.0, 0.625, 0.0),
	], 18), p["skin"], Vector3.ZERO, 0.85)

	# ———————— 脖子（平滑放样）————————
	_smooth(torso, ModelKit.loft([
		Vector4(0.0, 0.0, 0.560, 0.0),
		Vector4(0.056, 0.056, 0.580, 0.0),
		Vector4(0.057, 0.057, 0.625, 0.0),
		Vector4(0.060, 0.060, 0.660, 0.0),
		Vector4(0.0, 0.0, 0.678, 0.0),
	], 14), p["skin"], Vector3.ZERO, 0.85)

	# ———————— 头（v0.16 重做：FaceMesh 四边面网格 —— 先颅骨块面，再眼眶 3 圈 / 嘴 4 圈环线，一级 CC 细分）————————
	head = _node(torso, Vector3(0.0, 0.605, 0.0))
	var fh: Dictionary = FaceMesh.build_head()
	# v0.42 头骨皮肤：改用带「肤色分层」的空间着色器（眼窝压暗 / 脸颊血色 / 唇红 / 胡茬青灰 / 肤色噪声）
	# 只在玩家（主角）上用；丧尸仍有自己的腐烂斑驳着色器路径。
	if kind == "player":
		_face_skin_shader = _face_skin_shader if _face_skin_shader != null else load(FACE_SKIN_SHADER_PATH)
		var head_mi := MeshInstance3D.new()
		head_mi.mesh = fh["skin"]
		var hsm := ShaderMaterial.new()
		hsm.shader = _face_skin_shader
		hsm.set_shader_parameter("base_color", p["skin"])
		hsm.set_shader_parameter("roughness_v", 0.84)
		hsm.set_shader_parameter("mottle", 1.0)
		head_mi.material_override = hsm
		head.add_child(head_mi)
	else:
		_smooth(head, fh["skin"], p["skin"], Vector3.ZERO, 0.85)
	_smooth(head, fh["mouth"], p["mouth"], Vector3.ZERO, 0.9)
	if not OS.get_cmdline_user_args().has("--bald"):
		_build_hair(head, p)
	# 耳朵（对齐眉毛—鼻底：y 0.184、高 0.084，贴在头两侧）
	_smooth(head, ModelKit.ellipsoid(0.017, 0.042, 0.026, Vector3.ZERO, 6, 12), p["skin"], Vector3(-0.122, 0.184, 0.006))
	_smooth(head, ModelKit.ellipsoid(0.017, 0.042, 0.026, Vector3.ZERO, 6, 12), p["skin"], Vector3(0.122, 0.184, 0.006))
	_smooth(head, ModelKit.ellipsoid(0.008, 0.024, 0.013, Vector3.ZERO, 4, 8), p["skin_shade"], Vector3(-0.133, 0.184, 0.002))
	_smooth(head, ModelKit.ellipsoid(0.008, 0.024, 0.013, Vector3.ZERO, 4, 8), p["skin_shade"], Vector3(0.133, 0.184, 0.002))
	# 眉毛（v0.42 重做：沿眉弓的弧形渐细眉，不再是两块斜方盒）+ 上眼睑睫毛线
	_build_brows(head, p)
	if kind == "player":
		_build_lash_lines(head, p)
	# 眼球坐在眼窝里（眼睑环线盖住眼圈）：哑光眼白 + 大棕虹膜 + 瞳孔 + 一点高光
	for sx in [-1.0, 1.0]:
		_smooth(head, ModelKit.ellipsoid(0.0160, 0.0115, 0.0110, Vector3.ZERO, 8, 14), p["eye_white"], Vector3(0.0512 * sx, 0.1935, -0.0875), 0.95)
		# v0.45 虹膜：改走 eye_iris 着色器（放射纤维 / 内亮环 / 角膜缘暗环 / 瞳孔 / 高光点），不再是纯色椭球
		if _iris_shader == null:
			_iris_shader = load(EYE_IRIS_SHADER_PATH)
		var iris_mi := MeshInstance3D.new()
		iris_mi.mesh = ModelKit.ellipsoid(0.0128, 0.0128, 0.0084, Vector3.ZERO, 8, 16)
		var ism := ShaderMaterial.new()
		ism.shader = _iris_shader
		ism.set_shader_parameter("iris_color", p["iris"] * 1.22)
		ism.set_shader_parameter("iris_dark", p["iris"] * 0.62)
		ism.set_shader_parameter("radius", 0.0128)
		iris_mi.material_override = ism
		iris_mi.position = Vector3(0.0508 * sx, 0.1935, -0.0918)
		head.add_child(iris_mi)
		_smooth(head, ModelKit.ellipsoid(0.0020, 0.0020, 0.0020, Vector3.ZERO, 4, 8), p["eye_white"], Vector3(0.0508 * sx - 0.0038, 0.1972, -0.0985), 0.92)
	# ———————— 左臂（v0.72 裸臂素体：肩球 + 上臂 + 肘球 + 前臂肌腹 + 腕 + 手 + 拇指，全肤色）————————
	arm_l = _node(torso, Vector3(-0.254, 0.446, 0.0))
	_smooth(arm_l, ModelKit.ellipsoid(0.064, 0.060, 0.070, Vector3(-0.002, -0.010, 0.0)), p["skin"], Vector3.ZERO, 0.88)
	_smooth(arm_l, ModelKit.bone(0.078, 0.064, 0.27, 12), p["skin"])
	fore_l = _node(arm_l, Vector3(0.0, -0.27, 0.0))
	_smooth(fore_l, ModelKit.ellipsoid(0.064, 0.062, 0.068, Vector3.ZERO), p["skin"])
	_smooth(fore_l, ModelKit.loft([
		Vector4(0.0, 0.0, 0.060, 0.0),
		Vector4(0.058, 0.058, 0.046, 0.0),
		Vector4(0.068, 0.068, 0.010, 0.0),
		Vector4(0.064, 0.064, -0.030, 0.0),
		Vector4(0.050, 0.050, -0.066, 0.0),
		Vector4(0.0, 0.0, -0.078, 0.0),
	], 12), p["skin"])
	_smooth(fore_l, ModelKit.bone(0.050, 0.040, 0.22, 12), p["skin"])
	_skin_col = p["skin"]
	_left_palm_meshes.append(_smooth(fore_l, ModelKit.ellipsoid(0.042, 0.055, 0.050, Vector3(0.0, -0.262, -0.008), 6, 12), p["skin"]))
	_left_palm_meshes.append(_smooth(fore_l, ModelKit.ellipsoid(0.020, 0.032, 0.024, Vector3(0.042, -0.245, -0.030), 5, 8), p["skin"]))

	# ———————— 右臂 + 手 + 柴刀 ————————
	arm_r = _node(torso, Vector3(0.254, 0.446, 0.0))
	_smooth(arm_r, ModelKit.ellipsoid(0.064, 0.060, 0.070, Vector3(0.002, -0.010, 0.0)), p["skin"], Vector3.ZERO, 0.88)
	_smooth(arm_r, ModelKit.bone(0.078, 0.064, 0.27, 12), p["skin"])
	fore_r = _node(arm_r, Vector3(0.0, -0.27, 0.0))
	_smooth(fore_r, ModelKit.ellipsoid(0.064, 0.062, 0.068, Vector3.ZERO), p["skin"])
	_smooth(fore_r, ModelKit.loft([
		Vector4(0.0, 0.0, 0.060, 0.0),
		Vector4(0.058, 0.058, 0.046, 0.0),
		Vector4(0.068, 0.068, 0.010, 0.0),
		Vector4(0.064, 0.064, -0.030, 0.0),
		Vector4(0.050, 0.050, -0.066, 0.0),
		Vector4(0.0, 0.0, -0.078, 0.0),
	], 12), p["skin"])
	_smooth(fore_r, ModelKit.bone(0.050, 0.040, 0.22, 12), p["skin"])
	var hand_r := _node(fore_r, Vector3(0.0, -0.262, 0.0))
	# v0.17 拿刀修正：刀柄原点就在拳头正中（原来在拳下 5cm，拳头握在柄中段、刀刃前还露一截光柄，像刀插在棍子上）；
	# 刀身和手/前臂平行（GRIP_HOLD = 零旋转）：拳头握在护手/柄根处，刀身顺着前臂往下垂，随手臂抬起/摆动
	weapon = _node(hand_r, Vector3.ZERO)
	# ZYX：先绕刀身长轴(pitch/y)把刀面转平，再在水平面内偏转刀尖(z)——横砍时刀身能斜着切进树干
	weapon.rotation_order = EULER_ORDER_ZYX
	# v0.17 握拳重做：手不再是一个贴在腕上的椭球，而是「手背在 +X 外侧、四指从外侧绕到 -Z 前方再扣到掌心 -X 侧、拇指从 +Z 后侧反扣」的握拳，
	# 挂在 weapon 上随刀一起转——刀柄始终被四指+拇指环握住，怎么摆腕都是「握着刀」而不是「刀贴在手上」。
	_smooth(weapon, ModelKit.ellipsoid(0.030, 0.048, 0.040, Vector3(0.050, 0.004, 0.0), 6, 12), p["skin"])    # 手背/掌块
	_smooth(weapon, ModelKit.ellipsoid(0.030, 0.038, 0.036, Vector3(0.018, 0.004, 0.0), 6, 12), p["skin"])    # 腕
	var f_ys := [0.050, 0.020, -0.010, -0.040]
	var f_rs := [0.0105, 0.0118, 0.0122, 0.0115]
	for fi in 4:
		var fy: float = f_ys[fi]
		var frad: float = f_rs[fi]
		var fk := Vector3(0.058, fy, -0.014)
		var fm := Vector3(0.030, fy, -0.046)
		var ft := Vector3(-0.026, fy, -0.040)
		_fseg(weapon, fk, fm, frad, frad * 0.95, p["skin"])
		_fseg(weapon, fm, ft, frad * 0.95, frad * 0.82, p["skin"])
	_fseg(weapon, Vector3(0.052, -0.036, 0.022), Vector3(0.032, -0.050, 0.046), 0.0125, 0.0118, p["skin"])
	_fseg(weapon, Vector3(0.032, -0.050, 0.046), Vector3(0.002, -0.048, 0.052), 0.0115, 0.010, p["skin"])
	machete_node = _node(weapon, Vector3.ZERO)
	# v0.70 柴刀重做（用户：拿刀不像握着刀——旧模型 15.6cm 宽的护手块跟刀身一样宽、柄几乎全被拳头包住，
	# 俯视角下只剩「拳头下面直接一片宽钢板」，像抓着刀身/木板）。改成正常柴刀比例：
	#   木柄加长（拳下露出约 6cm 缠布柄，能看清手握在柄上）→ 小护手（只比柄略宽）→ 收窄收短的钢刀身（宽 10cm/长 47cm，钢灰不惨白）+ 刀背血槽
	_cbox(machete_node, Vector3(0.046, 0.044, 0.060), Vector3(0.0, 0.132, 0.0), p["grip"], 0.012)             # 柄尾块
	_cbox(machete_node, Vector3(0.044, 0.245, 0.050), Vector3(0.0, 0.022, 0.0), p["grip"], 0.014)            # 木柄（y −0.100 … +0.145）
	for gy in [-0.066, -0.036, 0.0, 0.036, 0.072]:
		_cbox(machete_node, Vector3(0.049, 0.017, 0.055), Vector3(0.0, gy, 0.0), p["wrap"], 0.006)           # 缠布防滑纹（拳下 −0.066 一圈露在外面）
	_cbox(machete_node, Vector3(0.034, 0.018, 0.098), Vector3(0.0, -0.094, 0.0), Color(0.30, 0.30, 0.33), 0.006, 0.55, 0.45)  # 小护手（铁）
	_cbox(machete_node, Vector3(0.048, 0.014, 0.056), Vector3(0.0, -0.079, 0.0), Color(0.46, 0.47, 0.50), 0.004, 0.6, 0.4)   # 柄口铁箍
	var blade := MeshInstance3D.new()
	blade.mesh = ModelKit.extrude_polygon(PackedVector2Array([
		Vector2(0.034, 0.0), Vector2(0.040, -0.10), Vector2(0.040, -0.27), Vector2(0.028, -0.385),
		Vector2(-0.004, -0.465), Vector2(-0.036, -0.445), Vector2(-0.054, -0.375), Vector2(-0.062, -0.29),
		Vector2(-0.050, -0.15), Vector2(-0.038, -0.03), Vector2(-0.032, 0.0),
	]), 0.022)
	blade.material_override = _mat(p["blade"], 0.32, 0.62)
	blade.rotation.y = PI * 0.5
	blade.position = Vector3(0.0, -0.103, 0.0)
	machete_node.add_child(blade)
	# 刀背血槽（细长深钢条，略高出刀面 1–2mm，让刀身有钢件层次不糊成一片）
	_cbox(machete_node, Vector3(0.0252, 0.31, 0.011), Vector3(0.0, -0.265, 0.006), Color(0.33, 0.36, 0.42), 0.003, 0.6, 0.42)

	# 枪械模型（同样挂在 weapon 下，随右手移动；坐标口径：-Z = 枪口方向，+Y = 枪身上方/瞄具方向，握把沿 Y 穿过拳心）
	rifle_node = _node(weapon, Vector3.ZERO)
	pistol_node = _node(weapon, Vector3.ZERO)
	_build_rifle(rifle_node)
	_build_pistol(pistol_node)
	_build_sup_hand_rifle(rifle_node)
	_build_sup_hand_pistol(pistol_node)
	shotgun_node = _node(weapon, Vector3.ZERO)
	_build_shotgun(shotgun_node)
	_sg_sup_hand = _build_sup_hand_shotgun(shotgun_node)
	_build_b_melee_and_uzi()
	# 换弹时左手拿着的独立弹匣道具（放在角色模型空间，跟随左腕坐标，交接零跳变）
	_held_rifle_mag = _node(self, Vector3.ZERO)
	_cbox(_held_rifle_mag, Vector3(0.034, 0.155, 0.066), Vector3.ZERO, Color(0.22, 0.23, 0.16), 0.010, 0.2, 0.65, Vector3(-0.28, 0.0, 0.0))
	_cbox(_held_rifle_mag, Vector3(0.036, 0.016, 0.068), Vector3(0.0, -0.074, -0.022), Color(0.11, 0.11, 0.12), 0.004)
	_held_rifle_mag.visible = false
	_held_pistol_mag = _node(self, Vector3.ZERO)
	_cbox(_held_pistol_mag, Vector3(0.032, 0.115, 0.044), Vector3.ZERO, Color(0.12, 0.12, 0.13), 0.005)
	_cbox(_held_pistol_mag, Vector3(0.046, 0.016, 0.062), Vector3(0.0, -0.069, 0.007), Color(0.10, 0.10, 0.11), 0.004)
	_held_pistol_mag.visible = false
	_update_weapon_vis()

	# ———————— 腿（v0.72 裸腿素体：肤色大腿 + 膝球 + 白短裤裤腿 + 光小腿 + 赤脚）————————
	for side in [-1, 1]:
		var leg := _node(root_visual, Vector3(0.113 * side, 0.90, 0.0))
		leg.rotation.y = -0.10 * side  # 玩家脚尖微微外八（左腿 side=-1 → +0.10）
		# 大腿（肤色，略收细，给后续裤装/护腿留余量）
		_smooth(leg, ModelKit.bone(0.118, 0.100, 0.40, 14), p["skin"])
		_smooth(leg, ModelKit.ellipsoid(0.090, 0.092, 0.094, Vector3(0.0, -0.40, 0.0), 6, 12), p["skin"])
		# 白短裤裤腿（包住大腿上段约 18cm，裤脚外翻一圈）
		_base_shorts_mis.append(_smooth(leg, ModelKit.loft([
			Vector4(0.0, 0.0, 0.050, 0.0),
			Vector4(0.126, 0.128, 0.020, 0.0),
			Vector4(0.132, 0.132, -0.060, 0.0),
			Vector4(0.130, 0.130, -0.140, 0.0),
			Vector4(0.136, 0.136, -0.166, 0.0),
			Vector4(0.132, 0.132, -0.176, 0.0),
			Vector4(0.0, 0.0, -0.182, 0.0),
		], 16), p["shorts"]))
		var shin := _node(leg, Vector3(0.0, -0.40, 0.0))
		# 光小腿（膝下 → 小腿肚后凸 → 脚踝收细）
		_smooth(shin, ModelKit.loft([
			Vector4(0.0, 0.0, 0.020, 0.0),
			Vector4(0.086, 0.090, 0.000, 0.0),
			Vector4(0.094, 0.098, -0.050, 0.004),
			Vector4(0.092, 0.100, -0.100, 0.010),
			Vector4(0.084, 0.092, -0.170, 0.006),
			Vector4(0.070, 0.076, -0.260, 0.0),
			Vector4(0.056, 0.060, -0.350, -0.006),
			Vector4(0.050, 0.054, -0.404, -0.012),
			Vector4(0.0, 0.0, -0.424, -0.014),
		], 14), p["skin"])
		# 踝关节球（脚掌转动时补缝）
		_smooth(shin, ModelKit.ellipsoid(0.060, 0.064, 0.082, Vector3(0.0, -0.402, -0.020), 6, 12), p["skin"])
		var foot := _node(shin, Vector3(0.0, -0.405, 0.0))
		# 赤脚（脚背 → 脚趾列；底面 ≈ -0.102 与旧靴底齐平，落地高度不变）
		_smooth(foot, ModelKit.loft([
			Vector4(0.0, 0.0, 0.050, -0.018),
			Vector4(0.062, 0.088, 0.040, -0.020),
			Vector4(0.072, 0.116, 0.008, -0.028),
			Vector4(0.078, 0.140, -0.030, -0.048),
			Vector4(0.082, 0.150, -0.060, -0.056),
			Vector4(0.083, 0.150, -0.084, -0.055),
			Vector4(0.074, 0.134, -0.096, -0.053),
			Vector4(0.0, 0.0, -0.102, -0.052),
		], 16), p["skin"])
		if side < 0:
			leg_l = leg
			shin_l = shin
			foot_l = foot
		else:
			leg_r = leg
			shin_r = shin
			foot_r = foot

	if not hide_backpack:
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
		_cbox(torso, Vector3(0.055, 0.045, 0.30), Vector3(-0.118, 0.542, 0.02), p["pack_dark"], 0.018)
		_cbox(torso, Vector3(0.055, 0.045, 0.30), Vector3(0.118, 0.542, 0.02), p["pack_dark"], 0.018)
		_cbox(torso, Vector3(0.048, 0.30, 0.024), Vector3(-0.114, 0.385, -0.172), p["pack_dark"], 0.01)
		_cbox(torso, Vector3(0.048, 0.30, 0.024), Vector3(0.114, 0.385, -0.172), p["pack_dark"], 0.01)
		_cbox(torso, Vector3(0.056, 0.036, 0.03), Vector3(-0.114, 0.31, -0.180), p["metal"], 0.01, 0.5, 0.5)
		_cbox(torso, Vector3(0.056, 0.036, 0.03), Vector3(0.114, 0.31, -0.180), p["metal"], 0.01, 0.5, 0.5)
		var can_mesh := CylinderMesh.new()
		can_mesh.top_radius = 0.046
		can_mesh.bottom_radius = 0.046
		can_mesh.height = 0.14
		can_mesh.radial_segments = 12
		can_mesh.rings = 1
		var canteen := MeshInstance3D.new()
		canteen.mesh = can_mesh
		canteen.material_override = _mat(p["metal"], 0.45, 0.55)
		canteen.position = Vector3(0.240, 0.12, 0.205)
		torso.add_child(canteen)
		_cbox(torso, Vector3(0.04, 0.035, 0.04), Vector3(0.240, 0.205, 0.205), p["pack_dark"], 0.012)

	# ———————— v0.39 蒙皮骨架层：把刚体关节镜像成骨骼（不改现有动作），蒙皮服装用 skin_rig.attach_garment() 挂接 ————————
	skin_rig = SkinRig.new()
	skin_rig.name = "SkinRig"
	add_child(skin_rig)
	skin_rig.bind_humanoid(self)
	# v0.72 素体默认不穿蒙皮装备（裸上身 + 白短裤），蒙皮装备接口保留：后续装备系统直接
	# skin_rig.attach_garment("res://...glb") 挂上来即可（调试时可用 --vest 临时穿回工装背心）。
	if "--vest" in OS.get_cmdline_user_args():
		var vest_inst := skin_rig.attach_garment("res://assets/models/utility_vest_v035.glb")
		# v0.45 收肩：把内衬短袖肩部两个"泡泡球"压扁收窄（只改静止顶点位置，蒙皮权重不动）
		_slim_garment_sleeves(vest_inst)
		# v0.43 背心 + 内衬短袖也套上材质分层（布料/皮革/金属各自的程序化纹理）
		_apply_wear_to_garment(vest_inst)
	# v0.42 主角精细化细节件（左手四指 / 锁骨 / 胸腹肌理）
	_build_player_details(p)


## v0.42 主角细节件：只加不改——不动任何关节节点、不碰动作系统，全部是挂在既有节点下的静态装饰网格。
func _build_player_details(p: Dictionary) -> void:
	# ① 左手四指（原来只有手掌 + 拇指两个椭球）：自然微屈，指尖略向掌心侧（+X）收拢
	var fz := [-0.040, -0.016, 0.008, 0.030]
	var fr := [0.0104, 0.0112, 0.0106, 0.0094]
	for fi in 4:
		var bz: float = fz[fi]
		var rad: float = fr[fi]
		var ln_k: float = 1.0 - 0.10 * absf(float(fi) - 1.4)   # 中指最长、小指最短
		var p0 := Vector3(0.002, -0.306, bz)
		var p1 := Vector3(0.012, -0.306 - 0.042 * ln_k, bz - 0.004)
		var p2 := Vector3(0.026, -0.306 - 0.070 * ln_k, bz - 0.002)
		_lp_finger(p0, p1, rad, rad * 0.93, p["skin"])
		_lp_finger(p1, p2, rad * 0.93, rad * 0.80, p["skin"])
	# ② v0.72 素体解剖提示（无衣无靴）：肚脐小凹点 + 锁骨两条（胸廓起伏靠躯干放样，不贴鼓包）
	_smooth(torso, ModelKit.ellipsoid(0.0075, 0.0095, 0.006, Vector3.ZERO, 4, 8), p["skin_dark"], Vector3(0.0, 0.138, -0.162))
	# ③ 锁骨两条（胸锁乳突肌筋线）
	for side in [-1, 1]:
		_smooth(torso, ModelKit.bone(0.012, 0.009, 0.105, 8), p["skin_shade"], Vector3(0.052 * side, 0.582, -0.030), 0.86, 0.0, Vector3(0.42, 0.0, 0.30 * side))
	if not hide_backpack:
		# ④ 背包：侧面袋盖、后背横向皮带 + 金属扣、顶盖扣带、水壶盖环（素体默认不背，留着给后续装备/背包系统）
		for side in [-1, 1]:
			_cbox(torso, Vector3(0.060, 0.034, 0.128), Vector3(0.186 * side, 0.292, 0.19), p["pack"], 0.014)
			_cbox(torso, Vector3(0.030, 0.030, 0.040), Vector3(0.186 * side, 0.262, 0.112), p["metal"], 0.006, 0.5, 0.5)
		_cbox(torso, Vector3(0.300, 0.038, 0.012), Vector3(0.0, 0.332, 0.284), p["pack_dark"], 0.004)
		_cbox(torso, Vector3(0.044, 0.050, 0.016), Vector3(0.0, 0.332, 0.290), p["metal"], 0.006, 0.5, 0.45)
		_cbox(torso, Vector3(0.030, 0.070, 0.016), Vector3(-0.090, 0.512, 0.290), p["pack_dark"], 0.006)
		_cbox(torso, Vector3(0.030, 0.070, 0.016), Vector3(0.090, 0.512, 0.290), p["pack_dark"], 0.006)
		_cbox(torso, Vector3(0.046, 0.022, 0.020), Vector3(-0.090, 0.482, 0.296), p["metal"], 0.005, 0.5, 0.45)
		_cbox(torso, Vector3(0.046, 0.022, 0.020), Vector3(0.090, 0.482, 0.296), p["metal"], 0.005, 0.5, 0.45)
		# 水壶盖 + 绑扎带
		_cbox(torso, Vector3(0.040, 0.086, 0.040), Vector3(0.240, 0.130, 0.205), p["pack_dark"], 0.012)
		_cbox(torso, Vector3(0.050, 0.014, 0.050), Vector3(0.240, 0.210, 0.205), p["wrap"], 0.005)


# ———————————————— v0.73 穿戴装备：粗麻背心 / 粗麻短裤（程序化缝制，脱穿即时切换） ————————————————
## 穿/脱一件装备：slot = "vest" / "shorts"；id = ""（脱掉）或 "hemp_vest" / "hemp_shorts"
func set_gear(slot: String, id: String) -> void:
	if not gear_worn.has(slot):
		return
	if String(gear_worn[slot]) == id:
		return
	_clear_gear(slot)
	gear_worn[slot] = id
	if id == "hemp_vest":
		_build_hemp_vest(slot)
	elif id == "hemp_shorts":
		_build_hemp_shorts(slot)
	if slot == "shorts":
		# 穿上短裤：藏掉素体白短裤；脱下恢复
		var covered := id != ""
		for mi in _base_shorts_mis:
			if is_instance_valid(mi):
				(mi as MeshInstance3D).visible = not covered


func is_gear_on(slot: String) -> bool:
	return String(gear_worn.get(slot, "")) != ""


func _clear_gear(slot: String) -> void:
	if _gear_nodes.has(slot):
		for n in _gear_nodes[slot]:
			if is_instance_valid(n):
				if n.get_parent() != null:
					n.get_parent().remove_child(n)
				n.queue_free()
		_gear_nodes[slot] = []
	if _gear_mats.has(slot):
		_gear_mats[slot] = []


func _gear_track(slot: String, n: Node3D) -> void:
	if not _gear_nodes.has(slot):
		_gear_nodes[slot] = []
	(_gear_nodes[slot] as Array).append(n)


func _hemp_mat(slot: String, base: Color, dark: Color, light: Color, scale_v: float = 720.0, dirt: float = 1.0) -> ShaderMaterial:
	if _hemp_shader == null:
		_hemp_shader = load(HEMP_SHADER_PATH)
	var sm := ShaderMaterial.new()
	sm.shader = _hemp_shader
	sm.set_shader_parameter("base_color", base)
	sm.set_shader_parameter("dark_color", dark)
	sm.set_shader_parameter("light_color", light)
	sm.set_shader_parameter("weave_scale", scale_v)
	sm.set_shader_parameter("dirt", dirt)
	if not _gear_mats.has(slot):
		_gear_mats[slot] = []
	(_gear_mats[slot] as Array).append(sm)
	return sm


## 装备网格件（用粗麻材质，挂到指定关节节点下并登记以便脱下时释放）
func _gm(slot: String, parent: Node3D, mesh: ArrayMesh, mat: Material, pos: Vector3 = Vector3.ZERO, rot: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.position = pos
	mi.rotation = rot
	parent.add_child(mi)
	_gear_track(slot, mi)
	return mi


## 扁带状布条/麻绳：从 p0 到 p1 的倒角薄盒，ref 是朝外（布面法线）参考方向
func _gseg(slot: String, parent: Node3D, p0: Vector3, p1: Vector3, w: float, th: float, mat: Material, ref: Vector3, bevel: float = 0.006) -> MeshInstance3D:
	var d := p1 - p0
	var ln := d.length()
	if ln < 0.0005:
		return null
	var yv := d / ln
	var zv := ref - yv * ref.dot(yv)
	if zv.length() < 0.001:
		zv = Vector3(0.0, 0.0, -1.0) - yv * (-yv.z)
	zv = zv.normalized()
	var xv := yv.cross(zv).normalized()
	zv = xv.cross(yv).normalized()
	var mi := MeshInstance3D.new()
	mi.mesh = ModelKit.chamfer_box(Vector3(w, ln + 0.012, th), bevel)
	mi.material_override = mat
	mi.transform = Transform3D(Basis(xv, yv, zv), (p0 + p1) * 0.5)
	parent.add_child(mi)
	_gear_track(slot, mi)
	return mi


## 麻绳段（圆截面骨段）
func _grope(slot: String, parent: Node3D, p0: Vector3, p1: Vector3, r0: float, r1: float, mat: Material) -> MeshInstance3D:
	var d := p1 - p0
	var ln := d.length()
	if ln < 0.0005:
		return null
	var mi := _gm(slot, parent, ModelKit.bone(r0, r1, ln, 8), mat, (p0 + p1) * 0.5)
	mi.basis = Basis(Quaternion(Vector3(0, 1, 0), d / ln))
	return mi


## 粗麻背心：无袖麻袋布汗衫（下摆垂在白短裤外）+ 粗麻肩带 + 麻绳腰带（打结垂两条绳头）+ 侧缝绑绳 + 补丁 + 毛边
func _build_hemp_vest(slot: String) -> void:
	if torso == null:
		return
	var m_main := _hemp_mat(slot, Color(0.72, 0.58, 0.36), Color(0.50, 0.39, 0.22), Color(0.88, 0.76, 0.50), 430.0, 1.0)
	var m_patch := _hemp_mat(slot, Color(0.88, 0.76, 0.52), Color(0.60, 0.47, 0.27), Color(0.97, 0.88, 0.64), 400.0, 0.8)
	var m_fray := _hemp_mat(slot, Color(0.84, 0.71, 0.48), Color(0.56, 0.44, 0.26), Color(0.95, 0.85, 0.62), 470.0, 0.7)
	var m_rope := _hemp_mat(slot, Color(0.58, 0.45, 0.25), Color(0.32, 0.24, 0.12), Color(0.74, 0.60, 0.36), 520.0, 0.6)
	# ① 背心主体（loft 筒：下摆外翻卷边 → 松垮到腋下 → 上沿卷进躯干内侧）
	_gm(slot, torso, ModelKit.loft([
		Vector4(0.0, 0.0, -0.042, 0.004),
		Vector4(0.222, 0.186, -0.038, 0.004),
		Vector4(0.238, 0.198, -0.030, 0.004),
		Vector4(0.240, 0.198, 0.030, 0.003),
		Vector4(0.236, 0.194, 0.105, 0.0),
		Vector4(0.248, 0.198, 0.200, 0.0),
		Vector4(0.266, 0.205, 0.300, 0.0),
		Vector4(0.276, 0.209, 0.400, 0.0),
		Vector4(0.270, 0.202, 0.438, 0.0),
		Vector4(0.258, 0.192, 0.452, 0.0),
		Vector4(0.232, 0.165, 0.456, 0.0),
	], 20), m_main)
	# ② 肩带（左右各一条，从胸前上沿翻过肩头到后背）
	for sd in [-1.0, 1.0]:
		# 贴着胸→肩斜面的无袖肩片（沿躯干曲面：胸前 y0.40 → 肩坡 → 肩顶 y0.549 → 后背）
		var sp: Array = [
			Vector3(0.106 * sd, 0.398, -0.190),
			Vector3(0.110 * sd, 0.462, -0.176),
			Vector3(0.112 * sd, 0.505, -0.134),
			Vector3(0.112 * sd, 0.528, -0.088),
			Vector3(0.110 * sd, 0.546, -0.030),
			Vector3(0.108 * sd, 0.550, 0.000),
			Vector3(0.110 * sd, 0.546, 0.030),
			Vector3(0.112 * sd, 0.528, 0.086),
			Vector3(0.112 * sd, 0.505, 0.130),
			Vector3(0.110 * sd, 0.462, 0.174),
			Vector3(0.106 * sd, 0.398, 0.186),
		]
		var refs: Array = [
			Vector3(0.2 * sd, 0.05, -1.0), Vector3(0.2 * sd, 0.25, -1.0), Vector3(0.2 * sd, 0.55, -0.8),
			Vector3(0.15 * sd, 0.9, -0.45), Vector3(0.1 * sd, 1.0, -0.2), Vector3(0.1 * sd, 1.0, 0.0),
			Vector3(0.1 * sd, 1.0, 0.2), Vector3(0.15 * sd, 0.9, 0.45), Vector3(0.2 * sd, 0.55, 0.8),
			Vector3(0.2 * sd, 0.25, 1.0),
		]
		for i in sp.size() - 1:
			_gseg(slot, torso, sp[i], sp[i + 1], 0.086, 0.018, m_main, refs[i], 0.008)
	# ③ 麻绳腰带（绕腰一圈的粗绳，正前偏左打结 + 两条垂下的绳头）
	_gm(slot, torso, ModelKit.loft([
		Vector4(0.0, 0.0, 0.050, 0.002),
		Vector4(0.244, 0.202, 0.054, 0.002),
		Vector4(0.252, 0.208, 0.070, 0.002),
		Vector4(0.252, 0.208, 0.090, 0.002),
		Vector4(0.244, 0.202, 0.104, 0.002),
		Vector4(0.0, 0.0, 0.108, 0.002),
	], 20), m_rope)
	_gm(slot, torso, ModelKit.ellipsoid(0.030, 0.026, 0.020, Vector3.ZERO, 6, 10), m_rope, Vector3(0.066, 0.078, -0.212))
	_grope(slot, torso, Vector3(0.070, 0.062, -0.214), Vector3(0.086, -0.012, -0.222), 0.011, 0.009, m_rope)
	_grope(slot, torso, Vector3(0.086, -0.012, -0.222), Vector3(0.082, -0.070, -0.214), 0.009, 0.007, m_rope)
	_grope(slot, torso, Vector3(0.056, 0.060, -0.214), Vector3(0.044, -0.004, -0.220), 0.011, 0.009, m_rope)
	_grope(slot, torso, Vector3(0.044, -0.004, -0.220), Vector3(0.050, -0.052, -0.212), 0.009, 0.007, m_rope)
	# ④ 左肋侧缝：竖绳 + 3 道交叉绑绳（手缝收边）
	_grope(slot, torso, Vector3(-0.230, 0.110, 0.0), Vector3(-0.262, 0.330, 0.0), 0.008, 0.008, m_rope)
	for bi in 3:
		var by: float = 0.140 + 0.058 * float(bi)
		var bx: float = -0.240 - 0.042 * (by - 0.110) / 0.22
		_gseg(slot, torso, Vector3(bx, by - 0.018, -0.032), Vector3(bx, by + 0.018, 0.032), 0.016, 0.014, m_rope, Vector3(-1.0, 0.0, 0.0), 0.005)
	# ⑤ 补丁（右胸 + 后背 + 左肩前，颜色略浅、歪歪扭扭手工缝上去）
	_gm(slot, torso, ModelKit.chamfer_box(Vector3(0.082, 0.066, 0.014), 0.01), m_patch, Vector3(0.092, 0.312, -0.196), Vector3(0.0, 0.0, 0.10))
	_gm(slot, torso, ModelKit.chamfer_box(Vector3(0.098, 0.082, 0.014), 0.012), m_patch, Vector3(-0.048, 0.236, 0.200), Vector3(0.0, 0.0, -0.08))
	_gm(slot, torso, ModelKit.chamfer_box(Vector3(0.056, 0.050, 0.012), 0.008), m_patch, Vector3(-0.130, 0.404, -0.176), Vector3(0.0, 0.0, 0.16))
	# ⑥ 下摆毛边（一圈垂下参差的粗麻须条）
	for k in 18:
		var a := TAU * (float(k) + 0.31) / 18.0
		var fx: float = cos(a) * 0.226
		var fz: float = sin(a) * 0.188 + 0.004
		var fl: float = 0.014 + 0.022 * absf(sin(float(k) * 2.17 + 0.7))
		_gseg(slot, torso, Vector3(fx, -0.036, fz), Vector3(fx * 1.02, -0.036 - fl, fz * 1.02), 0.018, 0.008, m_fray, Vector3(fx, -0.3, fz), 0.003)


## 粗麻短裤：宽松麻袋布短裤（比素体白短裤大一圈、裤腿更长更垮，盖住白短裤）+ 麻绳裤腰 + 侧袋 + 补丁 + 毛边裤脚
func _build_hemp_shorts(slot: String) -> void:
	if pelvis == null or leg_l == null or leg_r == null:
		return
	var m_main := _hemp_mat(slot, Color(0.68, 0.55, 0.34), Color(0.47, 0.36, 0.21), Color(0.85, 0.72, 0.47), 420.0, 1.0)
	var m_patch := _hemp_mat(slot, Color(0.86, 0.73, 0.50), Color(0.58, 0.45, 0.26), Color(0.96, 0.86, 0.62), 390.0, 0.9)
	var m_fray := _hemp_mat(slot, Color(0.82, 0.69, 0.46), Color(0.54, 0.42, 0.25), Color(0.94, 0.83, 0.60), 470.0, 0.7)
	var m_rope := _hemp_mat(slot, Color(0.58, 0.45, 0.25), Color(0.32, 0.24, 0.12), Color(0.74, 0.60, 0.36), 520.0, 0.6)
	# ① 裤身（骨盆处松垮麻布）
	_gm(slot, pelvis, ModelKit.loft([
		Vector4(0.0, 0.0, -0.202, 0.0),
		Vector4(0.162, 0.130, -0.188, 0.0),
		Vector4(0.218, 0.156, -0.080, 0.0),
		Vector4(0.236, 0.160, -0.012, 0.0),
		Vector4(0.230, 0.158, 0.045, 0.0),
		Vector4(0.208, 0.146, 0.100, 0.0),
		Vector4(0.0, 0.0, 0.114, 0.0),
	], 18), m_main)
	# ② 裤腰麻绳（绕腰一圈 + 正前打结 + 两条抽绳头）
	_gm(slot, pelvis, ModelKit.loft([
		Vector4(0.0, 0.0, 0.074, 0.0),
		Vector4(0.214, 0.150, 0.078, 0.0),
		Vector4(0.220, 0.154, 0.092, 0.0),
		Vector4(0.220, 0.154, 0.108, 0.0),
		Vector4(0.208, 0.146, 0.120, 0.0),
		Vector4(0.0, 0.0, 0.124, 0.0),
	], 18), m_rope)
	_gm(slot, pelvis, ModelKit.ellipsoid(0.026, 0.022, 0.018, Vector3.ZERO, 6, 10), m_rope, Vector3(0.038, 0.094, -0.168))
	_grope(slot, pelvis, Vector3(0.042, 0.080, -0.170), Vector3(0.058, 0.006, -0.176), 0.010, 0.008, m_rope)
	_grope(slot, pelvis, Vector3(0.058, 0.006, -0.176), Vector3(0.054, -0.050, -0.168), 0.008, 0.006, m_rope)
	_grope(slot, pelvis, Vector3(0.028, 0.080, -0.170), Vector3(0.012, 0.014, -0.176), 0.010, 0.008, m_rope)
	_grope(slot, pelvis, Vector3(0.012, 0.014, -0.176), Vector3(0.014, -0.038, -0.168), 0.008, 0.006, m_rope)
	# ③ 裤腿（左右各一条：宽松垮到大腿中下段，裤脚外翻再收进大腿内侧）
	for side in [-1, 1]:
		var leg: Node3D = leg_l if side < 0 else leg_r
		_gm(slot, leg, ModelKit.loft([
			Vector4(0.0, 0.0, 0.082, 0.0),
			Vector4(0.136, 0.140, 0.058, 0.0),
			Vector4(0.148, 0.148, -0.020, 0.0),
			Vector4(0.152, 0.152, -0.120, 0.0),
			Vector4(0.158, 0.158, -0.230, 0.0),
			Vector4(0.166, 0.166, -0.278, 0.0),
			Vector4(0.158, 0.158, -0.296, 0.0),
			Vector4(0.106, 0.106, -0.300, 0.0),
		], 16), m_main)
		# 外侧贴袋 + 袋盖
		_gm(slot, leg, ModelKit.chamfer_box(Vector3(0.028, 0.108, 0.094), 0.012), m_patch, Vector3(0.148 * side, -0.140, -0.012))
		_gm(slot, leg, ModelKit.chamfer_box(Vector3(0.034, 0.032, 0.102), 0.01), m_main, Vector3(0.148 * side, -0.072, -0.012))
		# 裤脚毛边（一圈参差的粗麻须条）
		for k in 10:
			var a2 := TAU * (float(k) + 0.37) / 10.0
			var fx: float = cos(a2) * 0.158
			var fz: float = sin(a2) * 0.158
			var fl: float = 0.016 + 0.024 * absf(sin(float(k) * 2.3 + float(side)))
			_gseg(slot, leg, Vector3(fx, -0.290, fz), Vector3(fx * 1.02, -0.290 - fl, fz * 1.02), 0.020, 0.008, m_fray, Vector3(fx, -0.3, fz), 0.003)
	# ④ 左腿前侧补丁
	_gm(slot, leg_l, ModelKit.chamfer_box(Vector3(0.086, 0.074, 0.014), 0.01), m_patch, Vector3(-0.012, -0.196, -0.151), Vector3(0.0, 0.0, 0.12))


## 左手手指骨段（挂到 fore_l，并登记进 _left_palm_meshes 以便拿双持枪时自动隐藏）
func _lp_finger(p0: Vector3, p1: Vector3, r0: float, r1: float, col: Color) -> void:
	var d := p1 - p0
	var ln := d.length()
	if ln < 0.001:
		return
	var mi := _smooth(fore_l, ModelKit.bone(r0, r1, ln, 7), col, (p0 + p1) * 0.5, 0.88)
	mi.basis = Basis(Quaternion(Vector3(0, 1, 0), d / ln))
	_left_palm_meshes.append(mi)


## v0.42 眉毛：沿解析眉弓曲线的 13 段渐细椭球弧（内粗外细、带眉峰弧度、贴着雕刻后的眉骨表面），替掉原来的两块斜方盒
func _build_brows(head: Node3D, p: Dictionary) -> void:
	var n := 19
	var x0 := 0.0180
	var x1 := 0.0890
	for sx in [-1.0, 1.0]:
		for i in n:
			var t: float = float(i) / float(n - 1)
			var x: float = lerpf(x0, x1, t)
			var y: float = _brow_y(t)
			var dt: float = 0.01
			var y_a: float = _brow_y(maxf(t - dt, 0.0))
			var y_b: float = _brow_y(minf(t + dt, 1.0))
			var slope: float = (y_b - y_a) / ((minf(t + dt, 1.0) - maxf(t - dt, 0.0)) * (x1 - x0))
			var ang: float = atan2(slope, 1.0) * sx
			# 贴脸面：椭圆截面 + 眉骨雕刻凸起（与 FaceMesh._sculpt 的眉弓项同一口径）
			var q: float = clampf(x / 0.126, -0.999, 0.999)
			var zf: float = -0.012 - 0.098 * sqrt(1.0 - q * q)
			var wy: float = exp(-pow((y - 0.2215) / 0.0085, 2.0))
			var wx: float = smoothstep(0.002, 0.020, x) * (1.0 - smoothstep(0.070, 0.100, x))
			var z: float = zf - 0.0050 * wy * wx - 0.0016
			# 半高：内端 4.2mm → 眉峰前 5.2mm → 眉尾收成 1.3mm
			var hh: float = lerpf(0.0041, 0.0053, smoothstep(0.0, 0.32, t)) * (1.0 - 0.76 * smoothstep(0.45, 1.0, t))
			_smooth(head, ModelKit.ellipsoid(0.0058, hh, 0.0054, Vector3.ZERO, 5, 10), p["brow"],
				Vector3(x * sx, y, z), 0.94, 0.0, Vector3(0.0, 0.0, ang))


static func _brow_y(t: float) -> float:
	return 0.2150 + 0.0073 * sin(PI * pow(t, 0.78)) - 0.0024 * t * t


## v0.42 上眼睑睫毛线：沿上睑缘的 5 段细黑弧（比眼白靠前一点，勾出眼裂上沿），只给主角用
func _build_lash_lines(head: Node3D, p: Dictionary) -> void:
	var col := Color(0.115, 0.078, 0.058)
	for sx in [-1.0, 1.0]:
		var cx: float = 0.0512 * sx
		for k in 5:
			var u: float = -0.0162 + 0.0081 * k
			var t: float = clampf(u / 0.0192, -0.999, 0.999)
			var c: float = sqrt(1.0 - t * t)
			var yy: float = 0.1935 + 0.0114 * c - 0.0008
			var slope: float = -0.0114 * (u / (0.0192 * 0.0192)) / maxf(c, 0.25)
			var ang: float = atan(slope)
			var zz: float = -0.0972 - 0.0014 * c
			_smooth(head, ModelKit.ellipsoid(0.0044, 0.0019, 0.0030, Vector3.ZERO, 4, 8), col,
				Vector3(cx + u, yy, zz), 0.95, 0.0, Vector3(0.0, 0.0, ang))
		# v0.45 上眼睑厚度：睫毛线上方一道皮肤色窄脊（盖住睫毛根部，眼睑不再是纸片）
		for k in 5:
			var u2: float = -0.0160 + 0.0080 * k
			var t2: float = clampf(u2 / 0.0192, -0.999, 0.999)
			var c2: float = sqrt(1.0 - t2 * t2)
			var y2: float = 0.1935 + 0.0114 * c2 + 0.0016
			var s2: float = -0.0114 * (u2 / (0.0192 * 0.0192)) / maxf(c2, 0.25)
			var a2: float = atan(s2)
			var z2: float = -0.0960 - 0.0012 * c2
			_smooth(head, ModelKit.ellipsoid(0.0052, 0.0027, 0.0030, Vector3.ZERO, 5, 10), p["skin_shade"],
				Vector3(cx + u2, y2, z2), 0.82, 0.0, Vector3(0.0, 0.0, a2))


# —————————————————— v0.17 头发（发旋 → 大块体积 → 发束/发片交错 → 小发梢参差）——————————————————
## 分三层：① 内层暗底发贴头皮（不露头皮，是发根层）② 外层闭合发束体（大 14 / 中 8 / 小 6，共 28 束）
## ③ 发片 12 张（alpha clip 贴图，放在最外沿补轮廓参差）。所有发束起点都是同一个发旋（头顶偏他右前）。
## 每束挂在根部枢轴 Node3D 上，_process 里按移动/转身/步频做发尾滞后摆动。
## v0.44 寸头：一层贴头皮的短茬发壳（HairMesh.buzz）+ 发际线细边，顶点色做明暗，不飘不动
func _build_buzz_cut(head: Node3D, p: Dictionary) -> void:
	var bm := StandardMaterial3D.new()
	bm.vertex_color_use_as_albedo = true
	bm.emission_enabled = true
	bm.emission = Color(0.055, 0.040, 0.030)
	bm.roughness = 0.66
	bm.metallic_specular = 0.30
	mats.append(bm)
	var mi := MeshInstance3D.new()
	mi.mesh = HairMesh.buzz()
	mi.material_override = bm
	head.add_child(mi)


func _build_hair(head: Node3D, p: Dictionary) -> void:
	hair_locks.clear()
	_hair_lag = 0.0
	_hair_lag_z = 0.0
	# v0.44 寸头：主角改成贴头皮的短茬发壳（无长束/发片，也不参与发梢摆动）
	if kind == "player":
		_build_buzz_cut(head, p)
		return
	var hair_root := _node(head, Vector3.ZERO)
	# ① 内层：暗色底发（旧贴头壳 + 后脑贴发，压暗当发根层，缝隙里看到的是暗发不是头皮）
	var hc: Color = p["hair"]
	var hair_dark := Color(hc.r * 0.84, hc.g * 0.84, hc.b * 0.88)
	# 内层暗底：贴着穹顶内侧的顶盖（psi 1.15→0）+ 后脑贴发（都在穹顶里面，只负责挡头皮缝隙）
	if not OS.get_cmdline_user_args().has("--nohaircap") and not OS.get_cmdline_user_args().has("--hairtest") and not OS.get_cmdline_user_args().has("--hairnocap"):
		# 基底发壳：贴穹顶的整片（顶+两鬓+后脑），正面按发际线开窗露额头；永远在发束/发片内侧
		var shell_mat := StandardMaterial3D.new()
		shell_mat.albedo_color = Color(0.30, 0.230, 0.176)
		shell_mat.emission_enabled = true
		shell_mat.emission = Color(0.085, 0.063, 0.047)
		shell_mat.roughness = 0.72
		shell_mat.metallic_specular = 0.25
		mats.append(shell_mat)
		var smi := MeshInstance3D.new()
		smi.mesh = HairMesh.shell(28, 9, Color(0.225, 0.172, 0.132))
		smi.material_override = shell_mat
		smi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		head.add_child(smi)

	# 发束材质：顶点色（发根暗 → 发梢亮）+ 各向异性高光沿发束切线（不是球形高光）
	var vol_mat := StandardMaterial3D.new()
	vol_mat.vertex_color_use_as_albedo = true
	vol_mat.emission_enabled = true
	vol_mat.emission = Color(0.07, 0.052, 0.038)
	vol_mat.roughness = 0.60
	vol_mat.metallic_specular = 0.42
	mats.append(vol_mat)
	# 发片材质：alpha clip 贴图（发根暗发梢亮 + 高光沿发丝），双面
	var card_mat := StandardMaterial3D.new()
	card_mat.albedo_texture = load("res://assets/tex/hair_card.png")
	card_mat.albedo_color = Color(0.66, 0.60, 0.54)
	if not OS.get_cmdline_user_args().has("--hairplain"):
		card_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		card_mat.alpha_scissor_threshold = 0.45
		card_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	card_mat.roughness = 0.5
	card_mat.metallic_specular = 0.6
	mats.append(card_mat)

	var root_c := Color(0.185, 0.14, 0.107)
	var tip_c := Color(0.365, 0.278, 0.205)
	# 发束表：[th1, psi1, swirl, 半宽, 厚, lift, tip_lift, hang, shade]
	# 大束（外层大块体积）：头顶左右大束 / 斜扫刘海 3 束 / 鬓侧 2 束 / 后脑 5 束
	var big := [
		[-1.25, 1.55, 0.26, 0.028, 0.024, 0.009, 0.014, 0.0, 1.00],      # 头顶→他左侧大束
		[1.35, 1.50, -0.24, 0.027, 0.023, 0.008, 0.014, 0.0, 0.94],      # 头顶→他右侧大束
		[-0.36, 1.02, -0.30, 0.026, 0.021, 0.014, 0.012, 0.0, 1.06],     # 刘海 A：扫向他左，露额
		[-0.64, 1.14, -0.44, 0.023, 0.019, 0.013, 0.014, 0.0, 0.92],     # 刘海 B：更靠左鬓、压更低
		[0.18, 0.95, 0.22, 0.018, 0.015, 0.015, 0.012, 0.0, 1.10],       # 刘海 C：右额短束（不对称）
		[-1.16, 2.02, -0.16, 0.021, 0.017, 0.008, 0.010, 0.030, 0.95],   # 左侧鬓发（耳前，留长）
		[1.26, 1.92, 0.14, 0.019, 0.016, 0.007, 0.009, 0.014, 0.88],     # 右侧鬓发（耳前，剪短）
		[3.14, 2.18, 0.10, 0.030, 0.022, 0.010, 0.009, 0.016, 1.02],     # 后发·正中
		[2.55, 2.12, -0.16, 0.026, 0.020, 0.011, 0.010, 0.022, 0.95],    # 后发·左一
		[3.66, 2.10, 0.18, 0.025, 0.020, 0.011, 0.010, 0.016, 0.98],     # 后发·右一
		[2.24, 1.98, -0.06, 0.022, 0.018, 0.013, 0.013, 0.036, 1.05],    # 后发·左外（长梢）
		[3.96, 1.95, 0.06, 0.021, 0.018, 0.014, 0.012, 0.022, 1.00],     # 后发·右外（短梢）
		[4.30, 2.06, 0.16, 0.026, 0.021, 0.010, 0.012, 0.026, 1.00],     # 后发·左后侧（补 4.0~4.6 方位）
		# 刘海层（斜扫向他左，短而参差，压在发际线上沿，整体露额）
		[0.30, 0.98, 0.24, 0.024, 0.019, 0.016, 0.014, 0.0, 1.02],
		[0.02, 1.03, -0.20, 0.025, 0.019, 0.015, 0.014, 0.0, 0.96],
		[-0.24, 1.07, -0.28, 0.025, 0.019, 0.014, 0.015, 0.0, 1.05],
		[-0.50, 1.10, -0.34, 0.023, 0.018, 0.014, 0.014, 0.0, 0.94],
		[-0.74, 1.13, -0.36, 0.022, 0.018, 0.013, 0.014, 0.0, 1.00],
	]
	# 中束：交错压在大束接缝与发根上（比大束高一层 lift，粗细减半、长短错开）
	var mid := [
		[-0.58, 1.38, -0.20, 0.015, 0.013, 0.022, 0.016, 0.0, 1.12],
		[0.74, 1.24, 0.16, 0.015, 0.013, 0.022, 0.015, 0.0, 1.06],
		[-1.62, 1.86, 0.10, 0.013, 0.011, 0.021, 0.015, 0.016, 1.00],
		[1.80, 1.82, -0.12, 0.013, 0.011, 0.021, 0.014, 0.010, 0.94],
		[2.86, 2.06, 0.14, 0.017, 0.013, 0.021, 0.012, 0.020, 1.10],
		[3.42, 2.03, -0.12, 0.016, 0.013, 0.020, 0.012, 0.026, 1.04],
		[2.36, 2.20, -0.22, 0.012, 0.010, 0.021, 0.010, 0.050, 1.02],    # 后颈细长束（左）
		[3.86, 2.18, 0.26, 0.012, 0.010, 0.022, 0.010, 0.058, 0.99],     # 后颈细长束（右）
		# 顶区填充：贴着头皮把前额/两鬓上方的头顶盖住（压在扬起的刘海束和顶区大束下面，不露底）
		[-0.22, 1.12, 0.12, 0.020, 0.017, 0.004, 0.006, 0.010, 0.92],
		[-0.92, 1.24, -0.10, 0.020, 0.017, 0.004, 0.006, 0.010, 0.92],
		[0.50, 1.08, 0.14, 0.020, 0.017, 0.004, 0.006, 0.010, 0.92],
		# 两鬓/耳上侧发（盖住太阳穴到耳上的头皮，侧面看不能露白）
		[-1.46, 1.86, -0.12, 0.022, 0.020, 0.006, 0.008, 0.016, 0.96],
		[-1.86, 1.74, 0.08, 0.020, 0.018, 0.007, 0.008, 0.020, 0.90],
		[1.56, 1.84, 0.10, 0.022, 0.020, 0.006, 0.008, 0.010, 0.94],
		[1.94, 1.72, -0.08, 0.020, 0.018, 0.007, 0.008, 0.012, 0.90],
	]
	# 小束：最外一层只做轮廓参差 / 翘起，位置刻意不对称（都贴着头皮往外扫，不朝天竖）
	var small := [
		[1.04, 1.08, 0.32, 0.010, 0.009, 0.025, 0.024, 0.0, 1.12],       # 右前外翘（侧上轮廓）
		[-0.44, 0.94, -0.20, 0.009, 0.008, 0.025, 0.020, 0.0, 1.04],     # 顶中细束
		[-2.16, 1.72, 0.12, 0.009, 0.008, 0.024, 0.026, 0.0, 1.08],      # 左后侧外翘
		[2.06, 1.66, -0.12, 0.009, 0.008, 0.024, 0.026, 0.0, 1.00],      # 右后侧外翘
		[2.14, 2.03, 0.08, 0.010, 0.008, 0.025, 0.032, 0.036, 1.06],     # 后颈左翘梢
		[4.06, 2.00, -0.10, 0.009, 0.008, 0.024, 0.028, 0.044, 0.96],    # 后颈右翘梢
	]
	var layer_i := 0
	var _htest := OS.get_cmdline_user_args().has("--hairtest")
	var _hmax := 999
	for _a in OS.get_cmdline_user_args():
		if _a.begins_with("--hairn="):
			_hmax = int(_a.split("=")[1])
	for layer in [big, mid, small]:
		if layer_i >= _hmax:
			break
		if _htest and layer != big:
			continue
		for lk in layer:
			if layer_i >= _hmax:
				break
			if _htest and layer_i > 2:
				continue
			var th1: float = lk[0]
			# 发束长度统一收到 0.86（不全部扫到发际线/外沿，露出基底壳外圈 + 梢端自由翘起，避免每束都像花瓣直铺到边）
			var psi1: float = lerpf(0.55, lk[1], 0.80) if lk[1] > 0.55 else lk[1]
			var psi0: float = HairMesh.WHORL_PSI + 0.035 * sin(float(layer_i) * 2.3)
			var path: Array = HairMesh.flow(HairMesh.WHORL_TH, th1, psi1, lk[2], lk[5], lk[6], lk[7], 9, psi0)
			var shade: float = lk[8]
			var mesh: ArrayMesh = HairMesh.tress(path, lk[3] * 0.92, lk[4] * 0.82, root_c * shade, tip_c * shade, (0.25 if layer_i % 3 == 0 else -0.2))
			_add_hair_piece(hair_root, path, mesh, vol_mat, psi1, lk[3])
			layer_i += 1

	# 发片（alpha clip 贴图）：沿最外沿补发丝轮廓，放在大/中束之上
	# 发片表：[th1, psi1, swirl, 半宽, lift, tip_lift, hang, roll, shade]
	var cards := [
		[-0.78, 1.16, -0.38, 0.024, 0.015, 0.012, 0.0, 0.25, 1.05],      # 刘海片 1：斜扫他左
		[-0.14, 1.08, -0.26, 0.021, 0.016, 0.012, 0.0, -0.20, 1.00],     # 刘海片 2：中偏左
		[0.56, 1.02, 0.20, 0.018, 0.016, 0.012, 0.0, 0.30, 0.96],        # 刘海片 3：右额短
		[-1.04, 1.22, -0.36, 0.018, 0.014, 0.014, 0.0, -0.25, 1.02],     # 刘海片 4：左鬓长梢
		[-1.30, 1.98, -0.10, 0.016, 0.010, 0.010, 0.022, 0.20, 0.94],    # 左鬓片
		[1.40, 1.95, 0.10, 0.015, 0.010, 0.010, 0.016, -0.20, 0.90],     # 右鬓片
		[1.04, 0.95, 0.22, 0.015, 0.013, 0.016, 0.0, 0.35, 1.08],        # 顶片·右
		[-0.76, 0.86, -0.24, 0.015, 0.013, 0.016, 0.0, -0.30, 1.04],     # 顶片·左
		[3.04, 2.22, 0.12, 0.019, 0.012, 0.008, 0.060, 0.15, 1.00],      # 后颈片·中
		[2.58, 2.20, -0.14, 0.015, 0.012, 0.006, 0.050, -0.18, 0.96],    # 后颈片·左
		[3.58, 2.20, 0.16, 0.015, 0.012, 0.006, 0.046, 0.18, 0.98],      # 后颈片·右
		[2.00, 1.80, -0.08, 0.013, 0.011, 0.016, 0.010, -0.25, 1.04],    # 左后侧外沿片
	]

	var _hcards := not OS.get_cmdline_user_args().has("--hairnocards")
	var _hci := -1
	for _a in OS.get_cmdline_user_args():
		if _a.begins_with("--hairci="):
			_hci = int(_a.split("=")[1])
	var _cdi := 0
	for cd in cards:
		if _htest or not _hcards or (_hci >= 0 and _cdi != _hci):
			_cdi += 1
			continue
		_cdi += 1
		var path: Array = HairMesh.flow(HairMesh.WHORL_TH, cd[0], cd[1], cd[2], cd[4], cd[5], cd[6])
		var mesh: ArrayMesh = HairMesh.card(path, cd[3] * 1.12, cd[7])
		if OS.get_cmdline_user_args().has("--hairboxcard"):
			mesh = ModelKit.chamfer_box(Vector3(0.06, 0.06, 0.06), 0.01)
		_add_hair_piece(hair_root, path, mesh, card_mat, cd[1], cd[3])


func _add_hair_piece(hair_root: Node3D, path: Array, mesh: ArrayMesh, mat: Material, psi1: float, w: float) -> void:
	var pivot := _node(hair_root, path[0])
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pivot.add_child(mi)
	if OS.get_cmdline_user_args().has("--hairdbg"):
		print("HAIRPIECE mesh=", mesh.get_aabb(), " pivot=", pivot.position, " mat=", mat.resource_name, " tex=", mat.albedo_texture)
	var wa := clampf((psi1 - 0.55) / 1.3, 0.22, 1.2) * clampf(0.6 + w * 14.0, 0.7, 1.25)
	hair_locks.append({"n": pivot, "wx": wa, "wz": wa * (0.8 + 0.4 * absf(sin(float(hair_locks.size()) * 2.1))),
		"ph": float(hair_locks.size()) * 1.31})


func _update_hair(delta: float) -> void:
	if hair_locks.is_empty():
		return
	var sp := clampf(move_speed / 5.8, 0.0, 1.25)
	# 目标滞后角：前进时发梢往后贴（绕 x 负），转身时往后甩（绕 z，随 turn_omega）
	var tgt_x := -(0.085 * sp + 0.045 * run_ratio)
	var tgt_z := clampf(-turn_omega * 0.045, -0.16, 0.16)
	_hair_lag = lerpf(_hair_lag, tgt_x, 1.0 - exp(-6.5 * delta))
	_hair_lag_z = lerpf(_hair_lag_z, tgt_z, 1.0 - exp(-5.0 * delta))
	var bounce := absf(sin(run_phase)) * 0.040 * run_ratio
	for h in hair_locks:
		var n: Node3D = h["n"]
		var ph: float = h["ph"]
		var wx: float = h["wx"]
		var wz: float = h["wz"]
		var osc := sin(run_phase + ph) * (0.016 + 0.030 * run_ratio)
		var idle := sin(_t * 1.6 + ph) * 0.006
		n.rotation = Vector3((_hair_lag + bounce) * wx + osc, 0.0, _hair_lag_z * wz + osc * 0.35 + idle)


func _palette(k: String) -> Dictionary:
	if k == "player":
		var d := {
			"skin": Color(0.87, 0.70, 0.54), "skin_dark": Color(0.68, 0.52, 0.38), "skin_shade": Color(0.79, 0.61, 0.46), "skin_mid": Color(0.83, 0.66, 0.50),
			"hair": Color(0.20, 0.15, 0.115),
			# v0.72 素体只穿一条白短裤（短裤 + 腰头松紧带）
			"shorts": Color(0.84, 0.84, 0.82), "shorts_band": Color(0.90, 0.90, 0.88),
			"shirt": Color(0.32, 0.40, 0.25), "shirt_light": Color(0.42, 0.49, 0.32), "shirt_dark": Color(0.22, 0.28, 0.18),
			"sleeve": Color(0.31, 0.385, 0.245), "sleeve_light": Color(0.40, 0.47, 0.31),
			"belt": Color(0.20, 0.15, 0.10), "pants": Color(0.30, 0.35, 0.44), "pants_dark": Color(0.21, 0.25, 0.33),
			"boots": Color(0.28, 0.20, 0.13), "boots_light": Color(0.40, 0.30, 0.20), "sole": Color(0.10, 0.085, 0.07),
			"pack": Color(0.46, 0.36, 0.24), "pack_dark": Color(0.33, 0.25, 0.16), "roll": Color(0.58, 0.30, 0.20),
			"wrap": Color(0.42, 0.36, 0.27), "metal": Color(0.62, 0.60, 0.54),
			"grip": Color(0.30, 0.20, 0.12), "blade": Color(0.60, 0.64, 0.70),
			"eye": Color(0.07, 0.06, 0.05), "eye_white": Color(0.79, 0.74, 0.66), "iris": Color(0.33, 0.22, 0.13),
			"brow": Color(0.24, 0.17, 0.12), "lip": Color(0.80, 0.60, 0.49), "lip_light": Color(0.83, 0.64, 0.52),
			"mouth": Color(0.25, 0.135, 0.115), "blood": Color(0.30, 0.06, 0.05),
		}
		var tone: Dictionary = SKIN_TONES.get(skin_tone, SKIN_TONES["yellow"])
		for kn in tone:
			d[kn] = tone[kn]
		return d
	if k == "brute":
		return {
			"skin": Color(0.30, 0.37, 0.27), "hair": Color(0.105, 0.098, 0.085),
			"shirt": Color(0.25, 0.23, 0.21), "sleeve": Color(0.22, 0.20, 0.18),
			"shirt_dark": Color(0.18, 0.16, 0.15),
			"belt": Color(0.10, 0.09, 0.08), "pants": Color(0.17, 0.16, 0.15),
			"pants_dark": Color(0.13, 0.12, 0.12), "boots": Color(0.10, 0.09, 0.08),
			"eye": Color(1.0, 0.30, 0.12), "eye_glow": Color(1.0, 0.25, 0.08),
			"mouth": Color(0.22, 0.04, 0.04), "blood": Color(0.26, 0.05, 0.04),
		}
	return {
		# v0.27：走尸配色压暗压脏（原来偏粉绿的干净塑料色，像玩具木偶）
		"skin": Color(0.46, 0.50, 0.38), "hair": Color(0.150, 0.128, 0.105),
		"shirt": Color(0.33, 0.32, 0.31), "sleeve": Color(0.30, 0.29, 0.285),
		"shirt_dark": Color(0.22, 0.215, 0.21),
		"belt": Color(0.14, 0.12, 0.10), "pants": Color(0.29, 0.26, 0.22),
		"pants_dark": Color(0.21, 0.19, 0.165), "boots": Color(0.15, 0.13, 0.11),
		"eye": Color(1.0, 0.32, 0.14), "eye_glow": Color(1.0, 0.28, 0.10),
		"mouth": Color(0.18, 0.035, 0.035), "blood": Color(0.28, 0.045, 0.035),
	}


# 步态关键帧（每个 Vector4 = [相位 u, 髋前摆, 膝屈曲, 踝(脚尖向上为正)]；u=0 为脚跟着地）
# 走路：脚跟着地 → 全掌踩实 → 提踵蹬地 → 屈膝收脚 → 前摆伸腿
# v0.59 抄 LDoE 走姿重调（走速仍 3.4m/s 不改操作手感）：步频提到 15.5rad/s（一拍 0.405s≈4.9 步/秒），步幅收短（支撑相脚行程 0.772m，X0=X1=0.386）；
# 支撑相：脚在支撑相匀速后移 1.38m/相位（脚速=3.4m/s 不滑步），膝 0.10→0.55→0.10 全程软膝不直腿，髋高 0.705→0.775→0.705（不再直腿大步跨）；
# 摆动相：脚跟离地后膝先屈到 0.36 收脚（不向后踢），过垂直到前摆时膝峰 0.86 抬脚离地约 3-10cm，再前伸放下脚跟着地
const GAIT_WALK := [
	Vector4(0.000, 0.551, 0.10, 0.02),
	Vector4(0.040, 0.507, 0.16, 0.01),
	Vector4(0.080, 0.479, 0.25, -0.01),
	Vector4(0.120, 0.455, 0.34, -0.02),
	Vector4(0.160, 0.427, 0.43, -0.03),
	Vector4(0.200, 0.390, 0.49, -0.03),
	Vector4(0.240, 0.340, 0.54, -0.04),
	Vector4(0.280, 0.277, 0.55, -0.04),
	Vector4(0.320, 0.198, 0.54, -0.04),
	Vector4(0.360, 0.106, 0.49, -0.03),
	Vector4(0.400, 0.003, 0.43, -0.03),
	Vector4(0.440, -0.109, 0.34, -0.02),
	Vector4(0.480, -0.226, 0.25, -0.01),
	Vector4(0.520, -0.343, 0.16, 0.01),
	Vector4(0.560, -0.450, 0.10, 0.02),
	Vector4(0.604, -0.430, 0.24, 0.04),
	Vector4(0.657, -0.364, 0.36, 0.06),
	Vector4(0.714, -0.223, 0.60, 0.07),
	Vector4(0.771, -0.041, 0.80, 0.08),
	Vector4(0.824, 0.141, 0.86, 0.08),
	Vector4(0.877, 0.293, 0.79, 0.07),
	Vector4(0.921, 0.394, 0.66, 0.05),
	Vector4(0.965, 0.485, 0.48, 0.03),
	Vector4(1.000, 0.551, 0.10, 0.02),
]
# 奔跑：前脚掌/全掌落地 → 深屈缓冲 → 蹬地 → 后踢脚（脚跟踢向臀部）→ 前摆折腿
# v0.17 降步频：满速步频 17.5 → 14.8 rad/s（一拍从 0.36s 放到 0.42s，跑起来手臂不再甩成风车）；
# 为了不滑步，步幅按 5.8/(14.8/2π) = 2.46m/周期重算——支撑相 5 个髋关键帧按「脚在支撑相匀速后移」反解（滑移 7mm/周期，和原来 6mm 相当），摆动相按同比例放大
const GAIT_RUN := [
	Vector4(0.00, 0.580, 0.28, -0.06),
	Vector4(0.07, 0.440, 0.44, -0.02),
	Vector4(0.16, 0.130, 0.40, 0.16),
	Vector4(0.27, -0.270, 0.30, 0.14),
	Vector4(0.36, -0.590, 0.34, -0.16),
	Vector4(0.46, -0.400, 1.50, 0.40),
	Vector4(0.57, 0.090, 1.68, 0.32),
	Vector4(0.68, 0.560, 1.22, 0.22),
	Vector4(0.80, 0.810, 0.72, 0.10),
	Vector4(0.90, 0.770, 0.42, 0.00),
	Vector4(0.96, 0.650, 0.32, -0.06),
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
# v0.68 军人站姿：不再「立正并腿笔直」——左脚在前略外撇、右脚在后外八，双膝微软下沉约 2.5cm，重心略沉
const PACK_LEAN := 0.115
const IDLE_LEAN := 0.085        # 待机前倾（约 4.9°）：胸背挺住、上身前压一线，不塌不僵
const IDLE_WALK_LEAN := 0.030   # 走路时前倾保留量（走路总前倾 = 步态 0.045 + 本值 ≈ 4.3°，立身但不僵）
const IDLE_HIP_L := 0.30
const IDLE_KNEE_L := 0.46
const IDLE_HIP_R := -0.12
const IDLE_KNEE_R := 0.20
const IDLE_LEG_L_Z := -0.075    # 站立左腿外展（脚略外撇）
const IDLE_LEG_R_Z := 0.095
const IDLE_FOOT_YAW := 0.13     # 站立脚尖外八（左右对称）
# v0.17 拿刀：平时（待机/走/跑/蹲）单手握住柴刀——刀身和手/前臂平行（GRIP_HOLD = 零旋转，刀柄顺着前臂方向、刀尖从拳头往下垂），
# 武器原点在拳心 → 四指握住刀柄、握在护手/柄根处（护手贴着拳底、柄尾从拳后露出）；
# 站立时手腕不动、刀顺着前臂自然垂下（hold_theta=0）；走/跑时手腕前压（hold_theta 跑=45°），刀尖相对前臂往前下方压，像正常握刀跑动。
const GRIP_HOLD := Vector3.ZERO   # 站立自然握：刀和前臂同轴（刀尖垂下）
const HOLD_RUN_DEG := 30.0       # 跑动时刀和前臂（手腕）的夹角：刀尖往前下方压 30°（45°太塌，抬起一点）
const POSE_IDLE := {
	"ar": Vector3(0.16, 0.0, 0.17), "fr": 0.62,
	"al": Vector3(0.10, 0.0, -0.14), "fl": 0.42,
	"twist": 0.0, "lean": 0.0, "roll": 0.0,
	"ll": 0.035, "sl": 0.0, "lr": -0.025, "sr": 0.0,
	"wp": GRIP_HOLD, "rx": 0.0, "ftl": 0.0, "ftr": 0.0, "hx": 0.0,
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
# 砍树准备站姿（v0.17 改）：两脚前后错开、双膝屈、重心压低、上身前倾；
# 双手把斧子斜握在身前右侧（斧头朝上、斧刃竖直）——每一刀都从这个低位准备姿抬起来，不回到笔直待机
# 砍树/挖矿准备站姿：两脚前后错开、双膝弯曲、重心压低、上身前倾，双手在右身前斜握柄（柄头露在身体外侧不被背包挡住）
# 每刀首尾都停在这个低位准备姿，采集循环中权重恒为 1，绝不回笔直待机
# 砍树关键帧（v0.45b 真·双手举过头顶：头顶高约 y=0.85，高举双手 grip.y 提到 0.90，左手用 loff 放在柄上略低处保证左臂可达；斧刃 edge 朝下咬木）
# 砍树关键帧（v0.46 退步弓步+腰胯发力：右腿后撤大开弓步，蓄力重心后坐 rz>0 拧腰 -0.55，下劈线性 l 急发、腰深折 -0.88、髋前送 rz<0，手过顶 y≈0.90）
# 砍树关键帧（v0.46b 配平弓步腿组：前后脚自然错开约0.5m、双膝都保持微屈不锁死不深劈叉、髋踝垂直长配平双脚稳踩地面）
# 砍树关键帧（v0.47 照抄《地球末日生存》LDoE 单手手斧：右手单抡、左手护平衡，宽V字腿站距约0.58m双膝微屈；1.0s一记，慢抬收在右肩外侧蓄力→0.13s急劈→短咬→抬回）
const CHOP_READY := {
		"grip": Vector3(0.280, 0.360, -0.340), "tip": Vector3(0.300, 0.861, -0.410), "edge": Vector3(0.089, -0.454, -0.887), "lgrip": Vector3(-0.260, 0.160, -0.280), "twist": -0.140, "lean": -0.220, "roll": 0.020, "ll": 0.280, "sl": -0.340, "lr": -0.180, "sr": -0.260, "rx": 0.000, "ftl": 0.000, "ftr": -0.040, "hx": -0.100,
	}
const CHOP_KEYS := [
	[0.000, CHOP_READY, "s"],
	[0.200, {
		"grip": Vector3(0.330, 0.620, -0.280), "tip": Vector3(0.160, 0.879, -0.449), "edge": Vector3(0.058, -0.463, -0.885), "lgrip": Vector3(-0.280, 0.260, -0.320), "twist": -0.320, "lean": 0.080, "roll": 0.040, "ll": 0.320, "sl": -0.400, "lr": -0.220, "sr": -0.300, "rx": 0.000, "ftl": 0.000, "ftr": -0.050, "hx": -0.060,
	}, "out"],
	[0.320, {
		"grip": Vector3(0.310, 0.730, -0.230), "tip": Vector3(0.120, 0.880, -0.460), "edge": Vector3(0.039, -0.467, -0.883), "lgrip": Vector3(-0.260, 0.300, -0.320), "twist": -0.360, "lean": 0.120, "roll": 0.050, "ll": 0.300, "sl": -0.360, "lr": -0.200, "sr": -0.280, "rx": 0.000, "ftl": 0.000, "ftr": -0.050, "hx": -0.050,
	}, "out"],
	[0.430, {
		"grip": Vector3(0.310, 0.735, -0.235), "tip": Vector3(0.120, 0.880, -0.460), "edge": Vector3(0.039, -0.467, -0.883), "lgrip": Vector3(-0.260, 0.300, -0.320), "twist": -0.380, "lean": 0.120, "roll": 0.050, "ll": 0.300, "sl": -0.360, "lr": -0.200, "sr": -0.280, "rx": 0.000, "ftl": 0.000, "ftr": -0.050, "hx": -0.050,
	}, "l"],
	[0.495, {
		"grip": Vector3(0.220, 0.300, -0.380), "tip": Vector3(0.040, 0.559, -0.828), "edge": Vector3(0.020, -0.829, -0.559), "lgrip": Vector3(-0.250, 0.220, -0.300), "twist": -0.060, "lean": -0.260, "roll": 0.020, "ll": 0.340, "sl": -0.400, "lr": -0.200, "sr": -0.260, "rx": 0.000, "ftl": 0.000, "ftr": -0.040, "hx": -0.100,
	}, "l"],
	[0.560, {
		"grip": Vector3(0.150, 0.140, -0.330), "tip": Vector3(-0.020, 0.419, -0.908), "edge": Vector3(-0.020, -0.908, -0.419), "lgrip": Vector3(-0.220, 0.150, -0.240), "twist": 0.260, "lean": -0.580, "roll": -0.020, "ll": 0.380, "sl": -0.460, "lr": -0.200, "sr": -0.220, "rx": 0.000, "ftl": 0.000, "ftr": -0.060, "hx": -0.140,
	}, "out"],
	[0.660, {
		"grip": Vector3(0.140, 0.110, -0.340), "tip": Vector3(-0.020, 0.400, -0.916), "edge": Vector3(-0.020, -0.916, -0.400), "lgrip": Vector3(-0.220, 0.150, -0.240), "twist": 0.280, "lean": -0.620, "roll": -0.020, "ll": 0.380, "sl": -0.460, "lr": -0.200, "sr": -0.220, "rx": 0.000, "ftl": 0.000, "ftr": -0.060, "hx": -0.160,
	}, "s"],
	[0.860, CHOP_READY, "s"],
	[1.000, CHOP_READY, "s"]
]
# 挖矿关键帧（v0.47 同 LDoE 单手镐口径：右手单抡镐子，宽V字站，1.0s一记节奏）
const MINE_READY := {
		"grip": Vector3(0.280, 0.340, -0.340), "tip": Vector3(0.239, 0.876, -0.418), "edge": Vector3(-0.003, -0.430, -0.903), "lgrip": Vector3(-0.260, 0.160, -0.280), "twist": -0.120, "lean": -0.240, "roll": 0.020, "ll": 0.280, "sl": -0.340, "lr": -0.180, "sr": -0.260, "rx": 0.000, "ftl": 0.000, "ftr": -0.040, "hx": -0.100,
	}
const MINE_KEYS := [
	[0.000, MINE_READY, "s"],
	[0.200, {
		"grip": Vector3(0.320, 0.600, -0.280), "tip": Vector3(0.120, 0.900, -0.420), "edge": Vector3(-0.040, -0.418, -0.907), "lgrip": Vector3(-0.280, 0.260, -0.320), "twist": -0.280, "lean": 0.060, "roll": 0.030, "ll": 0.320, "sl": -0.400, "lr": -0.220, "sr": -0.300, "rx": 0.000, "ftl": 0.000, "ftr": -0.050, "hx": -0.060,
	}, "out"],
	[0.320, {
		"grip": Vector3(0.300, 0.720, -0.230), "tip": Vector3(0.080, 0.899, -0.430), "edge": Vector3(-0.040, -0.428, -0.903), "lgrip": Vector3(-0.260, 0.300, -0.320), "twist": -0.320, "lean": 0.120, "roll": 0.040, "ll": 0.300, "sl": -0.360, "lr": -0.200, "sr": -0.280, "rx": 0.000, "ftl": 0.000, "ftr": -0.050, "hx": -0.050,
	}, "out"],
	[0.430, {
		"grip": Vector3(0.300, 0.725, -0.235), "tip": Vector3(0.080, 0.899, -0.430), "edge": Vector3(-0.040, -0.428, -0.903), "lgrip": Vector3(-0.260, 0.300, -0.320), "twist": -0.340, "lean": 0.120, "roll": 0.040, "ll": 0.300, "sl": -0.360, "lr": -0.200, "sr": -0.280, "rx": 0.000, "ftl": 0.000, "ftr": -0.050, "hx": -0.050,
	}, "l"],
	[0.495, {
		"grip": Vector3(0.220, 0.300, -0.380), "tip": Vector3(-0.020, 0.522, -0.853), "edge": Vector3(-0.040, -0.853, -0.521), "lgrip": Vector3(-0.250, 0.220, -0.300), "twist": -0.040, "lean": -0.280, "roll": 0.010, "ll": 0.340, "sl": -0.400, "lr": -0.200, "sr": -0.260, "rx": 0.000, "ftl": 0.000, "ftr": -0.040, "hx": -0.100,
	}, "l"],
	[0.560, {
		"grip": Vector3(0.140, 0.120, -0.330), "tip": Vector3(-0.040, 0.400, -0.916), "edge": Vector3(-0.040, -0.916, -0.398), "lgrip": Vector3(-0.220, 0.150, -0.240), "twist": 0.220, "lean": -0.600, "roll": -0.020, "ll": 0.380, "sl": -0.460, "lr": -0.200, "sr": -0.220, "rx": 0.000, "ftl": 0.000, "ftr": -0.060, "hx": -0.140,
	}, "out"],
	[0.660, {
		"grip": Vector3(0.140, 0.100, -0.340), "tip": Vector3(-0.040, 0.380, -0.924), "edge": Vector3(-0.040, -0.925, -0.379), "lgrip": Vector3(-0.220, 0.150, -0.240), "twist": 0.240, "lean": -0.640, "roll": -0.020, "ll": 0.380, "sl": -0.460, "lr": -0.200, "sr": -0.220, "rx": 0.000, "ftl": 0.000, "ftr": -0.060, "hx": -0.160,
	}, "s"],
	[0.860, MINE_READY, "s"],
	[1.000, MINE_READY, "s"]
]

# 工兵铲「挖掘」关键帧（v0.50 用户口径：插铲入土→右脚踩铲肩踏板踩到底→拔铲提到胸口高度→转腰向右侧扬土甩出→收回下第二铲）
# 1.8s 一记（1.8s 一记，delay=0.30*dur 在脚踩到底帧 p=0.30；p=0.49~0.55 提铲至胸口高度停顿；p=0.62 向右侧甩土并触发扬尘碎屑）
# grip/tip/edge 为地面系（Model 局部，脚下 y=0、前方 -Z、右侧 +X）；铲刃在 weapon 局部 -Y（刃尖 (0,-0.60,0)），踏板在 (0,-0.32,0.06)；lgrip 已折算为 torso 局部；fw=右脚踩踏板权重
const DIG_READY := {
		"grip": Vector3(0.190, 0.900, -0.110), "tip": Vector3(0.000, -0.639, -0.769), "edge": Vector3(0.781, 0.481, -0.400), "lgrip": Vector3(-0.250, 0.130, -0.270), "twist": -0.140, "lean": -0.560, "roll": 0.000, "ll": 0.320, "sl": -0.800, "lr": -0.180, "sr": -0.260, "fw": 0.000, "hx": 0.067,
	}
const DIG_KEYS := [
	[0.000, DIG_READY, "s"],
	[0.110, {
		"grip": Vector3(0.180, 0.700, -0.300), "tip": Vector3(0.000, -0.973, -0.231), "edge": Vector3(0.539, -0.194, 0.819), "lgrip": Vector3(0.019, 0.152, -0.251), "twist": -0.060, "lean": -0.880, "roll": 0.000, "ll": 0.320, "sl": -0.800, "lr": -0.180, "sr": -0.260, "fw": 0.000, "hx": 0.106,
	}, "out"],
	[0.200, {
		"grip": Vector3(0.180, 0.660, -0.290), "tip": Vector3(0.000, -0.980, -0.200), "edge": Vector3(0.497, -0.174, 0.850), "lgrip": Vector3(0.026, 0.159, -0.248), "twist": -0.020, "lean": -1.060, "roll": 0.000, "ll": 0.320, "sl": -0.800, "lr": -0.180, "sr": -0.260, "fw": 0.800, "hx": 0.127,
	}, "s"],
	[0.300, {
		"grip": Vector3(0.180, 0.590, -0.285), "tip": Vector3(0.000, -0.985, -0.170), "edge": Vector3(0.486, -0.149, 0.861), "lgrip": Vector3(0.036, 0.155, -0.249), "twist": 0.040, "lean": -1.120, "roll": 0.000, "ll": 0.360, "sl": -1.040, "lr": -0.180, "sr": -0.260, "fw": 1.000, "hx": 0.134,
	}, "out"],
	[0.400, {
		"grip": Vector3(0.260, 0.980, -0.380), "tip": Vector3(0.651, -0.451, -0.611), "edge": Vector3(0.719, 0.625, 0.305), "lgrip": Vector3(0.144, 0.290, -0.182), "twist": -0.100, "lean": -0.620, "roll": 0.000, "ll": 0.320, "sl": -0.800, "lr": -0.180, "sr": -0.260, "fw": 0.000, "hx": 0.074,
	}, "out"],
	[0.490, {
		"grip": Vector3(0.280, 1.230, -0.360), "tip": Vector3(0.940, 0.020, -0.340), "edge": Vector3(0.145, 0.880, 0.452), "lgrip": Vector3(0.078, 0.378, -0.268), "twist": -0.240, "lean": -0.220, "roll": 0.000, "ll": 0.300, "sl": -0.740, "lr": -0.180, "sr": -0.260, "fw": 0.000, "hx": 0.026,
	}, "s"],
	[0.550, {
		"grip": Vector3(0.340, 1.250, -0.300), "tip": Vector3(0.965, 0.020, -0.261), "edge": Vector3(0.105, 0.884, 0.455), "lgrip": Vector3(0.057, 0.399, -0.259), "twist": -0.440, "lean": -0.200, "roll": -0.060, "ll": 0.320, "sl": -0.780, "lr": -0.180, "sr": -0.260, "fw": 0.000, "hx": 0.024,
	}, "l"],
	[0.620, {
		"grip": Vector3(0.460, 1.150, -0.280), "tip": Vector3(0.883, -0.341, -0.321), "edge": Vector3(0.348, 0.019, 0.937), "lgrip": Vector3(-0.001, 0.392, -0.332), "twist": -0.820, "lean": -0.240, "roll": -0.160, "ll": 0.340, "sl": -0.860, "lr": -0.180, "sr": -0.260, "fw": 0.000, "hx": 0.029,
	}, "out"],
	[0.710, {
		"grip": Vector3(0.400, 1.000, -0.220), "tip": Vector3(0.880, -0.440, -0.180), "edge": Vector3(0.306, 0.234, 0.923), "lgrip": Vector3(-0.081, 0.216, -0.279), "twist": -0.860, "lean": -0.300, "roll": -0.180, "ll": 0.340, "sl": -0.840, "lr": -0.180, "sr": -0.260, "fw": 0.000, "hx": 0.036,
	}, "s"],
	[0.850, {
		"grip": Vector3(0.220, 0.920, -0.220), "tip": Vector3(0.040, -0.721, -0.691), "edge": Vector3(0.985, 0.143, -0.092), "lgrip": Vector3(-0.163, 0.139, -0.236), "twist": -0.200, "lean": -0.480, "roll": 0.000, "ll": 0.320, "sl": -0.800, "lr": -0.180, "sr": -0.260, "fw": 0.000, "hx": 0.058,
	}, "s"],
	[1.000, DIG_READY, "s"]
]

# 战斗挥砍（v0.17 重做，右手单手柴刀，与砍树同一套「后拉/蓄 → 急劈 → 咬住 → 收势」节奏，但走横向斜劈）：
# 旧版是右手笔直举过头顶再直直落下，斧/刀从头顶劈到身前一条竖线，俯视角下只看见刀立起来一次、落下就没了；
# 刀光还是脚边一块半径 2.8m 的巨大白色扇形铺在地上，和人物完全不成比例。
#   p=0.00 准备：左脚在前、双膝微屈、上身前倾，刀斜在右身前，左手抬在身前做护
#   p=0.17 后拉蓄势：身子右拧后仰、重心压后腿，右臂拉到右后方抬起（刀举到右肩外侧后上方），左臂前伸指人
#   p=0.25 蓄住：再多拧一点、多抬一点，停住攒劲（顶部停顿约 0.03s）
#   p=0.305 中段（急加速）：身子回转、右臂从右上抡到身前
#   p=0.348 命中（= ATTACK_HIT_DELAY 0.16s / ATTACK_DUR 0.46s）：腰向左拧、上身前压、前膝沉，右臂斜劈到左前下方，左臂甩到身后配重
#   p=0.47 咬住：刀顺势再往左下压一点、停一拍
#   p=0.72 起势收回 → 1.00 回准备位；总时长 0.46s（命中时刻仍是 0.16s，出手不变慢，只把收势多留 0.04s 看得清）
const SLASH_READY := {
	"rgrip": Vector3(0.30, 0.16, -0.22), "rtip": Vector3(0.28, -0.30, -0.91), "rflat": Vector3(0.95, 0.20, 0.22),
	"al": Vector3(0.45, 0.0, -0.28), "fl": 0.80,
	"twist": -0.10, "lean": -0.14, "roll": 0.0,
	"ll": 0.46, "sl": -0.62, "lr": -0.26, "sr": -0.42,
	"rx": 0.0, "ftl": 0.0, "ftr": -0.18, "hx": 0.0,
}
# 火把单手抡棒挥打关键帧（rgrip/rtip 均在 torso 局部，棒头火焰在 -Y 沿 tip 方向向外延伸约 0.62m）
# 伤害时机：dur=0.80s、delay=0.30s → p_hit = 0.375；火焰命中点全程在胸肩高度（约 1.35–1.5m），不在腿脚边
const TORCH_SLASH_KEYS := [
	[0.00, {
		"rgrip": Vector3(0.45, 0.28, -0.19), "rtip": Vector3(0.20, 0.97, -0.12), "rflat": Vector3(1.0, 0.0, 0.0),
		"al": Vector3(0.24, 0.0, -0.16), "fl": 0.42, "twist": -0.04, "lean": -0.12, "roll": 0.01,
		"ll": 0.28, "sl": -0.40, "lr": -0.20, "sr": -0.32, "rx": 0.0, "ftl": 0.0, "ftr": 0.0, "hx": -0.04,
	}, "s"],
	[0.16, {
		# 举到右肩后上方蓄力：拳头高于肩，火团在右后上方，左手向左侧后方张开平衡
		"rgrip": Vector3(0.48, 0.62, 0.06), "rtip": Vector3(0.34, 0.78, 0.52), "rflat": Vector3(0.94, 0.05, 0.30),
		"al": Vector3(-0.32, 0.0, -0.48), "fl": 0.62, "twist": -0.30, "lean": 0.04, "roll": 0.04,
		"ll": 0.36, "sl": -0.48, "lr": -0.28, "sr": -0.44, "rx": 0.03, "ftl": 0.0, "ftr": -0.22, "hx": -0.05,
	}, "out"],
	[0.28, {
		# 从头顶右后方向右前下方抡下
		"rgrip": Vector3(0.34, 0.50, -0.32), "rtip": Vector3(0.44, 0.30, -0.85), "rflat": Vector3(0.92, 0.06, 0.38),
		"al": Vector3(-0.18, 0.0, -0.40), "fl": 0.56, "twist": -0.06, "lean": -0.14, "roll": 0.0,
		"ll": 0.44, "sl": -0.56, "lr": -0.26, "sr": -0.38, "rx": -0.01, "ftl": 0.0, "ftr": -0.20, "hx": -0.06,
	}, "in"],
	[0.375, {
		# 命中咬住：高举的拳头斜向下砸在前方肩高水平面，火团砸在右前约 1.0m 胸口/肩高处，绝不扫脚踝
		"rgrip": Vector3(0.26, 0.48, -0.43), "rtip": Vector3(0.38, 0.04, -0.92), "rflat": Vector3(0.90, 0.04, 0.42),
		"al": Vector3(-0.52, 0.0, -0.42), "fl": 0.48, "twist": 0.24, "lean": -0.18, "roll": -0.02,
		"ll": 0.46, "sl": -0.60, "lr": -0.22, "sr": -0.34, "rx": -0.02, "ftl": 0.0, "ftr": -0.24, "hx": -0.08,
	}, "in"],
	[0.47, {
		"rgrip": Vector3(0.25, 0.47, -0.44), "rtip": Vector3(0.40, 0.00, -0.91), "rflat": Vector3(0.90, 0.04, 0.42),
		"al": Vector3(-0.56, 0.0, -0.40), "fl": 0.46, "twist": 0.28, "lean": -0.19, "roll": -0.02,
		"ll": 0.44, "sl": -0.58, "lr": -0.22, "sr": -0.34, "rx": -0.02, "ftl": 0.0, "ftr": -0.22, "hx": -0.08,
	}, "s"],
	[0.72, {
		"rgrip": Vector3(0.42, 0.32, -0.23), "rtip": Vector3(0.25, 0.94, -0.20), "rflat": Vector3(1.0, 0.0, 0.0),
		"al": Vector3(0.22, 0.0, -0.18), "fl": 0.46, "twist": -0.06, "lean": -0.13, "roll": 0.0,
		"ll": 0.28, "sl": -0.40, "lr": -0.20, "sr": -0.32, "rx": 0.0, "ftl": 0.0, "ftr": 0.0, "hx": -0.04,
	}, "s"],
	[1.00, {
		"rgrip": Vector3(0.45, 0.28, -0.19), "rtip": Vector3(0.20, 0.97, -0.12), "rflat": Vector3(1.0, 0.0, 0.0),
		"al": Vector3(0.24, 0.0, -0.16), "fl": 0.42, "twist": -0.04, "lean": -0.12, "roll": 0.01,
		"ll": 0.28, "sl": -0.40, "lr": -0.20, "sr": -0.32, "rx": 0.0, "ftl": 0.0, "ftr": 0.0, "hx": -0.04,
	}, "s"],
]

const SLASH_KEYS := [
	[0.00, SLASH_READY, "s"],
	[0.17, {
		# 后拉举刀：身子右拧后仰、重心压右后腿，右手拉到右肩上方，刀举过头顶（刀尖朝右上后、刀面侧过去≈+X，不再正对镜头）
		"rgrip": Vector3(0.32, 0.64, 0.08), "rtip": Vector3(0.24, 0.88, 0.40), "rflat": Vector3(0.95, -0.02, 0.30),
		"al": Vector3(0.80, 0.0, -0.34), "fl": 0.95,
		"twist": -0.44, "lean": 0.06, "roll": 0.03,
		"ll": 0.36, "sl": -0.52, "lr": -0.34, "sr": -0.52,
		"rx": 0.035, "ftl": 0.0, "ftr": -0.28, "hx": -0.06,
	}, "out"],
	[0.25, {
		# 蓄住（举到最高点）：手再抬高一点到头顶右上方、刀尖朝天略后仰，停住攒劲（约 0.03s）
		"rgrip": Vector3(0.30, 0.72, 0.07), "rtip": Vector3(0.18, 0.93, 0.32), "rflat": Vector3(0.96, -0.02, 0.28),
		"al": Vector3(0.84, 0.0, -0.35), "fl": 1.0,
		"twist": -0.52, "lean": 0.10, "roll": 0.04,
		"ll": 0.34, "sl": -0.50, "lr": -0.35, "sr": -0.53,
		"rx": 0.045, "ftl": 0.0, "ftr": -0.30, "hx": -0.06,
	}, "s"],
	[0.305, {
		# 中段（急加速）：身子回转、右臂从头顶往前下方抡，刀身侧着垂直下切（刀刃朝下），不是平着拍
		"rgrip": Vector3(0.20, 0.56, -0.26), "rtip": Vector3(0.06, 0.16, -0.98), "rflat": Vector3(0.97, 0.05, 0.14),
		"al": Vector3(0.20, 0.0, -0.30), "fl": 0.60,
		"twist": -0.15, "lean": -0.06, "roll": 0.0,
		"ll": 0.50, "sl": -0.66, "lr": -0.28, "sr": -0.44,
		"rx": 0.0, "ftl": 0.0, "ftr": -0.26, "hx": -0.08,
	}, "in"],
	[0.348, {
		# 命中（p=0.348 = ATTACK_HIT_DELAY 0.16s / ATTACK_DUR 0.46s）：腰向左拧、上身前压、前膝沉，右手劈到身前下方（刀尖朝前下、刀身侧着），左臂甩到身后配重
		"rgrip": Vector3(0.04, 0.16, -0.40), "rtip": Vector3(0.02, -0.76, -0.65), "rflat": Vector3(0.95, -0.06, 0.26),
		"al": Vector3(-0.55, 0.0, -0.30), "fl": 0.45,
		"twist": 0.36, "lean": -0.30, "roll": -0.03,
		"ll": 0.62, "sl": -0.80, "lr": -0.20, "sr": -0.36,
		"rx": -0.035, "ftl": 0.0, "ftr": -0.28, "hx": -0.10,
	}, "in"],
	[0.47, {
		# 咬住：刀顺势再往下压一点、停一拍
		"rgrip": Vector3(-0.02, 0.10, -0.37), "rtip": Vector3(-0.05, -0.85, -0.52), "rflat": Vector3(0.95, -0.08, 0.26),
		"al": Vector3(-0.62, 0.0, -0.28), "fl": 0.35,
		"twist": 0.44, "lean": -0.34, "roll": -0.03,
		"ll": 0.64, "sl": -0.82, "lr": -0.19, "sr": -0.35,
		"rx": -0.04, "ftl": 0.0, "ftr": -0.30, "hx": -0.10,
	}, "out"],
	[0.72, {
		# 起势收回（半路）
		"rgrip": Vector3(0.12, 0.26, -0.30), "rtip": Vector3(0.18, -0.35, -0.92), "rflat": Vector3(0.88, 0.06, 0.42),
		"al": Vector3(0.10, 0.0, -0.30), "fl": 0.60,
		"twist": 0.18, "lean": -0.20, "roll": 0.0,
		"ll": 0.56, "sl": -0.72, "lr": -0.22, "sr": -0.38,
		"rx": -0.02, "ftl": 0.0, "ftr": -0.24, "hx": -0.05,
	}, "s"],
	[1.00, SLASH_READY, "s"],
]

# ———— 单手挥砍变体 B：右后拉 → 左前横扫（刀面近水平，俯视角能看到整条刀横扫过去）————
const SLASH_SWEEP := [
	[0.00, SLASH_READY, "s"],
	[0.17, {
		# 右后拉刀：身子右拧、刀拉到右腰后侧、刀尖朝右后，刀面近水平
		"rgrip": Vector3(0.40, 0.34, 0.12), "rtip": Vector3(0.60, -0.06, 0.80), "rflat": Vector3(0.20, 0.88, 0.42),
		"al": Vector3(0.70, 0.0, -0.32), "fl": 0.90,
		"twist": -0.48, "lean": 0.04, "roll": 0.03,
		"ll": 0.38, "sl": -0.54, "lr": -0.32, "sr": -0.50,
		"rx": 0.03, "ftl": 0.0, "ftr": -0.28, "hx": -0.06,
	}, "out"],
	[0.25, {
		# 蓄住：再往后拉一点停住
		"rgrip": Vector3(0.44, 0.36, 0.16), "rtip": Vector3(0.54, -0.06, 0.84), "rflat": Vector3(0.18, 0.88, 0.44),
		"al": Vector3(0.74, 0.0, -0.33), "fl": 0.95,
		"twist": -0.56, "lean": 0.07, "roll": 0.035,
		"ll": 0.36, "sl": -0.52, "lr": -0.33, "sr": -0.51,
		"rx": 0.04, "ftl": 0.0, "ftr": -0.30, "hx": -0.06,
	}, "s"],
	[0.305, {
		# 中段：腰回正、刀从右往身前扫过来，刀尖朝前
		"rgrip": Vector3(0.26, 0.30, -0.22), "rtip": Vector3(0.12, -0.04, -0.99), "rflat": Vector3(0.12, 0.90, 0.30),
		"al": Vector3(0.15, 0.0, -0.30), "fl": 0.60,
		"twist": -0.06, "lean": -0.10, "roll": 0.0,
		"ll": 0.50, "sl": -0.66, "lr": -0.28, "sr": -0.44,
		"rx": 0.0, "ftl": 0.0, "ftr": -0.26, "hx": -0.08,
	}, "in"],
	[0.348, {
		# 命中：刀扫到左前方，腰左拧、上身前压
		"rgrip": Vector3(-0.10, 0.26, -0.36), "rtip": Vector3(-0.80, -0.12, -0.58), "rflat": Vector3(0.06, 0.92, 0.34),
		"al": Vector3(-0.50, 0.0, -0.30), "fl": 0.45,
		"twist": 0.50, "lean": -0.26, "roll": -0.03,
		"ll": 0.62, "sl": -0.80, "lr": -0.20, "sr": -0.36,
		"rx": -0.035, "ftl": 0.0, "ftr": -0.28, "hx": -0.10,
	}, "in"],
	[0.47, {
		# 咬住：再往左带一点
		"rgrip": Vector3(-0.14, 0.22, -0.30), "rtip": Vector3(-0.90, -0.10, -0.40), "rflat": Vector3(0.06, 0.92, 0.34),
		"al": Vector3(-0.60, 0.0, -0.28), "fl": 0.35,
		"twist": 0.60, "lean": -0.29, "roll": -0.03,
		"ll": 0.64, "sl": -0.82, "lr": -0.19, "sr": -0.35,
		"rx": -0.04, "ftl": 0.0, "ftr": -0.30, "hx": -0.10,
	}, "out"],
	[0.72, {
		"rgrip": Vector3(0.10, 0.26, -0.28), "rtip": Vector3(0.22, -0.28, -0.93), "rflat": Vector3(0.85, 0.25, 0.35),
		"al": Vector3(0.10, 0.0, -0.30), "fl": 0.60,
		"twist": 0.16, "lean": -0.18, "roll": 0.0,
		"ll": 0.56, "sl": -0.72, "lr": -0.22, "sr": -0.38,
		"rx": -0.02, "ftl": 0.0, "ftr": -0.24, "hx": -0.05,
	}, "s"],
	[1.00, SLASH_READY, "s"],
]

# ———— 单手挥砍变体 C：从左肩上方起手 → 斜劈到右下（反斜劈）————
const SLASH_BACK := [
	[0.00, SLASH_READY, "s"],
	[0.17, {
		# 左肩外侧上方起手（v0.86.4）：右手越过胸口但伸到左肩外（x=-0.20），刀尖朝左前上方甩出去、刀面朝上——旧版拳头缩在脖子前 (x=-0.08,z=-0.10) 刀尖又朝后，俯视像反手把刀往自己身上插
		"rgrip": Vector3(-0.20, 0.62, -0.16), "rtip": Vector3(-0.62, 0.72, -0.30), "rflat": Vector3(0.65, 0.70, 0.31),
		"al": Vector3(-0.30, 0.0, -0.40), "fl": 1.00,
		"twist": 0.34, "lean": 0.06, "roll": -0.03,
		"ll": 0.40, "sl": -0.54, "lr": -0.30, "sr": -0.48,
		"rx": -0.03, "ftl": 0.0, "ftr": -0.24, "hx": -0.04,
	}, "out"],
	[0.25, {
		# 蓄住：手再往左肩外送一点、刀尖再立高一点，身子再左拧一点
		"rgrip": Vector3(-0.22, 0.66, -0.18), "rtip": Vector3(-0.64, 0.74, -0.24), "rflat": Vector3(0.68, 0.68, 0.25),
		"al": Vector3(-0.34, 0.0, -0.42), "fl": 1.05,
		"twist": 0.40, "lean": 0.09, "roll": -0.035,
		"ll": 0.38, "sl": -0.52, "lr": -0.31, "sr": -0.49,
		"rx": -0.035, "ftl": 0.0, "ftr": -0.26, "hx": -0.04,
	}, "s"],
	[0.305, {
		# 中段：腰回扫、刀从左上往身前右下方砍下去
		"rgrip": Vector3(0.10, 0.40, -0.30), "rtip": Vector3(0.14, -0.20, -0.97), "rflat": Vector3(0.95, 0.02, 0.20),
		"al": Vector3(0.10, 0.0, -0.30), "fl": 0.60,
		"twist": 0.05, "lean": -0.10, "roll": 0.0,
		"ll": 0.50, "sl": -0.66, "lr": -0.28, "sr": -0.44,
		"rx": 0.01, "ftl": 0.0, "ftr": -0.26, "hx": -0.08,
	}, "in"],
	[0.348, {
		# 命中：劈到右前下方，腰右拧、上身前压
		"rgrip": Vector3(0.26, 0.16, -0.36), "rtip": Vector3(0.52, -0.68, -0.52), "rflat": Vector3(0.92, -0.04, 0.28),
		"al": Vector3(0.40, 0.0, -0.20), "fl": 0.35,
		"twist": -0.32, "lean": -0.30, "roll": 0.03,
		"ll": 0.60, "sl": -0.78, "lr": -0.20, "sr": -0.36,
		"rx": 0.03, "ftl": 0.0, "ftr": -0.28, "hx": -0.10,
	}, "in"],
	[0.47, {
		# 咬住
		"rgrip": Vector3(0.30, 0.10, -0.32), "rtip": Vector3(0.56, -0.76, -0.40), "rflat": Vector3(0.92, -0.05, 0.28),
		"al": Vector3(0.46, 0.0, -0.18), "fl": 0.30,
		"twist": -0.38, "lean": -0.34, "roll": 0.03,
		"ll": 0.62, "sl": -0.80, "lr": -0.19, "sr": -0.35,
		"rx": 0.035, "ftl": 0.0, "ftr": -0.30, "hx": -0.10,
	}, "out"],
	[0.72, {
		"rgrip": Vector3(0.16, 0.24, -0.30), "rtip": Vector3(0.24, -0.32, -0.91), "rflat": Vector3(0.92, 0.05, 0.30),
		"al": Vector3(0.12, 0.0, -0.28), "fl": 0.55,
		"twist": -0.12, "lean": -0.20, "roll": 0.0,
		"ll": 0.56, "sl": -0.72, "lr": -0.22, "sr": -0.38,
		"rx": 0.0, "ftl": 0.0, "ftr": -0.24, "hx": -0.05,
	}, "s"],
	[1.00, SLASH_READY, "s"],
]

# ———— 双手挥砍（大砍刀 / 长刀 / 大锤）：双臂握同一把刀的 IK（grip/tip/flat，左手自动贴柄）————
const S2_READY := {
	"grip": Vector3(0.16, 0.20, -0.30), "tip": Vector3(0.22, 0.30, -0.93), "flat": Vector3(0.93, 0.0, 0.25),
	"twist": -0.12, "lean": -0.12, "roll": 0.0,
	"ll": 0.46, "sl": -0.62, "lr": -0.26, "sr": -0.42,
	"rx": 0.0, "ftl": 0.0, "ftr": -0.18, "hx": 0.0,
}
# 双手大砍刀：过头竖劈（重、过顶最高点，砍到身前下方）
const SLASH_2H_CHOP := [
	[0.00, S2_READY, "s"],
	[0.16, {
		"grip": Vector3(0.24, 0.52, 0.06), "tip": Vector3(0.28, 0.82, 0.30), "flat": Vector3(0.95, 0.0, 0.25),
		"twist": -0.36, "lean": 0.06, "roll": 0.03,
		"ll": 0.36, "sl": -0.52, "lr": -0.34, "sr": -0.52,
		"rx": 0.03, "ftl": 0.0, "ftr": -0.28, "hx": -0.06,
	}, "out"],
	[0.25, {
		# 蓄住：举到头顶最高
		"grip": Vector3(0.20, 0.70, 0.04), "tip": Vector3(0.14, 0.95, 0.28), "flat": Vector3(0.96, 0.0, 0.25),
		"twist": -0.42, "lean": 0.10, "roll": 0.04,
		"ll": 0.34, "sl": -0.50, "lr": -0.35, "sr": -0.53,
		"rx": 0.04, "ftl": 0.0, "ftr": -0.30, "hx": -0.06,
	}, "s"],
	[0.305, {
		"grip": Vector3(0.14, 0.52, -0.26), "tip": Vector3(0.04, 0.15, -0.98), "flat": Vector3(0.97, 0.05, 0.12),
		"twist": -0.12, "lean": -0.08, "roll": 0.0,
		"ll": 0.50, "sl": -0.66, "lr": -0.28, "sr": -0.44,
		"rx": 0.0, "ftl": 0.0, "ftr": -0.26, "hx": -0.08,
	}, "in"],
	[0.348, {
		"grip": Vector3(0.05, 0.18, -0.40), "tip": Vector3(0.02, -0.76, -0.65), "flat": Vector3(0.95, -0.06, 0.26),
		"twist": 0.30, "lean": -0.30, "roll": -0.03,
		"ll": 0.62, "sl": -0.80, "lr": -0.20, "sr": -0.36,
		"rx": -0.035, "ftl": 0.0, "ftr": -0.28, "hx": -0.10,
	}, "in"],
	[0.47, {
		"grip": Vector3(0.02, 0.12, -0.37), "tip": Vector3(-0.04, -0.85, -0.52), "flat": Vector3(0.95, -0.08, 0.26),
		"twist": 0.38, "lean": -0.34, "roll": -0.03,
		"ll": 0.64, "sl": -0.82, "lr": -0.19, "sr": -0.35,
		"rx": -0.04, "ftl": 0.0, "ftr": -0.30, "hx": -0.10,
	}, "out"],
	[0.72, {
		"grip": Vector3(0.14, 0.24, -0.30), "tip": Vector3(0.18, -0.28, -0.94), "flat": Vector3(0.90, 0.0, 0.40),
		"twist": 0.12, "lean": -0.20, "roll": 0.0,
		"ll": 0.56, "sl": -0.72, "lr": -0.22, "sr": -0.38,
		"rx": -0.02, "ftl": 0.0, "ftr": -0.24, "hx": -0.05,
	}, "s"],
	[1.00, S2_READY, "s"],
]
# 双手长刀：右后蓄力 → 大横扫到左前（刀面近水平，扫幅最大）
const SLASH_2H_LONG := [
	[0.00, S2_READY, "s"],
	[0.17, {
		"grip": Vector3(0.30, 0.34, 0.10), "tip": Vector3(0.60, 0.05, 0.80), "flat": Vector3(0.30, 0.86, 0.32),
		"twist": -0.52, "lean": 0.04, "roll": 0.03,
		"ll": 0.38, "sl": -0.54, "lr": -0.32, "sr": -0.50,
		"rx": 0.03, "ftl": 0.0, "ftr": -0.28, "hx": -0.06,
	}, "out"],
	[0.25, {
		"grip": Vector3(0.32, 0.36, 0.14), "tip": Vector3(0.54, 0.05, 0.84), "flat": Vector3(0.28, 0.86, 0.34),
		"twist": -0.60, "lean": 0.07, "roll": 0.035,
		"ll": 0.36, "sl": -0.52, "lr": -0.33, "sr": -0.51,
		"rx": 0.04, "ftl": 0.0, "ftr": -0.30, "hx": -0.06,
	}, "s"],
	[0.305, {
		"grip": Vector3(0.18, 0.30, -0.22), "tip": Vector3(0.10, 0.02, -0.99), "flat": Vector3(0.10, 0.92, 0.25),
		"twist": -0.10, "lean": -0.06, "roll": 0.0,
		"ll": 0.50, "sl": -0.66, "lr": -0.28, "sr": -0.44,
		"rx": 0.0, "ftl": 0.0, "ftr": -0.26, "hx": -0.08,
	}, "in"],
	[0.348, {
		"grip": Vector3(-0.09, 0.24, -0.34), "tip": Vector3(-0.78, -0.05, -0.62), "flat": Vector3(0.05, 0.92, 0.30),
		"twist": 0.50, "lean": -0.22, "roll": -0.03,
		"ll": 0.62, "sl": -0.80, "lr": -0.20, "sr": -0.36,
		"rx": -0.035, "ftl": 0.0, "ftr": -0.28, "hx": -0.10,
	}, "in"],
	[0.47, {
		"grip": Vector3(-0.13, 0.22, -0.30), "tip": Vector3(-0.90, -0.05, -0.42), "flat": Vector3(0.05, 0.92, 0.30),
		"twist": 0.60, "lean": -0.26, "roll": -0.03,
		"ll": 0.64, "sl": -0.82, "lr": -0.19, "sr": -0.35,
		"rx": -0.04, "ftl": 0.0, "ftr": -0.30, "hx": -0.10,
	}, "out"],
	[0.72, {
		"grip": Vector3(0.08, 0.24, -0.28), "tip": Vector3(0.20, 0.15, -0.96), "flat": Vector3(0.60, 0.50, 0.40),
		"twist": 0.16, "lean": -0.18, "roll": 0.0,
		"ll": 0.56, "sl": -0.72, "lr": -0.22, "sr": -0.38,
		"rx": -0.02, "ftl": 0.0, "ftr": -0.24, "hx": -0.05,
	}, "s"],
	[1.00, S2_READY, "s"],
]
# 双手大锤：举过头顶 → 狠狠砸到身前地面（身子大幅前压、双膝下沉）
const SLASH_2H_HAMMER := [
	[0.00, S2_READY, "s"],
	[0.17, {
		"grip": Vector3(0.20, 0.64, 0.08), "tip": Vector3(0.16, 0.94, 0.30), "flat": Vector3(0.95, 0.0, 0.25),
		"twist": -0.28, "lean": 0.10, "roll": 0.03,
		"ll": 0.34, "sl": -0.50, "lr": -0.36, "sr": -0.54,
		"rx": 0.03, "ftl": 0.0, "ftr": -0.30, "hx": -0.08,
	}, "out"],
	[0.28, {
		# 举到最高蓄住
		"grip": Vector3(0.16, 0.74, 0.10), "tip": Vector3(0.10, 0.97, 0.24), "flat": Vector3(0.96, 0.0, 0.25),
		"twist": -0.36, "lean": 0.14, "roll": 0.04,
		"ll": 0.32, "sl": -0.48, "lr": -0.37, "sr": -0.55,
		"rx": 0.04, "ftl": 0.0, "ftr": -0.32, "hx": -0.10,
	}, "s"],
	[0.305, {
		"grip": Vector3(0.10, 0.52, -0.26), "tip": Vector3(0.02, 0.18, -0.98), "flat": Vector3(0.97, 0.03, 0.15),
		"twist": -0.10, "lean": -0.10, "roll": 0.0,
		"ll": 0.52, "sl": -0.70, "lr": -0.28, "sr": -0.46,
		"rx": 0.0, "ftl": 0.0, "ftr": -0.28, "hx": -0.12,
	}, "in"],
	[0.348, {
		# 命中：砸到身前地面
		"grip": Vector3(0.06, 0.12, -0.40), "tip": Vector3(0.0, -0.86, -0.50), "flat": Vector3(0.96, -0.05, 0.25),
		"twist": 0.16, "lean": -0.42, "roll": -0.02,
		"ll": 0.66, "sl": -0.88, "lr": -0.24, "sr": -0.42,
		"rx": -0.04, "ftl": 0.0, "ftr": -0.32, "hx": -0.14,
	}, "in"],
	[0.47, {
		"grip": Vector3(0.04, 0.07, -0.38), "tip": Vector3(0.0, -0.93, -0.36), "flat": Vector3(0.96, -0.06, 0.25),
		"twist": 0.20, "lean": -0.45, "roll": -0.02,
		"ll": 0.68, "sl": -0.90, "lr": -0.23, "sr": -0.41,
		"rx": -0.045, "ftl": 0.0, "ftr": -0.34, "hx": -0.14,
	}, "out"],
	[0.72, {
		"grip": Vector3(0.14, 0.22, -0.30), "tip": Vector3(0.18, -0.25, -0.95), "flat": Vector3(0.90, 0.0, 0.40),
		"twist": 0.08, "lean": -0.22, "roll": 0.0,
		"ll": 0.56, "sl": -0.72, "lr": -0.22, "sr": -0.38,
		"rx": -0.02, "ftl": 0.0, "ftr": -0.24, "hx": -0.06,
	}, "s"],
	[1.00, S2_READY, "s"],
]

# 连击顺序：三套单手 → 三套双手（大砍刀/长刀/大锤）；1.6s 不出手则从第一套重新开始
const SLASH_SETS := [SLASH_KEYS, SLASH_SWEEP, SLASH_BACK, SLASH_2H_CHOP, SLASH_2H_LONG, SLASH_2H_HAMMER]
const SLASH_KINDS := ["V", "L", "R", "V", "L", "V"]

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
# 右腿 2-bone 解析 IK（在 root_visual/Visual 局部系内）：给定脚踝目标点，反解大腿基矩阵与小腿弯曲角
func _leg_ik_to(leg: Node3D, shin: Node3D, t_vis: Vector3, w: float) -> void:
	var l1 := 0.40
	var l2 := 0.405
	var h: Vector3 = leg.position
	var dvec := t_vis - h
	var dist := clampf(dvec.length(), 0.15, l1 + l2 - 0.005)
	if dvec.length() < 0.001:
		return
	var dir := dvec.normalized()
	var alpha := acos(clampf((l1 * l1 + l2 * l2 - dist * dist) / (2.0 * l1 * l2), -1.0, 1.0))
	var beta := PI - alpha
	var pole := Vector3(0.28, 0.05, -1.0)
	var pp: Vector3 = (pole - dir * pole.dot(dir)).normalized()
	var gamma := acos(clampf((l1 * l1 + dist * dist - l2 * l2) / (2.0 * l1 * dist), -1.0, 1.0))
	var tdir: Vector3 = (dir * cos(gamma) + pp * sin(gamma)).normalized()
	var ya := -tdir
	var za: Vector3 = (dir - ya * dir.dot(ya)).normalized()
	var xa: Vector3 = ya.cross(za)
	var b_goal := Basis(xa, ya, za).orthonormalized()
	var q_cur := leg.basis.get_rotation_quaternion()
	leg.basis = Basis(q_cur.slerp(b_goal.get_rotation_quaternion(), w).normalized())
	shin.rotation.x = lerpf(shin.rotation.x, -beta, w)

# 工兵铲「挖掘」专用姿态：右手插铲/压柄，右脚踩铲肩踏板（fw=1 时脚踝锁在踏板上方随铲运动）后撬起
# 工兵铲扬土瞬间：从铲头装载位置向角色右侧（Model +X）斜上方抛出一串泥土碎块弧线
func _emit_shovel_toss_fx() -> void:
	if weapon == null:
		return
	var fx_par := get_parent() as Node3D
	if fx_par == null:
		return
	weapon.force_update_transform()
	var blade_w := weapon.to_global(Vector3(0.0, -0.46, 0.0))
	var gb := global_transform.basis
	var side_dir := (gb.x * 0.88 - gb.z * 0.16 + Vector3(0.0, 0.38, 0.0)).normalized()
	FX3D.burst(fx_par, blade_w, Color(0.46, 0.35, 0.21), 30, 5.2, 0.06, 0.75, -9.8, side_dir, 26.0)
	FX3D.burst(fx_par, blade_w, Color(0.33, 0.26, 0.17), 16, 3.8, 0.042, 0.6, -10.5, side_dir, 34.0)

func _apply_shovel_dig_pose(ps: Dictionary, two_w: float) -> void:
	var bw := clampf(two_w, 0.0, 1.0)
	var ground_node := root_visual.get_parent() as Node3D
	torso.rotation = Vector3(lerpf(-IDLE_LEAN, float(ps["lean"]), bw) - hunch, float(ps["twist"]) * bw, float(ps["roll"]) * bw)
	pelvis.rotation = Vector3(0.0, float(ps["twist"]) * 0.25 * bw, 0.0)
	root_visual.position.x = 0.0
	root_visual.position.z = 0.0
	# 支撑左腿（外侧微张 -0.20）按欧拉角摆位，并用左腿踝高反解髋部垂直落差，保证左脚始终平踩地面
	var ll: float = lerpf(IDLE_HIP_L, float(ps["ll"]), bw)
	var sl: float = lerpf(-IDLE_KNEE_L, float(ps["sl"]), bw)
	leg_l.rotation = Vector3(ll, 0.0, -0.10 * bw)
	shin_l.rotation.x = sl
	var la_loc: Vector3 = leg_l.basis * Vector3(0.0, -0.40, 0.0) + (leg_l.basis * shin_l.basis) * Vector3(0.0, -0.405, 0.0)
	root_visual.position.y = (-la_loc.y - 0.828) * bw
	foot_l.rotation = Vector3(-(leg_l.rotation.x + shin_l.rotation.x), 0.0, -leg_l.rotation.z)
	torso.force_update_transform()
	# 手与铲方向：由地面系折算到 torso 局部系复用单手采集 IK（刃口在 weapon 局部 -Y，by=-tip）
	var xf_t_inv := torso.global_transform.affine_inverse()
	var gb := ground_node.global_transform.basis
	var gt := ground_node.global_transform
	var g_t: Vector3 = xf_t_inv * (gt * (ps["grip"] as Vector3))
	var tip_t: Vector3 = (xf_t_inv.basis * (gb * (ps["tip"] as Vector3))).normalized()
	var edge_t: Vector3 = (xf_t_inv.basis * (gb * (ps["edge"] as Vector3))).normalized()
	var ps_t := ps.duplicate()
	ps_t["grip"] = g_t
	ps_t["tip"] = tip_t
	ps_t["edge"] = edge_t
	_apply_gather_ik(ps_t, bw)
	var lgt: Vector3 = ps["lgrip"]
	var rl2 := _arm_ik_exact(arm_l.position, lgt, -1.0)
	arm_l.basis = Basis(Quaternion.from_euler(POSE_IDLE["al"]).slerp(Quaternion(rl2[0] as Basis), bw))
	fore_l.rotation.x = lerpf(float(POSE_IDLE["fl"]), float(rl2[1]), bw)
	head.rotation.x = -float(ps["lean"]) * 0.35 * bw + float(ps["hx"]) * bw
	head.rotation.y = -float(ps["twist"]) * 0.55 * bw
	# 右脚：在「地面宽V站姿踝点」与「铲肩踏板上方踝点」之间按 fw 插值，跨步段加 0.24m 抬脚弧线
	var fw := float(ps.get("fw", 0.0)) * bw
	var lr: float = lerpf(IDLE_HIP_R, float(ps["lr"]), bw)
	var sr: float = lerpf(-IDLE_KNEE_R, float(ps["sr"]), bw)
	var br_e := Basis.from_euler(Vector3(lr, 0.0, 0.20 * bw))
	var sr_e := Basis.from_euler(Vector3(sr, 0.0, 0.0))
	var rest_ankle: Vector3 = leg_r.position + br_e * Vector3(0.0, -0.40, 0.0) + (br_e * sr_e) * Vector3(0.0, -0.405, 0.0)
	rest_ankle.y = 0.072 - root_visual.position.y
	var t_vis := rest_ankle
	if weapon != null and fw > 0.001:
		weapon.force_update_transform()
		var step_w: Vector3 = weapon.to_global(Vector3(0.0, -0.32, 0.06))
		var step_ground: Vector3 = ground_node.global_transform.affine_inverse() * step_w
		# 踝关节在鞋底上方约 0.075m，再加 0.006m 让鞋底落在踏板上
		var tread_ankle: Vector3 = Vector3(step_ground.x, step_ground.y + 0.081, step_ground.z) - Vector3(0.0, root_visual.position.y, 0.0)
		var arc_h := sin(PI * clampf(fw, 0.0, 1.0)) * 0.24
		t_vis = rest_ankle.lerp(tread_ankle, fw) + Vector3(0.0, arc_h, 0.0)
	_leg_ik_to(leg_r, shin_r, t_vis, bw)
	var b_lr := leg_r.basis * shin_r.basis
	foot_r.basis = b_lr.inverse() * Basis(Vector3(1.0, 0.0, 0.0), -0.14 * fw * bw)

func _apply_action_pose(ps: Dictionary, two_w: float = 0.0) -> void:
	var bw := clampf(two_w, 0.0, 1.0)
	var ll: float = lerpf(IDLE_HIP_L, float(ps["ll"]), bw)
	var sl: float = lerpf(-IDLE_KNEE_L, float(ps["sl"]), bw)
	var lr: float = lerpf(IDLE_HIP_R, float(ps["lr"]), bw)
	var sr: float = lerpf(-IDLE_KNEE_R, float(ps["sr"]), bw)
	if ps.has("edge"):
		# LDoE 口径：右手单手抡工具，左手按 lgrip 护在身体前左侧微屈平衡
		_apply_gather_ik(ps, two_w)
		var lgt: Vector3 = (ps["lgrip"] as Vector3) if ps.has("lgrip") else Vector3(-0.26, 0.16, -0.28)
		var rl2 := _arm_ik_exact(arm_l.position, lgt, -1.0)
		var ql_idle2 := Quaternion.from_euler(POSE_IDLE["al"])
		arm_l.basis = Basis(ql_idle2.slerp(Quaternion(rl2[0] as Basis), bw))
		fore_l.rotation.x = lerpf(float(POSE_IDLE["fl"]), float(rl2[1]), bw)
	elif ps.has("grip"):
		_apply_twohand(ps, two_w)
	elif ps.has("rgrip"):
		# 右手单手 IK（战斗挥砍）：只给右手握点 + 刀尖朝向 + 刀面法线，左臂仍按欧拉角摆
		_apply_right_hand_ik(ps, two_w, "rgrip", "rtip", "rflat")
		var ql_idle := Quaternion.from_euler(POSE_IDLE["al"])
		arm_l.basis = Basis(ql_idle.slerp(Quaternion.from_euler(ps["al"]), bw))
		fore_l.rotation.x = lerpf(float(POSE_IDLE["fl"]), float(ps["fl"]), bw)
	else:
		arm_r.rotation = ps["ar"]
		fore_r.rotation.x = ps["fr"]
		arm_l.rotation = ps["al"]
		fore_l.rotation.x = ps["fl"]
		if weapon != null:
			weapon.rotation = ps["wp"]
	torso.rotation = Vector3(lerpf(-IDLE_LEAN, float(ps["lean"]), bw) - hunch, float(ps["twist"]) * bw, float(ps["roll"]) * bw)
	leg_l.rotation.x = ll
	leg_r.rotation.x = lr
	shin_l.rotation.x = sl
	shin_r.rotation.x = sr
	if ps.has("edge"):
		# LDoE 宽八字 V 字站：双腿左右外展 ±0.22rad（脚距约 0.58m），脚心反向补偿保持脚掌平踩地面
		leg_l.rotation.z = -0.22 * bw
		leg_r.rotation.z = 0.22 * bw
		pelvis.rotation = Vector3(0.0, float(ps["twist"]) * 0.25 * bw, 0.0)
	else:
		leg_l.rotation.z = 0.0
		leg_r.rotation.z = 0.0
	root_visual.position.z = 0.0
	root_visual.position.x = 0.0
	if foot_l != null:
		foot_l.rotation = Vector3(-(leg_l.rotation.x + shin_l.rotation.x), 0.0, -leg_l.rotation.z + float(ps["ftl"]) * bw * 0.0)
		foot_r.rotation = Vector3(-(leg_r.rotation.x + shin_r.rotation.x), 0.0, -leg_r.rotation.z)
	# 按真实骨骼基向量求脚踝相对 root_visual 的精确垂直落差，自动反解髋高让双脚贴地不悬空
	var la_loc: Vector3 = leg_l.basis * Vector3(0.0, -0.42, 0.0) + (leg_l.basis * shin_l.basis) * Vector3(0.0, -0.405, 0.0)
	var lb_loc: Vector3 = leg_r.basis * Vector3(0.0, -0.42, 0.0) + (leg_r.basis * shin_r.basis) * Vector3(0.0, -0.405, 0.0)
	root_visual.position.y = (maxf(-la_loc.y, -lb_loc.y) - 0.828) * bw
	head.rotation.x = -float(ps["lean"]) * 0.35 * bw + float(ps["hx"]) * bw
	head.rotation.y = -float(ps["twist"]) * 0.55 * bw

# 双手混合权重：起步一小段从单手待机过渡到双手，收尾前一段再放开，保证 p=0/1 与待机完全一致
# ———— v0.18 踩踏 + 后空翻退两步（KICK: 1.20s）————
# v0.18 三改（用户口径）：不是单腿踢、也不只是双脚平踹——是「双脚并拢跳到对方身上踩住，再借力后空翻」
# 0.00–0.10 并腿下蹲蓄势 → 蹬地起跳
# 0.10–0.23 腾空收膝（双膝抱到身前，跳起来）→ 0.145–0.19 双脚并拢踩下去，踩在对方身上（p≈0.183 命中，人此时在对方上方 ry≈+0.26）
# 0.23–0.32 踩实下压：双膝深屈、上身压下去蓄力（体重压在对方身上），双臂往下/后摆准备借力蹬离
# 0.32–0.74 后空翻：借对方身体一蹬，绕身体重心后仰翻一整圈（rotation.x 0→TAU）+ 腾空弧线，中段双腿并拢抱膝团身
# 0.74–1.00 双脚同时落地深蹲缓冲 + 向后倒两步（右→左各退一步），双臂展开稳住重心，收尾并回站立姿
func _apply_kick_pose(p: float) -> void:
	var ll := 0.035
	var lr := -0.025
	var sl := 0.0
	var sr := 0.0
	var lean := -0.08
	var twist := 0.0
	var roll := 0.0
	var hx := 0.0
	var al := Vector3(0.05, 0.0, -0.10)
	var fl := 0.26
	var ar := Vector3(0.10, 0.0, 0.12)
	var fr := 0.40
	var ry := 0.0
	var toe_l := 0.0
	var toe_r := 0.0
	var splay := 0.0     # 双腿向两侧分开一点（俯视角下两只脚并排踩在对方身上，轮廓能看出是两条腿）
	var spin := 0.0
	var arc := 0.0
	if p < 0.10:
		# 并腿下蹲蓄势（0–0.05）→ 双腿蹬直起跳（0.05–0.10）
		var q1 := smoothstep(0.0, 0.05, p)
		var q2 := smoothstep(0.05, 0.10, p)
		# 蹲
		var c_ll := lerpf(0.035, 0.58, q1)
		var c_lr := lerpf(-0.025, 0.54, q1)
		var c_sl := lerpf(0.0, -0.98, q1)
		var c_sr := lerpf(0.0, -0.94, q1)
		# 蹬
		ll = lerpf(c_ll, -0.18, q2)
		lr = lerpf(c_lr, -0.14, q2)
		sl = lerpf(c_sl, -0.12, q2)
		sr = lerpf(c_sr, -0.14, q2)
		lean = lerpf(lerpf(-0.08, -0.26, q1), -0.06, q2)
		hx = lerpf(0.0, -0.08, q2)
		al = Vector3(lerpf(lerpf(0.05, -0.65, q1), 0.55, q2), 0.0, -0.20)
		fl = lerpf(lerpf(0.26, 0.50, q1), 0.70, q2)
		ar = Vector3(lerpf(lerpf(0.10, -0.45, q1), 0.40, q2), 0.0, 0.22)
		fr = lerpf(lerpf(0.40, 0.55, q1), 0.70, q2)
		ry = lerpf(lerpf(0.0, -0.13, q1), 0.44, q2)
		toe_l = 0.25 * q2
		toe_r = 0.25 * q2
		splay = 0.14 * q1
	elif p < 0.23:
		# 腾空收膝（0.10–0.145）→ 双脚并拢往下踩到对方身上（0.145–0.19，踩中在 0.183）→ 绷住 0.19–0.23
		var q1 := smoothstep(0.10, 0.145, p)
		var q2 := smoothstep(0.145, 0.19, p)
		# 收膝
		var k_ll := lerpf(-0.18, 0.95, q1)
		var k_lr := lerpf(-0.14, 0.90, q1)
		var k_sl := lerpf(-0.12, -1.45, q1)
		var k_sr := lerpf(-0.14, -1.40, q1)
		# 踩下（双脚并拢、膝微屈、脚掌朝下踩实）
		ll = lerpf(k_ll, 0.58, q2)
		lr = lerpf(k_lr, 0.54, q2)
		sl = lerpf(k_sl, -0.78, q2)
		sr = lerpf(k_sr, -0.74, q2)
		lean = lerpf(lerpf(-0.06, -0.16, q1), -0.26, q2)
		hx = lerpf(-0.08, -0.28, q2)
		al = Vector3(lerpf(lerpf(0.55, 0.55, q1), 0.30, q2), 0.0, lerpf(-0.20, -0.72, q2))
		fl = lerpf(lerpf(0.70, 0.90, q1), 0.75, q2)
		ar = Vector3(lerpf(lerpf(0.40, 0.45, q1), 0.26, q2), 0.0, lerpf(0.22, 0.72, q2))
		fr = lerpf(lerpf(0.70, 0.90, q1), 0.78, q2)
		ry = lerpf(lerpf(0.44, 0.80, q1), 0.66, q2)
		toe_l = lerpf(0.25, 0.0, q1)
		toe_r = lerpf(0.25, 0.0, q1)
		splay = lerpf(0.14, 0.26, q1)
	elif p < 0.32:
		# 踩实下压：双膝深屈、上身压下去把体重吃在对方身上，双臂下摆蓄力准备蹬离起翻
		var q := smoothstep(0.23, 0.32, p)
		ll = lerpf(0.58, 0.98, q)
		lr = lerpf(0.54, 0.94, q)
		sl = lerpf(-0.78, -1.68, q)
		sr = lerpf(-0.74, -1.64, q)
		lean = lerpf(-0.26, -0.42, q)
		hx = lerpf(-0.28, -0.30, q)
		al = Vector3(lerpf(0.30, -0.15, q), 0.0, -0.55)
		fl = lerpf(0.75, 0.90, q)
		ar = Vector3(lerpf(0.26, -0.15, q), 0.0, 0.55)
		fr = lerpf(0.78, 0.90, q)
		ry = lerpf(0.66, 0.28, q)
		splay = 0.26
	elif p < 0.74:
		# 后空翻：借力蹬离，绕身体重心后仰翻一整圈，中段双腿并拢抱膝团身，尾段放开准备双脚落地
		var q := (p - 0.32) / 0.42
		var qf := q * q * (3.0 - 2.0 * q)
		var tw := smoothstep(0.0, 0.26, q) * (1.0 - smoothstep(0.80, 1.0, q))
		var land := smoothstep(0.82, 1.0, q)
		# 起翻姿（接踩实）→ 落地姿（双脚并拢伸下去接地面）
		ll = lerpf(0.98, 0.26, land)
		lr = lerpf(0.94, 0.26, land)
		sl = lerpf(-1.68, -0.46, land)
		sr = lerpf(-1.64, -0.46, land)
		lean = lerpf(-0.42, -0.10, land)
		hx = lerpf(-0.30, 0.0, land)
		al = Vector3(lerpf(-0.15, 0.42, land), 0.0, lerpf(-0.55, -0.45, land))
		fl = lerpf(0.90, 1.00, land)
		ar = Vector3(lerpf(-0.15, 0.35, land), 0.0, lerpf(0.55, 0.42, land))
		fr = lerpf(0.90, 0.92, land)
		ll = lerpf(ll, 1.20, tw)
		lr = lerpf(lr, 1.16, tw)
		sl = lerpf(sl, -1.98, tw)
		sr = lerpf(sr, -1.94, tw)
		lean = lerpf(lean, -0.58, tw)
		hx = lerpf(hx, -0.35, tw)
		al = Vector3(lerpf(al.x, 0.88, tw), 0.0, lerpf(al.z, -0.22, tw))
		fl = lerpf(fl, 1.85, tw)
		ar = Vector3(lerpf(ar.x, 0.78, tw), 0.0, lerpf(ar.z, -0.05, tw))
		fr = lerpf(fr, 1.85, tw)
		splay = lerpf(0.26, 0.06, tw)
		spin = TAU * qf
		arc = 0.70 * sin(PI * q)
		ry = 0.28 * (1.0 - q)
	else:
		# 双脚同时落地缓冲 + 向后倒两步（右→左），双臂展开稳住重心
		var q := clampf((p - 0.74) / 0.26, 0.0, 1.0)
		var dip := 1.0 - smoothstep(0.0, 0.24, q)
		var s1 := sin(PI * clampf(q * 2.0 - 0.15, 0.0, 1.0))
		var s2 := sin(PI * clampf(q * 2.0 - 1.15, 0.0, 1.0))
		ll = 0.22 + 0.24 * dip - 0.58 * s2
		sl = -0.46 - 0.34 * dip - 0.80 * s2
		lr = 0.20 + 0.24 * dip - 0.58 * s1
		sr = -0.44 - 0.34 * dip - 0.80 * s1
		ry = -0.06 * dip - 0.05 * (1.0 - q) - 0.02 * (s1 + s2)
		lean = -0.12 + 0.16 * sin(PI * q)
		twist = 0.10 * sin(TAU * q)
		hx = -0.04
		al = Vector3(0.30 + 0.30 * sin(PI * q), 0.0, -0.42)
		fl = 1.00
		ar = Vector3(0.26, 0.0, 0.40)
		fr = 0.92
		splay = 0.08
		var e := smoothstep(0.85, 1.0, q)
		ll = lerpf(ll, 0.035, e)
		sl = lerpf(sl, 0.0, e)
		lr = lerpf(lr, -0.025, e)
		sr = lerpf(sr, 0.0, e)
		ry = lerpf(ry, 0.0, e)
		lean = lerpf(lean, -0.08, e)
		twist = lerpf(twist, 0.0, e)
		hx = lerpf(hx, 0.0, e)
		al = al.lerp(Vector3(0.05, 0.0, -0.10), e)
		fl = lerpf(fl, 0.26, e)
		ar = ar.lerp(Vector3(0.10, 0.0, 0.12), e)
		fr = lerpf(fr, 0.40, e)
	arm_l.position = Vector3(-0.254, 0.446, 0.0)
	arm_r.position = Vector3(0.254, 0.446, 0.0)
	arm_l.rotation = al
	fore_l.rotation.x = fl
	arm_r.rotation = ar
	fore_r.rotation.x = fr
	torso.rotation = Vector3(lean, twist, roll)
	leg_l.rotation = Vector3(ll, 0.0, -splay)
	leg_r.rotation = Vector3(lr, 0.0, splay)
	shin_l.rotation.x = sl
	shin_r.rotation.x = sr
	foot_l.rotation.x = -(ll + sl) + toe_l
	foot_r.rotation.x = -(lr + sr) + toe_r
	head.rotation = Vector3(hx, 0.0, 0.0)
	root_visual.position.x = 0.0
	root_visual.position.y = ry
	root_visual.rotation.z = 0.0
	root_visual.rotation.x = spin
	if spin != 0.0:
		# 绕身体重心（离脚 0.9m）翻，而不是绕脚底翻：补偿平移让躯干中心在原地翻转
		root_visual.position.y += 0.9 * (1.0 - cos(spin)) + arc
		root_visual.position.z = -0.9 * sin(spin)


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

# 右臂单手 IK：按「右手握点 grip + 刀尖朝向 tip + 刀面法线 flat」（torso 局部）反解右臂并把刀身摆到该朝向，和待机姿势按 w 混合
func _apply_right_hand_ik(ps: Dictionary, w: float, gkey: String = "grip", tkey: String = "tip", fkey: String = "flat") -> void:
	var g: Vector3 = ps[gkey]
	var tip: Vector3 = (ps[tkey] as Vector3).normalized()
	var flat: Vector3 = ps[fkey]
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
	if weapon_kind == "torch" and w < 1.0:
		# 明日之后举火把基准：非挥砍部分用举火把的手臂 IK（右肘弯起、拳头举在肩前上方），挥砍首尾自然淡回举着
		var tc: Array = _torch_carry_parts()
		arm_r.basis = Basis(Quaternion(tc[0] as Basis).slerp(Quaternion(br), w)).orthonormalized()
		fore_r.rotation.x = lerpf(float(tc[1]), frr, w)
		if weapon != null:
			weapon.basis = Basis(Quaternion(tc[2] as Basis).slerp(Quaternion(wb), w)).orthonormalized()
		return
	arm_r.basis = Basis(q_idle.slerp(Quaternion(br), w))
	fore_r.rotation.x = lerpf(float(POSE_IDLE["fr"]), frr, w)
	if weapon != null:
		weapon.basis = Basis(Quaternion(Basis.from_euler(Vector3(hold_theta, 0.0, 0.0), EULER_ORDER_ZYX)).slerp(Quaternion(wb), w))


# 工具专用双手采集 IK：按「手到柄头方向 tip + 刃口/镐尖朝向 edge」在躯干局部系构造目标基向量，再折算回 weapon 父节点局部系（防二次旋转）
# 石斧刃口/石镐主尖/柴刀刀尖均在 weapon 局部 -Y、工兵铲宽铲刃也在 -Y；火把为木棒模型粗头（火焰端）同样在局部 -Y
func _arm_ik_exact(shoulder: Vector3, wrist_target: Vector3, side: float) -> Array:
	# 与 _twohand_ik 同构，但第二段用真实腕点长度 0.262（而非含手长的 0.312），保证 weapon 原点精确落在目标握点
	var l1 := 0.27
	var l2 := 0.262
	var to := wrist_target - shoulder
	var dc := clampf(to.length(), absf(l1 - l2) + 0.02, l1 + l2 - 0.003)
	var cf := clampf((dc * dc - l1 * l1 - l2 * l2) / (2.0 * l1 * l2), -1.0, 1.0)
	var fr := acos(cf)
	var v := Vector3(0.0, -(l1 + l2 * cos(fr)), -l2 * sin(fr))
	var vn := v.normalized()
	var w := to.normalized()
	var q0 := Quaternion.IDENTITY
	var axis := vn.cross(w)
	if axis.length() > 1e-6:
		q0 = Quaternion(axis.normalized(), atan2(axis.length(), vn.dot(w)))
	var e0 := q0 * Vector3(0.0, -l1, 0.0)
	var e0p := e0 - w * e0.dot(w)
	var des := Vector3(0.55 * side, -0.75, 0.20)
	var dp := des - w * des.dot(w)
	if dp.length() < 1e-4:
		dp = Vector3(0.0, 0.0, 1.0)
	var psi := atan2(e0p.cross(dp).dot(w), e0p.dot(dp))
	return [Basis(Quaternion(w, psi) * q0), fr]

func _apply_gather_ik(ps: Dictionary, w: float) -> void:
	var g: Vector3 = ps["grip"]
	var tip: Vector3 = (ps["tip"] as Vector3).normalized()
	var edge: Vector3 = (ps["edge"] as Vector3).normalized()
	var rr := _arm_ik_exact(arm_r.position, g, 1.0)
	var br: Basis = rr[0]
	var frr: float = rr[1]
	var q_idle := Quaternion.from_euler(POSE_IDLE["ar"])
	arm_r.basis = Basis(q_idle.slerp(Quaternion(br), w))
	fore_r.rotation.x = lerpf(float(POSE_IDLE["fr"]), frr, w)
	if weapon == null:
		return
	# 先构造躯干局部系下的 weapon 目标基向量
	# 斧/镐/工兵铲/火把棒头均在 weapon 局部 -Y（柄尾/D柄在 +Y），统一取 by = -tip 使棒头/刃口朝 tip 方向外伸
	var by := -tip
	var wb_t: Basis
	if weapon_kind == "shovel":
		var bx_s := (edge - by * edge.dot(by)).normalized()
		wb_t = Basis(bx_s, by, bx_s.cross(by))
	else:
		var bz := edge
		bz = (bz - by * bz.dot(by)).normalized()
		wb_t = Basis(by.cross(bz), by, bz)
	# 折算成 weapon 父节点局部矩阵：weapon 在躯干系朝向 = B_parent_torso * weapon.basis
	var par := weapon.get_parent() as Node3D
	var b_par_t: Basis = (torso.global_transform.basis.inverse() * par.global_transform.basis).orthonormalized()
	var q_target_local: Quaternion = (b_par_t.inverse() * wb_t).get_rotation_quaternion()
	var q_cur_local: Quaternion = weapon.basis.get_rotation_quaternion()
	weapon.basis = Basis(q_cur_local.slerp(q_target_local, w).normalized())

func _apply_gather_twohand(ps: Dictionary, w: float) -> void:
	_apply_gather_ik(ps, w)
	if weapon == null:
		return
	# 用真实更新后的 weapon 世界矩阵取柄上左手点，左手腕点长度同样按 0.262 精确解算，保证左手严丝合缝贴在柄上不悬空
	fore_r.force_update_transform()
	weapon.force_update_transform()
	var xf_w_in_t: Transform3D = torso.global_transform.affine_inverse() * weapon.global_transform
	var off_y := (float(ps.get("loff", -0.08))) if weapon_kind != "machete" else GRIP_L
	var grip_l_t: Vector3 = (xf_w_in_t * Vector3(0.0, off_y, 0.0))
	var rl := _arm_ik_exact(arm_l.position, grip_l_t, -1.0)
	var bl: Basis = rl[0]
	var frl: float = rl[1]
	var wl := 0.0 if weapon_kind == "torch" else w
	var ql_idle := Quaternion.from_euler(POSE_IDLE["al"])
	arm_l.basis = Basis(ql_idle.slerp(Quaternion(bl), wl))
	fore_l.rotation.x = lerpf(float(POSE_IDLE["fl"]), frl, wl)

func _apply_twohand(ps: Dictionary, w: float) -> void:
	_apply_right_hand_ik(ps, w)
	# 左手：贴到刀柄上（按当前实际（混合后）的右臂+刀算握点，再反解左臂）
	var grip_torso := arm_r.position + arm_r.basis * (Vector3(0.0, -0.27, 0.0) + Basis(Vector3(1, 0, 0), fore_r.rotation.x) * (Vector3(0.0, -0.262, 0.0) + weapon.basis * Vector3(0.0, GRIP_L, 0.0)))
	var rl := _twohand_ik(arm_l.position, grip_torso, -1.0)
	var bl: Basis = rl[0]
	var frl: float = rl[1]
	var wl := 0.0 if weapon_kind == "torch" else w
	var ql_idle := Quaternion.from_euler(POSE_IDLE["al"])
	arm_l.basis = Basis(ql_idle.slerp(Quaternion(bl), wl))
	fore_l.rotation.x = lerpf(float(POSE_IDLE["fl"]), frl, wl)

# ———————— v0.34 枪械模型 + 持枪姿势（步枪双手抵肩 / 手枪双手据枪）————————
# 左手辅助握持模型：直接挂在枪上（随枪走，永不脱手/悬浮），左臂 IK 把左前臂末端送到手腕锚点 wrist_anchor
# 枪局部空间手腕锚点常量（左手 IK 目标与桥接管共用，保证严丝合缝）
const SUP_WRIST_RIFLE := Vector3(-0.010, 0.014, -0.226)
const SUP_WRIST_PISTOL := Vector3(-0.066, -0.056, 0.018)

# 步枪：掌心托在护木下方，四指从护木左侧绕上去扣住护木上沿，拇指按在护木右侧
func _build_sup_hand_rifle(parent: Node3D) -> void:
	var sh := _node(parent, Vector3.ZERO)
	var wrist: Vector3 = SUP_WRIST_RIFLE
	var palm := Vector3(0.012, 0.040, -0.235)
	# 腕→掌桥接骨段（左前臂末端正好落在 wrist 上）
	_fseg(sh, wrist, palm, 0.024, 0.028, _skin_col)
	# 掌块（贴在护木底面下方，护木底 y=0.056）
	_cbox(sh, Vector3(0.060, 0.028, 0.080), palm, _skin_col, 0.010, 0.0, 0.85)
	# 四指：从掌左下 → 护木左侧 → 翻过护木上沿
	for i in 4:
		var fz := -0.198 - float(i) * 0.024
		_fseg(sh, Vector3(-0.014, 0.038, fz), Vector3(-0.021, 0.078, fz), 0.0105, 0.0100, _skin_col)
		_fseg(sh, Vector3(-0.021, 0.078, fz), Vector3(0.004, 0.114, fz), 0.0100, 0.0085, _skin_col)
	# 拇指：按在护木右侧/右下侧
	_fseg(sh, Vector3(0.034, 0.034, -0.214), Vector3(0.049, 0.062, -0.232), 0.0115, 0.0100, _skin_col)

# 手枪：左手掌贴在右手手指外侧，四指绕过握把左前方扣住（避开扳机护圈），左拇指前伸贴握把侧
func _build_sup_hand_pistol(parent: Node3D) -> void:
	var sh := _node(parent, Vector3.ZERO)
	var wrist: Vector3 = SUP_WRIST_PISTOL
	var palm := Vector3(-0.044, -0.032, -0.012)
	_fseg(sh, wrist, palm, 0.025, 0.029, _skin_col)
	_cbox(sh, Vector3(0.028, 0.078, 0.062), palm, _skin_col, 0.010, 0.0, 0.85)
	# 四指：从掌内侧绕过握把左前角（y 集中在 -0.052~+0.006，全部在扳机护圈下方）
	for i in 4:
		var fy := -0.052 + float(i) * 0.019
		_fseg(sh, Vector3(-0.032, fy, -0.022), Vector3(-0.008, fy + 0.002, -0.041), 0.0100, 0.0090, _skin_col)
	# 左拇指：沿套筒座左侧前伸
	_fseg(sh, Vector3(-0.042, 0.008, 0.008), Vector3(-0.020, 0.014, -0.026), 0.0110, 0.0095, _skin_col)

const SUP_WRIST_SG := Vector3(-0.010, 0.020, -0.156)
const SG_BOLT_STROKE := 0.065
const _SG_GLB_OFFSET := Vector3(0.0, 0.021, -0.002)

# 土制猎枪：载入美术 GLB（并排双管），把机匣顶上的独立竖枪机柄从 surf 2 拆成可单独移动的节点
func _build_shotgun(parent: Node3D) -> void:
	var ps: PackedScene = load("res://assets/models/homemade_shotgun_v035.glb")
	if ps == null:
		push_error("shotgun GLB missing")
		return
	var glb: Node3D = ps.instantiate()
	glb.position = _SG_GLB_OFFSET
	parent.add_child(glb)
	var mi: MeshInstance3D = null
	for c in glb.get_children():
		if c is MeshInstance3D:
			mi = c
			break
	if mi == null:
		push_error("shotgun mesh missing")
		return
	var mesh := mi.mesh
	var new_mesh := ArrayMesh.new()
	var bolt_arrays_by_mat: Array = []
	var bolt_mat = null
	for surf in range(mesh.get_surface_count()):
		var arr: Array = mesh.surface_get_arrays(surf)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
		var tri_count := idx.size() / 3 if idx.size() > 0 else verts.size() / 3
		var keep_idx := PackedInt32Array()
		var bolt_idx := PackedInt32Array()
		for t in range(tri_count):
			var i0: int = idx[t * 3] if idx.size() > 0 else t * 3
			var i1: int = idx[t * 3 + 1] if idx.size() > 0 else t * 3 + 1
			var i2: int = idx[t * 3 + 2] if idx.size() > 0 else t * 3 + 2
			var is_handle := false
			if surf == 2:
				var c0: Vector3 = (verts[i0] + verts[i1] + verts[i2]) / 3.0
				if c0.y > 0.1175 and absf(c0.x - 0.016) < 0.012 and absf(c0.z - (-0.002)) < 0.015:
					is_handle = true
			if is_handle:
				bolt_idx.append(i0)
				bolt_idx.append(i1)
				bolt_idx.append(i2)
			else:
				keep_idx.append(i0)
				keep_idx.append(i1)
				keep_idx.append(i2)
		if keep_idx.size() > 0:
			var arr2 := arr.duplicate()
			arr2[Mesh.ARRAY_INDEX] = keep_idx
			new_mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr2)
			var mat_keep: Material = mi.get_active_material(surf)
			if mat_keep != null:
				new_mesh.surface_set_material(new_mesh.get_surface_count() - 1, mat_keep)
		if bolt_idx.size() > 0:
			bolt_mat = mi.get_active_material(surf)
			var arr_b := arr.duplicate()
			arr_b[Mesh.ARRAY_INDEX] = bolt_idx
			bolt_arrays_by_mat.append(arr_b)
	mi.mesh = new_mesh

	# 枪机柄独立节点：枢轴放在柄根部，局部 +Z 拉动即沿枪身后拉
	var pivot_glb := Vector3(0.016, 0.118, -0.002)
	_sg_bolt_base = _SG_GLB_OFFSET + pivot_glb
	_sg_bolt_node = Node3D.new()
	_sg_bolt_node.name = "SgBolt"
	_sg_bolt_node.position = _sg_bolt_base
	parent.add_child(_sg_bolt_node)
	var bmi := MeshInstance3D.new()
	bmi.position = -pivot_glb
	bmi.mesh = _build_mesh_from_surfaces(bolt_arrays_by_mat, bolt_mat)
	bmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_sg_bolt_node.add_child(bmi)
	var stem_mi := MeshInstance3D.new()
	var cm_s := CylinderMesh.new()
	cm_s.top_radius = 0.0072
	cm_s.bottom_radius = 0.0068
	cm_s.height = 0.028
	cm_s.radial_segments = 12
	stem_mi.mesh = cm_s
	stem_mi.material_override = _mat(Color(0.46, 0.46, 0.49), 0.35, 0.78)
	stem_mi.position = Vector3(0.0, 0.017, 0.0)
	_sg_bolt_node.add_child(stem_mi)
	var knob_mi := MeshInstance3D.new()
	var sm_k := SphereMesh.new()
	sm_k.radius = 0.014
	sm_k.height = 0.028
	sm_k.radial_segments = 14
	sm_k.rings = 8
	knob_mi.mesh = sm_k
	knob_mi.material_override = _mat(Color(0.58, 0.58, 0.62), 0.28, 0.85)
	knob_mi.position = Vector3(0.0, 0.030, 0.0)
	_sg_bolt_node.add_child(knob_mi)

	_sg_flash = _make_flash(parent, Vector3(0.015, 0.109, -0.585))
	_sg_flash.visible = false
	_sg_bolt_hand = _build_bolt_hand_shotgun(parent)
	_sg_bolt_hand.visible = false

const SG_KNOB_IN_HAND := Vector3(0.036, 0.028, -0.016)
# 过手抓柄球头：掌心贴球头左侧，四指扣过球头顶部弯到右侧，拇指扣前下方；手腕在原点
func _build_bolt_hand_shotgun(parent: Node3D) -> Node3D:
	var bh := _node(parent, Vector3.ZERO)
	_fseg(bh, Vector3.ZERO, Vector3(0.010, 0.010, -0.004), 0.025, 0.027, _skin_col)
	_cbox(bh, Vector3(0.026, 0.058, 0.062), Vector3(0.015, 0.024, -0.016), _skin_col, 0.010, 0.0, 0.85)
	for i in 4:
		var fz := -0.016 - 0.018 + float(i) * 0.0118
		_fseg(bh, Vector3(0.026, 0.042, fz), Vector3(0.042, 0.046, fz), 0.0096, 0.0090, _skin_col)
		_fseg(bh, Vector3(0.042, 0.046, fz), Vector3(0.048, 0.027, fz), 0.0090, 0.0082, _skin_col)
	_fseg(bh, Vector3(0.012, 0.010, 0.008), Vector3(0.032, 0.008, 0.004), 0.0115, 0.0102, _skin_col)
	_fseg(bh, Vector3(0.032, 0.008, 0.004), Vector3(0.046, 0.012, -0.004), 0.0102, 0.0090, _skin_col)
	return bh

func _build_mesh_from_surfaces(arr_list: Array, mat: Material) -> ArrayMesh:
	var am := ArrayMesh.new()
	for a in arr_list:
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
		if mat != null:
			am.surface_set_material(am.get_surface_count() - 1, mat)
	return am

# 猎枪辅助左手（腕部锚点在原点，方便随手腕位置平移：托护木 ↔ 抓枪机柄 ↔ 按装填口都不脱腕）
func _build_sup_hand_shotgun(parent: Node3D) -> Node3D:
	var sh := _node(parent, SUP_WRIST_SG)
	# 相对腕点：木护木底面在 y≈+0.032、左面 x≈-0.005、右面 x≈+0.055
	_fseg(sh, Vector3.ZERO, Vector3(0.012, 0.024, 0.0), 0.024, 0.027, _skin_col)
	_cbox(sh, Vector3(0.056, 0.028, 0.076), Vector3(0.012, 0.022, 0.0), _skin_col, 0.010, 0.0, 0.85)
	for i in 4:
		var fz := -0.026 + float(i) * 0.017
		_fseg(sh, Vector3(-0.012, 0.022, fz), Vector3(-0.012, 0.066, fz), 0.0105, 0.0100, _skin_col)
		_fseg(sh, Vector3(-0.012, 0.066, fz), Vector3(0.018, 0.072, fz), 0.0100, 0.0088, _skin_col)
	_fseg(sh, Vector3(0.034, 0.016, 0.020), Vector3(0.052, 0.050, 0.010), 0.0115, 0.0100, _skin_col)
	return sh

func _gcyl(parent: Node3D, center: Vector3, length: float, radius: float, col: Color, metallic: float = 0.4, rough: float = 0.45) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = radius
	cm.bottom_radius = radius
	cm.height = length
	cm.radial_segments = 12
	cm.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = cm
	mi.material_override = _mat(col, rough, metallic)
	mi.position = center
	mi.rotation.x = PI * 0.5   # 圆柱默认沿 Y，转到沿 Z（枪管方向）
	parent.add_child(mi)
	return mi

func _build_rifle(root: Node3D) -> void:
	var metal := Color(0.20, 0.21, 0.23)
	var dark := Color(0.11, 0.11, 0.12)
	var furn := Color(0.30, 0.31, 0.22)   # 橄榄绿护木/枪托
	var furn_dk := Color(0.22, 0.23, 0.16)
	var body := _node(root, Vector3(0.016, 0.0, -0.020))
	# 握把（穿过拳心指环隧道中心，食指在 y≈0.05、小指 y≈-0.04，底部略向后倾）
	_cbox(body, Vector3(0.036, 0.135, 0.048), Vector3(0.0, -0.024, -0.002), dark, 0.010, 0.1, 0.75, Vector3(-0.14, 0.0, 0.0))
	# 机匣 + 上机匣/防尘盖 + 弹匣（弹匣在右手前方，不插手）
	_cbox(body, Vector3(0.052, 0.072, 0.235), Vector3(0.0, 0.080, -0.030), metal, 0.010, 0.55, 0.42)
	_cbox(body, Vector3(0.044, 0.018, 0.230), Vector3(0.0, 0.124, -0.030), dark, 0.004, 0.6, 0.4)   # 顶部导轨
	_rifle_mag_node = _node(body, Vector3(0.0, 0.035, -0.118))
	_rifle_mag_base = _rifle_mag_node.position
	_cbox(_rifle_mag_node, Vector3(0.034, 0.155, 0.066), Vector3(0.0, -0.053, -0.007), furn_dk, 0.010, 0.2, 0.65, Vector3(-0.28, 0.0, 0.0))  # 弯弹匣
	_cbox(_rifle_mag_node, Vector3(0.036, 0.016, 0.068), Vector3(0.0, -0.127, -0.029), dark, 0.004, 0.3, 0.5, Vector3(-0.28, 0.0, 0.0))     # 弹匣底板
	# 护木（左手托在下方）+ 散热孔细节
	_cbox(body, Vector3(0.050, 0.056, 0.235), Vector3(0.0, 0.084, -0.260), furn, 0.012, 0.05, 0.8)
	for zi in [-0.19, -0.25, -0.31]:
		_cbox(body, Vector3(0.054, 0.016, 0.028), Vector3(0.0, 0.084, zi), dark, 0.003, 0.2, 0.7)
	# 枪管 + 枪口制退器 + 准星
	_gcyl(body, Vector3(0.0, 0.088, -0.435), 0.14, 0.013, metal, 0.65, 0.35)
	_gcyl(body, Vector3(0.0, 0.088, -0.512), 0.036, 0.017, dark, 0.5, 0.4)
	_cbox(body, Vector3(0.016, 0.026, 0.016), Vector3(0.0, 0.120, -0.375), dark, 0.003, 0.5, 0.4)
	# 瞄具（紧凑型光学镜/红点镜筒 + 镜架）
	_cbox(body, Vector3(0.034, 0.024, 0.052), Vector3(0.0, 0.138, -0.010), dark, 0.005, 0.4, 0.5)
	_gcyl(body, Vector3(0.0, 0.158, -0.012), 0.095, 0.020, metal, 0.55, 0.4)
	_gcyl(body, Vector3(0.0, 0.158, -0.061), 0.006, 0.015, Color(0.45, 0.62, 0.58), 0.2, 0.2)
	# 枪托（贴右肩）+ 托腮板 + 橡胶枪托底板
	_cbox(body, Vector3(0.046, 0.092, 0.195), Vector3(0.0, 0.066, 0.190), furn, 0.012, 0.05, 0.8)
	_cbox(body, Vector3(0.048, 0.105, 0.020), Vector3(0.0, 0.062, 0.292), dark, 0.005, 0.1, 0.85)
	# 抛壳窗小块（右侧 +X）
	_rifle_bolt_node = _node(body, Vector3(0.0, 0.090, -0.032))
	_rifle_bolt_base = _rifle_bolt_node.position
	_cbox(_rifle_bolt_node, Vector3(0.006, 0.022, 0.065), Vector3(0.027, 0.0, -0.003), Color(0.32, 0.30, 0.25), 0.002, 0.7, 0.35)
	_cbox(_rifle_bolt_node, Vector3(0.018, 0.015, 0.018), Vector3(0.036, 0.002, 0.008), dark, 0.003, 0.6, 0.35)   # 枪机拉柄
	# 枪口火光（平时隐藏）
	_rifle_flash = _make_flash(body, Vector3(0.0, 0.088, -0.575))

func _build_pistol(root: Node3D) -> void:
	var metal := Color(0.20, 0.21, 0.23)
	var dark := Color(0.11, 0.11, 0.12)
	var poly := Color(0.24, 0.23, 0.20)   # 深色聚合物套筒座
	var body := _node(root, Vector3(0.016, 0.0, -0.020))
	# 握把（食指 y=+0.05 在扳机护圈处，四指沿握把向下包握）
	_cbox(body, Vector3(0.040, 0.142, 0.052), Vector3(0.0, -0.024, -0.002), poly, 0.010, 0.05, 0.8, Vector3(-0.14, 0.0, 0.0))
	_pistol_mag_node = _node(body, Vector3(0.0, -0.024, 0.004))
	_pistol_mag_base = _pistol_mag_node.position
	_cbox(_pistol_mag_node, Vector3(0.032, 0.115, 0.044), Vector3(0.0, -0.006, 0.0), metal, 0.004, 0.4, 0.5)   # 弹匣体（藏在握把内，拔下后露出）
	_cbox(_pistol_mag_node, Vector3(0.046, 0.016, 0.062), Vector3(0.0, -0.069, 0.007), dark, 0.004, 0.1, 0.8, Vector3(-0.14, 0.0, 0.0))
	# 套筒座（frame）+ 套筒（slide）+ 枪口
	_cbox(body, Vector3(0.042, 0.030, 0.165), Vector3(0.0, 0.062, -0.022), poly, 0.007, 0.05, 0.75)
	_pistol_slide_node = _node(body, Vector3(0.0, 0.094, -0.032))
	_pistol_slide_base = _pistol_slide_node.position
	_cbox(_pistol_slide_node, Vector3(0.045, 0.036, 0.190), Vector3(0.0, 0.0, 0.0), metal, 0.008, 0.55, 0.4)
	_gcyl(_pistol_slide_node, Vector3(0.0, 0.0, -0.098), 0.014, 0.012, dark, 0.6, 0.35)
	# 准星/照门 + 防滑纹（随套筒一起前后动）
	_cbox(_pistol_slide_node, Vector3(0.030, 0.011, 0.014), Vector3(0.0, 0.023, 0.080), dark, 0.002, 0.5, 0.4)
	_cbox(_pistol_slide_node, Vector3(0.008, 0.012, 0.012), Vector3(0.0, 0.023, -0.082), dark, 0.002, 0.5, 0.4)
	for zz in [0.052, 0.064, 0.076]:
		_cbox(_pistol_slide_node, Vector3(0.048, 0.022, 0.004), Vector3(0.0, 0.0, zz), dark, 0.001, 0.3, 0.6)
	# 扳机护圈（食指前下方：前竖条 + 底横条）
	_cbox(body, Vector3(0.012, 0.038, 0.010), Vector3(0.0, 0.032, -0.072), poly, 0.003, 0.05, 0.75)
	_cbox(body, Vector3(0.012, 0.010, 0.058), Vector3(0.0, 0.016, -0.044), poly, 0.003, 0.05, 0.75)
	_pistol_flash = _make_flash(body, Vector3(0.0, 0.094, -0.178))

func _make_flash(parent: Node3D, pos: Vector3) -> Node3D:
	var f := _node(parent, pos)
	_cbox(f, Vector3(0.062, 0.062, 0.030), Vector3.ZERO, Color(1.0, 0.62, 0.14), 0.012, 0.0, 0.5, Vector3(0.0, 0.0, PI * 0.25))
	_cbox(f, Vector3(0.032, 0.032, 0.13), Vector3(0.0, 0.0, -0.055), Color(1.0, 0.86, 0.36), 0.008)
	f.visible = false
	return f

# —— 方案 B 新武器装载：保留 GLB 原生材质；工具柄沿 Y 轴、工作头朝 -Y（weapon 局部 -Y = 刀尖挥出方向）——
func _attach_glb_clean(path: String, parent: Node3D, pos: Vector3, rot_deg: Vector3 = Vector3.ZERO) -> Node3D:
	var ps := load(path) as PackedScene
	if ps == null:
		push_error("missing GLB " + path)
		return null
	var inst := ps.instantiate() as Node3D
	parent.add_child(inst)
	inst.position = pos
	inst.rotation_degrees = rot_deg
	return inst

# 火把布缠圆筒（沿 torch/棒身局部 Y 轴）
func _torch_wrap_cyl(parent: Node3D, r_top: float, r_bot: float, h: float, pos: Vector3, col: Color) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = r_top
	cm.bottom_radius = r_bot
	cm.height = h
	cm.radial_segments = 12
	cm.rings = 1
	mi.mesh = cm
	var mat := StandardMaterial3D.new()
	mat.albedo_color = col
	mat.roughness = 0.95
	mi.material_override = mat
	parent.add_child(mi)
	mi.position = pos
	return mi

# 单根火苗锥体：圆锥尖端朝 tip_dir（默认沿 -Y 向外燃烧），使用无光照自发光亮色材质保证日光下也鲜亮
# 紧凑火团块：椭球水滴形圆润火苗（不用长锥尖刺外喷），记录基准缩放供脉动动画
func _torch_flame_blob(parent: Node3D, center: Vector3, radii: Vector3, col: Color, phase: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 12
	sm.rings = 6
	mi.mesh = sm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	mi.material_override = mat
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	mi.position = center
	mi.scale = radii
	_torch_tongues.append({"n": mi, "pos": center, "base_s": radii, "phase": phase})
	return mi

func _build_b_melee_and_uzi() -> void:
	# 刃口统一口径：weapon +Y 顺柄向上、weapon +Z 为劈入/刃口方向、weapon X 为刀面（斧面/铲面）法线，与柴刀一致
	# 撬棍弯钩在 GLB -Z 端 → 转 180° 使弯钩朝 weapon +Z 劈砍侧
	crowbar_node = _node(weapon, Vector3.ZERO)
	_attach_glb_clean("res://assets/models/crowbar_v035.glb", crowbar_node, Vector3(0.0, -0.03, 0.0), Vector3(0.0, 180.0, 0.0))
	# 工兵铲铲宽沿 GLB Z、铲面法线沿 GLB X → 不绕 Y 旋转即让铲面法线对齐 weapon X（侧刃劈入，不拿平铲面拍地）
	shovel_node = _node(weapon, Vector3.ZERO)
	_attach_glb_clean("res://assets/models/entrenching_shovel_v035.glb", shovel_node, Vector3(0.0, -0.03, 0.0), Vector3(0.0, 0.0, 0.0))
	# 石斧斧刃与石镐长尖均在 GLB -Z 端 → 绕 Y 转 180° 对齐 weapon +Z（砍树/碎矿时刃尖朝目标劈入）
	stone_axe_node = _node(weapon, Vector3.ZERO)
	_attach_glb_clean("res://assets/models/stone_axe_v035.glb", stone_axe_node, Vector3(0.0, -0.04, 0.0), Vector3(0.0, 180.0, 0.0))
	stone_pickaxe_node = _node(weapon, Vector3.ZERO)
	_attach_glb_clean("res://assets/models/stone_pickaxe_v035.glb", stone_pickaxe_node, Vector3(0.0, -0.04, 0.0), Vector3(0.0, 180.0, 0.0))
	# 火把（v0.51 重做）：直接用美术木棒模型 wooden_club_v035.glb 当棒身（粗头在 GLB -Y、握把 y≈0 对齐拳心），
	# 与柴刀同一套 weapon -Y=棒头朝外约定——平时斜举、挥砍 slash、采集 chop 火焰都只在棒头外侧，绝不会烧进肚子。
	# 粗头上缠焦油布条，火焰簇生在布缠木棒头尖端之外（torch 局部 y=-0.54 起往 -Y 烧到约 -0.94）
	torch_node = _node(weapon, Vector3.ZERO)
	var club_glb := _attach_glb_clean("res://assets/models/wooden_club_v035.glb", torch_node, Vector3(0.0, -0.02, 0.0), Vector3.ZERO)
	club_glb.scale = Vector3(0.80, 1.0, 0.80)   # 按明日之后直细木杆火把比例略收细棒身
	# 明日之后火把图标同款赭红褐色浸油缠布 + 烧焦布边
	_torch_wrap_cyl(torch_node, 0.060, 0.066, 0.19, Vector3(0.0, -0.44, 0.0), Color(0.43, 0.18, 0.11))       # 红褐缠布主层
	_torch_wrap_cyl(torch_node, 0.064, 0.064, 0.032, Vector3(0.0, -0.355, 0.0), Color(0.53, 0.25, 0.15))     # 下扎布箍
	_torch_wrap_cyl(torch_node, 0.066, 0.064, 0.034, Vector3(0.0, -0.525, 0.0), Color(0.20, 0.11, 0.07))     # 上圈烧焦布边
	var band_a := _torch_wrap_cyl(torch_node, 0.063, 0.063, 0.028, Vector3(0.0, -0.415, 0.0), Color(0.48, 0.21, 0.13))
	band_a.rotation = Vector3(0.12, 0.0, 0.08)
	var band_b := _torch_wrap_cyl(torch_node, 0.065, 0.065, 0.026, Vector3(0.0, -0.478, 0.0), Color(0.36, 0.15, 0.09))
	band_b.rotation = Vector3(-0.10, 0.0, -0.07)
	# 明日之后火团：裹在红褐缠布顶端的紧凑圆润火团；分段叠层让亮黄炽热芯带露在外面（实心球嵌套会被外层挡住）
	_torch_flame_node = _node(torch_node, Vector3(0.0, -0.53, 0.0))
	_torch_tongues.clear()
	# 局部 -Y 为朝棒头外方向：外层领口橙红 → 中段亮黄炽热火芯带（外露）→ 上部鲜橙 → 圆头火苗尖收拢
	_torch_flame_blob(_torch_flame_node, Vector3(0.0, -0.030, 0.0), Vector3(0.088, 0.042, 0.088), Color(1.0, 0.38, 0.04), 0.0)
	_torch_flame_blob(_torch_flame_node, Vector3(0.0, -0.098, 0.0), Vector3(0.081, 0.072, 0.081), Color(1.0, 0.87, 0.30), 1.1)
	_torch_flame_blob(_torch_flame_node, Vector3(0.0, -0.076, 0.0), Vector3(0.066, 0.030, 0.066), Color(1.0, 0.96, 0.62), 2.4)
	_torch_flame_blob(_torch_flame_node, Vector3(0.0, -0.156, 0.0), Vector3(0.063, 0.056, 0.063), Color(1.0, 0.58, 0.09), 3.2)
	_torch_flame_blob(_torch_flame_node, Vector3(0.0, -0.200, 0.0), Vector3(0.036, 0.040, 0.036), Color(1.0, 0.46, 0.06), 4.3)
	_torch_light = OmniLight3D.new()
	_torch_light.light_color = Color(1.0, 0.66, 0.28)
	_torch_light.light_energy = 1.8
	_torch_light.omni_range = 8.5
	_torch_light.omni_attenuation = 1.2
	_torch_light.shadow_enabled = false
	_torch_light.position = Vector3(0.0, -0.62, 0.0)
	torch_node.add_child(_torch_light)

	# 乌兹冲锋枪：GLB 中心轴 x≈+0.017，主握把中心约在 (0.017, -0.03, -0.015)，枪口沿 -Z 在 y≈0.085
	uzi_node = _node(weapon, Vector3.ZERO)
	_attach_glb_clean("res://assets/models/uzi_v035.glb", uzi_node, Vector3(-0.017, 0.032, 0.008), Vector3.ZERO)
	_uzi_flash = _make_flash(uzi_node, Vector3(0.0, 0.122, -0.605))
	_uzi_flash.visible = false
	# UZI 前握把辅助左手（腕点 = SUP_WRIST_UZI，掌心贴前握把左侧、四指扣到上面）
	_uzi_sup_hand = _node(uzi_node, Vector3.ZERO)
	var uw := SUP_WRIST_UZI
	_fseg(_uzi_sup_hand, uw, Vector3(-0.018, 0.016, -0.238), 0.023, 0.027, _skin_col)
	_cbox(_uzi_sup_hand, Vector3(0.050, 0.044, 0.058), Vector3(-0.016, 0.018, -0.240), _skin_col, 0.010, 0.0, 0.85)
	for i in 4:
		var fz := -0.222 - float(i) * 0.015
		_fseg(_uzi_sup_hand, Vector3(-0.012, 0.010, fz), Vector3(0.014, 0.038, fz - 0.004), 0.0095, 0.009, _skin_col)
	_fseg(_uzi_sup_hand, Vector3(-0.020, 0.030, -0.222), Vector3(0.004, 0.054, -0.232), 0.0105, 0.0095, _skin_col)

	_all_tool_nodes = [machete_node, crowbar_node, shovel_node, torch_node, stone_axe_node, stone_pickaxe_node]
	_update_weapon_vis()

const SUP_WRIST_UZI := Vector3(-0.048, 0.006, -0.230)

func _all_weapon_nodes() -> Array:
	return [machete_node, rifle_node, pistol_node, shotgun_node, uzi_node, crowbar_node, shovel_node, torch_node, stone_axe_node, stone_pickaxe_node]

func _update_weapon_vis() -> void:
	for m in _left_palm_meshes:
		if is_instance_valid(m):
			(m as Node3D).visible = not is_gun_equipped()
	var pairs := [
		[machete_node, "machete"], [rifle_node, "rifle"], [pistol_node, "pistol"], [shotgun_node, "shotgun"],
		[uzi_node, "uzi"], [crowbar_node, "crowbar"], [shovel_node, "shovel"], [torch_node, "torch"],
		[stone_axe_node, "stone_axe"], [stone_pickaxe_node, "stone_pickaxe"],
	]
	for pr in pairs:
		if pr[0] != null:
			(pr[0] as Node3D).visible = weapon_kind == pr[1]

static func is_gun_kind(k: String) -> bool:
	return k in GUN_KINDS

static func is_valid_weapon_kind(k: String) -> bool:
	return k in VALID_KINDS

func equip_weapon(kind: String) -> void:
	var k := kind
	if k == "gun":
		k = "rifle"
	if not is_valid_weapon_kind(k):
		k = "machete"
	var prev_k := weapon_kind
	_gs_p = 0.0
	_gs_v = 0.0
	_gs_pt = 0.0
	_gs_pv = 0.0
	cancel_reload()
	cancel_bolt()
	_switch_elapsed = -1.0
	_switch_dip = 0.0
	weapon_kind = k
	if prev_k != k and is_gun_kind(prev_k) and is_gun_kind(k):
		_gun_w = minf(_gun_w, 0.25)
	if not is_gun_kind(k):
		_gun_w = 0.0
	_update_weapon_vis()
	attack_t = -1.0
	chop_loop = false

# 带动画的切换武器：先收枪/收刀 0.20s → 切换模型 → 端出新武器 0.24s；切枪会取消当前换弹
func switch_weapon(kind: String) -> bool:
	var k := kind
	if k == "gun":
		k = "rifle"
	if not is_valid_weapon_kind(k):
		k = "machete"
	if k == weapon_kind and _switch_elapsed < 0.0:
		return false
	if _switch_elapsed >= 0.0 and k == _switch_to:
		return false
	cancel_reload()
	cancel_bolt()
	gun_aim_target = 0.0
	_switch_to = k
	_switch_elapsed = 0.0
	_switch_swapped = false
	_play_sfx("reload_mag", -9.0, 0.72)
	return true

func is_switching() -> bool:
	return _switch_elapsed >= 0.0

func set_gun_aim(on: bool) -> void:
	gun_aim_target = 1.0 if on else 0.0

func is_gun_equipped() -> bool:
	return weapon_kind in GUN_KINDS

func get_mag_capacity(kind: String = "") -> int:
	var k := kind if kind != "" else weapon_kind
	if k == "rifle":
		return RIFLE_MAG_MAX
	if k == "pistol":
		return PISTOL_MAG_MAX
	if k == "shotgun":
		return SHOTGUN_MAG_MAX
	if k == "uzi":
		return UZI_MAG_MAX
	return 0

func get_mag_ammo(kind: String = "") -> int:
	return int(mag_ammo.get(kind if kind != "" else weapon_kind, 0))

func get_reserve_ammo(kind: String = "") -> int:
	return int(reserve_ammo.get("ammo", 0))   # 不分枪型：所有枪都吃同一个弹药池

func is_reloading() -> bool:
	return _reload_t >= 0.0

func reload_progress() -> float:
	return clampf(_reload_t / maxf(_reload_dur, 0.01), 0.0, 1.0) if _reload_t >= 0.0 else 0.0

func get_gun_info() -> Dictionary:
	var k := weapon_kind
	var aim_now := false
	aim_now = _gun_aim > 0.5
	return {
		"kind": k,
		"mag": get_mag_ammo(k),
		"mag_max": get_mag_capacity(k),
		"reserve": get_reserve_ammo(k),
		"reloading": is_reloading(),
		"reload_p": reload_progress(),
		"switching": is_switching(),
		"aim": aim_now or gun_aim_target > 0.5,
		"bolting": is_cycling_bolt(),
		"bolt_p": bolt_progress(),
	}

func start_reload() -> bool:
	if not is_gun_equipped() or _reload_t >= 0.0 or _switch_elapsed >= 0.0:
		return false
	if _bolt_t >= 0.0:
		cancel_bolt()   # 装填可直接取消拉栓中段，继续往装填口补弹
	var mx := get_mag_capacity()
	var cur := get_mag_ammo()
	var res := get_reserve_ammo()
	if cur >= mx:
		return false
	if res <= 0:
		notice.emit("备用弹药不足")
		_play_sfx("dry_fire", -5.0, 1.0)
		return false
	_reload_kind = weapon_kind
	_reload_dur = 2.05 if weapon_kind == "rifle" else (2.35 if weapon_kind == "shotgun" else (1.62 if weapon_kind == "uzi" else 1.45))
	_reload_t = 0.0
	_reload_flags = 0
	_play_sfx("dry_fire", -8.0, 1.2)
	return true

func cancel_reload() -> void:
	if _reload_t >= 0.0:
		_reload_t = -1.0
		_reload_kind = ""
		_reload_flags = 0
		_reset_weapon_mods()

func _reset_weapon_mods() -> void:
	if _rifle_mag_node != null:
		_rifle_mag_node.position = _rifle_mag_base
		_rifle_mag_node.visible = true
	if _rifle_bolt_node != null:
		_rifle_bolt_node.position = _rifle_bolt_base
	if _pistol_mag_node != null:
		_pistol_mag_node.position = _pistol_mag_base
		_pistol_mag_node.visible = true
	if _pistol_slide_node != null:
		_pistol_slide_node.position = _pistol_slide_base
	if _held_rifle_mag != null:
		_held_rifle_mag.visible = false
	if _held_pistol_mag != null:
		_held_pistol_mag.visible = false
		_held_pistol_mag.scale = Vector3.ONE
	if _sg_bolt_node != null and _bolt_t < 0.0:
		_sg_bolt_node.position = _sg_bolt_base

func _play_sfx(res_name: String, vol_db: float = -4.0, pitch: float = 1.0) -> void:
	if _sfx_pool.is_empty():
		for i in 6:
			var ap := AudioStreamPlayer.new()
			add_child(ap)
			_sfx_pool.append(ap)
	var st: AudioStream = load("res://assets/audio/" + res_name + ".wav")
	if st == null:
		return
	var p: AudioStreamPlayer = _sfx_pool[_sfx_idx % _sfx_pool.size()]
	_sfx_idx += 1
	p.stop()
	p.stream = st
	p.volume_db = vol_db
	p.pitch_scale = pitch
	p.play()

func _spawn_dropped_mag() -> void:
	if weapon == null or not is_inside_tree():
		return
	var scene := get_tree().current_scene
	if scene == null:
		return
	# 场上最多留 8 个落地弹匣
	while _dropped_mags.size() >= 8:
		var oldest: Dictionary = _dropped_mags.pop_front()
		if is_instance_valid(oldest["node"]):
			(oldest["node"] as Node3D).queue_free()
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.034, 0.14, 0.062) if _reload_kind == "rifle" else Vector3(0.032, 0.10, 0.044)
	mi.mesh = bm
	mi.material_override = _mat(Color(0.22, 0.23, 0.16) if _reload_kind == "rifle" else Color(0.13, 0.13, 0.14), 0.65, 0.2)
	scene.add_child(mi)
	var mdir := (global_transform.basis * Vector3(0, 0, -1)).normalized()
	var side := Vector3(-mdir.z, 0.0, mdir.x).normalized()
	var start_p := weapon.global_position + Vector3(0.0, -0.10, 0.0) - side * 0.05
	mi.global_position = start_p
	mi.rotation = Vector3(0.4, yaw_rot_safe(), 0.3)
	var vel := side * _gun_rng.randf_range(0.7, 1.1) - mdir * 0.25 + Vector3(0.0, 0.5, 0.0)
	_dropped_mags.append({"node": mi, "vel": vel, "life": 0.0, "grounded": false, "ang": _gun_rng.randf_range(-4.0, 4.0)})

func yaw_rot_safe() -> float:
	return rotation.y if get_parent() == null else get_parent().global_rotation.y

func fire_gun() -> bool:
	if not is_gun_equipped() or _gun_cd > 0.0 or _reload_t >= 0.0 or _switch_elapsed >= 0.0 or _bolt_t >= 0.0:
		return false
	if weapon_kind == "shotgun":
		return _fire_shotgun()
	if get_mag_ammo() <= 0:
		_gun_cd = 0.25
		_play_sfx("dry_fire", -4.0, 1.0)
		return false
	mag_ammo[weapon_kind] = get_mag_ammo() - 1
	var is_r := weapon_kind == "rifle"
	var is_u := weapon_kind == "uzi"
	_gun_cd = 0.095 if is_u else (0.125 if is_r else 0.19)
	if is_u:
		_play_sfx("gunshot_pistol", -5.5, _gun_rng.randf_range(1.28, 1.40))
	else:
		_play_sfx("gunshot_rifle" if is_r else "gunshot_pistol", -3.0 if is_r else -4.5, _gun_rng.randf_range(0.95, 1.06))
	_gun_recoil = minf(1.3, _gun_recoil + (0.42 if is_u else (0.85 if is_r else 1.05)))
	# v0.68 后坐弹簧冲量：步枪后顶 3.2cm/上跳 4.5°、UZI 1.9cm/2.8°（连发弹簧叠着抖）、手枪 2.5cm/5.6°（枪轻、腕上跳大）
	_gs_v += 0.50 if is_u else (0.85 if is_r else 0.66)
	_gs_pv += 0.75 if is_u else (1.25 if is_r else 1.55)
	_gun_flash_t = 0.05
	_gun_kick_roll = _gun_rng.randf_range(-1.0, 1.0)
	# 当前枪口在模型空间的位置与朝向：由右手当前姿态推 weapon 的全局变换
	if weapon == null or not is_inside_tree():
		return true
	var muzzle_local := Vector3(0.016, 0.088, -0.575) if is_r else (Vector3(0.0, 0.122, -0.60) if is_u else Vector3(0.016, 0.094, -0.198))
	var wb := weapon.global_transform.basis.orthonormalized()
	var mw := weapon.global_position + wb * muzzle_local
	var mdir := (-wb.z).normalized()
	# 简单直射命中判定（主角用）：前方约 6° 内、24m 内最近的丧尸受击；弹道线画到命中点或远处
	var end_p := mw + mdir * 22.0
	if kind == "player":
		var best_d := 999.0
		var best_proj := 0.0
		var best_z: Node3D = null
		for z in get_tree().get_nodes_in_group("zombies"):
			if z.get("dead") == true:
				continue
			var chest: Vector3 = z.global_position + Vector3(0.0, 1.12, 0.0)
			var to := chest - mw
			var dist := to.length()
			if dist > 24.0 or dist < 0.2:
				continue
			var proj := to.dot(mdir)
			if proj <= 0.0:
				continue
			var perp := (to - mdir * proj).length()
			if perp < (0.60 if is_u else 0.55) and dist < best_d:
				best_d = dist
				best_proj = proj
				best_z = z
		if best_z != null:
			var hit_pos := mw + mdir * best_d
			end_p = hit_pos
			if best_z.has_method("take_damage"):
				var flat := Vector3(mdir.x, 0.0, mdir.z).normalized()
				# v0.57：把弹道信息交给丧尸做命中分区（爆头/贯穿躯干）
				var gctx: Dictionary = {"weapon": weapon_kind, "origin": mw, "ray_dir": mdir}
				var zg: Dictionary = Gore3D.classify_gun_hit(best_z, mw, mdir, best_proj)
				gctx["zone"] = String(zg["zone"])
				gctx["point"] = zg["point"]
				best_z.take_damage(17.0 if is_u else (28.0 if is_r else 20.0), flat, get_parent(), gctx)
			var scene_h := get_tree().current_scene
			if scene_h is Node3D:
				FX3D.burst(scene_h as Node3D, hit_pos, Color(0.62, 0.14, 0.11), 12, 3.5, 0.055, 0.4, -10.0, mdir, 55.0)
	_spawn_tracer(mw, mdir, (end_p - mw).length())
	var scene := get_tree().current_scene
	if scene is Node3D and _gun_rng.randf() < 0.8:
		FX3D.burst(scene as Node3D, mw, Color(0.38, 0.36, 0.33), 3, 0.9, 0.020, 0.28, 1.0, mdir, 18.0)
	return true


# —— 土制猎枪：单发射击 + 强制拉栓退壳上膛 ——
func is_cycling_bolt() -> bool:
	return _bolt_t >= 0.0

func bolt_progress() -> float:
	return clampf(_bolt_t / maxf(_bolt_dur, 0.01), 0.0, 1.0) if _bolt_t >= 0.0 else 0.0

func cancel_bolt() -> void:
	_bolt_t = -1.0
	_bolt_flags = 0
	if _sg_bolt_node != null:
		_sg_bolt_node.position = _sg_bolt_base

# 拉栓相位：0.16–0.40 后拉到底，0.40–0.47 停住退壳，0.47–0.62 前推复位，之后松手回护木
func _bolt_pull_k(p: float) -> float:
	if p < 0.16:
		return 0.0
	elif p < 0.40:
		return smoothstep(0.16, 0.40, p)
	elif p < 0.47:
		return 1.0
	elif p < 0.62:
		return 1.0 - smoothstep(0.47, 0.62, p)
	return 0.0

func _fire_shotgun() -> bool:
	if get_mag_ammo() <= 0:
		_gun_cd = 0.25
		_play_sfx("dry_fire", -4.0, 1.0)
		return false
	mag_ammo["shotgun"] = get_mag_ammo() - 1
	_gun_cd = 0.22
	_play_sfx("gunshot_shotgun", -2.0, _gun_rng.randf_range(0.96, 1.05))
	_gun_recoil = minf(1.45, _gun_recoil + 1.25)
	# v0.68：猎枪后坐最重（后顶 5cm、枪口上跳 7.5°）——抵肩把人往后顶一下，回弹才稳住
	_gs_v += 1.22
	_gs_pv += 2.05
	_gun_flash_t = 0.07
	_gun_kick_roll = _gun_rng.randf_range(-1.0, 1.0)
	if weapon == null or not is_inside_tree():
		_sg_bolt_t_start()
		return true
	var wb := weapon.global_transform.basis.orthonormalized()
	var mw := weapon.global_position + wb * Vector3(0.015, 0.109, -0.585)
	var mdir := (-wb.z).normalized()
	# 鹿弹散射：7 颗弹丸呈小扇面（约 ±4.5°），逐颗射线判定命中；近距离可一发带走游荡者
	var offsets := [
		Vector2(0.0, 0.0), Vector2(-0.042, 0.018), Vector2(0.042, 0.018),
		Vector2(-0.022, -0.040), Vector2(0.022, -0.040), Vector2(-0.055, -0.022), Vector2(0.055, -0.022),
	]
	var dmg_by_id := {}
	var node_by_id := {}
	var zone_by_id := {}
	var point_by_id := {}
	for off in offsets:
		var pd := (mdir + wb.x * float(off.x) + wb.y * float(off.y)).normalized()
		var best_d := 18.0
		var best_proj := 0.0
		var best_z: Node3D = null
		if kind == "player":
			for z in get_tree().get_nodes_in_group("zombies"):
				if z.get("dead") == true:
					continue
				var chest: Vector3 = z.global_position + Vector3(0.0, 1.05, 0.0)
				var to := chest - mw
				var dist := to.length()
				if dist < 0.2 or dist > best_d:
					continue
				var proj := to.dot(pd)
				if proj <= 0.0:
					continue
				var perp := (to - pd * proj).length()
				if perp < 0.42:
					best_d = proj
					best_proj = proj
					best_z = z
		if best_z != null:
			var zid := best_z.get_instance_id()
			dmg_by_id[zid] = float(dmg_by_id.get(zid, 0.0)) + 15.0
			node_by_id[zid] = best_z
			if not zone_by_id.has(zid):
				# 霰弹锥形散布会罩住头脸，爆头判定半径按 1.4 倍放宽（近距一枪轰碎头颅）
				var zc: Dictionary = Gore3D.classify_gun_hit(best_z, mw, pd, best_proj, 1.4)
				zone_by_id[zid] = String(zc["zone"])
				point_by_id[zid] = zc["point"]
		_spawn_pellet_tracer(mw, pd, best_d)
	for zid in dmg_by_id:
		var z: Node3D = node_by_id[zid]
		if is_instance_valid(z) and z.has_method("take_damage"):
			var flat := Vector3(mdir.x, 0.0, mdir.z).normalized()
			var sctx: Dictionary = {"weapon": "shotgun", "origin": mw, "ray_dir": mdir}
			sctx["zone"] = String(zone_by_id.get(zid, "torso"))
			sctx["point"] = point_by_id.get(zid, z.global_position + Vector3(0.0, 1.05, 0.0))
			z.take_damage(float(dmg_by_id[zid]), flat, get_parent(), sctx)
			var scene_h := get_tree().current_scene
			if scene_h is Node3D:
				FX3D.burst(scene_h as Node3D, z.global_position + Vector3(0.0, 1.1, 0.0), Color(0.62, 0.14, 0.11), 16, 4.2, 0.06, 0.45, -10.0, flat, 55.0)
	var scene := get_tree().current_scene
	if scene is Node3D:
		FX3D.burst(scene as Node3D, mw, Color(0.45, 0.42, 0.38), 6, 1.4, 0.028, 0.36, 1.0, mdir, 22.0)
	# 打完一发立即进入手动拉栓（拉栓期间 _bolt_t >= 0 拒绝再开枪）
	_sg_bolt_t_start()
	return true

func _sg_bolt_t_start() -> void:
	_bolt_t = 0.0
	_bolt_dur = 0.66
	_bolt_flags = 0

func _spawn_pellet_tracer(muzzle_world: Vector3, dir: Vector3, travel: float) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.013, 0.013, 0.72)
	mi.mesh = bm
	mi.material_override = _mat(Color(1.0, 0.84, 0.40), 0.4, 0.0, Color(1.0, 0.72, 0.26))
	scene.add_child(mi)
	mi.global_position = muzzle_world + dir * 0.42
	mi.look_at(mi.global_position + dir, Vector3.UP)
	_tracers.append({"node": mi, "vel": dir * 62.0, "life": minf(0.28, travel / 62.0)})

func _spawn_ejected_shell() -> void:
	if not is_inside_tree():
		return
	var scene := get_tree().current_scene
	if scene == null:
		return
	while _shells.size() >= 16:
		var old: Dictionary = _shells.pop_front()
		if is_instance_valid(old["node"]):
			(old["node"] as Node3D).queue_free()
	var root_s := Node3D.new()
	scene.add_child(root_s)
	var hull := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.0135
	cm.bottom_radius = 0.0135
	cm.height = 0.060
	cm.radial_segments = 10
	hull.mesh = cm
	hull.material_override = _mat(Color(0.62, 0.14, 0.10), 0.45, 0.1)
	root_s.add_child(hull)
	var rim := MeshInstance3D.new()
	var bm2 := CylinderMesh.new()
	bm2.top_radius = 0.0148
	bm2.bottom_radius = 0.0148
	bm2.height = 0.015
	bm2.radial_segments = 10
	rim.mesh = bm2
	rim.material_override = _mat(Color(0.82, 0.66, 0.30), 0.35, 0.75)
	rim.position = Vector3(0.0, 0.034, 0.0)
	root_s.add_child(rim)
	# 抛壳点：机匣右上方，往右后上方飞出翻转
	var wpos := weapon.global_position if weapon != null else global_position + Vector3(0, 1.3, 0)
	var fdir := (global_transform.basis * Vector3(0, 0, -1)).normalized()
	var right_v := (global_transform.basis * Vector3(1, 0, 0)).normalized()
	root_s.global_position = wpos + right_v * 0.08 + Vector3(0.0, 0.18, 0.0)
	root_s.rotation = Vector3(0.8, rotation.y, 0.5)
	var vel := right_v * _gun_rng.randf_range(2.1, 2.9) - fdir * _gun_rng.randf_range(0.4, 0.9) + Vector3(0.0, _gun_rng.randf_range(2.6, 3.4), 0.0)
	_shells.append({"node": root_s, "vel": vel, "life": 0.0, "grounded": false, "ang": _gun_rng.randf_range(12.0, 22.0)})

func _update_bolt_cycle(delta: float) -> void:
	if _bolt_t < 0.0:
		return
	_bolt_t += delta
	var p := bolt_progress()
	if _sg_bolt_node != null:
		_sg_bolt_node.position = _sg_bolt_base + Vector3(0.0, 0.0, SG_BOLT_STROKE * _bolt_pull_k(p))
	if p >= 0.26 and (_bolt_flags & 1) == 0:
		_bolt_flags |= 1
		_play_sfx("sg_bolt_pull", -2.0, _gun_rng.randf_range(0.96, 1.05))
		_spawn_ejected_shell()
		_gun_recoil = minf(1.4, _gun_recoil + 0.10)
	if p >= 0.57 and (_bolt_flags & 2) == 0:
		_bolt_flags |= 2
		_play_sfx("sg_bolt_push", -3.0, _gun_rng.randf_range(0.96, 1.05))
		_gun_recoil = minf(1.4, _gun_recoil + 0.08)
	if _bolt_t >= _bolt_dur:
		_bolt_t = -1.0
		_bolt_flags = 0
		if _sg_bolt_node != null:
			_sg_bolt_node.position = _sg_bolt_base

func _spawn_tracer(muzzle_world: Vector3, dir: Vector3, travel: float = 22.0) -> void:
	var scene := get_tree().current_scene
	if scene == null:
		return
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.022, 0.022, 1.05)
	mi.mesh = bm
	mi.material_override = _mat(Color(1.0, 0.86, 0.42), 0.4, 0.0, Color(1.0, 0.76, 0.28))
	scene.add_child(mi)
	mi.global_position = muzzle_world + dir * 0.45
	var look_tgt := mi.global_position + dir
	mi.look_at(look_tgt, Vector3.UP)
	_tracers.append({"node": mi, "vel": dir * 58.0, "life": minf(0.32, travel / 58.0)})

func _update_gun_fx(delta: float) -> void:
	_gun_cd = maxf(0.0, _gun_cd - delta)
	_gun_recoil *= exp(-13.0 * delta)
	# v0.68 后坐弹簧积分（ωn≈14.5 rad/s、ζ≈0.66 后顶 / ωn≈12.6、ζ≈0.51 枪口上跳）：比单指数衰减有「顶→跳→回弹→稳」的重量
	_gs_v += (-210.0 * _gs_p - 19.0 * _gs_v) * delta
	_gs_p += _gs_v * delta
	_gs_pv += (-160.0 * _gs_pt - 13.0 * _gs_pv) * delta
	_gs_pt += _gs_pv * delta
	_gun_flash_t = maxf(0.0, _gun_flash_t - delta)
	if _rifle_flash != null:
		_rifle_flash.visible = _gun_flash_t > 0.0 and weapon_kind == "rifle"
		if _rifle_flash.visible:
			_rifle_flash.scale = Vector3.ONE * _gun_rng.randf_range(0.85, 1.25)
	if _pistol_flash != null:
		_pistol_flash.visible = _gun_flash_t > 0.0 and weapon_kind == "pistol"
		if _pistol_flash.visible:
			_pistol_flash.scale = Vector3.ONE * _gun_rng.randf_range(0.85, 1.2)
	if _uzi_flash != null:
		_uzi_flash.visible = _gun_flash_t > 0.0 and weapon_kind == "uzi"
		if _uzi_flash.visible:
			_uzi_flash.scale = Vector3.ONE * _gun_rng.randf_range(0.75, 1.10)
	if _sg_flash != null:
		_sg_flash.visible = _gun_flash_t > 0.0 and weapon_kind == "shotgun"
		if _sg_flash.visible:
			_sg_flash.scale = Vector3.ONE * _gun_rng.randf_range(1.35, 1.75)
	for i in range(_tracers.size() - 1, -1, -1):
		var tr: Dictionary = _tracers[i]
		var nd: Node3D = tr["node"]
		if not is_instance_valid(nd):
			_tracers.remove_at(i)
			continue
		tr["life"] = float(tr["life"]) - delta
		if float(tr["life"]) <= 0.0:
			nd.queue_free()
			_tracers.remove_at(i)
		else:
			nd.global_position += (tr["vel"] as Vector3) * delta
	_update_reload_switch(delta)
	_update_bolt_cycle(delta)
	# 换弹/切枪之外的常态部件位置：弹匣复位、套筒随开枪后坐轻跳、柴刀收刀下沉
	if _reload_t < 0.0:
		_reset_weapon_mods()
		if _pistol_slide_node != null:
			_pistol_slide_node.position = _pistol_slide_base + Vector3(0.0, 0.0, _gun_recoil * 0.020)
	for tn in _all_tool_nodes:
		if tn != null:
			(tn as Node3D).position = Vector3(0.02 * _switch_dip, -0.07 * _switch_dip, 0.03 * _switch_dip)
			(tn as Node3D).rotation = Vector3(0.5 * _switch_dip, 0.0, -0.2 * _switch_dip)
	if _torch_flame_node != null:
		_torch_flame_node.rotation = Vector3(0.035 * sin(_t * 11.0), 0.0, 0.045 * sin(_t * 9.5))
		for tg in _torch_tongues:
			var tn: MeshInstance3D = tg["n"]
			if is_instance_valid(tn):
				var ph: float = tg["phase"]
				var bs: Vector3 = tg["base_s"]
				var bp: Vector3 = tg["pos"]
				var sy := 1.0 + 0.09 * sin(_t * 18.0 + ph) + 0.05 * sin(_t * 29.0 + ph * 1.7)
				var sxz := 1.0 + 0.06 * sin(_t * 15.0 + ph * 2.3)
				tn.scale = Vector3(bs.x * sxz, bs.y * sy, bs.z * sxz)
				tn.position = bp + Vector3(0.004 * sin(_t * 13.0 + ph), 0.005 * sin(_t * 17.0 + ph), 0.004 * cos(_t * 12.0 + ph))
	if _torch_light != null:
		_torch_light.light_energy = 1.75 + 0.28 * sin(_t * 21.0) + 0.12 * sin(_t * 33.0)
	# 落地的弹匣：重力下落 + 触地轻弹一下 + 超时回收
	for i in range(_dropped_mags.size() - 1, -1, -1):
		var dm: Dictionary = _dropped_mags[i]
		var dn: Node3D = dm["node"]
		if not is_instance_valid(dn):
			_dropped_mags.remove_at(i)
			continue
		dm["life"] = float(dm["life"]) + delta
		if float(dm["life"]) > 7.0:
			dn.queue_free()
			_dropped_mags.remove_at(i)
			continue
		if not bool(dm["grounded"]):
			var v: Vector3 = dm["vel"]
			v.y -= 12.0 * delta
			var pos := dn.global_position + v * delta
			if pos.y <= 0.025:
				pos.y = 0.025
				v.y = absf(v.y) * 0.22
				v.x *= 0.45
				v.z *= 0.45
				dm["vel"] = v
				if v.length() < 0.35:
					dm["grounded"] = true
			dn.global_position = pos
			dm["vel"] = v
			dn.rotation.x += float(dm["ang"]) * delta * (0.4 if dm["grounded"] else 1.0)
			dn.rotation.y += float(dm["ang"]) * 0.5 * delta
			if dm["grounded"]:
				dn.rotation.x = lerpf(dn.rotation.x, PI * 0.5, clampf(delta * 12.0, 0.0, 1.0))
		else:
			dn.global_position.y = 0.018
			dn.rotation = Vector3(PI * 0.5, dn.rotation.y, 0.0)

	# 落地的霰弹壳：重力下落 + 轻弹 + 超时回收
	for i in range(_shells.size() - 1, -1, -1):
		var sh_d: Dictionary = _shells[i]
		var sn: Node3D = sh_d["node"]
		if not is_instance_valid(sn):
			_shells.remove_at(i)
			continue
		sh_d["life"] = float(sh_d["life"]) + delta
		if float(sh_d["life"]) > 7.0:
			sn.queue_free()
			_shells.remove_at(i)
			continue
		if not bool(sh_d["grounded"]):
			var sv: Vector3 = sh_d["vel"]
			sv.y -= 14.0 * delta
			var sp := sn.global_position + sv * delta
			if sp.y <= 0.014:
				sp.y = 0.014
				sv.y = absf(sv.y) * 0.26
				sv.x *= 0.45
				sv.z *= 0.45
				sh_d["vel"] = sv
				if sv.length() < 0.4:
					sh_d["grounded"] = true
			sn.global_position = sp
			sh_d["vel"] = sv
			sn.rotation.x += float(sh_d["ang"]) * delta * (0.35 if sh_d["grounded"] else 1.0)
			sn.rotation.z += float(sh_d["ang"]) * 0.6 * delta

func _update_reload_switch(delta: float) -> void:
	# 切枪状态机：0.20s 收枪到位换模型，0.20–0.44s 端出新枪
	if _switch_elapsed >= 0.0:
		_switch_elapsed += delta
		if not _switch_swapped and _switch_elapsed >= 0.20:
			_switch_swapped = true
			weapon_kind = _switch_to
			_update_weapon_vis()
			attack_t = -1.0
			chop_loop = false
			if not is_gun_equipped():
				_gun_w = 0.0
			else:
				_gun_w = maxf(_gun_w, 0.45)
			notice.emit("切换为" + String(WEAPON_CN.get(weapon_kind, weapon_kind)))
			_play_sfx("reload_mag", -7.0, 0.85)
		if _switch_elapsed < 0.20:
			_switch_dip = smoothstep(0.0, 0.20, _switch_elapsed)
		elif _switch_elapsed < 0.44:
			_switch_dip = 1.0 - smoothstep(0.20, 0.44, _switch_elapsed)
		else:
			_switch_elapsed = -1.0
			_switch_dip = 0.0
	# 换弹状态机（弹匣在 0.70 推入到位时才扣备弹入膛，之前取消不损失弹药）
	if _reload_t >= 0.0:
		_reload_t += delta
		var p := reload_progress()
		if p >= 0.14 and (_reload_flags & 2) == 0:
			_reload_flags |= 2
			_play_sfx("reload_mag", -3.0, 1.0)
		if p >= 0.30 and (_reload_flags & 1) == 0:
			_reload_flags |= 1
			if _reload_kind != "shotgun" and _reload_kind != "uzi":
				_spawn_dropped_mag()
		if p >= 0.40 and (_reload_flags & 4) == 0:
			_reload_flags |= 4
			if _reload_kind != "shotgun":
				_play_sfx("reload_mag", -8.0, 1.25)
		if _reload_kind == "shotgun" and p >= 0.30 and (_reload_flags & 32) == 0:
			_reload_flags |= 32
			_play_sfx("reload_mag", -6.0, 1.32)
		if _reload_kind == "shotgun" and p >= 0.58 and (_reload_flags & 64) == 0:
			_reload_flags |= 64
			_play_sfx("reload_mag", -6.0, 1.36)
		if p >= 0.70 and (_reload_flags & 8) == 0:
			_reload_flags |= 8
			var mx := get_mag_capacity(_reload_kind)
			var cur := get_mag_ammo(_reload_kind)
			var res := get_reserve_ammo(_reload_kind)
			var take := mini(mx - cur, res)
			if take > 0:
				mag_ammo[_reload_kind] = cur + take
				reserve_ammo["ammo"] = res - take
			_gun_recoil = minf(1.0, _gun_recoil + 0.12)
			_play_sfx("reload_mag", -1.5, 1.05)
		var bolt_p := 0.825 if _reload_kind == "rifle" else 0.815
		if _reload_kind != "shotgun" and p >= bolt_p and (_reload_flags & 16) == 0:
			_reload_flags |= 16
			_play_sfx("reload_bolt", -1.5, 1.0 if _reload_kind == "rifle" else 1.12)
			_gun_recoil = minf(1.0, _gun_recoil + 0.10)
		if _reload_t >= _reload_dur:
			_reload_t = -1.0
			_reload_kind = ""
			_reload_flags = 0
			notice.emit("换弹完成")

# 双臂解析 IK（手枪/步枪用）：肩（torso 局部）→ 手掌/握点位置，返回 [arm_basis, fore_angle]；hint 控制肘部朝向
func _gun_arm_ik(sh: Vector3, target: Vector3, side: float, hint: Vector3) -> Array:
	var l1 := ARM_UPPER
	var l2 := 0.262
	var to := target - sh
	var dc := clampf(to.length(), absf(l1 - l2) + 0.03, l1 + l2 - 0.004)
	var cf := clampf((dc * dc - l1 * l1 - l2 * l2) / (2.0 * l1 * l2), -1.0, 1.0)
	var fr := acos(cf)
	var v := Vector3(0.0, -(l1 + l2 * cos(fr)), -l2 * sin(fr))
	var vn := v.normalized()
	var w := to.normalized()
	var q0 := Quaternion.IDENTITY
	var axis := vn.cross(w)
	if axis.length() > 1e-6:
		q0 = Quaternion(axis.normalized(), atan2(axis.length(), vn.dot(w)))
	var e0 := q0 * Vector3(0.0, -l1, 0.0)
	var e0p := e0 - w * e0.dot(w)
	var des := hint
	var dp := des - w * des.dot(w)
	if dp.length() < 1e-4:
		dp = Vector3(0.0, 0.0, 1.0)
	var psi := atan2(e0p.cross(dp).dot(w), e0p.dot(dp))
	return [Basis(Quaternion(w, psi) * q0), fr]

# 每帧持枪姿势覆盖（在普通走跑/蹲/待机姿势之后执行，把上半身平滑切到持枪姿态，双腿保留原步态）
func _apply_gun_stance(delta: float) -> void:
	var target_w := 1.0 if is_gun_equipped() else 0.0
	_gun_w = move_toward(_gun_w, target_w, delta / 0.22)
	_gun_aim = move_toward(_gun_aim, gun_aim_target, delta / 0.24)
	if _gun_w <= 0.0005 or weapon == null:
		return
	var w := _gun_w
	var is_r := weapon_kind == "rifle"
	var is_sg := weapon_kind == "shotgun"
	var is_u := weapon_kind == "uzi"
	var walk_k := clampf(run_ratio / 0.45, 0.0, 1.0)
	var run_k := clampf((run_ratio - 0.45) / 0.55, 0.0, 1.0)
	var a := _gun_aim
	# 换弹姿态权重：前 10% 平滑压掉瞄准姿态，末段平滑回到持枪（切枪取消换弹则立即退出）
	var r_p := reload_progress() if _reload_t >= 0.0 else 0.0
	var rl_w := 0.0
	if _reload_t >= 0.0:
		var end_s := 0.86 if (is_r or is_sg) else 0.84
		rl_w = smoothstep(0.0, 0.10, r_p) * (1.0 - smoothstep(end_s, 1.0, r_p))
		a *= (1.0 - rl_w)
	var b_p := bolt_progress() if (_bolt_t >= 0.0 and is_sg) else 0.0
	var sg_bw := 0.0
	if _bolt_t >= 0.0 and is_sg:
		sg_bw = smoothstep(0.0, 0.10, b_p) * (1.0 - smoothstep(0.84, 1.0, b_p))
		a *= (1.0 - 0.75 * sg_bw)
	# v0.68：举枪/收枪缓入缓出（起手果断、到位咬住），不再是线性机械平移
	a = a * a * (3.0 - 2.0 * a)

	# 1) 军人/战术持枪姿态（v0.68 重做，模型空间已做左右手可达性校验：距肩 ≤ 0.50m 不超伸）
	#    低戒备 = 枪托抵右肩窝、枪口压低斜指左前下方（俯角 20–25°）、侧身 26°；瞄准 = 贴腮、上身前压、侧身 31°
	var t_lean := 0.0
	var t_twist := 0.0
	var t_roll := 0.0
	var h_pitch := 0.0
	var gr := Vector3.ZERO
	var mdir := Vector3.FORWARD
	var cant := 0.0
	var aim_head_roll := 0.0      # 瞄准时头往枪托侧微倾（贴腮）
	if is_r or is_sg:
		# 步枪 / 猎枪：同一套「抵肩—贴腮」口径；猎枪略短、端得稍高一点
		t_lean = lerpf(-0.06, -0.09 if is_r else -0.08, a)
		t_twist = lerpf(-0.44 if is_r else -0.40, -0.54 if is_r else -0.50, a)
		t_roll = lerpf(0.025, 0.020, a)
		h_pitch = lerpf(-0.02, -0.035, a)
		if is_r:
			gr = Vector3(0.096, 1.210, -0.189).lerp(Vector3(0.150, 1.315, -0.280), a)
			mdir = Vector3(-0.36, -0.40, -0.84).normalized().lerp(Vector3(-0.02, 0.0, -1.0).normalized(), a).normalized()
			cant = lerpf(0.10, 0.03, a)
		else:
			gr = Vector3(0.110, 1.220, -0.190).lerp(Vector3(0.100, 1.320, -0.240), a)
			mdir = Vector3(-0.28, -0.34, -0.90).normalized().lerp(Vector3(-0.02, 0.0, -1.0).normalized(), a).normalized()
			cant = lerpf(0.10, 0.04, a)
		aim_head_roll = -0.09
	elif is_u:
		# UZI 紧凑冲锋枪：低戒备收在胸腹前斜指下前，瞄准顶到肩前成一条坐力线（不是端在胸前）
		t_lean = lerpf(-0.08, -0.10, a)
		t_twist = lerpf(-0.32, -0.38, a)
		t_roll = 0.010
		h_pitch = lerpf(-0.03, -0.045, a)
		gr = Vector3(0.085, 1.200, -0.175).lerp(Vector3(0.085, 1.330, -0.235), a)
		mdir = Vector3(-0.28, -0.41, -0.87).normalized().lerp(Vector3(-0.02, 0.0, -1.0).normalized(), a).normalized()
		cant = lerpf(0.12, 0.05, a)
		aim_head_roll = -0.075
	else:
		# 手枪：低戒备压腕斜指下前（收在身前中线）；瞄准双臂前伸成一线（不耸肩）
		t_lean = lerpf(-0.06, -0.11, a)
		t_twist = lerpf(-0.16, -0.18, a)
		t_roll = 0.0
		h_pitch = lerpf(-0.03, -0.06, a)
		gr = Vector3(0.070, 1.170, -0.210).lerp(Vector3(0.060, 1.370, -0.430), a)
		mdir = Vector3(-0.14, -0.50, -0.85).normalized().lerp(Vector3(-0.02, 0.0, -1.0).normalized(), a).normalized()
		cant = lerpf(0.04, 0.0, a)
		aim_head_roll = -0.055

	# 跑步持枪：枪收得更稳更低，不随手臂前后甩动；瞄准时跑步则回到低戒备携行
	if run_k > 0.01:
		# 端枪跑步（v0.68）：上身随跑前倾（约 12°）、肩胯随脚步交替轻拧/轻侧（幅度小于持刀跑，枪端得稳但人不是焊死的）；
		# 枪贴近腹胸下方收稳，靠双臂缓冲抵消胸口弹跳（枪比胸口晚半拍，有重量惯性）；持枪跑步统一「右肩收枪、枪口斜下左前」
		var rk := run_k * (1.0 - a)
		# 携行握位必须在左臂 IK 臂展内（左肩到护木左腕锚点 ≤ 0.50m），保证左手全程托住护木不脱手
		var run_gr := Vector3(0.11, 1.25, -0.19) if is_sg else (Vector3(0.10, 1.25, -0.19) if is_r else (Vector3(0.09, 1.22, -0.17) if is_u else Vector3(0.07, 1.19, -0.20)))
		var run_mdir := Vector3(-0.32, -0.50, -0.80).normalized() if (is_r or is_sg) else Vector3(-0.22, -0.52, -0.83).normalized()
		var run_twist_base := -0.22 if (is_r or is_sg) else (-0.26 if is_u else -0.16)
		gr = gr.lerp(run_gr, rk)
		mdir = mdir.lerp(run_mdir, rk).normalized()
		# 步伐相位振荡（lag 为枪相对躯干的相位滞后，模拟手臂缓冲惯性）
		var ph := run_phase
		var lag := ph - 1.1
		t_lean = lerpf(t_lean, -0.21 - 0.02 * sin(ph * 2.0 - 0.5), rk)
		t_twist = lerpf(t_twist, run_twist_base + sin(ph - 0.35) * 0.08, rk)
		t_roll = lerpf(t_roll, -sin(ph) * 0.032, rk)
		# 抵消胸口同步弹跳并加滞后半拍的小幅浮动（枪不再和躯干 1:1 同步上下跳）
		gr.y += (-0.020 * sin(ph * 2.0) - 0.013 * sin(lag * 2.0)) * rk
		gr.z += sin(lag * 2.0) * 0.012 * rk
		gr.x += sin(lag) * 0.012 * rk
		# 枪口方向轻微俯仰点动（不左右甩）
		mdir = (mdir + Vector3(0.0, -0.045 * sin(lag * 2.0), 0.0)).normalized()
		h_pitch = lerpf(h_pitch, -0.05 + sin(ph * 2.0 - 0.9) * 0.02, rk)
	# 换弹姿态：枪抬到胸腹前并略向左倾（cant），让弹匣井朝向左手上手；枪口仍朝前下方保证安全
	if rl_w > 0.0:
		var r_gr := Vector3(0.02, 1.31, -0.17) if is_r else (Vector3(0.10, 1.25, -0.18) if is_sg else Vector3(0.02, 1.32, -0.19))
		var r_mdir := (Vector3(-0.40, -0.22, -0.89).normalized() if is_r else (Vector3(-0.30, -0.24, -0.92).normalized() if is_sg else Vector3(-0.24, -0.32, -0.91).normalized()))
		gr = gr.lerp(r_gr, rl_w)
		mdir = mdir.lerp(r_mdir, rl_w).normalized()
		cant = lerpf(cant, 0.42 if is_r else (0.24 if is_sg else 0.28), rl_w)
		t_lean = lerpf(t_lean, -0.11, rl_w)
		t_twist = lerpf(t_twist, -0.16, rl_w)
		t_roll = lerpf(t_roll, 0.0, rl_w)
		h_pitch = lerpf(h_pitch, -0.30, rl_w)

	# 拉栓姿态：枪略收稳并向左倾让出机匣顶枪机柄，头低看拉栓手（拉完平滑回到瞄准/低戒备）
	if sg_bw > 0.0:
		gr = gr.lerp(Vector3(0.05, 1.23, -0.30), sg_bw)
		mdir = mdir.lerp(Vector3(-0.20, -0.14, -0.97).normalized(), sg_bw).normalized()
		cant = lerpf(cant, 0.36, sg_bw)
		t_twist = lerpf(t_twist, -0.20, sg_bw)
		t_lean = lerpf(t_lean, -0.12, sg_bw)
		h_pitch = lerpf(h_pitch, -0.24, sg_bw)

	# 2) 次级动作（v0.68）：呼吸 + 慢速重心转移 + 巡逻扫视 + 步伐带动的枪身滞后——去掉「端着枪像焊住」的木偶感
	var br := sin(_t * TAU / BREATHE_T)
	var sway_g := sin(_t * TAU / 6.4)
	var idle_w := (1.0 - walk_k) * w
	var wk := walk_k * (1.0 - run_k) * w
	var calm := 1.0 - 0.65 * a                  # 瞄准时上身稳下来（晃动/呼吸收到约 35%）
	# 站立持枪：左右重心慢移（肩线跟着轻摆、枪随之小幅游移）+ 呼吸起伏（枪口细微高低漂移，像真人据枪不是焊死）
	t_roll += sway_g * 0.020 * idle_w * calm
	t_twist += sway_g * 0.026 * idle_w * calm
	gr.x += sway_g * 0.011 * idle_w * (1.0 - 0.55 * a)
	gr.y += br * 0.005 * idle_w
	mdir = (mdir + Vector3(sway_g * 0.011 * idle_w * (1.0 - 0.75 * a), br * 0.009 * idle_w, 0.0)).normalized()
	# 走路持枪：胸口随步子轻拧/轻侧带着枪走，枪身比胸口慢半拍浮动（惯性）
	var ph_g := run_phase
	var lag_g := ph_g - 0.9
	t_twist += sin(ph_g) * 0.060 * wk * (1.0 - 0.5 * a)
	t_roll += -sin(ph_g) * 0.020 * wk
	gr.x += sin(lag_g) * 0.012 * wk * (1.0 - 0.4 * a)
	gr.y += (-0.015 * sin(2.0 * ph_g) - 0.008 * sin(2.0 * lag_g)) * wk
	mdir = (mdir + Vector3(sin(lag_g) * 0.020 * wk * (1.0 - 0.6 * a), sin(2.0 * lag_g) * 0.012 * wk, 0.0)).normalized()

	# 3) 后坐（v0.68 弹簧）：急后顶 → 枪口上跳 → 回落过冲一次 → 稳住；身体吃后坐（右肩后送、躯干回摆、头压住）
	var rec := _gun_recoil
	var sp := clampf(_gs_p, -0.02, 0.075)
	var spt := clampf(_gs_pt, -0.06, 0.20)
	var kick_ang := spt + rec * 0.018
	var zc := (-mdir).normalized()
	gr += zc * sp + Vector3(_gun_kick_roll * sp * 0.55, sp * 0.16, 0.0)
	t_lean += sp * 0.55
	t_twist -= sp * 1.05
	h_pitch += sp * 0.22

	# 切枪收放：往髋侧下沉并枪口下压（端出新枪时反向抬起）
	if _switch_dip > 0.001:
		gr.y -= 0.24 * _switch_dip
		gr.x += 0.04 * _switch_dip
		mdir = (mdir + Vector3(0.16 * _switch_dip, -0.85 * _switch_dip, 0.0)).normalized()

	# 先写躯干和头（下面用最新的躯干局部矩阵换算手臂 IK）
	var cur_lean := torso.rotation.x
	var cur_tw := torso.rotation.y
	var cur_rl := torso.rotation.z
	var tw_new := lerp_angle(cur_tw, t_twist, w)
	torso.rotation = Vector3(lerpf(cur_lean, t_lean, w), tw_new, lerpf(cur_rl, t_roll, w))
	# 头：瞄准时顺枪线（方位角 − 躯干当前扭转）并往枪托贴；低戒备/持枪行进时看正前方 + 慢速扫视（警戒巡视），不跟着枪口低头转
	var target_yaw_m := atan2(-mdir.x, -mdir.z)
	var h_yaw_aim := target_yaw_m - tw_new
	var scan_g := sin(_t * 0.34) * 0.11 + sin(_t * 0.19 + 1.1) * 0.07
	var h_yaw_scan := scan_g - tw_new
	var h_yaw := lerp_angle(h_yaw_scan, h_yaw_aim, clampf(a * 1.15, 0.0, 1.0))
	head.rotation = Vector3(lerpf(head.rotation.x, h_pitch, w), lerp_angle(head.rotation.y, h_yaw, w), lerpf(head.rotation.z, aim_head_roll * a, w))

	# root_visual（模型空间相对父节点的变换）与 torso 的合成：torso 在模型空间的位置与朝向
	var r_basis := root_visual.basis
	var r_pos := root_visual.position
	var t_in_model_b := (r_basis * torso.basis).orthonormalized()
	var t_in_model_p := r_pos + r_basis * torso.position
	var m2t_b := t_in_model_b.transposed()

	# 枪在模型空间的目标基：m_dir 对应枪局部 -Z（枪口），up 对应局部 +Y（瞄具方向）
	var tmp_z := (-mdir).normalized()
	var tmp_y := (Vector3.UP - tmp_z * Vector3.UP.dot(tmp_z)).normalized()
	var tmp_x := tmp_y.cross(tmp_z).normalized()
	# 绕枪局部 X 抬枪口（枪口是局部 -Z，正角度绕局部 X 把 -Z 往 +Y 抬），绕局部 Z 给一点内倾角 cant
	var bg0 := Basis(tmp_x, tmp_y, tmp_z) * Basis(Vector3(1, 0, 0), kick_ang) * Basis(Vector3(0, 1, 0), _gun_kick_roll * spt * 0.30) * Basis(Vector3(0, 0, 1), cant)
	# 高度跟随胸口/躯干下沉（蹲下持枪时枪也跟着胸口下移，不会举在头顶）
	gr.y += t_in_model_p.y - 1.0
	var bg_t := (m2t_b * bg0).orthonormalized()
	var gr_t := m2t_b * (gr - t_in_model_p)

	# 右臂 IK 到主握把位置
	var hint_r := Vector3(0.55, -1.0, 0.25) if not (is_r or is_sg) else Vector3(0.68, -0.82, 0.22)
	var rr := _gun_arm_ik(arm_r.position, gr_t, 1.0, hint_r)
	var br_full: Basis = rr[0]
	var frr_full: float = rr[1]
	var qr := arm_r.basis.get_rotation_quaternion().slerp(br_full.get_rotation_quaternion(), w)
	arm_r.basis = Basis(qr)
	fore_r.rotation = Vector3(lerpf(fore_r.rotation.x, frr_full, w), 0.0, 0.0)
	# 用混合后的实际上臂/前臂朝向摆 weapon，保证枪口指向精确
	var hand_r_t := (arm_r.basis * Basis(Vector3(1, 0, 0), fore_r.rotation.x)).orthonormalized()
	var wb_full := hand_r_t.transposed() * bg_t
	weapon.basis = Basis(wb_full.get_rotation_quaternion())

	# 左手腕锚点（枪局部空间）：对应 support_hand 模型的手腕位置，左臂 IK 把左前臂末端送到这里
	var sup_local := SUP_WRIST_RIFLE if is_r else (SUP_WRIST_SG if is_sg else (SUP_WRIST_UZI if is_u else SUP_WRIST_PISTOL))
	var gl_t := gr_t + bg_t * sup_local
	var hint_l := Vector3(-0.58, -1.0, 0.05) if (is_r or is_sg or is_u) else Vector3(-0.34, -1.0, -0.05)

	# —— 换弹手部关键帧 + 弹匣/枪机/套筒部件联动（全部先算模型空间坐标再转 torso 局部，交接零跳变）——
	if _reload_t >= 0.0:
		var p := r_p
		if is_sg:
			var normal_s := gr + bg0 * sup_local
			var load_lw_s := gr + bg0 * Vector3(-0.026, -0.034, -0.008)
			var lw_s := normal_s
			if p < 0.14:
				lw_s = normal_s.lerp(load_lw_s, smoothstep(0.0, 0.14, p))
			elif p < 0.80:
				var cyc_s := (p - 0.14) / 0.66 * 4.0
				var push_s := 0.5 - 0.5 * cos(TAU * (cyc_s - floor(cyc_s)))
				lw_s = load_lw_s + bg0 * Vector3(-0.010, -0.055 * (1.0 - push_s), 0.0)
			else:
				lw_s = load_lw_s.lerp(normal_s, smoothstep(0.80, 1.0, p))
			gl_t = m2t_b * (lw_s - t_in_model_p)
			hint_l = Vector3(-0.58, -0.95, -0.12)
		elif is_u:
			# UZI 换弹（枪上原弹匣保持不动、不收旧匣掉落，避免几何残影）：左手到弹匣底托住下拔→腰间换新匣→推入弹匣井→拉机匣侧拉机柄→回前握把
			var wrist_u := Vector3(-0.016, -0.046, 0.004)
			var pull_u := bg0 * Vector3(0.0, -0.055, -0.015)
			var mag_c_loc_u := Vector3(0.0, -0.095, -0.035)
			var mag_base_u := gr + bg0 * mag_c_loc_u
			var grab_u := mag_base_u + bg0 * wrist_u
			var normal_u := gr + bg0 * sup_local
			var lw_u := normal_u
			var pull_k := 0.0
			if p < 0.14:
				lw_u = normal_u.lerp(grab_u, smoothstep(0.0, 0.14, p))
			elif p < 0.28:
				pull_k = smoothstep(0.14, 0.28, p)
				lw_u = grab_u + pull_u * pull_k
			elif p < 0.44:
				var pouch_u := Vector3(-0.21, 1.05, -0.06)
				var from_u := grab_u + pull_u
				lw_u = from_u.lerp(pouch_u, smoothstep(0.28, 0.36, p)) if p < 0.36 else pouch_u.lerp(grab_u + pull_u, smoothstep(0.36, 0.44, p))
			elif p < 0.72:
				lw_u = (grab_u + pull_u).lerp(grab_u, smoothstep(0.44, 0.72, p))
			else:
				lw_u = grab_u.lerp(normal_u, smoothstep(0.88, 1.0, p))
				# 0.72–0.88 左手去拉机匣左侧拉机柄并后拉释放
				if p < 0.88:
					var ch_w := gr + bg0 * Vector3(-0.036, 0.115, -0.075)
					var back_u := bg0.z.normalized() * 0.048 * smoothstep(0.77, 0.82, p) * (1.0 - smoothstep(0.82, 0.86, p))
					if p < 0.77:
						lw_u = grab_u.lerp(ch_w, smoothstep(0.72, 0.77, p))
					elif p < 0.86:
						lw_u = ch_w + back_u
					else:
						lw_u = ch_w.lerp(normal_u, smoothstep(0.86, 0.88, p))
					_held_pistol_mag.visible = false
				else:
					lw_u = grab_u.lerp(normal_u, smoothstep(0.88, 1.0, p))
			gl_t = m2t_b * (lw_u - t_in_model_p)
			hint_l = Vector3(-0.46, -0.85, -0.10)
			var show_u_mag := (p >= 0.26 and p < 0.74)
			if _held_pistol_mag != null:
				_held_pistol_mag.visible = show_u_mag
				if show_u_mag:
					_held_pistol_mag.position = lw_u - bg0 * wrist_u + Vector3(0.0, -0.03, 0.0)
					_held_pistol_mag.basis = bg0.orthonormalized()
					_held_pistol_mag.scale = Vector3(1.28, 1.35, 1.22)
			if _held_rifle_mag != null:
				_held_rifle_mag.visible = false
		else:
			# 手腕偏移与拔匣方向都按枪局部坐标定义再乘 bg0 转到模型空间：枪倾斜时手与弹匣仍严格同轴 1:1 移动
			var wrist_rel := bg0 * (Vector3(-0.032, -0.052, 0.012) if is_r else Vector3(-0.028, -0.042, 0.010))
			var pull_vec := bg0 * (Vector3(0.0, -0.13, 0.0) if is_r else Vector3(0.0, -0.12, 0.0))
			var mag_c_loc := Vector3(0.016, -0.018, -0.145) if is_r else Vector3(0.016, -0.024, -0.016)
			var mag_c_base := gr + bg0 * mag_c_loc
			var grab_lw := mag_c_base + wrist_rel
			var normal_lw_m := gr + bg0 * sup_local
			var seat_lw := grab_lw + Vector3(0.0, 0.01, 0.0)
			var ins_start_lw := grab_lw + pull_vec
			var lw_m := normal_lw_m
			var mag_in_gun := true
			var mag_model_off := Vector3.ZERO
			if p < 0.14:
				lw_m = normal_lw_m.lerp(grab_lw, smoothstep(0.0, 0.14, p))
			elif p < 0.30:
				mag_model_off = pull_vec * smoothstep(0.14, 0.30, p)
				lw_m = (mag_c_base + mag_model_off) + wrist_rel
			elif p < 0.50:
				mag_in_gun = false
				var pouch_lw := Vector3(-0.23, 1.06, -0.06)
				if p < 0.40:
					lw_m = (grab_lw + pull_vec).lerp(pouch_lw, smoothstep(0.30, 0.40, p))
				else:
					lw_m = pouch_lw.lerp(ins_start_lw, smoothstep(0.40, 0.50, p))
			elif p < 0.70:
				lw_m = ins_start_lw.lerp(seat_lw, smoothstep(0.50, 0.70, p))
				mag_model_off = (lw_m - wrist_rel) - mag_c_base
			else:
				mag_model_off = Vector3.ZERO
				lw_m = seat_lw
			gl_t = m2t_b * (lw_m - t_in_model_p)
			hint_l = Vector3(-0.62, -0.85, -0.15) if is_r else Vector3(-0.45, -0.85, -0.10)

			# 弹匣本体：拔出时随手下坠 → 0.30–0.50 在腰间换手（枪上弹匣隐藏、左手持新弹匣）→ 0.50–0.70 随左腕推入弹匣井
			var mnode := _rifle_mag_node if is_r else _pistol_mag_node
			var mbase := _rifle_mag_base if is_r else _pistol_mag_base
			if mnode != null:
				mnode.visible = mag_in_gun
				if mag_in_gun:
					var dy_loc := mag_model_off.dot(bg0.y.normalized())
					mnode.position = mbase + Vector3(0.0, dy_loc, 0.0)
			var hnode := _held_rifle_mag if is_r else _held_pistol_mag
			var other_h := _held_pistol_mag if is_r else _held_rifle_mag
			if other_h != null:
				other_h.visible = false
			if hnode != null:
				hnode.visible = not mag_in_gun
				if not mag_in_gun:
					hnode.position = lw_m - wrist_rel
					hnode.basis = bg0.orthonormalized()

			# 枪机（步枪）/ 套筒（手枪）拉后→释放回弹，左手同步拉栓/拉套筒
			var bnode := _rifle_bolt_node if is_r else _pistol_slide_node
			var bbase := _rifle_bolt_base if is_r else _pistol_slide_base
			var pull_amt := 0.0
			if is_r:
				pull_amt = 0.065 * smoothstep(0.76, 0.81, p) * (1.0 - smoothstep(0.81, 0.85, p))
				var bolt_w := gr + bg0 * Vector3(0.052, 0.122, -0.045)
				var back_v := bg0.z.normalized() * 0.065
				if p >= 0.70 and p < 0.76:
					lw_m = seat_lw.lerp(bolt_w, smoothstep(0.70, 0.76, p))
				elif p >= 0.76 and p < 0.81:
					lw_m = bolt_w.lerp(bolt_w + back_v, smoothstep(0.76, 0.81, p))
				elif p >= 0.81 and p < 0.85:
					lw_m = (bolt_w + back_v).lerp(bolt_w, smoothstep(0.81, 0.85, p))
				elif p >= 0.85:
					lw_m = bolt_w.lerp(normal_lw_m, smoothstep(0.85, 1.0, p))
			else:
				pull_amt = 0.055 * smoothstep(0.75, 0.80, p) * (1.0 - smoothstep(0.80, 0.84, p))
				var slide_w := gr + bg0 * Vector3(-0.028, 0.095, 0.012)
				var back_s := bg0.z.normalized() * 0.055
				if p >= 0.70 and p < 0.75:
					lw_m = seat_lw.lerp(slide_w, smoothstep(0.70, 0.75, p))
				elif p >= 0.75 and p < 0.80:
					lw_m = slide_w.lerp(slide_w + back_s, smoothstep(0.75, 0.80, p))
				elif p >= 0.80 and p < 0.84:
					lw_m = (slide_w + back_s).lerp(slide_w, smoothstep(0.80, 0.84, p))
				elif p >= 0.84:
					lw_m = slide_w.lerp(normal_lw_m, smoothstep(0.84, 1.0, p))
			gl_t = m2t_b * (lw_m - t_in_model_p)
			if bnode != null:
				bnode.position = bbase + Vector3(0.0, 0.0, pull_amt)

	# 拉栓手部动作（猎枪单发拉栓：左手离护木→抓顶部枪机柄→同步后拉退壳→前推上膛→回护木）
	if _bolt_t >= 0.0 and is_sg:
		var normal_b := gr + bg0 * sup_local
		var knob_gloc := Vector3(0.016, 0.139, -0.004) + Vector3(0.0, 0.030, 0.0) + Vector3(0.0, 0.0, SG_BOLT_STROKE * _bolt_pull_k(b_p))
		var bh_wloc := knob_gloc - SG_KNOB_IN_HAND
		_bolt_wrist_gloc = bh_wloc
		var grab_bolt_lw := gr + bg0 * bh_wloc
		var lw_b := normal_b
		if b_p < 0.17:
			lw_b = normal_b.lerp(grab_bolt_lw, smoothstep(0.0, 0.17, b_p))
		elif b_p < 0.65:
			lw_b = grab_bolt_lw
		else:
			lw_b = grab_bolt_lw.lerp(normal_b, smoothstep(0.65, 1.0, b_p))
		gl_t = m2t_b * (lw_b - t_in_model_p)
		hint_l = Vector3(-0.55, -0.70, -0.20)
	# 左腕目标不超过左臂可达臂展（连续截断，避免任何低戒备/过渡端点超伸跳变）
	var lvec := gl_t - arm_l.position
	if lvec.length() > 0.515:
		gl_t = arm_l.position + lvec.normalized() * 0.515
	var rl := _gun_arm_ik(arm_l.position, gl_t, -1.0, hint_l)
	var bl_full: Basis = rl[0]
	var frl_full: float = rl[1]
	var ql := arm_l.basis.get_rotation_quaternion().slerp(bl_full.get_rotation_quaternion(), w)
	arm_l.basis = Basis(ql)
	fore_l.rotation = Vector3(lerpf(fore_l.rotation.x, frl_full, w), 0.0, 0.0)
	# 猎枪左手模型：护木/装填时用平托辅助手（钉在左腕），抓枪机柄窗口换成环绕竖柄的握柄手并与柄 1:1 锁定
	if is_sg and _sg_sup_hand != null and _sg_bolt_hand != null:
		var on_h := _bolt_t >= 0.0 and b_p >= 0.17 and b_p < 0.65
		_sg_sup_hand.visible = not on_h
		_sg_bolt_hand.visible = on_h
		var fb_l := arm_l.basis * Basis(Vector3(1, 0, 0), fore_l.rotation.x)
		var wpos_t := arm_l.position + arm_l.basis * Vector3(0.0, -0.27, 0.0) + fb_l * Vector3(0.0, -0.262, 0.0)
		var wpos_gun := bg_t.transposed() * (wpos_t - gr_t)
		_sg_sup_hand.position = wpos_gun
		# 伸向柄途中略微前倾手腕，平托护木时恢复 0
		var reach_t := (smoothstep(0.06, 0.16, b_p) if b_p < 0.17 else (1.0 - smoothstep(0.65, 0.80, b_p))) if _bolt_t >= 0.0 else 0.0
		_sg_sup_hand.rotation = Vector3(-0.45 * reach_t, 0.0, 0.0)
		if on_h:
			_sg_bolt_hand.position = wpos_gun

	# 4) 双腿（v0.68）：站立持枪/瞄准 = 左脚在前、右脚在后、脚尖外八的战术站姿（前膝弯、后腿撑直）；
	#    走路/跑步交给步态；腿角改完按腿长反解把脚踩回地面、脚掌贴地，不再立正并腿或脚悬空/穿地
	if kind == "player":
		var stw := w * (1.0 - walk_k)
		if stw > 0.001:
			# 低戒备→瞄准逐步加深：前腿（左）屈得更深，重心再压低约 1.5cm
			var hl := lerpf(0.38, 0.46, a)
			var kl := lerpf(0.50, 0.62, a)
			var hr := lerpf(-0.18, -0.20, a)
			var kr := lerpf(0.17, 0.24, a)
			leg_l.rotation.x = lerpf(leg_l.rotation.x, hl, stw)
			leg_r.rotation.x = lerpf(leg_r.rotation.x, hr, stw)
			shin_l.rotation.x = lerpf(shin_l.rotation.x, -kl, stw)
			shin_r.rotation.x = lerpf(shin_r.rotation.x, -kr, stw)
			leg_l.rotation.z = lerpf(leg_l.rotation.z, IDLE_LEG_L_Z - 0.010, stw)
			leg_r.rotation.z = lerpf(leg_r.rotation.z, IDLE_LEG_R_Z + 0.010, stw)
			if foot_l != null:
				foot_l.rotation.x = -(leg_l.rotation.x + shin_l.rotation.x)
				foot_l.rotation.z = -leg_l.rotation.z
				foot_r.rotation.x = -(leg_r.rotation.x + shin_r.rotation.x)
				foot_r.rotation.z = -leg_r.rotation.z
			var ra_l: Vector3 = leg_l.basis * Vector3(0.0, -0.40, 0.0)
			var rb_l: Vector3 = (leg_l.basis * shin_l.basis) * Vector3(0.0, -0.405, 0.0)
			var ra_r: Vector3 = leg_r.basis * Vector3(0.0, -0.40, 0.0)
			var rb_r: Vector3 = (leg_r.basis * shin_r.basis) * Vector3(0.0, -0.405, 0.0)
			var gy := maxf(-(ra_l.y + rb_l.y), -(ra_r.y + rb_r.y)) - 0.805
			root_visual.position.y = lerpf(root_visual.position.y, gy, stw)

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
	# v0.66.1：脚步整体压到 0.32 倍（走 ≈ -13 dB、跑 ≈ -11 dB、蹲 ≈ -23 dB），别盖过战斗/采集音效
	var vol := clampf(walk_k * lerpf(0.62, 0.95, run_k), 0.0, 1.0) * lerpf(1.0, 0.42, ck) * 0.32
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


func _fseg(parent: Node3D, p0: Vector3, p1: Vector3, r0: float, r1: float, col: Color) -> void:
	var d := p1 - p0
	var ln := d.length()
	if ln < 0.001:
		return
	var n := _smooth(parent, ModelKit.bone(r0, r1, ln, 8), col, (p0 + p1) * 0.5)
	n.basis = Basis(Quaternion(Vector3(0, 1, 0), d / ln))


const DECAY_SHADER_PATH := "res://shaders/decay_mottle.gdshader"
const FACE_SKIN_SHADER_PATH := "res://shaders/skin_face.gdshader"
const WEAR_SHADER_PATH := "res://shaders/surface_wear.gdshader"
const EYE_IRIS_SHADER_PATH := "res://shaders/eye_iris.gdshader"
var _face_skin_shader: Shader
var _wear_shader: Shader
var _iris_shader: Shader
var _pal: Dictionary = {}
var _pal_style: Dictionary = {}
var _decay_shader: Shader
var _decay_idx := 0
var _fine_mottle := false   # v0.41：头部/手部等小件把腐斑调细调淡，避免脸上一块块大黑斑

func _mat(col: Color, rough: float = 0.92, metallic: float = 0.0, emission: Color = Color(0, 0, 0)) -> Material:
	var has_em := emission.r + emission.g + emission.b > 0.001
	# v0.29：丧尸（走尸/冲撞者）材质换成「腐烂斑驳」空间着色器；主角保持原 StandardMaterial3D
	if kind != "player":
		if _decay_shader == null:
			_decay_shader = load(DECAY_SHADER_PATH)
		var sm := ShaderMaterial.new()
		sm.shader = _decay_shader
		sm.set_shader_parameter("base_color", col)
		sm.set_shader_parameter("roughness", rough)
		sm.set_shader_parameter("metallic", metallic)
		sm.set_shader_parameter("alpha", 1.0)
		if has_em:
			sm.set_shader_parameter("emission", emission)
			sm.set_shader_parameter("emission_energy", 1.8)
			sm.set_shader_parameter("mottling", 0.0)   # 眼睛等自发光件保持干净，不叠腐斑
		else:
			_decay_idx += 1
			var is_brute := kind == "brute"
			var mo := 0.55 if is_brute else 0.62
			var sc := 4.8 if is_brute else 6.8
			if _fine_mottle:
				mo *= 0.70
				sc *= 2.1
			sm.set_shader_parameter("mottling", mo)
			sm.set_shader_parameter("scale", sc)
			sm.set_shader_parameter("seed", Vector3(fmod(_decay_idx * 3.17, 31.0), fmod(_decay_idx * 5.31, 23.0), fmod(_decay_idx * 1.73, 29.0)))
		mats.append(sm)
		return sm
	# v0.43 主角材质分层：布料 / 皮革 / 金属 / 皮肤 各自走 surface_wear 空间着色器（叠加程序化纹理），
	# 调色板以外的颜色（武器件、特效件、自发光件）继续用普通 StandardMaterial3D。
	if not has_em and _pal_style.has(col):
		# 刀身/金属扣件的锈斑按件收一点：刀身保持亮钢带少量划痕，扣件中度氧化
		var dirt_v := 1.0
		if _pal.has("blade") and col == _pal["blade"]:
			dirt_v = 0.22
		elif _pal.has("metal") and col == _pal["metal"]:
			dirt_v = 0.55
		var wm := _wear_mat(col, int(_pal_style[col]), rough, metallic, dirt_v)
		mats.append(wm)
		return wm
	var m := StandardMaterial3D.new()
	m.albedo_color = col
	m.roughness = rough
	m.metallic = metallic
	if has_em:
		m.emission_enabled = true
		m.emission = emission
		m.emission_energy_multiplier = 1.8
	mats.append(m)
	return m


## v0.43 生成一件材质分层用的 ShaderMaterial（style：0 布料 / 1 皮革 / 2 金属 / 3 皮肤）
func _wear_mat(col: Color, style: int, rough: float, metallic: float, dirt: float = 1.0) -> ShaderMaterial:
	if _wear_shader == null:
		_wear_shader = load(WEAR_SHADER_PATH)
	var sm := ShaderMaterial.new()
	sm.shader = _wear_shader
	sm.set_shader_parameter("base_color", col)
	sm.set_shader_parameter("style", style)
	sm.set_shader_parameter("roughness_v", rough)
	sm.set_shader_parameter("metallic_v", metallic)
	sm.set_shader_parameter("dirt", dirt)
	# v0.45 导数凹凸强度按材质：布料 0（屏幕空间导数在低像素密度下会把布纹打花，布料改由固有色织纹+接触阴影表现）/ 皮革 0.010 / 金属 0.007 / 皮肤 0.004；朝下接触阴影 0.22
	var bump_v := 0.0
	if style == 1:
		bump_v = 0.010
	elif style == 2:
		bump_v = 0.007
	elif style == 3:
		bump_v = 0.004
	sm.set_shader_parameter("bump_strength", bump_v)
	sm.set_shader_parameter("ao_strength", 0.22)
	return sm


## v0.45 收肩：内衬短袖的两个肩部鼓包（|x|>0.20 的袖山区域）沿肩球中心压扁收窄，去掉"泡泡袖"轮廓。
## 只改 mesh 顶点的静止位置（MeshDataTool 原地改），蒙皮权重/骨骼/其它 surface 都不动。
func _slim_garment_sleeves(inst: Node) -> void:
	if inst == null:
		return
	if inst is MeshInstance3D:
		var mi := inst as MeshInstance3D
		if mi.mesh == null:
			return
		for si in mi.mesh.get_surface_count():
			var bm := mi.mesh.surface_get_material(si)
			if bm == null or bm.resource_name.to_lower().find("tee") < 0:
				continue
			var mdt := MeshDataTool.new()
			if mdt.create_from_surface(mi.mesh, si) != OK:
				continue
			for vi in mdt.get_vertex_count():
				var v: Vector3 = mdt.get_vertex(vi)
				var ax: float = absf(v.x)
				if ax <= 0.20:
					continue
				var t: float = smoothstep(0.20, 0.31, ax)
				var sx: float = signf(v.x)
				var cy: float = 1.360   # 袖山中心高度（模型空间）
				v.z *= 1.0 - 0.17 * t
				v.y = cy + (v.y - cy) * (1.0 - 0.12 * t)
				v.x -= sx * 0.014 * t
				mdt.set_vertex(vi, v)
			mdt.commit_to_surface(mi.mesh, si)
		return
	for ch in inst.get_children():
		_slim_garment_sleeves(ch)


## v0.43 给蒙皮服装 GLB（工装背心 + 内衬短袖）的每个表面套上材质分层着色器（颜色沿用 GLB 里自带材质色）
func _apply_wear_to_garment(inst: Node) -> void:
	if inst == null:
		return
	if inst is MeshInstance3D:
		var mi := inst as MeshInstance3D
		if mi.mesh == null:
			return
		for si in mi.mesh.get_surface_count():
			var bm := mi.mesh.surface_get_material(si)
			var bcol := Color(0.45, 0.45, 0.42)
			var brough := 0.9
			var bmetal := 0.0
			var mname := ""
			if bm is BaseMaterial3D:
				var b3 := bm as BaseMaterial3D
				bcol = b3.albedo_color
				brough = b3.roughness
				bmetal = b3.metallic
				mname = b3.resource_name.to_lower()
			var st := 0
			if mname.find("metal") >= 0 or bmetal > 0.3:
				st = 2
			elif mname.find("leather") >= 0:
				st = 1
			mi.set_surface_override_material(si, _wear_mat(bcol, st, brough, bmetal))
	for ch in inst.get_children():
		_apply_wear_to_garment(ch)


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


func play_attack(dur: float = 0.42, mode: String = "slash", variant: int = -1) -> void:
	if kind != "player" and mode == "slash":
		var nset: int = (Z_ATK_BRUTE if kind == "brute" else Z_ATK_WALKER).size()
		var nv: int = variant if variant >= 0 else randi() % nset
		if variant < 0 and nset > 1 and nv == _z_atk_last:
			nv = (nv + 1 + randi() % (nset - 1)) % nset
		z_atk_v = nv % nset
		_z_atk_last = z_atk_v
	if mode == "slash" and kind == "player":
		# v0.86.4 单手刀（柴刀/撬棍/火把等）只在 3 套单手挥砍里轮换，不再轮到双手大砍刀/长刀套组——柴刀用双手套组左拳硬贴右拳、刀横在腹前，俯视像反手把刀往自己肚子上插
		var sh_sets: int = 3 if weapon_kind in ["machete", "crowbar", "torch", "unarmed"] else SLASH_SETS.size()
		if _slash_gap > 1.6:
			slash_v = 0
		else:
			slash_v = (slash_v + 1) % sh_sets
		_slash_gap = 0.0
	attack_mode = mode
	attack_t = dur
	attack_dur = dur


# 当前挥砍的刃光类型："V" 竖劈(身前正中) / "L" 往左扫 / "R" 往右斜劈
func slash_kind() -> String:
	return SLASH_KINDS[clampi(slash_v, 0, SLASH_KINDS.size() - 1)]


func play_hit() -> void:
	hit_t = 0.20


# ———————— v0.30 丧尸倒地躺平 / 趴地起身 ————————
# 姿势表 21 项：[躯干x,y,z, 头x,y,z, 左臂x,y,z, 左肘, 右臂x,y,z, 右肘, 左腿x,z, 左膝, 右腿x,z, 右膝, 根节点抬高]
# 符号口径：躯干/肢体 x 负 = 向前弯（驼背）；头 x 正 = 抬脸；腿 x 正 = 大腿前摆，膝负 = 小腿后折
# （第 26 项 [25] = 根节点 z 偏移，坐起时用）
const ZP_STAND := [-0.315, 0.08, 0.03, 0.126, 0.0, 0.10, 0.07, 0.0, -0.11, 0.30, 0.08, 0.0, 0.10, 0.30, 0.14, -0.035, -0.22, -0.11, 0.035, -0.06, -0.03, 0.0, 0.0, 0.0, 0.0, 0.0]
# 仰躺（瘫软）：身体略侧倒压向一侧、肩胯拧着；左臂甩到头顶上方摊开，右臂耷在身侧地上；左腿屈膝向外侧塌倒、右腿伸直略外撇，脚踝放松外翻
const ZP_SUPINE := [-0.10, 0.10, 0.08, 0.20, 0.42, 0.24, 0.03, 0.0, -0.26, 0.22, -0.04, 0.0, 0.22, 0.18, -0.03, -0.07, -0.05, -0.02, 0.07, -0.05, 0.075, 0.0, 0.04, -0.08, 0.08, 0.0]
# 仰躺发力（卷腹抬头准备坐起）：收下巴抬头、膝盖屈起往回收、双手撑向身侧地面
const ZP_CURL := [-0.45, 0.15, 0.12, 0.62, 0.40, 0.35, -0.25, 0.0, -0.50, 0.60, -0.15, 0.0, 0.50, 0.55, 0.55, -0.35, -0.95, 0.40, 0.20, -0.70, 0.145, 0.16, 0.12, -0.60, -0.50, 0.0]
# 坐起（屁股着地、腿伸在身前、双手在身后/身侧撑地）
const ZP_SIT := [-0.18, 0.05, 0.06, 0.34, -0.12, 0.16, -0.85, 0.0, -0.42, 0.30, -0.78, 0.0, 0.45, 0.28, 1.50, -0.10, -0.35, 1.40, 0.12, -0.55, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
# 翻身途中（侧卧蜷着）
const ZP_ROLL := [-0.16, 0.05, 0.0, 0.18, 0.20, 0.15, 0.60, 0.15, -0.22, 1.15, 0.55, 0.0, 0.25, 1.05, 0.42, -0.08, -0.85, 0.18, 0.05, -0.40, 0.140, 0.0, 0.0, -0.5, -0.4, 0.0]
# 趴地（瘫软）：上身略拧向一侧、头侧枕；左臂摊在头侧地上，右臂顺身侧略弯；左腿屈膝向外侧塌、右腿伸直，脚踝放松外翻
const ZP_PRONE := [0.06, 0.10, -0.06, 0.24, -0.55, -0.18, 0.04, 0.0, -0.78, 0.08, -0.03, 0.0, 0.28, 0.08, -0.03, -0.07, -0.05, -0.02, 0.07, -0.05, 0.075, 0.0, -0.03, -0.06, 0.06, 0.0]
const ZP_PUSH := [0.28, 0.0, 0.0, 0.50, 0.10, 0.12, 1.22, 0.0, -0.24, 0.18, 1.20, 0.0, 0.24, 0.15, 0.0, -0.12, -0.15, 0.06, 0.12, -0.10, 0.06, 0.0, 0.0, 0.0, 0.0, 0.0]
const ZP_KNEEL := [-0.10, 0.05, 0.03, 0.35, -0.05, 0.10, 0.75, 0.0, -0.22, 0.55, 0.55, 0.0, 0.22, 0.35, 1.25, -0.14, -1.60, 0.15, 0.12, -1.75, -0.30, 0.0, 0.0, 0.0, 0.0, 0.0]
const ZP_CROUCH := [-0.40, 0.05, 0.05, 0.32, 0.0, 0.12, 0.30, 0.0, -0.16, 0.35, 0.22, 0.0, 0.16, 0.45, 1.05, -0.14, -1.75, 0.95, 0.14, -1.65, -0.28, 0.0, 0.0, 0.0, 0.0, 0.0]
const ZP_FALL_S_MID := [-0.14, 0.06, 0.06, 0.26, 0.18, 0.16, 0.22, 0.05, -0.30, 0.40, 0.40, 0.0, 0.28, 0.55, 0.12, -0.06, -0.22, 0.08, 0.06, -0.16, 0.045, 0.03, 0.03, -0.02, 0.02, 0.0]
const ZP_FALL_P_MID := [-0.30, 0.0, 0.0, 0.32, 0.0, 0.05, 0.90, 0.05, -0.30, 0.35, 0.80, 0.0, 0.28, 0.35, 0.06, -0.06, -0.16, 0.04, 0.06, -0.12, 0.02, 0.0, 0.0, -0.02, 0.02, 0.0]
const Z_GETUP_PUSH_T := 0.32      # 撑起时躯干抬起的最大俯仰角（再大手臂够不到地）
const Z_GETUP_ROLL_T := 0.75      # 仰躺翻到趴地的时间

func play_down(mode: String = "supine", dur: float = 0.70) -> void:
	# 倒地：supine 后倒仰躺（像被击倒/装死），prone 前扑趴地（脸朝下）
	_down_state = "fall"
	_down_mode = mode
	_down_t = 0.0
	_down_dur = maxf(0.25, dur)
	_lie_seed = float(get_instance_id() % 131) * 0.37
	attack_t = -1.0
	hit_t = 0.0
	stagger_t = 0.0

func play_getup(dur: float = 3.2) -> void:
	# 趴地起身：若当前仰躺会先翻身到趴地；到位后双手撑地→收腿跪起→蹲起→站直（起身后朝向会转 180°，与真实翻身一致）
	if _down_state == "":
		_down_mode = "prone"
	_down_state = "getup"
	_down_t = 0.0
	_down_dur = maxf(1.2, dur)
	attack_t = -1.0

func _zpose_lerp(a: Array, b: Array, u: float) -> Array:
	var o: Array = []
	for i in a.size():
		o.append(lerpf(float(a[i]), float(b[i]), u))
	return o

func _zpose_apply(pose: Array, q: Quaternion) -> void:
	torso.rotation = Vector3(pose[0], pose[1], pose[2])
	head.rotation = Vector3(pose[3], pose[4], pose[5])
	arm_l.rotation = Vector3(pose[6], pose[7], pose[8])
	fore_l.rotation.x = pose[9]
	arm_r.rotation = Vector3(pose[10], pose[11], pose[12])
	fore_r.rotation.x = pose[13]
	leg_l.rotation = Vector3(pose[14], 0.0, pose[15])
	shin_l.rotation = Vector3(pose[16], 0.0, pose[23])
	leg_r.rotation = Vector3(pose[17], 0.0, pose[18])
	shin_r.rotation = Vector3(pose[19], 0.0, pose[24])
	if pelvis != null:
		pelvis.rotation = Vector3(0.0, float(pose[21]), float(pose[22]))
	if weapon != null:
		weapon.rotation = Vector3.ZERO
	var lf := 1.34 if kind == "brute" else 1.0   # 冲撞者体型更厚，躺地时抬高也按比例放大
	root_visual.position = Vector3(0.0, float(pose[20]) * (lf if float(pose[20]) > 0.0 else 1.0), float(pose[25]) if pose.size() > 25 else 0.0)
	root_visual.quaternion = q

func _q_pitch(a: float) -> Quaternion:
	return Quaternion(Vector3(1.0, 0.0, 0.0), a)

# 模型空间（脚底 y≈0、正前方 -Z）双腿解析 IK：给定左右脚踝落点，反算大腿/膝盖/鞋底姿态，脚底不打滑、不穿地
func _ik_leg_pair(ank_l: Vector3, ank_r: Vector3, q_root: Quaternion) -> void:
	_ik_one_leg(leg_l, shin_l, foot_l, ank_l, q_root)
	_ik_one_leg(leg_r, shin_r, foot_r, ank_r, q_root)

func _ik_one_leg(leg: Node3D, shin: Node3D, foot: Node3D, target_ank: Vector3, q_root: Quaternion) -> void:
	if leg == null or shin == null:
		return
	var l1 := shin.position.length()
	var l2 := foot.position.length() if foot != null else 0.405
	var hip_model := root_visual.position + q_root * leg.position
	var v := target_ank - hip_model
	var r := clampf(v.length(), 0.14, l1 + l2 - 0.004)
	var d_dir := v.normalized()
	var pole := q_root * Vector3(0.0, 0.0, -1.0)
	var p := pole - d_dir * pole.dot(d_dir)
	if p.length_squared() < 0.0001:
		p = Vector3(0.0, 1.0, 0.0) - d_dir * d_dir.y
	p = p.normalized()
	var cos_a := clampf((l1 * l1 + r * r - l2 * l2) / (2.0 * l1 * r), -1.0, 1.0)
	var sin_a := sqrt(maxf(0.0, 1.0 - cos_a * cos_a))
	var t_dir := (d_dir * cos_a + p * sin_a).normalized()
	var knee_pos := hip_model + t_dir * l1
	var s_dir := (hip_model + d_dir * r - knee_pos).normalized()
	var t_root := (q_root.inverse() * t_dir).normalized()
	var s_root := (q_root.inverse() * s_dir).normalized()
	var x_ax := -t_root.cross(s_root)
	if x_ax.length_squared() < 0.000001:
		x_ax = Vector3(1.0, 0.0, 0.0)
	x_ax = x_ax.normalized()
	var y_ax := -t_root
	var z_ax := x_ax.cross(y_ax).normalized()
	var b := Basis(x_ax, y_ax, z_ax)
	leg.basis = b
	var k_ang := -t_root.angle_to(s_root)
	shin.rotation = Vector3(k_ang, 0.0, 0.0)
	if foot != null:
		var shin_in_model := Basis(q_root) * b * Basis(Vector3(1.0, 0.0, 0.0), k_ang)
		foot.basis = shin_in_model.inverse()

# 按「髋线高度 Hp、髋线前后位置 Pz（模型系，负=前）」摆放 root_visual，使骨盆精确落到指定位置
func _place_hips(q_root: Quaternion, hp: float, pz: float, px: float = 0.0) -> void:
	var pv := q_root * Vector3(0.0, 0.9, 0.0)
	root_visual.position = Vector3(px - pv.x, hp - pv.y, pz - pv.z)

func _lie_roll(is_sup: bool) -> float:
	return 0.16 if is_sup else -0.08

func _lie_q(is_sup: bool, extra_roll: float = 0.0) -> Quaternion:
	return Quaternion(Vector3(0.0, 0.0, 1.0), _lie_roll(is_sup) + extra_roll) * _q_pitch(1.52 if is_sup else -1.52)

func _process_down(delta: float) -> void:
	_t += delta
	if _shadow != null:
		_shadow.visible = false
	var sgn_x := Vector3(1.0, 0.0, 0.0)
	if _down_state == "fall":
		_down_t += delta
		var u := clampf(_down_t / _down_dur, 0.0, 1.0)
		var e := 1.0 - pow(1.0 - u, 2.4)
		var is_sup := _down_mode == "supine"
		var q := Quaternion.IDENTITY.slerp(_lie_q(is_sup), e)
		var mid: Array = ZP_FALL_S_MID if is_sup else ZP_FALL_P_MID
		var tgt: Array = ZP_SUPINE if is_sup else ZP_PRONE
		var pose: Array
		if e < 0.42:
			pose = _zpose_lerp(ZP_STAND, mid, smoothstep(0.0, 0.42, e))
		else:
			pose = _zpose_lerp(mid, tgt, smoothstep(0.42, 1.0, e))
		# 着地瞬间轻微回弹（躯干/头被地面磕一下）
		if e >= 0.82:
			var b := sin((e - 0.82) / 0.18 * PI) * 0.10
			pose[0] = float(pose[0]) + b
			pose[3] = float(pose[3]) - b * 0.8
		_zpose_apply(pose, q)
		if u >= 1.0:
			_down_state = "lie"
			_down_t = 0.0
	elif _down_state == "lie":
		_down_t += delta
		var is_sup := _down_mode == "supine"
		var target: Array = ZP_SUPINE if is_sup else ZP_PRONE
		var pose: Array = target.duplicate()
		# 躺地微动：胸口起伏、头慢慢偏一下、偶尔一条腿/手指抽一下（不是完全静止的模型）
		var lt := _down_t + _lie_seed
		var br := sin(lt * 1.35)
		var roll := sin(lt * 0.5) * 0.10
		var jerk := maxf(0.0, sin(lt * 1.7) - 0.90) * 4.0
		var twitch := maxf(0.0, sin(lt * 2.9 + 1.3) - 0.94) * 6.0
		pose[0] = float(pose[0]) + br * 0.018
		pose[3] = float(pose[3]) + br * 0.02
		pose[5] = float(pose[5]) + roll
		pose[4] = float(pose[4]) + sin(lt * 0.37) * 0.06
		pose[13] = float(pose[13]) + jerk * 0.55   # 右前臂手指抽动
		pose[17] = float(pose[17]) + jerk * 0.04   # 右腿轻微抽一下（保持伸直）
		pose[19] = float(pose[19]) - jerk * 0.10
		pose[9] = float(pose[9]) + twitch * 0.25
		# 缓慢地往一侧又塌一点（身体侧倒角度慢慢变化），别像板子一样定住
		pose[2] = float(pose[2]) + sin(lt * 0.31) * 0.035
		pose[22] = float(pose[22]) + sin(lt * 0.31) * 0.03
		_zpose_apply(pose, _lie_q(is_sup, sin(lt * 0.31) * 0.035))
	elif _down_state == "getup":
		_down_t += delta
		var sup0 := _down_mode == "supine"
		var q_prone := _q_pitch(-1.52)
		if sup0:
			# v0.33：正常仰躺起身——倒地/躺平腿伸直 → 屈膝脚跟拖回踩地 → 双手后撑坐起（脚不挪位）→ 前倾手推膝撑起下蹲 → 起身站定（小碎步归位）
			var total := maxf(0.8, _down_dur)
			var tt := clampf(_down_t / total, 0.0, 1.0)
			var pose: Array = ZP_SUPINE.duplicate()
			var theta := 1.52
			var roll := 0.14
			var hp := 0.155
			var pz := 0.80
			var ank_l := Vector3(-0.14, 0.048, -0.02)
			var ank_r := Vector3(0.14, 0.048, -0.02)
			if tt < 0.22:
				# 1) 屈膝抬膝，双脚底沿地面拖回到屁股前方踩实
				var u := smoothstep(0.0, 0.22, tt)
				pose = _zpose_lerp(ZP_SUPINE, ZP_CURL, u * 0.8)
				theta = lerpf(1.52, 1.40, u)
				roll = lerpf(0.14, 0.04, u)
				hp = lerpf(0.155, 0.15, u)
				pz = lerpf(0.80, 0.76, u)
				ank_l = Vector3(lerpf(-0.14, -0.17, u), 0.048, lerpf(-0.02, 0.36, u))
				ank_r = Vector3(lerpf(0.14, 0.17, u), 0.048, lerpf(-0.02, 0.36, u))
			elif tt < 0.50:
				# 2) 双手撑在身后地上把上身推坐起来；双脚踩住不动（膝朝上弯着）
				var u := smoothstep(0.22, 0.50, tt)
				pose = _zpose_lerp(ZP_CURL, ZP_SIT, u)
				pose[6] = lerpf(pose[6], -0.58, u)
				pose[8] = lerpf(pose[8], -0.28, u)
				pose[9] = lerpf(pose[9], 0.32, u)
				pose[10] = lerpf(pose[10], -0.55, u)
				pose[12] = lerpf(pose[12], 0.26, u)
				pose[13] = lerpf(pose[13], 0.30, u)
				pose[0] = lerpf(pose[0], -0.14, u)
				pose[3] = lerpf(pose[3], 0.30, u)
				theta = lerpf(1.40, 0.10, u)
				roll = lerpf(0.04, 0.0, u)
				hp = lerpf(0.15, 0.145, u)
				pz = lerpf(0.76, 0.68, u)
				ank_l = Vector3(-0.17, 0.048, 0.36)
				ank_r = Vector3(0.17, 0.048, 0.36)
			elif tt < 0.62:
				# 3) 坐稳一瞬，身体前倾、双手从身后收回搭上膝盖
				var u := smoothstep(0.50, 0.62, tt)
				pose = ZP_SIT.duplicate()
				pose[6] = lerpf(-0.58, 0.62, u)
				pose[8] = lerpf(-0.28, -0.14, u)
				pose[9] = lerpf(0.32, 0.38, u)
				pose[10] = lerpf(-0.55, 0.60, u)
				pose[12] = lerpf(0.26, 0.14, u)
				pose[13] = lerpf(0.30, 0.38, u)
				pose[0] = lerpf(-0.14, -0.34, u)
				pose[3] = lerpf(0.30, 0.22, u)
				theta = lerpf(0.10, -0.22, u)
				hp = lerpf(0.145, 0.22, u)
				pz = lerpf(0.68, 0.62, u)
				ank_l = Vector3(-0.17, 0.048, 0.36)
				ank_r = Vector3(0.17, 0.048, 0.36)
			elif tt < 0.80:
				# 4) 手推膝/大腿借力撑起到深蹲，脚仍然踩在原位
				var u := smoothstep(0.62, 0.80, tt)
				pose = ZP_CROUCH.duplicate()
				pose[0] = lerpf(-0.34, -0.36, u)
				pose[6] = lerpf(0.62, 0.92, u)
				pose[8] = -0.14
				pose[9] = lerpf(0.38, 0.52, u)
				pose[10] = lerpf(0.60, 0.88, u)
				pose[12] = 0.14
				pose[13] = lerpf(0.38, 0.52, u)
				theta = lerpf(-0.22, -0.40, u)
				hp = lerpf(0.22, 0.48, u)
				pz = lerpf(0.62, 0.52, u)
				ank_l = Vector3(-0.17, 0.048, 0.36)
				ank_r = Vector3(0.17, 0.048, 0.36)
			else:
				# 5) 伸髋伸膝站直；起身过程中左右脚先后小跨一步收回髋下，落地后精确回 ZP_STAND
				var u := smoothstep(0.80, 1.0, tt)
				pose = _zpose_lerp(ZP_CROUCH, ZP_STAND, u)
				pose[6] = lerpf(0.92, float(pose[6]), u)
				pose[9] = lerpf(0.52, float(pose[9]), u)
				pose[10] = lerpf(0.88, float(pose[10]), u)
				pose[13] = lerpf(0.52, float(pose[13]), u)
				theta = lerpf(-0.40, 0.0, u)
				hp = lerpf(0.48, 0.90, u)
				pz = lerpf(0.52, 0.0, u)
				var ul := clampf((tt - 0.80) / 0.10, 0.0, 1.0)
				var ur := clampf((tt - 0.88) / 0.10, 0.0, 1.0)
				var sl := smoothstep(0.0, 1.0, ul)
				var sr := smoothstep(0.0, 1.0, ur)
				ank_l = Vector3(lerpf(-0.17, -0.114, sl), 0.048 + sin(ul * PI) * 0.11, lerpf(0.36, 0.0, sl))
				ank_r = Vector3(lerpf(0.17, 0.114, sr), 0.048 + sin(ur * PI) * 0.11, lerpf(0.36, 0.0, sr))
			var q_s := Quaternion(Vector3(0.0, 0.0, 1.0), roll) * _q_pitch(theta)
			_zpose_apply(pose, q_s)
			pelvis.rotation = Vector3.ZERO
			_place_hips(q_s, hp, pz)
			_ik_leg_pair(ank_l, ank_r, q_s)
			if tt > 0.97:
				var ub := smoothstep(0.97, 1.0, tt)
				leg_l.rotation = leg_l.rotation.slerp(Vector3(float(pose[14]), 0.0, float(pose[15])), ub)
				shin_l.rotation = shin_l.rotation.slerp(Vector3(float(pose[16]), 0.0, float(pose[23])), ub)
				leg_r.rotation = leg_r.rotation.slerp(Vector3(float(pose[17]), 0.0, float(pose[18])), ub)
				shin_r.rotation = shin_r.rotation.slerp(Vector3(float(pose[19]), 0.0, float(pose[24])), ub)
				if foot_l != null:
					foot_l.rotation = foot_l.rotation.slerp(Vector3.ZERO, ub)
				if foot_r != null:
					foot_r.rotation = foot_r.rotation.slerp(Vector3.ZERO, ub)
			if _down_t >= _down_dur:
				root_visual.rotation = Vector3.ZERO
				root_visual.position = Vector3.ZERO
				if foot_l != null:
					foot_l.rotation = Vector3.ZERO
				if foot_r != null:
					foot_r.rotation = Vector3.ZERO
				shin_l.rotation.z = 0.0
				shin_r.rotation.z = 0.0
				_down_state = ""
				_down_mode = "prone"
				if _shadow != null:
					_shadow.visible = true
			return
		# —— 趴地起身：A 预备 → B 撑起 → C 收腿跪起 → D 蹲起 → E 站直 ——
		var total2 := maxf(0.5, _down_dur)
		var tp := clampf(_down_t / total2, 0.0, 1.0) * 3.15
		var phi := 0.0
		var pose2: Array
		if tp < 0.35:
			var u := smoothstep(0.0, 0.35, tp)
			pose2 = _zpose_lerp(ZP_PRONE, ZP_PRONE, u)
			pose2[3] = float(pose2[3]) + 0.10 * u
			phi = 0.0
		elif tp < 1.10:
			var u := smoothstep(0.35, 1.10, tp)
			pose2 = _zpose_lerp(ZP_PRONE, ZP_PUSH, u)
			phi = lerpf(0.0, Z_GETUP_PUSH_T, u)
		elif tp < 1.85:
			var u := smoothstep(1.10, 1.85, tp)
			pose2 = _zpose_lerp(ZP_PUSH, ZP_KNEEL, u)
			phi = lerpf(Z_GETUP_PUSH_T, 0.95, u)
		elif tp < 2.60:
			var u := smoothstep(1.85, 2.60, tp)
			pose2 = _zpose_lerp(ZP_KNEEL, ZP_CROUCH, u)
			phi = lerpf(0.95, 1.28, u)
		else:
			var u := smoothstep(2.60, 3.15, tp)
			pose2 = _zpose_lerp(ZP_CROUCH, ZP_STAND, u)
			phi = lerpf(1.28, 1.52, u)
		var roll_fade := _lie_roll(false) * (1.0 - smoothstep(0.0, 1.0, clampf(phi / 1.52, 0.0, 1.0)))
		var q := Quaternion(sgn_x, phi) * Quaternion(Vector3(0.0, 0.0, 1.0), roll_fade) * _q_pitch(-1.52)
		_zpose_apply(pose2, q)
		if _down_t >= _down_dur:
			root_visual.rotation = Vector3.ZERO
			root_visual.position = Vector3.ZERO
			if foot_l != null:
				foot_l.rotation = Vector3.ZERO
			if foot_r != null:
				foot_r.rotation = Vector3.ZERO
			shin_l.rotation.z = 0.0
			shin_r.rotation.z = 0.0
			_down_state = ""
			_down_mode = "prone"
			if _shadow != null:
				_shadow.visible = true

# v0.18 敌人被踢中：往后趔趄两步的踉跄（后仰、双臂前伸乱抓、两脚倒腾着后退）
func play_stagger(dur: float = 0.70) -> void:
	stagger_t = dur
	stagger_dur = maxf(0.05, dur)


func die() -> void:
	dead = true
	_dead_t = 0.0
	attack_t = -1.0
	hit_t = 0.0


func set_alpha(a: float) -> void:
	for m in mats:
		if m is ShaderMaterial:
			(m as ShaderMaterial).set_shader_parameter("alpha", a)
		elif m is StandardMaterial3D:
			var mm := m as StandardMaterial3D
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

	if _down_state != "":
		_process_down(delta)
		return

	_t += delta
	_update_gun_fx(delta)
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
	# v0.71 转身迈步：转身时把相对移动方向按 pivot_w 收回正前（腿走正向步行循环，不再用倒走/侧滑凑转身）
	var md_gait := move_dir
	if kind == "player" and pivot_w > 0.001:
		md_gait = lerpf(move_dir, 0.0, clampf(pivot_w, 0.0, 1.0))
	if kind == "player":
		var rk0 := clampf((r - 0.45) / 0.55, 0.0, 1.0)
		var ck0 := clampf(crouch_ratio, 0.0, 1.0)
		var nominal := lerpf(lerpf(3.4, 5.8, rk0), 1.8, ck0)
		# v0.69：走/跑改由 Mixamo 曲线驱动时，相位速率按「真实移速 / 一个步态周期脚走过的距离」算（不走样也不滑步）：
		#   Walk 一循环 1.69m、Standard_Run 一循环 3.13m；倒走/横移/蹲伏仍走原程序步态
		var w8p := _dir8_weights(md_gait)
		var cosd0: float = float(w8p[0]) - float(w8p[4]) + (float(w8p[1]) + float(w8p[7]) - float(w8p[3]) - float(w8p[5])) * 0.70710678
		var sind0: float = float(w8p[2]) - float(w8p[6]) + (float(w8p[1]) + float(w8p[3]) - float(w8p[5]) - float(w8p[7])) * 0.70710678
		var pm_ok := _pm_ready() and ck0 < 0.02 and cosd0 > 0.55 and absf(sind0) < 0.45
		if pm_ok:
			var loop_m := lerpf(float(_pm_bank["walk"]["loop_m"]), float(_pm_bank["run"]["loop_m"]), rk0)
			phase_speed = TAU * move_speed / maxf(loop_m, 0.2)
		else:
			phase_speed = lerpf(lerpf(15.5, 14.8, rk0), 12.4, ck0) * clampf(move_speed / maxf(nominal, 0.1), 0.0, 1.1)
		if pivot_w > 0.001:
			# 转身迈步节拍：每转 1 rad 推进约 2.2 rad 步态相位（180° ≈ 一个双步周期 = 两步），脚随转身交替迈步、不钉在地上滑
			phase_speed = lerpf(phase_speed, maxf(phase_speed, absf(turn_omega) * 2.2), clampf(pivot_w, 0.0, 1.0))
		if _mstate == "start":
			# 起步过渡前段压着步频：先蹬地前压，0.12s 后接上进循环（Mixamo 曲线按真实移速推相位，不再叠这层压速）
			if not pm_ok:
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
	# v0.68 军人站姿：两臂不再贴裤缝僵直下垂——肘微屈（左 24°/右 36°）、上臂略前收外展，持刀手自然把刀垂在身侧偏前
	var a_l := 0.10 + breathe_l * 0.010
	var a_r := 0.16 + breathe * 0.010
	var f_l := 0.42 + breathe_l * 0.014
	var f_r := 0.62 - breathe * 0.012
	var z_l := -0.14 - breathe_l * 0.012
	var z_r := 0.17 + breathe * 0.010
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
	var weapon_rot := GRIP_HOLD
	var root_x := 0.0
	var crouch_head := 0.0
	var run_head := 0.0     # 跑时埋头权重（v0.17：跑起来头略低、别平着头跑）
	var pelvis_yaw := 0.0
	var pelvis_roll := 0.0
	var z_head_roll := 0.0
	var z_head_yaw := 0.0
	var z_head_pitch := 0.0
	var z_twist := 0.0

	if kind == "player":
		# walk_k：0 站 → 1 走；run_k：0 走 → 1 跑；ck：0 站 → 1 蹲伏
		var walk_k := clampf(r / 0.45, 0.0, 1.0)
		var run_k := clampf((r - 0.45) / 0.55, 0.0, 1.0)
		var ck := clampf(crouch_ratio, 0.0, 1.0)
		run_head = run_k * walk_k
		var u_raw := fposmod(ph / TAU, 1.0)
		# —— 8 方向 blend space：把本地移动方向分到 8 个方向通道，取加权后的前后/左右分量 ——
		var w8 := _dir8_weights(md_gait)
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
			# v0.68：停步收进新站姿（左脚在前、右脚在后微屈）——收脚末尾两膝再压一下缓冲，衔接待机不跳变
			pl.x = lerpf(pl.x, IDLE_HIP_L + 0.05 * dip, ws)
			pl.y = lerpf(pl.y, IDLE_KNEE_L + 0.34 * dip, ws)
			pr.x = lerpf(pr.x, IDLE_HIP_R - 0.04 * dip, ws)
			pr.y = lerpf(pr.y, IDLE_KNEE_R + 0.28 * dip, ws)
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
			# v0.68：脚尖外八（站立 7.5°、走路收到 2.3°）——军人站姿的「外八字」脚，腿不再里外一条线
			foot_l.rotation.y = lerpf(IDLE_FOOT_YAW, 0.04, walk_k)
			foot_r.rotation.y = -lerpf(IDLE_FOOT_YAW, 0.04, walk_k)
		# 躯干：前倾（跑步更大）+ 每步轻微点头 + 肩反向扭转 + 重心侧倾
		# v0.69：走路回到 v0.67 口径（v0.68 把上身压得太直只剩 2.9°，俯视看像被拎着走）；前倾约 4.3°，跑步 10.3°
		run_lean = -(0.045 + 0.105 * run_k) * walk_k - cos(2.0 * TAU * (u - 0.08)) * (0.008 + 0.024 * run_k) * walk_k
		run_lean -= lerpf(IDLE_LEAN, IDLE_WALK_LEAN, walk_k) * (1.0 - ck)
		run_twist = -cos(TAU * (u - 0.03)) * (0.085 + 0.105 * run_k) * walk_k
		torso_roll = -sin(TAU * u) * (0.030 - 0.008 * run_k) * walk_k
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
		# 左臂：走 前 0.52 / 后 0.44 → 跑 前 1.02 / 后 0.74 rad；右臂持刀略小：走 0.44 / 0.38 → 跑 0.88 / 0.64 rad
		# （v0.17 收：原来 1.32/0.96 的大幅摆臂在俯视角下甩得太急、像抽风，幅度收回约三成；同时跑步步频也降到 14.8，见 GAIT_RUN 注释）
		# v0.69：走路手臂回收成自然垂摆（v0.68 把肘屈到 50°+ 手抬到胸口，柴刀被顶到胸前斜指，像端枪/拳击架）
		var af_l := lerpf(0.36, 1.02, run_k)   # 左臂前摆幅度
		var ab_l := lerpf(0.32, 0.74, run_k)   # 左臂后摆幅度
		var af_r := lerpf(0.28, 0.88, run_k)   # 右臂持刀比左臂略小
		var ab_r := lerpf(0.24, 0.64, run_k)
		var am_l := 0.5 * (af_l + ab_l)
		var ad_l := 0.5 * (af_l - ab_l)
		var am_r := 0.5 * (af_r + ab_r)
		var ad_r := 0.5 * (af_r - ab_r)
		a_l = lerpf(a_l, 0.04, walk_k) + sl_e * (am_l + ad_l * sl_e)
		a_r = lerpf(a_r, 0.05, walk_k) + sr_e * (am_r + ad_r * sr_e) * walk_k   # 只在走/跑时摆臂，站立时=POSE_IDLE 的右臂
		# v0.69：走路肘弯收回自然垂摆（左 0.20–0.30、右 0.32–0.42 rad，小臂几乎贴在身侧前后摆）；跑步才屈肘 68–86°/64–80°
		var fl_walk := 0.20 + 0.10 * (0.5 + 0.5 * s_l)
		var fl_run := 1.34 + 0.16 * s_l
		f_l = lerpf(f_l, lerpf(fl_walk, fl_run, run_k), walk_k)
		var fr_walk := 0.32 + 0.10 * (0.5 + 0.5 * s_r)
		var fr_run := 1.26 + 0.14 * s_r
		f_r = lerpf(f_r, lerpf(fr_walk, fr_run, run_k), walk_k)
		# 横向内收（不随脚步放大）：肘贴肋侧，前摆时整条手臂往身前中线收（拳头到胸前中线），后摆回体侧只留一点外展
		var in_l := 0.10 + 0.34 * run_k    # 前摆内收幅度：走 0.10（手臂贴着体侧摆，不横过胸腹）→ 跑 0.44
		var in_r := 0.08 + 0.26 * run_k    # 右手持刀，幅度略小
		var z_l_move := -0.09 + 0.04 * run_k + in_l * maxf(0.0, sl_e) + 0.015 * maxf(0.0, -sl_e)
		var z_r_move := 0.09 - 0.04 * run_k - in_r * maxf(0.0, sr_e) - 0.015 * maxf(0.0, -sr_e)
		z_l = lerpf(z_l, z_l_move, walk_k)
		z_r = lerpf(z_r, z_r_move, walk_k)
		# 肩部参与（v0.15）：随同侧摆臂前后转 + 左右交替耸动（俯视角下肩线一动一静，别只剩小臂晃）
		var sh_k := walk_k * (0.45 + 0.55 * run_k)
		arm_l.position = Vector3(-0.254, 0.446 + 0.012 * sl_e * sh_k, -0.020 * sl_e * sh_k)
		arm_r.position = Vector3(0.254, 0.446 + 0.012 * sr_e * sh_k, -0.020 * sr_e * sh_k)
		# 两腿略分开（v0.69 回到窄步道 ±2.5–5.5cm，v0.68 的 ±6–8.5cm 外八太宽像企鹅）；站立仍按跨立外展
		leg_l_z = lerpf(IDLE_LEG_L_Z, -(0.025 + 0.030 * run_k), walk_k)
		leg_r_z = lerpf(IDLE_LEG_R_Z, (0.025 + 0.030 * run_k), walk_k)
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
			run_lean -= 0.14 * wst
			run_twist += 0.07 * wst
		# 停步刹车：身子微后仰抵消惯性
		run_lean += 0.07 * stop_ws
		# 重心随支撑腿左右挪（左腿支撑时重心偏左）+ 俯视角放大
		root_x = -sin(TAU * u) * (0.022 - 0.010 * run_k) * walk_k * TOPDOWN_AMP
		pelvis_roll = -sin(TAU * u) * (0.040 + 0.03 * run_k) * walk_k
		pelvis_yaw = cos(TAU * (u - 0.03)) * (0.050 + 0.05 * run_k) * walk_k
		# 柴刀随步伐滞后轻晃
		# 手腕稳定（v0.68）：直接按「刀身世界俯仰目标」反解手腕——待机/走 刀垂身侧略向前（约 21–23°），跑 收得更垂（约 17°，刀贴腿侧不乱甩）
		# 手臂俯仰之和（上臂+前臂）+ 躯干前倾是手当前的指向，手腕反向补齐到目标俯仰；限幅防止极端帧手腕反折
		var target_pitch := lerpf(lerpf(0.36, 0.40, walk_k), 0.30, run_k)
		hold_theta = clampf(target_pitch - (a_r + f_r + run_lean), -1.45, 0.4)
		weapon_rot = Vector3(hold_theta, 0.0, 0.0) + Vector3(sin(TAU * (u - 0.10)) * (0.030 + 0.012 * run_k) * walk_k, 0.0, sin(TAU * (u - 0.06)) * 0.035 * (1.0 - 0.5 * run_k) * walk_k)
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
			weapon_rot.x += 0.45 * ck
		# 待机（v0.68）：慢速重心左右转移（±2cm，5.4s 来回）+ 骨盆先偏、胸腔反向回一点 + 呼吸带动上身微起落；起步/蹲伏里淡出
		# 站着不再是一根焊死的杆子：胯在挪、胸在呼吸、头在扫（见下方 head.rotation.y 巡逻扫视）
		var idle_w := clampf(1.0 - r / 0.12, 0.0, 1.0) * (1.0 - ck)
		root_x += sway * 0.020 * idle_w
		torso_roll += sway * 0.012 * idle_w
		pelvis_roll += sway * 0.042 * idle_w
		run_lean += breathe * 0.008 * idle_w   # 呼吸时胸口随吸气略挺（约 0.5°，俯视下主要带动肩线/手臂，有生气不死板）
		run_twist += sin(_t * TAU / 7.3) * 0.028 * idle_w      # 慢速上身微转（像在打量四周）
		a_l += sin(_t * TAU / 7.3 + 0.6) * 0.030 * idle_w
		f_l += sin(_t * TAU / 7.3 + 0.9) * 0.035 * idle_w
		# —— v0.69 主角步态 Mixamo 覆盖（Walk/Standard_Run 离线重定向曲线）——
		# 只在「向前走/跑、不蹲、不倒走不横移、不在停步收脚」时生效（权重平滑过渡）；驱动腿、脚掌、骨盆起伏、躯干起伏；
		# 摆臂/持刀/持枪/采集/挥砍等上肢姿态不受影响（仍是程序 IK/关键帧，刀口、枪口、命中时机全保持不变）
		if _pm_ready():
			var dir_ok := smoothstep(0.60, 0.80, cosd) * (1.0 - smoothstep(0.45, 0.75, side_abs))
			var pm_t := walk_k * dir_ok * (1.0 - ck) * (1.0 - stop_ws)
			if _mstate == "stop":
				pm_t = 0.0
			_pm_w = move_toward(_pm_w, pm_t, delta / 0.12)
		else:
			_pm_w = 0.0
		if _pm_w > 0.001:
			var php := fposmod(run_phase / TAU, 1.0)
			# v0.70 腿相位对齐：重定向片段里左脚触地在 u≈0.29（走）/0.39（跑），不是 0。加 c0 偏移后
			# 「左脚落地 ↔ 右臂前摆 / 骨盆摆动 / 脚步声」才对得上；不加时腿比摆臂超前三成周期 = 顺拐（同侧手脚一起前伸），
			# 走路看着别扭又说不出哪不对，起步第一帧也会从腾空半蹲直接切进来
			var c0w := float(_pm_bank["walk"].get("c0", 0.0))
			var c0r := float(_pm_bank["run"].get("c0", 0.0))
			var vw := _pm_eval("walk", fposmod(php + c0w, 1.0))
			var vr := _pm_eval("run", fposmod(php + c0r, 1.0))
			var pw := _pm_w
			root_y = lerpf(root_y, lerpf(vw[0], vr[0], run_k), pw)
			leg_l_x = lerpf(leg_l_x, lerpf(vw[13], vr[13], run_k), pw)
			leg_l_z = lerpf(leg_l_z, lerpf(vw[14], vr[14], run_k), pw)
			shin_l_x = lerpf(shin_l_x, lerpf(vw[15], vr[15], run_k), pw)
			fl_a = lerpf(fl_a, lerpf(vw[16], vr[16], run_k), pw)
			leg_r_x = lerpf(leg_r_x, lerpf(vw[17], vr[17], run_k), pw)
			leg_r_z = lerpf(leg_r_z, lerpf(vw[18], vr[18], run_k), pw)
			shin_r_x = lerpf(shin_r_x, lerpf(vw[19], vr[19], run_k), pw)
			fr_a = lerpf(fr_a, lerpf(vw[20], vr[20], run_k), pw)
			if foot_l != null:
				foot_l.rotation.x = fl_a
				foot_r.rotation.x = fr_a
			# 躯干：胸前倾/拧转/侧倾吃 Mixamo 曲线（拧转/侧倾按俯视角增益放大一点，肩线晃动看得见）；
			# 跑步：Standard_Run 原片是冲刺——躯干前压 30–38°、扭转 ±25°，俯视角下像弓背猛冲盖住腿，
			# 按 run_k 把躯干量收回到军人跑姿口径（前倾约 11–13°、拧转 ±13°、侧倾减半），腿仍完全吃 Mixamo
			var run_trim := lerpf(1.0, 0.34, run_k)
			var run_trim_tw := lerpf(1.0, 0.45, run_k)
			var run_trim_rl := lerpf(1.0, 0.45, run_k)
			run_lean = lerpf(run_lean, lerpf(vw[1], vr[1] * run_trim, run_k), pw)
			run_twist = lerpf(run_twist, lerpf(vw[2], vr[2] * run_trim_tw, run_k) * 1.15, pw)
			torso_roll = lerpf(torso_roll, lerpf(vw[3], vr[3] * run_trim_rl, run_k) * TOPDOWN_AMP, pw)
		# 接触阴影随步伐轻微变化（v0.14）：支撑相略大略实、换步/腾空略小略虚；跟着重心左右挪
		var pulse := sin(2.0 * TAU * u)
		_sh_x = root_x * 0.85
		_sh_z = -sin(TAU * u) * 0.03 * walk_k
		_sh_scale = (1.0 + 0.08 * pulse * move_k) * (1.0 - 0.05 * run_k * move_k) * (1.0 + 0.03 * ck)
		_sh_strength = 0.52 + 0.08 * pulse * move_k + 0.008 * breathe * (1.0 - move_k)
	else:
		# —— 丧尸站立/行走（v0.21）：前倾驼背、左右不对称、一腿拖一腿迈、骨盆大幅甩摆、卡顿不均、站↔走 0.3s 缓冲 ——
		if not _z_init:
			_z_init = true
			_z_asym = 1.0 if (get_instance_id() % 2 == 0) else -1.0
			_z_seed = float(get_instance_id() % 997) * 0.1371
			_z_stutter_cd = 2.4 + fmod(_z_seed, 1.0) * 2.4
		var is_brute := kind == "brute"
		var rnd1: float = fposmod(sin(_t * 12.9898 + _z_seed * 3.1) * 43758.5453, 1.0)
		# 站↔走缓冲：先重心前移/前倾加深，再拖出第一步；停步同样缓回
		var z_tgt := clampf(r * 1.5, 0.0, 1.0)
		_z_move = move_toward(_z_move, z_tgt, delta / (0.38 if is_brute else 0.30))
		var g := smoothstep(0.20, 0.92, _z_move)
		# 停顿/卡顿（3–6s 一次，卡 0.28–0.44s）+ 偶尔突然快一步
		_z_stutter_cd -= delta
		if _z_stutter_cd <= 0.0:
			_z_stutter_cd = 3.0 + rnd1 * 3.0
			if _z_move > 0.4 and _z_chase < 0.5:      # 追击时埋头往前扑，不停顿
				_z_stutter_t = 0.28 + rnd1 * 0.16
		var adv := 1.0
		if _z_stutter_t > 0.0:
			_z_stutter_t -= delta
			adv = 0.0
		# 速度匹配（v0.23）：相位速率 = 2π × 真实移速 / 一个步态周期脚走过的距离 —— 脚不会在地上“划着走”
		_z_chase = move_toward(_z_chase, chase_target, delta / 0.35)
		var spd_ref := 1.35 if is_brute else 1.9
		var gs := ground_speed
		if gs < 0.05:
			gs = spd_ref * lerpf(0.42, 1.0, _z_chase)
		var hip_amp := lerpf(0.40, 0.52, _z_chase)
		var drag_amp := lerpf(0.17, 0.30, _z_chase)
		var stride := 2.0 * 0.86 * (sin(hip_amp) + 0.85 * sin(drag_amp))
		var cad_base := TAU * gs / maxf(stride, 0.35)
		var cad := cad_base * (1.0 + 0.09 * sin(_t * 0.63 + _z_seed) + 0.06 * sin(_t * 1.71 + _z_seed * 2.3))
		cad *= 1.0 + 0.20 * maxf(0.0, sin(_t * 0.83 + _z_seed * 4.7))
		_z_phase += delta * cad * adv * g
		if _zm_ready():
			_zm_ph_w = fposmod(_zm_ph_w + delta * adv * g * gs / maxf(float(_zm_bank["walk"]["loop_m"]), 0.2), 1.0)
			_zm_ph_c = fposmod(_zm_ph_c + delta * adv * g * gs / maxf(float(_zm_bank["chase"]["loop_m"]), 0.2), 1.0)
		var zp := _z_phase
		var wob := sin(_t * TAU / 3.4 + _z_seed)        # 2–4s 缓慢摇晃
		var wob2 := sin(_t * TAU / 2.7 + _z_seed * 1.7)
		# 追人权重（0 闲逛 → 1 追击）：追击时步频加快、步幅拉大、前倾更深、双臂往前够、摆幅更大，不再停顿
		var c := _z_chase * g
		var front_l := _z_asym > 0.0                   # 站姿：前腿；走姿：迈步腿
		# —— 腿：一腿迈（前摆 0.40~0.52 / 后摆、摆动时屈膝），另一腿拖地擦行（小摆幅、几乎不屈膝；追击时被带着抬一点）——
		var c_step := maxf(0.0, cos(zp))
		var hip_step := lerpf(0.40, 0.52, c) * sin(zp) - 0.03
		var knee_step := -(0.10 + lerpf(0.55, 0.68, c) * c_step * c_step + 0.06 * c)
		var hip_drag := lerpf(0.17, 0.30, c) * sin(zp + 2.6) - lerpf(0.07, 0.10, c)
		var knee_drag := -(0.06 + lerpf(0.10, 0.30, c) * maxf(0.0, sin(zp + 2.2)))
		var hl := 0.0
		var hr := 0.0
		var kl := 0.0
		var kr := 0.0
		if front_l:
			hl = lerpf(0.14, hip_step, g)
			kl = lerpf(-0.22, knee_step, g)
			hr = lerpf(-0.11, hip_drag, g)
			kr = lerpf(-0.06, knee_drag, g)
		else:
			hr = lerpf(0.14, hip_step, g)
			kr = lerpf(-0.22, knee_step, g)
			hl = lerpf(-0.11, hip_drag, g)
			kl = lerpf(-0.06, knee_drag, g)
		leg_l_x = hl
		leg_r_x = hr
		shin_l_x = kl
		shin_r_x = kr
		leg_l_z = -0.035 - (0.055 if is_brute else 0.0)
		leg_r_z = 0.035 + (0.055 if is_brute else 0.0)
		# —— 骨盆/躯干：靠惯性甩着走，大幅左右摇摆；追击时甩得更狠 ——
		var sw_amp := (1.28 if is_brute else 1.0) * (1.0 + 0.30 * c)
		pelvis_yaw = 0.05 * _z_asym * (1.0 - g) + 0.170 * sin(zp) * g
		pelvis_roll = (0.062 * _z_asym + wob * 0.022) * (1.0 - g) + 0.120 * sin(zp + 0.55) * sw_amp * g
		torso_roll = (wob2 * 0.030 + 0.032 * _z_asym) * (1.0 - g) + (-0.080 * sin(zp + 0.55) * sw_amp) * g
		z_twist = -0.10 * sin(zp) * g * (1.0 + 0.25 * c)
		root_x = (0.030 * _z_asym + wob * 0.016) * (1.0 - g) + 0.055 * sin(zp + 0.55) * sw_amp * g
		root_y = -0.030 - 0.028 * g + absf(sin(zp)) * lerpf(0.030, 0.052, c) * g + wob * 0.004 - 0.022 * clampf(_z_stutter_t / 0.3, 0.0, 1.0)
		run_lean = -(0.015 + 0.075 * _z_move + 0.045 * c)   # 合 hunch 0.30 → 待机 18°、闲逛 22°、追击 25°
		# —— 手臂：闲逛一侧略抬一侧垂着被动晃；追击时双臂都抬起来往前够（前伸一侧更高），仍是滞后被动晃 ——
		var lift_l := not front_l
		var pa := zp - 0.9
		var swing_drop := lerpf(0.11, 0.22, c) * sin(pa)
		var swing_lift := lerpf(0.16, 0.26, c) * sin(pa - 0.5)
		var z_w := 0.14 if is_brute else 0.0
		var a_lift := lerpf(0.42, 0.95, c)
		var a_drop := lerpf(0.05, 0.55, c)
		var f_lift := lerpf(0.58, 0.55, c)
		var f_drop := lerpf(0.26, 0.70, c)
		if lift_l:
			a_l = lerpf(0.07 + wob * 0.02, a_lift + swing_lift, g)
			f_l = lerpf(0.37, f_lift, g)
			z_l = lerpf(-0.11 - z_w, -0.18 - z_w, g)
			a_r = lerpf(0.05 - wob2 * 0.018, a_drop + swing_drop, g)
			f_r = lerpf(0.26, f_drop, g)
			z_r = lerpf(0.06 + z_w, 0.08 + z_w, g)
		else:
			a_r = lerpf(0.07 + wob * 0.02, a_lift + swing_lift, g)
			f_r = lerpf(0.37, f_lift, g)
			z_r = lerpf(0.11 + z_w, 0.18 + z_w, g)
			a_l = lerpf(0.05 - wob2 * 0.018, a_drop + swing_drop, g)
			f_l = lerpf(0.26, f_drop, g)
			z_l = lerpf(-0.06 - z_w, -0.08 - z_w, g)
		# —— 头颈：歪斜 5°~15°，随步伐晃动，下巴微低；追击时探头更凶一点 ——
		z_head_roll = (0.11 * _z_asym + wob * 0.035) * (1.0 - g) + (0.12 * _z_asym + 0.055 * sin(zp + 0.8) + 0.03 * sin(zp * 2.0 + 0.3)) * g
		z_head_yaw = 0.06 * sin(zp + 0.4) * g + wob2 * 0.03 * (1.0 - g)
		z_head_pitch = -(0.085 + 0.02 * _z_move) + 0.035 * c + 0.025 * sin(zp * 2.0 + 0.6) * g + 0.03 * maxf(0.0, sin(_t * 0.7 + _z_seed)) * (1.0 - g)
		# v0.65 Mixamo 驱动（移动时生效，站立仍是原程序化待机）：腿/躯干/头/手臂取 Sad_Walk→Swagger_Walk 的关节曲线，按 g 淡入
		if _zm_ready():
			var zm_wk := _zm_eval("walk", _zm_ph_w)
			var zm_ch := _zm_eval("chase", _zm_ph_c)
			var zm := PackedFloat32Array()
			zm.resize(21)
			for zi in range(21):
				zm[zi] = lerpf(zm_wk[zi], zm_ch[zi], c)
			var zm_b := g
			leg_l_x = lerpf(leg_l_x, zm[13], zm_b)
			leg_l_z = lerpf(leg_l_z, zm[14], zm_b)
			shin_l_x = lerpf(shin_l_x, zm[15], zm_b)
			leg_r_x = lerpf(leg_r_x, zm[17], zm_b)
			leg_r_z = lerpf(leg_r_z, zm[18], zm_b)
			shin_r_x = lerpf(shin_r_x, zm[19], zm_b)
			root_y = lerpf(root_y, zm[0], zm_b)
			# 额外前倾：Mixamo 原片躯干偏直（追击尤其），按闲逛 -4°/追击 -23° 再压一点，头颈留一点抬起看向前
			var zm_lean := lerpf(run_lean - hunch, zm[1] + lerpf(-0.07, -0.40, c), zm_b)
			run_lean = zm_lean + hunch
			var zm_tw := lerpf(z_twist, zm[2], zm_b)
			z_twist = zm_tw
			torso_roll = lerpf(torso_roll, zm[3], zm_b)
			z_head_pitch = lerpf(z_head_pitch, zm[4] + zm_lean * 0.28, zm_b)
			z_head_yaw = lerpf(z_head_yaw, zm[5] + zm_tw * 0.55, zm_b)
			z_head_roll = lerpf(z_head_roll, zm[6], zm_b)
			a_l = lerpf(a_l, zm[7], zm_b)
			z_l = lerpf(z_l, zm[8], zm_b)
			f_l = lerpf(f_l, zm[9], zm_b)
			a_r = lerpf(a_r, zm[10], zm_b)
			z_r = lerpf(z_r, zm[11], zm_b)
			f_r = lerpf(f_r, zm[12], zm_b)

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

	_update_hair(delta)
	# 身体起伏 + 呼吸 + 转身内倾（不转时回正）
	root_visual.position.y = root_y
	root_visual.position.x = root_x
	root_visual.position.z = 0.0
	root_visual.rotation.x = 0.0
	root_visual.rotation.z = turn_lean

	fore_l.rotation.x = f_l
	fore_r.rotation.x = f_r

	# 躯干
	var lean := run_lean - hunch
	var twist := run_twist + z_twist
	if hit_t > 0.0:
		hit_t -= delta
		lean += 0.22 * sin(clampf(hit_t / 0.20, 0.0, 1.0) * PI)

	var posed := false
	_slash_gap += delta
	if attack_t > 0.0:
		attack_t -= delta
		var p := 1.0 - clampf(attack_t / attack_dur, 0.0, 1.0)
		if attack_mode == "kick" and kind == "player":
			# v0.18 踢击 + 后空翻退两步：整段动作自带全部关节/根节点姿势，不走 _apply_action_pose
			_act_w = move_toward(_act_w, 0.0, delta / 0.10)
			_apply_kick_pose(p)
			posed = true
		elif attack_mode == "chop":
			# 采集循环中（chop_loop）每一刀首尾都停在准备站姿、权重保持 1，不再站直；
			# 结束/中断后处理下一刀时（chop_loop=false）按关键帧淡回待机
			var wc := 1.0 if chop_loop else _twohand_weight(p)
			_act_w = move_toward(_act_w, wc, delta / 0.14)
			_apply_action_pose(_sample_keys(CHOP_KEYS, p), _act_w)
			posed = true
		elif attack_mode == "pluck":
			# 徒手采麻动作在 _apply_surv_action_anims 里按 _pluck_w 快照插值，底层只维持轻微待机不播挥刀姿势
			_act_w = move_toward(_act_w, 0.0, delta / 0.12)
		elif attack_mode == "mine":
			var wm := 1.0 if chop_loop else _twohand_weight(p)
			_act_w = move_toward(_act_w, wm, delta / 0.12)
			if weapon_kind == "shovel":
				if p < 0.30:
					_dig_toss_done = false
				elif p >= 0.62 and not _dig_toss_done:
					_dig_toss_done = true
					_emit_shovel_toss_fx()
				_apply_shovel_dig_pose(_sample_keys(DIG_KEYS, p), _act_w)
			else:
				_apply_action_pose(_sample_keys(MINE_KEYS, p), _act_w)
			posed = true
		else:
			_act_w = move_toward(_act_w, 0.0, delta / 0.10)
			if kind != "player" and _zm_ready():
				# v0.65 丧尸攻击：Mixamo Zombie_Headbutt 重定向（起势0.30s→头槌0.45s→收势~1.0s），按 ATK_DUR 压缩，整段直接写关节
				_zm_apply_attack(p)
				posed = true
				if attack_t <= 0.0:
					_z_rec_t = 0.0
					_z_rec_ph = float(z_atk_v) * 1.91 + _z_seed * 0.7
			elif kind != "player":
				# 丧尸抓挠 + 咬（v0.25）：蓄势（收身抬爪、张嘴）→ 右爪斜着抓下 + 头猛地前探下咬（前腿跨出、躯干前压）→ 左爪补抓 → 收势，不是抬手往下砸
				var base_row: Array = [0.0, a_r, 0.0, z_r, a_l, 0.0, z_l, f_r, f_l, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
				var zsets: Array = Z_ATK_BRUTE if kind == "brute" else Z_ATK_WALKER
				var zk: Array = [base_row]
				zk.append_array(zsets[clampi(z_atk_v, 0, zsets.size() - 1)])
				zk.append(base_row)
				var ki := 0
				while ki < zk.size() - 2 and p > float(zk[ki + 1][0]):
					ki += 1
				var k0: Array = zk[ki]
				var k1: Array = zk[ki + 1]
				var ku := clampf((p - float(k0[0])) / (float(k1[0]) - float(k0[0])), 0.0, 1.0)
				ku = ku * ku * (3.0 - 2.0 * ku)
				var v: Array = []
				for ci in range(1, k0.size()):
					v.append(lerpf(float(k0[ci]), float(k1[ci]), ku))
				arm_r.rotation = Vector3(v[0], v[1], v[2])
				a_l = v[3]
				z_l = v[5]
				arm_l.rotation = Vector3(v[3], v[4], v[5])
				f_r = v[6]
				f_l = v[7]
				fore_r.rotation.x = f_r
				fore_l.rotation.x = f_l
				lean += v[8]
				twist += v[9]
				z_head_pitch += v[10]
				z_head_roll += v[11]
				leg_l.rotation.x += v[12]
				leg_r.rotation.x += v[13]
				shin_l.rotation.x += v[14]
				shin_r.rotation.x += v[15]
				root_visual.position.z += v[16]
				if attack_t <= 0.0:
					_z_rec_t = 0.0
					_z_rec_ph = float(z_atk_v) * 1.91 + _z_seed * 0.7
			else:
				if weapon_kind == "torch":
					# 火把专属单手抡棒挥打：从右肩外侧举起后拉到右耳后蓄力，往右前胸口高度斜抡，p≈0.375 命中后抬回高举（不扫脚踝不烧自己）
					var wt_t := smoothstep(0.0, 0.09, p) * (1.0 - smoothstep(0.76, 0.99, p))
					_apply_action_pose(_sample_keys(TORCH_SLASH_KEYS, p), wt_t)
				else:
					# 战斗挥砍（v0.17 重做）：主角用关键帧姿势（SLASH_KEYS），首尾用权重淡入淡出回待机/走路姿态
					var wsl := smoothstep(0.0, 0.10, p) * (1.0 - smoothstep(0.72, 0.995, p))
					_apply_action_pose(_sample_keys(SLASH_SETS[clampi(slash_v, 0, SLASH_SETS.size() - 1)], p), wsl)
				posed = true
	elif chop_loop and attack_mode == "mine":
		# 挖矿/挖掘两击之间保持屈膝俯身准备姿，不回笔直待机
		_act_w = move_toward(_act_w, 1.0, delta / 0.12)
		if weapon_kind == "shovel":
			_apply_shovel_dig_pose(DIG_READY, _act_w)
		else:
			_apply_action_pose(MINE_READY, _act_w)
		posed = true
	elif chop_loop and attack_mode == "chop":
		# 采集中两刀之间的空帧：保持屈膝前倾的准备站姿，绝不停回笔直待机
		_act_w = move_toward(_act_w, 1.0, delta / 0.12)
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
		if kind == "player":
			# 头：走/站保持 v0.67 的 35% 前倾补偿（v0.68 的 85% 把头抬得像梗着脖子）；待机扫视保留
			head.rotation.x = -lean * 0.35 + crouch_head - run_head * RUN_HEAD_DOWN - sin(2.0 * ph) * 0.015 * r
			# 待机巡逻：头慢慢左右扫视（±6° 慢扫 + ±4° 次频），跟着重心微偏；走路时收掉、只留随步伐的轻微稳定
			var idle_h := 1.0 - minf(1.0, r / 0.30)
			var scan_h := sin(_t * 0.34) * 0.105 + sin(_t * 0.19 + 1.1) * 0.065
			head.rotation.y = scan_h * idle_h - sway * 0.020 * idle_h - twist * 0.55
			# 转向跟随（v0.14 / v0.71）：眼头先看过去（turn_rem 领先）→ 胸肩带一点（≈7° 领转）→ 骨盆最后跟上（_om_hist 滞后）
			head.rotation.y += clampf(turn_rem, -0.9, 0.9) * 0.42 + turn_omega * 0.05
			torso.rotation.y += clampf(turn_rem, -0.8, 0.8) * 0.16 + float(_om_hist[0]) * 0.07
			if pelvis != null:
				pelvis.rotation = Vector3(0.0, pelvis_yaw - float(_om_hist[1]) * 0.08, pelvis_roll)
		else:
			# 丧尸：头颈前伸（靠驼背）+ 歪斜 + 随步晃动；下巴略低
			head.rotation.x = -lean * 0.28 + z_head_pitch
			head.rotation.y = z_head_yaw - twist * 0.55
			head.rotation.z = z_head_roll
			if pelvis != null:
				pelvis.rotation = Vector3(0.0, pelvis_yaw, pelvis_roll)

		# v0.18 被踢中后的趔趄（丧尸类）：上身后仰、双臂往前乱抓、两脚交替往后倒腾两步
		if stagger_t > 0.0:
			stagger_t -= delta
			var sq := 1.0 - clampf(stagger_t / stagger_dur, 0.0, 1.0)
			var env := sin(clampf(sq, 0.0, 1.0) * PI)
			torso.rotation.x = lean + 0.40 * env
			head.rotation.x -= 0.30 * env
			arm_l.rotation = Vector3(a_l + 1.10 * env, 0.0, z_l - 0.55 * env)
			arm_r.rotation = Vector3(a_r + 0.88 * env, 0.0, z_r + 0.62 * env)
			fore_l.rotation.x = f_l + 0.55 * env
			fore_r.rotation.x = f_r + 0.40 * env
			if sq < 0.5:
				leg_l.rotation.x = leg_l_x - 0.62 * env
				shin_l.rotation.x = shin_l_x - 0.85 * env
				leg_r.rotation.x = leg_r_x + 0.14 * env
				shin_r.rotation.x = shin_r_x - 0.26 * env
			else:
				leg_r.rotation.x = leg_r_x - 0.62 * env
				shin_r.rotation.x = shin_r_x - 0.85 * env
				leg_l.rotation.x = leg_l_x + 0.14 * env
				shin_l.rotation.x = shin_l_x - 0.26 * env

	_apply_gun_stance(delta)
	if not is_gun_equipped() and _switch_dip > 0.001:
		arm_r.rotation.x -= 0.32 * _switch_dip
		fore_r.rotation.x -= 0.22 * _switch_dip
	if kind == "player" and weapon_kind == "torch" and not posed and attack_t <= 0.0 and _act_w < 0.05:
		var tcc: Array = _torch_carry_parts()
		arm_r.basis = tcc[0] as Basis
		fore_r.rotation = Vector3(float(tcc[1]), 0.0, 0.0)
		weapon.basis = tcc[2] as Basis
	_apply_surv_action_anims(delta)
	if kind != "player":
		_apply_z_life_anims(delta)

	# 接触阴影每帧更新
	if _shadow != null:
		_shadow.position = Vector3(_sh_x, 0.022, _sh_z)
		_shadow.scale = Vector3(1.28 * _sh_scale, 1.0, 1.04 * _sh_scale)
		if _shadow_mat != null:
			_shadow_mat.set_shader_parameter("strength", clampf(_sh_strength, 0.0, 1.0))

	if kind == "player":
		_om_hist[1] = _om_hist[0]
		_om_hist[0] = turn_omega


# ———— v0.53 丧尸攻击后收势（LDoE/明日之后：回身直腰、松肘半抬爪戒备、喘气起伏、甩头环顾、重心倒换）+ 蹲地吃尸体 ————
# —— v0.65 Mixamo 动作曲线读取（JSON：每帧 21 个数：rootY,lean,twist,roll,headPitch,headYaw,headRoll,aLx,aLz,fLx,aRx,aRz,fRx,legLx,legLz,shinL,footL,legRx,legRz,shinR,footR）——
func _zm_ready() -> bool:
	if kind == "player":
		return false
	if not _zm_bank.is_empty():
		return true
	if not FileAccess.file_exists(ZM_PATH):
		return false
	var f := FileAccess.open(ZM_PATH, FileAccess.READ)
	if f == null:
		return false
	var j = JSON.parse_string(f.get_as_text())
	if typeof(j) != TYPE_DICTIONARY or not (j as Dictionary).has("walk"):
		return false
	_zm_bank = j
	return true


func _zm_eval(clip: String, phase: float) -> PackedFloat32Array:
	var data: Array = (_zm_bank[clip] as Dictionary)["data"]
	var n: int = data.size() - 1
	var x := fposmod(phase, 1.0) * float(n)
	var i0 := clampi(int(floor(x)), 0, maxi(n - 1, 0))
	var u := clampf(x - float(i0), 0.0, 1.0)
	var i1 := i0 + 1
	if i1 > n:
		i1 = 0
	var a: Array = data[i0]
	var b: Array = data[i1]
	var out := PackedFloat32Array()
	out.resize(21)
	for k in range(21):
		out[k] = lerpf(float(a[k]), float(b[k]), u)
	return out


func _pm_ready() -> bool:
	if not _pm_bank.is_empty():
		return true
	if not FileAccess.file_exists(PM_PATH):
		return false
	var f := FileAccess.open(PM_PATH, FileAccess.READ)
	if f == null:
		return false
	var j = JSON.parse_string(f.get_as_text())
	if typeof(j) != TYPE_DICTIONARY or not (j as Dictionary).has("walk") or not (j as Dictionary).has("run"):
		return false
	_pm_bank = j
	return true


func _pm_eval(clip: String, phase: float) -> PackedFloat32Array:
	var data: Array = (_pm_bank[clip] as Dictionary)["data"]
	var n: int = data.size() - 1
	var x := fposmod(phase, 1.0) * float(n)
	var i0 := clampi(int(floor(x)), 0, maxi(n - 1, 0))
	var u := clampf(x - float(i0), 0.0, 1.0)
	var i1 := i0 + 1
	if i1 > n:
		i1 = 0
	var a: Array = data[i0]
	var b: Array = data[i1]
	var out := PackedFloat32Array()
	out.resize(21)
	for k in range(21):
		out[k] = lerpf(float(a[k]), float(b[k]), u)
	return out


func _zm_apply_attack(p: float) -> void:
	var rows: Array = (_zm_bank["attack"] as Dictionary)["data"]
	var n: int = rows.size() - 1
	var x := clampf(p, 0.0, 1.0) * float(n)
	var i := clampi(int(floor(x)), 0, n - 1)
	var u := clampf(x - float(i), 0.0, 1.0)
	var a: Array = rows[i]
	var b: Array = rows[i + 1]
	var v := PackedFloat32Array()
	v.resize(21)
	for k in range(21):
		v[k] = lerpf(float(a[k]), float(b[k]), u)
	if p > 0.80:
		var tail := smoothstep(0.80, 1.0, p)
		var rest := _zm_eval("chase", 0.0)
		for k in range(21):
			v[k] = lerpf(v[k], rest[k], tail)
	torso.rotation = Vector3(v[1], v[2], v[3])
	head.rotation = Vector3(v[4], v[5], v[6])
	arm_l.rotation = Vector3(v[7], 0.0, v[8])
	fore_l.rotation.x = v[9]
	arm_r.rotation = Vector3(v[10], 0.0, v[11])
	fore_r.rotation.x = v[12]
	leg_l.rotation = Vector3(v[13], 0.0, v[14])
	shin_l.rotation.x = v[15]
	leg_r.rotation = Vector3(v[17], 0.0, v[18])
	shin_r.rotation.x = v[19]
	root_visual.position.y = v[0]
	root_visual.position.z = 0.0
	if pelvis != null:
		pelvis.rotation = Vector3.ZERO


func _apply_z_life_anims(delta: float) -> void:
	if _down_state != "":
		return
	_z_feed_w = move_toward(_z_feed_w, 1.0 if z_feeding else 0.0, delta / (0.38 if z_feeding else 0.34))
	if _z_rec_t >= 0.0:
		_z_rec_t += delta
		if _z_rec_t > _z_rec_dur:
			_z_rec_t = -1.0
	var rw := 0.0
	if _z_rec_t >= 0.0 and _z_stag_ok() and stagger_t <= 0.0:
		var u := clampf(_z_rec_t / _z_rec_dur, 0.0, 1.0)
		rw = smoothstep(0.0, 0.10, _z_rec_t) * (1.0 - smoothstep(0.66, 1.0, u))
		rw *= clampf(1.0 - _z_move * 1.5, 0.0, 1.0)
		rw *= (1.0 - _z_feed_w)
	if rw > 0.001:
		var t := _z_rec_t
		# 初期有一次明显的回身直腰回弹（收势甩过劲后立住），随后胸口快速喘息起伏
		var recoil := 0.16 * exp(-t * 6.5)
		var breath := sin(t * 16.5) * (0.055 * exp(-t * 0.9) + 0.018)
		var t_lean := -0.19 + recoil - breath   # 躯干比待机 -0.315 明显直起一些，轻微前后呼吸起伏
		var t_roll := 0.045 * sin(t * 3.1 + _z_rec_ph) + 0.04 * _z_asym
		torso.rotation.x = lerpf(torso.rotation.x, t_lean, rw)
		torso.rotation.y = lerp_angle(torso.rotation.y, twist_scan(t), rw)
		torso.rotation.z = lerpf(torso.rotation.z, t_roll, rw)
		# 头：不仰脖子，低头略压下巴有凶相，初期甩一下头，随后左右环顾找猎物
		var hp_x := -0.12 + 0.09 * sin(t * 19.0) * exp(-t * 4.0) + breath * 0.8
		var hp_y := 0.34 * sin(t * 3.6 + _z_rec_ph * 0.5) * (1.0 - exp(-t * 3.0))
		var hp_z := 0.14 * _z_asym + 0.10 * sin(t * 4.4)
		head.rotation = head.rotation.lerp(Vector3(hp_x, hp_y, hp_z), rw)
		# 手臂：从挥爪顶点松落回身前半抬戒备位（肘微屈 35°–42°，不再直挺贴裤缝也不硬前伸）
		var swing := sin(t * 16.5 - 0.6) * (0.045 * exp(-t * 0.8) + 0.012)
		var a_l_t := Vector3(0.30 + swing, 0.0, -0.15)
		var a_r_t := Vector3(0.34 - swing, 0.0, 0.18)
		arm_l.rotation = arm_l.rotation.lerp(a_l_t, rw)
		arm_r.rotation = arm_r.rotation.lerp(a_r_t, rw)
		fore_l.rotation.x = lerpf(fore_l.rotation.x, 0.64 + swing * 1.5, rw)
		fore_r.rotation.x = lerpf(fore_r.rotation.x, 0.58 - swing * 1.5, rw)
		# 重心在两脚间交替倒换 + 小幅不安分挪步感（防呆站雕像）
		var ws := sin(t * 2.9 + _z_rec_ph)
		leg_l.rotation.x = lerpf(leg_l.rotation.x, leg_l.rotation.x + 0.07 * ws, rw)
		leg_r.rotation.x = lerpf(leg_r.rotation.x, leg_r.rotation.x - 0.07 * ws, rw)
		root_visual.position.x += 0.035 * ws * rw

	_z_feed_event = false
	if z_feeding and _z_feed_w > 0.85:
		var prev_p := fposmod(_z_feed_t / Z_FEED_PERIOD, 1.0)
		var next_p := fposmod(( _z_feed_t + delta ) / Z_FEED_PERIOD, 1.0)
		for ev_ph in [0.075, 0.24, 0.365]:
			var crossed := (prev_p <= float(ev_ph) and next_p >= float(ev_ph)) or (prev_p > next_p and (next_p >= float(ev_ph) or prev_p <= float(ev_ph)))
			if crossed:
				_z_feed_event = true
				break
	if _z_feed_w > 0.0005:
		_z_feed_t += delta
		if weapon != null:
			weapon.rotation = Vector3.ZERO
		_ensure_meat_chunk()
		var params_f := _z_feed_params()
		var before_f := _snap_pose()
		_pose_z_feed(params_f)
		_blend_snap(before_f, _snap_pose(), _z_feed_w)
		if _meat_chunk != null:
			var ma := float(params_f.get("meat", 0.0)) * smoothstep(0.5, 0.95, _z_feed_w)
			_meat_chunk.visible = ma > 0.03
			_meat_chunk.scale = Vector3.ONE * maxf(ma, 0.01)
	elif _meat_chunk != null:
		_meat_chunk.visible = false

func _z_stag_ok() -> bool:
	return _z_rec_t >= 0.0

func twist_scan(t: float) -> float:
	return 0.10 * sin(t * 2.8 + _z_rec_ph)


# 蹲地吃尸体：双脚站在尸体两侧踩实，身体深蹲前倾，双手按尸体胸腹撕扯 → 抬头仰脖咀嚼送肉 → 左右张望喘气
# 闭合周期 Catmull-Rom 关键帧表：[ph, lean, hip_y, hip_z, head_wp, head_yaw, head_roll, twist, roll, w_mouth, pull]
# 12 个控制点均匀分布在一个 3.0s 周期上，首尾闭合连续（一阶导也连续），彻底消除循环边界单帧瞬移
const Z_FEED_KEYS := [
	[0.00, -1.28, 0.31, 0.13, -1.54, 0.00, 0.08, 0.00, 0.00, 0.00, 0.03],    # 0 埋头撕咬基准（嘴贴胸口肉）
	[1.0/12.0, -1.33, 0.29, 0.12, -1.62, -0.08, 0.22, 0.04, 0.03, 0.00, 0.00], # 1 深低头咬进肉里
	[2.0/12.0, -1.19, 0.32, 0.16, -1.40, 0.12, -0.14, -0.06, -0.04, 0.00, 0.16],# 2 第1次往后往上拽肉扯开
	[3.0/12.0, -1.34, 0.29, 0.12, -1.63, -0.10, 0.20, 0.05, 0.03, 0.00, 0.01], # 3 再低头咬紧
	[4.0/12.0, -1.17, 0.32, 0.16, -1.37, 0.14, -0.18, -0.07, -0.05, 0.00, 0.18],# 4 用力撕扯拽下肉块（后接撕下）
	[5.0/12.0, -0.98, 0.35, 0.10, -0.80, 0.06, -0.10, -0.04, 0.00, 0.55, 0.12],# 5 肉块已撕下离胸，头手一起抬离
	[6.0/12.0, -0.74, 0.38, 0.10, -0.34, 0.00, -0.06, 0.00, 0.00, 1.00, 0.05], # 6 肉送到嘴唇
	[7.0/12.0, -0.64, 0.38, 0.10, -0.10, 0.05, -0.08, 0.02, 0.00, 0.96, 0.02], # 7 手停在嘴边送食咀嚼咽下
	[8.0/12.0, -0.62, 0.38, 0.10, -0.02, 0.28, 0.04, 0.06, 0.02, 0.15, 0.02],  # 8 咽下后手才放下、视线抬起
	[9.0/12.0, -0.60, 0.38, 0.10, 0.02, 0.44, 0.10, 0.09, 0.03, 0.00, 0.02],   # 9 向左张望喘气
	[10.0/12.0, -0.62, 0.38, 0.10, -0.04, -0.36, -0.08, -0.06, -0.02, 0.00, 0.02],# 10 向右张望喘气
	[11.0/12.0, -1.05, 0.34, 0.12, -1.15, -0.12, 0.04, -0.04, 0.00, 0.00, 0.02],# 11 低头回探双手伸回伤口，平滑接回 key0
]


static func _cr_val(a: float, b: float, c: float, d: float, u: float) -> float:
	var u2 := u * u
	var u3 := u2 * u
	return 0.5 * ((2.0 * b) + (-a + c) * u + (2.0 * a - 5.0 * b + 4.0 * c - d) * u2 + (-a + 3.0 * b - 3.0 * c + d) * u3)


func _z_feed_params() -> Dictionary:
	var n := Z_FEED_KEYS.size()
	var ph := fposmod(_z_feed_t / Z_FEED_PERIOD, 1.0) * float(n)
	var idx := clampi(int(floor(ph)), 0, n - 1)
	var u := clampf(ph - float(idx), 0.0, 1.0)
	var k0: Array = Z_FEED_KEYS[(idx - 1 + n) % n]
	var k1: Array = Z_FEED_KEYS[idx]
	var k2: Array = Z_FEED_KEYS[(idx + 1) % n]
	var k3: Array = Z_FEED_KEYS[(idx + 2) % n]
	var out := {}
	var names := ["lean", "hip_y", "hip_z", "head_wp", "head_yaw", "head_roll", "twist", "roll", "w_mouth", "pull"]
	for j in names.size():
		out[names[j]] = _cr_val(float(k0[j + 1]), float(k1[j + 1]), float(k2[j + 1]), float(k3[j + 1]), u)

	# 平滑窗内叠加：咀嚼下颚小动作、张望呼吸起伏（窗口边缘权重为 0，保证不破坏周期连续性）
	var p0 := fposmod(_z_feed_t / Z_FEED_PERIOD, 1.0)
	var w_chew := smoothstep(0.48, 0.53, p0) * (1.0 - smoothstep(0.64, 0.69, p0))
	out["head_wp"] = float(out["head_wp"]) + 0.055 * sin(p0 * TAU * 14.0) * w_chew
	var w_scanb := smoothstep(0.64, 0.69, p0) * (1.0 - smoothstep(0.85, 0.90, p0))
	out["lean"] = float(out["lean"]) + 0.028 * sin(p0 * TAU * 6.0) * w_scanb
	# 肉块生命周期：ph 0.37–0.42 撕下来出现在手里 → 0.42–0.58 送到嘴边 → 0.58–0.68 吃掉消失
	var meat := smoothstep(0.37, 0.42, p0) * (1.0 - smoothstep(0.58, 0.64, p0))
	out["meat"] = meat
	out["ph"] = p0
	return out


# 精确把掌心肉块点放到目标点：对 _arm_ik_exact 解出的前臂末端掌心偏移做 2 次残差补偿，消除送嘴位置偏差
func _apply_z_hand_palm(is_left: bool, target_m: Vector3, tb: Basis, torso_org: Vector3) -> void:
	var arm_n: Node3D = arm_l if is_left else arm_r
	var fore_n: Node3D = fore_l if is_left else fore_r
	var side := -1.0 if is_left else 1.0
	var sh_local: Vector3 = arm_n.position
	var palm_off := Vector3(0.0, -0.375, -0.05) if kind != "player" else Vector3(0.0, -0.30, -0.03)
	var fore_p: Vector3 = fore_n.position
	var desired_local := tb.inverse() * (target_m - torso_org)
	var wrist_t := desired_local - Vector3(0.0, 0.11, 0.0)
	var rr := []
	for k in 4:
		rr = _arm_ik_exact(sh_local, wrist_t, side)
		var f_basis := Basis(Vector3(1.0, 0.0, 0.0), float(rr[1]))
		# 局部链精确合成：torso 原点 → arm 局部原点(position/basis) → fore 局部原点(position/rotX) → 掌心偏移
		var palm_got: Vector3 = sh_local + (rr[0] as Basis) * (fore_p + f_basis * palm_off)
		var err := desired_local - palm_got
		wrist_t += err
		if err.length() < 0.003:
			break
	arm_n.basis = rr[0] as Basis
	fore_n.rotation = Vector3(float(rr[1]), 0.0, 0.0)


func _ensure_meat_chunk() -> void:
	if _meat_chunk != null or fore_r == null:
		return
	_meat_chunk = Node3D.new()
	_meat_chunk.name = "FeedMeatChunk"
	_meat_chunk.position = Vector3(0.0, -0.375, -0.05) if kind != "player" else Vector3(0.0, -0.30, -0.03)
	fore_r.add_child(_meat_chunk)
	# 暗红生肉团 + 一丝浅色脂肉纹，圆润小团拿在手里
	for sp in [
		[Vector3(0.0, 0.0, 0.0), Vector3(0.048, 0.036, 0.042), Color(0.40, 0.035, 0.045)],
		[Vector3(0.018, 0.018, -0.012), Vector3(0.034, 0.028, 0.030), Color(0.50, 0.05, 0.06)],
		[Vector3(-0.012, 0.024, 0.010), Vector3(0.030, 0.016, 0.022), Color(0.76, 0.42, 0.38)],
	]:
		var sm := SphereMesh.new()
		sm.radius = 1.0
		sm.height = 2.0
		sm.radial_segments = 8
		sm.rings = 4
		var mi := MeshInstance3D.new()
		mi.mesh = sm
		mi.scale = sp[1] as Vector3
		mi.position = sp[0] as Vector3
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var mat := StandardMaterial3D.new()
		mat.albedo_color = sp[2] as Color
		mat.roughness = 0.5
		mi.material_override = mat
		_meat_chunk.add_child(mi)
	_meat_chunk.visible = false


func _pose_z_feed(params: Dictionary) -> void:
	root_visual.quaternion = Quaternion.IDENTITY
	root_visual.rotation = Vector3.ZERO

	_place_hips(Quaternion.IDENTITY, float(params["hip_y"]), float(params["hip_z"]), 0.0)
	_ik_leg_pair(Vector3(-0.30, 0.048, -0.03), Vector3(0.30, 0.048, 0.0), Quaternion.IDENTITY)
	pelvis.rotation = Vector3(0.0, float(params["twist"]) * 0.4, float(params["roll"]) * 0.5)
	if foot_l != null:
		foot_l.rotation = Vector3.ZERO
	if foot_r != null:
		foot_r.rotation = Vector3.ZERO
	torso.rotation = Vector3(float(params["lean"]), float(params["twist"]), float(params["roll"]))
	var head_wp := float(params["head_wp"])
	head.rotation = Vector3(head_wp - torso.rotation.x, float(params["head_yaw"]), float(params["head_roll"]))

	# 尸体胸腹位置（模型空间）
	var c_m := Vector3(0.0, 0.22, -0.54)
	if feed_corpse != null and is_instance_valid(feed_corpse) and feed_corpse.has_method("chest_world"):
		c_m = to_local(feed_corpse.chest_world())
		c_m.y = clampf(c_m.y, 0.14, 0.30)
		var fl := Vector2(c_m.x, c_m.z).length()
		if fl > 0.01:
			var fcl := clampf(fl, 0.46, 0.64)
			c_m.x = c_m.x / fl * fcl
			c_m.z = c_m.z / fl * fcl

	var tb := Basis.from_euler(torso.rotation)
	var torso_org := root_visual.position + Vector3(0.0, 1.0, 0.0)
	var mouth_m := torso_org + tb * (head.position + Basis.from_euler(head.rotation) * Vector3(0.0, 0.01, -0.13))

	# 撕咬时双手随拉扯重量 pull 一起把肉往身体方向往回上方拽；抬头送肉时右手把掌心肉块精准送到嘴唇
	var pull := float(params["pull"])
	var w_mouth := float(params["w_mouth"])
	var pull_off := Vector3(0.0, 0.22, 1.0) * pull
	var l_m := c_m + Vector3(-0.11, 0.04, 0.03) + pull_off * 0.75
	var r_base := c_m + Vector3(0.11, 0.04, -0.02) + pull_off
	var r_to_mouth := mouth_m + Vector3(0.0, -0.005, -0.025)
	var r_m := r_base.lerp(r_to_mouth, w_mouth)
	# 左手始终按在尸体胸口附近撑扶（咀嚼时只略外移，不垂成僵尸木桩）
	l_m = l_m.lerp(c_m + Vector3(-0.15, 0.035, 0.05) + pull_off * 0.3, w_mouth * 0.35)

	l_m = _reach_clamp(l_m, _shoulder_model_pos(true, tb, torso_org), 0.50)
	r_m = _reach_clamp(r_m, _shoulder_model_pos(false, tb, torso_org), 0.50)
	_apply_z_hand_palm(true, l_m, tb, torso_org)
	_apply_z_hand_palm(false, r_m, tb, torso_org)


# 明日之后举火把基准 IK（torso 局部，纯局部解算无时序依赖）：
# 右肘外展微屈下垂，右手举在身体右前方肩/下巴高度（模型高度约 1.36m），木棒近乎竖直朝上略前倾（约 72° 仰角），
# 棒头与火焰高高举在右前上方（火焰尖约 2.1m，离头脸水平距离 >0.5m）。走路跑步保持举着并随步伐轻晃。
func _torch_carry_parts() -> Array:
	var rk := clampf(run_ratio, 0.0, 1.0)
	# 拳头举在身体右肩外侧锁骨/肩高（不推到脸正前方挡脸），肘弯约 90° 在右侧
	var g := Vector3(0.45, 0.28 + 0.03 * rk + 0.012 * sin(_t * 4.2), -0.19)   # 拳头目标（torso 局部，-Z 为前）
	var tip := Vector3(0.20, 0.97, -0.12).normalized()
	tip = (tip + Vector3(0.025 * sin(_t * 3.1), 0.0, 0.02 * sin(_t * 2.7))).normalized()
	var rr := _arm_ik_exact(arm_r.position, g, 1.0)
	var br_c: Basis = rr[0]
	var frr_c: float = rr[1]
	var h := -tip
	var flat := Vector3(1.0, 0.0, 0.0)
	var bx := (flat - h * flat.dot(h)).normalized()
	var rw := Basis(bx, h, bx.cross(h))
	var rtot := br_c * Basis(Vector3(1, 0, 0), frr_c)
	var wb_c := (rtot.transposed() * rw).orthonormalized()
	return [br_c, frr_c, wb_c]

# ———————— 生存动作补充：蹲下翻找补给箱 + 低头缠绕绷带 + 吃罐头（整身快照插值，进出无跳变） ————————
func _snap_pose() -> Array:
	var nodes := [root_visual, pelvis, torso, head, arm_l, fore_l, arm_r, fore_r, leg_l, shin_l, foot_l, leg_r, shin_r, foot_r, weapon]
	var out: Array = []
	for n in nodes:
		if n != null:
			out.append([n, (n as Node3D).position, (n as Node3D).quaternion])
		else:
			out.append(null)
	return out


func _blend_snap(a: Array, b: Array, w: float) -> void:
	var bw := clampf(w, 0.0, 1.0)
	for i in a.size():
		if a[i] != null and b[i] != null:
			var n: Node3D = a[i][0]
			n.position = (a[i][1] as Vector3).lerp(b[i][1], bw)
			n.quaternion = (a[i][2] as Quaternion).slerp(b[i][2], bw).normalized()


func _ensure_surv_props() -> void:
	if _bandage_roll == null and weapon != null:
		# 绷带卷：横握在右手四指与掌心之间（weapon 原点即拳心，Y 轴为握柄轴）
		_bandage_roll = _node(weapon, Vector3(0.005, 0.042, -0.028))
		var cyl := CylinderMesh.new()
		cyl.top_radius = 0.036
		cyl.bottom_radius = 0.036
		cyl.height = 0.078
		cyl.radial_segments = 14
		var mi := MeshInstance3D.new()
		mi.mesh = cyl
		var wm := StandardMaterial3D.new()
		wm.albedo_color = Color(0.99, 0.96, 0.88)
		wm.roughness = 0.88
		mi.material_override = wm
		_bandage_roll.add_child(mi)
		# 纸芯孔（略深灰芯，近看像卷起来的绷带卷）
		var core := CylinderMesh.new()
		core.top_radius = 0.012
		core.bottom_radius = 0.012
		core.height = 0.066
		core.radial_segments = 10
		var cmi := MeshInstance3D.new()
		cmi.mesh = core
		var cm := StandardMaterial3D.new()
		cm.albedo_color = Color(0.55, 0.50, 0.42)
		cm.roughness = 0.9
		cmi.material_override = cm
		_bandage_roll.add_child(cmi)
		_bandage_roll.visible = false
	if _bandage_sleeve == null and fore_l != null:
		# 左前臂上逐渐缠满的白色绷带层（半径 0.061 盖过袖口布料，不穿插）
		_bandage_sleeve = MeshInstance3D.new()
		var sc := CylinderMesh.new()
		sc.top_radius = 0.060
		sc.bottom_radius = 0.063
		sc.height = 0.15
		sc.radial_segments = 16
		_bandage_sleeve.mesh = sc
		var sm := StandardMaterial3D.new()
		sm.albedo_color = Color(0.95, 0.96, 0.93)
		sm.roughness = 0.85
		_bandage_sleeve.material_override = sm
		_bandage_sleeve.position = Vector3(0.0, -0.14, 0.0)
		fore_l.add_child(_bandage_sleeve)
		_bandage_sleeve.visible = false
		_bandage_anchor = _node(fore_l, Vector3(0.0, -0.14, 0.0))
		_bandage_strip = MeshInstance3D.new()
		var bs_mesh := BoxMesh.new()
		bs_mesh.size = Vector3(0.030, 1.0, 0.008)
		_bandage_strip.mesh = bs_mesh
		_bandage_strip.material_override = sm
		_bandage_strip.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_bandage_strip)
		_bandage_strip.visible = false
	if _food_can == null and fore_l != null:
		_food_can = _node(fore_l, Vector3(0.0, -0.278, -0.028))
		var cc := CylinderMesh.new()
		cc.top_radius = 0.035
		cc.bottom_radius = 0.035
		cc.height = 0.074
		cc.radial_segments = 14
		var cim := MeshInstance3D.new()
		cim.mesh = cc
		var gm := StandardMaterial3D.new()
		gm.albedo_color = Color(0.86, 0.63, 0.25)
		gm.metallic = 0.35
		gm.roughness = 0.5
		cim.material_override = gm
		_food_can.add_child(cim)
		_food_can.visible = false


func _apply_surv_action_anims(delta: float) -> void:
	_ensure_surv_props()
	if loot_active:
		_loot_t += delta
	if heal_anim_kind != "":
		_heal_time += delta
	_heal_w = move_toward(_heal_w, 1.0 if (heal_anim_kind != "" and kind == "player") else 0.0, delta / 0.15)
	_loot_w = move_toward(_loot_w, 1.0 if (loot_active and kind == "player") else 0.0, delta / 0.22)
	if pluck_active:
		_pluck_t += delta
	_pluck_w = move_toward(_pluck_w, 1.0 if (pluck_active and kind == "player") else 0.0, delta / 0.16)
	# 先把武器网格恢复到当前武器正常显隐（含左手模型显隐），随后按动作权重收起手里武器
	_update_weapon_vis()
	if _bandage_roll != null:
		_bandage_roll.visible = heal_anim_kind == "bandage" and _heal_w > 0.25
	if _bandage_sleeve != null:
		_bandage_sleeve.visible = heal_anim_kind == "bandage" and _heal_w > 0.25
		var grow := 0.25 + 0.75 * clampf(heal_anim_progress, 0.0, 1.0)
		_bandage_sleeve.scale = Vector3(1.0, grow, 1.0)
	if _bandage_strip != null:
		_bandage_strip.visible = _bandage_sleeve.visible and _bandage_roll.visible and _bandage_roll.global_position.distance_to(_bandage_anchor.global_position) < 0.42
	if _food_can != null:
		_food_can.visible = heal_anim_kind == "food" and _heal_w > 0.25

	if _loot_w <= 0.0005 and _heal_w <= 0.0005 and _pluck_w <= 0.0005:
		return

	# 做动作时把刀/枪网格收起来腾出双手（不藏 weapon 节点本身，否则挂在它上面的右手拳也会消失）
	for wn in _all_weapon_nodes():
		if wn != null:
			wn.visible = false
	for pm in _left_palm_meshes:
		if is_instance_valid(pm):
			(pm as Node3D).visible = true

	var before := _snap_pose()
	if _pluck_w > 0.0005 and _pluck_w >= maxf(_loot_w, _heal_w):
		_pose_pluck_hemp()
		_blend_snap(before, _snap_pose(), _pluck_w)
	elif _loot_w >= _heal_w and _loot_w > 0.0005:
		_pose_loot_rummage()
		_blend_snap(before, _snap_pose(), _loot_w)
	elif _heal_w > 0.0005:
		if heal_anim_kind == "bandage":
			_pose_bandage_wrap()
		else:
			_pose_eat_food()
		_blend_snap(before, _snap_pose(), _heal_w)
	if _bandage_strip != null and _bandage_strip.visible and _bandage_anchor != null and _bandage_roll != null:
		var a_p := to_local(_bandage_anchor.global_position)
		var b_p := to_local(_bandage_roll.global_position)
		var seg := b_p - a_p
		if seg.length() > 0.02:
			_bandage_strip.position = (a_p + b_p) * 0.5
			_bandage_strip.scale = Vector3(1.0, seg.length(), 1.0)
			_bandage_strip.quaternion = Quaternion(Vector3.UP, seg.normalized())

func _pose_loot_rummage() -> void:
	# 深蹲俯身扑在箱口上（臀部不前坐太后，方便双手探进箱内），双脚踩实，低头盯着箱内
	var q_id := Quaternion.IDENTITY
	root_visual.rotation = Vector3.ZERO
	var ph := fposmod(_loot_t / 0.85, 1.0)

	# 先在模型空间计算箱子内部位置（无目标时取正前方默认点），按距离决定躯干前倾深度
	var c_m := Vector3(0.0, 0.46, -0.86)
	var have_c := loot_target != null and is_instance_valid(loot_target)
	if have_c:
		c_m = to_local(loot_target.global_position + Vector3(0.0, 0.46, 0.0))
	var flat_d := Vector2(c_m.x, c_m.z).length()
	var lean_amt := lerpf(1.04, 1.22, clampf((flat_d - 0.70) / 0.85, 0.0, 1.0))

	_place_hips(q_id, 0.40, -0.10)
	_ik_leg_pair(Vector3(-0.19, 0.048, -0.14), Vector3(0.19, 0.048, 0.00), q_id)
	pelvis.rotation = Vector3(0.0, 0.0, 0.0)
	if foot_l != null:
		foot_l.rotation = Vector3.ZERO
	if foot_r != null:
		foot_r.rotation = Vector3.ZERO

	var twist := sin(ph * TAU + 0.9) * 0.10
	torso.rotation = Vector3(-lean_amt + sin(ph * TAU) * 0.04, twist, sin(ph * TAU * 2.0) * 0.02)
	head.rotation = Vector3(-0.22 + sin(ph * TAU * 2.0) * 0.04, sin(_loot_t * 3.2) * 0.16, sin(_loot_t * 2.1) * 0.04)

	# 手部目标直接在模型空间（箱子内部）计算，再转到 torso 局部给两骨 IK
	var torso_org := root_visual.position + Vector3(0.0, 1.0, 0.0)
	var tb := Basis.from_euler(torso.rotation)
	var dir_xz := Vector3(c_m.x, 0.0, c_m.z)
	if dir_xz.length() < 0.01:
		dir_xz = Vector3(0, 0, -1)
	else:
		dir_xz = dir_xz.normalized()
	var perp := Vector3(-dir_xz.z, 0.0, dir_xz.x)

	var base_l := c_m + perp * 0.12 - dir_xz * 0.03
	var base_r := c_m - perp * 0.12 - dir_xz * 0.03
	var off_l := _loot_dig_off_m(ph)
	var off_r := _loot_dig_off_m(fposmod(ph + 0.5, 1.0))
	# 若箱距偏远，整体手点略收向身前可达范围，再由臂展截断保护
	var l_model := _reach_clamp(base_l + off_l, _shoulder_model_pos(true, tb, torso_org), 0.54)
	var r_model := _reach_clamp(base_r + off_r, _shoulder_model_pos(false, tb, torso_org), 0.54)
	if have_c and absf(dir_xz.x) < 0.35:
		l_model.x = minf(l_model.x, -0.05)
		r_model.x = maxf(r_model.x, 0.05)

	var lt := tb.inverse() * (l_model - torso_org)
	var rt := tb.inverse() * (r_model - torso_org)
	# _reach_clamp 的阈值按模型空间距离对肩，转成 torso 局部后距离不变（刚体变换），直接解 IK
	var rl := _twohand_ik(arm_l.position, lt, -1.0)
	arm_l.basis = rl[0] as Basis
	fore_l.rotation = Vector3(float(rl[1]), 0.0, 0.0)
	var rr := _twohand_ik(arm_r.position, rt, 1.0)
	arm_r.basis = rr[0] as Basis
	fore_r.rotation = Vector3(float(rr[1]), 0.0, 0.0)
	weapon.rotation = Vector3.ZERO


func _shoulder_model_pos(is_left: bool, tb: Basis, torso_org: Vector3) -> Vector3:
	var p := arm_l.position if is_left else arm_r.position
	return torso_org + tb * p


func _loot_dig_off_m(u: float) -> Vector3:
	var dip := maxf(0.0, sin(u * TAU))          # 往箱底插深
	var lift := maxf(0.0, -sin(u * TAU))        # 提出一点翻看再放下
	return Vector3(sin(u * TAU * 2.0) * 0.045, -0.17 * dip + 0.11 * lift, 0.0)


func _loot_dig_off(u: float, side: float) -> Vector3:
	var dip := maxf(0.0, sin(u * TAU))          # 0→1→0 往箱底伸
	var lift := maxf(0.0, -sin(u * TAU))        # 往怀里提一把再松手翻找
	return Vector3(sin(u * TAU * 2.0) * 0.055 * side, -0.11 * dip + 0.08 * lift, -0.05 * dip + 0.07 * lift)


func _reach_clamp(t: Vector3, sh: Vector3, max_len: float) -> Vector3:
	var v := t - sh
	if v.length() > max_len:
		return sh + v.normalized() * max_len
	if v.length() < 0.18:
		return sh + v.normalized() * 0.18
	return t


# 徒手采麻周期曲线（u∈[0,1] 周期）：探入麻丛(0→0.38) → 抓握麻茎(0.38→0.50) → 用力拔出收回(0.50→0.58，命中帧0.56) → 拢手收稳(0.58→0.84) → 再探出(0.84→1)
func _pluck_lunge(u: float) -> float:
	u = fposmod(u, 1.0)
	if u < 0.38:
		var t := u / 0.38
		return lerpf(0.28, 1.0, t * t * (3.0 - 2.0 * t))
	elif u < 0.50:
		return 0.96 + 0.04 * sin((u - 0.38) / 0.12 * PI)
	elif u < 0.58:
		var t := (u - 0.50) / 0.08
		return lerpf(0.96, 0.04, t * t * (3.0 - 2.0 * t))
	elif u < 0.84:
		return 0.06 + 0.02 * sin((u - 0.58) / 0.26 * TAU)
	var t2 := (u - 0.84) / 0.16
	return lerpf(0.06, 0.28, t2 * t2 * (3.0 - 2.0 * t2))

# 《明日之后》采麻动作：不用工具（采麻时收起手里武器网格腾出双手），贴近麻丛微屈膝、腰前倾约32°、低头看麻丛，
# 双手一前一后错开半个周期交替伸进麻丛抓捋麻茎→往回拔出提到胸前→再伸下一把；脚部 IK 锁死踩地不滑步。
func _pose_pluck_hemp() -> void:
	var q_id := Quaternion.IDENTITY
	root_visual.rotation = Vector3.ZERO
	var ph := fposmod((pluck_phase if pluck_phase >= 0.0 else _pluck_t) / PLUCK_PERIOD, 1.0)

	var b_m := Vector3(0.0, 0.78, -0.88)
	if pluck_target != null and is_instance_valid(pluck_target):
		b_m = to_local(pluck_target.global_position + Vector3(0.0, 0.78, 0.0))
	var flat_d := Vector2(b_m.x, b_m.z).length()
	var lean_amt := lerpf(0.50, 0.64, clampf((flat_d - 0.75) / 0.45, 0.0, 1.0))

	_place_hips(q_id, 0.75, -0.05)
	_ik_leg_pair(Vector3(-0.20, 0.048, -0.09), Vector3(0.20, 0.048, 0.05), q_id)
	pelvis.rotation = Vector3(0.0, 0.0, 0.0)
	if foot_l != null:
		foot_l.rotation = Vector3.ZERO
	if foot_r != null:
		foot_r.rotation = Vector3.ZERO

	var twist := 0.11 * sin(ph * TAU + 0.4)
	torso.rotation = Vector3(-lean_amt + 0.035 * sin(ph * TAU), twist, 0.035 * sin(ph * TAU * 2.0))
	head.rotation = Vector3(-0.24 + 0.04 * sin(ph * TAU * 2.0), twist * 0.5, 0.0)

	var torso_org := root_visual.position + Vector3(0.0, 1.0, 0.0)
	var tb := Basis.from_euler(torso.rotation)
	var dir_xz := Vector3(b_m.x, 0.0, b_m.z)
	if dir_xz.length() < 0.01:
		dir_xz = Vector3(0.0, 0.0, -1.0)
	else:
		dir_xz = dir_xz.normalized()
	var r_vec := Vector3(-dir_xz.z, 0.0, dir_xz.x)   # 角色右侧（前为 -Z 时右侧为 +X）

	# 左手相位错开 0.5（左右手交替伸入拔出）
	var u_l := fposmod(ph + 0.5, 1.0)
	var u_r := ph
	var dl_l := minf(absf(u_l - 0.45), 1.0 - absf(u_l - 0.45))
	var dl_l2 := minf(absf(u_l - 0.70), 1.0 - absf(u_l - 0.70))
	var dl_r := minf(absf(u_r - 0.45), 1.0 - absf(u_r - 0.45))
	var dl_r2 := minf(absf(u_r - 0.70), 1.0 - absf(u_r - 0.70))

	var lu_l := _pluck_lunge(u_l)
	var lu_r := _pluck_lunge(u_r)
	var p_l := b_m - dir_xz * ((1.0 - lu_l) * 0.34 - lu_l * 0.06) - r_vec * (0.12 - 0.03 * sin(u_l * TAU * 2.0))
	var p_r := b_m - dir_xz * ((1.0 - lu_r) * 0.34 - lu_r * 0.06) + r_vec * (0.12 - 0.03 * sin(u_r * TAU * 2.0))
	p_l.y += -0.06 * exp(-pow(dl_l / 0.08, 2.0)) + 0.11 * exp(-pow(dl_l2 / 0.12, 2.0))
	p_r.y += -0.06 * exp(-pow(dl_r / 0.08, 2.0)) + 0.11 * exp(-pow(dl_r2 / 0.12, 2.0))

	p_l = _reach_clamp(p_l, _shoulder_model_pos(true, tb, torso_org), 0.53)
	p_r = _reach_clamp(p_r, _shoulder_model_pos(false, tb, torso_org), 0.53)
	var lt := tb.inverse() * (p_l - torso_org)
	var rt := tb.inverse() * (p_r - torso_org)
	var rl := _twohand_ik(arm_l.position, lt, -1.0)
	arm_l.basis = rl[0] as Basis
	fore_l.rotation = Vector3(float(rl[1]), 0.0, 0.0)
	var rr := _twohand_ik(arm_r.position, rt, 1.0)
	arm_r.basis = rr[0] as Basis
	fore_r.rotation = Vector3(float(rr[1]), 0.0, 0.0)
	weapon.rotation = Vector3.ZERO


func _pose_bandage_wrap() -> void:
	# 站立略屈膝沉重心，左前臂端在身前当伤臂，低头盯着伤口，右手持绷带卷绕左前臂一圈圈缠
	var q_id := Quaternion.IDENTITY
	root_visual.rotation = Vector3.ZERO
	_place_hips(q_id, 0.86, 0.03)
	_ik_leg_pair(Vector3(-0.15, 0.048, -0.06), Vector3(0.16, 0.048, 0.06), q_id)
	pelvis.rotation = Vector3.ZERO
	if foot_l != null:
		foot_l.rotation = Vector3.ZERO
	if foot_r != null:
		foot_r.rotation = Vector3.ZERO

	var prog := clampf(heal_anim_progress, 0.0, 1.0)
	var a := prog * TAU * 4.0    # 3s 读条全程缠 4 圈（约 0.75s 一圈），节奏均匀不赶

	# 左臂前臂伸在身前略偏中线（掌心略朝上）
	var l_target := Vector3(-0.06, 0.14, -0.38)
	var rl := _twohand_ik(arm_l.position, l_target, -1.0)
	arm_l.basis = rl[0] as Basis
	fore_l.rotation = Vector3(float(rl[1]), 0.0, 0.0)

	# 用实际解出的左肘→左腕骨骼轴定位缠绕中心，保证手与绷带卷精确绕着前臂转
	var el_l: Vector3 = arm_l.position + (arm_l.basis * Vector3(0.0, -1.0, 0.0)) * 0.27
	var lt_basis: Basis = arm_l.basis * Basis(Vector3(1.0, 0.0, 0.0), fore_l.rotation.x)
	var wr_l: Vector3 = el_l + (lt_basis * Vector3(0.0, -1.0, 0.0)) * 0.262
	var wc := el_l.lerp(wr_l, 0.68)
	var ax := (wr_l - el_l).normalized()
	var e1 := ax.cross(Vector3(0.0, 0.0, 1.0))
	if e1.length() < 0.01:
		e1 = ax.cross(Vector3(1.0, 0.0, 0.0))
	e1 = e1.normalized()
	var e2 := ax.cross(e1).normalized()
	# 前 82% 绕臂打圈缠绷带，最后 18% 收拢打结压紧
	var knot := smoothstep(0.80, 0.96, prog)
	var r_orb := lerpf(0.122, 0.066, knot)
	var r_target := wc + (e1 * cos(a) + e2 * sin(a)) * r_orb + ax * (sin(a * 0.5) * 0.012)
	var rr := _twohand_ik(arm_r.position, r_target, 1.0)
	arm_r.basis = rr[0] as Basis
	fore_r.rotation = Vector3(float(rr[1]), 0.0, 0.0)
	weapon.rotation = Vector3.ZERO

	torso.rotation = Vector3(-0.20, 0.05 + sin(a) * 0.045, 0.03)
	head.rotation = Vector3(-0.66, -0.06, 0.04)


func _pose_eat_food() -> void:
	var q_id := Quaternion.IDENTITY
	root_visual.rotation = Vector3.ZERO
	_place_hips(q_id, 0.88, 0.02)
	_ik_leg_pair(Vector3(-0.15, 0.048, -0.05), Vector3(0.16, 0.048, 0.06), q_id)
	pelvis.rotation = Vector3.ZERO
	if foot_l != null:
		foot_l.rotation = Vector3.ZERO
	if foot_r != null:
		foot_r.rotation = Vector3.ZERO
	# 左手举罐头往嘴边送，右手托罐头侧面辅助，头微低就口咬
	var bite := pow(0.5 + 0.5 * sin(_heal_time * TAU * 1.1), 1.6)
	var l_t := Vector3(-0.07, lerpf(0.27, 0.52, bite), lerpf(-0.33, -0.25, bite))
	var r_t := l_t + Vector3(0.10, -0.03, 0.02)
	var rl := _twohand_ik(arm_l.position, l_t, -1.0)
	arm_l.basis = rl[0] as Basis
	fore_l.rotation = Vector3(float(rl[1]), 0.0, 0.0)
	var rr := _twohand_ik(arm_r.position, r_t, 1.0)
	arm_r.basis = rr[0] as Basis
	fore_r.rotation = Vector3(float(rr[1]), 0.0, 0.0)
	weapon.rotation = Vector3.ZERO
	torso.rotation = Vector3(-0.10 - 0.03 * bite, 0.0, 0.0)
	head.rotation = Vector3(-0.12 + 0.10 * bite, 0.04, 0.0)
