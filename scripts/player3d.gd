class_name Player3D
extends CharacterBody3D
## 3D 原型主角：WASD 移动 / Shift 跑 / C 切换蹲伏潜行 / 左键或空格挥砍，自动面向最近目标并劈向面前的丧尸、树或石头。

signal hp_changed(hp: float, max_hp: float)
signal inv_changed(inv: Dictionary)
signal hurt()
signal hit_landed()
signal interact_used(kind: String, target: Node)   # v0.86 主键手动交互：拾取地面掉落物 / 搜尸

const WALK_SPEED := 3.4
const RUN_SPEED := 5.8
const CROUCH_SPEED := 1.8        # 蹲走约为走路的一半，潜行更慢
const CROUCH_SENSE_MUL := 0.60   # 蹲着时丧尸的察觉半径打六折
const MAX_HP := 100.0
const MAX_SATIETY := 100.0     # v0.83.5 饱食度上限（左上三维条：血量/饱食度/健康值）
const WorldBarScript := preload("res://scripts/world_bar3d.gd")
const MAX_HEALTH := 100.0      # v0.83.5 健康值上限（受击下降、绷带恢复）
const FOG_SICK_MAX := 100.0     # v0.88 迷雾症上限（雾线/浓雾里攒，火边/已驱雾家园退）
const SATIETY_DECAY := 0.05    # 饱食度自然消耗：每秒 -0.05（满到空约 33 分钟）
const PROF_LEVEL_EXP := 100     # 三维熟练度：每 100 点升 1 级
const ATTACK_RANGE := 1.70
const ATTACK_HALF_ARC := 1.05
const ATTACK_INNER_RADIUS := 0.42  # 仅完全贴身重叠时的极小保护半径（去掉原 1.15m 背后 360° 命中）
const ATTACK_DUR := 0.88      # v0.38b：柴刀挥砍放慢（原 0.46s 抡得太急），单次完整挥砍+收势 0.88s
const ATTACK_HIT_DELAY := 0.31 # 对齐动画 p=0.348 刀刃劈中帧（0.88×0.348≈0.306s），蓄力约 0.22s → 劈中 0.31s → 咬住/收势
const ATTACK_RECOVER := 0.10
# 采集节奏（v0.45）：砍树每 0.96s 一挥（后拉蓄力→急劈咬木，52% 进度处命中）；挖矿每 0.92s 一镐（双手高举凿进矿面）
const CHOP_DUR := 1.0
const CHOP_HIT_DELAY := 0.50
const MINE_DUR := 1.0
const PLUCK_DUR := 1.17      # v0.75 采麻一记 1.17s × 3 记（固定 3 秒一次采完一丛麻：最后一记拔出瞬间 = 3.0s）
const MINE_HIT_DELAY := 0.48
const GATHER_RANGE := 2.45
const DMG := 34.0
# —— 方案 B：近战/工具数值与耐久（wood/stone/hemp 为对资源的采集效率系数；max_dur=0 为徒手无耐久）——
const MELEE_DEFS := {
	"machete": {"name":"柴刀", "dmg":34.0, "dur":0.88, "delay":0.31, "max_dur":80.0, "wood":1.0, "stone":1.0, "hemp":1.0, "range":1.70, "burn":0.0},
	"stone_axe": {"name":"石斧", "dmg":32.0, "dur":0.88, "delay":0.32, "max_dur":65.0, "wood":1.6, "stone":0.6, "hemp":1.0, "range":1.70, "burn":0.0},
	"stone_pickaxe": {"name":"石镐", "dmg":28.0, "dur":0.74, "delay":0.27, "max_dur":65.0, "wood":0.5, "stone":1.5, "hemp":0.8, "range":1.70, "burn":0.0},
	"crowbar": {"name":"撬棍", "dmg":46.0, "dur":0.76, "delay":0.28, "max_dur":100.0, "wood":1.0, "stone":1.35, "hemp":1.0, "range":1.76, "burn":0.0},
	"shovel": {"name":"工兵铲", "dmg":56.0, "dur":1.02, "delay":0.36, "max_dur":90.0, "wood":0.7, "stone":1.5, "hemp":1.0, "range":1.78, "burn":0.0},
	"torch": {"name":"火把", "dmg":26.0, "dur":0.80, "delay":0.30, "max_dur":80.0, "wood":0.8, "stone":0.5, "hemp":1.0, "range":1.68, "burn":8.0},
	"unarmed": {"name":"徒手", "dmg":16.0, "dur":0.55, "delay":0.20, "max_dur":0.0, "wood":0.4, "stone":0.25, "hemp":1.0, "range":1.45, "burn":0.0},
}
const TOOLBAR_KINDS := ["machete", "rifle", "pistol", "shotgun", "uzi", "stone_axe", "stone_pickaxe", "crowbar", "shovel", "torch"]
var weapon_dur := {"machete":80.0, "crowbar":100.0, "shovel":90.0, "torch":80.0, "stone_axe":65.0, "stone_pickaxe":65.0}
var weapon_broken := {}
# —— v0.67：底部 HUD 只留主/副武器两格；采集工具不占栏位——靠近树/矿时右下攻击键自动换成石斧/石镐（麻→徒手），走开自动换回 ——
var wep_slots: Array = ["machete", "rifle"]   # [0]=主武器 [1]=副武器
var wep_slot := 0                              # 当前手持槽位 0=主 1=副
var _auto_tool := ""                           # 采集时临时换上的工具（结束/走离后换回主副武器）
const GATHER_TOOL_PREF := {
	"tree": ["stone_axe", "shovel", "machete", "crowbar", "torch"],
	"rock": ["stone_pickaxe", "shovel", "crowbar", "machete", "stone_axe"],
}
# 「手里已经是专用采集工具就沿用」的白名单（柴刀/撬棍/火把算通用近战，靠近树/矿会自动换成石斧/石镐）
const GATHER_TOOL_KEEP := {
	"tree": ["stone_axe", "shovel"],
	"rock": ["stone_pickaxe", "shovel"],
}
var last_craft_text := ""
var stats_b := {"melee_hits":0, "res_hits":0, "broken":0, "repairs":0, "tools_crafted":0, "burns_applied":0}
# v0.18 踢击 + 后空翻退两步（K 键 / 演示触发）：1.20s 一套
const KICK_DUR := 1.20
const KICK_HIT_DELAY := 0.22     # 蹬踢到位、踢中身体的时刻（p≈0.183，与 humanoid._apply_kick_pose 对齐）
const KICK_DMG := 20.0
const KICK_RANGE := 2.15
const KICK_HALF_ARC := 0.90
const KICK_BACK_DIST := 1.95     # 后空翻后移
const KICK_STEP_DIST := 0.70     # 落地后再倒退两步
const KICK_STAG_DIST := 0.95     # 敌人被踢中后趔趄后退两步
const KICK_STAG_DUR := 0.72
const ARENA_LIMIT := 40.0
# v0.66 局部地图可行走范围（矩形 bounds，主场景按 WorldMap3D 设置；默认仍是旧的 ±40 方形）
var bound_min := Vector2(-ARENA_LIMIT, -ARENA_LIMIT)
var bound_max := Vector2(ARENA_LIMIT, ARENA_LIMIT)
# 移动手感（v0.13）：起步 0.15s ease-in、停步 0.12s ease-out；转身时身体向内倾 3°~8°
const ACCEL_TIME := 0.15
const DECEL_TIME := 0.12
# v0.71 转身手感（用户：转身不能秒转，要像正常人转身）：原来 10 rad/s 线性限速，90° 只要 2 帧、180° 6 帧，看着是一瞬间转过去。
# 改成「起转角加速度 → 峰值限速 → 临近目标自动收速落位」的加减速曲线：约 180° 半秒多、90° 0.3s 出头，
# 起步那一下慢、中间快、最后稳稳对上方向；同时大角度转身时先减速迈步（见 _process 速度与 pivot_w）
const TURN_RATE := 10.0         # 仅作转身内倾角度的归一化基准（不再是角速度硬限）
const TURN_MAX := 7.6           # 转身峰值角速度 rad/s
const TURN_ACCEL := 38.0        # 起转角加速度 rad/s²（先慢后快，有「腰先带、脚跟上」的起步感）
const TURN_DECEL := 62.0        # 落位减速度 rad/s²（离目标越近上限越低：√(2·a·d)）
const TURN_LEAN_MIN_DEG := 3.0
const TURN_LEAN_MAX_DEG := 8.0

var hp := MAX_HP
var dead := false               # v0.84 生命归零倒下（等 main 掉落背包并重生）
var satiety := MAX_SATIETY      # v0.83.5 饱食度（吃罐头恢复）
var health_val := MAX_HEALTH    # v0.83.5 健康值（受击下降，绷带恢复）
var fog_sick := 0.0             # v0.88 迷雾症 0~100（>=30 轻度，>=72 重度掉健康/掉血）
var prof_exp := {"combat": 0, "craft": 0, "gather": 0}   # v0.83.5 三维熟练度经验：战斗 / 制作 / 采集
var yaw := 0.0
var facing := Vector3(0.0, 0.0, -1.0)
var show_hit_range := false      # 显示柴刀地面命中扇形（按 H 切换，验收范围用）
var auto_face_assist := true     # 挥砍瞬间软锁面向：仅对正前方近距离目标微调，不再朝远处/背后瞬转
var _hit_flash := 0.0            # 挥砍命中判定的扇形闪烁计时（仅视觉提示）
var attack_cd := 0.0
var _swing_t := -1.0
var _swing_dur := ATTACK_DUR
var _swing_delay := ATTACK_HIT_DELAY
var _swing_mode := "slash"
var _hit_done := true
const MELEE_LOCK_RANGE := 3.4   # 近战锁定最近的怪的最大搜索半径
var _melee_locked: Node3D = null   # 本次挥砍锁定的目标（蓄力期间持续追踪，命中帧只打它）
var last_melee_target: Node3D = null   # 上一刀实际命中的唯一目标（验收统计用）
var _hurt_cd := 0.0
var _kick_key_was_down := false

# 采集状态机（v0.15）：靠近可采集物 → 交互提示 → 按攻击/交互键进入采集状态（移速归零、循环挥动）→ 进度满 → 枯竭掉落 → 待机
# 中断条件：主动移动 / 受击 → 退出采集，目标进度保留 50%
var gathering := false
# v0.75 连续采集时间线：进入采集时按目标剩余进度算好「要采几记」，整段固定时长、进度条匀速连续走完（中间不停顿）
var gather_cycles_done := 0
var gather_cycles_need := 1
var gather_base_eff := 0.0
var gather_target: ResourceNode3D = null
var gather_kind := ""
var gather_prompt := ""    # 靠近可采集物时给 HUD 的交互提示文案（"" = 不显示）

var model: Humanoid
var inv := {"wood": 0, "stone": 0, "crystal": 0, "cloth": 2, "parts": 3, "bandage": 2, "food": 1}

# —— 生存物资：回血/进食读条与就地制作（A 方案）——
signal healed(amount: float, kind: String)
signal crafted(rid: String)
signal died()
signal noise_changed(noise: float, tier: int)

# ———— v0.85 噪音值（照 2D 版《废土孤影》v1.36 配平口径搬回来）————
# 干活会出声：攒到不同档位把周围丧尸引来（一档 50 / 二档 90 / 三档 135，上限 150，每秒回落 4.5）
const NOISE_MAX := 150.0
const NOISE_T1 := 50.0
const NOISE_T2 := 90.0
const NOISE_T3 := 135.0
const NOISE_QUIET := 10.0      # 回落到这条线以下 = 这一轮结束，档位重新武装
const NOISE_DECAY := 4.5       # 每秒回落多少（满档约 33 秒才完全安静）
const NOISE_GAIN := {
	"axe": 9.0,         # 砍树一下（一棵 5 下 = 45，连砍两棵到一档）
	"pick": 10.0,       # 挖矿一下（最响；一块矿 5 下 = 50，正好一档）
	"shovel": 8.0,      # 工兵铲挖矿/铲掘一下（比刨矿轻一点）
	"hand": 1.0,        # 徒手采麻（轻活：一颗只 +1，单靠采麻推不动一档）
	"loot": 2.0,        # 开补给箱
	"repair": 6.0,      # 敲锤子修补建筑
	"upgrade": 4.0,     # 给建筑加固升级（比修补轻一点）
	"place": 8.0,       # 放一件建筑（敲锤子）
	"swing_miss": 5.0,  # 挥空一刀
	"swing_hit": 6.0,   # 砍中丧尸/非专用工具敲资源
	"craft": 2.0,       # 工作台做出一件东西
	"hurt": 4.0,        # 挨打叫一声
}
const NOISE_GUN := {"shotgun": 18.0, "uzi": 13.0, "pistol": 13.0, "rifle": 15.0}
var noise := 0.0
# v0.86 主键可交互目标（由 main 每帧按距离/战斗优先级写入；空 = 普通武器/采集）
var interact_target: Node = null
var interact_kind := ""   # "" / "pickup" / "corpse" / "crate"
const BANDAGE_DUR := 3.0
const BANDAGE_HEAL := 40.0
const FOOD_DUR := 2.4
const FOOD_HEAL := 25.0
const ITEM_NAMES := {"bandage": "绷带", "food": "罐头", "cloth": "布料", "parts": "零件", "wood": "木材", "stone": "石头", "crystal": "稀有矿"}
# —— v0.82 背包（照《明日之后》：格位网格 + 容量 + 分类 + 品质 + 整理 + 选中详情/使用/丢弃）——
const BAG_CAPACITY := 20   # 5 列 × 4 行格位
# q 品质：0 普通白 / 1 优秀绿 / 2 稀有蓝 / 3 史诗紫；cat：consume 耗材 / material 材料 / gear 装备
const BAG_ITEM_DEFS := {
	"bandage": {"name": "绷带", "cat": "consume", "q": 1, "desc": "撕成条的白棉布，读条 3.0 秒包扎恢复 40 生命。移动或受击会打断。"},
	"food": {"name": "罐头", "cat": "consume", "q": 1, "desc": "过期但还能吃的肉罐头，读条 2.4 秒进食恢复 25 生命。"},
	"ammo": {"name": "通用弹药", "cat": "consume", "q": 2, "desc": "所有枪械共用同一种弹药，换弹时优先从背包补入弹匣。"},
	"cloth": {"name": "布料", "cat": "material", "q": 0, "desc": "采麻搓成的粗麻布。缝粗麻短裤 / 背心，也能做绷带和火把。"},
	"parts": {"name": "零件", "cat": "material", "q": 1, "desc": "废铁里拆出的金属零件。做弹药箱、撬棍、工兵铲，也能保养近战。"},
	"wood": {"name": "木材", "cat": "material", "q": 0, "desc": "砍树获得的木料。做石斧、石镐、工兵铲和火把。"},
	"stone": {"name": "石头", "cat": "material", "q": 0, "desc": "挖矿获得的石料。做石斧、石镐。"},
	"crystal": {"name": "稀有矿", "cat": "material", "q": 3, "desc": "矿脉深处的晶体，稀有材料，后续高级配方使用。"},
	"hemp_shorts": {"name": "粗麻短裤", "cat": "gear", "q": 1, "desc": "粗麻布手缝 · 麻绳裤腰 · 外侧贴袋。缝好后穿在「裤子」装备槽。"},
	"hemp_vest": {"name": "粗麻背心", "cat": "gear", "q": 1, "desc": "无袖麻袋布 · 麻绳腰带 · 侧缝绑绳。缝好后穿在「护甲」装备槽。"},
}
const BAG_ORDER_IDS := ["bandage", "food", "ammo", "cloth", "parts", "wood", "stone", "crystal", "hemp_shorts", "hemp_vest"]
var bag_order: Array = ["cloth", "parts", "bandage", "food"]   # 入手顺序；点「整理」按 类别→品质 重排
const CRAFT_RECIPES := [
	{"id": "bandage", "out_kind": "bandage", "name": "绷带 ×1", "sub": "3.0s 恢复 40 生命", "cost": {"cloth": 2}},
	{"id": "ammo_box", "out_kind": "", "ammo": {"ammo": 30}, "name": "粗制弹药箱", "sub": "开箱得弹药 ×30 · 所有枪械共用", "cost": {"parts": 3}},
]
const TOOL_RECIPES := [
	{"id": "tool_axe", "out_tool": "stone_axe", "name": "重做/制作 石斧", "sub": "伐木×1.6，2刀倒树", "cost": {"wood": 3, "stone": 2}},
	{"id": "tool_pick", "out_tool": "stone_pickaxe", "name": "重做/制作 石镐", "sub": "挖矿×1.5，3镐碎矿", "cost": {"wood": 3, "stone": 3}},
	{"id": "tool_crowbar", "out_tool": "crowbar", "name": "制作 撬棍", "sub": "46高伤近战·耐久100", "cost": {"parts": 4}},
	{"id": "tool_shovel", "out_tool": "shovel", "name": "制作 工兵铲", "sub": "56重击·擅长挖掘", "cost": {"wood": 2, "parts": 3}},
	{"id": "tool_torch", "out_tool": "torch", "name": "制作 火把", "sub": "照明+点燃灼烧3秒", "cost": {"wood": 2, "cloth": 2}},
	{"id": "repair_melee", "repair_current": true, "name": "保养当前近战", "sub": "手持近战耐久回满", "cost": {"parts": 2}},
]
# v0.73 穿戴装备：采集来的麻（→布料）手缝粗麻套装；slot 决定套在哪里（vest 背心 / shorts 短裤）
const GEAR_DEFS := {
	"hemp_shorts": {"slot": "shorts", "name": "粗麻短裤", "sub": "粗麻布手缝 · 麻绳裤腰 · 外侧贴袋", "cost": {"cloth": 3}},
	"hemp_vest": {"slot": "vest", "name": "粗麻背心", "sub": "无袖麻袋布 · 麻绳腰带 · 侧缝绑绳", "cost": {"cloth": 4}},
}
const GEAR_ORDER := ["hemp_shorts", "hemp_vest"]
var gear_owned := {"hemp_shorts": false, "hemp_vest": false}
var gear_on := {"vest": "", "shorts": ""}
# ============ v0.77：装备格子（从 2D 版《废土孤影》char_ui / items.EQUIP_SLOTS 搬来）============
# 8 个装备槽：左列 头盔 / 护甲 / 鞋子 / 裤子，右列 主武器 / 副武器 / 背包 / 挂饰
# 3D 已接入：主副武器（wep_slots）、护甲（粗麻背心 vest）、裤子（粗麻短裤 shorts）；其余槽位先预留
const EQUIP_SLOTS := ["helmet", "armor", "weapon_main", "weapon_sub", "shoes", "pants", "bag", "accessory"]
const EQUIP_NAMES := {"helmet": "头盔", "armor": "护甲", "weapon_main": "主武器", "weapon_sub": "副武器", "shoes": "鞋子", "pants": "裤子", "bag": "背包", "accessory": "挂饰"}
const EQUIP_LEFT := ["helmet", "armor", "shoes", "pants"]
const EQUIP_RIGHT := ["weapon_main", "weapon_sub", "bag", "accessory"]
# 装备词条：装备 id → {"flat": {属性id: 固定值}, "pct": {属性id: 比例(0.15=+15%)}}；穿上 / 脱下时自动写进 attr_flat / attr_pct
const GEAR_MODS := {}
var equip_other := {"helmet": "", "shoes": "", "bag": "", "accessory": ""}
var last_gear_text := ""
var heal_kind := ""
var heal_t := 0.0
var heal_dur := 1.5
var heal_bar: Node3D = null      # v0.87 恢复读条（包扎/吃罐头）与采集共用同款头顶世界进度条
var ui_menu_open := false
var build_mode := false       # 建造模式：不锁移动/摇杆，只抑制普通攻击、切枪、换弹和踢击
var height_provider: Callable = Callable()   # v0.81 楼层：BuildSystem.surface_height(pos, cur_y) 提供脚下支撑高度
const FLOOR_STEP_H := 2.40

# 演示机器人接管
var demo_control := false
var demo_move := Vector3.ZERO
var demo_run := false
var demo_crouch := false
# —— 触屏 / 手机输入与枪械控制（v0.37）：由 Hud3D 触屏 UI 或 main 同步写入 ——
var touch_move := Vector2.ZERO     # 摇杆向量（x 右、y 屏幕下 → 世界 +Z）；长度 >0.85 视为奔跑
var touch_fire := false           # 触屏主攻击/开火键按住
var aim_locked := false           # 触屏「瞄准」切换键：保持举枪瞄准
var ui_block_mouse := false       # 指针正按在/悬停在触屏按钮上时，屏蔽桌面鼠标左键近战/开火
var _aim_face_lock := false
var _keys_down := {}

# 蹲伏潜行
var crouched := false
var crouch_ratio := 0.0
var _crouch_key_was_down := false

# 移动（v0.13）：标量速度 + 加减速曲线、转身角速度与身体内倾
var speed := 0.0
var _ramp_mode := 0          # 0 匀速 / 1 加速 / -1 减速
var _ramp_t := 0.0
var _ramp_v0 := 0.0
var _ramp_vt := 0.0
var _turn_omega := 0.0       # 本帧实际转过的角速度（rad/s，左转为正）
var _turn_vel := 0.0         # v0.71 转身角速度积分量（rad/s，左为正；带起转加速/落位减速）
var _pivot_w := 0.0          # v0.71 转身迈步权重 0~1（输入方向与朝向夹角大时 → 腿改走正向迈步循环带转身）
var turn_lean := 0.0         # 当前身体内倾角（rad，左倾为正）
var _turn_rem := 0.0         # 离目标朝向还差的夹角（rad）
var _look_yaw := 0.0
var _has_look := false


func _ready() -> void:
	collision_layer = 2
	collision_mask = 1
	var cap := CapsuleShape3D.new()
	cap.radius = 0.34
	cap.height = 1.7
	var cs := CollisionShape3D.new()
	cs.shape = cap
	cs.position = Vector3(0.0, 0.85, 0.0)
	add_child(cs)
	model = Humanoid.new()
	model.name = "Model"
	add_child(model)
	model.hide_backpack = true   # v0.72 素体默认不背背包（白短裤 + 裸上身，后续由装备系统挂）
	model.build("player")
	add_to_group("player")
	# v0.87 恢复读条：与采集同款世界空间头顶条（深色底 + 左对齐填充，始终朝向镜头、不被遮挡）
	heal_bar = WorldBarScript.new()
	heal_bar.name = "HealBar"
	heal_bar.top_level = true   # 不继承主角朝向/缩放，否则 billboard 条会被转斜/错位
	heal_bar.position = Vector3(0.0, 2.12, 0.0)
	add_child(heal_bar)
	heal_bar.build(Color(0.64, 0.94, 0.48))


# v0.81 楼层：脚下支撑高度（1F 地面=0 / 楼板 / 楼梯坡面）+ 按所在层切换可碰撞的墙层
func _apply_floor_y(delta: float) -> void:
	if not height_provider.is_valid():
		global_position.y = 0.0
		return
	var cur := global_position.y
	var target := float(height_provider.call(global_position, cur))
	if target > cur:
		global_position.y = minf(target, cur + delta * 9.0)
	elif target < cur:
		global_position.y = maxf(target, cur - delta * 7.5)
	# 按腰高（脚底 +0.72m）判所在层碰撞：踩楼梯过半时提前切到上一层，避免被楼下的墙顶住
	var lv := clampi(int(floor((global_position.y + 0.72) / FLOOR_STEP_H)), 0, 5)
	var m := (1 << lv) | (1 << (lv + 1))
	if collision_mask != m:
		set_deferred("collision_mask", m)


func prof_level(k: String) -> int:
	return 1 + int(prof_exp.get(k, 0)) / PROF_LEVEL_EXP


func prof_progress(k: String) -> float:
	return float(int(prof_exp.get(k, 0)) % PROF_LEVEL_EXP) / float(PROF_LEVEL_EXP)


func add_prof(k: String, exp: int) -> void:
	prof_exp[k] = int(prof_exp.get(k, 0)) + exp


func _physics_process(delta: float) -> void:
	attack_cd = maxf(0.0, attack_cd - delta)
	_hurt_cd = maxf(0.0, _hurt_cd - delta)
	_tick_noise(delta)
	if dead:
		# v0.84 倒下：不再接受移动/攻击/采集输入，只保留脚下高度贴合 + 向后倒地姿势
		velocity = Vector3.ZERO
		speed = 0.0
		gather_prompt = ""
		if gathering:
			_end_gather(false)
		if is_healing():
			_cancel_heal("")
		if model != null:
			model.rotation.x = move_toward(model.rotation.x, deg_to_rad(-82.0), delta * 4.2)
			model.position.y = move_toward(model.position.y, 0.22, delta * 0.6)
		_apply_floor_y(delta)
		return
	if hp > 0.0:
		satiety = maxf(0.0, satiety - delta * SATIETY_DECAY)

	var mv := Vector3.ZERO
	var running := false
	var want_crouch := false
	var want_attack := false
	if demo_control:
		mv = demo_move
		want_crouch = demo_crouch
		running = demo_run and not want_crouch
	else:
		if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
			mv.z -= 1.0
		if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
			mv.z += 1.0
		if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
			mv.x -= 1.0
		if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
			mv.x += 1.0
		# 触屏摇杆并入移动（摇杆有输入时以摇杆为主；推满外圈奔跑）
		if touch_move.length() > 0.04:
			mv = (mv + Vector3(touch_move.x, 0.0, touch_move.y)).limit_length(1.0)
		# C 键切换蹲伏（按一下蹲、再按一下起）
		var c_down := Input.is_key_pressed(KEY_C)
		if c_down and not _crouch_key_was_down:
			crouched = not crouched
		_crouch_key_was_down = c_down
		want_crouch = crouched
		running = (Input.is_key_pressed(KEY_SHIFT) or touch_move.length() > 0.86) and not want_crouch

				# v0.67：1 主武器 / 2 副武器 / Q 切换主副；R 换弹（背包面板打开时锁定不切）
		if not ui_menu_open and not build_mode:
			if _key_just(KEY_1):
				equip_slot(0)
			if _key_just(KEY_2):
				equip_slot(1)
			if _key_just(KEY_Q):
				toggle_weapon()
		if _key_just(KEY_R) and not ui_menu_open and not build_mode:
			request_reload()

		var gun_mode := model != null and model.is_gun_equipped()
		var _in_lock := ui_menu_open or is_healing() or build_mode
		var mouse_l := Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT) and not ui_block_mouse and not _in_lock
		if gun_mode:
			# 持枪状态：左键/空格/触屏开火键射击，右键或瞄准切换键举枪瞄准
			want_attack = false
			if gathering and not _in_lock:
				_end_gather(false)
			# v0.86 持枪时贴近地面掉落物/可搜尸体：主键先变「拾取 / 搜尸」，不误开火（贴近收枪去捡，走开继续持枪）
			if _interact_ready() and (touch_fire or mouse_l or Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_J)):
				model.set_gun_aim(false)
				aim_locked = false
				_aim_face_lock = false
				try_attack()
			else:
				var rmb := Input.is_mouse_button_pressed(MOUSE_BUTTON_RIGHT) and not _in_lock
				model.set_gun_aim(false if _in_lock else (aim_locked or touch_fire or mouse_l or rmb))
				var f_now := (touch_fire or Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_J) or mouse_l) and not _in_lock
				_aim_face_lock = false
				if f_now and not model.is_reloading() and not model.is_switching():
					if model.get_mag_ammo() <= 0:
						model.start_reload()
					else:
						_update_gun_fire(delta)
				elif not _in_lock and (touch_fire or mouse_l or rmb or aim_locked) and not model.is_reloading():
					# 瞄准时即便没按住射击也朝最近目标缓转
					var zt := _find_gun_target(22.0)
					if zt != null:
						look_at_pos(zt.global_position)
						_aim_face_lock = true
		else:
			model.set_gun_aim(false)
			aim_locked = false
			_aim_face_lock = false
			want_attack = (touch_fire or mouse_l or Input.is_key_pressed(KEY_SPACE) or Input.is_key_pressed(KEY_J)) and not _in_lock
			if want_attack and not gathering:
				var zn := _find_nearest_zombie(3.4)   # 近战纯按距离锁最近的怪（不带角度评分偏移）
				if zn != null:
					look_at_pos(zn.global_position)
		# K 键：双腿并踹 + 后空翻退两步（对面前的丧尸）
		var k_down := Input.is_key_pressed(KEY_K) and not _in_lock
		if k_down and not _kick_key_was_down and _swing_t <= 0.0 and not gathering:
			try_kick()
		_kick_key_was_down = k_down

	# 生存读条结算（两种控制模式通用）：移动输入或受击打断且不扣材料，读满才扣物品回血
	if heal_kind != "":
		var move_cancel := mv.length() > 0.16 or (not demo_control and touch_move.length() > 0.16)
		if hp <= 0.0:
			_cancel_heal("")
		elif move_cancel and not demo_control:
			_cancel_heal("移动打断包扎，材料未消耗")
		elif move_cancel and demo_control and not is_zero_approx(demo_move.length()):
			_cancel_heal("移动打断包扎，材料未消耗")
		else:
			heal_t -= delta
			if heal_t <= 0.0:
				_finish_heal()
	_update_heal_bar()
	if ui_menu_open or is_healing():
		mv = Vector3.ZERO
		running = false
		want_crouch = crouched
		want_attack = false

	crouch_ratio = move_toward(crouch_ratio, 1.0 if want_crouch else 0.0, delta * 5.0)
	model.crouch_ratio = crouch_ratio

	# 踢击 + 后空翻退两步进行中：锁死位移曲线与朝向，不受摇杆/按键移动影响
	if _swing_t > 0.0 and _swing_mode == "kick":
		_kick_physics(delta)
		gather_prompt = ""
		return

	if want_attack and not gathering and not ui_menu_open and not is_healing():
		try_attack()

	var has_input := mv.length() > 0.05
	if has_input:
		mv = mv.normalized()
	# 采集途中主动移动 → 中断采集（进度保留 50%）
	if gathering and has_input:
		_end_gather(true)
	# 采集状态：移速归零，按固定间隔循环挥动（上一挥结束就接下一挥）
	if gathering:
		if gather_target == null or not is_instance_valid(gather_target) or gather_target.dead:
			_end_gather(false)
		elif attack_cd <= 0.0 and _swing_t <= 0.0:
			# 出手前先自动贴近到「刃口能真实咬进树皮/矿面」的理想站距（避免站 1.8~2.4m 外砍空气）
			var to_r := gather_target.global_position - global_position
			to_r.y = 0.0
			var ideal_d := 1.10 if gather_kind == "chop" else 1.42
			if gather_target.kind == "hemp":
				ideal_d = 0.88   # 明日之后徒手采麻贴近麻丛，双手正好伸进叶簇
			var dist_r := to_r.length()
			if dist_r > ideal_d + 0.12:
				face_pos(gather_target.global_position)
				rotation.y = yaw
				facing = Vector3(-sin(yaw), 0.0, -cos(yaw))
				move_and_collide(to_r.normalized() * minf(dist_r - ideal_d, 4.5 * delta))
			else:
				# v0.75 连续采集：按目标剩余进度算好本次要采几记（麻 3 记×1.17≈3.0s；树/矿 5 记×1.0≈4.56s 到倒；铲挖 5 记×1.8≈7.74s）
				gather_cycles_done = 0
				gather_base_eff = gather_target.eff_hits
				gather_cycles_need = maxi(1, int(ceil((gather_target.max_hp - gather_base_eff) / maxf(_gather_hit_step(gather_target), 0.05) - 0.001)))
				_start_swing(gather_kind)

	# 目标速度：无输入 0（进减速），蹲=蹲速，Shift=跑速，否则走速；挥砍中压到 35%
	var vt := 0.0
	var in_yaw := atan2(-mv.x, -mv.z)
	var in_diff := absf(wrapf(in_yaw - yaw, -PI, PI))   # 输入方向离当前朝向还差多少（0=正前、PI=正后）
	if has_input and not gathering:
		vt = RUN_SPEED if running else WALK_SPEED
		if want_crouch:
			vt = CROUCH_SPEED
		if _swing_t > 0.0:
			vt *= 0.35
	_update_speed(vt, delta)
	model.move_speed = speed
	model.chop_loop = gathering and (gather_kind == "chop" or gather_kind == "mine")
	model.pluck_active = gathering and gather_kind == "pluck"
	model.pluck_target = gather_target if gather_kind == "pluck" else null
	if model.pluck_active:
		# v0.74：拔采手部相位直接跟这一记的挥动时间对齐（0→1.10s 正好一个周期，p=0.56 拔出瞬间=命中/走满进度），不再自由累加漂移
		model.pluck_phase = clampf(_swing_dur - maxf(_swing_t, 0.0), 0.0, _swing_dur) if _swing_t > 0.0 else 0.0
	else:
		model.pluck_phase = -1.0
	model.heal_anim_kind = heal_kind
	model.heal_anim_progress = heal_progress()
	if has_input:
		model.run_ratio = move_toward(model.run_ratio, 1.0 if (running and not want_crouch) else 0.45, delta * 4.5)
	else:
		model.run_ratio = move_toward(model.run_ratio, 0.0, delta * 4.5)

	# 朝向：v0.71 正常人转身（起转角加速 → 峰值限速 → 临近目标按制动曲线收速落位）；挥砍/采集期间锁朝向
	var face_yaw := yaw
	var want_face := false
	if has_input and not _aim_face_lock:
		face_yaw = in_yaw
		want_face = true
	elif _has_look:
		face_yaw = _look_yaw
		want_face = true
	elif has_input:
		face_yaw = in_yaw
		want_face = true
	_has_look = false
	_turn_omega = 0.0
	_turn_rem = 0.0
	if want_face and _swing_t <= 0.0:
		var diff := wrapf(face_yaw - yaw, -PI, PI)
		var ad := absf(diff)
		var s := signf(diff)
		# 允许的最大角速度随剩余夹角下降：√(2·TURN_DECEL·d)，接近目标自动减速「轻稳对上」
		var want_v := s * minf(TURN_MAX, sqrt(2.0 * TURN_DECEL * ad))
		var same_dir := _turn_vel * s >= 0.0
		var rate := TURN_ACCEL if (same_dir and absf(_turn_vel) < absf(want_v)) else TURN_DECEL
		_turn_vel = move_toward(_turn_vel, want_v, rate * delta)
		var step := _turn_vel * delta
		if ad <= absf(step) + 0.002:
			step = diff
			_turn_vel = 0.0
		yaw = wrapf(yaw + step, -PI, PI)
		_turn_omega = step / maxf(delta, 0.0001)
		_turn_rem = wrapf(face_yaw - yaw, -PI, PI)
	else:
		_turn_vel = 0.0
	# 转身时身体向内侧倾斜 3°~8°（随角速度变化），不转时平滑回正；起倾稍慢半拍（先迈脚再压身）
	var lean_t := 0.0
	if absf(_turn_omega) > 0.2:
		lean_t = signf(_turn_omega) * deg_to_rad(lerpf(TURN_LEAN_MIN_DEG, TURN_LEAN_MAX_DEG, clampf(absf(_turn_omega) / TURN_MAX, 0.0, 1.0)))
	turn_lean = lerpf(turn_lean, lean_t, 1.0 - exp(-10.0 * delta))
	model.turn_lean = turn_lean
	# 动画状态（v0.14）：有没有方向输入 / 相对朝向的移动方向（8 方向 blend space）/ 转身角速度与剩余夹角
	model.move_input = has_input
	if has_input:
		model.move_dir = wrapf(in_yaw - yaw, -PI, PI)
	else:
		model.move_dir = 0.0
	# v0.71 转身迈步权重：输入方向和朝向夹角 35°→110° 渐入到满（反向转身=1）。腿改走正向步行循环、脚步按转过角度推进，
	# 不再用倒走/侧滑步态去凑转身——观感就是「先挪脚、身子拧过来、再迈步走开」
	var pivot_t := 0.0
	if has_input and not gathering and not _aim_face_lock and _swing_t <= 0.0:
		pivot_t = smoothstep(deg_to_rad(35.0), deg_to_rad(110.0), in_diff)
	_pivot_w = move_toward(_pivot_w, pivot_t, delta / 0.08)
	model.pivot_w = _pivot_w
	model.turn_omega = _turn_omega
	model.turn_rem = _turn_rem

	rotation.y = yaw
	facing = Vector3(-sin(yaw), 0.0, -cos(yaw))
	velocity.x = facing.x * speed
	velocity.z = facing.z * speed
	velocity.y = 0.0
	move_and_slide()
	global_position.x = clampf(global_position.x, bound_min.x, bound_max.x)
	global_position.z = clampf(global_position.z, bound_min.y, bound_max.y)
	_apply_floor_y(delta)

	_hit_flash = maxf(0.0, _hit_flash - delta)
	if _key_just(KEY_H):
		show_hit_range = not show_hit_range
	if _swing_t > 0.0:
		# 近战蓄力期间持续追踪锁定目标：目标横移也能跟上；锁定目标中途死亡立即改锁新的最近怪
		if _swing_mode == "slash" and not _hit_done and auto_face_assist:
			if _melee_locked == null or not is_instance_valid(_melee_locked) or _melee_locked.dead:
				_melee_locked = _find_nearest_zombie(MELEE_LOCK_RANGE)
			if _melee_locked != null:
				face_pos(_melee_locked.global_position)
				rotation.y = yaw
				facing = Vector3(-sin(yaw), 0.0, -cos(yaw))
		_swing_t -= delta
		if not _hit_done and _swing_t <= _swing_dur - _swing_delay:
			_hit_done = true
			_do_hit()
		if _swing_t <= 0.0:
			if gathering and gather_target != null and is_instance_valid(gather_target) and not gather_target.dead and _swing_mode == gather_kind:
				# v0.75 连续采集：这一记刚收势就无缝接下一记（不留空档、进度条不停顿）
				var over_c := -_swing_t
				gather_cycles_done += 1
				_start_swing(gather_kind)
				_swing_t = maxf(_swing_dur - over_c, 0.0001)
			else:
				_swing_t = -1.0
				_melee_locked = null

		# v0.74：采集中进度条缓慢连续走条（按这一记的出手进度填到下一格，命中帧刚好走满）
	_update_gather_progress_vis()
		# v0.67：采集完/走离后把临时工具换回主副武器
	_update_auto_tool()
	# LDoE 采集键提示：靠近可采集物且周围 2.6m 内无怪时，右下大圆键显示当前工具图标 + 砍伐/挖矿/挖掘/采麻 + 耐久条
	var near := get_gather_hint_target()
	if near != null and not gathering:
		var tool_k := gather_tool_for_kind(near.kind)
		var kn := "徒手" if tool_k == "unarmed" else _wep_cn(tool_k)
		if near.kind == "tree":
			gather_prompt = "点击「砍伐」采木材 · 当前工具：%s" % kn
		elif near.kind == "hemp":
			gather_prompt = "点击「采麻」收布料（可做绷带） · 当前工具：%s" % kn
		elif model != null and model.weapon_kind == "shovel":
			gather_prompt = "点击「挖掘」采石料 · 当前工具：%s" % kn
		else:
			gather_prompt = "点击「挖矿」采石料 · 当前工具：%s" % kn
	else:
		gather_prompt = ""


func _key_just(key: int) -> bool:
	var now := Input.is_key_pressed(key)
	var was := bool(_keys_down.get(key, false))
	_keys_down[key] = now
	return now and not was

func slot_weapon(slot: int) -> String:
	return String(wep_slots[clampi(slot, 0, wep_slots.size() - 1)])


func _wep_cn(k: String) -> String:
	return String(Humanoid.WEAPON_CN.get(k, k))


# 点按底部主/副武器格（或按 1 / 2）：掏出该槽武器
func equip_slot(slot: int) -> void:
	if slot < 0 or slot > 1:
		return
	if wep_slot == slot and model != null and model.weapon_kind == slot_weapon(slot) and not model.is_switching():
		return
	wep_slot = slot
	switch_weapon(slot_weapon(slot), slot)


# Q / 「换」：主副来回切
func toggle_weapon() -> void:
	equip_slot(1 - wep_slot)


# 交换主副两格位置（继续拿着手里那把，槽位对调）
func swap_weapon_slots() -> void:
	var a := String(wep_slots[0])
	wep_slots[0] = wep_slots[1]
	wep_slots[1] = a
	wep_slot = 1 - wep_slot
	_auto_tool = ""
	if gathering:
		_end_gather(true)
	model.notice.emit("主副已交换：主 %s · 副 %s" % [_wep_cn(String(wep_slots[0])), _wep_cn(String(wep_slots[1]))])
	if model != null and model.weapon_kind != slot_weapon(wep_slot) and not (MELEE_DEFS.has(slot_weapon(wep_slot)) and is_weapon_broken(slot_weapon(wep_slot))):
		model.equip_weapon(slot_weapon(wep_slot))


# 背包「主副武器」页：把某把武器装进指定槽位（已在另一槽则两槽互换）
func assign_slot(slot: int, kind: String) -> void:
	if slot < 0 or slot > 1 or not Humanoid.is_valid_weapon_kind(kind):
		return
	var other := 1 - slot
	if String(wep_slots[slot]) == kind:
		if wep_slot != slot:
			equip_slot(slot)
		return
	if String(wep_slots[other]) == kind:
		wep_slots[other] = wep_slots[slot]
	wep_slots[slot] = kind
	if slot == wep_slot:
		_auto_tool = ""
		if model != null and model.weapon_kind != kind:
			switch_weapon(kind, slot)
			return
	model.notice.emit("%s武器已装为「%s」" % ["主" if slot == 0 else "副", _wep_cn(kind)])


# 切换武器（手机主副武器格 / 键盘 1·2 Q / 背包 / 演示统一入口）
# slot >= 0：装进指定槽位；slot < 0：已在主/副槽→切到那个槽，否则放进当前槽（老接口兼容）
func switch_weapon(kind: String, slot: int = -1) -> void:
	if model == null:
		return
	if not Humanoid.is_valid_weapon_kind(kind):
		return
	if MELEE_DEFS.has(kind) and is_weapon_broken(kind):
		model.notice.emit("「%s」已损坏，打开背包在「工具修理」页重做" % String(MELEE_DEFS[kind]["name"]))
		return
	if slot == 0 or slot == 1:
		var other := 1 - slot
		if String(wep_slots[other]) == kind and String(wep_slots[slot]) != kind:
			wep_slots[other] = wep_slots[slot]
		wep_slots[slot] = kind
		wep_slot = slot
	elif String(wep_slots[0]) == kind:
		wep_slot = 0
	elif String(wep_slots[1]) == kind:
		wep_slot = 1
	else:
		wep_slots[wep_slot] = kind
	_auto_tool = ""
	if model.weapon_kind == kind and not model.is_switching():
		return
	if gathering:
		_end_gather(true)
	if is_healing():
		_cancel_heal("")
	_swing_t = -1.0
	_hit_done = true
	_melee_locked = null
	attack_cd = maxf(attack_cd, 0.1)
	model.switch_weapon(kind)


# 这次采集该用哪把工具：手里已是合适工具（未损坏）就沿用（如特意拿工兵铲来「挖掘」）；
# 否则按偏好顺序取第一把没坏的；全坏 → 徒手
func gather_tool_for_kind(rk: String) -> String:
	if rk == "hemp":
		return "unarmed"
	var kk := "tree" if rk == "tree" else "rock"
	var pref: Array = GATHER_TOOL_PREF.get(kk, [])
	var keep: Array = GATHER_TOOL_KEEP.get(kk, [])
	var cur: String = model.weapon_kind if model != null else "machete"
	if keep.has(cur) and not is_weapon_broken(cur):
		return cur
	for tk in pref:
		if not is_weapon_broken(String(tk)):
			return String(tk)
	return "unarmed"


# 采集结束/走离资源点后：把临时换上的工具换回当前主/副武器
func _update_auto_tool() -> void:
	if _auto_tool == "" or model == null:
		return
	if gathering or _swing_t > 0.0 or model.is_switching():
		return
	if get_gather_hint_target() != null:
		return
	_auto_tool = ""
	var back := slot_weapon(wep_slot)
	if MELEE_DEFS.has(back) and is_weapon_broken(back):
		return
	if model.weapon_kind != back:
		model.equip_weapon(back)

func request_reload() -> void:
	if model != null and model.is_gun_equipped():
		model.start_reload()

func toggle_aim() -> void:
	if model == null:
		return
	if not model.is_gun_equipped():
		aim_locked = false
		model.notice.emit("先切换到枪械再瞄准")
		return
	aim_locked = not aim_locked

func toggle_crouch() -> void:
	crouched = not crouched

func _find_gun_target(max_dist: float) -> Node3D:
	var tree := get_tree()
	if tree == null:
		return null
	var best: Node3D = null
	var best_score := 99999.0
	for z in tree.get_nodes_in_group("zombies"):
		if z.get("dead") == true:
			continue
		var to: Vector3 = z.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d > max_dist or d < 0.05:
			continue
		var ang := facing.angle_to(to.normalized())
		var score := d + ang * 2.2
		if score < best_score:
			best_score = score
			best = z
	return best

# 纯距离最近索敌：不带角度权重，用于近战「锁定最近的怪」
func _find_nearest_zombie(max_dist: float) -> Node3D:
	var tree := get_tree()
	if tree == null:
		return null
	var best: Node3D = null
	var best_d := max_dist
	for z in tree.get_nodes_in_group("zombies"):
		if z.get("dead") == true:
			continue
		var to: Vector3 = z.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d <= best_d:
			best_d = d
			best = z
	return best

# ============ v0.76：人物属性（从 2D 版《废土孤影》搬来：装备 / 食物词条改这里，不改公式常量）============
# attr_flat[id] = 固定值加成；attr_pct[id] = 百分比加成（0.15 = +15%）。暂时都为空，等装备/食物词条来填。
var attr_flat := {}
var attr_pct := {}


func get_attr(id: String) -> float:
	var base := _attr_base(id)
	var v := (base + float(attr_flat.get(id, 0.0))) * maxf(1.0 + float(attr_pct.get(id, 0.0)), 0.0)
	return maxf(v, 0.0)


## 属性基础值（全部来自 3D 版现有机制；未启用的机制返回 0 / 1）
func _attr_base(id: String) -> float:
	match id:
		"hp_max": return MAX_HP
		"bag_slots": return float(inv.size())
		"fire_rate": return 1.0
		"reload_speed": return 1.0
		"atk_speed": return 1.0
		"reach_max":
			if model != null and MELEE_DEFS.has(model.weapon_kind):
				return float(MELEE_DEFS[model.weapon_kind]["range"])
			return ATTACK_RANGE
		"arc_deg": return rad_to_deg(ATTACK_HALF_ARC) * 2.0
		"recover": return ATTACK_RECOVER
		"melee_dur_loss": return 1.0
		"gather_yield": return 50.0
		"rare_drop": return ResourceNode3D.RARE_CHANCE * 100.0
		"gather_speed": return 1.0
		"tool_dur_loss": return 1.0
		"loot_speed": return 1.0
		"move_speed": return WALK_SPEED
		"sprint_speed": return RUN_SPEED / WALK_SPEED
		"noise_coef": return 1.0
		"detect_dist": return CROUCH_SENSE_MUL
	return 0.0


## 属性面板里文本型的两项（伤害随武器/枪械）
func attr_text(id: String) -> String:
	match id:
		"melee_atk": return "柴刀34·撬棍46·铲56"
		"ranged_atk": return "步枪28·手枪20·UZI17·猎枪7×15"
	return ""


func _update_gun_fire(_delta: float) -> void:
	if model == null:
		return
	var zt := _find_gun_target(22.0 if model.weapon_kind == "rifle" else 16.0)
	if zt != null:
		look_at_pos(zt.global_position)
		_aim_face_lock = true
		var err := absf(wrapf(_look_yaw - yaw, -PI, PI))
		var dist := global_position.distance_to(zt.global_position)
		if err < 0.34 or dist < 2.0:
			if model.fire_gun():
				add_noise(float(NOISE_GUN.get(model.weapon_kind, 13.0)))
	else:
		_aim_face_lock = false
		if model.fire_gun():
			add_noise(float(NOISE_GUN.get(model.weapon_kind, 13.0)))

# 加减速曲线：加速 v = v0 + (vt-v0)·(t/0.15)²（ease-in），减速 v = vt + (v0-vt)·(1-t/0.12)²（ease-out）
func _update_speed(vt: float, delta: float) -> void:
	if _ramp_mode == 0:
		if vt > speed + 0.01:
			_ramp_mode = 1
			_ramp_t = 0.0
			_ramp_v0 = speed
			_ramp_vt = vt
		elif vt < speed - 0.01:
			_ramp_mode = -1
			_ramp_t = 0.0
			_ramp_v0 = speed
			_ramp_vt = vt
		else:
			speed = vt
			return
	elif absf(vt - _ramp_vt) > 0.01:
		# 曲线途中目标速度变了（走↔跑、开始/结束挥砍）：从当前速度重新起一段曲线，速度连续不跳变
		_ramp_mode = 1 if vt > speed else -1
		_ramp_t = 0.0
		_ramp_v0 = speed
		_ramp_vt = vt
	_ramp_t += delta
	var dur := ACCEL_TIME if _ramp_mode == 1 else DECEL_TIME
	var q := clampf(_ramp_t / dur, 0.0, 1.0)
	if _ramp_mode == 1:
		speed = _ramp_v0 + (_ramp_vt - _ramp_v0) * q * q
	else:
		var e := 1.0 - q
		speed = _ramp_vt + (_ramp_v0 - _ramp_vt) * e * e
	if q >= 1.0:
		speed = _ramp_vt
		_ramp_mode = 0


# 演示/传送用：把移动状态清零
func reset_motion() -> void:
	speed = 0.0
	_ramp_mode = 0
	_ramp_t = 0.0
	_ramp_v0 = 0.0
	_ramp_vt = 0.0
	_turn_omega = 0.0
	_turn_vel = 0.0
	_pivot_w = 0.0
	_turn_rem = 0.0
	turn_lean = 0.0
	_has_look = false
	velocity = Vector3.ZERO
	if model != null:
		model.move_speed = 0.0
		model.turn_lean = 0.0
		model.pivot_w = 0.0
		model.reset_gait_state()


# 平滑朝目标看（只设目标方向，由物理帧按 10 rad/s 转过去）
func look_at_pos(p: Vector3) -> void:
	var to := p - global_position
	to.y = 0.0
	if to.length() > 0.01:
		_look_yaw = atan2(-to.x, -to.z)
		_has_look = true


func is_crouching() -> bool:
	return crouch_ratio > 0.5


func face_pos(p: Vector3) -> void:
	var to := p - global_position
	to.y = 0.0
	if to.length() > 0.01:
		yaw = atan2(-to.x, -to.z)


# 周围可采集物（2.45m 内最近的、没枯竭的）；用来给交互提示和采集锁定目标
func scan_resource() -> ResourceNode3D:
	var tree := get_tree()
	if tree == null:
		return null
	var best: ResourceNode3D = null
	var best_d := GATHER_RANGE
	var best_front: ResourceNode3D = null
	var best_front_d := GATHER_RANGE
	for r in tree.get_nodes_in_group("resources"):
		if r.dead:
			continue
		var to: Vector3 = r.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d > GATHER_RANGE:
			continue
		if d < best_d:
			best_d = d
			best = r
		var ang := facing.angle_to(to.normalized()) if d > 0.05 else 0.0
		if ang <= 1.05 and d < best_front_d:
			best_front_d = d
			best_front = r
	return best_front if best_front != null else best


# 这次出手该用哪套动作：身边有丧尸 → 战斗挥砍；身边有树 → 横砍；身边有石头 → 竖挖
func _scan_action() -> String:
	var tree := get_tree()
	if tree == null:
		return "slash"
	for z in tree.get_nodes_in_group("zombies"):
		if z.dead:
			continue
		var to: Vector3 = z.global_position - global_position
		to.y = 0.0
		if to.length() < 2.6:
			return "slash"
	var r := scan_resource()
	if r != null:
		if r.kind == "hemp":
			return "pluck"   # 明日之后：麻是草本，徒手拔采不拿斧/铲劈
		return "chop" if r.kind == "tree" else "mine"
	return "slash"


func _start_swing(mode: String) -> void:
	var dur := ATTACK_DUR
	var delay := ATTACK_HIT_DELAY
	if mode == "chop":
		dur = CHOP_DUR
		delay = dur * 0.56
		if gather_target != null and is_instance_valid(gather_target) and gather_target.kind == "hemp":
			dur = 0.80
			delay = dur * 0.52
	elif mode == "pluck":
		# 明日之后徒手采麻：1.17s 一记交替拔取，p=0.56（拔出瞬间）结算；固定 3 记连续拔完一丛（≈3.0s）
		dur = PLUCK_DUR
		delay = dur * 0.56
	elif mode == "mine":
		if model != null and model.weapon_kind == "shovel":
			# 工兵铲「挖掘」：插铲→右脚踩踏板压到底（p=0.30 命中）→拔铲提到胸口高度→向右侧扬土甩出→收回，单记 1.8s
			dur = 1.8
			delay = dur * 0.30
		else:
			dur = MINE_DUR
			delay = dur * 0.56
	elif model != null and MELEE_DEFS.has(model.weapon_kind):
		dur = float(MELEE_DEFS[model.weapon_kind]["dur"])
		delay = float(MELEE_DEFS[model.weapon_kind]["delay"])
	_swing_mode = mode
	_swing_dur = dur
	_swing_delay = delay
	attack_cd = dur
	_swing_t = dur
	_hit_done = false
	model.play_attack(dur, mode)


# —— v0.18 踢击 + 后空翻退两步 ——
# 触发：玩家按 K（或演示脚本调用）。跑向丧尸 → 一脚踹在它身上 → 后空翻向后落地 → 再倒退两步；被踢中的丧尸趔趄后退两步
func try_kick() -> bool:
	if attack_cd > 0.0 or _swing_t > 0.0:
		return false
	gathering = false
	gather_target = null
	gather_kind = ""
	if model != null:
		model.pluck_active = false
		model.pluck_target = null
	speed = 0.0
	_ramp_mode = 0
	_swing_mode = "kick"
	_swing_dur = KICK_DUR
	_swing_delay = KICK_HIT_DELAY
	attack_cd = KICK_DUR
	_swing_t = KICK_DUR
	_hit_done = false
	rotation.y = yaw
	facing = Vector3(-sin(yaw), 0.0, -cos(yaw))
	model.play_attack(KICK_DUR, "kick")
	return true


func _kick_physics(delta: float) -> void:
	var dur := _swing_dur
	var e := clampf(dur - _swing_t, 0.0, dur)
	# 位移曲线（秒）：0–0.24 并腿起跳往前跳到对方身上（约 0.55m）→ 0.24–0.384 踩实压住蓄力不动 → 0.384–0.888 借力后空翻后移 1.95m → 0.888–1.20 落地倒退两步 0.70m
	var vf := 0.0
	var vb := 0.0
	if e < 0.24:
		vf = 2.85    # 并腿跳起往前扑到对方身上，约 0.68m 送上去踩住
	elif e < 0.384:
		pass
	elif e < 0.888:
		var q := (e - 0.384) / 0.504
		vb = KICK_BACK_DIST * PI / (2.0 * 0.504) * sin(PI * q)
	elif e < dur:
		var q2 := (e - 0.888) / (dur - 0.888)
		vb = (KICK_STEP_DIST / (dur - 0.888)) * (0.35 + 1.05 * absf(sin(TAU * q2))) / 1.018
	rotation.y = yaw
	facing = Vector3(-sin(yaw), 0.0, -cos(yaw))
	velocity = facing * (vf - vb)
	velocity.y = 0.0
	move_and_slide()
	global_position.x = clampf(global_position.x, bound_min.x, bound_max.x)
	global_position.z = clampf(global_position.z, bound_min.y, bound_max.y)
	_apply_floor_y(delta)
	model.move_speed = 0.0
	model.move_input = false
	model.chop_loop = false
	model.run_ratio = move_toward(model.run_ratio, 0.2, delta * 6.0)
	_swing_t -= delta
	if not _hit_done and _swing_t <= dur - _swing_delay:
		_hit_done = true
		_kick_hit()
	if _swing_t <= 0.0:
		_swing_t = -1.0
		speed = 0.0
		_ramp_mode = 0


func _kick_hit() -> void:
	var tree := get_tree()
	if tree == null:
		return
	var hit_any := false
	for z in tree.get_nodes_in_group("zombies"):
		if z.dead:
			continue
		var to: Vector3 = z.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d > KICK_RANGE + 0.55:
			continue
		var ang := facing.angle_to(to.normalized()) if d > 0.05 else 0.0
		if ang <= KICK_HALF_ARC or d < 1.0:
			z.take_damage(KICK_DMG, facing, self, {"weapon": "kick"})
			if not z.dead and z.has_method("kick_back"):
				z.kick_back(facing, KICK_STAG_DIST, KICK_STAG_DUR)
			# 踹中的尘土/闷响（落在对方胸腹高度，向后飞散）
			FX3D.burst(get_parent(), z.global_position + Vector3(0.0, 1.05, 0.0) + facing * 0.22, Color(0.86, 0.80, 0.66), 9, 3.0, 0.045, 0.26, -8.0, Vector3(0.0, 0.6, 0.0) - facing * 0.5, 70.0)
			hit_any = true
	if hit_any:
		hit_landed.emit()


func try_attack() -> void:
	if attack_cd > 0.0:
		return
	# v0.86 手动交互优先：靠近地面掉落物/可搜尸体时按主键 = 拾取 / 打开搜尸面板（不挥砍；枪也一样）
	if _interact_ready() and not gathering:
		attack_cd = 0.25
		interact_used.emit(interact_kind, interact_target)
		return
	if model != null and model.is_gun_equipped():
		return
	var mode := _scan_action()
	if mode == "chop" or mode == "mine" or mode == "pluck":
		# 进入采集状态：锁定目标、面向它，开始循环挥动
		var r := scan_resource()
		if r != null:
			gather_target = r
			gather_kind = mode
			gathering = true
			# v0.67：采集工具自动选并换到手里（树→石斧 / 矿→石镐 / 手里已是合适工具就沿用 / 麻→徒手）
			if r.kind != "hemp" and model != null:
				var tool_k := gather_tool_for_kind(r.kind)
				if tool_k != model.weapon_kind:
					_auto_tool = tool_k
					model.equip_weapon(tool_k)
			face_pos(r.global_position)
			rotation.y = yaw
			facing = Vector3(-sin(yaw), 0.0, -cos(yaw))
			# v0.75：首记也按目标剩余进度算好总记数（否则第一记按 1 记的短时长提前走满条）
			gather_cycles_done = 0
			gather_base_eff = r.eff_hits
			gather_cycles_need = maxi(1, int(ceil((r.max_hp - gather_base_eff) / maxf(_gather_hit_step(r), 0.05) - 0.001)))
			_start_swing(mode)
			return
	# 近战出手即锁定最近的怪（auto_face_assist 关闭的扇形边界测试保持固定朝向不转锁）
	_melee_locked = null
	if auto_face_assist:
		_melee_locked = _find_nearest_zombie(MELEE_LOCK_RANGE)
		if _melee_locked != null:
			face_pos(_melee_locked.global_position)
			rotation.y = yaw
			facing = Vector3(-sin(yaw), 0.0, -cos(yaw))
	_start_swing("slash")


# v0.74 采麻/砍树/挖矿的进度条「缓慢走」：命中前按当前这一记的出手进度（0→命中帧）把显示进度连续填到下一格，
# 命中瞬间 hit() 结算 eff_hits 正好接上；不再出现的只在命中帧 0 → 50% → 100% 的节点式跳动。
func _gather_hit_step(_r: ResourceNode3D) -> float:
	return 1.0   # v0.75 每记固定 +1 进度（麻/树/矿/铲一致）


# v0.75：采集是「一次连续的固定时长过程」——进度条从起点到终点匀速直线走满，中间不顿、不按记跳格。
# 每次采集的固定总时长 = (要采的记数 - 1 + 命中相位) × 单记周期：
#   采麻 3 记×1.17s（命中相位 0.56）→ 2.995s ≈ 3.0s；砍树 5 记×1.0s → 4.56s；挖矿 5 记×1.0s → 4.56s；铲挖 5 记×1.8s → 7.74s
func _update_gather_progress_vis() -> void:
	if not gathering or gather_target == null or not is_instance_valid(gather_target) or gather_target.dead:
		return
	var r: ResourceNode3D = gather_target
	if _swing_t > 0.0 and _swing_mode == gather_kind:
		var cyc := maxf(_swing_dur, 0.001)
		var hit_frac := clampf(_swing_delay / cyc, 0.0, 1.0)
		var total := (float(maxi(1, gather_cycles_need) - 1) + hit_frac) * cyc
		var elapsed := float(gather_cycles_done) * cyc + clampf(cyc - _swing_t, 0.0, cyc)
		var frac := clampf(elapsed / maxf(total, 0.001), 0.0, 1.0)
		var remain := maxf(r.max_hp - gather_base_eff, 0.0001)
		r.set_live_progress(minf(r.max_hp, gather_base_eff + remain * frac))
	else:
		r.clear_live_progress()


func _end_gather(interrupted: bool) -> void:
	if gather_target != null and is_instance_valid(gather_target):
		gather_target.clear_live_progress()
	if interrupted and gather_target != null and is_instance_valid(gather_target) and not gather_target.dead:
		gather_target.soften_progress()   # 拍一半的进度保留 50%
	gathering = false
	gather_target = null
	gather_kind = ""
	_swing_t = -1.0
	_hit_done = true
	_melee_locked = null
	attack_cd = 0.0
	gather_cycles_done = 0
	gather_cycles_need = 1
	gather_base_eff = 0.0


# 单体索敌：优先正前方 ±60° 扇形（半径 ATTACK_RANGE 内）距离最近的 1 只；
# 扇形内无候选时，才在完全贴身内圈（<ATTACK_INNER_RADIUS）里取最近的 1 只，避免背后擦边抢走正面挥砍
func cur_melee_range() -> float:
	if model != null and MELEE_DEFS.has(model.weapon_kind):
		return float(MELEE_DEFS[model.weapon_kind]["range"])
	return ATTACK_RANGE

func cur_melee_dmg() -> float:
	if model != null and MELEE_DEFS.has(model.weapon_kind):
		return float(MELEE_DEFS[model.weapon_kind]["dmg"])
	return DMG

func cur_melee_name() -> String:
	if model != null and MELEE_DEFS.has(model.weapon_kind):
		return String(MELEE_DEFS[model.weapon_kind]["name"])
	return "武器"

func pick_melee_target(max_r: float = -1.0) -> Node3D:
	var rng := cur_melee_range() if max_r < 0.0 else max_r
	var tree := get_tree()
	if tree == null:
		return null
	var best_cone: Node3D = null
	var best_cone_d := INF
	var best_inner: Node3D = null
	var best_inner_d := INF
	for z in tree.get_nodes_in_group("zombies"):
		if z.dead:
			continue
		var to: Vector3 = z.global_position - global_position
		to.y = 0.0
		var d := to.length()
		if d > rng:
			continue
		var ang := facing.angle_to(to.normalized()) if d > 0.001 else 0.0
		if ang <= ATTACK_HALF_ARC:
			if d < best_cone_d:
				best_cone_d = d
				best_cone = z
		elif d < ATTACK_INNER_RADIUS:
			if d < best_inner_d:
				best_inner_d = d
				best_inner = z
	return best_cone if best_cone != null else best_inner


func _do_hit() -> void:
	var hemp_plucked := false
	var tree := get_tree()
	if tree == null:
		return
	# 软锁面向：只对「正前方 ±75°、半径 ATTACK_RANGE+0.25 内」最近的丧尸微调朝向，避免向远处或背后瞬间转身
	if auto_face_assist:
		var best: Node3D = null
		var best_d := ATTACK_RANGE + 0.25
		for z in tree.get_nodes_in_group("zombies"):
			if z.dead:
				continue
			var to: Vector3 = z.global_position - global_position
			to.y = 0.0
			var d := to.length()
			if d < best_d and d > 0.05 and facing.angle_to(to.normalized()) <= 1.31:
				best_d = d
				best = z
		if best != null:
			face_pos(best.global_position)
			rotation.y = yaw
			facing = Vector3(-sin(yaw), 0.0, -cos(yaw))

	# 刀光已按验收要求全部去掉（不再生成月牙刃光/砍柴弧光），命中反馈保留血点、碎屑与飘字
	if _swing_mode == "slash":
		_hit_flash = 0.20

	# 近战单体规则 + 锁定最近的怪：优先打本刀锁定目标（仍在攻击距离内），锁定目标跑出范围才退回扇形最近单体
	var hit_any := false
	var cur_r := cur_melee_range()
	var target_z: Node3D = null
	if _swing_mode == "slash" and _melee_locked != null and is_instance_valid(_melee_locked) and not _melee_locked.dead:
		if _melee_locked.global_position.distance_to(global_position) <= cur_r:
			face_pos(_melee_locked.global_position)
			rotation.y = yaw
			facing = Vector3(-sin(yaw), 0.0, -cos(yaw))
			target_z = _melee_locked
	if target_z == null:
		target_z = pick_melee_target(cur_r)
	last_melee_target = target_z
	if target_z != null:
		# v0.57：带上武器与当前挥砍变体（V 竖劈 / L 横扫 / R 反斜劈），决定断肢/飞头分支
		var hctx: Dictionary = {"weapon": model.weapon_kind if model != null else "unarmed"}
		if model != null and model.has_method("slash_kind"):
			hctx["slash"] = String(model.call("slash_kind"))
		target_z.take_damage(cur_melee_dmg(), facing, self, hctx)
		hit_any = true
		add_noise(float(NOISE_GAIN["swing_hit"]))
		stats_b["melee_hits"] = int(stats_b["melee_hits"]) + 1
		if model != null and model.weapon_kind == "torch" and target_z.has_method("apply_burn"):
			target_z.apply_burn(8.0, 3.0)
			stats_b["burns_applied"] = int(stats_b["burns_applied"]) + 1
			FX3D.burst(get_parent(), target_z.global_position + Vector3(0.0, 1.1, 0.0), Color(1.0, 0.55, 0.14), 18, 3.4, 0.05, 0.5, -3.0, Vector3.UP, 80.0)
	if not hit_any:
		var r: ResourceNode3D = null
		if gathering and gather_target != null and is_instance_valid(gather_target) and not gather_target.dead:
			r = gather_target
		else:
			r = scan_resource()
		if r != null:
			var to: Vector3 = r.global_position - global_position
			to.y = 0.0
			if to.length() <= GATHER_RANGE + 0.6:
				var eff := 1.0
				if r.kind == "hemp":
					eff = 1.0   # v0.75 徒手采麻固定 1.0/记（不看手里别的武器效率/伤害）
				elif model != null and MELEE_DEFS.has(model.weapon_kind):
					var md: Dictionary = MELEE_DEFS[model.weapon_kind]
					eff = float(md.get("wood", 1.0)) if r.kind == "tree" else float(md.get("stone", 1.0))
				r.hit(facing, eff)
				if r.kind == "hemp":
					hemp_plucked = true
				if model != null and model.weapon_kind == "shovel" and gather_kind == "mine":
					# 工兵铲「挖掘」铲刃入土/撬土点扬起泥土碎屑（独立于矿石受击碎屑，突出「插铲踩土、撬土」）
					var dig_p: Vector3 = global_position + facing * 0.44 + Vector3(-facing.z, 0.0, facing.x) * 0.14 + Vector3(0.0, 0.10, 0.0)
					FX3D.burst(get_parent(), dig_p, Color(0.46, 0.35, 0.22), 18, 2.8, 0.065, 0.5, -9.0, Vector3.UP, 70.0)
				hit_any = true
				add_noise(_tool_noise())
				stats_b["res_hits"] = int(stats_b["res_hits"]) + 1
				if gathering and r == gather_target:
					face_pos(r.global_position)
					rotation.y = yaw
					facing = Vector3(-sin(yaw), 0.0, -cos(yaw))
					if r.dead:
						_end_gather(false)
				else:
					face_pos(r.global_position)
					rotation.y = yaw

	if hit_any:
		hit_landed.emit()
		# 耐久消耗：每次命中（丧尸或资源）扣 1 点耐久，空挥不扣；火把点燃的后续灼烧不另扣；徒手采麻不耗工具耐久
		if not hemp_plucked:
			_consume_weapon_dur()
	else:
		add_noise(float(NOISE_GAIN["swing_miss"]))



# —— 方案 B：武器耐久、损坏与 LDoE 采集键信息 ——
func weapon_max_dur(kind: String = "") -> float:
	var k := kind if kind != "" else (model.weapon_kind if model != null else "machete")
	if MELEE_DEFS.has(k):
		return float(MELEE_DEFS[k]["max_dur"])
	return 0.0

func weapon_cur_dur(kind: String = "") -> float:
	var k := kind if kind != "" else (model.weapon_kind if model != null else "machete")
	if not weapon_dur.has(k):
		return weapon_max_dur(k)
	return float(weapon_dur[k])

func weapon_dur_ratio(kind: String = "") -> float:
	var mx := weapon_max_dur(kind)
	if mx <= 0.0:
		return 1.0
	return clampf(weapon_cur_dur(kind) / mx, 0.0, 1.0)

func is_weapon_broken(kind: String) -> bool:
	return bool(weapon_broken.get(kind, false))

func debug_set_dur(kind: String, val: float) -> void:
	if weapon_dur.has(kind):
		weapon_dur[kind] = clampf(val, 0.0, weapon_max_dur(kind))

func _consume_weapon_dur() -> void:
	if model == null:
		return
	var k := model.weapon_kind
	var mx := weapon_max_dur(k)
	if mx <= 0.0 or is_weapon_broken(k):
		return
	var left := maxf(0.0, weapon_cur_dur(k) - 1.0)
	weapon_dur[k] = left
	if left <= 0.01:
		_break_melee(k)

func _break_melee(k: String) -> void:
	if is_weapon_broken(k):
		return
	weapon_broken[k] = true
	weapon_dur[k] = 0.0
	stats_b["broken"] = int(stats_b["broken"]) + 1
	var cn := String(MELEE_DEFS.get(k, {"name": k})["name"])
	if gathering:
		_end_gather(true)
	model.play_hit()
	FX3D.burst(get_parent(), global_position + Vector3(0.0, 1.05, 0.0), Color(0.68, 0.66, 0.60), 22, 4.2, 0.05, 0.6, -10.0, Vector3.UP, 90.0)
	FX3D.spawn_number(get_parent(), global_position + Vector3(0.0, 2.25, 0.0), cn + " 损坏！", Color(1.0, 0.42, 0.30), null, 76)
	model._play_sfx("rock_break", -2.0, 1.28)
	# 后备顺序：坏的是采集中临时换上的工具 → 换回当前主/副武器；否则 柴刀 → 其他未损坏近战 → 步枪 → 徒手
	var fallback := "unarmed"
	if k == _auto_tool:
		_auto_tool = ""
		var back := slot_weapon(wep_slot)
		if back != k and (not MELEE_DEFS.has(back) or not is_weapon_broken(back)):
			fallback = back
	if fallback == "unarmed":
		for fk in ["machete", "crowbar", "stone_axe", "shovel", "stone_pickaxe", "torch", "rifle"]:
			if fk != k and (not MELEE_DEFS.has(fk) or not is_weapon_broken(fk)):
				fallback = fk
				break
	model.notice.emit("「%s」耐久耗尽损坏！自动换为%s（背包可重做）" % [cn, _wep_cn(fallback)])
	switch_weapon(fallback)

# LDoE 采集键目标：手持近战/工具、周围 2.45m 有可采资源且 2.6m 内无丧尸抢战斗优先级
func get_gather_hint_target() -> ResourceNode3D:
	if model == null or model.is_gun_equipped():
		return null
	if ui_menu_open or is_healing() or hp <= 0.0:
		return null
	if _swing_t > 0.0 and _swing_mode == "kick":
		return null
	var mode := _scan_action()
	if mode != "chop" and mode != "mine" and mode != "pluck":
		return null
	return scan_resource()

## v0.86 主键交互（拾取/搜尸）是否此刻可用：活着、没开面板、不是治疗/踢击动作中
func _interact_ready() -> bool:
	if interact_target == null or not is_instance_valid(interact_target) or interact_kind == "":
		return false
	if ui_menu_open or is_healing() or hp <= 0.0 or dead:
		return false
	if _swing_t > 0.0 and _swing_mode == "kick":
		return false
	return true


func gather_button_info() -> Dictionary:
	var held: String = model.weapon_kind if model != null else "machete"
	# v0.86 贴近掉落物/可搜尸体且无战斗威胁时：右下主键变成「拾取」/「搜尸」（优先于武器 UI 与采集）
	if _interact_ready():
		return {
			"active": true,
			"interact": true,
			"action": "搜尸" if interact_kind == "corpse" else ("搜箱" if interact_kind == "crate" else "拾取"),
			"target": interact_target,
			"kind": "unarmed",
			"dur": 0.0,
			"max_dur": 0.0,
			"ratio": 1.0,
		}
	var r := get_gather_hint_target()
	# 靠近资源时按钮显示的是「将要自动换上的工具」图标与耐久（不占 HUD 栏位）
	var k := gather_tool_for_kind(r.kind) if r != null else held
	var label := "挥砍"
	if r != null:
		if r.kind == "tree":
			label = "砍伐"
		elif r.kind == "hemp":
			label = "采麻"
		else:
			label = "挖掘" if k == "shovel" else "挖矿"
	elif held == "unarmed":
		label = "挥拳"
	return {
		"active": r != null,
		"action": label,
		"target": r,
		"kind": k,
		"dur": weapon_cur_dur(k),
		"max_dur": weapon_max_dur(k),
		"ratio": weapon_dur_ratio(k),
	}

func take_damage(dmg: float) -> void:
	if _hurt_cd > 0.0 or hp <= 0.0:
		return
	_hurt_cd = 0.18
	if gathering:
		_end_gather(true)   # 受击打断采集，进度保留 50%
	if is_healing():
		_cancel_heal("受击打断包扎，材料未消耗")
	hp = maxf(0.0, hp - dmg)
	health_val = maxf(0.0, health_val - dmg * 0.35)   # v0.83.5 受击同时掉健康值
	add_noise(float(NOISE_GAIN["hurt"]))
	model.play_hit()
	hp_changed.emit(hp, MAX_HP)
	hurt.emit()
	if hp <= 0.0 and not dead:
		dead = true
		velocity = Vector3.ZERO
		speed = 0.0
		if gathering:
			_end_gather(false)
		if is_healing():
			_cancel_heal("")
		gather_prompt = ""
		_swing_t = -1.0
		_hit_done = true
		_melee_locked = null
		if model != null:
			model.set_gun_aim(false)
		died.emit()


# ------------------------------------------------------------------ 噪音（v0.85）
func noise_tier() -> int:
	if noise >= NOISE_T3:
		return 3
	if noise >= NOISE_T2:
		return 2
	if noise >= NOISE_T1:
		return 1
	return 0


## 干活出声：世界收到 noise_changed 后按档位处理（HUD 三格 + 吸引/叫来丧尸）
func add_noise(amount: float) -> void:
	if dead or amount <= 0.0:
		return
	noise = clampf(noise + amount * float(get_attr("noise_coef")), 0.0, NOISE_MAX)
	noise_changed.emit(noise, noise_tier())


func _tick_noise(delta: float) -> void:
	if noise <= 0.0:
		return
	noise = maxf(noise - NOISE_DECAY * delta, 0.0)
	noise_changed.emit(noise, noise_tier())


func _tool_noise() -> float:
	var wk: String = model.weapon_kind if model != null else "unarmed"
	match wk:
		"stone_axe":
			return float(NOISE_GAIN["axe"])
		"stone_pickaxe":
			return float(NOISE_GAIN["pick"])
		"shovel":
			return float(NOISE_GAIN["shovel"])
		"unarmed":
			return float(NOISE_GAIN["hand"])
	return float(NOISE_GAIN["swing_hit"])


func add_item(kind: String, n: int) -> void:
	if kind == "ammo":
		# v0.84 弹药统一走 reserve_ammo（背包里“通用弹药”显示的就是它）
		if model != null:
			model.reserve_ammo["ammo"] = maxi(0, int(model.reserve_ammo.get("ammo", 0)) + n)
		inv_changed.emit(inv)
		return
	var before := int(inv.get(kind, 0))
	inv[kind] = maxi(0, before + n)
	var after := int(inv[kind])
	if before <= 0 and after > 0 and not bag_order.has(kind):
		bag_order.append(kind)
	elif after <= 0:
		bag_order.erase(kind)
	inv_changed.emit(inv)


# ———————————————— v0.82 背包数据（明日之后口径） ————————————————
func bag_item_count(id: String) -> int:
	if id == "ammo":
		return int(model.reserve_ammo.get("ammo", 0)) if model != null else 0
	if GEAR_DEFS.has(id):
		return 1 if bool(gear_owned.get(id, false)) else 0
	return int(inv.get(id, 0))


func bag_entries() -> Array:
	var ids: Array = []
	for id in bag_order:
		if not ids.has(id):
			ids.append(String(id))
	for id in BAG_ORDER_IDS:
		if not ids.has(id):
			ids.append(String(id))
	var out: Array = []
	for id in ids:
		var n := bag_item_count(String(id))
		if n <= 0:
			continue
		var def: Dictionary = BAG_ITEM_DEFS.get(id, {})
		out.append({
			"id": String(id),
			"name": String(def.get("name", ITEM_NAMES.get(id, id))),
			"cat": String(def.get("cat", "material")),
			"q": int(def.get("q", 0)),
			"count": n,
			"desc": String(def.get("desc", "")),
			"usable": id == "bandage" or id == "food",
			"equip": GEAR_DEFS.has(id),
			"equipped": GEAR_DEFS.has(id) and is_gear_on(String(id)),
		})
	return out


func bag_used_slots() -> int:
	return bag_entries().size()


## v0.86 搜尸/拾取用：背包还放得下吗（照 2D ITEMS.can_add：已有同种可叠；放新种类要占一格，满 20 格即满）
func bag_can_add(id: String, _n: int = 1) -> bool:
	if id == "ammo":
		return true
	if bag_item_count(id) > 0:
		return true
	return bag_used_slots() < BAG_CAPACITY


func _bag_entry_less(a: Dictionary, b: Dictionary) -> bool:
	var rank := {"consume": 0, "material": 1, "gear": 2}
	var ra := int(rank.get(String(a.get("cat", "")), 9))
	var rb := int(rank.get(String(b.get("cat", "")), 9))
	if ra != rb:
		return ra < rb
	if int(a.get("q", 0)) != int(b.get("q", 0)):
		return int(a.get("q", 0)) > int(b.get("q", 0))
	return String(a.get("name", "")) < String(b.get("name", ""))


## 整理：耗材 → 材料 → 装备，同类按品质高→低、名称排序
func bag_sort() -> bool:
	var es := bag_entries()
	if es.size() < 2:
		return false
	es.sort_custom(Callable(self, "_bag_entry_less"))
	var before: Array = []
	for e in es:
		before.append(String(e["id"]))
	var old: Array = []
	for id in bag_order:
		if bag_item_count(String(id)) > 0:
			old.append(String(id))
	bag_order = before.duplicate()
	inv_changed.emit(inv)
	return old != before


## 丢弃整格（装备不可丢弃）
func bag_discard(id: String) -> bool:
	if not BAG_ITEM_DEFS.has(id) or GEAR_DEFS.has(id):
		return false
	if bag_item_count(id) <= 0:
		return false
	if id == "ammo":
		if model != null:
			model.reserve_ammo["ammo"] = 0
	else:
		inv[id] = 0
	bag_order.erase(id)
	inv_changed.emit(inv)
	return true


# —— 回血/进食与配方制作实现 ——
func is_healing() -> bool:
	return heal_kind != ""


func heal_progress() -> float:
	if not is_healing():
		return 0.0
	return clampf(1.0 - heal_t / maxf(heal_dur, 0.01), 0.0, 1.0)


# v0.87：恢复读条（绷带=采麻绿、罐头=暖橙）直接复用采集头顶进度条样式，逐帧匀速走满
func _update_heal_bar() -> void:
	if heal_bar == null:
		return
	if heal_kind != "":
		heal_bar.global_position = global_position + Vector3(0.0, 2.12, 0.0)
		heal_bar.set_bar_color(Color(0.64, 0.94, 0.48) if heal_kind == "bandage" else Color(0.95, 0.78, 0.40))
		heal_bar.set_bar_shown(true, heal_progress())
	elif heal_bar.visible:
		heal_bar.set_bar_shown(false)


func start_heal(kind: String) -> bool:
	if hp <= 0.0:
		return false
	if is_healing():
		return false
	if int(inv.get(kind, 0)) <= 0:
		if model != null:
			model.notice.emit("没有%s了（%s）" % [ITEM_NAMES.get(kind, kind), "背包用 布料×2 制作" if kind == "bandage" else "搜刮木箱或打怪掉落"])
		return false
	if hp >= MAX_HP - 0.01:
		if model != null:
			model.notice.emit("生命值已满，无需使用")
		return false
	if gathering:
		_end_gather(true)
	heal_kind = kind
	heal_dur = BANDAGE_DUR if kind == "bandage" else FOOD_DUR
	heal_t = heal_dur
	touch_fire = false
	return true


func _cancel_heal(msg: String) -> void:
	heal_kind = ""
	heal_t = 0.0
	if msg != "" and model != null:
		model.notice.emit(msg)


func _finish_heal() -> void:
	var k := heal_kind
	heal_kind = ""
	heal_t = 0.0
	if int(inv.get(k, 0)) <= 0:
		return
	add_item(k, -1)
	var amt := BANDAGE_HEAL if k == "bandage" else FOOD_HEAL
	hp = minf(MAX_HP, hp + amt)
	if k == "bandage":
		health_val = minf(MAX_HEALTH, health_val + 30.0)   # v0.83.5 包扎恢复健康值
	else:
		satiety = minf(MAX_SATIETY, satiety + 45.0)         # v0.83.5 吃罐头恢复饱食度
	hp_changed.emit(hp, MAX_HP)
	healed.emit(amt, k)


func _find_recipe(rid: String) -> Dictionary:
	for r in CRAFT_RECIPES:
		if String(r["id"]) == rid:
			return r
	for r in TOOL_RECIPES:
		if String(r["id"]) == rid:
			return r
	return {}

func can_craft(rid: String) -> bool:
	var r := _find_recipe(rid)
	if r.is_empty():
		return false
	if bool(r.get("repair_current", false)):
		if model == null:
			return false
		var ck := model.weapon_kind
		if not MELEE_DEFS.has(ck) or is_weapon_broken(ck) or weapon_max_dur(ck) <= 0.0:
			return false
		if weapon_cur_dur(ck) >= weapon_max_dur(ck) - 0.01:
			return false
	for ck in r["cost"].keys():
		if int(inv.get(ck, 0)) < int(r["cost"][ck]):
			return false
	return true

func craft_recipe(rid: String) -> bool:
	var r := _find_recipe(rid)
	if r.is_empty():
		return false
	if not can_craft(rid):
		var lacks := PackedStringArray()
		for ck in r["cost"].keys():
			if int(inv.get(ck, 0)) < int(r["cost"][ck]):
				lacks.append("%s×%d" % [String(ITEM_NAMES.get(ck, ck)), int(r["cost"][ck])])
		var msg := ""
		if not lacks.is_empty():
			msg = "材料不足：需要 " + " + ".join(lacks)
		elif bool(r.get("repair_current", false)):
			msg = "先切到一把已磨损且未损坏的近战/工具再保养"
		model.notice.emit(msg if msg != "" else "当前无法制作")
		return false
	var cost: Dictionary = r["cost"]
	for ck in cost.keys():
		add_item(String(ck), -int(cost[ck]))
	last_craft_text = "+1 " + String(r["name"])
	if String(r.get("out_kind", "")) != "":
		add_item(String(r["out_kind"]), 1)
	elif r.get("ammo") is Dictionary and model != null:
		for ak in r["ammo"].keys():
			model.reserve_ammo[ak] = int(model.reserve_ammo.get(ak, 0)) + int(r["ammo"][ak])
		last_craft_text = String(r["name"]) + " 已入包"
	elif String(r.get("out_tool", "")) != "":
		var tk := String(r["out_tool"])
		weapon_broken[tk] = false
		weapon_dur[tk] = weapon_max_dur(tk)
		stats_b["tools_crafted"] = int(stats_b["tools_crafted"]) + 1
		last_craft_text = "已做好「%s」（耐久满）" % String(MELEE_DEFS[tk]["name"])
		switch_weapon(tk)
	elif bool(r.get("repair_current", false)) and model != null:
		var ck := model.weapon_kind
		weapon_dur[ck] = weapon_max_dur(ck)
		stats_b["repairs"] = int(stats_b["repairs"]) + 1
		last_craft_text = "「%s」耐久已修满" % cur_melee_name()
	crafted.emit(rid)
	return true


# ———————————————— v0.73 穿戴装备：粗麻背心 / 粗麻短裤 ————————————————
func gear_state(id: String) -> String:
	if not bool(gear_owned.get(id, false)):
		return "未拥有"
	return "worn" if is_gear_on(id) else "owned"


func is_gear_on(id: String) -> bool:
	if not GEAR_DEFS.has(id):
		return false
	var slot := String(GEAR_DEFS[id]["slot"])
	return String(gear_on.get(slot, "")) == id


func gear_can_craft(id: String) -> bool:
	if not GEAR_DEFS.has(id) or bool(gear_owned.get(id, false)):
		return false
	var cost: Dictionary = GEAR_DEFS[id]["cost"]
	for ck in cost.keys():
		if int(inv.get(ck, 0)) < int(cost[ck]):
			return false
	return true


## 制作并直接穿上（材料：采麻/击杀掉落的布料）
func gear_craft(id: String) -> bool:
	if not GEAR_DEFS.has(id):
		return false
	if bool(gear_owned.get(id, false)):
		return false
	var cost: Dictionary = GEAR_DEFS[id]["cost"]
	if not gear_can_craft(id):
		var lacks := PackedStringArray()
		for ck in cost.keys():
			if int(inv.get(ck, 0)) < int(cost[ck]):
				lacks.append("%s×%d" % [String(ITEM_NAMES.get(ck, ck)), int(cost[ck])])
		if model != null:
			model.notice.emit("材料不足：需要 " + " + ".join(lacks) + "（采麻 / 击杀掉落布料）")
		return false
	for ck in cost.keys():
		add_item(String(ck), -int(cost[ck]))
	gear_owned[id] = true
	if not bag_order.has(id):
		bag_order.append(id)
	last_craft_text = "已缝好「%s」并穿上" % String(GEAR_DEFS[id]["name"])
	equip_gear(id)
	crafted.emit("gear_" + id)
	return true


func equip_gear(id: String) -> bool:
	if not GEAR_DEFS.has(id) or not bool(gear_owned.get(id, false)):
		return false
	var slot := String(GEAR_DEFS[id]["slot"])
	gear_on[slot] = id
	if model != null:
		model.set_gear(slot, id)
	_sync_equip_attrs()
	return true


func unequip_slot(slot: String) -> void:
	if not gear_on.has(slot):
		return
	gear_on[slot] = ""
	if model != null:
		model.set_gear(slot, "")
	_sync_equip_attrs()


# ———————————————— v0.77 装备格子接口（8 槽） ————————————————
## 某个装备槽里当前穿的东西 id（空串 = 未装备）
func equipped_in(slot: String) -> String:
	match slot:
		"weapon_main":
			return String(wep_slots[0]) if wep_slots.size() > 0 else ""
		"weapon_sub":
			return String(wep_slots[1]) if wep_slots.size() > 1 else ""
		"armor":
			return String(gear_on.get("vest", ""))
		"pants":
			return String(gear_on.get("shorts", ""))
	return String(equip_other.get(slot, ""))


## 8 个装备槽快照 {slot: id}
func equip_snapshot() -> Dictionary:
	var out := {}
	for sl in EQUIP_SLOTS:
		out[sl] = equipped_in(sl)
	return out


## 槽内装备的中文名（空串 = 未装备）
func equip_item_name(slot: String) -> String:
	var id := equipped_in(slot)
	if id == "":
		return ""
	if GEAR_DEFS.has(id):
		return String(GEAR_DEFS[id]["name"])
	return String(Humanoid.WEAPON_CN.get(id, id))


func _gear_slot_to_equip(slot: String) -> String:
	return "armor" if slot == "vest" else ("pants" if slot == "shorts" else slot)


## 按当前 8 槽穿戴重算人物属性词条（attr_flat / attr_pct ← GEAR_MODS）
func _sync_equip_attrs() -> void:
	attr_flat.clear()
	attr_pct.clear()
	for sl in EQUIP_SLOTS:
		var id := equipped_in(sl)
		if id == "" or not GEAR_MODS.has(id):
			continue
		var mod: Dictionary = GEAR_MODS[id]
		var fl: Dictionary = mod.get("flat", {})
		for k in fl.keys():
			attr_flat[k] = float(attr_flat.get(k, 0.0)) + float(fl[k])
		var pc: Dictionary = mod.get("pct", {})
		for k in pc.keys():
			attr_pct[k] = float(attr_pct.get(k, 0.0)) + float(pc[k])


## 穿上 ↔ 脱下 切换（未拥有返回 false）
func toggle_gear(id: String) -> bool:
	if not GEAR_DEFS.has(id) or not bool(gear_owned.get(id, false)):
		return false
	if is_gear_on(id):
		unequip_slot(String(GEAR_DEFS[id]["slot"]))
		last_gear_text = "已脱下「%s」" % String(GEAR_DEFS[id]["name"])
		return false
	equip_gear(id)
	last_gear_text = "已穿上「%s」" % String(GEAR_DEFS[id]["name"])
	return true


# ———————————————— v0.84 死亡重生 + 存档读档 ————————————————
func revive(at_pos: Vector3) -> void:
	dead = false
	global_position = Vector3(at_pos.x, at_pos.y, at_pos.z)
	velocity = Vector3.ZERO
	hp = MAX_HP
	health_val = maxf(health_val, 60.0)
	_hurt_cd = 0.0
	attack_cd = 0.0
	_swing_t = -1.0
	_hit_done = true
	_melee_locked = null
	_auto_tool = ""
	gather_prompt = ""
	noise = 0.0
	noise_changed.emit(noise, 0)
	if model != null:
		model.rotation.x = 0.0
		model.position.y = 0.0
		model.set_gun_aim(false)
	reset_motion()
	hp_changed.emit(hp, MAX_HP)
	inv_changed.emit(inv)


func get_save_data() -> Dictionary:
	var d := {
		"pos": [global_position.x, global_position.y, global_position.z],
		"yaw": yaw,
		"hp": hp,
		"satiety": satiety,
		"health_val": health_val,
		"fog_sick": fog_sick,
		"prof_exp": prof_exp.duplicate(),
		"inv": inv.duplicate(),
		"bag_order": bag_order.duplicate(),
		"wep_slots": wep_slots.duplicate(),
		"wep_slot": wep_slot,
		"weapon_dur": weapon_dur.duplicate(),
		"weapon_broken": weapon_broken.duplicate(),
		"gear_owned": gear_owned.duplicate(),
		"gear_on": gear_on.duplicate(),
		"equip_other": equip_other.duplicate(),
		"reserve_ammo": {},
		"mag_ammo": {},
	}
	if model != null:
		d["reserve_ammo"] = model.reserve_ammo.duplicate()
		d["mag_ammo"] = model.mag_ammo.duplicate()
	return d


func apply_save_data(d: Dictionary) -> void:
	if d.is_empty():
		return
	var p: Array = d.get("pos", [0.0, 0.0, 0.0])
	if p.size() >= 3:
		global_position = Vector3(float(p[0]), float(p[1]), float(p[2]))
	yaw = float(d.get("yaw", 0.0))
	rotation.y = yaw
	facing = Vector3(-sin(yaw), 0.0, -cos(yaw))
	hp = clampf(float(d.get("hp", MAX_HP)), 1.0, MAX_HP)
	satiety = clampf(float(d.get("satiety", MAX_SATIETY)), 0.0, MAX_SATIETY)
	health_val = clampf(float(d.get("health_val", MAX_HEALTH)), 0.0, MAX_HEALTH)
	fog_sick = clampf(float(d.get("fog_sick", 0.0)), 0.0, FOG_SICK_MAX)
	var pe: Dictionary = d.get("prof_exp", {})
	for k in ["combat", "craft", "gather"]:
		prof_exp[k] = int(pe.get(k, 0))
	for k in inv.keys():
		inv[k] = 0
	var sv_inv: Dictionary = d.get("inv", {})
	for k in sv_inv.keys():
		inv[String(k)] = int(sv_inv[k])
	bag_order = []
	for ib in d.get("bag_order", []):
		bag_order.append(String(ib))
	var ws: Array = d.get("wep_slots", ["machete", "rifle"])
	if ws.size() >= 2:
		wep_slots = [String(ws[0]), String(ws[1])]
	wep_slot = clampi(int(d.get("wep_slot", 0)), 0, 1)
	var wd: Dictionary = d.get("weapon_dur", {})
	for k in wd.keys():
		weapon_dur[String(k)] = float(wd[k])
	weapon_broken.clear()
	var wb: Dictionary = d.get("weapon_broken", {})
	for k in wb.keys():
		if bool(wb[k]):
			weapon_broken[String(k)] = true
	var go: Dictionary = d.get("gear_owned", {})
	for k in GEAR_DEFS.keys():
		gear_owned[k] = bool(go.get(k, false))
	var gn: Dictionary = d.get("gear_on", {})
	gear_on["vest"] = String(gn.get("vest", ""))
	gear_on["shorts"] = String(gn.get("shorts", ""))
	var eo: Dictionary = d.get("equip_other", {})
	for k in equip_other.keys():
		equip_other[k] = String(eo.get(k, ""))
	noise = 0.0
	noise_changed.emit(noise, 0)
	if model != null:
		model.rotation.x = 0.0
		model.position.y = 0.0
		var ra: Dictionary = d.get("reserve_ammo", {})
		model.reserve_ammo["ammo"] = int(ra.get("ammo", 300))
		var ma: Dictionary = d.get("mag_ammo", {})
		for k in ma.keys():
			model.mag_ammo[String(k)] = int(ma[k])
		model.set_gear("vest", String(gear_on.get("vest", "")))
		model.set_gear("shorts", String(gear_on.get("shorts", "")))
		model.set_gun_aim(false)
		var cur := slot_weapon(wep_slot)
		if not (MELEE_DEFS.has(cur) and is_weapon_broken(cur)):
			model.equip_weapon(cur)
	_sync_equip_attrs()
	dead = false
	velocity = Vector3.ZERO
	reset_motion()
	if gathering:
		_end_gather(false)
	if is_healing():
		_cancel_heal("")
	_swing_t = -1.0
	_hit_done = true
	_melee_locked = null
	attack_cd = 0.0
	_hurt_cd = 0.0
	gather_prompt = ""
	_auto_tool = ""
	hp_changed.emit(hp, MAX_HP)
	inv_changed.emit(inv)
